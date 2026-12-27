# shellcheck shell=bash
# Shared package building for build-packages.sh and publish-repo.sh.
# Source it, call build_setup once (as root), then build_pkg for each package.
# makepkg runs as an unprivileged build user ($QDRNT_BUILD_USER, default:
# qdrnt-build, created if missing); dependencies are installed as root.

build_setup() {
    [[ $EUID -eq 0 ]] || { echo "run as root" >&2; exit 1; }

    build_user="${QDRNT_BUILD_USER:-qdrnt-build}"
    if ! id "$build_user" &>/dev/null; then
        useradd --system --create-home --home-dir "/var/lib/${build_user}" "$build_user"
    fi

    build_workdir="$(mktemp -d /var/tmp/qdrnt-pkgbuild.XXXXXX)"
    # shellcheck disable=SC2064
    trap "rm -rf '$build_workdir'" EXIT
    chown "$build_user": "$build_workdir"

    # Packages run on any x86-64 CPU: never inherit the host's -march=native/-v3/-v4 flags.
    makepkg_conf="$build_workdir/makepkg.conf"
    {
        cat /etc/makepkg.conf
        cat <<'EOF'

# qdrnt: portable flags for packages shipped on the ISO and in [qdrnt]
CFLAGS="-march=x86-64 -mtune=generic -O2 -pipe -fno-plt -fexceptions -Wp,-D_FORTIFY_SOURCE=3 -Wformat -Werror=format-security -fstack-clash-protection -fcf-protection"
CXXFLAGS="$CFLAGS -Wp,-D_GLIBCXX_ASSERTIONS"
RUSTFLAGS="-C opt-level=2"
EOF
    } > "$makepkg_conf"
    chmod 644 "$makepkg_conf"
}

# stage_pkg <pkgbuild dir> <name>: copies it to $build_workdir/<name> for the build
# user, and prints that directory.
stage_pkg() {
    local build="$build_workdir/$2"
    rm -rf "$build"
    cp -R "$1" "$build"
    chown -R "$build_user": "$build"
    echo "$build"
}

# run_makepkg <staged dir> <makepkg argument...>: runs makepkg there as the build user.
run_makepkg() {
    local build="$1"
    shift
    # Start from an empty environment: PKGBUILDs (some from the AUR) must never see
    # the caller's S3 and signing secrets. Sources outside the build dir (e.g. the
    # submodules) are passed in explicitly.
    # shellcheck disable=SC2016
    runuser -u "$build_user" -- env -i \
        PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/usr/bin/site_perl:/usr/bin/vendor_perl:/usr/bin/core_perl \
        HOME="$(getent passwd "$build_user" | cut -d: -f6)" USER="$build_user" LANG=C.UTF-8 \
        QDRNT_CALAMARES_SRC="${QDRNT_CALAMARES_SRC:-}" \
        QDRNT_PLASMA_SRC="${QDRNT_PLASMA_SRC:-}" PKGDEST="$build/out" \
        bash -c 'cd "$1" && shift && makepkg --config "$@"' _ "$build" "$makepkg_conf" "$@"
}

# pkg_files <pkgbuild dir> <name>: prints the names of the package files that a
# build would make, without building. Fails for a PKGBUILD with a pkgver()
# function: its version is only known once the sources are there.
pkg_files() {
    local build files
    ! grep -qE '^\s*(function\s+)?pkgver\s*\(\)' "$1/PKGBUILD" || return 1
    build="$(stage_pkg "$1" "$2")" || return 1
    files="$(run_makepkg "$build" --packagelist)" && [[ -n "$files" ]] || return 1
    # With debug packages on, makepkg lists one even if there is nothing to put in it.
    sed 's|.*/||; /-debug-/d' <<<"$files"
}

# build_pkg <pkgbuild dir> <name> [extra build dependency...]: builds into $build_workdir/<name>/out and
# prints that directory. Returns non-zero if dependencies or the build fail.
build_pkg() {
    local build
    build="$(stage_pkg "$1" "$2")" || return 1
    shift 2

    # Build-time dependencies come from the pkgbase section of .SRCINFO
    # (before the first `pkgname =`); `pacman -T` lists the ones not installed.
    local missing
    mapfile -t missing < <(
        run_makepkg "$build" --printsrcinfo \
            | sed -n '/^pkgname = /q; s/^\s*\(make\|check\)\?depends = //p' | sort -u | xargs -r pacman -T
    )
    if ((${#missing[@]} + $#)); then
        pacman -S --noconfirm --needed --asdeps "${missing[@]}" "$@" >&2 || return 1
    fi

    run_makepkg "$build" --noconfirm --cleanbuild --force >&2 || return 1
    echo "$build/out"
}
