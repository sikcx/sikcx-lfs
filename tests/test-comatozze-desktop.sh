#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-desktop"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Desktop Experience Center must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for setting in "Desktop session" "Session type" "Plasma version" "Global theme" "Color scheme" "Icon theme" "Cursor theme" "GTK theme"; do
  grep -q "$setting" "$APP"
done
grep -q "read-only" "$APP"
if grep -Eq 'subprocess\.(Popen|call)|os\.system|systemsettings.*(apply|set)|plasma-apply-(colorscheme|desktoptheme|lookandfeel)|kwriteconfig' "$APP"; then
  echo "Desktop Experience Center must not modify desktop settings." >&2
  exit 1
fi
echo "Comatozze Desktop Experience Center checks passed."
