#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DESTDIR="${DESTDIR:-}"
asset_root="$ROOT/images"
wallpaper="$asset_root/wallpaper.png"
lockscreen="$asset_root/lockscreen.png"
bootscreen="$asset_root/bootscreen.png"

for asset in "$wallpaper" "$lockscreen" "$bootscreen"; do
  [[ -s "$asset" ]] || { printf 'ERROR: required artwork is missing: %s\n' "$asset" >&2; exit 1; }
done

target() { printf '%s%s' "$DESTDIR" "$1"; }
install -d "$(target /usr/share/backgrounds/comatozze)" \
  "$(target /usr/share/plymouth/themes/comatozze)" \
  "$(target /usr/share/sddm/themes/breeze)" \
  "$(target /etc/sddm.conf.d)" \
  "$(target /etc/xdg/autostart)" \
  "$(target /etc/plymouth)"

install -m 0644 "$wallpaper" "$(target /usr/share/backgrounds/comatozze/wallpaper.png)"
install -m 0644 "$lockscreen" "$(target /usr/share/backgrounds/comatozze/lockscreen.png)"
install -m 0644 "$bootscreen" "$(target /usr/share/plymouth/themes/comatozze/bootscreen.png)"

cat > "$(target /etc/xdg/autostart/comatozze-wallpaper.desktop)" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Wallpaper
Comment=Apply the Comatozze OS desktop wallpaper at Plasma login
Exec=plasma-apply-wallpaperimage /usr/share/backgrounds/comatozze/wallpaper.png
OnlyShowIn=KDE;
X-KDE-autostart-after=panel
DESKTOP

cat > "$(target /etc/sddm.conf.d/10-comatozze.conf)" <<'SDDM'
[Theme]
Current=breeze
SDDM

cat > "$(target /usr/share/sddm/themes/breeze/theme.conf.user)" <<'THEME'
[General]
background=/usr/share/backgrounds/comatozze/lockscreen.png
THEME

cat > "$(target /usr/share/plymouth/themes/comatozze/comatozze.plymouth)" <<'PLYMOUTH'
[Plymouth Theme]
Name=Comatozze OS
Description=Comatozze OS branded boot splash
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/comatozze
ScriptFile=/usr/share/plymouth/themes/comatozze/comatozze.script
PLYMOUTH

cat > "$(target /usr/share/plymouth/themes/comatozze/comatozze.script)" <<'SCRIPT'
# Static branded splash. The image remains centered on all display sizes.
splash_image = Image("bootscreen.png");
splash_sprite = Sprite(splash_image);
splash_sprite.SetX((Window.GetWidth() - splash_image.GetWidth()) / 2);
splash_sprite.SetY((Window.GetHeight() - splash_image.GetHeight()) / 2);
splash_sprite.SetZ(-10000);
SCRIPT

cat > "$(target /etc/plymouth/plymouthd.conf)" <<'PLYCONF'
[Daemon]
Theme=comatozze
PLYCONF

printf 'Installed Comatozze OS wallpaper, SDDM background, and Plymouth theme into %s\n' "${DESTDIR:-/}"
printf 'Plymouth activation in the initramfs and bootloader remains an explicit boot-configuration step.\n'
