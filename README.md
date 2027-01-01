# qdrnt

qdrnt is a CachyOS live ISO with a preconfigured installer. The system it
installs is ordinary CachyOS: it uses the CachyOS repos (plus Cider's repo and a small `[qdrnt]` repo), CachyOS updates, and
CachyOS `os-release`/`lsb-release`. qdrnt changes only what is on the ISO and
what the installer sets up on day one.

It is built from [CachyOS-Live-ISO](https://github.com/CachyOS/CachyOS-Live-ISO)
and a fork of [cachyos-calamares](https://github.com/CachyOS/cachyos-calamares)
([mrquantumoff/cachyos-calamares](https://github.com/mrquantumoff/cachyos-calamares),
branch `qdrnt`, included here as the `calamares/` submodule).

**Download:** see [Releases](https://github.com/mrquantumoff/qdrnt-linux/releases).
A new ISO is built automatically on the 1st of every month. The newest one is always at
<https://s3.usequadrant.dev/qdrnt-repo/qdrnt-latest.iso> (with
[`.sha256`](https://s3.usequadrant.dev/qdrnt-repo/qdrnt-latest.iso.sha256) and
[`.sig`](https://s3.usequadrant.dev/qdrnt-repo/qdrnt-latest.iso.sig)).

**Verify:** ISOs from v2026.12.31 on are signed with
[`keys/qdrnt-iso.asc`](keys/qdrnt-iso.asc), fingerprint
`FC0CEBDB9B2FD4E29D10EB3EDC86F0C14C2E17B6`:

```sh
gpg --import keys/qdrnt-iso.asc
gpg --verify qdrnt-desktop-linux-<date>.iso.sig qdrnt-desktop-linux-<date>.iso
```

## Differences from the stock CachyOS ISO

### Live session

| | CachyOS | qdrnt |
|---|---|---|
| Desktop | KDE Plasma, CachyOS look | KDE Plasma with **[qdrnt Glass](https://github.com/mrquantumoff/qdrnt-plasma)**: the same look and top bar as an installed system, with its KWin effects, Better Blur DX and Rounded Corners included |
| Browser | Firefox | **Zen** |
| Live shell | bash, plus fish config | **zsh**: oh-my-zsh with the **duellj** theme, autosuggestions, syntax highlighting |
| Fonts | Noto, DejaVu, Liberation… | Same, plus **Inter**, the default font, and **Fira** (Code, Mono, Sans, Nerd) |
| Idle / lock | Plasma defaults | **Screen-off and suspend disabled**, so the live session never sleeps |
| Dock | – | **"Install qdrnt"**, Zen, Dolphin, kwi, System Settings |
| Installer look | CachyOS colours | Follows the desktop's theme |
| Installer source | Downloads `cachyos-calamares-next` from the repo when launched | **Built into the ISO** (`qdrnt-calamares`, from the submodule), so it can't be swapped out |
| Keyring | Re-initialised before the installer | `qdrnt-refresh-keyring`: **waits for NTP sync first**, rebuilds the keyring, installs the newest keyring packages, retries 3× |
| ISO name / label / boot menu | `cachyos-…`, `COS_…`, "CachyOS" | `qdrnt-…`, `QDRNT_…`, "qdrnt" |

### Installer

| | CachyOS | qdrnt |
|---|---|---|
| Desktop choices | ~17 desktops and window managers, KDE is the default | **KDE Plasma (default)** and **COSMIC** only |
| Package list | Downloaded from CachyOS's GitHub at install time | **Bundled** with the installer (reproducible) |
| User shell | fish | **zsh** (also the default for users added later) |
| sudo | `sudo` | **`sudo-rs`** (the Rust rewrite, same sudoers files) |
| AppArmor | Not installed | **`apparmor` + `apparmor.d`** installed and enabled on the regular boot entries (`lsm=` includes `apparmor`). The EAC entry keeps CachyOS's own `lsm=` without it |
| KDE Plasma look | CachyOS KDE settings (Nord, Capitaine cursors) | **[qdrnt Glass](https://github.com/mrquantumoff/qdrnt-plasma)** (carried on the ISO): colours that follow the wallpaper, frosted windows, a Quadrant splash screen, Papirus icons, the Inter font, a top bar with a centred clock and a floating dock, waywallen wallpaper, Better Blur DX and Rounded Corners |
| Shell setup | powerlevel10k prompt | **oh-my-zsh + duellj** theme, zsh-autosuggestions, zsh-syntax-highlighting, and a new **"Zsh plugins" page** to pick oh-my-zsh plugins |
| Browser | Firefox + language pack | **Zen**, set as the default browser |
| Extra repos | – | **[cidercollective]** (Cider) and **[qdrnt]** (prebuilt AUR packages from the malware-reviewed [VAUR](https://github.com/bflycomputer/vaur), updated daily), with their signing keys bundled |
| Groups | No `docker` or `libvirt` setup | User is added to **`docker`**, **`libvirt`** and **`kvm`** |
| Multilib | Enabled | Enabled, and **re-checked** after install |
| Kernels | `linux-cachyos`, `linux-cachyos-lts` | Same, plus the CachyOS-signed **Easy Anti-Cheat kernel** (`linux-cachyos-eac`), the **default boot entry** (systemd-boot, Limine, rEFInd on UEFI) |

Extra package groups, all selected by default (you can untick them):

- **qdrnt applications:** Zen, Cider, Telegram, Discord, Zed, paru, Proton
  Pass, Proton VPN, Proton Mail Bridge, OBS Studio, GPU Screen Recorder + UI,
  Flatpak + Flatseal, COSMIC Store, KDE Connect, LocalSend, Quick Share
  (`r-quick-share`), Tailscale, Solaar, profile-sync-daemon, Btrfs Assistant,
  CachyOS Recovery, cachy-update, bpftune, dmemcg-booster, DBeaver, GitHub
  CLI, rustup, wl-clipboard, Fira fonts
- **qdrnt creative:** GIMP, Krita, Kdenlive, Audacity, mpv
- **qdrnt office:** [Tokamak Office](https://tokam.ac) (`tokamak-office`, with a LibreOffice 26.2
  of its own as the engine), Euro-Office (`euro-office-bin`), LibreOffice Fresh
- **qdrnt containers:** Docker (+ compose, buildx), Distrobox
- **qdrnt virtualization:** libvirt, QEMU (`qemu-desktop`), virt-manager,
  dnsmasq, OVMF (UEFI guests), swtpm (TPM for Windows 11 guests)
- **qdrnt gaming:** `cachyos-gaming-meta`, `cachyos-gaming-applications`, Epic
  Games Launcher, Heroic, ProtonPlus, MangoHud (+ lib32), GOverlay
- **qdrnt CUDA (opt-in, unselected by default):** CUDA and cuDNN

The KDE Plasma desktop choice also installs Okular, Dolphin plugins, Discover,
Kup, Plasma Vault, Plasma Foreground Booster, the kwi terminal and the Papirus
icons. It no longer installs `cachyos-kde-settings` or `cachy-update` (now in
qdrnt applications).

Post-install setup (`qdrnt-setup`):

- **Docker:** enables `docker.socket` and adds the new user to the `docker`
  group.
- **libvirt:** enables `libvirtd.socket`, autostarts the `default` NAT
  network, and adds the user to `libvirt` and `kvm`. It also lets traffic through
  `virbr0` in ufw, so guests get DHCP and NAT.
- **zsh:** writes `~/.zshrc` (and `/etc/skel/.zshrc`) with the plugins picked
  on the "Zsh plugins" page. Edit the `plugins=(...)` line later to change
  them. The rest comes from `/usr/share/qdrnt/qdrnt.zsh`.
- **NVIDIA GPU detected:** installs [nvapp](https://github.com/raritytiks/nvapp)
  (low latency, frame limit, DLSS, displays and tuning) from the `[qdrnt]` repo
  if the card uses NVIDIA's own driver. If Docker is installed, installs
  `nvidia-container-toolkit` and configures Docker to use it. **CUDA** and
  **cuDNN** are opt-in via the **qdrnt CUDA** package group.
- **Flatpak:** adds the **Flathub** remote system-wide and installs **Spotify**
  (`com.spotify.Client`). On COSMIC, installs the Caffeine, Cargo Watch,
  Dynamic Island, Clip Keep and Connected applets from System76's COSMIC remote.
- **Tailscale / LocalSend / psd:** enables `tailscaled`, opens LocalSend's
  port (53317 tcp+udp) in ufw, and enables `psd.service` for all users.
- **Snapshots:** on Btrfs installs, installs `cachyos-snapper-support`,
  `snapper`, `snap-pac` and `btrfs-assistant` (plus `limine-snapper-sync`,
  `grub-btrfs-support` or `refind-btrfs` per bootloader) and enables
  `snapper-timeline.timer`, `snapper-cleanup.timer` and
  `limine-snapper-sync.service`.
- **AppArmor / tuning / updates:** enables `apparmor.service` (with
  `apparmor.d` profiles), `bpftune.service`, `dmemcg-booster-system.service`
  (plus the user service for everyone) and cachy-update's `arch-update.timer`
  for everyone.
- **MangoHud:** writes `~/.config/MangoHud/MangoHud.conf` (top-right
  HUD in Inter with GPU/CPU/RAM/FPS stats).
- **AUR packages (`qdrnt-aur`):** installs `audioclock`, `seuil-git`
  (its user service enabled for everyone), `zapfast-bin`,
  `gearshift-git`, `spicetify-cli` (with Spicetify Marketplace plus the latest
  `beautiful-lyrics` and `spicy-lyrics` extensions configured and applied for
  the user's Flatpak Spotify) and
  `waywallen-display` from the `[qdrnt]` repo, so pacman keeps them updated;
  if the repo is unavailable they are built from [VAUR](https://github.com/bflycomputer/vaur), the malware-reviewed copy of the AUR, during the install (`audioclock`, qdrnt's own app, from the AUR). The waywallen plugin matches the
  desktop: `plasma-wallpaper-waywallen` on KDE, the layer-shell display on
  COSMIC. On KDE it also installs the `qdrnt-plasma` theme with its
  `kwin-effects-qdrnt` KWin effects, which include Better Blur DX and Rounded Corners. The waywallen daemon comes
  from Flathub. A failed build is skipped.
- **System defaults (`qdrnt-settings`):** see below.
- **Firewall:** KDE Connect ports are opened by CachyOS's standard ufw step.
- **Recovery:** puts CachyOS's recovery image in the boot menu (not with rEFInd).
- **Easy Anti-Cheat (`qdrnt-eac`):** see below.

### System defaults (`qdrnt-settings`)

The defaults live in a package in the `[qdrnt]` repo, so fixes reach existing
installs with normal updates. The installer adds it. On a system installed
before it existed, run:

```sh
sudo pacman -Syu qdrnt-settings
```

It sets up, for the packages that are installed:

- **KDE Plasma:** the `org.qdrnt.desktop` global theme. Every user gets qdrnt
  Glass (Breeze Dark without it), an accent colour from the wallpaper, Inter
  and FiraCode Nerd (monospace) as the fonts, kwi as the terminal, qdrnt Glass colours in
  Konsole, no window side borders, and Meta opening KRunner. The panel layout is a translucent, floating 40 px top bar (pager,
  app menu, centred clock, tray, logout) and a floating dock that moves out of
  the way of windows (Kickoff on Meta+A and pinned apps). The desktop uses the
  waywallen wallpaper (its daemon starts on login), Better Blur DX, and Rounded Corners
  with a thin outline around windows, each only when it is installed.
- **Heavier text (`qdrnt-freetype`):** FreeType with stem darkening from
  [clearstem](https://github.com/aurora-silicon/clearstem), so text looks closer to macOS.
  It is as thick as measured there, at all sizes, but light text gets no extra weight as it does on macOS.
  It is loaded instead of the stock library while both are the same version, and
  `freetype2` stays installed. Flatpaks load it too, and Qt Quick apps such as System
  Settings get the same weight at scales other than 100% from Qt's own settings.
  Chromium, Electron and other apps with a FreeType of their own don't use it. To turn it off, run
  `sudo mkdir -p /etc/environment.d && sudo ln -s /dev/null /etc/environment.d/10-qdrnt-freetype.conf`
  and log in again.
- **Apple's font names:** apps and websites that ask for Menlo, Monaco or SF Mono get
  FiraCode Nerd, those that ask for `-apple-system` get Inter, and Helvetica Neue
  becomes Nimbus Sans. The real fonts are used when they are installed.
- **Everything else:** the zsh config, Zen as the default browser, the MangoHud
  config for new users, `~/.cargo/bin` on `PATH`, and virt-manager's system
  connection.
- **Disk maintenance:** a monthly Btrfs scrub, SMART monitoring (`smartd`) and a
  weekly cleanup of the package cache. Each is turned on once, so it stays off
  if you disable it. A failing drive shows up in `journalctl -u smartd`.
- **KWin effects after updates:** KWin only loads effects built for its exact
  version. `[qdrnt]` has them for each KWin within a day of all CachyOS repos having it, in one
  package: `kwin-effects-qdrnt`, with the effects of qdrnt Glass, Better Blur DX and
  Rounded Corners. It replaces the AUR packages of the last two. If the repo is behind after
  a KWin update, `qdrnt-kwin-effects.service` builds it in the background. Log out and in once to load them. Until they are
  rebuilt, KWin's own blur and animations stand in. To turn the rebuilds off, run
  `sudo systemctl mask qdrnt-kwin-effects.service`.

These are system defaults, so anything changed in System Settings wins. A file
you edit in `/etc` is never overwritten: the new default goes to
`/var/lib/qdrnt/new/`. Files that were there before the package are kept in
`/var/lib/qdrnt/replaced/`. Removing the package removes its defaults and puts
those files back.

### Repo mirrors (`qdrnt-mirrorlist`)

The servers of the `[qdrnt]` repo are listed in `/etc/pacman.d/qdrnt-mirrorlist`,
which the `qdrnt-mirrorlist` package owns. New installs use it. To switch an
older one, run:

```sh
sudo pacman -Syu qdrnt-mirrorlist &&
  sudo sed -i 's|^Server = https://s3\.usequadrant\.dev/qdrnt-repo/.*|Include = /etc/pacman.d/qdrnt-mirrorlist|' /etc/pacman.conf
```

To remove the package, first put a `Server` line back: pacman does not run when
an included file is missing.

### Easy Anti-Cheat kernel

On UEFI with systemd-boot, Limine or rEFInd, the installer adds
[CachyOS's EAC setup](https://wiki.cachyos.org/configuration/easy_anti_cheat/)
next to the regular kernels: `linux-cachyos-eac`, the CachyOS-signed
systemd-boot, `cachyos-eac-signing-key`, `sbctl` and the EAC builds of the
installed NVIDIA (open / 580xx), ZFS and r8125 modules. It writes the
**"CachyOS (EAC)"** entry the same way `eac-setup` does and makes it the
default:

- **systemd-boot:** `cachyos-eac.conf` becomes the `default` in
  `loader.conf`. The other kernels stay in the menu.
- **Limine / rEFInd:** EAC only passes when booted through the CachyOS-signed
  systemd-boot, so it gets its own firmware entry ("CachyOS EAC") placed first
  in the boot order. Its menu boots EAC after 3 seconds and has an entry that
  chains to Limine/rEFInd for the other kernels and snapshots.

The entry is added but **not** made the default when the EAC kernel can't
serve the machine: no TPM 2.0, IOMMU off, an NVIDIA GPU without an EAC driver
build, or other DKMS modules (they don't load in the EAC kernel). GRUB and
BIOS installs don't get the EAC kernel from the installer. On UEFI with GRUB,
`sudo eac-setup` can add it later (experimental); BIOS is not supported.

EAC games also need Secure Boot with the CachyOS EAC CA enrolled. That needs
the firmware in Setup Mode, so it can't happen in the installer. After the
first boot, run `sudo eac-setup` (it reuses the entry and packages above),
enable Secure Boot, and check with `sudo eac-status`. `eac-setup` sets the
Limine/rEFInd EAC menu timeout to 0; the firmware boot menu still reaches
Limine/rEFInd.

The **"Zsh plugins" page** lists about 30 built-in oh-my-zsh plugins, with
16 ticked by default: git, sudo, history-substring-search,
command-not-found, fzf, extract, colored-man-pages, copypath, copyfile,
copybuffer, dirhistory, archlinux, systemd, docker, docker-compose and
aliases. The others, such as z, web-search, ssh-agent, gh, kubectl and
vi-mode, are optional. Clicking an item toggles it. The fork's package
chooser was patched for this: multi-select pages toggle on click and
`default` accepts a list.

Everything else is unchanged: the regular kernels, bootloader choice, chwd driver
detection, btrfs layout and snapshot, Plymouth, ufw, and the CachyOS repos and
mirrors.

The live ISO does **not** carry CUDA, the Proton VPN/Mail apps, the office
suites or the gaming packages. Those are installed only onto the target
system.

## Building

### Windows (CachyOS WSL)

```powershell
git clone --recurse-submodules https://github.com/mrquantumoff/qdrnt-linux
cd qdrnt-linux
.\scripts\wsl-build.ps1        # ISO + checksums in .\out
```

This runs `scripts/wsl-build.sh` as root in the `cachyos` WSL distro. The
script copies the repo onto the Linux filesystem, restoring file modes and
symlinks that the Windows checkout loses. It then builds `qdrnt-calamares` into
`localrepo/`, runs `buildiso.sh -p desktop`, and copies the results back to
`out/`.

To build in a clean `cachyos/cachyos` container instead of on the WSL system
itself (the same path CI uses), set `QDRNT_DOCKER=1`:

```sh
sudo QDRNT_DOCKER=1 scripts/wsl-build.sh
```

### CachyOS host

```sh
sudo pacman -S --needed archiso mkinitcpio-archiso squashfs-tools grub git rsync base-devel
git submodule update --init
sudo scripts/build-packages.sh
sudo ./buildiso.sh -p desktop
```

On Arch, which lacks CachyOS's repos and keys, build in the container:

```sh
sudo docker run --rm --privileged -v "$PWD:/src" -w /src cachyos/cachyos:latest bash scripts/ci-build.sh
```

The installer package is always compiled for generic `x86-64`, even if the
host's `makepkg.conf` uses `-march=native`.

## Releases

`.github/workflows/monthly-iso.yml` runs at 04:00 UTC on the 1st of each month,
and can also be started manually from the Actions tab.

Each release offers the ISO three ways:

- **GitHub:** the release carries the ISO split into `.partNN` files
  (GitHub's 2 GiB asset limit), its `.sha256`, its `.sig` and the package list. Rebuild
  it with:

  ```sh
  name=qdrnt-desktop-linux-YYMMDD.iso   # the name from the release
  cat "$name".part* > "$name"
  sha256sum -c "$name".sha256
  ```

- **SourceForge:** the whole ISO as a single file with its `.sha256` and `.sig`, in a folder named after the
  release tag. The release notes link to it. Needs the secrets `SF_SSH_KEY`
  (private key), `SF_USER` and `SF_PROJECT`; without them only the GitHub
  download is published. Optional `SF_API_KEY` makes each new ISO the
  project's default download.

- **S3:** the whole ISO as `qdrnt-latest.iso` in the bucket of the `[qdrnt]` repo,
  with its `.sha256` and `.sig` (`scripts/publish-iso.sh`). Each release replaces the
  last one there. Needs the S3 and Tailscale secrets of `repo.yml`.

### SourceForge git mirror

`.github/workflows/sync-sourceforge.yml` pushes every branch and tag to
`git.code.sf.net/p/<SF_PROJECT>/code` on each push, using the same secrets.
Branches and tags deleted on GitHub are deleted there too. The project needs
the Git ("Code") tool enabled.

## Layout

| Path | Purpose |
|---|---|
| `archiso/` | Live ISO profile (package list, airootfs overlay, boot configs) |
| `calamares/` | Installer fork (submodule, branch `qdrnt`) |
| `pkgbuilds/qdrnt-calamares/` | Builds the installer from the submodule working tree |
| `scripts/` | `build-packages.sh`, `wsl-build.{sh,ps1}`, `ci-build.sh` |
| `PLAN.md` | Design notes, upstream sync procedure, ideas |

## Credits

Based on the work of the [CachyOS](https://cachyos.org) team. qdrnt is not
affiliated with or endorsed by CachyOS.
