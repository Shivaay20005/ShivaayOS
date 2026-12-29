#!/usr/bin/env bash
# ShivaayOS — host orchestrator for remastering an official Ubuntu 24.04 LTS Desktop ISO.
#
# Pipeline:
#   1. Extract the ISO tree + capture El Torito boot options (xorriso)
#   2. Detect and unsquash the root filesystem layer(s) (squashfs-tools)
#   3. Bind-mount /dev, /dev/pts, /proc, /sys, /run and copy DNS into the chroot
#   4. Run scripts/customize-chroot.sh inside the chroot
#   5. Unmount everything safely and restore DNS / policy-rc.d
#   6. Repack squashfs, regenerate size + manifest + md5sum.txt
#   7. Rebuild a hybrid UEFI + BIOS bootable ISO with the original boot options
#   8. Write a .sha256 checksum next to the output ISO
#
# Usage:
#   sudo ./scripts/build-iso.sh --iso ubuntu-24.04-desktop-amd64.iso \
#        [--out dist/ShivaayOS-1.0-amd64.iso] [--dry-run] [--keep-work] [--comp xz|zstd|gzip]
#
# Environment overrides: SHIVAAY_ISO, SHIVAAY_OUT, SHIVAAY_VERSION (default 1.0),
#                        SHIVAAY_SQUASH_COMP (default xz), SHIVAAY_WORK_DIR.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

OS_VERSION="${SHIVAAY_VERSION:-1.0}"
ISO_PATH="${SHIVAAY_ISO:-}"
OUT_PATH="${SHIVAAY_OUT:-$REPO_DIR/dist/ShivaayOS-${OS_VERSION}-amd64.iso}"
SQUASH_COMP="${SHIVAAY_SQUASH_COMP:-xz}"
DRY_RUN=0
KEEP_WORK=0

WORK_DIR=""
ISO_DIR=""
ROOTFS=""
TARGET_LAYER=""
LAYERS=()
MOUNTS=()
BOOT_OPTS=()
CREATED_POLICY_RC=0
RESOLV_BACKUP=""
HAD_RESOLV=0
RESOLV_TOUCHED=0

log()  { printf '\033[1;36m[shivaayos]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[shivaayos] WARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[shivaayos] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
ShivaayOS ISO remaster orchestrator

Usage:
  sudo ./scripts/build-iso.sh --iso <ubuntu-24.04-desktop-amd64.iso> [options]

Options:
  --iso <path>     Official Ubuntu 24.04 LTS Desktop amd64 ISO (required for real builds)
  --out <path>     Output ISO path (default: dist/ShivaayOS-1.0-amd64.iso)
  --dry-run        Validate the repo, scripts and host tools; do not touch the ISO
  --keep-work      Keep the temporary work directory for debugging
  --comp <alg>     Squashfs compressor: xz (default), zstd or gzip
  -h, --help       Show this help

Host requirements for a real build:
  Ubuntu 24.04 LTS, root (sudo), ~25 GB free disk, 4 GB+ RAM,
  xorriso, squashfs-tools, tar, coreutils, python3.
EOF
}

# ---------------------------------------------------------------------------
# Cleanup: unmount chroot bind mounts in reverse order and remove temp data
# ---------------------------------------------------------------------------
cleanup_mounts() {
  local i mount_point
  i=${#MOUNTS[@]}
  while ((i > 0)); do
    i=$((i - 1))
    mount_point="${MOUNTS[$i]}"
    if mountpoint -q "$mount_point" 2>/dev/null; then
      if ! umount "$mount_point" 2>/dev/null; then
        umount -l "$mount_point" 2>/dev/null || warn "Could not unmount $mount_point"
      fi
    fi
  done
  MOUNTS=()

  if [[ -n "$ROOTFS" && -d "$ROOTFS" ]]; then
    if [[ "$RESOLV_TOUCHED" == "1" ]]; then
      rm -f "$ROOTFS/etc/resolv.conf"
      if [[ "$HAD_RESOLV" == "1" && -n "$RESOLV_BACKUP" && -e "$RESOLV_BACKUP" ]]; then
        cp -a "$RESOLV_BACKUP" "$ROOTFS/etc/resolv.conf" 2>/dev/null || warn "Could not restore the chroot's original resolv.conf"
      fi
      RESOLV_TOUCHED=0
      HAD_RESOLV=0
      RESOLV_BACKUP=""
    fi
    if [[ "$CREATED_POLICY_RC" == "1" ]]; then
      rm -f "$ROOTFS/usr/sbin/policy-rc.d"
      CREATED_POLICY_RC=0
    fi
  fi
}

cleanup() {
  local rc="${1:-$?}"
  trap - EXIT INT TERM
  set +e
  cleanup_mounts
  if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then
    if [[ "$KEEP_WORK" == "1" ]]; then
      warn "Keeping work directory: $WORK_DIR"
    else
      rm -rf "$WORK_DIR" 2>/dev/null || warn "Could not fully remove $WORK_DIR"
    fi
  fi
  exit "$rc"
}

trap 'cleanup $?' EXIT
trap 'cleanup 130' INT
trap 'cleanup 143' TERM

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --iso)
      [[ $# -ge 2 ]] || die "--iso needs a path"
      ISO_PATH="$2"
      shift 2
      ;;
    --iso=*)
      ISO_PATH="${1#*=}"
      shift
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out needs a path"
      OUT_PATH="$2"
      shift 2
      ;;
    --out=*)
      OUT_PATH="${1#*=}"
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --keep-work)
      KEEP_WORK=1
      shift
      ;;
    --comp)
      [[ $# -ge 2 ]] || die "--comp needs xz, zstd or gzip"
      SQUASH_COMP="$2"
      shift 2
      ;;
    --comp=*)
      SQUASH_COMP="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown argument: $1 (try --help)"
      ;;
  esac
done

case "$SQUASH_COMP" in
  xz|zstd|gzip) ;;
  *) die "--comp must be one of: xz, zstd, gzip (got: $SQUASH_COMP)" ;;
esac

case "$OS_VERSION" in
  *[!0-9A-Za-z._-]*|"") die "SHIVAAY_VERSION contains invalid characters: $OS_VERSION" ;;
esac

# Try to auto-detect a single Ubuntu 24.04 desktop ISO when --iso was not given.
if [[ -z "$ISO_PATH" ]]; then
  shopt -s nullglob
  ISO_CANDIDATES=("$REPO_DIR"/ubuntu-24.04*-desktop-amd64.iso "$PWD"/ubuntu-24.04*-desktop-amd64.iso)
  shopt -u nullglob
  if ((${#ISO_CANDIDATES[@]} == 1)); then
    ISO_PATH="${ISO_CANDIDATES[0]}"
  fi
fi

# ---------------------------------------------------------------------------
# Dry-run mode (no root, no ISO required)
# ---------------------------------------------------------------------------
run_dry_run() {
  log "ShivaayOS build dry-run (no ISO will be modified)"
  local missing=0 file
  DRY_RUN_REQUIRED=(
    branding/os-release
    branding/lsb-release
    branding/issue
    branding/issue.net
    branding/logo/shivaay-logo.png
    branding/wallpaper/shivaay-wallpaper.jpg
    branding/fastfetch/config.jsonc
    branding/fastfetch/shivaay-ascii.txt
    branding/grub/shivaayos.cfg
    branding/plymouth/shivaayos/shivaayos.plymouth
    branding/plymouth/shivaayos/shivaayos.script
    branding/desktop/shivaayos-welcome.desktop
    gnome/dconf/profile/user
    gnome/dconf/01-shivaayos-settings
    gnome/terminal/shivaay-bashrc.sh
    packages/apt-core.txt
    packages/apt-cs-dev.txt
    packages/apt-remove.txt
    packages/flatpak-apps.txt
    scripts/build-iso.sh
    scripts/customize-chroot.sh
    tools/shivaay-cli/shivaay
    tools/shivaay-welcome/shivaay_welcome.py
    tools/asset-gen/make_plymouth_logo.py
  )
  for file in "${DRY_RUN_REQUIRED[@]}"; do
    if [[ ! -s "$REPO_DIR/$file" ]]; then
      warn "missing or empty required file: $file"
      missing=1
    fi
  done
  ((missing == 0)) || die "Dry-run failed: repository is incomplete."
  log "Required repository files present (${#DRY_RUN_REQUIRED[@]} files)"

  for file in packages/apt-core.txt packages/apt-cs-dev.txt packages/flatpak-apps.txt; do
    if ! grep -qE '^[[:space:]]*[^#[:space:]]' "$REPO_DIR/$file"; then
      die "Package list has no active entries: $file"
    fi
  done
  log "Package lists are non-empty"

  if command -v bash >/dev/null 2>&1; then
    bash -n "$REPO_DIR/scripts/build-iso.sh" || die "bash -n failed: scripts/build-iso.sh"
    bash -n "$REPO_DIR/scripts/customize-chroot.sh" || die "bash -n failed: scripts/customize-chroot.sh"
    log "bash -n passed for both build scripts"
  else
    warn "bash not found on this host; skipping shell syntax validation."
  fi

  if command -v python3 >/dev/null 2>&1; then
    python3 - "$REPO_DIR" <<'PY'
import ast
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
for rel in (
    "tools/shivaay-cli/shivaay",
    "tools/shivaay-welcome/shivaay_welcome.py",
    "tools/asset-gen/make_plymouth_logo.py",
):
    path = root / rel
    ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
    print(f"  python syntax OK: {rel}")

config_text = (root / "branding/fastfetch/config.jsonc").read_text(encoding="utf-8")
json.loads(config_text)
print("  fastfetch config.jsonc parses as valid JSON/JSONC")
PY
  else
    warn "python3 not found; skipping Python and JSON validation."
  fi

  local tool
  for tool in xorriso mksquashfs unsquashfs chroot mountpoint sha256sum md5sum tar; do
    if command -v "$tool" >/dev/null 2>&1; then
      log "host tool available: $tool"
    else
      warn "host tool missing (needed for a real build): $tool"
    fi
  done

  if [[ -n "$ISO_PATH" && -f "$ISO_PATH" ]]; then
    log "Base ISO found: $ISO_PATH"
  else
    warn "Base ISO not found: ${ISO_PATH:-<none>} (pass --iso <ubuntu-24.04-desktop-amd64.iso> for a real build)"
  fi

  log "Planned pipeline:"
  log "  1. xorriso extract ISO tree + capture El Torito boot options"
  log "  2. unsquashfs root layer(s): filesystem.squashfs, or minimal*.squashfs layers bottom -> top"
  log "  3. bind-mount /dev, /dev/pts, /proc, /sys, /run; copy DNS; stage repo in /tmp"
  log "  4. chroot: scripts/customize-chroot.sh (branding, packages, dconf, CLI, Welcome, GRUB, Plymouth, Flathub)"
  log "  5. unmount in reverse order; restore resolv.conf and policy-rc.d"
  log "  6. mksquashfs (-comp $SQUASH_COMP) -> update .size, .manifest, md5sum.txt, .disk/info"
  log "  7. xorriso -as mkisofs with captured boot options -> $OUT_PATH"
  log "  8. sha256sum -> $OUT_PATH.sha256"
  log "Dry-run completed successfully."
  exit 0
}

if [[ "$DRY_RUN" == "1" ]]; then
  run_dry_run
fi

# ---------------------------------------------------------------------------
# Preflight checks for a real build
# ---------------------------------------------------------------------------
[[ "${EUID:-$(id -u)}" -eq 0 ]] || die "Real builds need root for mount/chroot. Re-run with sudo, or use --dry-run."

[[ -n "$ISO_PATH" ]] || die "No Ubuntu ISO given. Pass --iso <ubuntu-24.04-desktop-amd64.iso> (or set SHIVAAY_ISO)."
[[ -f "$ISO_PATH" ]] || die "Ubuntu ISO not found: $ISO_PATH"

for tool in xorriso mksquashfs unsquashfs chroot mountpoint umount sha256sum md5sum tar stat find; do
  command -v "$tool" >/dev/null 2>&1 || die "Missing host tool: $tool (install: sudo apt install xorriso squashfs-tools)"
done

mkdir -p "$(dirname "$OUT_PATH")"
OUT_DIR="$(cd "$(dirname "$OUT_PATH")" && pwd)"
OUT_PATH="$OUT_DIR/$(basename "$OUT_PATH")"

if [[ -n "${SHIVAAY_WORK_DIR:-}" ]]; then
  WORK_DIR="$SHIVAAY_WORK_DIR"
  mkdir -p "$WORK_DIR"
else
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/shivaayos-build.XXXXXX")"
fi
ISO_DIR="$WORK_DIR/iso"
ROOTFS="$WORK_DIR/rootfs"

log "ShivaayOS $OS_VERSION build starting"
log "Base ISO : $ISO_PATH"
log "Output   : $OUT_PATH"
log "Work dir : $WORK_DIR"

# ---------------------------------------------------------------------------
# 1. Extract the ISO tree and capture El Torito boot parameters
# ---------------------------------------------------------------------------
log "[1/8] Extracting ISO tree with xorriso"
mkdir -p "$ISO_DIR"
if ! xorriso -osirrox on -indev "$ISO_PATH" -extract / "$ISO_DIR" \
  >"$WORK_DIR/xorriso-extract.log" 2>&1; then
  tail -n 30 "$WORK_DIR/xorriso-extract.log" >&2 || true
  die "xorriso failed to extract the ISO tree."
fi
chmod -R u+w "$ISO_DIR" 2>/dev/null || true

log "[1/8] Capturing El Torito boot parameters (as_mkisofs)"
if ! xorriso -indev "$ISO_PATH" -report_el_torito as_mkisofs \
  >"$WORK_DIR/boot-options.raw" 2>"$WORK_DIR/xorriso-report.log"; then
  tail -n 30 "$WORK_DIR/xorriso-report.log" >&2 || true
  die "xorriso could not report El Torito boot parameters."
fi

parse_boot_options() {
  local raw_file="$1"
  local raw
  raw="$(grep -vE '^([[:space:]]*$|xorriso)' "$raw_file" | tr '\n' ' ')"
  [[ -n "${raw// /}" ]] || die "El Torito report from xorriso was empty."

  # The report is a shell-quoted xorriso/mkisofs option list produced locally by xorriso.
  eval "local -a tokens=($raw)"

  local i token count
  BOOT_OPTS=()
  count=${#tokens[@]}
  i=0
  while ((i < count)); do
    token="${tokens[$i]}"
    case "$token" in
      -V|-A|-p|-publisher|-sysid|-volid)
        # Drop volume metadata flags; ShivaayOS sets its own volume ID.
        i=$((i + 1))
        ;;
      *)
        BOOT_OPTS+=("$token")
        ;;
    esac
    i=$((i + 1))
  done
  ((${#BOOT_OPTS[@]} > 0)) || die "No usable boot options parsed from xorriso report."
  log "Boot options: ${BOOT_OPTS[*]}"
}
parse_boot_options "$WORK_DIR/boot-options.raw"

# ---------------------------------------------------------------------------
# 2. Detect and unsquash the root filesystem layer(s)
# ---------------------------------------------------------------------------
log "[2/8] Detecting squashfs layers"
CASPER_DIR="$ISO_DIR/casper"
[[ -d "$CASPER_DIR" ]] || die "No casper/ directory in the ISO; is this an Ubuntu Desktop ISO?"

detect_squashfs_layers() {
  LAYERS=()
  if [[ -f "$CASPER_DIR/filesystem.squashfs" ]]; then
    LAYERS=("$CASPER_DIR/filesystem.squashfs")
  else
    local layer base
    ORDERED_LAYERS=()
    [[ -f "$CASPER_DIR/minimal.squashfs" ]] && ORDERED_LAYERS+=("$CASPER_DIR/minimal.squashfs")
    FIND_OUT="$WORK_DIR/find-squashfs.txt"
    find "$CASPER_DIR" -maxdepth 1 -type f -name '*.squashfs' | sort > "$FIND_OUT"
    while IFS= read -r layer; do
      base="$(basename "$layer")"
      [[ "$base" == "minimal.squashfs" ]] && continue
      [[ "$base" == *live*.squashfs ]] && continue
      ORDERED_LAYERS+=("$layer")
    done < "$FIND_OUT"
    while IFS= read -r layer; do
      base="$(basename "$layer")"
      [[ "$base" == *live*.squashfs ]] || continue
      ORDERED_LAYERS+=("$layer")
    done < "$FIND_OUT"
    if ((${#ORDERED_LAYERS[@]} == 0)); then
      while IFS= read -r layer; do
        [[ -n "$layer" ]] || continue
        ORDERED_LAYERS+=("$layer")
      done < "$FIND_OUT"
    fi
    ((${#ORDERED_LAYERS[@]} > 0)) || die "No squashfs images found in $CASPER_DIR"
    LAYERS=("${ORDERED_LAYERS[@]}")
  fi

  TARGET_LAYER="${LAYERS[${#LAYERS[@]} - 1]}"
  log "Squashfs layers (bottom -> top):"
  local layer
  for layer in "${LAYERS[@]}"; do
    log "  - $(basename "$layer")"
  done
  log "Customization target layer (repacked): $(basename "$TARGET_LAYER")"
}
detect_squashfs_layers

log "[2/8] Unsquashing root filesystem into $ROOTFS (this takes a few minutes)"
mkdir -p "$ROOTFS"
for layer in "${LAYERS[@]}"; do
  log "  unsquashfs $(basename "$layer")"
  if ! unsquashfs -f -no-progress -d "$ROOTFS" "$layer" >/dev/null 2>"$WORK_DIR/unsquashfs.log"; then
    tail -n 20 "$WORK_DIR/unsquashfs.log" >&2 || true
    die "unsquashfs failed for $layer"
  fi
done
[[ -e "$ROOTFS/etc/os-release" && -e "$ROOTFS/usr/bin" ]] || die "Rootfs is missing /etc/os-release or /usr/bin; unexpected layer layout."
log "Root filesystem ready"

# ---------------------------------------------------------------------------
# 3. Mount virtual filesystems, DNS and policy-rc.d
# ---------------------------------------------------------------------------
log "[3/8] Mounting /dev, /dev/pts, /proc, /sys, /run inside the chroot"
mount_chroot_fs() {
  mkdir -p "$ROOTFS/dev" "$ROOTFS/dev/pts" "$ROOTFS/proc" "$ROOTFS/sys" "$ROOTFS/run"

  mount --bind /dev "$ROOTFS/dev"
  MOUNTS+=("$ROOTFS/dev")

  if ! mount --bind /dev/pts "$ROOTFS/dev/pts" 2>/dev/null; then
    mount -t devpts devpts "$ROOTFS/dev/pts"
  fi
  MOUNTS+=("$ROOTFS/dev/pts")

  mount -t proc proc "$ROOTFS/proc"
  MOUNTS+=("$ROOTFS/proc")

  mount -t sysfs sysfs "$ROOTFS/sys"
  MOUNTS+=("$ROOTFS/sys")

  if mount --bind /run "$ROOTFS/run" 2>/dev/null; then
    MOUNTS+=("$ROOTFS/run")
  else
    warn "Could not bind-mount /run (continuing without it)."
  fi
}
mount_chroot_fs

RESOLV_BACKUP="$WORK_DIR/resolv.conf.orig"
if [[ -e "$ROOTFS/etc/resolv.conf" || -L "$ROOTFS/etc/resolv.conf" ]]; then
  cp -a "$ROOTFS/etc/resolv.conf" "$RESOLV_BACKUP"
  HAD_RESOLV=1
fi
RESOLV_TOUCHED=1
rm -f "$ROOTFS/etc/resolv.conf"
if [[ -f /etc/resolv.conf ]]; then
  cp -L /etc/resolv.conf "$ROOTFS/etc/resolv.conf" || warn "Could not copy host /etc/resolv.conf into the chroot."
  chmod 0644 "$ROOTFS/etc/resolv.conf" 2>/dev/null || true
fi

if [[ ! -e "$ROOTFS/usr/sbin/policy-rc.d" ]]; then
  mkdir -p "$ROOTFS/usr/sbin"
  printf '#!/bin/sh\nexit 101\n' > "$ROOTFS/usr/sbin/policy-rc.d"
  chmod 0755 "$ROOTFS/usr/sbin/policy-rc.d"
  CREATED_POLICY_RC=1
fi

# ---------------------------------------------------------------------------
# 4. Run customization inside the chroot
# ---------------------------------------------------------------------------
log "[4/8] Staging repository and running customize-chroot.sh"
rm -rf "$ROOTFS/tmp/shivaayos-repo"
mkdir -p "$ROOTFS/tmp/shivaayos-repo"
tar -C "$REPO_DIR" \
  --exclude='./.git' \
  --exclude='./dist' \
  --exclude='*.iso' \
  --exclude='*.iso.sha256' \
  --exclude='__pycache__' \
  --exclude='*.pyc' \
  -cf - . | tar -C "$ROOTFS/tmp/shivaayos-repo" -xf -

chroot "$ROOTFS" /usr/bin/env -i \
  HOME=/root \
  TERM=xterm \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  LANG=C.UTF-8 \
  LC_ALL=C.UTF-8 \
  http_proxy="${http_proxy:-}" \
  https_proxy="${https_proxy:-}" \
  no_proxy="${no_proxy:-}" \
  /bin/bash /tmp/shivaayos-repo/scripts/customize-chroot.sh /tmp/shivaayos-repo

rm -rf "$ROOTFS/tmp/shivaayos-repo"

# ---------------------------------------------------------------------------
# 5. Regenerate dpkg manifest (while chroot is still usable), then unmount
# ---------------------------------------------------------------------------
log "[5/8] Generating dpkg manifest and unmounting chroot filesystems"
MANIFEST_FILE="$WORK_DIR/filesystem.manifest"
if chroot "$ROOTFS" dpkg-query -W --showformat='${Package}\t${Version}\n' > "$MANIFEST_FILE" 2>/dev/null; then
  log "Manifest collected ($(wc -l < "$MANIFEST_FILE") packages)"
else
  warn "dpkg-query failed inside the chroot; skipping manifest regeneration."
  rm -f "$MANIFEST_FILE"
fi
cleanup_mounts

# ---------------------------------------------------------------------------
# 6. Repack squashfs + regenerate size, manifest, md5sum.txt and .disk/info
# ---------------------------------------------------------------------------
log "[6/8] Repacking $(basename "$TARGET_LAYER") with mksquashfs -comp $SQUASH_COMP"
rm -f "$TARGET_LAYER"
if ! mksquashfs "$ROOTFS" "$TARGET_LAYER" -noappend -comp "$SQUASH_COMP" -no-progress \
  >"$WORK_DIR/mksquashfs.log" 2>&1; then
  tail -n 30 "$WORK_DIR/mksquashfs.log" >&2 || true
  die "mksquashfs failed."
fi
chmod 0644 "$TARGET_LAYER"

SIZE_FILE="${TARGET_LAYER%.squashfs}.size"
printf '%s\n' "$(stat -c %s "$TARGET_LAYER")" > "$SIZE_FILE"
log "Updated $(basename "$SIZE_FILE") = $(stat -c %s "$TARGET_LAYER") bytes"

if [[ -f "$MANIFEST_FILE" ]]; then
  MANIFEST_TARGET="${TARGET_LAYER%.squashfs}.manifest"
  cp -f "$MANIFEST_FILE" "$MANIFEST_TARGET"
  if [[ -f "$CASPER_DIR/filesystem.manifest" && "$MANIFEST_TARGET" != "$CASPER_DIR/filesystem.manifest" ]]; then
    cp -f "$MANIFEST_FILE" "$CASPER_DIR/filesystem.manifest"
  fi
  log "Updated $(basename "$MANIFEST_TARGET")"
fi

if [[ -d "$ISO_DIR/.disk" ]]; then
  printf 'ShivaayOS %s - Release amd64 (ShivaayOS build %s)\n' "$OS_VERSION" "$(date -u +%Y%m%d)" > "$ISO_DIR/.disk/info"
fi

log "[6/8] Regenerating md5sum.txt"
(
  cd "$ISO_DIR"
  find . -type f \
    ! -name 'md5sum.txt' \
    ! -name 'boot.catalog' \
    ! -name 'boot.cat' \
    -exec md5sum -- {} +
) > "$WORK_DIR/md5sum.txt"
mv -f "$WORK_DIR/md5sum.txt" "$ISO_DIR/md5sum.txt"
log "md5sum.txt covers $(wc -l < "$ISO_DIR/md5sum.txt") files"

# ---------------------------------------------------------------------------
# 7. Build the hybrid UEFI + BIOS bootable ISO
# ---------------------------------------------------------------------------
log "[7/8] Building bootable ISO with xorriso -as mkisofs"
VOLID="ShivaayOS ${OS_VERSION} amd64"
rm -f "$OUT_PATH" "${OUT_PATH}.sha256"

if ! xorriso -as mkisofs \
  -r -J -joliet-long -l \
  -V "$VOLID" \
  -o "$OUT_PATH" \
  "${BOOT_OPTS[@]}" \
  "$ISO_DIR" >"$WORK_DIR/xorriso-build.log" 2>&1; then
  tail -n 40 "$WORK_DIR/xorriso-build.log" >&2 || true
  die "xorriso failed to build the output ISO."
fi
[[ -s "$OUT_PATH" ]] || die "xorriso reported success but $OUT_PATH is missing or empty."

# ---------------------------------------------------------------------------
# 8. Checksum and summary
# ---------------------------------------------------------------------------
log "[8/8] Writing SHA256 checksum"
(
  cd "$OUT_DIR"
  sha256sum "$(basename "$OUT_PATH")" > "$(basename "$OUT_PATH").sha256"
)

OUT_SIZE="$(du -h "$OUT_PATH" | cut -f1)"
log "Build complete!"
log "  ISO      : $OUT_PATH ($OUT_SIZE)"
log "  Checksum : $(cat "${OUT_PATH}.sha256")"
log "Boot it in QEMU / VirtualBox / USB (see docs/TESTING_VM.md)."
