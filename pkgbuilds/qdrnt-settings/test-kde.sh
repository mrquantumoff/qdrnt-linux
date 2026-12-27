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
packages=()
has_pkg() { [[ " ${packages[*]} " == *" $1 "* ]]; }
managed() { install -D /dev/stdin "$tmp$1"; }
unmanaged() { rm -f "$tmp$1"; }
once() { :; }

expect_plugins() { # expect_plugins <what> <wanted keys, sorted>
    local actual
    kde_defaults 2>/dev/null
    actual="$(sed -n '/^\[Plugins\]$/,/^$/s/Enabled=/=/p' "$tmp/etc/xdg/kwinrc" | sort | paste -sd' ')"
    [[ "$2" == "$actual" ]] || { echo "FAIL $1: wanted '$2', got '$actual'" >&2; exit 1; }
    echo "ok   $1"
}

expect_plugins "leaves KWin's effects alone" ""
packages=(kwin-effects-better-blur-dx)
expect_plugins "swaps the blur" "better_blur_dx=true blur=false"
packages=(kwin-effects-qdrnt)
expect_plugins "swaps the animations" "dialogparent=false fadingpopups=false magiclamp=false maximize=false qdrnt_gestures=true qdrnt_motion=true qdrnt_veil=true scale=false slidingpopups=false squash=false"
