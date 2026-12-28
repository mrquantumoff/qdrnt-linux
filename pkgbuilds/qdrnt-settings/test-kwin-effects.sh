#!/bin/bash
# Checks when kwin-effects builds the effects, with stand-ins for pacman and
# aur-install. Run by lint.yml, needs no root.
set -euo pipefail
here="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export QDRNT_ROOT="$tmp" PATH="$tmp/bin:$PATH"

plugin=usr/lib/qt6/plugins/kwin/effects/plugins/qdrnt_veil.so glass=kwin-effects-qdrnt

expect() { # expect <what> <wanted> <actual>
    [[ "$2" == "$3" ]] || { echo "FAIL $1: wanted '$2', got '$3'" >&2; exit 1; }
    echo "ok   $1"
}
kwin() { echo "#define KWIN_PLUGIN_VERSION_STRING \"$1\"" > "$tmp/usr/include/kwin/config-kwin.h"; }
theme() { # theme <version>: the source that qdrnt-plasma ships
    mkdir -p "$tmp/usr/share/qdrnt/kwin-effects"
    printf '%s\n' "pkgver=$1 # a comment" 'pkgrel="$(pacman -Q kwin)"' > "$tmp/usr/share/qdrnt/kwin-effects/PKGBUILD"
}
package() { # package <KWin version>: installs the effects, built for that KWin
    install -D <(echo "org.kde.kwin.EffectPluginFactory$1") "$tmp/$plugin"
    touch "$tmp/installed"
}
run() { # run: the packages it built
    : > "$tmp/built"
    bash "$here/kwin-effects" >/dev/null || true
    paste -sd' ' "$tmp/built"
}

mkdir -p "$tmp"/{bin,usr/include/kwin,usr/lib/qdrnt,var/lib/qdrnt}
printf '#!/bin/bash\n[[ "$2" == kwin-effects-qdrnt && -f "$QDRNT_ROOT/installed" ]]\n' > "$tmp/bin/pacman"
cat > "$tmp/usr/lib/qdrnt/aur-install" <<'SH'
#!/bin/bash
echo "$2" >> "$QDRNT_ROOT/built"
[[ -z "${BROKEN:-}" ]] || exit 3
[[ -f "$1/PKGBUILD" ]] || exit 1
echo "org.kde.kwin.EffectPluginFactory$(grep -o '[0-9.]*' "$QDRNT_ROOT/usr/include/kwin/config-kwin.h")" \
    > "$QDRNT_ROOT/usr/lib/qt6/plugins/kwin/effects/plugins/qdrnt_veil.so"
SH
chmod +x "$tmp"/bin/* "$tmp/usr/lib/qdrnt/aur-install"

expect "without KWin there is nothing to do" "" "$(run)"
kwin 6.8.4
theme 0.9.1
expect "effects that aren't installed stay away" "" "$(run)"
package 6.8.4
expect "leaves the repo's effects alone when they match KWin" "" "$(run)"
theme 0.9.2
expect "leaves a new theme's effects to the repo" "" "$(run)"
kwin 6.8.5
expect "stands in for the repo when KWin is newer" "$glass" "$(run)"
expect "does nothing when they are current" "" "$(run)"
package 6.8.6
expect "stands in for the repo when KWin is older" "$glass" "$(run)"

kwin 6.9.0
expect "tries a new KWin" "$glass" "$(BROKEN=1 run)"
expect "doesn't repeat a failed build" "" "$(run)"
theme 0.9.3
expect "tries new sources" "$glass" "$(run)"

kwin 6.9.1
rm -r "$tmp/usr/share/qdrnt/kwin-effects"
expect "goes without the source of a removed theme" "" "$(run)"
