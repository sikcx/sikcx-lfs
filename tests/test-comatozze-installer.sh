#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/bin/comatozze-installer"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[[ -x "$APP" ]] || { echo "Installer GUI must be executable." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP"
grep -q 'def disk_inventory' "$APP"
grep -q 'lsblk' "$APP"
grep -q 'Type INSTALL' "$APP"
grep -q 'sudo.*archinstall' "$APP"
grep -q 'No disk is selected' "$APP"
for forbidden in 'wipefs' 'mkfs\.' 'sgdisk' 'parted' 'dd if='; do
  if grep -Eq "$forbidden" "$APP"; then
    echo "Installer preflight unexpectedly contains disk-writing command: $forbidden" >&2
    exit 1
  fi
done
echo "Comatozze graphical installer preflight checks passed."
