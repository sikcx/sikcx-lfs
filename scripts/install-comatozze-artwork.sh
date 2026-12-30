#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DESTDIR="${DESTDIR:-}"
asset_root="$ROOT/images"
wallpaper="$asset_root/wallpaper.png"
lockscreen="$asset_root/lockscreen.png"
bootscreen="$asset_root/bootscreen.png"

for asset in "$wallpaper" "$lockscreen" "$bootscreen"; do
  [[ -s "$asset" ]] || { printf 'ERROR: required artwork is missing: %s\\n' "$asset" >&2; exit 1; }
done

target() { printf '%s%s' "$DESTDIR" "$1"; }
install -d "$(target /usr/share/backgrounds/comatozze)" \
  "$(target /usr/share/plymouth/themes/comatozze)" \
  "$(target /etc/lightdm)" \
  "$(target /etc/xdg/autostart)" \
  "$(target /etc/plymouth)" \
  "$(target /usr/local/bin)"

# The three supplied artworks are also the three desktop wallpaper choices.
install -m 0644 "$wallpaper" "$(target /usr/share/backgrounds/comatozze/image1.png)"
install -m 0644 "$lockscreen" "$(target /usr/share/backgrounds/comatozze/image2.png)"
install -m 0644 "$bootscreen" "$(target /usr/share/backgrounds/comatozze/image3.png)"
# Keep the original wallpaper path for compatibility with existing configs.
install -m 0644 "$wallpaper" "$(target /usr/share/backgrounds/comatozze/wallpaper.png)"
install -m 0644 "$lockscreen" "$(target /usr/share/backgrounds/comatozze/lockscreen.png)"
install -m 0644 "$bootscreen" "$(target /usr/share/plymouth/themes/comatozze/bootscreen.png)"

cat > "$(target /usr/local/bin/comatozze-wallpaper-cycle)" <<'PYTHON'
#!/usr/bin/env python3
"""Randomly rotate the three Comatozze wallpapers without immediate repeats."""
import random
import shutil
import subprocess
import sys
import time
from pathlib import Path

WALLPAPERS = tuple(
    Path("/usr/share/backgrounds/comatozze") / f"image{i}.png"
    for i in range(1, 4)
)
INTERVAL = 900  # 15 minutes


def apply(path: Path) -> None:
    command = shutil.which("plasma-apply-wallpaperimage")
    if not command:
        raise RuntimeError("plasma-apply-wallpaperimage is not installed")
    subprocess.run([command, str(path)], check=True, timeout=30)


def main() -> int:
    if not all(path.is_file() and path.stat().st_size for path in WALLPAPERS):
        print("Comatozze wallpaper set is incomplete.", file=sys.stderr)
        return 1
    rng = random.SystemRandom()
    previous = None
    while True:
        choices = [path for path in WALLPAPERS if path != previous]
        current = rng.choice(choices)
        try:
            apply(current)
            print(f"Applied {current.name}", flush=True)
            previous = current
        except (OSError, subprocess.SubprocessError, RuntimeError) as exc:
            print(f"Wallpaper rotation failed: {exc}", file=sys.stderr, flush=True)
        time.sleep(INTERVAL)


if __name__ == "__main__":
    raise SystemExit(main())
PYTHON
chmod 0755 "$(target /usr/local/bin/comatozze-wallpaper-cycle)"

cat > "$(target /etc/xdg/autostart/comatozze-wallpaper.desktop)" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Wallpaper
Comment=Randomly rotate the three Comatozze wallpapers every 15 minutes
Exec=/usr/local/bin/comatozze-wallpaper-cycle
OnlyShowIn=KDE;
X-KDE-autostart-after=panel
DESKTOP

cat > "$(target /etc/lightdm/lightdm-gtk-greeter.conf)" <<'GREETER'
[greeter]
background=/usr/share/backgrounds/comatozze/lockscreen.png
GREETER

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

printf 'Installed three Comatozze wallpapers with random 15-minute rotation, LightDM greeter background, and Plymouth theme into %s\\n' "${DESTDIR:-/}"
printf 'Plymouth activation in the initramfs and bootloader remains an explicit boot-configuration step.\\n'
