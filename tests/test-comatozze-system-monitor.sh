#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-system-monitor"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -f "$APP" ]] || { echo "System Monitor source missing." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for marker in "/proc/meminfo" "/proc/stat" "/proc" "/sys/class/drm" "/sys/class/hwmon" "System Monitor" "Top processes by resident memory" "Refresh now"; do
  grep -Fq "$marker" "$APP"
done
grep -q "read-only" "$APP"
if grep -Eq 'os\.(kill|system|remove|unlink)|subprocess\.(run|Popen|call)|write_text|open\([^)]*,[[:space:]]*["'\''"]w' "$APP"; then
  echo "System Monitor must not launch commands or modify system state." >&2
  exit 1
fi
echo "Comatozze System Monitor checks passed."
