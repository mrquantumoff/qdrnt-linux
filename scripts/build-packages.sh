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

# The KWin effects of the live desktop. They only load in the KWin they were built
# for, and Better Blur often needs a few days to catch up with a new one, so the ISO
# does without an effect that does not build.
effects="$build_workdir/kwin-effects"
mkdir "$effects"
bsdtar -xf "$localrepo"/qdrnt-plasma-[0-9]*.pkg.tar.zst -C "$effects" --strip-components=3 usr/share/qdrnt/kwin-effects
mv "$effects/kwin-effects" "$effects/kwin-effects-qdrnt"
git clone --quiet https://vaur.butterfly.so/kwin-effects-better-blur-dx.git "$effects/kwin-effects-better-blur-dx" || true
# kwin-effects-qdrnt has KWin's version in its own, read from the headers.
pacman -S --noconfirm --needed --asdeps kwin
for name in kwin-effects-qdrnt kwin-effects-better-blur-dx; do
    echo "==> building $name"
    if out="$(build_pkg "$effects/$name" "$name")"; then
        cp "$out"/*.pkg.tar.zst "$localrepo/"
    else
        echo "::warning::$name did not build, the live desktop goes without it"
    fi
done

repo-add "$localrepo/qdrnt-local.db.tar.gz" "$localrepo"/*.pkg.tar.zst
echo "==> local repo ready: $localrepo"
