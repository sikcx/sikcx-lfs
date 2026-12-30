#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PROFILE="$TMP/profile"
mkdir -p "$PROFILE/airootfs/usr/local/bin" "$PROFILE/airootfs/usr/local/lib/comatozze" "$PROFILE/airootfs/usr/share/applications" "$PROFILE/airootfs/etc/skel/Desktop"
printf 'iso_name="fixture"\n' > "$PROFILE/profiledef.sh"
: > "$PROFILE/pacman.conf"
cp "$ROOT/iso/packages.x86_64" "$PROFILE/packages.x86_64"
tools=(comatozze comatozze-doctor comatozze-pkg comatozze-migrate comatozze-installer comatozze-install-plan comatozze-welcome comatozze-center comatozze-recovery comatozze-hardware comatozze-maintenance comatozze-first-boot comatozze-network comatozze-desktop comatozze-system-monitor comatozze-driver comatozze-gaming comatozze-theme comatozze-security comatozze-storage comatozze-audio comatozze-bluetooth comatozze-display comatozze-boot comatozze-logs comatozze-software)
for tool in "${tools[@]}"; do printf '#!/bin/sh\nexit 0\n' > "$PROFILE/airootfs/usr/local/bin/$tool"; chmod 0755 "$PROFILE/airootfs/usr/local/bin/$tool"; done
# Mirror create-archiso-profile.sh: stage every executable source CLI,
# including tools added after the original fixture allowlist was written.
while IFS= read -r -d '' source_tool; do
  install -m 0755 "$source_tool" "$PROFILE/airootfs/usr/local/bin/$(basename "$source_tool")"
done < <(find "$ROOT/bin" -maxdepth 1 -type f -perm /111 -print0 | sort -z)
printf '# installer module fixture\n' > "$PROFILE/airootfs/usr/local/lib/comatozze/installer_plan.py"
install -m 0644 "$ROOT/lib/comatozze/installer_gui.py" "$PROFILE/airootfs/usr/local/lib/comatozze/installer_gui.py"
printf '[Desktop Entry]\nExec=comatozze-installer\n' > "$PROFILE/airootfs/usr/share/applications/comatozze-installer.desktop"
printf '[Desktop Entry]\nExec=comatozze-installer\n' > "$PROFILE/airootfs/etc/skel/Desktop/Install-Comatozze-OS.desktop"
# Stage the real opt-in QEMU agent and its systemd unit exactly as the
# profile builder does; the audit verifies both files and the enablement link.
install -D -m 0755 "$ROOT/scripts/comatozze-qemu-installer-agent.py" \
  "$PROFILE/airootfs/usr/local/lib/comatozze-qemu-installer-agent.py"
install -D -m 0644 "$ROOT/systemd/comatozze-qemu-installer-test.service" \
  "$PROFILE/airootfs/usr/lib/systemd/system/comatozze-qemu-installer-test.service"
install -d "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants"
ln -s /usr/lib/systemd/system/comatozze-qemu-installer-test.service \
  "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/comatozze-qemu-installer-test.service"
# Extract the exact live customization script emitted by the profile builder.
# This keeps the audit fixture aligned with the real image rather than a stub.
install -d "$PROFILE/airootfs/root"
awk '
  found { if ($0 == "CUSTOMIZE") exit; print }
  /customize_airootfs\.sh.*<<.CUSTOMIZE./ { found=1 }
' "$ROOT/scripts/create-archiso-profile.sh" > "$PROFILE/airootfs/root/customize_airootfs.sh"
[[ -s "$PROFILE/airootfs/root/customize_airootfs.sh" ]] || {
  echo "Could not extract live-user customization script from profile builder." >&2
  exit 1
}
chmod 0755 "$PROFILE/airootfs/root/customize_airootfs.sh"
# Stage profile-overlay defaults and systemd links created by the real builder.
install -d "$PROFILE/airootfs/etc/skel/.config/gtk-4.0" \
  "$PROFILE/airootfs/etc/skel/.config" \
  "$PROFILE/airootfs/etc/systemd" \
  "$PROFILE/airootfs/etc/systemd/system/graphical.target.wants" \
  "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants" \
  "$PROFILE/airootfs/etc/systemd/system/basic.target.wants" \
  "$PROFILE/airootfs/etc/xdg/menus/applications-merged" \
  "$PROFILE/airootfs/usr/share/desktop-directories"
cat > "$PROFILE/airootfs/etc/skel/.config/kdeglobals" <<'KDEGLOBALS'
[General]
ColorScheme=BreezeDark
[KDE]
widgetStyle=Breeze
[Icons]
Theme=breeze-dark
KDEGLOBALS
cat > "$PROFILE/airootfs/etc/skel/.config/gtk-4.0/settings.ini" <<'GTK'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Breeze-Dark
GTK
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
ln -s /usr/lib/systemd/system/graphical.target "$PROFILE/airootfs/etc/systemd/system/default.target"
ln -s /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/display-manager.service"
ln -s /etc/systemd/system/display-manager.service "$PROFILE/airootfs/etc/systemd/system/graphical.target.wants/display-manager.service"
ln -s /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/graphical.target.wants/lightdm.service"
ln -s /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/lightdm.service"
ln -s /usr/lib/systemd/system/lightdm.service "$PROFILE/airootfs/etc/systemd/system/basic.target.wants/lightdm.service"
cat > "$PROFILE/airootfs/usr/share/desktop-directories/comatozze.directory" <<'DIRECTORY'
[Desktop Entry]
Type=Directory
Name=Comatozze Apps
Comment=Tools and utilities included with Comatozze OS
Icon=computer
DIRECTORY
cat > "$PROFILE/airootfs/etc/xdg/menus/applications-merged/comatozze.menu" <<'MENU'
<!DOCTYPE Menu PUBLIC "-//freedesktop//DTD Menu 1.0//EN"
 "http://www.freedesktop.org/standards/menu-spec/1.0/desktop-menu.dtd">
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
printf '[Desktop Entry]\nExec=comatozze-center\n' > "$PROFILE/airootfs/usr/share/applications/comatozze-center.desktop"
bash "$ROOT/scripts/audit-archiso-profile.sh" "$PROFILE"

rm "$PROFILE/airootfs/usr/local/bin/comatozze-center"
if bash "$ROOT/scripts/audit-archiso-profile.sh" "$PROFILE" >/dev/null 2>&1; then
  echo "Audit incorrectly accepted a missing executable." >&2; exit 1
fi
printf '#!/bin/sh\nexit 0\n' > "$PROFILE/airootfs/usr/local/bin/comatozze-center"
chmod 0755 "$PROFILE/airootfs/usr/local/bin/comatozze-center"
printf '[Desktop Entry]\nExec=comatozze-not-installed\n' > "$PROFILE/airootfs/usr/share/applications/broken.desktop"
if bash "$ROOT/scripts/audit-archiso-profile.sh" "$PROFILE" >/dev/null 2>&1; then
  echo "Audit incorrectly accepted a broken launcher reference." >&2; exit 1
fi
rm "$PROFILE/airootfs/usr/share/applications/broken.desktop"
printf '# package mismatch\n' >> "$PROFILE/packages.x86_64"
if bash "$ROOT/scripts/audit-archiso-profile.sh" "$PROFILE" >/dev/null 2>&1; then
  echo "Audit incorrectly accepted a mismatched package list." >&2; exit 1
fi
echo "Comatozze Archiso staged-profile audit tests passed."
