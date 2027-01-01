#!/bin/bash
# Build pkgbuilds/*, repo/*/PKGBUILD (packages that the ISO does not carry) and the AUR
# packages in repo/aur-packages into the signed [qdrnt] pacman repo, and publish it to an S3 bucket (RustFS) at
#   <endpoint>/<bucket>/x86_64/
# Clients use:  Server = <endpoint>/<bucket>/$arch
#
# The bucket is the source of truth: the current repo is pulled first, new
# package versions are added (old ones dropped), then it is pushed back.
# A package that fails to build keeps its previous version. One that is no longer
# in pkgbuilds/, repo/ or repo/aur-packages is dropped from the repo.
#
# Only packages whose inputs changed since their last build are looked at: the
# bucket's qdrnt.built holds a fingerprint per package (packaging files, plus
# the calamares submodule or the upstream commit of git sources, the Qt version
# for qdrnt-plasma and tokamak-office, and KWin's for its effects). Of those, only the ones whose
# version is not published yet are built, so a change needs a new pkgver or pkgrel to get out.
# Set QDRNT_REBUILD=1 to build everything. A run waits for one that is already
# publishing, on this machine or another (qdrnt.lock in the bucket).
#
# AUR packages come from VAUR (https://github.com/bflycomputer/vaur), which only
# serves recipes that passed a malware review. There is no fallback to the AUR.
# Only our own apps, marked "aur:" in the list, are cloned from the AUR itself.
# If one can't be cloned, the rest is still published, but the run fails.
#
# quadrant-preview-bin follows Quadrant's GitHub releases like the app's Preview
# channel: the newest preview, or the stable release once that is as new.
# soloveyko-gpu and nvapp follow the latest stable releases of their apps, and
# qdrnt-freetype the version of freetype2.
#
# Run as root on an Arch/CachyOS host with base-devel, git, gnupg and rclone.
#
# Environment:
#   QDRNT_S3_*           the bucket and its keys, see lib-s3.sh
#   QDRNT_GPG_KEY        the armored private signing key (CI). It must hold
#                        exactly one key, without a passphrase.
#   QDRNT_GPG_KEYID      without QDRNT_GPG_KEY: fingerprint of a signing key
#                        that is already in root's keyring
#   GITHUB_RUN_ID        set in the workflow, see the lock below
#   GITHUB_TOKEN         optional, for GitHub's API rate limit
set -euo pipefail

src_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo_name=qdrnt

# shellcheck source=scripts/lib-s3.sh
source "$src_dir/scripts/lib-s3.sh"
remote="s3:${bucket}/x86_64"

if [[ -n "${QDRNT_GPG_KEY:-}" ]]; then
    # Refuse a multi-key export (e.g. a whole keyring) rather than guess which one signs.
    mapfile -t fprs < <(gpg --batch --with-colons --show-keys <<<"$QDRNT_GPG_KEY" \
        | awk -F: '$1 == "sec" || $1 == "pub" { p = 1 } $1 == "fpr" && p { print $10; p = 0 }')
    ((${#fprs[@]} == 1)) || { echo "QDRNT_GPG_KEY must hold exactly one key, found ${#fprs[@]}" >&2; exit 1; }
    QDRNT_GPG_KEYID="${fprs[0]}"
    gpg --batch --import <<<"$QDRNT_GPG_KEY"
fi
: "${QDRNT_GPG_KEYID:?set QDRNT_GPG_KEY or QDRNT_GPG_KEYID}"
gpg --list-secret-keys "$QDRNT_GPG_KEYID" >/dev/null

# shellcheck source=scripts/lib-makepkg.sh
source "$src_dir/scripts/lib-makepkg.sh"
build_setup
# GCC LTO objects from C code bundled in Rust crates (e.g. aws-lc-sys in
# audioclock) can't be linked by lld.
echo "OPTIONS+=('!lto')" >> "$makepkg_conf"
export QDRNT_CALAMARES_SRC="$src_dir/calamares"
export QDRNT_PLASMA_SRC="$src_dir/qdrnt-plasma"

repo="$build_workdir/repo"
state="${repo_name}.built"
mkdir -p "$repo"

# S3 has no locks, so write one, then see whether another run overwrote it. One
# older than any run may take was left by a run that got killed. The workflow never
# runs twice at once, so there, any lock of the workflow is one of a cancelled run.
# (Its runners are called runnervm*, which is what older locks have.)
lock="s3:${bucket}/${repo_name}.lock"
lock_id="${GITHUB_RUN_ID:+ci-}$(uname -n)-$$-$RANDOM"
lock_owner() {
    local files owner since
    files="$(rclone lsf --files-only "s3:${bucket}")" || return 1
    grep -qxF "${repo_name}.lock" <<<"$files" || return 0
    read -r owner since <<<"$(rclone cat "$lock")"
    [[ -z "${GITHUB_RUN_ID:-}" || "$owner" == "$lock_id" || "$owner" != @(ci-|runnervm)* ]] || return 0
    (($(date +%s) - ${since:-0} > 5 * 3600)) || echo "$owner"
}
for ((minute = 0; ; minute++)); do
    owner="$(lock_owner)"
    if [[ -z "$owner" ]]; then
        echo "$lock_id $(date +%s)" | rclone rcat "$lock"
        sleep 5
        owner="$(lock_owner)"
        [[ "$owner" != "$lock_id" ]] || break
    fi
    ((minute < 120)) || { echo "another run is still publishing" >&2; exit 1; }
    echo "    waiting for another run"
    sleep 60
done
# shellcheck disable=SC2064
trap "rm -rf '$build_workdir'; rclone deletefile '$lock'" EXIT

# Listing fails if the bucket is missing or the credentials are wrong: stop
# there, before an empty local repo could be pushed over the real one.
listing="$(rclone lsf --files-only "$remote")"

declare -A built=()
if [[ -z "${QDRNT_REBUILD:-}" ]] && grep -qxF "$repo_name.db.tar.gz" <<<"$listing" \
    && grep -qxF "$state" <<<"$listing"; then
    state_text="$(rclone cat "$remote/$state")"
    while read -r name hash; do [[ -n "$name" ]] && built[$name]="$hash"; done <<<"$state_text"
fi

hash_tree() { (cd "$1" && find . -name .git -prune -o -type f -print0 | sort -z | xargs -0 sha256sum); }

# These are built again for each version of another package, which is in their pkgrel.
declare -A built_for=([qdrnt-plasma]=qt6-base [tokamak-office]=qt6-base [kwin-effects-qdrnt]=kwin)

# fingerprint <dir> <name>: hash of everything that decides what a build produces.
# Fails if an upstream git repo can't be reached.
fingerprint() {
    local dir="$1" name="$2" inputs src url ref head version
    inputs="$(hash_tree "$dir")" || return 1
    inputs+="${extra_deps[$name]:-}"
    case "$name" in # built from a submodule
        qdrnt-calamares) inputs+="$(hash_tree "$src_dir/calamares")" || return 1 ;;
        qdrnt-plasma) inputs+="$(hash_tree "$src_dir/qdrnt-plasma")" || return 1 ;;
        kwin-effects-qdrnt) inputs+="$(hash_tree "$src_dir/qdrnt-plasma/kwin")" || return 1 ;;
    esac
    if [[ -n "${built_for[$name]:-}" ]]; then
        version="$(LC_ALL=C pacman -Si "${built_for[$name]}" | sed -n 's/^Version *: \(.*\)-.*/\1/p;T;q')"
        [[ -n "$version" ]] || return 1
        inputs+="$version"
    fi
    if [[ -f "$dir/.SRCINFO" ]]; then
        while read -r src; do
            url="${src%%[#?]*}" ref=HEAD
            case "$src" in
                *'#branch='*) ref="refs/heads/${src##*#branch=}"; ref="${ref%%\?*}" ;;
                *'#commit='*|*'#tag='*) continue ;; # pinned in the PKGBUILD
            esac
            head="$(git ls-remote "$url" "$ref")" && [[ -n "$head" ]] || return 1
            inputs+="$head"
        done < <(sed -nE 's/^\s*source(_x86_64)? = (.*::)?git\+//p' "$dir/.SRCINFO")
    fi
    sha256sum <<<"$inputs" | cut -d' ' -f1
}

# The package files that are published: listed in the database, and really there
# (an interrupted push leaves files that the database doesn't list).
published=""
if [[ -z "${QDRNT_REBUILD:-}" ]] && grep -qxF "$repo_name.db.tar.gz" <<<"$listing"; then
    rclone cat "$remote/$repo_name.db.tar.gz" > "$build_workdir/published.db"
    published="$(bsdtar -xOf "$build_workdir/published.db" '*/desc' \
        | awk '/^%FILENAME%$/ { getline; print }' | grep -xF -f <(echo "$listing") || true)"
fi

# version_published <dir> <name>: whether every package of the version in <dir>
# is published. Fails if that can't be told without building.
version_published() {
    local files file dep="${built_for[$2]:-}"
    [[ -n "$published" ]] || return 1
    # The pkgrel comes from the installed version.
    if [[ -n "$dep" ]] && ! pacman -Q "$dep" &>/dev/null; then
        pacman -S --noconfirm --needed --asdeps "$dep" >&2 || return 1
    fi
    files="$(pkg_files "$1" "$2")" || return 1
    while read -r file; do
        grep -qxF "$file" <<<"$published" || return 1
    done <<<"$files"
}

failed=()
sources=()
declare -A extra_deps=() wanted=()
for pkgdir in "$src_dir"/pkgbuilds/*/; do
    name="$(basename "$pkgdir")"
    wanted[$name]=1
    if [[ "$name" == qdrnt-freetype ]]; then
        newest="$build_workdir/release-src/$name"
        if ! update_freetype "$pkgdir" "$newest"; then
            echo "::warning::updating $name to the current freetype2 failed, keeping the published version"
            failed+=("$name")
            continue
        fi
        pkgdir="$newest"
    fi
    sources+=("$pkgdir")
done
for pkgbuild in "$src_dir"/repo/*/PKGBUILD; do
    pkgdir="$(dirname "$pkgbuild")"
    wanted[$(basename "$pkgdir")]=1
    sources+=("$pkgdir")
done
while read -r base extra; do
    [[ -z "$base" || "$base" == \#* ]] && continue
    host=vaur.butterfly.so
    [[ "$base" != aur:* ]] || { host=aur.archlinux.org base="${base#aur:}"; }
    wanted[$base]=1
    dir="$build_workdir/aur-src/$base"
    # VAUR's git server can't do shallow clones.
    if git clone --quiet "https://$host/${base}.git" "$dir"; then
        sources+=("$dir")
        extra_deps[$base]="$extra"
    else
        # Fails the run, to be looked into: VAUR stops serving a package that it no longer finds safe.
        echo "::error::cloning $base from $host failed, keeping the published version. If VAUR dropped it, look for the reason at https://vaur.butterfly.so/packages"
        failed+=("$base")
    fi
done < "$src_dir/repo/aur-packages"

# render_quadrant_preview <dir>: writes quadrant-preview-bin's PKGBUILD for the
# highest preview or stable version that has its rpm. Of the same YY.MM.REVISION,
# the stable release is the newer one.
render_quadrant_preview() {
    local tag sha pkgver auth=()
    command -v jq >/dev/null || pacman -S --noconfirm --needed jq >&2 || return 1
    [[ -z "${GITHUB_TOKEN:-}" ]] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
    read -r tag sha < <(curl --fail --silent --show-error --retry 3 "${auth[@]}" \
        "https://api.github.com/repos/QuadrantMC/quadrant/releases?per_page=50" | jq -r '
            [.[] | select(.draft | not) | .tag_name as $tag
                | ($tag | capture("^v(?<version>[0-9]+[.][0-9]+[.][0-9]+)-(stable|preview[.](?<n>[0-9]+))$")) as $v
                | .assets[] | select(.name == "Quadrant-\($tag[1:])-1.x86_64.rpm")
                | {order: [($v.version | split(".") | map(tonumber)), $v.n == null, ($v.n // "0" | tonumber)],
                    line: "\($tag) \(.digest | ltrimstr("sha256:"))"}]
            | max_by(.order).line // empty') || return 1
    [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || return 1
    mkdir -p "$1"
    # 27.1.0-preview.8 -> 27.1.0preview.8, which pacman sorts before 27.1.0-stable's 27.1.0
    pkgver="${tag#v}" pkgver="${pkgver%-stable}"
    sed -e "s|@TAG@|$tag|" -e "s|@PKGVER@|${pkgver/-/}|" -e "s|@SHA256@|$sha|" \
        "$src_dir/repo/quadrant-preview-bin/PKGBUILD.in" > "$1/PKGBUILD"
}

# render_latest <dir> <GitHub repo>: writes the PKGBUILD of the package that <dir> is
# named after for the repo's latest release.
render_latest() {
    local tag auth=()
    command -v jq >/dev/null || pacman -S --noconfirm --needed jq >&2 || return 1
    [[ -z "${GITHUB_TOKEN:-}" ]] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
    tag="$(curl --fail --silent --show-error --retry 3 "${auth[@]}" \
        "https://api.github.com/repos/$2/releases/latest" | jq -r .tag_name)" || return 1
    [[ "$tag" =~ ^v[0-9]+[.][0-9]+[.][0-9]+$ ]] || return 1
    mkdir -p "$1"
    sed "s|@PKGVER@|${tag#v}|" "$src_dir/repo/$(basename "$1")/PKGBUILD.in" > "$1/PKGBUILD"
}

while read -r name render github; do
    wanted[$name]=1
    if "$render" "$build_workdir/release-src/$name" "$github"; then
        sources+=("$build_workdir/release-src/$name")
    else
        echo "::warning::finding the newest release for $name failed, keeping the published version"
        failed+=("$name")
    fi
done <<'EOF'
quadrant-preview-bin render_quadrant_preview
soloveyko-gpu render_latest mrquantumoff/soloveyko
nvapp render_latest raritytiks/nvapp
EOF

# newest_everywhere <package>: whether no CachyOS repo still has an older one than the one
# here, which is Arch's. They rebuild it on their own. Effects for a KWin that a
# computer can't get yet would replace working ones there at every update; for one that
# the repo has no effects for, qdrnt-settings builds them. A package that needs a newer Qt
# would bring Arch's qt6-base next to their older modules. Fails with 2 if that can't be told.
newest_everywhere() {
    local ours db version repo
    ours="$(LC_ALL=C pacman -Si "$1" | sed -n 's/^Version *: \(.*\)-.*/\1/p;T;q')"
    [[ -n "$ours" ]] || return 2
    for repo in x86_64_v3/cachyos-extra-v3 x86_64_v4/cachyos-extra-v4 x86_64_v4/cachyos-extra-znver4; do
        db="$build_workdir/${repo##*/}.db"
        curl --fail --silent --show-error --location --retry 3 -o "$db" \
            "https://mirror.cachyos.org/repo/$repo/${repo##*/}.db" || return 2
        version="$(bsdtar -tf "$db" | sed -n "s|^$1-\([0-9][^-]*\)-[^-]*/\$|\1|p")" || return 2
        # Without one of its own, the repo leaves it to Arch's.
        if [[ -n "$version" ]] && (($(vercmp "$version" "$ours") < 0)); then
            echo "    ${repo##*/} still has $1 $version, not $ours"
            return 1
        fi
    done
}

# all_newest_everywhere <package>...: the same for several.
all_newest_everywhere() {
    local dep rc=0
    for dep in "$@"; do newest_everywhere "$dep" || { rc=$?; break; }; done
    return "$rc"
}
declare -A waits_for=([qdrnt-plasma]="qt6-base" [tokamak-office]="qt6-base" [kwin-effects-qdrnt]="kwin qt6-base")

pending=()
state_changed=0
declare -A prints=()
for dir in "${sources[@]}"; do
    name="$(basename "$dir")"
    if ! prints[$name]="$(fingerprint "$dir" "$name")"; then
        echo "::warning::checking the upstream of $name failed, keeping the published version"
        failed+=("$name")
    elif [[ "${prints[$name]}" == "${built[$name]:-}" ]]; then
        echo "    $name is up to date"
    elif [[ -n "${waits_for[$name]:-}" && "$published" == *"$name-"* ]] \
        && { read -ra deps <<<"${waits_for[$name]}"; rc=0; all_newest_everywhere "${deps[@]}" || rc=$?; ((rc)); }; then
        # The next run looks again.
        echo "    $name waits, keeping the published version"
        ((rc == 1)) || failed+=("$name")
    elif version_published "$dir" "$name"; then
        echo "    $name changed, but its version is already published"
        built[$name]="${prints[$name]}"
        state_changed=1
    else
        pending+=("$dir")
    fi
done

retired=()
for name in "${!built[@]}"; do
    [[ -n "${wanted[$name]:-}" ]] || retired+=("$name")
done

# Only pull the packages when there is something to change.
if ((${#pending[@]} + ${#retired[@]})) && [[ -n "$listing" ]]; then
    echo "==> pulling $remote"
    rclone copy --checksum "$remote" "$repo"
    # The bucket holds plain copies of the db/files symlinks; repo-add recreates them.
    rm -f "$repo/$repo_name".{db,files}{,.sig}
    # Drop packages the database doesn't list (left by an interrupted push), so
    # they are not mistaken for published ones below.
    listed=""
    if [[ -f "$repo/$repo_name.db.tar.gz" ]]; then
        listed="$(bsdtar -xOf "$repo/$repo_name.db.tar.gz" '*/desc' | awk '/^%FILENAME%$/ { getline; print }')"
    fi
    for f in "$repo"/*.pkg.tar.zst; do
        [[ -e "$f" ]] || continue
        grep -qxF "$(basename "$f")" <<<"$listed" || rm -f "$f" "$f.sig"
    done
fi

added=()
removed=()
if ((${#retired[@]})); then
    # A split package's names all carry the same %BASE%.
    while read -r file name base; do
        [[ -n "${wanted[$base]:-}" ]] && continue
        echo "    - $name"
        removed+=("$name")
        rm -f "$repo/$file" "$repo/$file.sig"
    done < <(bsdtar -xOf "$repo/$repo_name.db.tar.gz" '*/desc' | awk '
        /^%FILENAME%$/ { getline file } /^%NAME%$/ { getline name } /^%BASE%$/ { getline base; print file, name, base }')
    if ((${#removed[@]})); then
        repo-remove --sign --key "$QDRNT_GPG_KEYID" "$repo/$repo_name.db.tar.gz" "${removed[@]}"
    fi
    for name in "${retired[@]}"; do unset "built[$name]"; done
    state_changed=1
fi
for dir in "${pending[@]}"; do
    name="$(basename "$dir")"
    echo "==> building $name"
    read -ra extra <<<"${extra_deps[$name]:-}"
    if ! out="$(build_pkg "$dir" "$name" "${extra[@]}")"; then
        echo "::warning::building $name failed, keeping the published version"
        failed+=("$name")
        continue
    fi
    for f in "$out"/*.pkg.tar.zst; do
        file="$(basename "$f")"
        # Same file name = same version (e.g. a -git package with no new commits).
        [[ -e "$repo/$file" ]] && { echo "    $file already published"; continue; }
        cp "$f" "$repo/"
        gpg --batch --yes --detach-sign --no-armor -u "$QDRNT_GPG_KEYID" "$repo/$file"
        added+=("$repo/$file")
        echo "    + $file"
    done
    built[$name]="${prints[$name]}"
    state_changed=1
done

if ((state_changed)); then
    for name in "${!built[@]}"; do echo "$name ${built[$name]}"; done | sort > "$repo/$state"
fi

if ((${#added[@]} + ${#removed[@]})); then
    if ((${#added[@]})); then
        # -R deletes the replaced package files (and their signatures) from $repo.
        repo-add --sign --key "$QDRNT_GPG_KEYID" --remove "$repo/$repo_name.db.tar.gz" "${added[@]}"
    fi
    rm -f "$repo"/*.old "$repo"/*.old.sig   # repo-add's backups of the previous db

    echo "==> pushing to $remote"
    db_files="${repo_name}.{db,files}*"
    # New packages first, then the database, then the build state and deletions:
    # clients never see a db that points at missing files, and an interrupted
    # push is redone on the next run.
    rclone copy --copy-links --checksum --exclude "$db_files" --exclude "$state" "$repo" "$remote"
    rclone copy --copy-links --checksum --include "$db_files" "$repo" "$remote"
    rclone sync --copy-links --checksum "$repo" "$remote"
    echo "==> published ${#added[@]} package file(s), dropped ${#removed[@]}"
else
    ((state_changed)) && rclone copyto "$repo/$state" "$remote/$state"
    echo "==> nothing new to publish"
fi

if ((${#failed[@]})); then
    echo "failed to update: ${failed[*]}" >&2
    exit 1
fi
