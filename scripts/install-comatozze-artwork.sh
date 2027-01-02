#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DESTDIR="${DESTDIR:-}"
asset_root="$ROOT/images"
wallpaper="$asset_root/wallpaper.png"
lockscreen="$asset_root/lockscreen.png"
bootscreen="$asset_root/bootscreen.png"
portrait="$ROOT/customize/comatozze-portrait.txt"

for asset in "$wallpaper" "$lockscreen" "$bootscreen" "$portrait"; do
  [[ -s "$asset" ]] || { printf 'ERROR: required artwork is missing: %s\n' "$asset" >&2; exit 1; }
done

target() { printf '%s%s' "$DESTDIR" "$1"; }
install -d "$(target /usr/share/backgrounds/comatozze)" \
  "$(target /usr/share/plymouth/themes/comatozze)" \
  "$(target /etc/lightdm)" \
  "$(target /etc/xdg/autostart)" \
  "$(target /etc/plymouth)" \
  "$(target /usr/local/bin)"

install -m 0644 "$wallpaper" "$(target /usr/share/backgrounds/comatozze/image1.png)"
install -m 0644 "$lockscreen" "$(target /usr/share/backgrounds/comatozze/image2.png)"
install -m 0644 "$bootscreen" "$(target /usr/share/backgrounds/comatozze/image3.png)"
install -m 0644 "$wallpaper" "$(target /usr/share/backgrounds/comatozze/wallpaper.png)"
install -m 0644 "$lockscreen" "$(target /usr/share/backgrounds/comatozze/lockscreen.png)"
install -m 0644 "$bootscreen" "$(target /usr/share/plymouth/themes/comatozze/bootscreen.png)"
install -m 0644 "$portrait" "$(target /usr/share/plymouth/themes/comatozze/portrait.txt)"

cat > "$(target /usr/local/bin/comatozze-wallpaper-cycle)" <<'PYTHON'
#!/usr/bin/env python3
"""Discover and rotate Comatozze wallpapers, safely handling changing libraries."""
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
SUPPORTED = {".png", ".jpg", ".jpeg", ".webp"}


def discover(directory: Path) -> list[Path]:
    try:
        return sorted(
            path for path in directory.iterdir()
            if path.is_file() and not path.is_symlink()
            and path.suffix.lower() in SUPPORTED
            and path.name.lower() != "lockscreen.png"
            and path.stat().st_size > 0
        )
    except OSError as exc:
        raise RuntimeError(f"cannot read wallpaper directory {directory}: {exc}") from exc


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
    parser.add_argument("--dry-run", action="store_true", help="show the selection without applying it")
    parser.add_argument("--seed", type=int, help="optional deterministic seed for testing")
    args = parser.parse_args()

    if args.interval < 1:
        parser.error("--interval must be at least one second")
    if not args.directory.is_dir():
        print(f"Wallpaper directory does not exist: {args.directory}", file=sys.stderr)
        return 1

    rng = random.Random(args.seed) if args.seed is not None else random.SystemRandom()
    previous = None
    while True:
        try:
            wallpapers = discover(args.directory)
            if not wallpapers:
                raise RuntimeError(f"no supported wallpapers found in {args.directory}")
            if args.list:
                print("\n".join(str(path) for path in wallpapers))
                return 0
            choices = [path for path in wallpapers if path != previous] or wallpapers
            current = rng.choice(choices)
            apply(current, args.dry_run)
            previous = current
        except (OSError, subprocess.SubprocessError, RuntimeError) as exc:
            print(f"Wallpaper rotation failed: {exc}", file=sys.stderr, flush=True)
            if args.once or args.list:
                return 1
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
Comment=Randomly rotate installed Comatozze wallpapers every 15 minutes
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
Window.SetBackgroundTopColor(0.012, 0.018, 0.035);
Window.SetBackgroundBottomColor(0.012, 0.018, 0.035);
SCRIPT
line_number=0
while IFS= read -r line || [[ -n "$line" ]]; do
  escaped="${line//\\/\\\\}"
  escaped="${escaped//\"/\\\"}"
  printf 'portrait_image_%d = Image.Text("%s", 0.0, 0.82, 1.0);\n' "$line_number" "$escaped" >> "$(target /usr/share/plymouth/themes/comatozze/comatozze.script)"
  printf 'portrait_sprite_%d = Sprite(portrait_image_%d);\n' "$line_number" "$line_number" >> "$(target /usr/share/plymouth/themes/comatozze/comatozze.script)"
  printf 'portrait_sprite_%d.SetX((Window.GetWidth() - portrait_image_%d.GetWidth()) / 2);\n' "$line_number" "$line_number" >> "$(target /usr/share/plymouth/themes/comatozze/comatozze.script)"
  printf 'portrait_sprite_%d.SetY((Window.GetHeight() - 576) / 2 + %d);\n' "$line_number" "$((line_number * 18))" >> "$(target /usr/share/plymouth/themes/comatozze/comatozze.script)"
  printf 'portrait_sprite_%d.SetZ(10);\n' "$line_number" >> "$(target /usr/share/plymouth/themes/comatozze/comatozze.script)"
  line_number=$((line_number + 1))
done < "$portrait"
[[ "$line_number" -eq 32 ]] || { echo "ERROR: expected 32 portrait rows, found $line_number" >&2; exit 1; }

cat > "$(target /etc/plymouth/plymouthd.conf)" <<'PLYCONF'
[Daemon]
Theme=comatozze
PLYCONF

printf 'Installed Comatozze artwork and dynamic wallpaper manager into %s\n' "${DESTDIR:-/}"
printf 'New PNG, JPG, JPEG, and WebP files are discovered on every rotation.\n'
printf 'Plymouth activation in the initramfs and bootloader remains an explicit boot-configuration step.\n'
