#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-boot"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]]
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Boot Center" "read-only" "Refresh diagnostics"; do grep -Fq "$marker" "$APP"; done
if grep -Eq 'os\.(kill|system|remove|unlink)|subprocess\.(Popen|call)|write_text|sudo|pacman[[:space:]]+-S|systemctl[[:space:]]+(start|stop|restart|enable|disable)' "$APP"; then
  echo "Boot Center must remain diagnostic-only." >&2
  exit 1
fi
echo "Comatozze Boot Center checks passed."
