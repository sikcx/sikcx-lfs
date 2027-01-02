#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-network"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Network Center must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for section in "NetworkManager" "Devices" "Active connections" "IP configuration" "DNS configuration"; do
  grep -q "\"$section\"" "$APP"
done
grep -q 'read-only' "$APP"
grep -q 'subprocess.run' "$APP"
if grep -Eq 'os\.system|subprocess\.Popen|nmcli.*[[:space:]](connect|disconnect|modify|delete|add)([[:space:]]|$)|ip.*(addr add|route add|link set)|resolvectl.*(dns|domain|revert)|iw.*(connect|disconnect)|pacman.*(-S|-R|-U)' "$APP"; then
  echo "Network Center must not change network configuration." >&2
  exit 1
fi
echo "Comatozze Network Center checks passed."
