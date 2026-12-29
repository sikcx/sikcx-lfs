#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="${1:-$ROOT/out/profile}"
PACKAGES="$ROOT/iso/packages.x86_64"
fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || fail "Run as a normal user."
[[ -d "$PROFILE" && ! -L "$PROFILE" ]] || fail "Profile directory not found or is a symlink: $PROFILE"
for required in profiledef.sh pacman.conf packages.x86_64 airootfs; do
  [[ -e "$PROFILE/$required" && ! -L "$PROFILE/$required" ]] || fail "Missing or unsafe profile component: $required"
done
bash -n "$PROFILE/profiledef.sh" || fail "profiledef.sh has invalid Bash syntax"
cmp -s "$PACKAGES" "$PROFILE/packages.x86_64" || fail "Profile package list differs from iso/packages.x86_64; regenerate or review it."
grep -Fq 'find "$ROOT/bin" -maxdepth 1 -type f -perm /111 -print0' "$ROOT/scripts/create-archiso-profile.sh" || fail "Profile builder must stage only executable CLI tools."

BIN="$PROFILE/airootfs/usr/local/bin"
LIB="$PROFILE/airootfs/usr/local/lib/comatozze"
APPS="$PROFILE/airootfs/usr/share/applications"
for tool in comatozze comatozze-doctor comatozze-pkg comatozze-migrate comatozze-installer comatozze-install-plan comatozze-welcome comatozze-center comatozze-recovery comatozze-hardware comatozze-maintenance comatozze-first-boot comatozze-network comatozze-desktop comatozze-system-monitor comatozze-driver comatozze-gaming comatozze-theme comatozze-security comatozze-storage comatozze-audio comatozze-bluetooth comatozze-display comatozze-boot comatozze-logs comatozze-software; do
  [[ -x "$BIN/$tool" && ! -L "$BIN/$tool" ]] || fail "Missing executable in live image: $tool"
done
# Every executable CLI file in the source tree must be present and executable
# in the live image, not just the older fixed list above.
while IFS= read -r -d '' source_tool; do
  tool="$(basename "$source_tool")"
  [[ -x "$BIN/$tool" && ! -L "$BIN/$tool" ]] || fail "Source CLI tool is missing or not executable in live image: $tool"
done < <(find "$ROOT/bin" -maxdepth 1 -type f -perm /111 -print0)
[[ -s "$LIB/installer_plan.py" && ! -L "$LIB/installer_plan.py" ]] || fail "Missing installer planning library in live image"
[[ -s "$LIB/support_bundle.py" && ! -L "$LIB/support_bundle.py" ]] || fail "Missing support-bundle generator in live image"
[[ -x "$BIN/comatozze-support-bundle" && ! -L "$BIN/comatozze-support-bundle" ]] || fail "Missing executable support-bundle command in live image"
QEMU_TEST_AGENT="$PROFILE/airootfs/usr/local/lib/comatozze-qemu-installer-agent.py"
[[ -s "$QEMU_TEST_AGENT" && -x "$QEMU_TEST_AGENT" && ! -L "$QEMU_TEST_AGENT" ]] || fail "Missing opt-in QEMU installer test agent in live image"
QEMU_TEST_UNIT="$PROFILE/airootfs/usr/lib/systemd/system/comatozze-qemu-installer-test.service"
QEMU_TEST_WANTS="$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/comatozze-qemu-installer-test.service"
[[ -s "$QEMU_TEST_UNIT" && ! -L "$QEMU_TEST_UNIT" ]] || fail "Missing QEMU installer test unit"
[[ -L "$QEMU_TEST_WANTS" && "$(readlink "$QEMU_TEST_WANTS")" == "/usr/lib/systemd/system/comatozze-qemu-installer-test.service" ]] || fail "QEMU installer test unit is not enabled in the live profile"
grep -Fq 'COMATOZZE-QEMU-INSTALL-TEST-v1' "$QEMU_TEST_AGENT" || fail "QEMU installer agent opt-in token is missing"
grep -Fq 'CZ-QEMU-INSTALL-TEST' "$QEMU_TEST_AGENT" || fail "QEMU installer agent disk serial guard is missing"
[[ -f "$PROFILE/airootfs/root/customize_airootfs.sh" ]] || fail "Live-user customization script is missing."
grep -Fq 'useradd --create-home' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "Live desktop account creation is missing."
grep -Fq 'autologin-user=comatozze' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "LightDM live autologin is not configured."
grep -Fq 'autologin-session=plasma' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "LightDM Plasma session is not configured."
[[ ! -e "$PROFILE/airootfs/etc/sudoers.d/99-comatozze-live" ]] || fail "Live desktop must not grant passwordless root access."
grep -Fq 'systemctl --root=/ set-default graphical.target' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "Live image must set graphical.target using systemd."
grep -Fq 'systemctl --root=/ enable lightdm.service' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "Live image must enable LightDM using its installed unit metadata."
grep -Fq 'systemctl --root=/ enable NetworkManager.service' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "Live image must enable NetworkManager using its installed unit metadata."
grep -Fq 'ColorScheme=BreezeDark' "$PROFILE/airootfs/etc/skel/.config/kdeglobals" || fail "Dark KDE default is missing."
grep -Fq 'gtk-application-prefer-dark-theme=1' "$PROFILE/airootfs/etc/skel/.config/gtk-4.0/settings.ini" || fail "Dark GTK default is missing."
grep -Fq 'zram-size = min(ram / 2, 4096)' "$PROFILE/airootfs/etc/systemd/zram-generator.conf" || fail "Bounded zram configuration is missing."
grep -Fxq zram-generator "$PACKAGES" || fail "zram-generator package is missing."
AUTOMOUNTER="$PROFILE/airootfs/etc/skel/.config/kded_device_automounterrc"
grep -Fq 'AutomountEnabled=false' "$AUTOMOUNTER" || fail "Live desktop must not automatically mount internal or removable volumes."
grep -Fq 'AutomountOnLogin=false' "$AUTOMOUNTER" || fail "Automatic volume mounting at login must be disabled."
if grep -Fxq archinstall "$PACKAGES" || grep -Fxq partitionmanager "$PACKAGES"; then
  fail "Disk-writing installer/partition GUI tools must not ship in the live environment."
fi
for package in inxi lm_sensors upower usbutils nvme-cli plasma-firewall kinfocenter ksystemstats vulkan-tools libva-utils iw; do
  grep -Fxq "$package" "$PACKAGES" || fail "Laptop diagnostics or desktop package is missing: $package"
done
grep -Fq 'systemctl --root=/ enable bluetooth.service' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "Bluetooth service is not enabled."
grep -Fq 'systemctl --root=/ enable power-profiles-daemon.service' "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "Power profiles service is not enabled."
for service in firewalld.service cups.service systemd-timesyncd.service; do
  grep -Fq "systemctl --root=/ enable $service" "$PROFILE/airootfs/root/customize_airootfs.sh" || fail "Required service is not enabled: $service"
done
for package in btop fastfetch gwenview okular vlc kcalc filelight kde-gtk-config kdeconnect ffmpegthumbs kdegraphics-thumbnailers firewalld; do
  grep -Fxq "$package" "$PACKAGES" || fail "Everyday desktop package is missing: $package"
done
grep -Fq 'console=ttyS0,115200n8' "$ROOT/scripts/create-archiso-profile.sh" || fail "Serial boot diagnostics are not configured."
grep -Fq 'systemd.unit=graphical.target' "$ROOT/scripts/create-archiso-profile.sh" || fail "Live boot entries must explicitly select graphical.target."
PLYMOUTH_SCRIPT="$ROOT/scripts/configure-comatozze-plymouth-profile.sh"
grep -Fq 'hooks.insert(index, "plymouth")' "$PLYMOUTH_SCRIPT" || fail "Plymouth must be enabled in the live initramfs."
grep -Fq 'splash' "$PLYMOUTH_SCRIPT" || fail "Plymouth splash kernel parameter is missing."
grep -Fq 'bootscreen.png' "$ROOT/scripts/install-comatozze-artwork.sh" || fail "Comatozze boot artwork is missing."
DM="$PROFILE/airootfs/etc/systemd/system/display-manager.service"
DEFAULT_TARGET="$PROFILE/airootfs/etc/systemd/system/default.target"
[[ -L "$DM" && "$(readlink "$DM")" == "/usr/lib/systemd/system/lightdm.service" ]] || fail "Live display-manager.service must point to LightDM."
[[ -L "$DEFAULT_TARGET" && "$(readlink "$DEFAULT_TARGET")" == "/usr/lib/systemd/system/graphical.target" ]] || fail "Live default.target must select graphical.target."
DM_WANTS="$PROFILE/airootfs/etc/systemd/system/graphical.target.wants/display-manager.service"
[[ -L "$DM_WANTS" && "$(readlink "$DM_WANTS")" == "/etc/systemd/system/display-manager.service" ]] || fail "graphical.target must pull in the display-manager.service alias."
GRAPHICAL_LIGHTDM_WANTS="$PROFILE/airootfs/etc/systemd/system/graphical.target.wants/lightdm.service"
[[ -L "$GRAPHICAL_LIGHTDM_WANTS" && "$(readlink "$GRAPHICAL_LIGHTDM_WANTS")" == "/usr/lib/systemd/system/lightdm.service" ]] || fail "graphical.target must pull in the concrete LightDM unit directly."
LIGHTDM_WANTS="$PROFILE/airootfs/etc/systemd/system/multi-user.target.wants/lightdm.service"
[[ -L "$LIGHTDM_WANTS" && "$(readlink "$LIGHTDM_WANTS")" == "/usr/lib/systemd/system/lightdm.service" ]] || fail "multi-user.target must start LightDM as a graphical boot fallback."
BASIC_WANTS="$PROFILE/airootfs/etc/systemd/system/basic.target.wants/lightdm.service"
[[ -L "$BASIC_WANTS" && "$(readlink "$BASIC_WANTS")" == "/usr/lib/systemd/system/lightdm.service" ]] || fail "basic.target must pull in LightDM for Archiso live boots."
grep -Fxq lightdm "$PACKAGES" || fail "LightDM package is missing from the ISO package list."
for package in xorg-server xorg-xwayland; do
  grep -Fxq "$package" "$PACKAGES" || fail "Required graphical session package is missing: $package"
done
[[ -d "$APPS" ]] || fail "Desktop application directory is missing"
MENU_DIR="$PROFILE/airootfs/etc/xdg/menus/applications-merged"
DIRECTORY_FILE="$PROFILE/airootfs/usr/share/desktop-directories/comatozze.directory"
MENU_FILE="$MENU_DIR/comatozze.menu"
[[ -s "$DIRECTORY_FILE" ]] || fail "Comatozze Apps menu directory metadata is missing."
[[ -s "$MENU_FILE" ]] || fail "Comatozze Apps merged menu definition is missing."
grep -Fq '<Name>Comatozze</Name>' "$MENU_FILE" || fail "Comatozze menu category is not defined."
grep -Fq '<Category>Comatozze</Category>' "$MENU_FILE" || fail "Comatozze menu category filter is missing."
shopt -s nullglob
desktop_files=("$APPS"/*.desktop)
(( ${#desktop_files[@]} > 0 )) || fail "No desktop launchers were staged"
for desktop in "${desktop_files[@]}"; do
  [[ -f "$desktop" && ! -L "$desktop" ]] || fail "Unsafe desktop launcher: $desktop"
  while IFS= read -r command_name; do
    [[ -n "$command_name" ]] || continue
    [[ -x "$BIN/$command_name" && ! -L "$BIN/$command_name" ]] || fail "Launcher $(basename "$desktop") references missing Comatozze command: $command_name"
  done < <(grep -oE 'comatozze-[A-Za-z0-9-]+' "$desktop" | sort -u || true)
done
printf 'Profile structure, package list, required applications, Python installer module, and desktop launcher references passed.\n'
printf 'This audit does not resolve packages, build an ISO, or test bootability.\n'
