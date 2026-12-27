#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-storage"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]]
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "Storage Center" "lsblk" "df" "findmnt" "btrfs" "smartctl" "Read-only inventory"; do grep -Fq "$marker" "$APP"; done
if grep -Eq 'os\.(kill|system|remove|unlink)|subprocess\.(Popen|call)|write_text|sudo|mkfs|parted|wipefs' "$APP"; then echo "Storage Center must remain read-only." >&2; exit 1; fi
echo "Comatozze Storage Center checks passed."
