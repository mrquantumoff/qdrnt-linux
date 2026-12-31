#!/bin/bash
# Runs as root inside the freshly installed system. Prints one line per check and
# exits with 1 if any failed. Usage: check-installed.sh <user> <desktop> <package>...
set -u
user="$1" desktop="$2"
shift 2

failed=0
check() { # check <what> <command...>
    local out
    if out="$("${@:2}" 2>&1)"; then
        echo "ok   $1"
    else
        echo "FAIL $1"
        [[ -z "$out" ]] || tail -n 15 <<<"$out" | sed 's/^/       /'
        failed=1
    fi
}
has_pkg() { pacman -Qq "$1" &>/dev/null; }

packages_installed() { pacman -T "$@"; } # lists the missing ones
no_failed_units() { ! systemctl --failed --no-legend --plain | grep .; }
enabled() { [[ "$(systemctl is-enabled "$1")" == enabled ]]; }
default_shell() { [[ "$(getent passwd "$user" | cut -d: -f7)" == /bin/zsh ]]; }
zsh_theme() {
    local out
    out="$(runuser -l "$user" -c 'zsh -ic "echo theme=\$ZSH_THEME plugins=\$plugins"' 2>&1)"
    echo "$out"
    [[ "$out" == *"theme=duellj plugins=git sudo"* && "$out" != *"no such file"* ]]
}
home_owned() { ! find "/home/$user" ! -user "$user" | grep .; }
no_installer_left() { [[ ! -e /etc/calamares ]] && ! id qdrnt-aur && ! id liveuser; }
repo_signed() { pacman -Sy --noconfirm && pacman -Sw --noconfirm --cachedir /tmp seuil-git; }
snapshots() { snapper list | grep -q '[0-9]'; }
freetype_in_use() { ldd /usr/lib/libfontconfig.so.1 | grep -q 'libfreetype.so.6 => /usr/lib/glibc-hwcaps/'; }
defaults_applied() { grep -q ' /etc/profile.d/qdrnt-cargo.sh$' /var/lib/qdrnt/files; }

# Failed units only count once the boot is over.
timeout 180 systemctl is-system-running --wait >/dev/null

check "selected packages are installed" packages_installed "$@"
check "no failed units" no_failed_units
check "display manager runs" systemctl is-active display-manager.service
check "zsh is the user's shell" default_shell
check "zsh loads the qdrnt config" zsh_theme
check "the user owns their home" home_owned
check "installer cleaned up" no_installer_left
check "[qdrnt] works and its signatures verify" repo_signed
check "[qdrnt] uses qdrnt-mirrorlist" grep -qx "Include = /etc/pacman.d/qdrnt-mirrorlist" /etc/pacman.conf
check "snapper has snapshots" snapshots
check "qdrnt-settings is installed" has_pkg qdrnt-settings
check "qdrnt-settings applied its defaults" defaults_applied
check "qdrnt's FreeType is in use" freetype_in_use
# The VM has no TPM, so the EAC kernel must not be the default.
regular_kernel() { uname -r; [[ "$(uname -r)" != *-eac ]]; }
check "the regular kernel booted" regular_kernel
check "the recovery image is installed" test -s /boot/EFI/Linux/cachyos-recovery.efi.extra.d/root.addon.efi
for unit in pkgfile-update.timer btrfs-scrub@-.timer smartd.service paccache.timer snapper-timeline.timer apparmor.service; do
    check "$unit is enabled" enabled "$unit"
done

kwin_effect_current() {
    # A stale or missing effect would be rebuilt here, which prints lines.
    has_pkg kwin-effects-qdrnt || return 1
    [[ -z "$(/usr/lib/qdrnt/kwin-effects 2>&1)" ]]
}
flatpaks() { flatpak info --system com.spotify.Client && flatpak info --system org.waywallen.waywallen; }
check "Zen is the default browser" grep -qx 'x-scheme-handler/https=zen.desktop' /etc/xdg/mimeapps.list
check "Spotify and waywallen are installed" flatpaks
check "Spicetify is set up" grep -q "^current_theme *= marketplace" "/home/$user/.config/spicetify/config-xpui.ini"

if [[ "$desktop" == KDE-Desktop ]]; then
    check "qdrnt Glass is installed" has_pkg qdrnt-plasma
    check "the KWin effects match KWin" kwin_effect_current
    check "Better Blur is on by default" grep -q '^better_blur_dxEnabled=true' /etc/xdg/kwinrc
    check "Rounded Corners is on by default" grep -q '^kwin4_effect_shapecornersEnabled=true' /etc/xdg/kwinrc
    check "waywallen starts on login" test -e /etc/xdg/autostart/org.waywallen.waywallen.desktop
    check "Glass is the default look" grep -q '^ColorScheme=QdrntGlass' /etc/xdg/kdeglobals
fi
if [[ "$desktop" == Cosmic ]]; then
    applets() { flatpak info --system io.github.nwxnw.cosmic-ext-connected && (($(flatpak list --system --app --columns=origin | grep -c '^cosmic$') == 5)); }
    check "the COSMIC applets are installed" applets
fi
exit "$failed"
