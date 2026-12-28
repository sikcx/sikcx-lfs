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
Comatozze OS development desktop setup

This is a developer convenience for an existing Arch-based test system.
It is NOT the Comatozze OS installer and does not turn another distribution
into a supported Comatozze OS installation. The standalone installer is
specified in docs/INSTALLATION-AND-UPDATES.md and is not complete yet.
EOF
read -r -p "Type COMATOZZE-DEV-SETUP to install this development desktop profile: " answer
[[ "$answer" == "COMATOZZE-DEV-SETUP" ]] || die "Cancelled."
mapfile -t packages < <(grep -Ev '^[[:space:]]*(#.*)?$' "$PACKAGES")
(("${#packages[@]}" > 0)) || die "Package list is empty."
sudo pacman -Syu --needed "${packages[@]}"

sudo install -d /usr/share/gtk-4.0 /usr/local/bin /usr/local/lib/comatozze /usr/share/applications
# Set dark defaults for newly created accounts and the current desktop user.
sudo install -d /etc/skel/.config/gtk-3.0 /etc/skel/.config/gtk-4.0
sudo tee /etc/skel/.config/kdeglobals >/dev/null <<'KDEGLOBALS'
[General]
ColorScheme=BreezeDark
[KDE]
widgetStyle=Breeze
KDEGLOBALS
for gtk_config in /etc/skel/.config/gtk-3.0/settings.ini /etc/skel/.config/gtk-4.0/settings.ini; do
  sudo tee "$gtk_config" >/dev/null <<'GTK'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Breeze-Dark
GTK
done
if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root ]]; then
  user_home="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
  if [[ -n "$user_home" && -d "$user_home" ]]; then
    install -d "$user_home/.config/gtk-3.0" "$user_home/.config/gtk-4.0"
    install -m 0644 /etc/skel/.config/kdeglobals "$user_home/.config/kdeglobals"
    install -m 0644 /etc/skel/.config/gtk-3.0/settings.ini "$user_home/.config/gtk-3.0/settings.ini"
    install -m 0644 /etc/skel/.config/gtk-4.0/settings.ini "$user_home/.config/gtk-4.0/settings.ini"
    chown -R "$SUDO_USER":"$(id -gn "$SUDO_USER")" "$user_home/.config"
  fi
fi

# Install every executable CLI tool with an explicit 0755 mode. The previous
# hand-maintained list could omit tools or reference commands that no longer exist.
tool_count=0
while IFS= read -r -d '' tool_path; do
  tool="$(basename "$tool_path")"
  sudo install -m 0755 "$tool_path" "/usr/local/bin/$tool"
  ((tool_count += 1))
done < <(find "$ROOT/bin" -maxdepth 1 -type f -perm /111 -print0 | sort -z)
(( tool_count > 0 )) || die "No executable Comatozze CLI tools were found."
sudo ln -sfn comatozze-detect-cpu-tier /usr/local/bin/comatozze-cpu-tier

sudo install -m 0644 "$ROOT/customize/comatozze.css" /usr/share/gtk-4.0/comatozze.css
sudo install -m 0644 "$ROOT/customize/comatozze-google.desktop" /usr/share/applications/comatozze-google.desktop
sudo install -m 0755 "$ROOT/scripts/configure-cachyos-repos.sh" /usr/local/lib/comatozze/configure-cachyos-repos.sh
sudo install -m 0755 "$ROOT/scripts/install-comatozze-artwork.sh" /usr/local/lib/comatozze/install-comatozze-artwork.sh
sudo install -d /usr/share/comatozze
version="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || printf 'development-build')"
printf '%s\n' "$version" | sudo tee /usr/share/comatozze/dev-source-commit >/dev/null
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
for service in NetworkManager.service lightdm.service bluetooth.service cups.service power-profiles-daemon.service firewalld.service systemd-timesyncd.service; do
  if systemctl list-unit-files "$service" --no-legend 2>/dev/null | grep -q "$service"; then
    sudo systemctl enable "$service" || printf 'WARNING: could not enable %s\n' "$service" >&2
  fi
done
printf '\nComatozze OS desktop packages, utilities, and artwork are installed.\n'
printf 'Plymouth theme files are installed, but initramfs/bootloader splash activation is not changed automatically.\n'
printf 'Review the kernel boot entries and keep a recovery option before enabling Plymouth.\n'

sudo tee /usr/share/applications/comatozze-backup.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Backup & Migration Center
Comment=Create and verify Arch and CachyOS migration backups
Exec=comatozze-backup
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
sudo tee /usr/share/applications/comatozze-recovery.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Recovery Center
Comment=Browse, verify, inspect and stage migration backups safely
Exec=comatozze-recovery
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
sudo tee /usr/share/applications/comatozze-hardware.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Hardware Center
Comment=Read-only CPU, memory, graphics, storage, network and power inventory
Exec=comatozze-hardware
Icon=computer
Terminal=false
Categories=System;Monitor;
DESKTOP
sudo tee /usr/share/applications/comatozze-installer.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Installer (Preview)
Comment=Graphical drive inspection and read-only installation plan
Exec=comatozze-installer
Icon=system-software-install
Terminal=false
Categories=System;
DESKTOP

sudo tee /usr/share/applications/comatozze-maintenance.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Maintenance Center
Comment=Read-only storage, package database, service and memory checks
Exec=comatozze-maintenance
Icon=utilities-system-monitor
Terminal=false
Categories=System;Monitor;
DESKTOP

sudo tee /usr/share/applications/comatozze-first-boot.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze First Boot Assistant
Comment=Read-only first-run setup checklist
Exec=comatozze-first-boot
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP

sudo tee /usr/share/applications/comatozze-network.desktop >/dev/null <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Network Center
Comment=Read-only connection and DNS diagnostics
Exec=comatozze-network
Icon=network-wired
Terminal=false
Categories=System;Monitor;
DESKTOP

for tool in driver gaming theme security storage; do
  case "$tool" in
    driver) name="Driver Center"; comment="Read-only hardware driver and firmware inventory" ;;
    gaming) name="Gaming Center"; comment="Discover installed game launchers and libraries" ;;
    theme) name="Theme Studio"; comment="Inspect installed KDE and GTK themes" ;;
    security) name="Security Center"; comment="Read-only local security baseline checks" ;;
    storage) name="Storage Center"; comment="Read-only disk and filesystem inventory" ;;
  esac
  sudo tee "/usr/share/applications/comatozze-$tool.desktop" >/dev/null <<DESKTOP
[Desktop Entry]
Type=Application
Name=Comatozze $name
Comment=$comment
Exec=comatozze-$tool
Icon=utilities-system-monitor
Terminal=false
Categories=System;Monitor;
DESKTOP
done
for tool in audio bluetooth display boot logs; do
  case "$tool" in
    audio) name="Audio Center"; comment="Read-only audio server and ALSA diagnostics" ;;
    bluetooth) name="Bluetooth Center"; comment="Read-only Bluetooth controller and service diagnostics" ;;
    display) name="Display Center"; comment="Read-only monitor and graphics diagnostics" ;;
    boot) name="Boot Center"; comment="Read-only boot and kernel diagnostics" ;;
    logs) name="Log Center"; comment="Review recent system warnings and errors" ;;
  esac
  sudo tee "/usr/share/applications/comatozze-$tool.desktop" >/dev/null <<DESKTOP
[Desktop Entry]
Type=Application
Name=Comatozze $name
Comment=$comment
Exec=comatozze-$tool
Icon=utilities-system-monitor
Terminal=false
Categories=System;Monitor;
DESKTOP
done

# Keep the Comatozze Apps category exclusive to first-party Comatozze tools.
# Generic KDE applications are supplied by their own packages and remain in
# their standard Utilities/System categories.
sudo install -d /usr/share/desktop-directories /etc/xdg/menus/applications-merged
sudo tee /usr/share/desktop-directories/comatozze.directory >/dev/null <<'DIRECTORY'
[Desktop Entry]
Type=Directory
Name=Comatozze Apps
Comment=First-party applications and tools included with Comatozze OS
Icon=computer
DIRECTORY
sudo tee /etc/xdg/menus/applications-merged/comatozze.menu >/dev/null <<'MENU'
<!DOCTYPE Menu PUBLIC "-//freedesktop//DTD Menu 1.0//EN"
 "http://www.freedesktop.org/standards/menu-spec/1.0/menu.dtd">
<Menu>
  <Name>Applications</Name>
  <Menu>
    <Name>Comatozze</Name>
    <Directory>comatozze.directory</Directory>
    <Include>
      <Category>Comatozze</Category>
    </Include>
  </Menu>
</Menu>
MENU
while IFS= read -r -d '' desktop; do
  if grep -q '^Categories=' "$desktop"; then
    grep -q '^Categories=.*;Comatozze;' "$desktop" || sudo sed -i '/^Categories=/ s/$/Comatozze;/' "$desktop"
  else
    printf '\nCategories=System;Comatozze;\n' | sudo tee -a "$desktop" >/dev/null
  fi
done < <(find /usr/share/applications -maxdepth 1 -type f -name 'comatozze-*.desktop' -print0)
