# ShivaayOS — Technical Requirements Document (TRD)

**Version:** 1.0  
**Base Image:** Ubuntu 24.04 LTS (`noble`, Desktop `amd64` ISO)  
**Build Strategy:** Official ISO Remastering (`xorriso` + `squashfs-tools` + `chroot`)

---

## 1. Architecture Overview

Instead of legacy `live-build` (which frequently breaks with modern Ubuntu Desktop installer / Subiquity), **ShivaayOS** uses the deterministic **official-ISO remastering pipeline** (the same proven approach behind Cubic):

```
Official Ubuntu 24.04 LTS Desktop ISO
        │
        ▼
[1] Extract ISO tree & boot metadata (xorriso)
        │
        ▼
[2] Unsquash rootfs (casper/filesystem.squashfs)
        │
        ▼
[3] Mount /dev, /proc, /sys, /run & copy DNS
        │
        ▼
[4] Execute scripts/customize-chroot.sh inside chroot:
      • Replace branding (os-release, lsb-release, issue, Plymouth, GRUB, wallpaper)
      • Apply package delta (apt-core, apt-cs-dev, apt-remove)
      • Install GNOME dconf defaults & terminal profile
      • Install /usr/local/bin/shivaay CLI & GTK4 Welcome app
      • Enable Flathub remote & clean APT/tmp caches
        │
        ▼
[5] Clean unmount (guaranteed via bash trap)
        │
        ▼
[6] Repack filesystem.squashfs + update filesystem.size & filesystem.manifest
        │
        ▼
[7] Rebuild hybrid UEFI + BIOS bootable ISO (xorriso) + SHA256 checksum
        │
        ▼
ShivaayOS-1.0-amd64.iso
```

---

## 2. Repository Structure

```text
ShivaayOS/
├── .github/workflows/
│   ├── validate.yml              # Push/PR syntax, JSON, CLI smoke tests
│   └── build-iso.yml             # Manual workflow_dispatch ISO build & artifact upload
├── branding/
│   ├── os-release                # /etc/os-release override
│   ├── lsb-release               # /etc/lsb-release override
│   ├── issue                     # Console login banner
│   ├── issue.net                 # Network login banner
│   ├── fastfetch/
│   │   ├── config.jsonc          # Custom fastfetch layout
│   │   └── shivaay-ascii.txt     # ShivaayOS ASCII emblem
│   ├── grub/
│   │   └── shivaayos.cfg         # GRUB menu title/color theme config
│   ├── plymouth/shivaayos/
│   │   ├── shivaayos.plymouth    # Plymouth theme manifest
│   │   └── shivaayos.script      # Minimal splash animation script
│   ├── desktop/
│   │   └── shivaayos-welcome.desktop
│   └── wallpaper/
│       └── shivaay-wallpaper.jpg # Default dark desktop wallpaper
├── gnome/
│   ├── dconf/
│   │   ├── profile/user          # Enables local dconf database
│   │   └── 01-shivaayos-settings # Dark mode, dock, fonts, touchpad, wallpaper
│   ├── extensions.txt            # Curated optional GNOME extensions
│   └── terminal/
│       └── shivaay-bashrc.sh     # Prompt & CS student aliases
├── packages/
│   ├── apt-core.txt              # Everyday general desktop essentials
│   ├── apt-cs-dev.txt            # CS student compilers & dev utilities
│   ├── apt-remove.txt            # Optional trimmed bloat packages
│   └── flatpak-apps.txt          # Recommended Flatpaks (VS Code, Obsidian, etc.)
├── scripts/
│   ├── build-iso.sh              # Host orchestrator (--iso, --out, --dry-run)
│   └── customize-chroot.sh       # Idempotent chroot customization script
├── tools/
│   ├── shivaay-cli/
│   │   └── shivaay               # Zero-dependency Python 3 CLI
│   └── shivaay-welcome/
│       └── shivaay_welcome.py    # GTK4/Libadwaita first-boot Welcome app
├── docs/
│   ├── PRD.md                    # Product Requirements Document
│   ├── TRD.md                    # Technical Requirements Document
│   ├── MASTER_PROMPT.md          # AI Coding Master Prompt
│   ├── CUBIC_GUIDE.md            # GUI alternative build walkthrough
│   └── TESTING_VM.md             # VirtualBox / VMware / QEMU / USB guide
├── Makefile                      # Convenience targets (validate, test, build)
├── .gitignore
├── LICENSE                       # MIT License
└── README.md
```

---

## 3. Technical Specifications

### 3.1 Build Host Requirements
- **OS:** Ubuntu 24.04 LTS (native, VM, WSL2 with loop/chroot support, or GitHub Actions `ubuntu-24.04` runner)
- **Packages:** `xorriso`, `squashfs-tools`, `rsync`, `curl`, `python3`, `jq`
- **Resources:** Minimum 20 GB free disk space, 4 GB+ RAM (8 GB+ recommended), `sudo`/root privileges for `mount` and `chroot`
- **Note:** On Ubuntu 24.04 multi-layer squashfs ISOs (`casper/minimal*.squashfs`), `build-iso.sh` must detect which squashfs layer contains the desktop rootfs (e.g., `minimal.standard.live.squashfs` / `minimal.standard.squashfs` / `filesystem.squashfs`) instead of blindly assuming only a single file.

### 3.2 Chroot Customization Contract (`scripts/customize-chroot.sh`)
- Must be **idempotent** (safe to re-run without duplicate lines in `/etc/bash.bashrc` or broken symlinks).
- Package lists must strip blank lines and `#` comments before passing to `apt-get install -y --no-install-recommends`.
- Must run `dconf update` after copying `gnome/dconf/` files into `/etc/dconf/db/local.d/`.
- Must install wallpaper to `/usr/share/backgrounds/shivaay-wallpaper.jpg` with `644` permissions and point `org.gnome.desktop.background` (`picture-uri` and `picture-uri-dark`) to `file:///usr/share/backgrounds/shivaay-wallpaper.jpg`.
- Must register Plymouth theme via `update-alternatives --install` and `update-alternatives --set default.plymouth` (skip gracefully if Plymouth isn't present in a minimal layer).
- Must clear `/var/cache/apt/archives/*`, `/tmp/*`, and temporary `/etc/resolv.conf` changes before exiting.

### 3.3 `shivaay` CLI Specification (`tools/shivaay-cli/shivaay`)
- **Language:** Python 3.10+ standard library only (zero pip dependencies).
- **Install Path:** `/usr/local/bin/shivaay` (`chmod 755`).
- **Subcommands:**
  - `shivaay fetch` — Reads `/etc/os-release`, `/proc/cpuinfo`, `/proc/meminfo`, `/proc/uptime`, `shutil.disk_usage("/")`, prints ASCII emblem + aligned system info card.
  - `shivaay doctor` — Checks installed tools (`git`, `gcc`, `g++`, `gdb`, `cmake`, `python3`, `pip3`, `node`, `npm`, `java`, `docker`, `sqlite3`, `flatpak`) and outputs status (`OK`/`MISSING`) + version + install hint.
  - `shivaay study start [minutes]` — Live countdown Pomodoro timer (default 25 min); optional `--block` / `study unblock` manages distraction domains in `/etc/hosts` wrapped strictly between `# BEGIN SHIVAAYOS STUDY BLOCK` and `# END SHIVAAYOS STUDY BLOCK` markers (requires root only when writing `/etc/hosts`).
  - `shivaay setup-dev [web|cpp|python|java|all]` — Prints or executes (`--apply`) package install commands for the chosen CS track.
  - `shivaay cheatsheet <topic>` — Offline lookup for `git`, `linux`, `docker`, `gcc`, `python`, `sql`.
- **Exit Codes:** `0` success, `1` runtime/permission error, `2` invalid CLI usage.

### 3.4 First-Boot Welcome App (`tools/shivaay-welcome/shivaay_welcome.py`)
- **Toolkit:** GTK 4 + `libadwaita` via `PyGObject` (`gi`).
- **Autostart:** Placed at `/etc/xdg/autostart/shivaayos-welcome.desktop` with a user-toggleable "Show on startup" switch stored in `~/.config/shivaayos/welcome.json`.
- **Actions:**
  - Enable Flathub / install curated everyday & dev Flatpaks (opens visible terminal command or uses `pkexec`).
  - Launch `shivaay doctor` output viewer.
  - Quick links to CS cheatsheets, Keyboard Shortcuts, and Project GitHub repo.
- **Graceful Fallback:** Cleanly exits with helpful message if run without display (`$DISPLAY`/`$WAYLAND_DISPLAY` unset) or missing GTK4 bindings.

### 3.5 Hybrid Boot & Checksum Integrity
- Preserve original Ubuntu ISO GPT/EFI/BIOS boot parameters captured via `xorriso -indev <src.iso> -report_el_torito as_mkisofs` so UEFI + Secure Boot + Legacy BIOS continue working identically.
- Regenerate `casper/*.manifest` and `md5sum.txt` (excluding `md5sum.txt` itself and boot catalog metadata).
- Output `<output>.iso.sha256` alongside the final ISO.

---

## 4. Security & Safety Requirements
1. **No blind privilege escalation:** All root steps isolated to `build-iso.sh` host mounts and explicit `pkexec`/`sudo` prompts in runtime helpers.
2. **Safe mount cleanup:** `trap cleanup EXIT INT TERM` unmounts chroot bind mounts in reverse order (`run`, `sys`, `proc`, `dev/pts`, `dev`) before removing temp dirs.
3. **No untrusted binary blobs:** Prefer official Ubuntu APT packages and Flathub app IDs over hardcoded binary downloads.
4. **Input validation:** `shivaay study start` validates positive integer minutes; `cheatsheet` validates allowlisted topic keys; `/etc/hosts` editing preserves all user lines outside marker tags.
5. **Trademark hygiene:** Branding overrides clearly distinguish ShivaayOS as an independent community derivative of Ubuntu.

---

## 5. CI/CD & Quality Gates

### `.github/workflows/validate.yml` (runs on every push & PR)
1. Shell syntax check: `bash -n scripts/*.sh` and `shellcheck` (if installed).
2. Python compile & lint: `python3 -m py_compile tools/shivaay-cli/shivaay tools/shivaay-welcome/shivaay_welcome.py`.
3. JSON / JSONC sanity check on branding configs and package list non-empty format check.
4. CLI smoke test:
   - `python3 tools/shivaay-cli/shivaay fetch`
   - `python3 tools/shivaay-cli/shivaay doctor`
   - `python3 tools/shivaay-cli/shivaay cheatsheet git`
   - `bash scripts/build-iso.sh --dry-run`

### `.github/workflows/build-iso.yml` (manual `workflow_dispatch`)
- Inputs: `ubuntu_iso_url`, `os_version` (default `1.0`), `create_release` (boolean).
- Runs on `ubuntu-24.04` runner (frees unnecessary disk space like preinstalled SDKs if needed).
- Downloads official Ubuntu 24.04 ISO, verifies SHA256, runs `sudo ./scripts/build-iso.sh`, uploads `ShivaayOS-<ver>-amd64.iso` and `.sha256` checksum.

---

## 6. Verification & Testing Matrix
| Environment | Boot Mode | Checks |
|---|---|---|
| **QEMU** | UEFI (`OVMF`) & BIOS | Boot splash, live desktop, `shivaay fetch`, terminal aliases |
| **VirtualBox** | EFI enabled, 4 GB RAM, 30 GB disk | Live session, installer wizard, post-install reboot, resolution |
| **VMware Workstation/Player** | UEFI | Desktop responsiveness, audio, clipboard, network |
| **Physical USB (Ventoy/Etcher)** | UEFI (optional Secure Boot check) | Wi-Fi, Bluetooth, touchpad tap-to-click, battery indicator, sleep/resume |

---

## 7. Future Roadmap (Post v1.0)
- **v1.1:** Custom icon theme & GTK accent presets (Saffron / Cyan / Emerald) switchable from Welcome App.
- **v1.2:** Built-in **DSA Practice Launcher** & local offline documentation pack (DevDocs/man pages).
- **v1.3:** Lightweight "ShivaayOS Lite" flavor (XFCE) for 4 GB RAM laptops.
- **v2.0:** Automated nightly builds, GPG-signed ISOs, and optional local-AI coding helper profile.
