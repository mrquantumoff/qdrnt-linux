# shellcheck shell=bash
# shellcheck disable=SC2154
# KDE Plasma defaults, sourced by apply, which sets $share and, from kwin.sh, $root. All of it is
# system-wide, so it reaches every user and System Settings changes win:
#   - /usr/local/share/plasma/look-and-feel/org.qdrnt.desktop: global theme with
#     the panel layout (top bar + floating dock) and the theme picks: those of
#     qdrnt Glass (qdrnt-plasma), or Breeze Dark with Papirus-Dark icons without
#     it. Plasma copies its `defaults` into ~/.config/kdedefaults on login and
#     runs its layout script for users without a panel layout yet.
#   - /etc/xdg/kdeglobals, kwinrc, breezerc: fonts, accent colour from the
#     wallpaper, dark colours, KWin effects and window borders.
#   - /etc/xdg/konsolerc: a default Konsole profile with qdrnt Glass's colours.
#   - /etc/xdg/autostart: the waywallen daemon, when its wallpaper is used.

font() { echo "Inter,$1,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0"; }

kde_defaults() {
    local lnf=org.qdrnt.desktop
    local lnf_dir="/usr/local/share/plasma/look-and-feel/$lnf"
    managed "$lnf_dir/metadata.json" < "$share/plasma-metadata.json"

    local icon_theme=breeze-dark
    has_pkg papirus-icon-theme && icon_theme=Papirus-Dark

    local glass_defaults=$root/usr/share/plasma/look-and-feel/org.qdrnt.glass.desktop/contents/defaults
    local glass=false scheme=BreezeDark
    if has_pkg qdrnt-plasma && [[ -f "$glass_defaults" ]]; then
        glass=true
        scheme=QdrntGlass
        managed "$lnf_dir/contents/defaults" < "$glass_defaults"
        # Follows the wallpaper's colours. It also creates the Papirus-qdrnt icon
        # theme the defaults name, in each user's home.
        once qdrnt-adapt systemctl --global enable qdrnt-adapt.service
    else
        managed "$lnf_dir/contents/defaults" <<INI
[kdeglobals][KDE]
widgetStyle=Breeze

[kdeglobals][General]
ColorScheme=BreezeDark

[kdeglobals][Icons]
Theme=$icon_theme

[plasmarc][Theme]
name=default

[kcminputrc][Mouse]
cursorTheme=breeze_cursors

[kwinrc][org.kde.kdecoration2]
library=org.kde.breeze
theme=Breeze

[ksplashrc][KSplash]
Theme=org.kde.breeze.desktop
INI
    fi

    # The waywallen plugin only shows what its daemon sends, so without the
    # daemon's Flatpak the wallpaper stays Plasma's own.
    local wallpaper="" autostart=/etc/xdg/autostart/org.waywallen.waywallen.desktop
    if has_pkg plasma-wallpaper-waywallen && flatpak info --system org.waywallen.waywallen &>/dev/null; then
        wallpaper=org.waywallen.kde
        managed "$autostart" < "$share/waywallen.desktop"
    else
        unmanaged "$autostart"
    fi
    local menu_icon=start-here-kde
    has_pkg cachyos-hello && menu_icon=org.cachyos.hello
    sed "s/@WALLPAPER@/$wallpaper/; s/@MENU_ICON@/$menu_icon/" "$share/plasma-layout.js" \
        | managed "$lnf_dir/contents/layouts/org.kde.plasma.desktop-layout.js"

    # --- kdeglobals ---
    local fonts=("font=$(font 10)" "menuFont=$(font 10)" "toolBarFont=$(font 10)" "smallestReadableFont=$(font 8)")
    local wm_font terminal=()
    wm_font="activeFont=$(font 10)"
    if has_pkg ttf-firacode-nerd; then
        fonts+=("fixed=FiraCode Nerd Font Mono,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0")
    fi
    if has_pkg kwi; then
        terminal=("TerminalApplication=kwi" "TerminalService=org.kde.kwi.desktop")
    fi
    {
        printf '%s\n' "[General]" "ColorScheme=$scheme"
        # qdrnt-adapt puts the accent in the colour scheme itself.
        $glass || echo "accentColorFromWallpaper=true"
        printf '%s\n' "XftAntialias=true" "XftHintStyle=hintslight" "XftSubPixel=none" \
            "${fonts[@]}" "${terminal[@]}"
        printf "\n%s\n%s\n" "[Icons]" "Theme=$icon_theme"
        printf "\n%s\n%s\n" "[KDE]" "LookAndFeelPackage=$lnf"
        # The scheme's colours, so KDE apps are dark before anything is set per user.
        awk -v wm_font="$wm_font" '
            /^[[:space:]]*$/ { next }
            /^\[/ { keep = ($0 ~ /^\[(ColorEffects|Colors):/ || $0 == "[WM]") }
            keep { print }
            keep && $0 == "[WM]" { print wm_font }
        ' "$root/usr/share/color-schemes/$scheme.colors" | sed 's/^\[/\n[/'
    } | managed /etc/xdg/kdeglobals

    # --- kwinrc: effects, borders, Meta opens KRunner ---
    # Window corners: qdrnt Glass uses 22 px. The effect cuts the same corner, and draws the
    # same rim, on windows without our decoration (Zed, browsers, Electron).
    local plugins=() blur=() corners=() radius=16
    if $glass; then radius=22; fi
    if has_effect better_blur_dx; then
        plugins+=("better_blur_dxEnabled=true")
        # Until it is rebuilt for a new KWin, KWin's own blur stands in.
        ! effect_loads better_blur_dx || plugins+=("blurEnabled=false")
        blur=("[Effect-better-blur-dx]" "BlurDecorations=true" "BlurDocks=true" "BlurMenus=true"
              "BlurStrength=9" "Saturation=215" "Contrast=128" "Brightness=96" "ForceContrastParams=true"
              "RefractionStrength=0"
              "CornerRadius=$radius" "NoiseStrength=0"
              # Zed: its own blur region is off by the width of its shadow
              'WindowClasses=zen\nkwi\nkonsole\ncider\nsh.cider.cider\ndev.zed.Zed')
    fi
    if has_effect kwin4_effect_shapecorners; then
        plugins+=("kwin4_effect_shapecornersEnabled=true")
    fi
    if $glass && has_effect kwin4_effect_shapecorners; then
        # A rim lit from above, and a faint dark line around it
        corners=("[Round-Corners]" "Size=22" "InactiveCornerRadius=22" "UseSquircleShape=false"
                 "OutlineThickness=1" "InactiveOutlineThickness=1" "ActiveOutlineUsePalette=false"
                 "InactiveOutlineUsePalette=false" "ActiveOutlineUseCustom=true"
                 "InactiveOutlineUseCustom=true" "OutlineColor=255,255,255"
                 "InactiveOutlineColor=255,255,255" "ActiveOutlineAlpha=165" "InactiveOutlineAlpha=125"
                 "OutlineIsGradient=true" "InactiveOutlineIsGradient=true" "OutlineColor2=62,68,74"
                 "InactiveOutlineColor2=46,51,56" "OutlineGradientAngle=90"
                 "InactiveOutlineGradientAngle=90" "SecondOutlineThickness=0"
                 "InactiveSecondOutlineThickness=0" "OuterOutlineThickness=1"
                 "InactiveOuterOutlineThickness=1" "OuterOutlineColor=0,0,0"
                 "InactiveOuterOutlineColor=0,0,0" "ActiveOuterOutlineAlpha=90"
                 "InactiveOuterOutlineAlpha=60")
    elif has_effect kwin4_effect_shapecorners; then
        corners=("[Round-Corners]" "ActiveOutlinePalette=0" "ActiveOutlineUseCustom=false"
                 "ActiveOutlineUsePalette=true" "ActiveSecondOutlinePalette=4" "InactiveCornerRadius=16"
                 "InactiveOutlineThickness=0" "InactiveSecondOutlineThickness=0" "OutlineThickness=0"
                 "SecondOutlineThickness=0" "Size=16" "Squircleness=0.6" "UseSquircleShape=false")
    fi
    {
        printf '%s\n' "[ModifierOnlyShortcuts]" "Meta=org.kde.krunner,/App,,toggleDisplay"
        printf '\n%s\n' "[org.kde.kdecoration2]"
        printf '%s\n' "BorderSize=NoSides" "BorderSizeAuto=false"
        # The global theme sets it too, but only for those who apply it anew
        if $glass && [[ -d "$root/usr/share/kwin/tabbox/qdrnt-glass" ]]; then
            printf '\n%s\n%s\n' "[TabBox]" "LayoutName=qdrnt-glass"
        fi
        if ((${#plugins[@]})); then echo; printf '%s\n' "[Plugins]" "${plugins[@]}"; fi
        if ((${#blur[@]})); then echo; printf '%s\n' "${blur[@]}"; fi
        if ((${#corners[@]})); then echo; printf '%s\n' "${corners[@]}"; fi
    } | managed /etc/xdg/kwinrc

    # --- breezerc: no window outline; corners come from the effect ---
    {
        printf '%s\n' "[Common]" "OutlineEnabled=false" "OutlineIntensity=OutlineOff"
        if effect_loads kwin4_effect_shapecorners; then echo "RoundedCorners=false"; fi
    } | managed /etc/xdg/breezerc

    # --- qdrntrc: the effect draws the outline of qdrnt Glass's windows as well ---
    if $glass && effect_loads kwin4_effect_shapecorners; then
        printf '%s\n' "[Common]" "OutlineEnabled=false" | managed /etc/xdg/qdrntrc
    else
        unmanaged /etc/xdg/qdrntrc
    fi

    # --- Konsole: a default profile with qdrnt Glass's colours ---
    local profile=/usr/local/share/konsole/qdrnt.profile
    if has_pkg konsole && [[ -f "$root/usr/share/konsole/QdrntGlass.colorscheme" ]]; then
        printf '%s\n' "[Appearance]" "ColorScheme=QdrntGlass" "" \
            "[General]" "Name=qdrnt" "Parent=FALLBACK/" | managed "$profile"
        printf '%s\n' "[Desktop Entry]" "DefaultProfile=qdrnt.profile" | managed /etc/xdg/konsolerc
    else
        unmanaged /etc/xdg/konsolerc
        unmanaged "$profile"
    fi
}
