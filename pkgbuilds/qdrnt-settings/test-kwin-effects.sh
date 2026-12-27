#!/bin/bash
# Checks when kwin-effects builds which effect, with stand-ins for pacman, git and
# aur-install. Run by lint.yml, needs no root.
set -euo pipefail
here="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export QDRNT_ROOT="$tmp" PATH="$tmp/bin:$PATH"

expect() { # expect <what> <wanted> <actual>
    [[ "$2" == "$3" ]] || { echo "FAIL $1: wanted '$2', got '$3'" >&2; exit 1; }
    echo "ok   $1"
}
kwin() { echo "#define KWIN_PLUGIN_VERSION_STRING \"$1\"" > "$tmp/usr/include/kwin/config-kwin.h"; }
theme() { # theme <version>: the source that qdrnt-plasma ships
    mkdir -p "$tmp/usr/share/qdrnt/kwin-effects"
    printf '%s\n' "pkgver=$1 # a comment" 'pkgrel="$(pacman -Q kwin)"' > "$tmp/usr/share/qdrnt/kwin-effects/PKGBUILD"
}
package() { # package <name> <KWin version>: installs it, built for that KWin
    install -D <(echo "org.kde.kwin.EffectPluginFactory$2") "$tmp/installed/$1.d/kwin/effects/plugins/effect.so"
    touch "$tmp/installed/$1"
}
run() { # run: the packages it built
    : > "$tmp/built"
    bash "$here/kwin-effects" >/dev/null || true
    paste -sd' ' "$tmp/built"
}

mkdir -p "$tmp"/{bin,installed,usr/include/kwin,usr/lib/qdrnt,var/lib/qdrnt}
# An installed package is a file, next to a directory with its plugin, which names
# the KWin it is for.
cat > "$tmp/bin/pacman" <<'SH'
#!/bin/bash
file="$QDRNT_ROOT/installed/$2"
[[ -f "$file" ]] || exit 1
case "$1" in
    -Qq) echo "$2" ;;
    -Qlq) echo "$file.d/kwin/effects/plugins/effect.so" ;;
esac
SH
printf '#!/bin/bash\necho "$AUR_COMMIT HEAD"\n' > "$tmp/bin/git"
cat > "$tmp/usr/lib/qdrnt/aur-install" <<'SH'
#!/bin/bash
echo "$2" >> "$QDRNT_ROOT/built"
[[ -z "${BROKEN:-}" ]] || exit 3
kwin="$(grep -o '[0-9.]*' "$QDRNT_ROOT/usr/include/kwin/config-kwin.h")"
file="$QDRNT_ROOT/installed/$2"
[[ "$2" != kwin-effects-qdrnt || -f "$1/PKGBUILD" ]] || exit 1
echo "org.kde.kwin.EffectPluginFactory$kwin" > "$file.d/kwin/effects/plugins/effect.so"
SH
chmod +x "$tmp"/bin/* "$tmp/usr/lib/qdrnt/aur-install"
export AUR_COMMIT=c1
blur=kwin-effects-better-blur-dx glass=kwin-effects-qdrnt

expect "without KWin there is nothing to do" "" "$(run)"
kwin 6.8.4
theme 0.9.1
expect "effects that aren't installed stay away" "" "$(run)"
package "$blur" 6.8.3
expect "builds an effect for another KWin again" "$blur" "$(run)"
package "$glass" 6.8.4
expect "leaves the repo's effects alone when they match KWin" "" "$(run)"
theme 0.9.2
expect "leaves a new theme's effects to the repo" "" "$(run)"
kwin 6.8.5
expect "stands in for the repo when KWin is newer" "$blur $glass" "$(run)"
expect "does nothing when all are current" "" "$(run)"
package "$glass" 6.8.6
expect "stands in for the repo when KWin is older" "$glass" "$(run)"

kwin 6.9.0
expect "tries both for a new KWin" "$blur $glass" "$(BROKEN=1 run)"
expect "doesn't repeat a failed build" "" "$(run)"
AUR_COMMIT=c2
theme 0.9.3
expect "tries new sources" "$blur $glass" "$(run)"

kwin 6.9.1
rm -r "$tmp/usr/share/qdrnt/kwin-effects"
expect "goes without the source of a removed theme" "$blur" "$(run)"
