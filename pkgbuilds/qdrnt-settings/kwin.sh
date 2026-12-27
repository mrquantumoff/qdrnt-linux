# shellcheck shell=bash
# KWin only loads effects made for exactly its own version. Sourced by kwin-effects
# and apply.
root="${QDRNT_ROOT:-}" # only set by the tests

kwin_version() {
    sed -n 's/^#define KWIN_PLUGIN_VERSION_STRING "\(.*\)"/\1/p' "$root/usr/include/kwin/config-kwin.h"
}

# effect_kwin <package>: the KWin version in the plugin's metadata
effect_kwin() {
    pacman -Qlq "$1" | grep '/kwin/effects/plugins/.*\.so$' \
        | xargs -r grep -ahoP 'org\.kde\.kwin\.EffectPluginFactory\K[0-9.]+' | head -n1
}
