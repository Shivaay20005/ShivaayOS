#!/usr/bin/env bash
# ShivaayOS — chroot customization script.
#
# Run inside the unsquashed Ubuntu 24.04 rootfs as root:
#   bash /path/to/ShivaayOS/scripts/customize-chroot.sh [/path/to/ShivaayOS]
#
# The script is idempotent: re-running it does not duplicate lines in
# /etc/bash.bashrc, /etc/default/grub or package state.

set -euo pipefail

REPO_DIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
export DEBIAN_FRONTEND=noninteractive
export APT_LISTCHANGES_FRONTEND=none
export NEEDRESTART_MODE=a
export ENABLE_DESKTOP_AUTOSTART=0
FLATHUB_REPO="https://dl.flathub.org/repo/flathub.flatpakrepo"

log()  { printf '\033[1;36m[shivaayos]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[shivaayos] WARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[shivaayos] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  die "customize-chroot.sh must run as root inside the chroot."
fi

[[ -f "$REPO_DIR/branding/os-release" ]] || die "Repo not found at $REPO_DIR (missing branding/os-release)."
cd "$REPO_DIR"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
read_pkg_list() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  sed -e 's/#.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$file" | grep -v '^$' || true
}

inject_bashrc_block() {
  local target="$1"
  local begin="# >>> shivaayos bashrc >>>"
  local end="# <<< shivaayos bashrc <<<"
  local tmp
  mkdir -p "$(dirname "$target")"
  [[ -f "$target" ]] || : > "$target"
  tmp="$(mktemp "${target}.shivaay.XXXXXX")"
  awk -v begin="$begin" -v end="$end" '
    $0 == begin { skip = 1; next }
    $0 == end   { skip = 0; next }
    !skip       { print }
  ' "$target" > "$tmp"
  {
    printf '%s\n' "$begin"
    printf 'if [ -r /usr/share/shivaayos/shivaay-bashrc.sh ]; then\n'
    printf '  . /usr/share/shivaayos/shivaay-bashrc.sh\n'
    printf 'fi\n'
    printf '%s\n' "$end"
  } >> "$tmp"
  chmod --reference="$target" "$tmp" 2>/dev/null || chmod 0644 "$tmp"
  mv "$tmp" "$target"
}

# ---------------------------------------------------------------------------
# 1. Identity & branding
# ---------------------------------------------------------------------------
log "Installing ShivaayOS branding"
install -m 0644 branding/os-release /etc/os-release
install -m 0644 branding/lsb-release /etc/lsb-release
install -m 0644 branding/issue /etc/issue
install -m 0644 branding/issue.net /etc/issue.net

[[ -s branding/wallpaper/shivaay-wallpaper.jpg ]] || die "branding/wallpaper/shivaay-wallpaper.jpg is missing or empty."
[[ -s branding/logo/shivaay-logo.png ]] || die "branding/logo/shivaay-logo.png is missing or empty."
install -d -m 0755 /usr/share/backgrounds
install -m 0644 branding/wallpaper/shivaay-wallpaper.jpg /usr/share/backgrounds/shivaay-wallpaper.jpg
chmod 0644 /usr/share/backgrounds/shivaay-wallpaper.jpg

# Golden Shivaay emblem used by the app menu, .desktop icons and Plymouth.
install -d -m 0755 /usr/share/icons/hicolor/512x512/apps /usr/share/pixmaps
install -m 0644 branding/logo/shivaay-logo.png /usr/share/icons/hicolor/512x512/apps/shivaayos-logo.png
install -m 0644 branding/logo/shivaay-logo.png /usr/share/pixmaps/shivaayos-logo.png
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor 2>/dev/null || true
fi

if [[ -f /etc/casper.conf ]]; then
  sed -i 's/^export BUILD_SYSTEM=.*/export BUILD_SYSTEM="ShivaayOS"/' /etc/casper.conf || true
  sed -i 's/^export USERFULLNAME=.*/export USERFULLNAME="ShivaayOS Live User"/' /etc/casper.conf || true
fi

# ---------------------------------------------------------------------------
# 2. Package delta
# ---------------------------------------------------------------------------
log "Refreshing APT package index"
apt-get update

log "Collecting package lists (apt-core + apt-cs-dev)"
PKG_WORK="$(mktemp -d "${TMPDIR:-/tmp}/shivaayos-pkgs.XXXXXX")"
trap 'rm -rf "$PKG_WORK"' EXIT

{
  read_pkg_list packages/apt-core.txt
  read_pkg_list packages/apt-cs-dev.txt
} | awk 'NF && !seen[$0]++' > "$PKG_WORK/install.txt"

INSTALL_PKGS=()
while IFS= read -r pkg; do
  [[ -n "$pkg" ]] || continue
  if apt-cache show "$pkg" >/dev/null 2>&1; then
    INSTALL_PKGS+=("$pkg")
  else
    warn "Package not available in the configured archives, skipping: $pkg"
  fi
done < "$PKG_WORK/install.txt"

if ((${#INSTALL_PKGS[@]} > 0)); then
  log "Installing ${#INSTALL_PKGS[@]} packages (everyday desktop + CS dev core)"
  apt-get install -y --no-install-recommends "${INSTALL_PKGS[@]}"
else
  warn "No installable packages resolved from the lists; skipping apt install."
fi

log "Checking optional bloat removal list"
read_pkg_list packages/apt-remove.txt > "$PKG_WORK/remove.txt"
REMOVE_PKGS=()
while IFS= read -r pkg; do
  [[ -n "$pkg" ]] || continue
  if dpkg-query -W -f='${Status}\n' "$pkg" 2>/dev/null | grep -q "install ok installed"; then
    REMOVE_PKGS+=("$pkg")
  fi
done < "$PKG_WORK/remove.txt"

if ((${#REMOVE_PKGS[@]} > 0)); then
  log "Removing optional packages: ${REMOVE_PKGS[*]}"
  apt-get purge -y "${REMOVE_PKGS[@]}"
fi
apt-get autoremove --purge -y
rm -rf "$PKG_WORK"
trap - EXIT

# ---------------------------------------------------------------------------
# 3. GNOME dconf defaults
# ---------------------------------------------------------------------------
log "Installing GNOME dconf defaults"
install -Dm 0644 gnome/dconf/profile/user /etc/dconf/profile/user
install -Dm 0644 gnome/dconf/01-shivaayos-settings /etc/dconf/db/local.d/01-shivaayos-settings
if command -v dconf >/dev/null 2>&1; then
  dconf update
else
  warn "dconf binary not found; skipping 'dconf update'."
fi

# ---------------------------------------------------------------------------
# 4. Terminal profile & bashrc snippet
# ---------------------------------------------------------------------------
log "Installing ShivaayOS shell profile"
install -Dm 0644 gnome/terminal/shivaay-bashrc.sh /usr/share/shivaayos/shivaay-bashrc.sh
inject_bashrc_block /etc/bash.bashrc

# ---------------------------------------------------------------------------
# 5. shivaay CLI, Welcome app, fastfetch config
# ---------------------------------------------------------------------------
log "Installing shivaay CLI and fastfetch branding"
install -Dm 0755 tools/shivaay-cli/shivaay /usr/local/bin/shivaay
install -Dm 0644 branding/fastfetch/shivaay-ascii.txt /usr/share/shivaayos/shivaay-ascii.txt
install -Dm 0644 branding/fastfetch/config.jsonc /etc/skel/.config/fastfetch/config.jsonc
install -Dm 0644 branding/fastfetch/config.jsonc /root/.config/fastfetch/config.jsonc

log "Installing ShivaayOS Welcome app"
install -Dm 0755 tools/shivaay-welcome/shivaay_welcome.py /usr/local/bin/shivaay-welcome
install -Dm 0644 branding/desktop/shivaayos-welcome.desktop /usr/share/applications/shivaayos-welcome.desktop
AUTOSTART_FILE=/etc/xdg/autostart/shivaayos-welcome.desktop
install -Dm 0644 branding/desktop/shivaayos-welcome.desktop "$AUTOSTART_FILE"
sed -i 's|^Exec=shivaay-welcome$|Exec=shivaay-welcome --autostart|' "$AUTOSTART_FILE"
sed -i '/^X-GNOME-Autostart-enabled=/d; /^X-GNOME-Autostart-Delay=/d' "$AUTOSTART_FILE"
{
  printf 'X-GNOME-Autostart-enabled=true\n'
  printf 'X-GNOME-Autostart-Delay=3\n'
} >> "$AUTOSTART_FILE"
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi

# ---------------------------------------------------------------------------
# 6. Plymouth theme (skipped gracefully if Plymouth is absent)
# ---------------------------------------------------------------------------
install_plymouth_theme() {
  if [[ ! -d /usr/share/plymouth/themes ]]; then
    warn "Plymouth is not present in this rootfs; skipping boot theme."
    return 0
  fi
  local theme_dir="/usr/share/plymouth/themes/shivaayos"
  install -d -m 0755 "$theme_dir"
  install -m 0644 branding/plymouth/shivaayos/shivaayos.plymouth "$theme_dir/shivaayos.plymouth"
  install -m 0644 branding/plymouth/shivaayos/shivaayos.script "$theme_dir/shivaayos.script"

  if [[ -s branding/logo/shivaay-logo.png ]]; then
    install -m 0644 branding/logo/shivaay-logo.png "$theme_dir/logo.png"
  elif command -v python3 >/dev/null 2>&1; then
    if ! python3 tools/asset-gen/make_plymouth_logo.py "$theme_dir/logo.png" >/dev/null; then
      warn "Could not generate Plymouth logo.png; leaving the previously installed theme untouched."
      return 0
    fi
  else
    warn "No logo asset and python3 not available; cannot install Plymouth logo.png, skipping theme activation."
    return 0
  fi

  if command -v update-alternatives >/dev/null 2>&1; then
    update-alternatives --install \
      /usr/share/plymouth/themes/default.plymouth default.plymouth \
      "$theme_dir/shivaayos.plymouth" 200 >/dev/null || warn "update-alternatives --install failed for default.plymouth"
    update-alternatives --set default.plymouth "$theme_dir/shivaayos.plymouth" >/dev/null \
      || warn "update-alternatives --set default.plymouth failed"
  else
    warn "update-alternatives not found; Plymouth theme copied but not registered."
  fi

  if [[ -f /usr/share/plymouth/plymouthd.defaults ]]; then
    sed -i 's/^Theme=.*/Theme=shivaayos/' /usr/share/plymouth/plymouthd.defaults || true
  fi
  log "Plymouth theme installed at $theme_dir"
}
install_plymouth_theme

# ---------------------------------------------------------------------------
# 7. GRUB defaults
# ---------------------------------------------------------------------------
log "Installing GRUB defaults"
install -Dm 0644 branding/grub/shivaayos.cfg /etc/default/grub.d/99-shivaayos.cfg
# Older builds copied the wallpaper into /boot/grub; remove that stale file.
rm -f /boot/grub/shivaayos-wallpaper.jpg
if [[ -f /etc/default/grub ]]; then
  if grep -q '^GRUB_DISTRIBUTOR=' /etc/default/grub; then
    sed -i 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="ShivaayOS"/' /etc/default/grub
  else
    printf '\nGRUB_DISTRIBUTOR="ShivaayOS"\n' >> /etc/default/grub
  fi
fi
if command -v update-grub >/dev/null 2>&1; then
  update-grub || warn "update-grub failed inside the chroot; GRUB refreshes automatically on install / kernel updates."
else
  warn "update-grub not found; skipping GRUB config regeneration."
fi

# ---------------------------------------------------------------------------
# 8. Flathub remote (best effort; the Welcome app can also add it per-user)
# ---------------------------------------------------------------------------
if command -v flatpak >/dev/null 2>&1; then
  log "Registering Flathub remote"
  flatpak remote-add --if-not-exists --system flathub "$FLATHUB_REPO" \
    || warn "Could not register Flathub system-wide in the chroot (network or D-Bus unavailable). The Welcome app can add it per-user later."
else
  warn "flatpak not installed; skipping Flathub remote registration."
fi

# ---------------------------------------------------------------------------
# 9. Sanity checks
# ---------------------------------------------------------------------------
log "Running smoke checks"
/usr/local/bin/shivaay --version >/dev/null || die "shivaay CLI failed to start."
/usr/local/bin/shivaay cheatsheet git >/dev/null || die "shivaay cheatsheet is broken."
/usr/local/bin/shivaay fetch >/dev/null || die "shivaay fetch failed inside chroot (is /proc mounted?)."
/usr/local/bin/shivaay doctor >/dev/null || die "shivaay doctor is broken."
if [[ -x /usr/local/bin/shivaay-welcome ]]; then
  /usr/local/bin/shivaay-welcome --version >/dev/null || die "shivaay-welcome failed to start."
fi
log "Smoke checks passed"

# ---------------------------------------------------------------------------
# 10. Cleanup: APT caches and temporary files
# ---------------------------------------------------------------------------
log "Cleaning APT and temporary caches"
apt-get clean
rm -rf /var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/* 2>/dev/null || true
find /tmp -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null || true
find /var/tmp -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null || true

log "ShivaayOS chroot customization complete."
