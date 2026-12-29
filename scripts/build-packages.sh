#!/bin/bash
# Build the packages in pkgbuilds/ and publish them as the build-time
# [qdrnt-local] pacman repo in ./localrepo (consumed by archiso/pacman.conf).
#
# Run as root on an Arch/CachyOS host. makepkg itself runs as an unprivileged
# build user ($QDRNT_BUILD_USER, default: qdrnt-build, created if missing).
set -euo pipefail

src_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
localrepo="${src_dir}/localrepo"

# shellcheck source=scripts/lib-makepkg.sh
source "$src_dir/scripts/lib-makepkg.sh"
build_setup
export QDRNT_CALAMARES_SRC="$src_dir/calamares"
export QDRNT_PLASMA_SRC="$src_dir/qdrnt-plasma"

mkdir -p "$localrepo"
rm -f "$localrepo"/*.pkg.tar.zst "$localrepo"/qdrnt-local.*

for pkgdir in "$src_dir"/pkgbuilds/*/; do
    name="$(basename "$pkgdir")"
    echo "==> building $name"
    if [[ "$name" == qdrnt-freetype ]]; then
        # Without a build for the current freetype2, the ISO gets the committed version.
        newest="$build_workdir/release-src/$name"
        if update_freetype "$pkgdir" "$newest" && out="$(build_pkg "$newest" "$name")"; then
            cp "$out"/*.pkg.tar.zst "$localrepo/"
            continue
        fi
        echo "::warning::building $name for the current freetype2 failed, using the committed version"
    fi
    out="$(build_pkg "$pkgdir" "$name")"
    cp "$out"/*.pkg.tar.zst "$localrepo/"
done

repo-add "$localrepo/qdrnt-local.db.tar.gz" "$localrepo"/*.pkg.tar.zst
echo "==> local repo ready: $localrepo"
