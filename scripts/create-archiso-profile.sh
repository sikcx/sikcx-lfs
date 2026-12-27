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
if [[ ! -d "$SOURCE_PROFILE" ]]; then
  echo "Could not find the installed Archiso releng profile at: $SOURCE_PROFILE" >&2
  exit 1
fi
if [[ -e "$PROFILE" ]]; then
  echo "Refusing to overwrite existing profile: $PROFILE" >&2
  echo "Move it aside or remove it yourself after reviewing its contents." >&2
  exit 1
fi

mkdir -p "$OUT"
cp -a "$SOURCE_PROFILE" "$PROFILE"
[[ -f "$PROFILE/profiledef.sh" && -f "$PROFILE/pacman.conf" ]] || {
  echo "Installed releng profile is missing expected files." >&2
  exit 1
}
cp "$ROOT/iso/packages.x86_64" "$PROFILE/packages.x86_64"

# Install the project utilities into the live environment overlay.
install -d "$PROFILE/airootfs/usr/local/bin"
for tool in goon-pkg goon-deb goonctl goon-detect-cpu-tier; do
  install -m 0755 "$ROOT/bin/$tool" "$PROFILE/airootfs/usr/local/bin/$tool"
done

# Provide a lightweight desktop entry for the Goon OS utility.
install -d "$PROFILE/airootfs/usr/share/applications"
cat > "$PROFILE/airootfs/usr/share/applications/goon-control-center.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Goon OS Control Center
Comment=System information, diagnostics, package tools and performance profiles
Exec=konsole -e goonctl
Icon=preferences-system
Terminal=false
Categories=System;Settings;
DESKTOP

sed -i \
  -e 's/^iso_name=.*/iso_name="goonos"/' \
  -e 's/^iso_label=.*/iso_label="GOONOS_LIVE"/' \
  -e 's/^iso_publisher=.*/iso_publisher="Goon OS Project"/' \
  -e 's/^iso_application=.*/iso_application="Goon OS Live"/' \
  "$PROFILE/profiledef.sh"

echo "Prepared profile: $PROFILE"
echo "Installed Goon OS tools into the live environment overlay."
echo
echo "Review it before building. Then build explicitly with:"
printf 'sudo mkarchiso -v -w %q -o %q %q\n' "$OUT/work" "$OUT/iso" "$PROFILE"
echo
echo "This creates a live ISO only; it does not install or repartition your host."
