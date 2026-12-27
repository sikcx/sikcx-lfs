#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/scripts/comatozze-vm-lab.sh"
[[ -f "$APP" ]] || { echo "VM lab script missing" >&2; exit 1; }
bash -n "$APP"
help="$(bash "$APP" --help)"
grep -q -- '--output DIR' <<<"$help"
grep -q -- '--keep' <<<"$help"
grep -q -- '--disk-size SIZE' <<<"$help"
grep -q 'never opens host block devices' "$APP"
grep -q 'qemu-img check' "$APP"
grep -q 'host_block_devices_touched' "$APP"
grep -q 'vm_started' "$APP"
grep -q 'uefi-empty uefi-existing-partitions bios-empty interrupted-install recovery-target' "$APP"
if grep -Eq '(^|[[:space:]])(mkfs\.|parted|sgdisk|wipefs|dd if=|mount |umount |losetup )' "$APP"; then
  echo "VM fixture generator must not perform host disk operations." >&2
  exit 1
fi
echo "Comatozze VM lab safety and interface checks passed."
