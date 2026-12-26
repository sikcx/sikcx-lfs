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
  echo "Check the archiso package installation." >&2
  exit 1
fi

if [[ -e "$PROFILE" ]]; then
  echo "Refusing to overwrite existing profile: $PROFILE" >&2
  echo "Move it aside or remove it yourself after reviewing its contents." >&2
  exit 1
fi

mkdir -p "$OUT"
cp -a "$SOURCE_PROFILE" "$PROFILE"

if [[ ! -f "$PROFILE/profiledef.sh" || ! -f "$PROFILE/pacman.conf" ]]; then
  echo "The installed releng profile is missing expected files; refusing to continue." >&2
  exit 1
fi

cp "$ROOT/iso/packages.x86_64" "$PROFILE/packages.x86_64"

# Set the live image identity without changing the upstream boot layout.
sed -i \
  -e 's/^iso_name=.*/iso_name="goonos"/' \
  -e 's/^iso_label=.*/iso_label="GOONOS_LIVE"/' \
  -e 's/^iso_publisher=.*/iso_publisher="Goon OS Project"/' \
  -e 's/^iso_application=.*/iso_application="Goon OS Live"/' \
  "$PROFILE/profiledef.sh"

echo "Prepared profile: $PROFILE"
echo
echo "Review it before building. Then build explicitly with:"
printf 'sudo mkarchiso -v -w %q -o %q %q\n' "$OUT/work" "$OUT/iso" "$PROFILE"
echo
echo "This creates a live ISO only; it does not install or repartition your host."
