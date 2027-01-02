#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-driver"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]]
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Driver Center" "lspci" "lsmod" "fwupdmgr" "read-only"; do grep -Fq "$marker" "$APP"; done
if grep -Eq 'os\.(kill|system|remove|unlink)|subprocess\.(Popen|call)|write_text|sudo|pacman[[:space:]]+-S' "$APP"; then
  echo "Driver Center must remain read-only." >&2; exit 1
fi
echo "Comatozze Driver Center checks passed."
