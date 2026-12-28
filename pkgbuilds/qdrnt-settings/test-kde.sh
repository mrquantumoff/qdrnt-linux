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
effects=()
has_effect() { [[ " ${effects[*]} " == *" $1 "* ]]; }
effect_loads() { has_effect "$1" && [[ "$loads" == true ]]; }

expect_plugins() { # expect_plugins <what> <wanted keys, sorted>
    local actual
    kde_defaults
    actual="$(sed -n '/^\[Plugins\]$/,/^$/s/Enabled=/=/p' "$tmp/etc/xdg/kwinrc" | sort | paste -sd' ')"
    [[ "$2" == "$actual" ]] || { echo "FAIL $1: wanted '$2', got '$actual'" >&2; exit 1; }
    echo "ok   $1"
}

expect_plugins "leaves KWin's effects alone" ""
effects=(better_blur_dx)
loads=true
expect_plugins "swaps the blur" "better_blur_dx=true blur=false"
loads=false
expect_plugins "keeps KWin's blur until the other is rebuilt" "better_blur_dx=true"
effects+=(kwin4_effect_shapecorners)
loads=true
expect_plugins "turns on both effects" "better_blur_dx=true blur=false kwin4_effect_shapecorners=true"

# qdrnt Glass's own outline only where the effect does not draw one
expect_outline() { # expect_outline <what> <contents of qdrntrc>
    kde_defaults
    local actual
    actual="$( (cat "$tmp/etc/xdg/qdrntrc" 2>/dev/null || :) | paste -sd' ')"
    [[ "$2" == "$actual" ]] || { echo "FAIL $1: wanted '$2', got '$actual'" >&2; exit 1; }
    echo "ok   $1"
}
packages=(qdrnt-plasma)
expect_outline "leaves the outline to the effect" "[Common] OutlineEnabled=false"
loads=false
expect_outline "draws the outline until the effect is rebuilt" ""
effects=()
expect_outline "draws the outline without the effect" ""

# The theme's task switcher, once the installed theme has one
expect_switcher() { # expect_switcher <what> <layout, or nothing>
    kde_defaults
    local actual
    actual="$(sed -n '/^\[TabBox\]$/,/^$/s/^LayoutName=//p' "$tmp/etc/xdg/kwinrc")"
    [[ "$2" == "$actual" ]] || { echo "FAIL $1: wanted '$2', got '$actual'" >&2; exit 1; }
    echo "ok   $1"
}
expect_switcher "keeps the task switcher with an older theme" ""
mkdir -p "$root/usr/share/kwin/tabbox/qdrnt-glass"
expect_switcher "uses the theme's task switcher" "qdrnt-glass"

# The live ISO pins only the essentials, an installed system all of its apps
layout="$tmp/usr/local/share/plasma/look-and-feel/org.qdrnt.desktop/contents/layouts/org.kde.plasma.desktop-layout.js"
expect_dock() { # <what> <installed apps> <pinned apps>, "*" for every app but the installer
    local pinned
    pinned="$(node -e '
        const [, file, apps] = process.argv;
        const code = require("fs").readFileSync(file, "utf8").split("panels()")[0];
        const has = (id) => apps === "*" ? id !== "qdrnt-install.desktop" : apps.split(" ").includes(id.replace(/\.desktop$/, ""));
        const pinned = new Function("applicationExists", code + "; return LAUNCHERS")(has);
        console.log(pinned.map((id) => id.replace(/^applications:|\.desktop$/g, "")).join(" "));
    ' "$layout" "$2")"
    [[ "$pinned" == "$3" ]] || { echo "FAIL $1: the dock pins '$pinned'" >&2; exit 1; }
    echo "ok   $1"
}
all="zen org.kde.kwi discord org.telegram.desktop zapfast cider com.spotify.Client steam com.heroicgameslauncher.hgl epic-games-launcher org.kde.discover proton-pass proton.vpn.app.gtk dev.zed.Zed systemsettings org.kde.dolphin"
expect_dock "an installed system pins all apps" "*" "$all"
expect_dock "leaves out apps that are not installed" "zen steam org.kde.dolphin" "zen steam org.kde.dolphin"
expect_dock "the live ISO pins only the essentials" \
    "qdrnt-install zen org.kde.dolphin org.kde.kwi systemsettings steam discord" \
    "qdrnt-install zen org.kde.dolphin org.kde.kwi systemsettings"
