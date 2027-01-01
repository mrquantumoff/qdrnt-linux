# qdrnt

qdrnt is a CachyOS live ISO plus a preconfigured installer. It is not a
separate distro: the installed system is plain CachyOS (`os-release` and
`lsb-release` stay CachyOS) with a set of apps and settings applied at install
time. Changes here affect new installs only. Existing installs are never
updated by qdrnt, except for the packages in the `[qdrnt]` repo.

## Layout

| Path | What |
|---|---|
| `archiso/` | Live ISO profile, a fork of [CachyOS-Live-ISO](https://github.com/CachyOS/CachyOS-Live-ISO) (remote `upstream`) |
| `calamares/` | Submodule: [mrquantumoff/cachyos-calamares](https://github.com/mrquantumoff/cachyos-calamares), branch `qdrnt` (tracks CachyOS `cachyos`) |
| `qdrnt-plasma/` | Submodule: [mrquantumoff/qdrnt-plasma](https://github.com/mrquantumoff/qdrnt-plasma), branch `main`, the qdrnt Glass Plasma theme, the default look of KDE installs. Packaged by `pkgbuilds/qdrnt-plasma/` for `[qdrnt]` and carried on the ISO as a package file |
| `pkgbuilds/qdrnt-calamares/` | Builds the installer package from the submodule's working tree |
| `pkgbuilds/qdrnt-freetype/` | FreeType with [clearstem](https://github.com/aurora-silicon/clearstem)'s stem darkening, a dependency of `qdrnt-settings`. The build scripts set it to the version of `freetype2`; if a patch no longer applies, the old version stays and the run fails. Also carried on the ISO as a package file |
| `repo/nvapp/` | [nvapp](https://github.com/raritytiks/nvapp), settings for NVIDIA graphics cards, built from the tag of its latest release for `[qdrnt]`. `publish-repo.sh` fills in the version. Not on the ISO |
| `repo/soloveyko-gpu/` | [Soloveyko](https://github.com/mrquantumoff/soloveyko) for `[qdrnt]`, built from the tag of its latest release as `soloveyko-gpu` (Vulkan), `soloveyko-cuda` and `soloveyko-cpu`. `publish-repo.sh` fills in the version. Not on the ISO |
| `scripts/build-packages.sh` | Builds `pkgbuilds/*` into `localrepo/` (the build-time `[qdrnt-local]` repo) |
| `scripts/publish-repo.sh`, `repo/aur-packages` | Builds `pkgbuilds/*`, the listed AUR packages (cloned from [VAUR](https://github.com/bflycomputer/vaur), or from the AUR for our own apps, marked `aur:`; Quadrant is `quadrant-bin`) and `quadrant-preview-bin`, Quadrant's newest preview or stable release, into the signed `[qdrnt]` repo and syncs it to the `qdrnt-repo` S3 bucket (RustFS); only packages with a version that is not published yet are built (`-git` ones when their upstream has new commits) |
| `.github/workflows/repo.yml` | Runs `publish-repo.sh` every day at midnight Istanbul time, and when Quadrant's or Soloveyko's release workflow or you start it |
| `scripts/lib-makepkg.sh` | Build user, portable makepkg flags and dependency install shared by both build scripts |
| `scripts/wsl-build.sh`, `scripts/wsl-build.ps1` | Builds the ISO in the `cachyos` WSL distro |

## Live ISO

- **Desktop:** KDE Plasma with qdrnt Glass, set up by the same packages as an
  installed system: `qdrnt-settings` (its pacman hook runs while the ISO is built)
  and `qdrnt-plasma`. `liveuser` is logged in automatically by the Plasma Login
  Manager (`etc/plasmalogin.conf.d/autologin.conf`).
- **KWin effects:** `kwin-effects-qdrnt` comes with `qdrnt-plasma`, which depends on it.
  It includes Better Blur DX and Rounded Corners. `qdrnt-kwin-effects.service`, which rebuilds it, is masked.
- **Plasma live tweaks** (`etc/skel/.config/`): no screen lock, screen-off, suspend,
  wallet or file indexing, and KWin takes the keyboard layout from locale1, which
  Calamares sets. The files in `var/lib/qdrnt/done/` tell `qdrnt-settings` to leave
  out its disk maintenance. There is no waywallen, its daemon is a Flatpak.
- **Dock:** pins only the essentials: "Install qdrnt", Zen, Dolphin, kwi and System
  Settings. `plasma-layout.js` tells the ISO from an installed system, which pins
  all of its apps, by `/usr/local/share/applications/qdrnt-install.desktop`.
- **Included:** Zen (no Firefox), zsh with oh-my-zsh (`qdrnt.zsh`, no
  `cachyos-zsh-config`), Inter (the default font), Fira fonts, and gparted.
- **Not included:** CUDA, Proton VPN and Proton Mail, the office suites, and
  gaming packages. Those are only installed onto the target system.
- **ISO naming:** file `qdrnt-desktop-linux-<date>.iso`, volume label
  `QDRNT_<yyyymm>`, and qdrnt boot menu titles.
- **Keyring refresh:** `qdrnt-refresh-keyring` runs before Calamares starts. It
  syncs the clock over NTP, rebuilds `/etc/pacman.d/gnupg`, installs the latest
  `archlinux-keyring` and `cachyos-keyring`, and re-populates the keys. It
  retries up to 3 times.
- **Installer:** `qdrnt-calamares` is built into the ISO. `calamares-online.sh`
  no longer installs `cachyos-calamares` (formerly `-next`) at launch, which would replace
  the qdrnt configuration.
- **Installer look:** `pkexec-wrapper` passes the live user's Plasma settings on, so
  Calamares, which runs as root, gets the same style, colours, icons and fonts. Its
  branding has no colours of its own.

## Installed system (set in `calamares/`)

- **Desktops:** KDE Plasma (default) or COSMIC. All other desktops are
  removed.
- **Shell:** zsh with oh-my-zsh (`qdrnt.zsh`, `oh-my-zsh-git`,
  `zsh-autosuggestions`, `zsh-syntax-highlighting`, `zsh-completions`, `fzf`,
  `pkgfile`). Fish and `cachyos-zsh-config` are removed so package updates
  never overwrite `/etc/skel/.zshrc`. zsh is also the default for users added
  later (`/etc/default/useradd`).
- **Package groups** (shown in the installer, all selected by default):
  - **qdrnt applications:** zen-browser-bin, cider, telegram-desktop, discord,
    zed, paru, proton-pass, proton-vpn-gtk-app, protonmail-bridge, obs-studio,
    gpu-screen-recorder with gpu-screen-recorder-ui, flatpak with flatseal,
    cosmic-store, kdeconnect, localsend, tailscale, solaar,
    profile-sync-daemon, btrfs-assistant, cachyos-recovery, cachy-update,
    bpftune-git, dmemcg-booster, r-quick-share, dbeaver, github-cli, rustup,
    wl-clipboard, and the Fira fonts (ttf-fira-code,
    ttf-firacode-nerd, ttf-fira-mono, ttf-fira-sans, otf-fira-mono,
    otf-fira-sans, otf-firamono-nerd)
  - **qdrnt creative:** gimp, krita, kdenlive, audacity, mpv
  - **qdrnt office:** tokamak-office, euro-office-bin, libreoffice-fresh
  - **qdrnt containers:** docker, docker-compose, docker-buildx, distrobox
  - **qdrnt virtualization:** libvirt, qemu-desktop, virt-manager, dnsmasq,
    edk2-ovmf, swtpm
  - **qdrnt gaming:** cachyos-gaming-meta, cachyos-gaming-applications,
    epic-games-launcher-bin, heroic-games-launcher, protonplus, mangohud with
    lib32-mangohud, goverlay
  - **qdrnt CUDA (opt-in, unselected by default):** cuda, cudnn
  - **KDE-Desktop** adds okular, dolphin-plugins, discover, kup, kwi,
    plasma-vault, plasma-foreground-booster and papirus-icon-theme, and drops
    `cachyos-kde-settings` (its `/etc/skel` configs would override the
    qdrnt KDE defaults below).
- **pacstrap:** `sudo-rs` replaces `sudo` (it provides and conflicts with
  `sudo`), and `apparmor` + `apparmor.d` are always installed. On Btrfs roots,
  `cachyos-snapper-support`, `snapper`, `snap-pac` and `btrfs-assistant` are
  always installed (alongside `limine-snapper-sync`, `grub-btrfs-support` or
  `refind-btrfs` for those bootloaders).
- **AppArmor:** `bootloader.conf` `kernelParams` and `grubcfg.conf`
  `kernel_params` add `lsm=landlock,lockdown,yama,integrity,apparmor,bpf`.
  `qdrnt-eac` drops any inherited `lsm=` and writes CachyOS's EAC list, so
  AppArmor stays off on the EAC entry only.
- **The "Firefox and language package" group is removed.**
- **Zsh plugins page** (`packagechooser@zshplugins`, legacy method): the
  selection reaches `qdrnt-setup` as `${gs[packagechooser_zshplugins]}`,
  and it becomes the `plugins=(...)` line in `~/.zshrc`. The fork patches
  packagechooser so multi-select toggles on click and `default` can be a
  list.
- **System defaults:** `pkgbuilds/qdrnt-settings/`, installed by `qdrnt-setup`
  from `[qdrnt]`, or else the copy on the ISO. Its pacman hook runs
  `/usr/lib/qdrnt/apply`, which writes the files that depend on what is
  installed (KDE, browser, MangoHud, `/etc/profile.d`) and turns on scrub,
  smartd and paccache. `managed.sh` records a hash per written file, so edited
  files are left alone. `qdrnt-aur` runs `apply` once more at the end, because
  the waywallen Flatpak has no pacman hook. The live ISO has the package installed
  too.
- **FreeType:** `qdrnt-freetype` doesn't replace `freetype2`, because pacman would ask
  about the conflict, and an update with `--noconfirm` would fail. Its library is linked into
  `/usr/lib/glibc-hwcaps/x86-64-v2`, which the loader searches first, also for Qt's
  `RUNPATH`. A pacman hook keeps the link only while the stock library has the same
  version, so an update of `freetype2` always takes effect. `check-packages.py` then
  fails until `publish-repo.sh`, which builds `qdrnt-freetype` for the new version, has run. 32-bit programs and apps that bundle FreeType
  don't use it, nor do CPUs older than x86-64-v2.
  Flatpaks get a build without bzip2, which their runtimes lack under that name, through the
  unmanaged extension `org.freedesktop.Platform.GL.host`, whose `lib` comes before the runtime's.
  `select` links it in `/var/lib/flatpak/extension`, unless the user has one of their own.
  It can be newer or older than the runtime's FreeType.
  Qt Quick draws text from distance fields when the screen is scaled, so FreeType's darkening
  is lost. `QT_DF_*` lowers the threshold instead. The values were fitted to the ink of
  FreeType's text at the same physical size (Inter, 8 to 36 pt at 1x and 1.75x), and have to be
  fitted again when the curve changes.
  `0006-clearstem-macos-mode.patch` is the FreeType part of a clearstem draft
  (https://github.com/aurora-silicon/clearstem/pull/13), turned on by `CLEARSTEM_MODE=macos`.
  Its Cairo and GTK parts are left out, as they need our own builds of both.
  Qt Widgets apps do use FreeType, with the unscaled size and the display scale as a transform.
  `0005-Darken-for-the-transformed-size.patch` darkens for the product of both, else their text
  gets too heavy.
- **KWin effects:** `/usr/lib/qdrnt/kwin-effects` compares the KWin version in
  the effect's plugin metadata with the installed one, and rebuilds the effect
  with `/usr/lib/qdrnt/aur-install`. A build that fails is not tried again until
  KWin or the theme changes. `kwin-effects-qdrnt`, the effects of qdrnt Glass with
  Better Blur DX and Rounded Corners, is a package of `[qdrnt]` that `qdrnt-plasma` depends on.
  The last two are built from pinned upstream sources. If one doesn't build for a new KWin,
  the package goes without it: to add it again, update the pin and raise the version. It has the
  theme's version, and KWin's in its `pkgrel`: the repo publishes it again for each
  KWin, once all of CachyOS's repos have that KWin, so it is never ahead of a computer. Only while the repo has none for the installed KWin is it built here, from
  `/usr/share/qdrnt/kwin-effects` in `qdrnt-plasma`. KWin's own effects
  are never turned off for it in `kwinrc`: `qdrnt_motion` and `qdrnt_veil` unload
  them while they run, so they are back whenever ours do not load. `blurEnabled`
  is only `false` while Better Blur is built for the installed KWin. `qdrnt-plasma`
  itself is published again for each Qt version, with the version in its
  `pkgrel`.
- **The `qdrnt-setup` post-install script:**
  - Enables `docker.socket` and adds the user to the `docker` group. The group
    is also created up front in `users.conf`.
  - If an NVIDIA display controller is present (PCI vendor `0x10de`) and
    Docker is installed, installs `nvidia-container-toolkit` and runs
    `nvidia-ctk runtime configure`. (`cuda` and `cudnn` are opt-in via the
    **qdrnt CUDA** netinstall group.)
  - If the display controller is NVIDIA and its driver is installed (something
    provides `nvidia-utils`), installs `nvapp` from `[qdrnt]`. Cards on nouveau
    are skipped, because `nvapp` would pull in the driver.
  - Enables `libvirtd.socket`, autostarts the default network, adds the user
    to `libvirt` and `kvm`, and allows `virbr0` in ufw (in `qdrnt-setup`, since
    the ufw step itself is now gucc's native `enable-ufw`).
  - Adds the Flathub remote system-wide, installs Spotify (`com.spotify.Client`),
    and on COSMIC installs five COSMIC applets from System76's Flatpak remote.
  - Enables `tailscaled`, opens LocalSend's port 53317 in ufw, and enables
    `psd.service` globally.
  - Enables `snapper-timeline.timer`, `snapper-cleanup.timer` and (when
    installed) `limine-snapper-sync.service`.
  - Enables `apparmor.service`, `bpftune.service`,
    `dmemcg-booster-system.service`, and globally `dmemcg-booster-user.service`
    and `arch-update.timer`.
  - Writes `~/.config/MangoHud/MangoHud.conf` when `mangohud` is installed.
- **AUR at install time:** `src/scripts/qdrnt-aur` (from
  `shellprocess@qdrnt_setup`) installs from `[qdrnt]`, or builds from VAUR (`audioclock` from the AUR) when the repo
  can't provide them, `audioclock`, `seuil-git`, `zapfast-bin`,
  `gearshift-git`, `spicetify-cli` (and installs Spicetify Marketplace plus the
  latest `beautiful-lyrics` and `spicy-lyrics` extensions for the user's
  Flatpak Spotify), `waywallen-display`. When `kwin` is
  installed it installs `qdrnt-plasma` and `kwin-effects-qdrnt` from `[qdrnt]`, or else the copies on the ISO.
  Builds run in the target as a temporary `qdrnt-aur` user. Make
  dependencies it installs are removed again. Split packages are picked by
  desktop: `plasma-wallpaper-waywallen` with `plasma-workspace`. It also installs
  `org.waywallen.waywallen` from Flathub. Only the theme and its effects are carried on the ISO.
- **KDE defaults:** `kde.sh` in `qdrnt-settings` runs when `plasma-workspace` is
  installed. It writes the `org.qdrnt.desktop`
  look-and-feel package to `/usr/local/share/plasma/look-and-feel/` and sets it
  as `LookAndFeelPackage` in `/etc/xdg/kdeglobals`. Its `contents/defaults`
  (those of qdrnt Glass; Breeze Dark and Papirus-Dark if `qdrnt-plasma` is missing) is copied to
  `~/.config/kdedefaults` at login, which comes before `/etc/xdg` in
  `XDG_CONFIG_DIRS`. Its layout script builds the top bar and dock for users
  without a panel layout, and switches the wallpaper to `org.waywallen.kde`
  only if `plasma-wallpaper-waywallen` was built and the Flatpak daemon is
  installed. Then it also autostarts the daemon on KDE
  (`/etc/xdg/autostart/org.waywallen.waywallen.desktop` running
  `/usr/lib/qdrnt/waywallen-daemon`), since the plugin only shows what
  the daemon sends. `/etc/xdg/kdeglobals` also
  carries the fonts, the accent colour from the wallpaper and the Breeze Dark
  colour groups. `/etc/xdg/kwinrc` and `breezerc` carry the effect settings,
  borders and Meta-for-KRunner. Effect keys are only written for the effects
  that were built.
- **Extra repos:** `shellprocess@qdrnt_repos` (`src/scripts/qdrnt-repos`)
  runs after chwd and before `packages@online`. It adds `[qdrnt]`
  (`src/scripts/qdrnt-repo.asc`, fingerprint
  `D9F8B0DCFE15DE45850A12C7B800BF67068EFFD4`) and `[cidercollective]` to
  the target `pacman.conf` and imports the bundled keys
  (`src/scripts/cider-repo.asc`, fingerprint
  `A0CD6B993438E22634450CDD2A236C3F42A61682`) so Cider can be installed.
  It then installs `qdrnt-mirrorlist` (`pkgbuilds/qdrnt-mirrorlist/`) and
  replaces the `Server` of `[qdrnt]` with an `Include` of
  `/etc/pacman.d/qdrnt-mirrorlist`. If that install fails, the `Server` stays.
- **Easy Anti-Cheat:** on UEFI with systemd-boot, Limine or rEFInd, `pacstrap`
  adds `linux-cachyos-eac`, `systemd-boot-cachyos-signed`,
  `cachyos-eac-signing-key`, `sbctl`, `sbsigntools`, `tpm2-tools`
  (`linux-cachyos-eac-zfs` on ZFS). `src/scripts/qdrnt-eac` runs after chwd and
  `bootloader-post-setup`. It installs the EAC NVIDIA/r8125 module packages,
  writes `$ESP/loader/entries/cachyos-eac.conf` from the bootloader's kernel
  command line plus CachyOS's EAC options, and makes it the default
  (systemd-boot: `loader.conf`; Limine/rEFInd: a "CachyOS EAC" firmware entry
  to `\EFI\cachyos-eac\systemd-bootx64.efi` first in BootOrder, plus a
  chainload entry back to Limine/rEFInd). Paths and labels match
  `eac-setup` from cachyos-settings, so `sudo eac-setup` later only enrolls the
  Secure Boot keys and signs the normal kernels. Not the default without TPM
  2.0, IOMMU, an EAC NVIDIA build, or with other DKMS modules installed.
- **Firewall:** CachyOS's ufw step opens KDE Connect automatically, because
  kdeconnect is installed.
- **Netinstall list:** read only from the bundled file, so it never pulls
  CachyOS's live list from GitHub.
- **multilib:** enabled on the target (the installer copies `pacman-more.conf`,
  and `qdrnt-setup` re-enables it if it is ever commented out).

## Build

On Windows, using the `cachyos` WSL distro:

```powershell
git submodule update --init
.\scripts\wsl-build.ps1        # ISO and checksums land in .\out
```

- `wsl-build.sh` runs as root in WSL and runs `pacman -Syu` on the WSL distro
  to install archiso and the build tools.
- It copies the repo to `/var/tmp/qdrnt-build/src`, restores file modes and
  symlinks from the git index, builds `qdrnt-calamares` into `localrepo/`, runs
  `buildiso.sh -p desktop`, and copies the results back to `out/`.

Add `QDRNT_DOCKER=1` (in WSL: `sudo QDRNT_DOCKER=1 scripts/wsl-build.sh`) to
build in a clean `cachyos/cachyos` container instead of on the WSL system. This
is the same path CI uses, and it leaves the WSL packages alone.

On a native Arch or CachyOS host:

```sh
sudo scripts/build-packages.sh && sudo ./buildiso.sh -p desktop
```

## Checks

- `scripts/check-packages.py` (`check-packages.yml`, daily) looks up every
  package the ISO and the installer ask for. The installer skips a missing
  optional package without failing, so nothing else would notice. It also
  compares the published version of `qdrnt-freetype` with `freetype2`.
- `tests/iso/test-iso.py <iso>` boots an ISO in QEMU, runs its own Calamares
  jobs without the pages (`tests/iso/guest/main.py` presets the choices), boots
  the result and runs `tests/iso/guest/check-installed.sh` in it. It needs KVM
  and OVMF. The pages themselves are not tested.

## Monthly releases

`.github/workflows/monthly-iso.yml` runs at 04:00 UTC on the 1st of each month
and can also be started by hand (Actions, then "Run workflow"). It builds in a
privileged `cachyos/cachyos` container (`scripts/ci-build.sh`) and publishes a
GitHub release tagged `vYYYY.MM.DD`. Before that, the ISO must pass the install
test with KDE and COSMIC, and `scripts/sign-iso.sh` signs it with the
`ISO_GPG_KEY` secret (public key: `keys/qdrnt-iso.asc`). GitHub caps release assets at 2 GiB, so
the ISO is uploaded as `.partNN` pieces plus a `.sha256` of the whole ISO.
Rebuild it with `cat *.iso.part* > qdrnt.iso`. When the SourceForge secrets are
set, the whole ISO is also uploaded there and linked from the release notes. Last,
`scripts/publish-iso.sh` puts it into the `qdrnt-repo` bucket as `qdrnt-latest.iso`
(plus `.sha256` and `.sig`), over the previous one. `publish-repo.sh` only touches
`x86_64/` there.

## Updating from upstream

- **Live ISO:** `git fetch upstream && git merge upstream/master`. Expect
  conflicts in `packages_desktop.x86_64` and `util-iso.sh`.
- **Installer:** in `calamares/`, run `git fetch upstream && git merge
  upstream/cachyos` (CachyOS's default branch; `cachyos-dev` is no longer
  updated). Add the remote first with `git remote add upstream
  https://github.com/CachyOS/cachyos-calamares`. Then push to the fork and
  commit the new submodule pointer here.
- **Installer package:** compare `pkgbuilds/qdrnt-calamares/PKGBUILD` against
  CachyOS-PKGBUILDS `cachyos-calamares/PKGBUILD` for dependency changes.

## Ideas not done yet

- **More apps:** vesktop (Discord with working Wayland screen share) and
  podman-desktop.
