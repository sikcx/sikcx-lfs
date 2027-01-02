#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-theme"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]]
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Theme Studio" "kdeglobals" "color-schemes" "gtk-theme-name" "does not apply"; do grep -Fq "$marker" "$APP"; done
if grep -Eq 'subprocess\.|os\.(system|remove|unlink)|write_text|open\([^)]*,[[:space:]]*["'\''"]w' "$APP"; then
  echo "Theme Studio must remain read-only." >&2; exit 1
fi
echo "Comatozze Theme Studio checks passed."
