# shellcheck shell=bash
# KWin only loads effects made for exactly its own version. Sourced by kwin-effects
# and apply.
root="${QDRNT_ROOT:-}" # only set by the tests

kwin_version() {
    sed -n 's/^#define KWIN_PLUGIN_VERSION_STRING "\(.*\)"/\1/p' "$root/usr/include/kwin/config-kwin.h"
}

effect_file() { echo "$root/usr/lib/qt6/plugins/kwin/effects/plugins/$1.so"; }

# has_effect <effect>: whether it is installed, from whichever package
has_effect() { [[ -f "$(effect_file "$1")" ]]; }

# effect_loads <effect>: whether it is built for the installed KWin, going by the
# version in the plugin's metadata
effect_loads() {
    has_effect "$1" && [[ "$(grep -ahoP -m1 'org\.kde\.kwin\.EffectPluginFactory\K[0-9.]+' "$(effect_file "$1")" \
        | head -n1)" == "$(kwin_version)" ]]
}
