<p align="center">
  <img src="branding/logo/shivaay-logo.png" alt="ShivaayOS golden emblem" width="300">
</p>

<h1 align="center">ShivaayOS</h1>

<p align="center"><strong>Zero-Setup Linux for CS Students &amp; Everyday Users</strong></p>

<p align="center">
  <a href="https://github.com/Shivaay20005/ShivaayOS/actions/workflows/validate.yml">
    <img src="https://github.com/Shivaay20005/ShivaayOS/actions/workflows/validate.yml/badge.svg?branch=main" alt="Validate workflow">
  </a>
  <a href="https://github.com/Shivaay20005/ShivaayOS/actions/workflows/build-iso.yml">
    <img src="https://github.com/Shivaay20005/ShivaayOS/actions/workflows/build-iso.yml/badge.svg?branch=main" alt="Build ISO workflow">
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/license-MIT-yellow.svg" alt="MIT License">
  </a>
  <img src="https://img.shields.io/badge/base-Ubuntu%2024.04%20LTS-E95420.svg" alt="Ubuntu 24.04 LTS base">
  <img src="https://img.shields.io/badge/desktop-GNOME-4A86CF.svg" alt="GNOME desktop">
</p>

---

ShivaayOS is an independent, open-source remix of **Ubuntu 24.04 LTS Desktop**
built for computer science students and everyday laptop users. It ships the
golden Shivaay identity, a curated GNOME dark desktop, an offline-ready CS
toolchain, and two first-party companions: the `shivaay` command-line utility
and the **ShivaayOS Welcome** GTK 4 app.

It is a real remastering pipeline, not a wallpaper swap: the repo contains the
branding, dconf defaults, package lists, chroot customization script, host ISO
orchestrator, validation workflow, and manual ISO build workflow needed to
produce and verify `ShivaayOS-1.0-amd64.iso`.

> **Disclaimer:** ShivaayOS is an independent community remix built on top of
> Ubuntu. It is **not affiliated with, sponsored by, or endorsed by Canonical
> Ltd.** Ubuntu is a trademark of Canonical Ltd. ShivaayOS keeps Ubuntu's
> installer, kernel and signed boot chain intact and clearly attributes its
> upstream base.

---

## Table of Contents

- [Features](#features)
- [Architecture](#architecture)
- [Quickstart](#quickstart)
- [Building the ISO](#building-the-iso)
- [The `shivaay` CLI](#the-shivaay-cli)
- [First-boot Welcome app](#first-boot-welcome-app)
- [Repository layout](#repository-layout)
- [Validation and CI](#validation-and-ci)
- [Documentation](#documentation)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [License](#license)

---

## Features

- **Golden Shivaay branding** — custom logo, wallpaper, Plymouth boot splash,
  GRUB title, `os-release`, `lsb-release`, console banners, fastfetch card and
  a two-line git-aware terminal prompt.
- **Clean GNOME dark desktop** — Adwaita dark, bottom dock, tap-to-click,
  two-finger scrolling, battery percentage, Night Light schedule ready,
  fractional scaling enabled, workspace names, and a curated ShivaayOS
  terminal profile. Wallpaper is scaled on a black background so the square
  emblem is never cropped or distorted.
- **Everyday desktop essentials** — VLC with codecs, LibreOffice, GNOME Tweaks,
  Extension Manager, Flatpak, archive tools (`zip`, `unzip`, `p7zip-full`,
  `unrar`), `btop`, `ripgrep`, `fzf`, `tmux`, and JetBrains Mono.
- **CS developer core** — `build-essential`, `gcc`, `g++`, `gdb`, `cmake`,
  `make`, `clang`, `valgrind`, `pkg-config`, `git`, `gh`, `python3` with pip
  and venv, `nodejs`, `npm`, `default-jdk`, `sqlite3`, `jq`, `curl`, `wget`,
  `dnsutils`, and `shellcheck` are installed on the ISO, so
  `shivaay doctor` is green on first boot.
- **`shivaay` CLI** — zero-dependency Python 3 utility with `fetch`, `doctor`,
  `study start|unblock|domains`, `setup-dev`, and offline `cheatsheet` topics.
- **ShivaayOS Welcome** — GTK 4 + libadwaita first-boot window with quick
  profiles, Flatpak picker, CS dev tracks, Dev Doctor viewer, cheatsheet
  buttons, keyboard shortcuts, and a persistent "Show on startup" toggle.
- **Deterministic remastering** — `build-iso.sh` extracts the official Ubuntu
  24.04 ISO, captures its El Torito BIOS + UEFI boot options, handles both
  `filesystem.squashfs` and multi-layer `minimal*.squashfs` layouts, runs the
  idempotent chroot script, repacks squashfs, regenerates manifest/size/md5sum,
  rebuilds the hybrid ISO with `xorriso`, and writes a `.sha256` checksum.
- **Beginner-friendly alternatives** — a manual GitHub Actions workflow builds
  the ISO in the cloud, and a step-by-step [Cubic guide](docs/CUBIC_GUIDE.md)
  covers GUI remastering.
- **Safe by construction** — no hardcoded secrets, no `curl | bash` installers,
  strict `set -euo pipefail`, reverse-order trap cleanup for chroot mounts,
  marker-bounded `/etc/hosts` edits that preserve user lines, and validated CLI
  input.

---

## Architecture

```text
                 Official Ubuntu 24.04 LTS Desktop ISO (amd64)
                                   |
                                   v
  +--------------------------------------------------------------------+
  | scripts/build-iso.sh (host, root)                                  |
  |                                                                    |
  |  [1] xorriso -extract / + -report_el_torito as_mkisofs             |
  |  [2] detect squashfs layers:                                        |
  |        filesystem.squashfs                                         |
  |          or minimal.squashfs -> minimal.standard.squashfs          |
  |             -> minimal.standard.live.squashfs (top layer)          |
  |  [3] unsquashfs layers (bottom -> top)                             |
  |  [4] bind-mount /dev, /dev/pts, /proc, /sys, /run                  |
  |      copy DNS + install policy-rc.d                                |
  |  [5] chroot -> scripts/customize-chroot.sh                         |
  |      |                                                             |
  |      |  branding (os-release, issue, logo, wallpaper, fastfetch)   |
  |      |  APT delta (apt-core, apt-cs-dev, apt-remove)               |
  |      |  dconf defaults + dconf update                              |
  |      |  terminal snippet -> /etc/bash.bashrc (marker-bounded)      |
  |      |  /usr/local/bin/shivaay + shivaay-welcome + autostart       |
  |      |  Plymouth theme (logo + update-alternatives)                |
  |      |  GRUB defaults (GRUB_DISTRIBUTOR=ShivaayOS)                 |
  |      |  Flathub remote + APT/tmp cleanup + smoke checks            |
  |  [6] unmount chroot mounts in reverse order (trap EXIT INT TERM)   |
  |  [7] mksquashfs top layer; update *.size, *.manifest, md5sum.txt   |
  |  [8] xorriso -as mkisofs with captured BIOS + UEFI boot options    |
  |      -> sha256sum                                                   |
  +--------------------------------------------------------------------+
                                   |
                                   v
          dist/ShivaayOS-1.0-amd64.iso  +  dist/ShivaayOS-1.0-amd64.iso.sha256
```

The same `scripts/customize-chroot.sh` is used by the scripted build, the
GitHub Actions build, and the Cubic GUI workflow, so all three produce the same
system.

---

## Quickstart

Requirements for local validation and CLI use: Ubuntu 24.04 (or any Linux with
Bash, Python 3.10+ and coreutils). Real ISO builds also need root, around 25 GB
free disk and the `xorriso` and `squashfs-tools` packages.

```bash
git clone https://github.com/Shivaay20005/ShivaayOS.git
cd ShivaayOS

# Full local validation: bash -n, shellcheck (if present), py_compile,
# config/package checks, CLI smoke tests, and build-iso.sh --dry-run
make validate

# Or run pieces individually
make syntax
make cli-smoke
make dry-run
python3 tools/shivaay-cli/shivaay fetch
python3 tools/shivaay-cli/shivaay doctor
python3 tools/shivaay-cli/shivaay cheatsheet git
```

`make validate` does not need an Ubuntu ISO, root privileges or network
access.

---

## Building the ISO

### Option 1: Local scripted build (recommended for releases)

Install host dependencies and download the official Ubuntu 24.04 LTS Desktop
ISO from <https://releases.ubuntu.com/24.04/> (verify its checksum first):

```bash
sudo apt update
sudo apt install -y xorriso squashfs-tools rsync curl python3 jq

curl -fLO https://releases.ubuntu.com/24.04/ubuntu-24.04.3-desktop-amd64.iso
# Verify against SHA256SUMS from the same page before building

sudo ./scripts/build-iso.sh \
  --iso ubuntu-24.04.3-desktop-amd64.iso \
  --out dist/ShivaayOS-1.0-amd64.iso
```

Useful flags and environment variables:

| Flag / variable | Purpose |
|---|---|
| `--iso <path>` | Official Ubuntu 24.04 Desktop amd64 ISO (`SHIVAAY_ISO` also works) |
| `--out <path>` | Output ISO path (default `dist/ShivaayOS-1.0-amd64.iso`, `SHIVAAY_OUT`) |
| `--dry-run` | Validate repo files, package lists, shell/Python syntax and host tools only; no root or ISO needed |
| `--keep-work` | Keep the temporary work directory for debugging |
| `--comp xz\|zstd\|gzip` | Squashfs compressor (default `xz`, `SHIVAAY_SQUASH_COMP`) |
| `SHIVAAY_VERSION` | Version embedded in the volume label and default output name (default `1.0`) |
| `SHIVAAY_WORK_DIR` | Use a fixed work directory instead of `mktemp -d` |

The build finishes with:

```text
dist/ShivaayOS-1.0-amd64.iso
dist/ShivaayOS-1.0-amd64.iso.sha256
```

Before building, run a dry-run to catch repository or host-tool problems:

```bash
bash scripts/build-iso.sh --dry-run
```

You can also use `make build ISO=/path/to/ubuntu-24.04.3-desktop-amd64.iso`.

### Option 2: GitHub Actions manual build

1. Open **Actions > Build ShivaayOS ISO > Run workflow**.
2. Provide `ubuntu_iso_url` (defaults to the current Ubuntu 24.04 desktop ISO
   URL) and, preferably, `ubuntu_iso_sha256` for verification.
3. Choose `os_version` (default `1.0`) and optionally enable `create_release`.
4. The workflow frees disk space on the `ubuntu-24.04` runner, runs the
   dry-run, builds the ISO with `sudo`, uploads
   `ShivaayOS-<version>-amd64.iso` plus its `.sha256` as workflow artifacts
   (14-day retention), and optionally publishes them to a GitHub Release.

### Option 3: Cubic GUI

Follow [docs/CUBIC_GUIDE.md](docs/CUBIC_GUIDE.md) for a beginner-friendly
walkthrough that installs Cubic, stages the repo inside the chroot, runs the
same customization script, and generates a hybrid ISO. Cubic preserves the
Ubuntu UEFI + BIOS boot chain for you.

### Base ISO compatibility

Recent Ubuntu 24.04 Desktop ISOs use layered squashfs images in `casper/`.
`build-iso.sh` detects either:

- a single `casper/filesystem.squashfs`, or
- layered images, unsquashed bottom-to-top as `minimal.squashfs` (if present),
  then other non-live layers such as `minimal.standard.squashfs`, then the live
  layer such as `minimal.standard.live.squashfs`.

The top layer is the one repacked, and its matching `.size`/`.manifest` files
are regenerated alongside `filesystem.manifest` and `md5sum.txt`.

---

## The `shivaay` CLI

Installed to `/usr/local/bin/shivaay` on ShivaayOS. It is a single
zero-dependency Python 3.10+ file and can also be run directly from the repo:

```bash
python3 tools/shivaay-cli/shivaay <command>
```

| Command | What it does |
|---|---|
| `shivaay fetch` | Prints the ShivaayOS ASCII emblem next to a live system card (OS, kernel, uptime, packages, CPU, RAM, disk, shell, desktop) |
| `shivaay doctor` | Checks `git`, `gcc`, `g++`, `gdb`, `cmake`, `make`, `clang`, `python3`, `pip3`, `node`, `npm`, `java`, `docker`, `sqlite3`, `jq` and `flatpak`; shows `OK`/`MISSING` with versions and install hints |
| `shivaay study start [minutes]` | Live Pomodoro countdown (default 25, max 600). Add `--block` to point distraction domains at `127.0.0.1` in `/etc/hosts` until the session ends |
| `shivaay study start 25 --block --domains a.com,b.com` | Same timer with a custom comma-separated domain list |
| `shivaay study unblock` | Removes the marker-bounded study block from `/etc/hosts`; needs `sudo` |
| `shivaay study domains` | Lists the built-in distraction domain list |
| `shivaay setup-dev [web\|cpp\|python\|java\|all]` | Prints the `apt-get` command for a CS track; add `--apply` to run it (uses `sudo` when not root) |
| `shivaay cheatsheet <topic>` | Prints offline cheatsheets for `git`, `linux`, `docker`, `gcc`, `python`, `sql` |

Exit codes: `0` success, `1` runtime/permission error, `2` invalid usage.

`/etc/hosts` edits are strictly wrapped between
`# BEGIN SHIVAAYOS STUDY BLOCK` and `# END SHIVAAYOS STUDY BLOCK`, so every
line outside the markers is preserved. If the timer is interrupted with
`Ctrl+C`, the script restores `/etc/hosts`; if the process is killed hard, run
`sudo shivaay study unblock`.

Examples:

```bash
shivaay fetch
shivaay doctor
shivaay cheatsheet git
shivaay setup-dev web --apply
sudo shivaay study start 25 --block
sudo shivaay study unblock
```

---

## First-boot Welcome app

`tools/shivaay-welcome/shivaay_welcome.py` installs as
`/usr/local/bin/shivaay-welcome` and is registered both as a desktop app and as
an autostart entry.

- **Quick profiles:** Everyday (Spotify, Mission Center, Flatseal via Flatpak),
  CS Web, Systems C++, and Data & AI.
- **CS developer tracks:** `web`, `cpp`, `python`, `java`, and `all`, launched
  as `shivaay setup-dev <track> --apply` in a visible terminal.
- **Flatpak picker:** tick apps (VS Code, Obsidian, Discord, Spotify, Flatseal,
  Mission Center) and install them per-user from Flathub without needing root.
- **Dev Doctor viewer:** runs `shivaay doctor` and shows the report in a
  scrollable monospace window.
- **Offline cheatsheets and shortcuts:** topic buttons plus a GNOME/terminal
  keyboard shortcut reference.
- **Show on startup:** saved to `~/.config/shivaayos/welcome.json`; the
  autostart entry launches `shivaay-welcome --autostart`, which respects the
  toggle.
- **Graceful fallback:** with no `DISPLAY`/`WAYLAND_DISPLAY`, or with GTK 4 /
  libadwaita bindings missing, the app prints a helpful message and exits `0`.
  `shivaay-welcome --doctor` prints the Dev Doctor report from the terminal.

The app uses GTK 4 and libadwaita through PyGObject (`python3-gi`,
`gir1.2-gtk-4.0`, `gir1.2-adw-1`), which are present in Ubuntu 24.04 Desktop.
It does not install any pip packages.

---

## Repository layout

```text
ShivaayOS/
├── .github/workflows/
│   ├── validate.yml                 # Push/PR: bash -n, shellcheck, py_compile, config checks, CLI smoke, dry-run
│   └── build-iso.yml                # Manual workflow_dispatch ISO build + artifact/release upload
├── branding/
│   ├── os-release                   # /etc/os-release override
│   ├── lsb-release                  # /etc/lsb-release override
│   ├── issue                        # Console login banner
│   ├── issue.net                    # Network login banner
│   ├── logo/
│   │   └── shivaay-logo.png         # Golden Shivaay emblem (source logo)
│   ├── fastfetch/
│   │   ├── config.jsonc             # Custom fastfetch layout
│   │   └── shivaay-ascii.txt        # ASCII emblem fallback
│   ├── grub/
│   │   └── shivaayos.cfg            # GRUB distributor + menu colors
│   ├── plymouth/shivaayos/
│   │   ├── shivaayos.plymouth       # Plymouth theme manifest
│   │   └── shivaayos.script         # Minimal breathing-emblem splash script
│   ├── desktop/
│   │   └── shivaayos-welcome.desktop
│   └── wallpaper/
│       └── shivaay-wallpaper.jpg    # Golden emblem wallpaper (PNG payload; GNOME/GRUB sniff magic bytes)
├── gnome/
│   ├── dconf/
│   │   ├── profile/user             # Enables the local dconf database
│   │   └── 01-shivaayos-settings    # Dark mode, wallpaper, dock, fonts, touchpad, Night Light, terminal
│   ├── extensions.txt               # Curated optional GNOME extensions
│   └── terminal/
│       └── shivaay-bashrc.sh        # Prompt + CS student aliases and functions
├── packages/
│   ├── apt-core.txt                 # Everyday desktop essentials
│   ├── apt-cs-dev.txt               # CS student compilers and dev utilities
│   ├── apt-remove.txt               # Optional trimmed bloat packages
│   └── flatpak-apps.txt             # Recommended Flatpaks (Flathub app IDs)
├── scripts/
│   ├── build-iso.sh                 # Host orchestrator (--iso, --out, --dry-run, trap cleanup, sha256)
│   └── customize-chroot.sh          # Idempotent chroot customization script
├── tools/
│   ├── shivaay-cli/
│   │   └── shivaay                  # Zero-dependency Python 3 CLI
│   ├── shivaay-welcome/
│   │   └── shivaay_welcome.py       # GTK4/Libadwaita first-boot Welcome app
│   └── asset-gen/
│       └── make_plymouth_logo.py    # Pure-stdlib fallback Plymouth logo generator
├── docs/
│   ├── PRD.md                       # Product Requirements Document
│   ├── TRD.md                       # Technical Requirements Document
│   ├── MASTER_PROMPT.md             # AI coding build prompt
│   ├── CUBIC_GUIDE.md               # GUI alternative build walkthrough using Cubic
│   └── TESTING_VM.md                # QEMU / VirtualBox / VMware / USB testing guide
├── Makefile                         # Convenience targets (validate, test, build, dry-run, asset, clean)
├── .gitignore
├── LICENSE                          # MIT License
└── README.md
```

---

## Validation and CI

`validate.yml` runs on every push to `main`, every pull request, and on manual
dispatch. It performs:

1. **Shell syntax:** `bash -n` on `scripts/*.sh` and
   `gnome/terminal/shivaay-bashrc.sh`; `shellcheck -S error -x` when available.
2. **Python syntax:** `python3 -m py_compile` on the CLI, Welcome app and
   asset generator.
3. **Config and package checks:** parses `branding/fastfetch/config.jsonc` as
   JSON, validates every active entry in the package lists, asserts branding
   files exist, verifies the logo PNG and wallpaper signatures and sizes, and
   checks the desktop entry.
4. **CLI smoke tests:** runs `--version`, `fetch`, `doctor`, all six cheatsheet
   topics, `setup-dev` tracks, `study domains`, and negative tests asserting
   exit code `2` for invalid minutes, `--domains` without `--block`, and an
   unknown cheatsheet topic.
5. **Welcome app and asset generator:** checks `--version`, the headless
   fallback with `DISPLAY`/`WAYLAND_DISPLAY` unset, and PNG output from
   `make_plymouth_logo.py`.
6. **ISO orchestrator dry-run:** `bash scripts/build-iso.sh --dry-run`.

Run the same checks locally with `make validate`.

For a release build, trigger **Build ShivaayOS ISO** manually. See
[Building the ISO](#option-2-github-actions-manual-build).

---

## Documentation

- [docs/PRD.md](docs/PRD.md) — product vision, personas, functional and
  non-functional requirements, success metrics and risks.
- [docs/TRD.md](docs/TRD.md) — architecture, detailed technical specifications,
  security requirements, CI/CD quality gates and testing matrix.
- [docs/MASTER_PROMPT.md](docs/MASTER_PROMPT.md) — reusable build prompt for
  AI coding assistants.
- [docs/CUBIC_GUIDE.md](docs/CUBIC_GUIDE.md) — step-by-step GUI remastering
  with Cubic, verification commands and troubleshooting.
- [docs/TESTING_VM.md](docs/TESTING_VM.md) — QEMU (BIOS/UEFI), VirtualBox,
  VMware, USB flashing and the full first-boot acceptance checklist.

---

## Roadmap

Planned after v1.0 (from the TRD), in priority order:

- **v1.1** — Custom icon theme and GTK accent presets (Saffron / Cyan / Emerald)
  switchable from the Welcome app.
- **v1.2** — Built-in DSA practice launcher and a local offline documentation
  pack (DevDocs / man pages).
- **v1.3** — Lightweight **ShivaayOS Lite** flavor (XFCE) for 4 GB RAM laptops.
- **v2.0** — Automated nightly builds, GPG-signed ISOs, and an optional
  local-AI coding helper profile.

---

## Contributing

1. Fork the repo and create a branch from `main`.
2. Keep changes consistent across `branding/`, `gnome/`, `packages/`,
   `scripts/`, and `tools/` so the scripted, CI and Cubic builds stay aligned.
3. Run `make validate` (or `bash scripts/build-iso.sh --dry-run`) before
   opening a pull request.
4. Test ISO-affecting changes in a VM using [docs/TESTING_VM.md](docs/TESTING_VM.md)
   and mention the VM/firmware mode in the pull request.
5. Open an issue for bugs, build failures or feature proposals with logs and
   steps to reproduce.

Never commit credentials, tokens or downloaded ISO files. The `.gitignore`
excludes build outputs (`dist/`, `*.iso`, `*.squashfs`), Python caches and
local work directories.

---

## License

[MIT](LICENSE) © 2026 ShivaayOS Contributors.

ShivaayOS is an independent community remix. Ubuntu is a trademark of
Canonical Ltd.; this project is not affiliated with or endorsed by Canonical.
