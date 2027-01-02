#!/usr/bin/env bash
# Create disposable virtual disks and a reproducible manifest for Comatozze VM tests.
# This utility never opens host block devices and never starts a VM.
set -Eeuo pipefail
umask 077

usage() {
  cat <<'EOF'
Usage: comatozze-vm-lab [--output DIR] [--keep] [--disk-size SIZE]

Create disposable qcow2 test disks for a future automated installer test lab.
Defaults: temporary output directory, 8G virtual disks, automatic cleanup.

Options:
  --output DIR       Use this new directory (retained after success).
  --keep             Keep a temporary output directory after successful run.
  --disk-size SIZE   qemu-img size, e.g. 8G (default: 8G).
  -h, --help         Show this help.

Safety: only regular files inside a newly-created directory are created.
No host disks are inspected, mounted, formatted, or modified. No VM is launched.
EOF
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
say() { printf '[comatozze-vm-lab] %s\n' "$*"; }

OUT=""
KEEP=0
EXPLICIT_OUT=0
SUCCESS=0
SIZE=8G
while (($#)); do
  case "$1" in
    --output) (($# >= 2)) || die "--output needs a directory"; OUT=$2; EXPLICIT_OUT=1; shift 2 ;;
    --keep) KEEP=1; shift ;;
    --disk-size) (($# >= 2)) || die "--disk-size needs a value"; SIZE=$2; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done

command -v qemu-img >/dev/null 2>&1 || die "qemu-img is required (install qemu-img on the build host)"
[[ "$SIZE" =~ ^[1-9][0-9]*[KMGTP]$ ]] || die "disk size must be a positive integer with K/M/G/T/P suffix"
if [[ -n "$OUT" ]]; then
  [[ ! -e "$OUT" ]] || die "output path already exists; refusing to reuse it: $OUT"
  mkdir -p -- "$(dirname -- "$OUT")"
  mkdir -- "$OUT"
else
  OUT=$(mktemp -d "${TMPDIR:-/tmp}/comatozze-vm-lab.XXXXXXXX")
fi
OUT=$(cd -- "$OUT" && pwd -P)
CREATED=0
cleanup() {
  if ((SUCCESS == 0 || (EXPLICIT_OUT == 0 && KEEP == 0))) && [[ -n "$OUT" && -d "$OUT" ]]; then
    rm -rf -- "$OUT"
  fi
}
trap cleanup EXIT INT TERM

# A distinct image per scenario makes future test harnesses independent.
scenarios=(uefi-empty uefi-existing-partitions bios-empty interrupted-install recovery-target)
for scenario in "${scenarios[@]}"; do
  image="$OUT/$scenario.qcow2"
  [[ ! -e "$image" ]] || die "refusing to overwrite existing image: $image"
  qemu-img create -q -f qcow2 "$image" "$SIZE"
  qemu-img info --output=json "$image" > "$OUT/$scenario.info.json"
  qemu-img check -q "$image"
  CREATED=$((CREATED + 1))
  say "created and checked $scenario.qcow2"
done

python - "$OUT" "$SIZE" "${scenarios[@]}" <<'PY'
import hashlib
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
size = sys.argv[2]
scenarios = sys.argv[3:]
entries = []
for name in scenarios:
    image = root / f"{name}.qcow2"
    info_path = root / f"{name}.info.json"
    info = json.loads(info_path.read_text(encoding="utf-8"))
    entries.append({
        "scenario": name,
        "image": image.name,
        "format": info.get("format"),
        "virtual_size": info.get("virtual-size"),
        "info_sha256": hashlib.sha256(info_path.read_bytes()).hexdigest(),
    })
manifest = {
    "schema": "comatozze-vm-lab/v1",
    "purpose": "disposable virtual-disk fixtures; no installation executed",
    "requested_size": size,
    "host_block_devices_touched": False,
    "vm_started": False,
    "scenarios": entries,
}
(root / "manifest.json").write_text(
    json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8"
)
PY

say "created $CREATED disposable disk fixtures"
say "manifest: $OUT/manifest.json"
SUCCESS=1
if ((EXPLICIT_OUT || KEEP)); then
  say "artifacts retained at $OUT"
else
  say "temporary artifacts will be removed when this command exits; use --keep to retain them"
fi
