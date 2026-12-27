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
theme() { # theme <version>: what qdrnt-plasma ships
    mkdir -p "$tmp/usr/share/qdrnt/kwin-effects"
    cat > "$tmp/usr/share/qdrnt/kwin-effects/PKGBUILD" <<PKG
pkgver="$1+kwin\$(grep -o '[0-9.]*' "$tmp/usr/include/kwin/config-kwin.h")"
pkgrel=1
PKG
}
run() { # run: the packages it built
    : > "$tmp/built"
    bash "$here/kwin-effects" >/dev/null || true
    paste -sd' ' "$tmp/built"
}

mkdir -p "$tmp"/{bin,installed,usr/include/kwin,usr/lib/qdrnt,var/lib/qdrnt}
# An installed package is a file with its version. The AUR ones hold their plugin,
# which names the KWin it is for.
cat > "$tmp/bin/pacman" <<'SH'
#!/bin/bash
file="$QDRNT_ROOT/installed/$2"
[[ -f "$file" ]] || exit 1
case "$1" in
    -Qq) echo "$2" ;;
    -Q) echo "$2 $(<"$file")" ;;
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
if [[ -d "$1" ]]; then
    source "$1/PKGBUILD"
    echo "$pkgver-$pkgrel" > "$file"
else
    echo 1-1 > "$file"
    mkdir -p "$file.d/kwin/effects/plugins"
    echo "org.kde.kwin.EffectPluginFactory$kwin" > "$file.d/kwin/effects/plugins/effect.so"
fi
SH
chmod +x "$tmp"/bin/* "$tmp/usr/lib/qdrnt/aur-install"
export AUR_COMMIT=c1
blur=kwin-effects-better-blur-dx glass=kwin-effects-qdrnt

expect "without KWin there is nothing to do" "" "$(run)"
kwin 6.8.4
expect "effects that aren't installed stay away" "" "$(run)"
echo 1-1 > "$tmp/installed/$blur"
install -D <(echo org.kde.kwin.EffectPluginFactory6.8.3) "$tmp/installed/$blur.d/kwin/effects/plugins/effect.so"
expect "builds an effect for another KWin again" "$blur" "$(run)"
theme 0.7.0
expect "installs the theme's effects" "$glass" "$(run)"
expect "does nothing when all are current" "" "$(run)"
theme 0.7.1
expect "follows the theme's source" "$glass" "$(run)"
kwin 6.8.5
expect "follows KWin" "$blur $glass" "$(run)"
expect "names both versions" 0.7.1+kwin6.8.5-1 "$(<"$tmp/installed/$glass")"

kwin 6.9.0
expect "tries both for a new KWin" "$blur $glass" "$(BROKEN=1 run)"
expect "doesn't repeat a failed build" "" "$(run)"
AUR_COMMIT=c2
theme 0.7.2
expect "tries new sources" "$blur $glass" "$(run)"

rm "$tmp/installed/$glass"
theme 0.7.3
expect "leaves removed effects alone" "" "$(run)"
echo 0.7.2-1 > "$tmp/installed/$glass"
expect "keeps them up to date when they are back" "$glass" "$(run)"
