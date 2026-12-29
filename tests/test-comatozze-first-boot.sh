#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-first-boot"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "First Boot Assistant must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
for check in "Hostname" "Time zone" "Locale" "Network" "Desktop session"; do
  grep -q "\"$check\"" "$APP"
done
grep -q 'read-only' "$APP"
grep -q 'subprocess.run' "$APP"
if grep -Eq 'os\.system|subprocess\.Popen|useradd|passwd|timedatectl set|hostnamectl set|localectl set|nmcli.*(connect|modify|delete)|pacman.*(-S|-R|-U)|mkfs\.|wipefs|parted|sgdisk' "$APP"; then
  echo "First Boot Assistant must not mutate the system." >&2
  exit 1
fi
echo "Comatozze First Boot Assistant checks passed."
