#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
DESTDIR="$TMP/root" bash "$ROOT/scripts/install-comatozze-artwork.sh"
for path in \
  usr/share/backgrounds/comatozze/wallpaper.png \
  usr/share/backgrounds/comatozze/lockscreen.png \
  usr/share/plymouth/themes/comatozze/bootscreen.png \
  usr/share/plymouth/themes/comatozze/comatozze.plymouth \
  usr/share/plymouth/themes/comatozze/comatozze.script \
  usr/share/sddm/themes/breeze/theme.conf.user \
  etc/sddm.conf.d/10-comatozze.conf \
  etc/xdg/autostart/comatozze-wallpaper.desktop \
  etc/plymouth/plymouthd.conf; do
  [[ -s "$TMP/root/$path" ]] || { echo "Missing artwork output: $path" >&2; exit 1; }
done
cmp "$ROOT/images/wallpaper.png" "$TMP/root/usr/share/backgrounds/comatozze/wallpaper.png"
cmp "$ROOT/images/lockscreen.png" "$TMP/root/usr/share/backgrounds/comatozze/lockscreen.png"
cmp "$ROOT/images/bootscreen.png" "$TMP/root/usr/share/plymouth/themes/comatozze/bootscreen.png"
grep -q 'background=/usr/share/backgrounds/comatozze/lockscreen.png' "$TMP/root/usr/share/sddm/themes/breeze/theme.conf.user"
grep -q 'Theme=comatozze' "$TMP/root/etc/plymouth/plymouthd.conf"
echo "Comatozze OS artwork staging tests passed."
