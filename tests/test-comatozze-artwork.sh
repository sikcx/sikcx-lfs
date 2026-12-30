#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
DESTDIR="$TMP/root" bash "$ROOT/scripts/install-comatozze-artwork.sh"
BG="$TMP/root/usr/share/backgrounds/comatozze"
CYCLE="$TMP/root/usr/local/bin/comatozze-wallpaper-cycle"
for path in \
  usr/share/backgrounds/comatozze/wallpaper.png \
  usr/share/backgrounds/comatozze/image1.png \
  usr/share/backgrounds/comatozze/image2.png \
  usr/share/backgrounds/comatozze/image3.png \
  usr/share/backgrounds/comatozze/lockscreen.png \
  usr/local/bin/comatozze-wallpaper-cycle \
  usr/share/plymouth/themes/comatozze/bootscreen.png \
  usr/share/plymouth/themes/comatozze/comatozze.plymouth \
  usr/share/plymouth/themes/comatozze/comatozze.script \
  etc/lightdm/lightdm-gtk-greeter.conf \
  etc/xdg/autostart/comatozze-wallpaper.desktop \
  etc/plymouth/plymouthd.conf; do
  [[ -s "$TMP/root/$path" ]] || { echo "Missing artwork output: $path" >&2; exit 1; }
done
cmp "$ROOT/images/wallpaper.png" "$BG/image1.png"
cmp "$ROOT/images/lockscreen.png" "$BG/image2.png"
cmp "$ROOT/images/bootscreen.png" "$BG/image3.png"
cmp "$ROOT/images/wallpaper.png" "$BG/wallpaper.png"
cmp "$ROOT/images/lockscreen.png" "$BG/lockscreen.png"
cmp "$ROOT/images/bootscreen.png" "$TMP/root/usr/share/plymouth/themes/comatozze/bootscreen.png"
[[ -x "$CYCLE" ]]
python3 -m py_compile "$CYCLE"
# New images dropped into the wallpaper directory are discovered automatically.
cp "$ROOT/images/wallpaper.png" "$BG/image4.png"
: > "$BG/empty.png"
ln -s "$BG/image4.png" "$BG/linked.png"
LIST="$(python3 "$CYCLE" --directory "$BG" --list)"
grep -q "$BG/image4.png" <<<"$LIST"
[[ "$(printf '%s\\n' "$LIST" | wc -l)" -ge 4 ]]
! grep -q "$BG/empty.png" <<<"$LIST"
! grep -q "$BG/linked.png" <<<"$LIST"
! grep -q "$BG/lockscreen.png" <<<"$LIST"
python3 "$CYCLE" --directory "$BG" --once --dry-run --seed 42 >/dev/null
EMPTY="$TMP/empty-library"
mkdir -p "$EMPTY"
if python3 "$CYCLE" --directory "$EMPTY" --once --dry-run >/dev/null 2>&1; then
  echo "Wallpaper manager accepted an empty library" >&2
  exit 1
fi
if python3 "$CYCLE" --directory "$BG" --interval 0 --once --dry-run >/dev/null 2>&1; then
  echo "Wallpaper manager accepted an invalid interval" >&2
  exit 1
fi
grep -q 'Exec=/usr/local/bin/comatozze-wallpaper-cycle' "$TMP/root/etc/xdg/autostart/comatozze-wallpaper.desktop"
grep -q 'all installed Comatozze wallpapers every 15 minutes' "$TMP/root/etc/xdg/autostart/comatozze-wallpaper.desktop"
grep -q 'background=/usr/share/backgrounds/comatozze/lockscreen.png' "$TMP/root/etc/lightdm/lightdm-gtk-greeter.conf"
grep -q 'Theme=comatozze' "$TMP/root/etc/plymouth/plymouthd.conf"
echo "Comatozze OS artwork and dynamic wallpaper manager tests passed."
