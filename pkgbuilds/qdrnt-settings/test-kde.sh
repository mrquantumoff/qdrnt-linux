#!/bin/bash
# Checks which effects kde.sh turns on and off for the installed packages. Run by
# lint.yml, needs no root.
set -euo pipefail
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# shellcheck source=pkgbuilds/qdrnt-settings/kde.sh
source "$(dirname "${BASH_SOURCE[0]}")/kde.sh"

# shellcheck disable=SC2034
share="$(dirname "${BASH_SOURCE[0]}")"
# What kde.sh reads of the theme and of Breeze, so that neither has to be installed
# shellcheck disable=SC2034
root="$tmp/root"
for scheme in BreezeDark QdrntGlass; do
    printf '%s\n' "[Colors:Window]" "BackgroundNormal=0,0,0" "" "[WM]" "activeBackground=0,0,0" \
        | install -Dm644 /dev/stdin "$root/usr/share/color-schemes/$scheme.colors"
done
install -Dm644 /dev/null "$root/usr/share/plasma/look-and-feel/org.qdrnt.glass.desktop/contents/defaults"
packages=()
has_pkg() { [[ " ${packages[*]} " == *" $1 "* ]]; }
managed() { install -D /dev/stdin "$tmp$1"; }
unmanaged() { rm -f "$tmp$1"; }
once() { :; }
kwin_version() { echo 6.8.5; }
effect_kwin() { echo "$built_for"; }

expect_plugins() { # expect_plugins <what> <wanted keys, sorted>
    local actual
    kde_defaults
    actual="$(sed -n '/^\[Plugins\]$/,/^$/s/Enabled=/=/p' "$tmp/etc/xdg/kwinrc" | sort | paste -sd' ')"
    [[ "$2" == "$actual" ]] || { echo "FAIL $1: wanted '$2', got '$actual'" >&2; exit 1; }
    echo "ok   $1"
}

expect_plugins "leaves KWin's effects alone" ""
packages=(kwin-effects-better-blur-dx)
built_for=6.8.5
expect_plugins "swaps the blur" "better_blur_dx=true blur=false"
built_for=6.8.4
expect_plugins "keeps KWin's blur until the other is rebuilt" "better_blur_dx=true"

# qdrnt Glass's own outline only where the effect does not draw one
expect_outline() { # expect_outline <what> <contents of qdrntrc>
    kde_defaults
    local actual
    actual="$( (cat "$tmp/etc/xdg/qdrntrc" 2>/dev/null || :) | paste -sd' ')"
    [[ "$2" == "$actual" ]] || { echo "FAIL $1: wanted '$2', got '$actual'" >&2; exit 1; }
    echo "ok   $1"
}
packages=(qdrnt-plasma kwin-effect-rounded-corners-git)
expect_outline "leaves the outline to the effect" "[Common] OutlineEnabled=false"
packages=(qdrnt-plasma)
expect_outline "draws the outline without the effect" ""

# The dock is for what every new user needs, not for one person's apps
layout="$tmp/usr/local/share/plasma/look-and-feel/org.qdrnt.desktop/contents/layouts/org.kde.plasma.desktop-layout.js"
pinned="$(sed -n '/^var LAUNCHERS/,/^\]/s/^ *"\(.*\)\.desktop".*/\1/p' "$layout" | paste -sd' ')"
wanted="qdrnt-install zen org.kde.dolphin org.kde.kwi org.kde.discover systemsettings"
[[ "$pinned" == "$wanted" ]] || { echo "FAIL the dock pins '$pinned'" >&2; exit 1; }
echo "ok   the dock pins only the essentials"
