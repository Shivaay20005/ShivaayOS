# ShivaayOS — Master Build Prompt

Copy-paste this prompt into any AI coding assistant (Antigravity, Cursor, Claude, ChatGPT, etc.) to generate or continue building the complete **ShivaayOS** repository cleanly.

---

```text
You are a senior Linux distribution engineer and developer-experience designer.
Build a complete, clean, reproducible, GitHub-ready repository for **ShivaayOS** — an independent Ubuntu-based Linux distribution designed for **CS students and everyday general users**.

## Project Specs
- **OS Name:** ShivaayOS (v1.0)
- **Tagline:** "Zero-Setup Linux for CS Students & Everyday Users"
- **Base OS:** Ubuntu 24.04 LTS (`noble`, Desktop `amd64` official ISO)
- **Desktop Environment:** GNOME (clean dark theme, subtle cyan/saffron accent feel)
- **Build Method:** Official ISO remastering using `xorriso` + `squashfs-tools` + `chroot` (NOT legacy fragile `live-build`), preserving UEFI/BIOS hybrid boot via `xorriso -report_el_torito as_mkisofs`, plus handling Ubuntu 24.04 multi-layer squashfs layouts (`minimal.standard*.squashfs` / `filesystem.squashfs`).

## Deliverables (create all files completely — no placeholders or TODO stubs)
1. **Repository Structure:**
   - `branding/`: `os-release`, `lsb-release`, `issue`, `issue.net`, `fastfetch/config.jsonc`, `fastfetch/shivaay-ascii.txt`, `grub/shivaayos.cfg`, `plymouth/shivaayos/` (`shivaayos.plymouth` + `shivaayos.script`), `desktop/shivaayos-welcome.desktop`, and wallpaper reference `branding/wallpaper/shivaay-wallpaper.jpg`.
   - `gnome/`: `dconf/profile/user`, `dconf/01-shivaayos-settings` (dark mode, wallpaper URI, tap-to-click, battery %, dock config, clean fonts, Night Light option), `extensions.txt`, and `terminal/shivaay-bashrc.sh`.
   - `packages/`: `apt-core.txt` (everyday essentials: VLC, LibreOffice, GNOME Tweaks, Extension Manager, Flatpak, btop, ripgrep, fzf, tmux, archives), `apt-cs-dev.txt` (build-essential, gcc, g++, gdb, cmake, git, gh, python3-pip, python3-venv, sqlite3, jq, curl, wget, default-jdk, etc.), `apt-remove.txt` (optional bloat), and `flatpak-apps.txt` (VS Code, Obsidian, Discord, etc.).
   - `tools/shivaay-cli/shivaay`: Zero-dependency Python 3 CLI installed to `/usr/local/bin/shivaay` with subcommands:
     - `fetch` (ASCII emblem + live OS, kernel, CPU, RAM, disk, uptime)
     - `doctor` (checks CS dev toolchain versions and prints install hints for missing tools)
     - `study start [minutes]` / `study unblock` (Pomodoro countdown + safe marker-bounded `/etc/hosts` block/restore)
     - `setup-dev [web|cpp|python|java|all]` (prints or `--apply` installs stack packages)
     - `cheatsheet <topic>` (offline cheatsheets for `git`, `linux`, `docker`, `gcc`, `python`, `sql`)
   - `tools/shivaay-welcome/shivaay_welcome.py`: GTK4 + Libadwaita first-boot Welcome app with graceful fallback if no display/GTK4, startup toggle saved to `~/.config/shivaayos/welcome.json`, buttons for Flatpak/dev tracks, Dev Doctor, and cheatsheets.
   - `scripts/build-iso.sh`: Host orchestrator supporting `--iso <path>`, `--out <path>`, `--dry-run`, automatic cleanup via `trap EXIT INT TERM` (unmounting chroot bind mounts in reverse order), manifest/size/md5sum regeneration, and SHA256 output.
   - `scripts/customize-chroot.sh`: Idempotent chroot customization script that installs branding, packages, GNOME dconf defaults (`dconf update`), Plymouth theme (gracefully skipped if unavailable), CLI, Welcome app, Flathub remote, and cleans APT/tmp caches.
   - `.github/workflows/validate.yml`: Runs `bash -n`, `python3 -m py_compile`, config validation, `shivaay` CLI smoke tests, and `build-iso.sh --dry-run`.
   - `.github/workflows/build-iso.yml`: Manual `workflow_dispatch` workflow to download Ubuntu 24.04 ISO, build `ShivaayOS-1.0-amd64.iso`, and upload artifacts + checksum.
   - `docs/CUBIC_GUIDE.md` (beginner GUI build guide using Cubic) and `docs/TESTING_VM.md` (QEMU, VirtualBox, VMware, USB flashing guide).
   - `Makefile`, `.gitignore`, `LICENSE` (MIT), and a polished `README.md` (badges, architecture diagram, features, quickstart, build instructions, roadmap, and clear notice that ShivaayOS is an independent community remix not affiliated with Canonical).

## Engineering Rules
- Use strict bash error handling (`set -euo pipefail`) and validate all inputs.
- Never hardcode secrets or use unverified `curl | bash` scripts at build time.
- Make scripts idempotent so re-running never corrupts config files.
- Keep code clean, readable, well-commented, and beginner-friendly for CS students.
- Verify everything locally before finishing: run `bash -n scripts/*.sh`, `python3 -m py_compile`, smoke-test every `shivaay` subcommand, and run `scripts/build-iso.sh --dry-run`.
```
