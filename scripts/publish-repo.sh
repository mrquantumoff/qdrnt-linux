#!/bin/bash
# Build pkgbuilds/* and the AUR packages in repo/aur-packages into the signed
# [qdrnt] pacman repo, and publish it to an S3 bucket (RustFS) at
#   <endpoint>/<bucket>/x86_64/
# Clients use:  Server = <endpoint>/<bucket>/$arch
#
# The bucket is the source of truth: the current repo is pulled first, new
# package versions are added (old ones dropped), then it is pushed back.
# A package that fails to build keeps its previous version.
#
# Run as root on an Arch/CachyOS host with base-devel, git, gnupg and rclone.
#
# Environment:
#   QDRNT_S3_ENDPOINT    S3 API URL, e.g. https://s3.example.org (required)
#   QDRNT_S3_ACCESS_KEY  access key with write access to the bucket (required)
#   QDRNT_S3_SECRET_KEY  its secret (required)
#   QDRNT_S3_BUCKET      bucket name (default: qdrnt-repo)
#   QDRNT_GPG_KEY        the armored private signing key (CI). It must hold
#                        exactly one key, without a passphrase.
#   QDRNT_GPG_KEYID      without QDRNT_GPG_KEY: fingerprint of a signing key
#                        that is already in root's keyring
set -euo pipefail

src_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo_name=qdrnt

: "${QDRNT_S3_ENDPOINT:?}" "${QDRNT_S3_ACCESS_KEY:?}" "${QDRNT_S3_SECRET_KEY:?}"
bucket="${QDRNT_S3_BUCKET:-qdrnt-repo}"

# rclone remote "s3", configured from the environment (no config file).
export RCLONE_CONFIG_S3_TYPE=s3 \
    RCLONE_CONFIG_S3_PROVIDER=Other \
    RCLONE_CONFIG_S3_ENDPOINT="$QDRNT_S3_ENDPOINT" \
    RCLONE_CONFIG_S3_ACCESS_KEY_ID="$QDRNT_S3_ACCESS_KEY" \
    RCLONE_CONFIG_S3_SECRET_ACCESS_KEY="$QDRNT_S3_SECRET_KEY" \
    RCLONE_CONFIG_S3_FORCE_PATH_STYLE=true \
    RCLONE_CONFIG_S3_UPLOAD_CUTOFF=50M \
    RCLONE_CONFIG_S3_CHUNK_SIZE=50M # Cloudflare rejects request bodies over 100 MB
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
export QDRNT_CALAMARES_SRC="$src_dir/calamares"

repo="$build_workdir/repo"
mkdir -p "$repo"

echo "==> pulling $remote"
# Listing fails if the bucket is missing or the credentials are wrong: stop
# there, before an empty local repo could be pushed over the real one.
listing="$(rclone lsf --files-only "$remote")"
if [[ -n "$listing" ]]; then
    rclone copy --checksum "$remote" "$repo"
fi
# The bucket holds plain copies of the db/files symlinks; repo-add recreates them.
rm -f "$repo/$repo_name".{db,files}{,.sig}

sources=()
for pkgdir in "$src_dir"/pkgbuilds/*/; do
    sources+=("$pkgdir")
done
while read -r base; do
    [[ -z "$base" || "$base" == \#* ]] && continue
    dir="$build_workdir/aur-src/$base"
    if git clone --quiet --depth 1 "https://aur.archlinux.org/${base}.git" "$dir"; then
        sources+=("$dir")
    else
        echo "::warning::cloning $base from the AUR failed, keeping the published version"
    fi
done < "$src_dir/repo/aur-packages"

added=()
failed=()
for dir in "${sources[@]}"; do
    name="$(basename "$dir")"
    echo "==> building $name"
    if ! out="$(build_pkg "$dir" "$name")"; then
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
done

if ((${#added[@]})); then
    # -R deletes the replaced package files (and their signatures) from $repo.
    repo-add --sign --key "$QDRNT_GPG_KEYID" --remove "$repo/$repo_name.db.tar.gz" "${added[@]}"
    rm -f "$repo"/*.old "$repo"/*.old.sig   # repo-add's backups of the previous db

    echo "==> pushing to $remote"
    db_files="${repo_name}.{db,files}*"
    # New packages first, then the database, then delete what the database no
    # longer references: clients never see a db that points at missing files.
    rclone copy --copy-links --checksum --exclude "$db_files" "$repo" "$remote"
    rclone copy --copy-links --checksum --include "$db_files" "$repo" "$remote"
    rclone sync --copy-links --checksum "$repo" "$remote"
    echo "==> published ${#added[@]} package file(s)"
else
    echo "==> nothing new to publish"
fi

if ((${#failed[@]})); then
    echo "failed to build: ${failed[*]}" >&2
    exit 1
fi
