#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
die() { printf "Comatozze Backup: %s\n" "$*" >&2; exit 1; }
[[ -f "$ROOT/bin/comatozze-backup" && -f "$ROOT/bin/comatozze-migrate" ]] || die "Run this launcher from a complete Comatozze source checkout."
command -v pacman >/dev/null 2>&1 || die "This development launcher targets Arch/CachyOS hosts (pacman required)."
command -v python3 >/dev/null 2>&1 || die "Install python."
command -v tar >/dev/null 2>&1 || die "Install tar."
command -v sha256sum >/dev/null 2>&1 || die "Install coreutils."
python3 -c 'import gi; gi.require_version("Gtk", "4.0")' 2>/dev/null || die "GTK4 Python bindings missing. Install with: sudo pacman -S --needed gtk4 python-gobject"
export PATH="$ROOT/bin:$PATH"
exec python3 "$ROOT/bin/comatozze-backup" "$@"
