# Building ShivaayOS with Cubic (GUI Guide)

Cubic is a GTK application that wraps the same remastering method used by
`scripts/build-iso.sh`: unpack an Ubuntu Desktop ISO, give you a chroot terminal,
and rebuild a hybrid BIOS + UEFI ISO. This guide walks through building
**ShivaayOS 1.0** without touching the command line beyond copying the repo and
running the customization script inside Cubic's chroot.

If you prefer a fully scripted build, use `scripts/build-iso.sh` or the
**Build ShivaayOS ISO** GitHub Actions workflow instead. Both paths call the
same `scripts/customize-chroot.sh`, so the resulting system is identical.

---

## 1. What you need

| Item | Requirement |
|---|---|
| Build host | Ubuntu 24.04 LTS (or a VM with Ubuntu 24.04 Desktop) |
| Free disk space | 25 GB or more |
| RAM | 8 GB recommended (4 GB minimum) |
| CPU | 2+ cores with virtualisation enabled if you build inside a VM |
| Base ISO | Official Ubuntu 24.04 LTS Desktop amd64 ISO |
| Project files | This repository (cloned with Git or downloaded as ZIP) |
| Testing | QEMU, VirtualBox or VMware (see [TESTING_VM.md](TESTING_VM.md)) |

Download the official ISO from <https://releases.ubuntu.com/24.04/>. Pick the
**Desktop** image for **amd64** (for example `ubuntu-24.04.3-desktop-amd64.iso`).
Verify the download before using it:

```bash
cd ~/Downloads
sha256sum ubuntu-24.04*-desktop-amd64.iso
# Compare with the SHA256SUMS file published on releases.ubuntu.com
sha256sum -c SHA256SUMS --ignore-missing
```

Get the repository onto the build host:

```bash
cd ~
git clone https://github.com/Shivaay20005/ShivaayOS.git
```

If you do not have Git, download the ZIP from the GitHub page and extract it to
`~/ShivaayOS`.

Check that your checkout is healthy before opening Cubic:

```bash
cd ~/ShivaayOS
bash -n scripts/build-iso.sh
bash -n scripts/customize-chroot.sh
bash scripts/build-iso.sh --dry-run
```

The dry-run should finish with `Dry-run completed successfully.`

---

## 2. Install Cubic

Cubic is available from its official PPA. On Ubuntu 24.04:

```bash
sudo apt update
sudo apt install -y cubic
```

If `cubic` is not found in your enabled repositories, add the Cubic PPA:

```bash
sudo apt-add-repository -y ppa:cubic-wizard/release
sudo apt update
sudo apt install -y cubic
```

Launch **Cubic** from the application grid or by running `cubic`. The first
window asks you to create a project. If Cubic offers to download the latest
version, accept only if you want the newest UI; the steps below work with the
version shipped for Ubuntu 24.04.

---

## 3. Create the Cubic project

1.1. On the **Project** page, set **Project Name** to `ShivaayOS-1.0`.

1.2. For **Original ISO**, choose your downloaded
`ubuntu-24.04*-desktop-amd64.iso`. Cubic displays the detected release name
(`Noble Numbat`).

1.3. For **Custom ISO**, pick a working folder with at least 20 GB free, for
example `/home/<you>/ShivaayOS-build`. Cubic stores its extracted disk and
generated ISO there.

1.4. Click **Next**. Cubic extracts the ISO and opens the project workspace.

Do not close Cubic or unmount its working directory manually while a project is
open. If you cancel, use Cubic's own **Cancel** button so it cleans up mounts.

---

## 4. Put the repository inside the chroot

Cubic opens a terminal that is already `chroot`ed into the remastered Ubuntu
root filesystem as `root`. The host's `/home` is **not** visible inside this
chroot, so copy the repository into a temporary folder in the chroot.

Use either of these methods:

- **Drag and drop:** open your host file manager, drag the `ShivaayOS` folder
  onto the Cubic terminal window, and drop it. Cubic copies the folder into the
  chroot's current directory. Then move it:
  ```bash
  mv /root/ShivaayOS /tmp/ShivaayOS
  ```
- **Cubic file button:** use Cubic's **Copy file** / **Copy directory** action
  to copy the repo into `/tmp/ShivaayOS`.

Confirm the files arrived intact:

```bash
ls /tmp/ShivaayOS
# branding  docs  gnome  packages  scripts  tools  Makefile  README.md  ...
ls -l /tmp/ShivaayOS/branding/logo/shivaay-logo.png
ls -l /tmp/ShivaayOS/branding/wallpaper/shivaay-wallpaper.jpg
```

Both images should be present and several hundred kilobytes or larger.

Cubic's terminal normally has networking through the host. If `apt-get update`
inside the chroot fails later, check that the host has internet access and try
`echo "nameserver 1.1.1.1" > /etc/resolv.conf` inside the Cubic terminal.

---

## 5. Run the customization script

From the Cubic terminal:

```bash
bash /tmp/ShivaayOS/scripts/customize-chroot.sh /tmp/ShivaayOS
```

Use `bash` explicitly; the script relies on Bash features and strict error
handling (`set -euo pipefail`). It is safe to run more than once: package lists
are applied idempotently, the `/etc/bash.bashrc` block is replaced rather than
duplicated, and config files are overwritten with the same contents.

What the script does, in order:

2.1. Copies `branding/os-release`, `lsb-release`, `issue` and `issue.net` into
`/etc` so every tool reports **ShivaayOS 1.0**.

2.2. Installs the golden Shivaay logo under `/usr/share/icons/hicolor/512x512/apps/shivaayos-logo.png`
and `/usr/share/pixmaps/shivaayos-logo.png`, and installs the wallpaper to
`/usr/share/backgrounds/shivaay-wallpaper.jpg` with mode `0644`.

2.3. Runs `apt-get update`, resolves packages from `packages/apt-core.txt` and
`packages/apt-cs-dev.txt`, installs them with `--no-install-recommends`, then
purges packages from `packages/apt-remove.txt` that are actually installed.
Packages that are unavailable in the Ubuntu archive are skipped with a warning
so the build keeps going.

2.4. Installs the dconf defaults and runs `dconf update`. Because the profile
is already active inside the chroot, the defaults apply to every new user's
GNOME session (dark mode, scaled logo wallpaper, bottom dock, tap-to-click,
battery percentage, Night Light controls, ShivaayOS terminal profile).

2.5. Installs the terminal profile snippet to
`/usr/share/shivaayos/shivaay-bashrc.sh` and adds one marker-bounded block to
`/etc/bash.bashrc` that sources it.

2.6. Installs the `shivaay` CLI to `/usr/local/bin/shivaay`, the fastfetch
config and ASCII emblem, and the GTK 4 Welcome app to
`/usr/local/bin/shivaay-welcome` with both an application-menu entry and an
autostart entry.

2.7. Installs the Plymouth theme from `branding/plymouth/shivaayos/`, copies
`branding/logo/shivaay-logo.png` as the theme's `logo.png`, and selects it with
`update-alternatives`. If Plymouth is missing from the rootfs, this step warns
and continues without failing the build.

2.8. Installs `/etc/default/grub.d/99-shivaayos.cfg` and updates
`GRUB_DISTRIBUTOR` in `/etc/default/grub`.

2.9. Registers the Flathub remote system-wide when `flatpak` and networking are
available. If this fails, the Welcome app can add Flathub per-user later.

2.10. Runs smoke checks (`shivaay --version`, `shivaay fetch`, `shivaay doctor`,
`shivaay cheatsheet git`, `shivaay-welcome --version`) and cleans APT archives
and temporary files.

The first run can take 10-25 minutes because it downloads and unpacks VLC,
LibreOffice, the GCC/Clang toolchain, JDK, Node.js and the rest of the
preinstalled stack. Subsequent runs are much faster.

### If a package is skipped

A warning such as `Package not available in the configured archives, skipping: ...`
is not fatal. It usually means an Ubuntu point release renamed a package or the
chroot has no working DNS. Fix networking with the nameserver command above and
re-run the script.

---

## 6. Verify inside the Cubic terminal

After the script reports `ShivaayOS chroot customization complete.`, run the
same checks by hand:

```bash
cat /etc/os-release
shivaay --version
shivaay fetch
shivaay doctor
shivaay cheatsheet git | head -n 12
shivaay-welcome --version
ls -l /usr/share/backgrounds/shivaay-wallpaper.jpg
ls -l /usr/share/icons/hicolor/512x512/apps/shivaayos-logo.png
ls -l /usr/share/plymouth/themes/shivaayos/
cat /etc/dconf/profile/user
grep -n -A4 'shivaayos bashrc' /etc/bash.bashrc
update-alternatives --display default.plymouth | head -n 8
```

`shivaay doctor` prints `OK` for `git`, `gcc`, `g++`, `gdb`, `cmake`, `make`,
`clang`, `python3`, `pip3`, `node`, `npm`, `java`, `sqlite3`, `jq` and
`flatpak`. `docker` is intentionally optional and may show `MISSING`; install
it from the Welcome app or with `sudo shivaay setup-dev all --apply` when you
need it.

To confirm the dconf keys are really in the compiled database:

```bash
dconf read /org/gnome/desktop/background/picture-uri
# 'file:///usr/share/backgrounds/shivaay-wallpaper.jpg'
dconf read /org/gnome/desktop/interface/color-scheme
# 'prefer-dark'
```

Clean any temporary files you created before leaving Cubic:

```bash
rm -rf /tmp/ShivaayOS
apt-get clean
rm -rf /var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/*
```

Inside Cubic the repository copy lives in the chroot filesystem, so remove
`/tmp/ShivaayOS` before generating the ISO to keep the image lean. The scripted
`build-iso.sh` pipeline stages its own temporary copy and deletes it
automatically after customization.

---

## 7. Optional Cubic Pages

Cubic shows several extra pages after the terminal. All of them are optional.

- **Packages:** lists installed packages so you can remove or add more. Do not
  remove `casper`, `ubiquity`/`ubuntu-desktop-installer`, the kernel, GNOME
  Shell or GRUB packages. Prefer editing `packages/apt-core.txt` or
  `packages/apt-cs-dev.txt` in the repo so the scripted build stays in sync.
- **Options:** Cubic fills in the ISO volume label. You can change the release
  name to `ShivaayOS 1.0` if you want it recorded in Cubic's metadata. The
  script already writes `/etc/os-release` and the `.disk/info` equivalent for
  scripted builds.
- **Boot:** Cubic shows the boot menu entries extracted from the original ISO.
  You may rename the menu labels to `Try ShivaayOS` and `Install ShivaayOS`.
  Leave the boot parameters, kernel paths and `casper` options untouched unless
  you know exactly what they do. Cubic handles the El Torito UEFI + BIOS boot
  images automatically.

Do not open the ISO in another tool while Cubic is working on it.

---

## 8. Generate the ISO

Click **Next** through the remaining pages until you reach **Generate**.

3.1. Keep the default compression setting. XZ produces the smallest ISO;
LZ4/Zstandard builds faster but larger. The scripted build defaults to XZ.

3.2. Click **Generate**. Cubic repacks the squashfs layers, regenerates the
manifest, size file and `md5sum.txt`, and runs `xorriso` with the original boot
metadata. Expect 15-40 minutes depending on CPU speed and disk.

3.3. When it finishes, note the output path shown in Cubic, usually under your
project folder, e.g. `~/ShivaayOS-build/ShivaayOS-1.0-amd64.iso`.

3.4. Optionally rename the output to `ShivaayOS-1.0-amd64.iso` and create a
checksum next to it:

```bash
cd ~/ShivaayOS-build
sha256sum ShivaayOS-1.0-amd64.iso > ShivaayOS-1.0-amd64.iso.sha256
cat ShivaayOS-1.0-amd64.iso.sha256
```

If you need the exact output name used by the GitHub Actions workflow, copy the
ISO to `dist/ShivaayOS-1.0-amd64.iso` and the checksum to
`dist/ShivaayOS-1.0-amd64.iso.sha256`.

---

## 9. Verify and boot

Verify the ISO file and its boot metadata before testing:

```bash
file ShivaayOS-1.0-amd64.iso
xorriso -indev ShivaayOS-1.0-amd64.iso -report_el_torito plain
```

The `xorriso` report should mention both an EFI System Partition entry and a
BIOS El Torito entry. Then boot it in a virtual machine or write it to a USB
stick. Follow [TESTING_VM.md](TESTING_VM.md) for QEMU, VirtualBox, VMware and
USB flashing steps, plus the complete first-boot checklist.

Minimal QEMU smoke test:

```bash
qemu-system-x86_64 -enable-kvm -m 4096 -smp 2 -cpu host \
  -cdrom ShivaayOS-1.0-amd64.iso -boot d
```

Expect the ShivaayOS GRUB menu, the golden emblem Plymouth splash, the black
and gold desktop, and a working `shivaay` command in the terminal. Inside the
live session run `shivaay fetch` and `shivaay doctor` to confirm the toolchain.

---

## 10. Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `customize-chroot.sh must run as root` | Script started outside Cubic's chroot or as a normal user | Run it in Cubic's terminal, or with `sudo` if you are testing on a mounted rootfs |
| `Package not available ... skipping` | No DNS inside chroot or renamed package | Set `/etc/resolv.conf` inside the chroot, re-run the script |
| `dconf: command not found` | Minimal rootfs without dconf CLI | Install `dconf-cli` (`apt-get install -y dconf-cli`) and re-run the script |
| Plymouth warning and no splash | Base rootfs lacks Plymouth | Expected on minimal layers; the desktop ISO normally includes it. Install `plymouth` and re-run |
| `update-grub failed` | Running in chroot without GRUB device info | Harmless inside a chroot; GRUB regenerates on install and kernel updates. Check the menu after installing to disk |
| Flathub remote warning | D-Bus or network blocked inside chroot | Ignore; the Welcome app adds Flathub with `--user` on first login |
| Cubic freezes while extracting/generating | Not enough RAM or disk | Close other apps, ensure 20+ GB free, retry |
| ISO will not boot in UEFI mode | VM firmware set to BIOS or boot entry mismatch | Enable EFI in the VM; check the `xorriso -report_el_torito plain` output. Re-run the build without manually editing `boot/grub/grub.cfg` |
| Desktop still shows stock Ubuntu wallpaper | dconf defaults not applied to the live user, or cache stale | Run `sudo dconf update` in the chroot, confirm `/etc/dconf/profile/user` contains `system-db:local`, and check `/etc/dconf/db/local.d/01-shivaayos-settings` |
| Build output larger than expected | APT cache or repo copy left in image | The script clears both. Check that `/tmp/ShivaayOS` was removed before generating and re-run the cleanup section above |
| `scripts/customize-chroot.sh: No such file or directory` | Repo was dropped somewhere other than `/tmp/ShivaayOS` | Run `find / -maxdepth 3 -name customize-chroot.sh 2>/dev/null` and call it by its real path |

### Re-running from scratch

If you want to discard a Cubic project, cancel it cleanly in Cubic (or remove
the project folder while Cubic is closed) and start again with a fresh project
from the same base ISO. The repository files are the source of truth; nothing
in the repo is modified by a Cubic build.

### Keeping Cubic and the scripted build in sync

Both methods run the same `scripts/customize-chroot.sh`. If you change branding,
package lists, dconf keys or CLI code, commit the change to the repo and rebuild.
Cubic is simply a friendly front end; the scripted path remains the reproducible
source of truth for CI and releases.
