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
    [[ "$name" == nvapp ]] && continue # only in [qdrnt], not on the ISO
    echo "==> building $name"
    out="$(build_pkg "$pkgdir" "$name")"
    cp "$out"/*.pkg.tar.zst "$localrepo/"
done

# Better Blur for the live desktop. It only loads in the KWin it was built for, and
# often needs a few days to catch up with a new one, so the ISO does without it when
# it does not build.
name=kwin-effects-better-blur-dx
echo "==> building $name"
if git clone --quiet "https://vaur.butterfly.so/$name.git" "$build_workdir/aur-src/$name" \
    && out="$(build_pkg "$build_workdir/aur-src/$name" "$name")"; then
    cp "$out"/*.pkg.tar.zst "$localrepo/"
else
    echo "::warning::$name did not build, the live desktop goes without it"
fi

repo-add "$localrepo/qdrnt-local.db.tar.gz" "$localrepo"/*.pkg.tar.zst
echo "==> local repo ready: $localrepo"
