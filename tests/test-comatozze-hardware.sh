#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-hardware"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Hardware Center must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for section in Overview Processor Memory Graphics "Storage devices" "Storage health discovery" "USB devices" Network "Battery and power" "Thermals and fans" Audio; do
  grep -q "\"$section\"" "$APP"
done
grep -q 'read-only' "$APP"
grep -q 'subprocess.run' "$APP"
for command in inxi smartctl nvme lsusb upower sensors vulkaninfo vainfo iw wpctl; do
  grep -q "\\\"$command\\\"" "$APP" || { echo "Missing read-only hardware diagnostic: $command" >&2; exit 1; }
done
if grep -Eq 'subprocess\.Popen|os\.system|wipefs|mkfs\.|parted|sgdisk|nmcli.*(modify|delete)|powerprofilesctl set' "$APP"; then
  echo "Hardware Center must remain read-only." >&2
  exit 1
fi
echo "Comatozze Hardware Center checks passed."
