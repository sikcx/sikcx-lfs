#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES="$ROOT/iso/packages.x86_64"
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || die "Run as your normal user; this script uses sudo."
command -v sudo >/dev/null 2>&1 || die "sudo is required."
command -v pacman >/dev/null 2>&1 || die "This script requires an Arch-based system with pacman."
[[ -r "$PACKAGES" ]] || die "Package profile missing: $PACKAGES"
cat <<'EOF'
Comatozze OS post-install setup

This installs the Comatozze OS desktop package profile, desktop utilities,
and the Comatozze OS wallpaper, SDDM background, and Plymouth theme.
It does not partition disks, change bootloader configuration, or enable
CachyOS repositories. Review the package list before continuing.
EOF
read -r -p "Type COMATOZZE to install this desktop profile: " answer
[[ "$answer" == "COMATOZZE" ]] || die "Cancelled."
mapfile -t packages < <(grep -Ev '^[[:space:]]*(#.*)?$' "$PACKAGES")
(("${#packages[@]}" > 0)) || die "Package list is empty."
sudo pacman -Syu --needed "${packages[@]}"

sudo install -d /usr/share/gtk-4.0 /usr/local/bin /usr/local/lib/comatozze /usr/share/applications
for tool in goon-pkg goon-deb goonctl goon-doctor goon-detect-cpu-tier goon-cachyos goon-center goon-install goon-migrate comatozze comatozze-doctor; do
  sudo install -m 0755 "$ROOT/bin/$tool" "/usr/local/bin/$tool"
done
for pair in "comatozze-pkg:goon-pkg" "comatozze-deb:goon-deb" "comatozze-center:goon-center" "comatozze-cachyos:goon-cachyos" "comatozze-install:goon-install" "comatozze-migrate:goon-migrate" "comatozze-cpu-tier:goon-detect-cpu-tier"; do
  name="${pair%%:*}"; target="${pair#*:}"
  sudo ln -sfn "$target" "/usr/local/bin/$name"
done
sudo install -m 0644 "$ROOT/customize/comatozze.css" /usr/share/gtk-4.0/comatozze.css
sudo install -m 0644 "$ROOT/customize/comatozze-google.desktop" /usr/share/applications/comatozze-google.desktop
sudo install -m 0755 "$ROOT/scripts/configure-cachyos-repos.sh" /usr/local/lib/comatozze/configure-cachyos-repos.sh
sudo install -m 0755 "$ROOT/scripts/install-comatozze-artwork.sh" /usr/local/lib/comatozze/install-comatozze-artwork.sh
sudo install -m 0755 "$ROOT/scripts/update-comatozze.sh" /usr/local/lib/comatozze/update-comatozze.sh
sudo install -d /usr/share/comatozze
version="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || printf 'unknown')"
printf '%s\n' "$version" | sudo tee /usr/share/comatozze/version >/dev/null
sudo bash "$ROOT/scripts/install-comatozze-artwork.sh"

sudo tee /usr/share/applications/comatozze-control-center.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Control Center
Comment=System information, diagnostics, package tools and performance profiles
Exec=comatozze-center
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP
sudo tee /usr/share/applications/comatozze-packages.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Package Manager
Comment=Manage native packages and review community build recipes
Exec=konsole -e comatozze-pkg
Icon=system-software-install
Terminal=false
Categories=System;PackageManager;
DESKTOP
for service in NetworkManager.service sddm.service bluetooth.service cups.service power-profiles-daemon.service; do
  if systemctl list-unit-files "$service" --no-legend 2>/dev/null | grep -q "$service"; then
    sudo systemctl enable "$service" || printf 'WARNING: could not enable %s\n' "$service" >&2
  fi
done
printf '\nComatozze OS desktop packages, utilities, and artwork are installed.\n'
printf 'Plymouth theme files are installed, but initramfs/bootloader splash activation is not changed automatically.\n'
printf 'Review the kernel boot entries and keep a recovery option before enabling Plymouth.\n'
