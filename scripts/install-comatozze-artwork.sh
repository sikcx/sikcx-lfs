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

# Keep the original three assets and compatibility paths.
install -m 0644 "$wallpaper" "$(target /usr/share/backgrounds/comatozze/image1.png)"
install -m 0644 "$lockscreen" "$(target /usr/share/backgrounds/comatozze/image2.png)"
install -m 0644 "$bootscreen" "$(target /usr/share/backgrounds/comatozze/image3.png)"
install -m 0644 "$wallpaper" "$(target /usr/share/backgrounds/comatozze/wallpaper.png)"
install -m 0644 "$lockscreen" "$(target /usr/share/backgrounds/comatozze/lockscreen.png)"
install -m 0644 "$bootscreen" "$(target /usr/share/plymouth/themes/comatozze/bootscreen.png)"

cat > "$(target /usr/local/bin/comatozze-wallpaper-cycle)" <<'PYTHON'
#!/usr/bin/env python3
"""Manage Comatozze wallpapers and rotate them without immediate repeats."""
import argparse
import os
import random
import shutil
import subprocess
import sys
import time
from pathlib import Path

DEFAULT_DIRECTORY = Path("/usr/share/backgrounds/comatozze")
DEFAULT_INTERVAL = 900


def discover(directory: Path) -> list[Path]:
    supported = {".png", ".jpg", ".jpeg", ".webp"}
    return sorted(
        path for path in directory.iterdir()
        if path.is_file() and path.suffix.lower() in supported
        and path.name != "lockscreen.png"
    )


def apply(path: Path, dry_run: bool = False) -> None:
    if dry_run:
        print(f"Would apply {path}")
        return
    command = shutil.which("plasma-apply-wallpaperimage")
    if not command:
        raise RuntimeError("plasma-apply-wallpaperimage is not installed")
    subprocess.run([command, str(path)], check=True, timeout=30)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", type=Path, default=DEFAULT_DIRECTORY)
    parser.add_argument("--interval", type=int, default=int(
        os.environ.get("COMATOZZE_WALLPAPER_INTERVAL", DEFAULT_INTERVAL)
    ), help="rotation interval in seconds (default: 900)")
    parser.add_argument("--once", action="store_true", help="apply one random wallpaper and exit")
    parser.add_argument("--list", action="store_true", help="list available wallpapers and exit")
    parser.add_argument("--dry-run", action="store_true", help="show the selected wallpaper without applying it")
    args = parser.parse_args()

    if args.interval < 1:
        parser.error("--interval must be at least one second")
    if not args.directory.is_dir():
        print(f"Wallpaper directory does not exist: {args.directory}", file=sys.stderr)
        return 1
    wallpapers = discover(args.directory)
    if not wallpapers:
        print(f"No supported wallpapers found in {args.directory}", file=sys.stderr)
        return 1
    if args.list:
        print("\\n".join(str(path) for path in wallpapers))
        return 0

    rng = random.SystemRandom()
    previous = None
    while True:
        choices = [path for path in wallpapers if path != previous] or wallpapers
        current = rng.choice(choices)
        try:
            apply(current, args.dry_run)
            previous = current
        except (OSError, subprocess.SubprocessError, RuntimeError) as exc:
            print(f"Wallpaper rotation failed: {exc}", file=sys.stderr, flush=True)
        if args.once:
            return 0
        time.sleep(args.interval)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        raise SystemExit(130)
PYTHON
chmod 0755 "$(target /usr/local/bin/comatozze-wallpaper-cycle)"

cat > "$(target /etc/xdg/autostart/comatozze-wallpaper.desktop)" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Comatozze OS Wallpaper
Comment=Randomly rotate all installed Comatozze wallpapers every 15 minutes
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

printf 'Installed Comatozze artwork and a dynamic wallpaper manager into %s\\n' "${DESTDIR:-/}"
printf 'Add any PNG, JPG, JPEG, or WebP wallpaper to /usr/share/backgrounds/comatozze; it is discovered automatically.\\n'
printf 'Plymouth activation in the initramfs and bootloader remains an explicit boot-configuration step.\\n'
