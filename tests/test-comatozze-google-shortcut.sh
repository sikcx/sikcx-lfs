#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP="$ROOT/customize/comatozze-google.desktop"
INSTALLER="$ROOT/scripts/install-comatozze-desktop.sh"
grep -Fxq 'Exec=xdg-open https://www.google.com' "$DESKTOP"
grep -Fxq 'X-KDE-GlobalAccel-CommandShortcut=true' "$DESKTOP"
grep -Fxq 'X-KDE-GlobalAccel-Shortcuts=Meta+Alt+Shift+P' "$DESKTOP"
grep -Fq 'customize/comatozze-google.desktop' "$INSTALLER"
grep -Fq '/usr/share/applications/comatozze-google.desktop' "$INSTALLER"
echo "Comatozze Google shortcut tests passed."
