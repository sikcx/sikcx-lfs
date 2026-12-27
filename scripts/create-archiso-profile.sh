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
install -d "$PROFILE/airootfs/usr/share/gtk-4.0" "$PROFILE/airootfs/usr/local/bin" "$PROFILE/airootfs/usr/local/lib/goon-os" "$PROFILE/airootfs/usr/share/applications"
for tool in goon-pkg goon-deb goonctl goon-detect-cpu-tier goon-cachyos goon-center goon-install goon-migrate; do
  install -m 0755 "$ROOT/bin/$tool" "$PROFILE/airootfs/usr/local/bin/$tool"
done
install -m 0644 "$ROOT/customize/comatozze.css" "$PROFILE/airootfs/usr/share/gtk-4.0/comatozze.css"
install -m 0755 "$ROOT/scripts/configure-cachyos-repos.sh" "$PROFILE/airootfs/usr/local/lib/goon-os/configure-cachyos-repos.sh"
DESTDIR="$PROFILE/airootfs" bash "$ROOT/scripts/install-comatozze-artwork.sh"
bash "$ROOT/scripts/configure-comatozze-plymouth-profile.sh" "$PROFILE"
cat > "$PROFILE/airootfs/usr/share/applications/goon-control-center.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Control Center
Comment=System information, diagnostics, package tools and performance profiles
Exec=goon-center
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/goon-packages.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Package Manager
Comment=Manage native packages and review community build recipes
Exec=konsole -e goon-pkg
Icon=system-software-install
Terminal=false
Categories=System;PackageManager;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/goon-migration.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Migration and Backup
Comment=Back up CachyOS user data and restore it safely
Exec=konsole --hold -e goon-migrate help
Icon=drive-harddisk
Terminal=false
Categories=System;Utility;
DESKTOP
cat > "$PROFILE/airootfs/usr/share/applications/goon-installer.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Experimental Installer
Comment=Open the interactive Archinstall TUI (virtual-machine testing only)
Exec=konsole -e goon-install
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
echo "Prepared profile: $PROFILE"
echo "Installed Comatozze OS utilities, artwork, desktop launchers, and Plymouth boot splash configuration into the live profile."
echo "Review the profile before building. Then build explicitly with:"
printf 'sudo mkarchiso -v -w %q -o %q %q\n' "$OUT/work" "$OUT/iso" "$PROFILE"
echo "This creates a live ISO only; it does not install or repartition your host."
