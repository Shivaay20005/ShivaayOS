# ShivaayOS — Product Requirements Document (PRD)

**Version:** 1.0  
**Status:** Draft / Ready for Build  
**Base Platform:** Ubuntu 24.04 LTS (`noble`, x86_64)  
**Desktop Environment:** GNOME  
**Tagline:** *Zero-Setup Linux for CS Students & Everyday Users*

---

## 1. Product Vision & Summary
**ShivaayOS** is an independent, open-source, Ubuntu-based Linux distribution with a polished GNOME desktop tailored for **computer science students, developers, and everyday laptop users**. It eliminates the hours of post-install setup required on stock Linux while staying fast, familiar, stable, and easy to use for daily browsing, media, office work, and college studies.

> **Legal Note:** ShivaayOS is an independent community remix built on top of Ubuntu and is not officially affiliated with or endorsed by Canonical Ltd.

---

## 2. Problem Statement
1. **CS students** waste time installing compilers, Git, Python, Node.js, Docker, VS Code, fonts, and shell themes on every fresh OS install or dual-boot reset.
2. **Everyday users** switching from Windows/macOS find stock Linux environments slightly raw without curated defaults, media codecs, archive tools, dark mode polish, and clear onboarding.
3. **Most student OS repos on GitHub** are either unbootable prototypes or plain "wallpaper swaps" with no real tooling, documentation, or reproducible build pipeline.

---

## 3. Target Users (Personas)
| Persona | Needs | How ShivaayOS Helps |
|---|---|---|
| **CS / Engineering Student** | C/C++, Python, Java, JS/Node, Git, Docker, DSA practice, focus mode, offline docs | Ready-to-code dev kit, `shivaay doctor`, `shivaay study`, offline cheatsheets |
| **Everyday General User** | Fast boot, smooth UI, browser, PDF/office suite, video/audio playback, battery life | Clean Ubuntu + GNOME defaults, VLC, LibreOffice, Flatpak/Flathub, night light |
| **Open-Source Contributor / Recruiter** | Reproducible repo, clean branding, automated ISO builds, easy VM testing | Scripted ISO remaster pipeline, GitHub Actions CI, clear docs & Cubic guide |

---

## 4. Goals & Non-Goals

### Goals (v1.0 MVP)
- Produce a **real, bootable `ShivaayOS-1.0-amd64.iso`** supporting UEFI and BIOS boot (VirtualBox, VMware, QEMU, USB live boot).
- Provide a **familiar, clean GNOME dark desktop** with custom ShivaayOS branding (wallpaper, `os-release`, GRUB/Plymouth theme, `fastfetch` ASCII logo).
- Ship a **first-boot Welcome App** so users can pick optional apps/dev stacks without using the terminal.
- Include the signature **`shivaay` CLI** (`fetch`, `doctor`, `study`, `cheatsheet`, `setup-dev`).
- Maintain a **100% reproducible GitHub repository** with both scripted ISO build and beginner-friendly Cubic GUI guide.

### Non-Goals (Out of Scope for v1.0)
- Writing a custom Linux kernel or init system from scratch.
- Custom `.deb` package repository hosting / APT mirror infrastructure (uses upstream Ubuntu mirrors + Flathub).
- ARM64 / Raspberry Pi builds (planned for future roadmap).
- Proprietary bundled software that violates redistribution licenses.

---

## 5. Core Features & Requirements

### 5.1 Functional Requirements
| ID | Feature | Priority | Description |
|---|---|---|---|
| **FR-01** | Ubuntu 24.04 + GNOME Base | P0 | Full desktop experience, Wi-Fi, Bluetooth, audio, printing, power management, and Ubuntu Desktop Installer preserved. |
| **FR-02** | Custom Identity & Branding | P0 | `/etc/os-release`, `/etc/lsb-release`, `/etc/issue`, GRUB theme, Plymouth boot splash, custom dark wallpaper, and `fastfetch` logo. |
| **FR-03** | Curated Everyday Apps | P0 | Browser, LibreOffice, VLC, archive utilities, GNOME Tweaks, Extension Manager, Flatpak + Flathub pre-enabled. |
| **FR-04** | Pre-installed CS Dev Core | P0 | `build-essential` (`gcc`/`g++`), `gdb`, `cmake`, `git`, `gh`, `python3` (`pip`/`venv`), `sqlite3`, `jq`, `curl`, `wget`, `tmux`, `ripgrep`, `fzf`, `btop`. |
| **FR-05** | `shivaay` CLI Utility | P0 | Single zero-dependency Python CLI installed at `/usr/local/bin/shivaay` with `fetch`, `doctor`, `study`, `cheatsheet`, and `setup-dev`. |
| **FR-06** | First-Boot Welcome App | P1 | GTK4/Libadwaita app launched on first login offering quick toggles: install VS Code/Obsidian/Docker/Java/Node, run Dev Doctor, open cheatsheets. |
| **FR-07** | Polished GNOME Defaults | P1 | `dconf` defaults: dark mode, bottom/left dock styling, tap-to-click, battery %, fractional scaling ready, clean font stack, Night Light option. |
| **FR-08** | Study / Focus Mode | P1 | `shivaay study start <mins>` runs a terminal Pomodoro timer and safely manages optional distraction-site blocks in `/etc/hosts` with clean restore. |
| **FR-09** | Offline CS Cheatsheets | P2 | `shivaay cheatsheet <topic>` prints quick references for `git`, `linux`, `docker`, `gcc`, `python`, `sql`. |
| **FR-10** | Reproducible Build & CI | P0 | One-command remaster script (`build-iso.sh`), `--dry-run` validation mode, GitHub Actions validation + manual ISO build workflow. |

### 5.2 Non-Functional Requirements
- **Usability:** First-time Linux users can install, browse, code, and watch media without opening a terminal.
- **Performance:** Idle RAM usage comparable to or cleaner than stock Ubuntu GNOME; no heavy background daemons added.
- **Reliability:** Build scripts must safely unmount bind mounts on failure/interrupt via `trap` cleanup and pass `bash -n` / validation checks.
- **Security:** No hardcoded credentials, no unverified curl-to-bash remote installers at build time, strict marker-bounded `/etc/hosts` edits in Study Mode.
- **Maintainability:** Clear separation of `branding/`, `gnome/`, `packages/`, `scripts/`, `tools/`, and `docs/`.

---

## 6. User Journey
1. User downloads `ShivaayOS-1.0-amd64.iso` (or builds it via script / GitHub Actions / Cubic).
2. Boots from USB or VM → sees **ShivaayOS GRUB menu** and **Plymouth splash**.
3. Enters **"Try ShivaayOS"** live session or runs **"Install ShivaayOS"** wizard.
4. On first login → **ShivaayOS Welcome App** opens, user picks their profile (Everyday / CS Web / Systems C++ / Data & AI).
5. Opens terminal → runs `shivaay fetch` (custom ASCII logo + specs) or `shivaay doctor` (verifies full dev environment).
6. Starts coding or studying immediately with `shivaay study start 25`.

---

## 7. Success Metrics (GitHub & Adoption)
- **Build Reliability:** CI validation passes 100%; ISO builds cleanly and boots in QEMU/VirtualBox on first try.
- **Developer Readiness:** `shivaay doctor` passes core CS toolchain checks out of the box.
- **Community Appeal:** Clean README with real screenshots/GIFs, working Cubic guide, and zero-friction issue templates ready for contributors.
- **Target Milestones:**
  - `v0.1`: Repo + branding + `shivaay` CLI + validated scripts
  - `v0.5`: First bootable ISO tested in VirtualBox & QEMU
  - `v1.0`: Public GitHub release with ISO, Welcome app, checksums, and demo GIF

---

## 8. Risks & Mitigations
| Risk | Mitigation |
|---|---|
| Upstream Ubuntu ISO layout changes across point releases | Pin/document Ubuntu 24.04 LTS base and detect EFI/boot partition images dynamically in `build-iso.sh`. |
| ISO bloat (>5 GB) | Keep heavy optional IDEs/SDKs (Docker Desktop, Android Studio, LaTeX, etc.) selectable via Welcome App / Flatpak instead of pre-baking everything. |
| Trademark issues with Ubuntu name/logo | Replace user-facing OS branding, keep clear attribution ("Independent remix based on Ubuntu"), and remove Canonical trademarks where redistributed publicly. |
| Disk/privilege limits on local laptops | Provide both **GitHub Actions cloud build** and **Cubic GUI guide** alongside the local CLI script. |
