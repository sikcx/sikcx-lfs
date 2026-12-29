#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_PROFILE="/usr/share/archiso/configs/releng"
OUT="$ROOT/out"
PROFILE="$OUT/profile"
if [[ $EUID -eq 0 ]]; then
  echo "Run this preparation script as your normal user, not root." >&2
  exit 1
fi
if ! command -v mkarchiso >/dev/null 2>&1; then
  echo "archiso is not installed. On CachyOS/Arch, install it with: sudo pacman -S archiso" >&2
  exit 1
fi
[[ -d "$SOURCE_PROFILE" ]] || { echo "Could not find Archiso releng profile: $SOURCE_PROFILE" >&2; exit 1; }
[[ ! -e "$PROFILE" ]] || { echo "Refusing to overwrite existing profile: $PROFILE" >&2; exit 1; }
mkdir -p "$OUT"
cp -a "$SOURCE_PROFILE" "$PROFILE"
[[ -f "$PROFILE/profiledef.sh" && -f "$PROFILE/pacman.conf" ]] || { echo "Installed releng profile is missing expected files." >&2; exit 1; }
cp "$ROOT/iso/packages.x86_64" "$PROFILE/packages.x86_64"
# Enable multilib for Steam and 32-bit game runtimes.
if grep -q '^#\[multilib\]' "$PROFILE/pacman.conf"; then
  sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' "$PROFILE/pacman.conf"
elif ! grep -q '^\[multilib\]' "$PROFILE/pacman.conf"; then
  printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> "$PROFILE/pacman.conf"
fi
grep -q '^\[multilib\]$' "$PROFILE/pacman.conf" || { echo "Could not enable multilib." >&2; exit 1; }
install -d "$PROFILE/airootfs/usr/share/gtk-4.0" "$PROFILE/airootfs/usr/local/bin" "$PROFILE/airootfs/usr/local/lib/comatozze" "$PROFILE/airootfs/usr/share/applications" "$PROFILE/airootfs/usr/lib/systemd/user"

# Put the installer directly on the live desktop, not only in the application menu.
install -d "$PROFILE/airootfs/etc/skel/Desktop"
cat > "$PROFILE/airootfs/etc/skel/Desktop/Install-Comatozze-OS.desktop" <<'INSTALLER_DESKTOP'
[Desktop Entry]
Type=Application
Name=Install Comatozze OS
Comment=Install Comatozze to a selected UEFI drive
Exec=comatozze-installer
Icon=system-software-install
Terminal=false
Categories=System;
INSTALLER_DESKTOP
chmod 0755 "$PROFILE/airootfs/etc/skel/Desktop/Install-Comatozze-OS.desktop"

# Stage desktop defaults in the overlay itself so they exist before profile
# audits and are present even when the live image is booted.
install -d "$PROFILE/airootfs/etc/skel/.config/gtk-3.0" \
  "$PROFILE/airootfs/etc/skel/.config/gtk-4.0" \
  "$PROFILE/airootfs/etc/systemd" \
  "$PROFILE/airootfs/etc/skel/.config"
cat > "$PROFILE/airootfs/etc/skel/.config/kdeglobals" <<'KDEGLOBALS'
[General]
ColorScheme=BreezeDark
[KDE]
widgetStyle=Breeze
[Icons]
Theme=breeze-dark
KDEGLOBALS
for gtk_config in "$PROFILE/airootfs/etc/skel/.config/gtk-3.0/settings.ini" "$PROFILE/airootfs/etc/skel/.config/gtk-4.0/settings.ini"; do
  cat > "$gtk_config" <<'GTK'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Breeze-Dark
GTK
done
cat > "$PROFILE/airootfs/etc/skel/.config/kded_device_automounterrc" <<'AUTOMOUNTER'
[General]
AutomountEnabled=false
AutomountOnLogin=false
AutomountOnPlugin=false
AUTOMOUNTER
cat > "$PROFILE/airootfs/etc/systemd/zram-generator.conf" <<'ZRAM'
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
ZRAM

# Make the live KDE session start automatically. Archiso does not enable
# display managers merely because their packages are present in packages.x86_64.
install -d "$PROFILE/airootfs/etc/systemd/system"
ln -sfn /usr/lib/systemd/system/graphical.target "$PROFILE/airootfs/etc/systemd/system/default.target"
ln -sfn /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/display-manager.service"
# Enable LIGHTDM exactly as systemctl enable lightdm does: graphical.target
# pulls in the display-manager alias, which resolves to the selected DM.
install -d "$PROFILE/airootfs/etc/systemd/system/graphical.target.wants"
ln -sfn /etc/systemd/system/display-manager.service "$PROFILE/airootfs/etc/systemd/system/graphical.target.wants/display-manager.service"
install -d "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants"
# Archiso may boot into its own live target instead of following default.target.
# Pull LightDM in as soon as systemd reaches basic.target so the graphical
# session does not depend on multi-user.target or a bootloader-specific target.
install -d "$PROFILE/airootfs/etc/systemd/system/basic.target.wants"
ln -sfn /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/basic.target.wants/lightdm.service"
# Start LightDM from multi-user.target as a fallback even if a bootloader entry
# or initramfs ignores the graphical.target kernel override.
ln -sfn /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/lightdm.service"
ln -sfn /usr/lib/systemd/system/NetworkManager.service "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/NetworkManager.service"

# Copy every executable CLI tool from the repository. This avoids a stale
# hard-coded allowlist silently omitting newly added Comatozze applications.
tool_count=0
while IFS= read -r -d '' tool_path; do
  tool="$(basename "$tool_path")"
  install -m 0755 "$tool_path" "$PROFILE/airootfs/usr/local/bin/$tool"
  ((tool_count += 1))
done < <(find "$ROOT/bin" -maxdepth 1 -type f -print0 | sort -z)
(( tool_count > 0 )) || { echo "No executable Comatozze CLI tools were found." >&2; exit 1; }
install -m 0644 "$ROOT/lib/comatozze/installer_plan.py" "$PROFILE/airootfs/usr/local/lib/comatozze/installer_plan.py"
install -m 0644 "$ROOT/lib/comatozze/installer_engine.py" "$PROFILE/airootfs/usr/local/lib/comatozze/installer_engine.py"
install -d "$PROFILE/airootfs/usr/share/comatozze"
install -m 0644 "$ROOT/iso/packages.x86_64" "$PROFILE/airootfs/usr/share/comatozze/packages.x86_64"
install -m 0644 "$ROOT/systemd/user/comatozze-update-check.service" "$PROFILE/airootfs/usr/lib/systemd/user/comatozze-update-check.service"
install -m 0644 "$ROOT/systemd/user/comatozze-update-check.timer" "$PROFILE/airootfs/usr/lib/systemd/user/comatozze-update-check.timer"
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-update-center.desktop" <<'UPDATE_DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Update Center
Comment=Check and install Comatozze and Arch updates
Exec=comatozze-update-center
Icon=system-software-update
Terminal=false
Categories=System;Settings;
UPDATE_DESKTOP
install -d "$PROFILE/airootfs/etc/skel/.config/systemd/user/timers.target.wants"
ln -sfn /usr/lib/systemd/user/comatozze-update-check.timer "$PROFILE/airootfs/etc/skel/.config/systemd/user/timers.target.wants/comatozze-update-check.timer"
source_commit="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || printf unknown)"
printf '%s\n' "$source_commit" > "$PROFILE/airootfs/usr/share/comatozze/source-commit"
install -m 0644 "$ROOT/customize/comatozze.css" "$PROFILE/airootfs/usr/share/gtk-4.0/comatozze.css"
install -m 0755 "$ROOT/scripts/configure-cachyos-repos.sh" "$PROFILE/airootfs/usr/local/lib/comatozze/configure-cachyos-repos.sh"
DESTDIR="$PROFILE/airootfs" bash "$ROOT/scripts/install-comatozze-artwork.sh"
install -m 0755 "$ROOT/scripts/install-comatozze-identity.sh" "$PROFILE/airootfs/usr/local/lib/comatozze/install-comatozze-identity.sh"
# Archiso copies the airootfs overlay before pacman installs the base system.
# Defer os-release branding until the post-pacstrap customization stage so
# the filesystem package can install and own /usr/lib/os-release first.
cat > "$PROFILE/airootfs/root/customize_airootfs.sh" <<'CUSTOMIZE'
#!/usr/bin/env bash
set -Eeuo pipefail

# Ship a dark KDE/GTK default for new live and installed user accounts.
install -d -m 0755 /etc/skel/.config/gtk-3.0 /etc/skel/.config/gtk-4.0
cat > /etc/skel/.config/kdeglobals <<'KDEGLOBALS'
[General]
ColorScheme=BreezeDark
[KDE]
widgetStyle=Breeze
[Icons]
Theme=breeze-dark
KDEGLOBALS
for gtk_config in /etc/skel/.config/gtk-3.0/settings.ini /etc/skel/.config/gtk-4.0/settings.ini; do
  cat > "$gtk_config" <<'GTK'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Breeze-Dark
GTK
done

# Enable compressed RAM swap to reduce avoidable out-of-memory failures on
# modest machines. The cap prevents zram from consuming excessive RAM.
install -d -m 0755 /etc
cat > /etc/systemd/zram-generator.conf <<'ZRAM'
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
ZRAM

# A non-root account is required for a usable graphical live session.
if ! getent group autologin >/dev/null 2>&1; then
  groupadd --system autologin
fi
if ! id comatozze >/dev/null 2>&1; then
  useradd --create-home --groups wheel,audio,video,optical,storage,autologin --shell /bin/bash comatozze
else
  usermod --append --groups autologin comatozze
fi
passwd --lock comatozze

# The live-only installer can elevate only the fixed installer engine and config.
# This rule is present in the live image only, never copied into installed systems.
install -d -m 0755 /etc/sudoers.d
printf 'comatozze ALL=(root) NOPASSWD: /usr/bin/python /usr/local/lib/comatozze/installer_engine.py --config /tmp/comatozze-installer-%s.json\n' "$(id -u comatozze)" > /etc/sudoers.d/90-comatozze-installer
chmod 0440 /etc/sudoers.d/90-comatozze-installer
visudo -cf /etc/sudoers.d/90-comatozze-installer

# Enable services using systemd's own unit metadata after pacstrap has installed
# the actual unit files. --root keeps this fully offline inside the image build.
systemctl --root=/ set-default graphical.target
systemctl --root=/ enable lightdm.service
systemctl --root=/ enable NetworkManager.service
systemctl --root=/ enable bluetooth.service
systemctl --root=/ enable power-profiles-daemon.service
systemctl --root=/ enable firewalld.service
systemctl --root=/ enable cups.service
systemctl --root=/ enable systemd-timesyncd.service
systemctl --root=/ is-enabled lightdm.service
systemctl --root=/ is-enabled NetworkManager.service
systemctl --root=/ is-enabled bluetooth.service
systemctl --root=/ is-enabled power-profiles-daemon.service
systemctl --root=/ is-enabled firewalld.service
systemctl --root=/ is-enabled cups.service
systemctl --root=/ is-enabled systemd-timesyncd.service

# The live desktop deliberately receives no passwordless root access.
# This prevents accidental or application-triggered writes to internal disks.
install -d -m 0755 /etc/lightdm/lightdm.conf.d

cat > /etc/lightdm/lightdm.conf.d/20-comatozze-autologin.conf <<'LIGHTDM'
[Seat:*]
autologin-user=comatozze
autologin-session=plasma
LIGHTDM

bash /usr/local/lib/comatozze/install-comatozze-identity.sh /
CUSTOMIZE
chmod 0755 "$PROFILE/airootfs/root/customize_airootfs.sh"
bash "$ROOT/scripts/configure-comatozze-plymouth-profile.sh" "$PROFILE"
# Mirror boot diagnostics to the QEMU serial console as well as the local display.
# This lets automated VM checks distinguish a real live boot from a black screen.
while IFS= read -r -d '' boot_config; do
  sed -E -i '/^[[:space:]]*(APPEND|options|linux|linuxefi)[[:space:]]/ {
    /console=ttyS0/! s/$/ console=ttyS0,115200n8 systemd.log_target=console systemd.log_level=info/
    /systemd\.unit=/! s/$/ systemd.unit=graphical.target/
  }' "$boot_config"
done < <(find "$PROFILE" -type f \
  \( -path '*/grub/*.cfg' -o -path '*/syslinux/*.cfg' -o -path '*/efiboot/loader/entries/*.conf' \) -print0)
# Generic KDE applications keep their normal KDE menu categories.
# Only Comatozze-owned launchers are collected in the dedicated Comatozze Apps menu.
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-control-center.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Control Center
Comment=System information, diagnostics, package tools and performance profiles
Exec=comatozze-center
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-packages.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Package Manager
Comment=Manage native packages and review community build recipes
Exec=konsole -e comatozze-pkg
Icon=system-software-install
Terminal=false
Categories=System;PackageManager;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-migration.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Migration and Backup
Comment=Back up CachyOS user data and restore it safely
Exec=konsole --hold -e comatozze-migrate help
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-installer.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Install Comatozze OS
Comment=Install Comatozze to a selected UEFI drive
Exec=comatozze-installer
Icon=system-software-install
Terminal=false
Categories=System;
DESKTOP
sed -i \
  -e 's/^iso_name=.*/iso_name="comatozze"/' \
  -e 's/^iso_label=.*/iso_label="COMATOZZE_LIVE"/' \
  -e 's/^iso_publisher=.*/iso_publisher="Comatozze OS Project"/' \
  -e 's/^iso_application=.*/iso_application="Comatozze OS Live"/' \
  "$PROFILE/profiledef.sh"
# Use Zstandard for the live root filesystem. XZ's -9e-style SquashFS
# compression is needlessly slow and memory-heavy on modest build hosts.
sed -i \
  -e "s/^airootfs_image_tool_options=.*/airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '6' '-b' '1M')/" \
  "$PROFILE/profiledef.sh"
grep -q "^airootfs_image_tool_options=.*'zstd'.*'6'" "$PROFILE/profiledef.sh" || {
  echo "Failed to configure Zstandard SquashFS compression." >&2
  exit 1
}
echo "Prepared profile: $PROFILE"
echo "Installed Comatozze OS utilities, artwork, desktop launchers, and Plymouth boot splash configuration into the live profile."
echo "Review the profile before building. Then build explicitly with:"
printf 'sudo mkarchiso -v -w %q -o %q %q\n' "$OUT/work" "$OUT/iso" "$PROFILE"
echo "This creates a live ISO only; it does not install or repartition your host."

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-backup.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Backup & Migration Center
Comment=Create and verify Arch and CachyOS migration backups
Exec=comatozze-backup
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-recovery.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Recovery Center
Comment=Browse, verify, inspect and stage migration backups safely
Exec=comatozze-recovery
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-hardware.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Hardware Center
Comment=Read-only CPU, memory, graphics, storage, network and power inventory
Exec=comatozze-hardware
Icon=computer
Terminal=false
Categories=System;Monitor;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-welcome.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Welcome to Comatozze OS
Comment=Start here: system status, control center, installer and tools
Exec=comatozze-welcome
Icon=computer
Terminal=false
Categories=System;
DESKTOP

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-maintenance.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Maintenance Center
Comment=Read-only storage, package database, service and memory checks
Exec=comatozze-maintenance
Icon=utilities-system-monitor
Terminal=false
Categories=System;Monitor;
DESKTOP

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-first-boot.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze First Boot Assistant
Comment=Read-only first-run setup checklist
Exec=comatozze-first-boot
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-network.desktop" <<'DESKTOP'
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
  cat > "$PROFILE/airootfs/usr/share/applications/comatozze-$tool.desktop" <<DESKTOP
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
  cat > "$PROFILE/airootfs/usr/share/applications/comatozze-$tool.desktop" <<DESKTOP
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

# Add a dedicated top-level KDE application-menu category for Comatozze tools.
# Every Comatozze launcher is tagged with the custom XDG category and collected
# by applications-merged so it appears alongside Games and Development.
install -d "$PROFILE/airootfs/usr/share/desktop-directories" \
  "$PROFILE/airootfs/etc/xdg/menus/applications-merged"
cat > "$PROFILE/airootfs/usr/share/desktop-directories/comatozze.directory" <<'DIRECTORY'
[Desktop Entry]
Type=Directory
Name=Comatozze Apps
Comment=Tools and utilities included with Comatozze OS
Icon=computer
DIRECTORY
cat > "$PROFILE/airootfs/etc/xdg/menus/applications-merged/comatozze.menu" <<'MENU'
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
    grep -q '^Categories=.*;Comatozze;' "$desktop" || sed -i '/^Categories=/ s/$/Comatozze;/' "$desktop"
  else
    printf '\nCategories=System;Comatozze;\n' >> "$desktop"
  fi
done < <(find "$PROFILE/airootfs/usr/share/applications" -maxdepth 1 -type f -name 'comatozze-*.desktop' -print0)
 "$PROFILE/pacman.conf" || { echo "Could not enable multilib." >&2; exit 1; }
install -d "$PROFILE/airootfs/usr/share/gtk-4.0" "$PROFILE/airootfs/usr/local/bin" "$PROFILE/airootfs/usr/local/lib/comatozze" "$PROFILE/airootfs/usr/share/applications"

# Put the installer directly on the live desktop, not only in the application menu.
install -d "$PROFILE/airootfs/etc/skel/Desktop"
cat > "$PROFILE/airootfs/etc/skel/Desktop/Install-Comatozze-OS.desktop" <<'INSTALLER_DESKTOP'
[Desktop Entry]
Type=Application
Name=Install Comatozze OS
Comment=Install Comatozze to a selected UEFI drive
Exec=comatozze-installer
Icon=system-software-install
Terminal=false
Categories=System;
INSTALLER_DESKTOP
chmod 0755 "$PROFILE/airootfs/etc/skel/Desktop/Install-Comatozze-OS.desktop"

# Stage desktop defaults in the overlay itself so they exist before profile
# audits and are present even when the live image is booted.
install -d "$PROFILE/airootfs/etc/skel/.config/gtk-3.0" \
  "$PROFILE/airootfs/etc/skel/.config/gtk-4.0" \
  "$PROFILE/airootfs/etc/systemd" \
  "$PROFILE/airootfs/etc/skel/.config"
cat > "$PROFILE/airootfs/etc/skel/.config/kdeglobals" <<'KDEGLOBALS'
[General]
ColorScheme=BreezeDark
[KDE]
widgetStyle=Breeze
[Icons]
Theme=breeze-dark
KDEGLOBALS
for gtk_config in "$PROFILE/airootfs/etc/skel/.config/gtk-3.0/settings.ini" "$PROFILE/airootfs/etc/skel/.config/gtk-4.0/settings.ini"; do
  cat > "$gtk_config" <<'GTK'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Breeze-Dark
GTK
done
cat > "$PROFILE/airootfs/etc/skel/.config/kded_device_automounterrc" <<'AUTOMOUNTER'
[General]
AutomountEnabled=false
AutomountOnLogin=false
AutomountOnPlugin=false
AUTOMOUNTER
cat > "$PROFILE/airootfs/etc/systemd/zram-generator.conf" <<'ZRAM'
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
ZRAM

# Make the live KDE session start automatically. Archiso does not enable
# display managers merely because their packages are present in packages.x86_64.
install -d "$PROFILE/airootfs/etc/systemd/system"
ln -sfn /usr/lib/systemd/system/graphical.target "$PROFILE/airootfs/etc/systemd/system/default.target"
ln -sfn /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/display-manager.service"
# Enable LIGHTDM exactly as systemctl enable lightdm does: graphical.target
# pulls in the display-manager alias, which resolves to the selected DM.
install -d "$PROFILE/airootfs/etc/systemd/system/graphical.target.wants"
ln -sfn /etc/systemd/system/display-manager.service "$PROFILE/airootfs/etc/systemd/system/graphical.target.wants/display-manager.service"
install -d "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants"
# Archiso may boot into its own live target instead of following default.target.
# Pull LightDM in as soon as systemd reaches basic.target so the graphical
# session does not depend on multi-user.target or a bootloader-specific target.
install -d "$PROFILE/airootfs/etc/systemd/system/basic.target.wants"
ln -sfn /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/basic.target.wants/lightdm.service"
# Start LightDM from multi-user.target as a fallback even if a bootloader entry
# or initramfs ignores the graphical.target kernel override.
ln -sfn /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/lightdm.service"
ln -sfn /usr/lib/systemd/system/NetworkManager.service "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/NetworkManager.service"

# Copy every executable CLI tool from the repository. This avoids a stale
# hard-coded allowlist silently omitting newly added Comatozze applications.
tool_count=0
while IFS= read -r -d '' tool_path; do
  tool="$(basename "$tool_path")"
  install -m 0755 "$tool_path" "$PROFILE/airootfs/usr/local/bin/$tool"
  ((tool_count += 1))
done < <(find "$ROOT/bin" -maxdepth 1 -type f -perm /111 -print0 | sort -z)
(( tool_count > 0 )) || { echo "No executable Comatozze CLI tools were found." >&2; exit 1; }
install -m 0644 "$ROOT/lib/comatozze/installer_plan.py" "$PROFILE/airootfs/usr/local/lib/comatozze/installer_plan.py"
install -m 0644 "$ROOT/lib/comatozze/installer_engine.py" "$PROFILE/airootfs/usr/local/lib/comatozze/installer_engine.py"
install -d "$PROFILE/airootfs/usr/share/comatozze"
install -m 0644 "$ROOT/iso/packages.x86_64" "$PROFILE/airootfs/usr/share/comatozze/packages.x86_64"
install -m 0644 "$ROOT/customize/comatozze.css" "$PROFILE/airootfs/usr/share/gtk-4.0/comatozze.css"
install -m 0755 "$ROOT/scripts/configure-cachyos-repos.sh" "$PROFILE/airootfs/usr/local/lib/comatozze/configure-cachyos-repos.sh"
DESTDIR="$PROFILE/airootfs" bash "$ROOT/scripts/install-comatozze-artwork.sh"
install -m 0755 "$ROOT/scripts/install-comatozze-identity.sh" "$PROFILE/airootfs/usr/local/lib/comatozze/install-comatozze-identity.sh"
# Archiso copies the airootfs overlay before pacman installs the base system.
# Defer os-release branding until the post-pacstrap customization stage so
# the filesystem package can install and own /usr/lib/os-release first.
cat > "$PROFILE/airootfs/root/customize_airootfs.sh" <<'CUSTOMIZE'
#!/usr/bin/env bash
set -Eeuo pipefail

# Ship a dark KDE/GTK default for new live and installed user accounts.
install -d -m 0755 /etc/skel/.config/gtk-3.0 /etc/skel/.config/gtk-4.0
cat > /etc/skel/.config/kdeglobals <<'KDEGLOBALS'
[General]
ColorScheme=BreezeDark
[KDE]
widgetStyle=Breeze
[Icons]
Theme=breeze-dark
KDEGLOBALS
for gtk_config in /etc/skel/.config/gtk-3.0/settings.ini /etc/skel/.config/gtk-4.0/settings.ini; do
  cat > "$gtk_config" <<'GTK'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Breeze-Dark
GTK
done

# Enable compressed RAM swap to reduce avoidable out-of-memory failures on
# modest machines. The cap prevents zram from consuming excessive RAM.
install -d -m 0755 /etc
cat > /etc/systemd/zram-generator.conf <<'ZRAM'
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
ZRAM

# A non-root account is required for a usable graphical live session.
if ! getent group autologin >/dev/null 2>&1; then
  groupadd --system autologin
fi
if ! id comatozze >/dev/null 2>&1; then
  useradd --create-home --groups wheel,audio,video,optical,storage,autologin --shell /bin/bash comatozze
else
  usermod --append --groups autologin comatozze
fi
passwd --lock comatozze

# The live-only installer can elevate only the fixed installer engine and config.
# This rule is present in the live image only, never copied into installed systems.
install -d -m 0755 /etc/sudoers.d
printf 'comatozze ALL=(root) NOPASSWD: /usr/bin/python /usr/local/lib/comatozze/installer_engine.py --config /tmp/comatozze-installer-%s.json\n' "$(id -u comatozze)" > /etc/sudoers.d/90-comatozze-installer
chmod 0440 /etc/sudoers.d/90-comatozze-installer
visudo -cf /etc/sudoers.d/90-comatozze-installer

# Enable services using systemd's own unit metadata after pacstrap has installed
# the actual unit files. --root keeps this fully offline inside the image build.
systemctl --root=/ set-default graphical.target
systemctl --root=/ enable lightdm.service
systemctl --root=/ enable NetworkManager.service
systemctl --root=/ enable bluetooth.service
systemctl --root=/ enable power-profiles-daemon.service
systemctl --root=/ enable firewalld.service
systemctl --root=/ enable cups.service
systemctl --root=/ enable systemd-timesyncd.service
systemctl --root=/ is-enabled lightdm.service
systemctl --root=/ is-enabled NetworkManager.service
systemctl --root=/ is-enabled bluetooth.service
systemctl --root=/ is-enabled power-profiles-daemon.service
systemctl --root=/ is-enabled firewalld.service
systemctl --root=/ is-enabled cups.service
systemctl --root=/ is-enabled systemd-timesyncd.service

# The live desktop deliberately receives no passwordless root access.
# This prevents accidental or application-triggered writes to internal disks.
install -d -m 0755 /etc/lightdm/lightdm.conf.d

cat > /etc/lightdm/lightdm.conf.d/20-comatozze-autologin.conf <<'LIGHTDM'
[Seat:*]
autologin-user=comatozze
autologin-session=plasma
LIGHTDM

bash /usr/local/lib/comatozze/install-comatozze-identity.sh /
CUSTOMIZE
chmod 0755 "$PROFILE/airootfs/root/customize_airootfs.sh"
bash "$ROOT/scripts/configure-comatozze-plymouth-profile.sh" "$PROFILE"
# Mirror boot diagnostics to the QEMU serial console as well as the local display.
# This lets automated VM checks distinguish a real live boot from a black screen.
while IFS= read -r -d '' boot_config; do
  sed -E -i '/^[[:space:]]*(APPEND|options|linux|linuxefi)[[:space:]]/ {
    /console=ttyS0/! s/$/ console=ttyS0,115200n8 systemd.log_target=console systemd.log_level=info/
    /systemd\.unit=/! s/$/ systemd.unit=graphical.target/
  }' "$boot_config"
done < <(find "$PROFILE" -type f \
  \( -path '*/grub/*.cfg' -o -path '*/syslinux/*.cfg' -o -path '*/efiboot/loader/entries/*.conf' \) -print0)
# Generic KDE applications keep their normal KDE menu categories.
# Only Comatozze-owned launchers are collected in the dedicated Comatozze Apps menu.
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-control-center.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Control Center
Comment=System information, diagnostics, package tools and performance profiles
Exec=comatozze-center
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-packages.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Package Manager
Comment=Manage native packages and review community build recipes
Exec=konsole -e comatozze-pkg
Icon=system-software-install
Terminal=false
Categories=System;PackageManager;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-migration.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Migration and Backup
Comment=Back up CachyOS user data and restore it safely
Exec=konsole --hold -e comatozze-migrate help
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-installer.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Install Comatozze OS
Comment=Install Comatozze to a selected UEFI drive
Exec=comatozze-installer
Icon=system-software-install
Terminal=false
Categories=System;
DESKTOP
sed -i \
  -e 's/^iso_name=.*/iso_name="comatozze"/' \
  -e 's/^iso_label=.*/iso_label="COMATOZZE_LIVE"/' \
  -e 's/^iso_publisher=.*/iso_publisher="Comatozze OS Project"/' \
  -e 's/^iso_application=.*/iso_application="Comatozze OS Live"/' \
  "$PROFILE/profiledef.sh"
# Use Zstandard for the live root filesystem. XZ's -9e-style SquashFS
# compression is needlessly slow and memory-heavy on modest build hosts.
sed -i \
  -e "s/^airootfs_image_tool_options=.*/airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '6' '-b' '1M')/" \
  "$PROFILE/profiledef.sh"
grep -q "^airootfs_image_tool_options=.*'zstd'.*'6'" "$PROFILE/profiledef.sh" || {
  echo "Failed to configure Zstandard SquashFS compression." >&2
  exit 1
}
echo "Prepared profile: $PROFILE"
echo "Installed Comatozze OS utilities, artwork, desktop launchers, and Plymouth boot splash configuration into the live profile."
echo "Review the profile before building. Then build explicitly with:"
printf 'sudo mkarchiso -v -w %q -o %q %q\n' "$OUT/work" "$OUT/iso" "$PROFILE"
echo "This creates a live ISO only; it does not install or repartition your host."

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-backup.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Backup & Migration Center
Comment=Create and verify Arch and CachyOS migration backups
Exec=comatozze-backup
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-recovery.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Recovery Center
Comment=Browse, verify, inspect and stage migration backups safely
Exec=comatozze-recovery
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-hardware.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Hardware Center
Comment=Read-only CPU, memory, graphics, storage, network and power inventory
Exec=comatozze-hardware
Icon=computer
Terminal=false
Categories=System;Monitor;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/comatozze-welcome.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Welcome to Comatozze OS
Comment=Start here: system status, control center, installer and tools
Exec=comatozze-welcome
Icon=computer
Terminal=false
Categories=System;
DESKTOP

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-maintenance.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Maintenance Center
Comment=Read-only storage, package database, service and memory checks
Exec=comatozze-maintenance
Icon=utilities-system-monitor
Terminal=false
Categories=System;Monitor;
DESKTOP

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-first-boot.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze First Boot Assistant
Comment=Read-only first-run setup checklist
Exec=comatozze-first-boot
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP

cat > "$PROFILE/airootfs/usr/share/applications/comatozze-network.desktop" <<'DESKTOP'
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
  cat > "$PROFILE/airootfs/usr/share/applications/comatozze-$tool.desktop" <<DESKTOP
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
  cat > "$PROFILE/airootfs/usr/share/applications/comatozze-$tool.desktop" <<DESKTOP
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

# Add a dedicated top-level KDE application-menu category for Comatozze tools.
# Every Comatozze launcher is tagged with the custom XDG category and collected
# by applications-merged so it appears alongside Games and Development.
install -d "$PROFILE/airootfs/usr/share/desktop-directories" \
  "$PROFILE/airootfs/etc/xdg/menus/applications-merged"
cat > "$PROFILE/airootfs/usr/share/desktop-directories/comatozze.directory" <<'DIRECTORY'
[Desktop Entry]
Type=Directory
Name=Comatozze Apps
Comment=Tools and utilities included with Comatozze OS
Icon=computer
DIRECTORY
cat > "$PROFILE/airootfs/etc/xdg/menus/applications-merged/comatozze.menu" <<'MENU'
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
    grep -q '^Categories=.*;Comatozze;' "$desktop" || sed -i '/^Categories=/ s/$/Comatozze;/' "$desktop"
  else
    printf '\nCategories=System;Comatozze;\n' >> "$desktop"
  fi
done < <(find "$PROFILE/airootfs/usr/share/applications" -maxdepth 1 -type f -name 'comatozze-*.desktop' -print0)
