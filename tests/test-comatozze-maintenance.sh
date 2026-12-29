#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-maintenance"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Maintenance Center must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for section in "Storage space" "Package database" "Failed services" "Memory" "Boot and root filesystem" "Compressed memory" "Graphics devices" "Power profile"; do
  grep -q "\"$section\"" "$APP"
done
grep -q 'read-only' "$APP"
grep -q 'subprocess.run' "$APP"
if grep -Eq 'subprocess\.Popen|os\.system|pacman.*(-S|-R|-U)|systemctl.*(enable|disable|start|stop|restart)|mkfs\.|wipefs|parted|sgdisk' "$APP"; then
  echo "Maintenance Center must not perform system changes." >&2
  exit 1
fi
echo "Comatozze Maintenance Center checks passed."
