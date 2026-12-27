#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-security"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]]
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Security Center" "firewalld" "apparmor" "mokutil" "findmnt" "pacman" "not a security certification"; do grep -Fq "$marker" "$APP"; done
if grep -Eq 'os\.(kill|system|remove|unlink)|subprocess\.(Popen|call)|write_text|sudo|pacman[[:space:]]+-S' "$APP"; then echo "Security Center must remain diagnostic-only." >&2; exit 1; fi
echo "Comatozze Security Center checks passed."
