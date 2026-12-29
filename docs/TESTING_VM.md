# Testing ShivaayOS in Virtual Machines and on USB

This guide covers booting `ShivaayOS-1.0-amd64.iso` in QEMU (BIOS and UEFI),
VirtualBox, VMware Workstation/Player, and on real hardware from a USB stick.
It closes with the first-boot acceptance checklist every release should pass.

ShivaayOS is remastered from the official Ubuntu 24.04 LTS Desktop ISO, so the
same hardware expectations apply: x86-64 CPU with 4 GB RAM minimum (8 GB
comfortable), 30 GB disk for installing, and a GPU capable of running GNOME.
Virtual machines without 3D acceleration fall back to software rendering and
feel slower; that is expected.

---

## 1. Before you boot

1.1. Verify the ISO checksum:

```bash
cd path/to/iso
sha256sum -c ShivaayOS-1.0-amd64.iso.sha256
```

The output must end with `OK`. Never test or flash an ISO that fails its
checksum.

1.2. Confirm the ISO is a hybrid BIOS + UEFI image:

```bash
xorriso -indev ShivaayOS-1.0-amd64.iso -report_el_torito plain | less
```

Look for an `El Torito boot img` line for the BIOS image and an `EFI` entry.
Press `q` to leave `less`.

1.3. Note the checksum and file size so you can compare what the VM sees:

```bash
ls -lh ShivaayOS-1.0-amd64.iso
cat ShivaayOS-1.0-amd64.iso.sha256
```

---

## 2. QEMU (BIOS and UEFI)

QEMU is the fastest way to test on Linux. Install the emulator and OVMF
firmware on the host:

```bash
sudo apt update
sudo apt install -y qemu-system-x86 qemu-utils ovmf
```

Check that KVM is available:

```bash
ls -l /dev/kvm
```

If `/dev/kvm` is missing, enable virtualisation in your host firmware or use a
bare-metal Ubuntu host; without KVM QEMU still runs but is very slow.

### 2.1. Create a virtual disk

```bash
qemu-img create -f qcow2 shivaayos-test.qcow2 30G
```

The disk is only needed if you want to test the installer. The live session
can run without it.

### 2.2. Boot in Legacy BIOS mode

```bash
qemu-system-x86_64 \
  -enable-kvm -machine q35 -cpu host -smp 2 -m 4096 \
  -drive file=shivaayos-test.qcow2,if=virtio,format=qcow2 \
  -cdrom ShivaayOS-1.0-amd64.iso -boot d \
  -device virtio-vga-gl -display gtk,gl=on \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0
```

If `virtio-vga-gl` fails on your host (common on headless servers or old
Mesa), replace the display options with:

```bash
  -vga std -display gtk
```

### 2.3. Boot in UEFI mode

Ubuntu 24.04 ships OVMF firmware files under `/usr/share/OVMF/`. Copy the
variable store so the test VM cannot modify the system one:

```bash
cp /usr/share/OVMF/OVMF_VARS_4M.fd /tmp/shivaayos-OVMF_VARS.fd
```

Then start QEMU with the pflash drives instead of the default BIOS:

```bash
qemu-system-x86_64 \
  -enable-kvm -machine q35 -cpu host -smp 2 -m 4096 \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file=/tmp/shivaayos-OVMF_VARS.fd \
  -drive file=shivaayos-test.qcow2,if=virtio,format=qcow2 \
  -cdrom ShivaayOS-1.0-amd64.iso -boot d \
  -device virtio-vga-gl -display gtk,gl=on \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0
```

Firmware file names differ on some distributions. If `OVMF_CODE_4M.fd` is not
found, list the directory with `ls /usr/share/OVMF/` and use the matching
`OVMF_CODE*.fd` and `OVMF_VARS*.fd` pair.

### 2.4. Optional Secure Boot check in QEMU

If your OVMF package provides Secure Boot firmware (`OVMF_CODE_4M.secboot.fd`),
you can boot the UEFI command above with that code file, the matching
`OVMF_VARS_4M.ms.fd` variable store, `-machine q35,smm=on`, and a TPM
(`-chardev socket,id=chrtpm,path=/tmp/swtpm-sock -tpmdev emulator,id=tpm0,chardev=chrtpm`
after starting `swtpm socket --tpm2 --tpmstate dir=/tmp/swtpm --ctrl type=unixio,path=/tmp/swtpm-sock --daemon`).
This is an advanced check: the goal is to confirm the remastered ISO keeps
Ubuntu's signed `shim` and `grub` chain. If Secure Boot blocks the ISO, retest
with Secure Boot disabled to confirm the image itself boots, then inspect
`/EFI/BOOT/` and `/boot/efi` inside the extracted ISO tree.

### 2.5. QEMU tips

- Press `Ctrl+Alt+G` to release the mouse and keyboard grab; `Ctrl+Alt+F` toggles
  full screen.
- To boot from the ISO again after installing to the qcow2 disk, use
  `-boot order=d,menu=on` or press `Esc` at the firmware splash and pick the
  DVD drive.
- To test with 8 GB RAM, change `-m 4096` to `-m 8192`.
- If the live session feels sluggish, add `-accel kvm` explicitly and confirm
  KVM is actually in use; the QEMU window title or `-monitor` `info kvm` shows it.

---

## 3. VirtualBox

Tested layout with VirtualBox 7.x. VirtualBox 6.1 should also work.

### 3.1. Create the virtual machine

1.1. Open VirtualBox Manager and click **New**.

1.2. Set **Name** to `ShivaayOS 1.0`, **Type** to `Linux`, **Version** to
`Ubuntu (64-bit)`, and **ISO Image** to your downloaded
`ShivaayOS-1.0-amd64.iso`. Leave **Skip Unattended Installation** checked if
the option is shown; otherwise choose **Do nothing** when VirtualBox offers an
unattended install. This lets you test the real Ubuntu installer and the live
session.

1.3. Set **Base Memory** to `4096 MB` (use `8192 MB` if your host has plenty),
**Processors** to `2`, and **Disk Size** to `30 GB` with dynamically allocated
storage.

1.4. On the **Hardware** page, check **Enable EFI (special OSes only)**. Leave
TPM enabled only if your VirtualBox version supports it; Ubuntu 24.04 does not
require a TPM to boot or install. Set the graphics controller to `VMSVGA` with
`128 MB` video memory. Enable 3D acceleration if your host GPU supports it; if
the desktop misbehaves, disable it and retest.

1.5. On the **Network** page, keep `NAT` for internet access. For host-to-guest
SSH tests switch to `Bridged Adapter`.

1.6. Click **Finish**. The VM starts immediately if you checked **Start VM**.

### 3.2. Boot from the ISO

2.1. At the GRUB menu choose **Try or Install ShivaayOS** and press Enter.

2.2. If the VM drops to the UEFI Interactive Shell instead of booting, open
**Settings > Storage**, confirm the optical drive is attached to your ISO,
and check **System > Motherboard > Boot Order** puts `Optical` first. Press
`F12` at boot, or in the UEFI shell type `exit`, open Boot Manager, and select
the DVD drive. If the shell reports a Secure Boot violation, disable Secure
Boot for an initial test and record the error.

2.3. Test the live session first, then launch **Install ShivaayOS** from the
desktop or the boot menu to exercise the installer. Choose **Erase disk and
install** only inside the disposable VM disk.

### 3.3. VirtualBox notes

- VirtualBox does not include Guest Additions in the ISO. Copy/paste between
  host and guest, automatic resizing and shared folders require installing
  Guest Additions inside the running live session or installed system
  (`sudo apt install virtualbox-guest-utils virtualbox-guest-dkms` inside the
  VM, or insert the Guest Additions CD from the Devices menu).
- If GNOME shows a black screen after the Plymouth splash, see the
  troubleshooting table at the end of this document.
- Move the mouse pointer over the VM window and press `Right Ctrl` to release
  the host keyboard capture.

---

## 4. VMware Workstation / Player

### 4.1. Create the virtual machine

1.1. Choose **Create a New Virtual Machine**, select **Installer disc image
file (iso)** and browse to `ShivaayOS-1.0-amd64.iso`.

1.2. When VMware detects Ubuntu and offers **Easy Install**, ignore it. Choose
**I will install the operating system later** if the Easy Install prompt is
unavoidable, then set the guest OS to **Linux > Ubuntu 64-bit** manually and
attach the ISO under **VM Settings > CD/DVD (SATA)**.

1.3. Name the VM `ShivaayOS 1.0`, choose a location, set the disk to `30 GB`
and split into multiple files if you like.

1.4. Open **Customize Hardware**: set Memory to `4096 MB` (or `8192 MB`),
Processors to `2`, check **Accelerate 3D graphics** under Display, and set
Network Adapter to `NAT` (or `Bridged` for LAN tests).

1.5. Under **Options > Advanced**, pick `UEFI` for firmware to test UEFI boot,
or keep `BIOS` for a legacy boot test. Run the test matrix with both if time
allows.

1.6. Close Settings, make sure the CD/DVD drive is connected and set to
**Connect at power on**, then power on the VM. Press `Esc` during POST to open
the one-time boot menu and pick the CD/DVD drive if VMware boots from the disk
first.

### 4.2. VMware notes

- VMware Tools are not shipped in ShivaayOS. Install `open-vm-tools-desktop`
  inside the live session (`sudo apt install open-vm-tools-desktop`) when you
  need automatic screen resizing, clipboard sharing and drag-and-drop.
- Sound may route through the host only after the VM is powered on; check
  **VM Settings > Sound Card** is connected.
- If 3D acceleration causes artefacts, switch to software rendering via VM
  Settings and retest before filing a bug.

---

## 5. Writing the ISO to a USB stick

Always verify the checksum first (`sha256sum -c ShivaayOS-1.0-amd64.iso.sha256`).
You need an 8 GB or larger USB stick; the Ubuntu 24.04 desktop ISO is around
6 GB and every existing file on the stick will be erased.

### 5.1. Find the right device

```bash
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINTS
```

Look for the USB entry (`TRAN` is `usb`) and confirm its size and model. In
the commands below, replace `/dev/sdX` with the whole-disk device (for example
`/dev/sdb`, **not** `/dev/sdb1`). Double-check this; writing to the wrong disk
destroys data.

### 5.2. Option A: dd (Linux / macOS)

```bash
sudo umount /dev/sdX?* 2>/dev/null || true
sudo dd if=ShivaayOS-1.0-amd64.iso of=/dev/sdX bs=4M status=progress conv=fsync
sync
```

On macOS use `diskutil list` to find `/dev/diskN`, unmount with
`diskutil unmountDisk /dev/diskN`, then write with
`sudo dd if=ShivaayOS-1.0-amd64.iso of=/dev/rdiskN bs=4m` (raw device is much
faster).

### 5.3. Option B: balenaEtcher

Install Etcher from <https://etcher.balena.io/>, select **Flash from file**,
pick the ISO, choose the USB drive, and click **Flash**. Etcher writes the
hybrid image directly and verifies it afterwards.

### 5.4. Option C: Rufus (Windows)

Download Rufus from <https://rufus.ie/>, select the USB device and the ISO.
Rufus detects the hybrid ISO and offers **ISO Image mode** or **DD Image
mode**. Prefer **DD Image mode**; it writes the image byte-for-byte like
Etcher and `dd`, preserving the UEFI + BIOS boot chain. If USB boot fails in
ISO mode, repeat with DD mode.

### 5.5. Option D: Ventoy

Install Ventoy to the USB stick (this creates a small boot partition and an
exFAT data partition), then simply copy `ShivaayOS-1.0-amd64.iso` onto the
Ventoy drive. Ventoy boots ISOs directly and lets you keep several images on
one stick. This avoids the 4 GB file-size limit of FAT32.

Do not format the stick as FAT32 and copy the ISO as a file: the Ubuntu 24.04
desktop ISO is larger than 4 GB. Raw `dd`/Etcher/Rufus (DD mode) and Ventoy are
the supported approaches.

### 5.6. Boot the USB stick

1.1. Insert the stick and power on the PC.

1.2. Open the one-time boot menu (commonly `F12`, `F9`, `F10`, `F11` or `Esc`,
depending on the vendor) and pick the USB device under **UEFI** for a UEFI test
or under legacy/CSM for a BIOS test.

1.3. If Secure Boot is enabled and refuses the stick, confirm the firmware is
the unmodified Ubuntu chain. Do not disable Secure Boot permanently on your
daily machine just to test; use a VM for Secure Boot experiments instead.

1.4. Boot the live session and run the checklist below before installing.
Installing to a real internal disk erases it; use a spare machine or VM unless
you intend to replace the operating system.

---

## 6. First-boot acceptance checklist

Run these checks in the live session, then repeat the quick subset after
installing to a VM disk. Mark each item pass/fail and include logs for any
failure.

### 6.1. Boot experience

| Check | Expected result |
|---|---|
| GRUB menu | Title shows `ShivaayOS` (or `Try or Install ShivaayOS`), black background with white/yellow menu entries |
| Plymouth splash | Black background with the golden Shivaay emblem gently pulsing; no error text |
| Live desktop | GNOME Shell starts, dark theme, bottom dock visible |
| Wallpaper | Golden Shivaay emblem centered on a black background, not stretched or distorted |
| App grid icon | `ShivaayOS Welcome` appears with the golden Shivaay icon |
| Network | Wired or Wi-Fi connection works in the VM |
| Installer | `Install ShivaayOS` launches the Ubuntu desktop installer and detects the virtual disk |

### 6.2. Branding and configuration

```bash
cat /etc/os-release | head -n 4
# PRETTY_NAME="ShivaayOS 1.0", NAME="ShivaayOS", ID=shivaayos ...
cat /etc/lsb-release
# DISTRIB_ID=ShivaayOS ...
lsb_release -a 2>/dev/null || true
cat /etc/issue
gsettings get org.gnome.desktop.background picture-uri
gsettings get org.gnome.desktop.background picture-uri-dark
gsettings get org.gnome.desktop.background picture-options
gsettings get org.gnome.desktop.interface color-scheme
# 'prefer-dark'
gsettings get org.gnome.desktop.peripherals.touchpad tap-to-click
# true
gsettings get org.gnome.desktop.interface show-battery-percentage
# true
gsettings get org.gnome.shell favorite-apps
# includes 'shivaayos-welcome.desktop'
ls -l /usr/share/icons/hicolor/512x512/apps/shivaayos-logo.png
ls -l /usr/share/backgrounds/shivaay-wallpaper.jpg
ls -l /usr/share/plymouth/themes/shivaayos/
```

Start a new terminal and confirm the prompt is the two-line ShivaayOS prompt
with the current directory and git branch. Check `alias ll`, `alias ports`, and
that `fastfetch` (if installed) renders the custom ASCII emblem and system card.
If `fastfetch` was not installed by the package list, `shivaay fetch` still
prints the built-in ASCII card.

### 6.3. `shivaay` CLI

```bash
shivaay --version
shivaay fetch
shivaay doctor
shivaay cheatsheet git | head -n 20
for topic in git linux docker gcc python sql; do shivaay cheatsheet "$topic" >/dev/null || echo "FAILED $topic"; done
shivaay setup-dev web
shivaay setup-dev cpp
shivaay setup-dev python
shivaay setup-dev java
shivaay setup-dev all
shivaay study domains
shivaay study start 1
```

The one-minute Pomodoro should count down and finish with a message. Confirm
invalid usage is rejected with exit code `2`:

```bash
shivaay study start 0; echo "exit=$?"
shivaay study start 10 --domains example.com; echo "exit=$?"
shivaay cheatsheet not-a-topic; echo "exit=$?"
```

Each should print `exit=2`.

Test the `/etc/hosts` study block with a backup first:

```bash
sudo cp /etc/hosts /tmp/hosts.before
sudo shivaay study start 1 --block
# During the session, in a second terminal:
grep -A3 'BEGIN SHIVAAYOS STUDY BLOCK' /etc/hosts
# After the session ends (or press Ctrl+C):
grep -c 'SHIVAAYOS STUDY BLOCK' /etc/hosts
# 0
diff -u /tmp/hosts.before /etc/hosts || true
```

The diff should show only trailing blank-line normalization, never lost user
entries. Re-run `sudo shivaay study unblock` and confirm it reports nothing to
remove.

### 6.4. Welcome app

```bash
shivaay-welcome --version
env -u DISPLAY -u WAYLAND_DISPLAY shivaay-welcome
# prints a helpful headless message and exits 0
shivaay-welcome &
```

In the window:

- Toggle **Show on startup** off and on; check that
  `~/.config/shivaayos/welcome.json` changes and persists across restarts.
- Click **Run** under Dev Doctor; the output viewer opens with the report.
- Open each cheatsheet button (`git`, `linux`, `docker`, `gcc`, `python`, `sql`).
- Click **View** under Keyboard shortcuts; the shortcuts window opens.
- Open a profile or a dev track and confirm a terminal window opens with the
  command (or a dialog shows the command if no terminal emulator is installed).
- Log out and back in with **Show on startup** enabled: Welcome opens
  automatically. Disable it: Welcome stays closed after the next login.

### 6.5. Study/dev toolchain

```bash
shivaay doctor
```

Every tool except `docker` should show `OK`; `docker` is optional and can be
installed later. Confirm the `setup-dev --apply` path works for one lightweight
track (for example `sudo shivaay setup-dev java --apply`) and that the command
exits 0.

### 6.6. Installer and first reboot

Inside a VM with a virtual disk:

1.1. Launch **Install ShivaayOS** and complete the wizard with a test username
and password. Choose to erase the virtual disk only.

1.2. Reboot, remove the ISO from the virtual drive, and confirm the installed
system boots to a login screen with the ShivaayOS Plymouth splash and GRUB
title.

1.3. Log in and check that the wallpaper, dark theme, dock, terminal prompt,
`shivaay` CLI and Welcome app are present, and `/etc/os-release` still says
ShivaayOS 1.0.

1.4. Run `shivaay fetch` and `shivaay doctor` once more.

1.5. Check disk usage is reasonable (`df -h /`) and that no APT cache bloat was
left behind (`du -sh /var/cache/apt/archives` should be tiny).

---

## 7. Collecting diagnostics when something fails

Gather these before opening an issue:

```bash
shivaay doctor > /tmp/doctor.txt 2>&1
cat /etc/os-release > /tmp/os-release.txt
dmesg | tail -n 100 > /tmp/dmesg.txt
journalctl -b -p warning --no-pager > /tmp/journal-warnings.txt 2>/dev/null || true
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINTS > /tmp/lsblk.txt
```

On the host, also record:

```bash
sha256sum ShivaayOS-1.0-amd64.iso
xorriso -indev ShivaayOS-1.0-amd64.iso -report_el_torito plain > /tmp/eltorito.txt 2>&1
```

Include the VM software and version, firmware mode (BIOS or UEFI), whether
Secure Boot was on, host GPU/driver, and the exact step that failed.

---

## 8. Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Black screen after GRUB or Plymouth | GPU/virtual GPU does not support the default modeset | At the GRUB menu press `e`, add `nomodeset` after `quiet splash`, press `Ctrl+X`. In QEMU use `-vga std`; in VirtualBox switch graphics controller to `VMSVGA` and toggle 3D acceleration |
| UEFI shell appears instead of GRUB | Firmware did not find the EFI boot image or boot order is wrong | Re-check the OVMF pflash drives, confirm the ISO was built without stripping boot options, or press `F12` / open Boot Manager and pick the DVD drive |
| `Secure Boot Violation` | Custom image boot chain not accepted by firmware | Verify you are booting the unmodified remastered ISO; test with Secure Boot temporarily off. Report the firmware error and `xorriso -report_el_torito plain` output |
| GRUB menu missing ShivaayOS label | `update-grub` could not run inside the chroot during remaster | The ISO still boots via the Ubuntu label; install to disk and run `sudo update-grub` to regenerate the menu with `GRUB_DISTRIBUTOR="ShivaayOS"` |
| Live session boots but no network in VM | Virtual NIC not attached or NAT misconfigured | QEMU: keep `-netdev user,id=n0 -device virtio-net-pci,netdev=n0`. VirtualBox/VMware: set Adapter 1 to NAT and cable connected |
| Installer does not see the virtual disk | Disk controller driver missing or disk not attached | QEMU: use `-drive file=...,if=virtio,format=qcow2`. VirtualBox: use a SATA/AHCI controller for the VDI. VMware: use SCSI or SATA disk |
| Welcome app does not appear on login | Autostart disabled in config or autostart file missing | Run `shivaay-welcome` manually, check `~/.config/shivaayos/welcome.json` has `"show_on_startup": true`, and confirm `/etc/xdg/autostart/shivaayos-welcome.desktop` exists |
| `shivaay` command not found in live session | Script failed before installing the CLI or you are in a different rootfs | Run `ls -l /usr/local/bin/shivaay`; if missing, rebuild the ISO and read the `customize-chroot.sh` log for the first error |
| `shivaay study start --block` says permission denied | Editing `/etc/hosts` requires root | Run `sudo shivaay study start 25 --block`. The block is removed when the timer ends or on `Ctrl+C`; `sudo shivaay study unblock` cleans up after a crash |
| USB stick is not detected or boots to the old OS | Wrong device written, ISO copied as a file to FAT32, or boot order not changed | Re-flash with `dd`/Etcher/Rufus DD mode or use Ventoy. Confirm the USB appears in the firmware boot menu |
| VM runs extremely slowly | No KVM/virtualisation acceleration, too little RAM, or 3D acceleration unavailable | Enable VT-x/AMD-V in host firmware, give the VM 4 GB RAM and 2+ CPUs, enable KVM on Linux, or use `-vga std` for software rendering |
| ISO fails checksum after copy to another disk | Incomplete copy or download | Re-download from the official Ubuntu source for the base ISO, or rebuild and re-verify the output checksum |

When in doubt, reproduce the problem in QEMU first: it gives the clearest logs
and is easy to reset with a fresh `qemu-img create`.
