#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [[ $EUID -eq 0 ]]; then
  echo "Run tests as an unprivileged user." >&2
  exit 1
fi

mkdir -p "$TMP/bin" "$TMP/profile/airootfs/usr/local/bin" \
  "$TMP/profile/airootfs/usr/local/lib/comatozze" \
  "$TMP/profile/airootfs/usr/share/applications" \
  "$TMP/profile/airootfs/etc/skel/Desktop" \
  "$TMP/profile/airootfs/usr/share/desktop-directories" \
  "$TMP/profile/airootfs/etc/xdg/menus/applications-merged"
cat > "$TMP/bin/pacman" <<'PACMAN'
#!/usr/bin/env bash
[[ "$1" == "-Si" && "$2" == "present" ]]
PACMAN
chmod +x "$TMP/bin/pacman"
printf 'present\n' > "$TMP/present.list"
PATH="$TMP/bin:$PATH" bash "$ROOT/scripts/check-package-resolution.sh" "$TMP/present.list" > "$TMP/package-ok.log"
grep -q 'All listed names resolve' "$TMP/package-ok.log"
# The build must not rename large Archiso work trees into accumulating backups.
grep -Fq -- "-name 'work.backup*'" "$ROOT/scripts/build-comatozze-iso.sh"
grep -q 'Removed stale Archiso work backup' "$ROOT/scripts/build-comatozze-iso.sh"
grep -Fq "printf '%s\\n' \"\$source_commit\"" "$ROOT/scripts/create-archiso-profile.sh"
grep -Fq '"$PROFILE/airootfs/usr/lib/systemd/user"' "$ROOT/scripts/create-archiso-profile.sh"
grep -Fq 's/systemd\.unit=[^[:space:]]+/systemd.unit=graphical.target/' "$ROOT/scripts/create-archiso-profile.sh"
grep -Fq 'systemd did not reach graphical.target' "$ROOT/scripts/comatozze-iso-smoke-test.sh"
grep -Fq 'ln -sfn /usr/lib/systemd/system/lightdm.service /etc/systemd/system/multi-user.target.wants/lightdm.service' "$ROOT/scripts/create-archiso-profile.sh"
grep -Fq 'test -x /usr/bin/lightdm' "$ROOT/scripts/create-archiso-profile.sh"
grep -Fq 'test -f /usr/lib/systemd/system/lightdm.service' "$ROOT/scripts/create-archiso-profile.sh"
[[ $(grep -Fc '# Put the installer directly on the live desktop' "$ROOT/scripts/create-archiso-profile.sh") -eq 1 ]]
if grep -Eq '^[[:space:]]+"\$PROFILE/pacman[.]conf" [|][|]' "$ROOT/scripts/create-archiso-profile.sh"; then
  echo "Archiso profile generator contains a stray duplicate tail." >&2
  exit 1
fi
if grep -Fq -- 'mv -- "$path" "$backup"' "$ROOT/scripts/build-comatozze-iso.sh"; then
  echo "Clean builds must not preserve unbounded work backups." >&2
  exit 1
fi

printf 'present\nmissing\n' > "$TMP/missing.list"
if PATH="$TMP/bin:$PATH" bash "$ROOT/scripts/check-package-resolution.sh" "$TMP/missing.list" > "$TMP/package-missing.log" 2>&1; then
  echo "Package resolver test failed to reject an unavailable package." >&2
  exit 1
fi
grep -q 'MISSING missing' "$TMP/package-missing.log"

grep -Fxq grub "$ROOT/iso/packages.x86_64"
if grep -Fxq ngrub "$ROOT/iso/packages.x86_64"; then
  echo "Invalid GRUB package name in ISO package list." >&2
  exit 1
fi
cp "$ROOT/iso/packages.x86_64" "$TMP/profile/packages.x86_64"
printf '#!/usr/bin/env bash\n' > "$TMP/profile/profiledef.sh"
printf '[options]\n' > "$TMP/profile/pacman.conf"
install -d "$TMP/profile/airootfs/etc/systemd/system" "$TMP/profile/airootfs/root" \
  "$TMP/profile/airootfs/etc/skel/.config/gtk-4.0" "$TMP/profile/airootfs/etc/skel/.config/gtk-3.0"
cat > "$TMP/profile/airootfs/etc/skel/.config/kdeglobals" <<'KDEGLOBALS'
[General]
ColorScheme=BreezeDark
KDEGLOBALS
for gtk_config in "$TMP/profile/airootfs/etc/skel/.config/gtk-3.0/settings.ini" "$TMP/profile/airootfs/etc/skel/.config/gtk-4.0/settings.ini"; do
  printf '[Settings]\ngtk-application-prefer-dark-theme=1\ngtk-theme-name=Breeze-Dark\n' > "$gtk_config"
done
install -d "$TMP/profile/airootfs/etc/systemd"
cat > "$TMP/profile/airootfs/etc/skel/.config/kded_device_automounterrc" <<'AUTOMOUNTER'
[General]
AutomountEnabled=false
AutomountOnLogin=false
AutomountOnPlugin=false
AUTOMOUNTER
cat > "$TMP/profile/airootfs/etc/systemd/zram-generator.conf" <<'ZRAM'
[zram0]
zram-size = min(ram / 2, 4096)
compression-algorithm = zstd
ZRAM
mkdir -p "$TMP/profile/airootfs/etc/sysctl.d"
cat > "$TMP/profile/airootfs/etc/sysctl.d/99-comatozze-memory.conf" <<'SYSCTL'
vm.swappiness = 100
vm.page-cluster = 0
vm.vfs_cache_pressure = 50
SYSCTL
grep -Fq 'vm.swappiness = 100' "$TMP/profile/airootfs/etc/sysctl.d/99-comatozze-memory.conf"
grep -Fq 'vm.page-cluster = 0' "$TMP/profile/airootfs/etc/sysctl.d/99-comatozze-memory.conf"
grep -Fq 'vm.vfs_cache_pressure = 50' "$TMP/profile/airootfs/etc/sysctl.d/99-comatozze-memory.conf"
grep -Fq 'cat > /etc/sysctl.d/99-comatozze-memory.conf' "$ROOT/scripts/create-archiso-profile.sh"
grep -Fq '"$PROFILE/airootfs/etc/sysctl.d"' "$ROOT/scripts/create-archiso-profile.sh"
ln -s /usr/lib/systemd/system/lightdm.service "$TMP/profile/airootfs/etc/systemd/system/display-manager.service"
ln -s /usr/lib/systemd/system/graphical.target "$TMP/profile/airootfs/etc/systemd/system/default.target"
install -d "$TMP/profile/airootfs/etc/systemd/system/graphical.target.wants"
ln -s /etc/systemd/system/display-manager.service "$TMP/profile/airootfs/etc/systemd/system/graphical.target.wants/display-manager.service"
ln -s /usr/lib/systemd/system/lightdm.service "$TMP/profile/airootfs/etc/systemd/system/graphical.target.wants/lightdm.service"
install -d "$TMP/profile/airootfs/etc/systemd/system/multi-user.target.wants"
ln -s /usr/lib/systemd/system/lightdm.service "$TMP/profile/airootfs/etc/systemd/system/multi-user.target.wants/lightdm.service"
install -d "$TMP/profile/airootfs/etc/systemd/system/basic.target.wants"
ln -s /usr/lib/systemd/system/lightdm.service "$TMP/profile/airootfs/etc/systemd/system/basic.target.wants/lightdm.service"
cat > "$TMP/profile/airootfs/root/customize_airootfs.sh" <<'CUSTOMIZE'
#!/usr/bin/env bash
useradd --create-home comatozze
autologin-user=comatozze
autologin-session=plasma
systemctl --root=/ set-default graphical.target
systemctl --root=/ enable lightdm.service
systemctl --root=/ enable NetworkManager.service
systemctl --root=/ enable bluetooth.service
systemctl --root=/ enable power-profiles-daemon.service
systemctl --root=/ enable firewalld.service
systemctl --root=/ enable cups.service
systemctl --root=/ enable systemd-timesyncd.service
printf 'comatozze ALL=(root) NOPASSWD: /usr/bin/python3 /usr/local/lib/comatozze/installer_engine.py --config /tmp/comatozze-installer-1000.json\n' > /etc/sudoers.d/90-comatozze-installer
CUSTOMIZE

while IFS= read -r -d '' source_tool; do
  tool="$(basename "$source_tool")"
  install -m 0755 "$source_tool" "$TMP/profile/airootfs/usr/local/bin/$tool"
done < <(find "$ROOT/bin" -maxdepth 1 -type f -perm /111 -print0)
install -m 0644 "$ROOT/lib/comatozze/installer_plan.py" \
  "$TMP/profile/airootfs/usr/local/lib/comatozze/installer_plan.py"
install -m 0644 "$ROOT/lib/comatozze/installer_gui.py" \
  "$TMP/profile/airootfs/usr/local/lib/comatozze/installer_gui.py"
install -m 0644 "$ROOT/lib/comatozze/support_bundle.py" \
  "$TMP/profile/airootfs/usr/local/lib/comatozze/support_bundle.py"
install -m 0755 "$ROOT/scripts/comatozze-qemu-installer-agent.py" \
  "$TMP/profile/airootfs/usr/local/lib/comatozze-qemu-installer-agent.py"
install -d "$TMP/profile/airootfs/usr/lib/systemd/system" \
  "$TMP/profile/airootfs/etc/systemd/system/multi-user.target.wants"
install -m 0644 "$ROOT/systemd/comatozze-qemu-installer-test.service" \
  "$TMP/profile/airootfs/usr/lib/systemd/system/comatozze-qemu-installer-test.service"
ln -s /usr/lib/systemd/system/comatozze-qemu-installer-test.service \
  "$TMP/profile/airootfs/etc/systemd/system/multi-user.target.wants/comatozze-qemu-installer-test.service"
cat > "$TMP/profile/airootfs/usr/share/desktop-directories/comatozze.directory" <<'DIRECTORY'
[Desktop Entry]
Type=Directory
Name=Comatozze Apps
DIRECTORY
cat > "$TMP/profile/airootfs/etc/xdg/menus/applications-merged/comatozze.menu" <<'MENU'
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
cat > "$TMP/profile/airootfs/usr/share/applications/comatozze-installer.desktop" <<'INSTALLER'
[Desktop Entry]
Type=Application
Name=Install Comatozze OS
Exec=comatozze-installer
INSTALLER
cat > "$TMP/profile/airootfs/etc/skel/Desktop/Install-Comatozze-OS.desktop" <<'INSTALLER_SHORTCUT'
[Desktop Entry]
Type=Application
Name=Install Comatozze OS
Exec=comatozze-installer
INSTALLER_SHORTCUT
DESTDIR="$TMP/profile/airootfs" bash "$ROOT/scripts/install-comatozze-artwork.sh"
cat > "$TMP/profile/airootfs/usr/share/applications/comatozze-control-center.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze Control Center
Exec=comatozze-center
DESKTOP

bash "$ROOT/scripts/audit-archiso-profile.sh" "$TMP/profile" > "$TMP/profile-ok.log"
grep -q 'passed' "$TMP/profile-ok.log"

printf 'tampered-package\n' >> "$TMP/profile/packages.x86_64"
if bash "$ROOT/scripts/audit-archiso-profile.sh" "$TMP/profile" > "$TMP/profile-bad.log" 2>&1; then
  echo "Profile audit test failed to detect a changed package list." >&2
  exit 1
fi
grep -q 'package list differs' "$TMP/profile-bad.log"

echo "Arch edition helper tests passed."
