#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/scripts/comatozze-vm-lab.sh"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
[[ -f "$APP" ]] || { echo "VM lab script missing" >&2; exit 1; }
bash -n "$APP"
help="$(bash "$APP" --help)"
grep -q -- '--output DIR' <<<"$help"
grep -q -- '--keep' <<<"$help"
grep -q -- '--disk-size SIZE' <<<"$help"

# Use a fake qemu-img so CI exercises the complete fixture/manifest path
# without depending on QEMU packages or creating large images.
mkdir -p "$TMP/mock-bin"
cat > "$TMP/mock-bin/qemu-img" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  create)
    shift
    [[ "$1" == -q && "$2" == -f && "$3" == qcow2 ]] || exit 20
    : > "$4"
    ;;
  info)
    [[ "$2" == --output=json && -f "$3" ]] || exit 21
    printf '{"format":"qcow2","virtual-size":8589934592}\n'
    ;;
  check)
    [[ "$2" == -q && -f "$3" ]] || exit 22
    ;;
  *) exit 23 ;;
esac
MOCK
chmod +x "$TMP/mock-bin/qemu-img"
export PATH="$TMP/mock-bin:$PATH"

bash "$APP" --output "$TMP/retained" --keep --disk-size 8G
python - "$TMP/retained/manifest.json" <<'PY'
import json, pathlib, sys
manifest = json.loads(pathlib.Path(sys.argv[1]).read_text())
assert manifest["schema"] == "comatozze-vm-lab/v1"
assert manifest["host_block_devices_touched"] is False
assert manifest["vm_started"] is False
assert len(manifest["scenarios"]) == 5
assert {item["scenario"] for item in manifest["scenarios"]} == {
    "uefi-empty", "uefi-existing-partitions", "bios-empty",
    "interrupted-install", "recovery-target",
}
for item in manifest["scenarios"]:
    assert item["format"] == "qcow2"
    assert item["virtual_size"] == 8589934592
    assert len(item["info_sha256"]) == 64
    assert (pathlib.Path(sys.argv[1]).parent / item["image"]).is_file()
PY

# Never reuse or overwrite an existing destination.
mkdir "$TMP/existing"
printf 'preserve-me\n' > "$TMP/existing/sentinel"
if bash "$APP" --output "$TMP/existing" --keep 2>/dev/null; then
  echo "VM lab unexpectedly accepted an existing output directory" >&2
  exit 1
fi
grep -qx 'preserve-me' "$TMP/existing/sentinel"

# Reject malformed sizes before creating an output directory.
if bash "$APP" --output "$TMP/invalid-size" --disk-size 0G 2>/dev/null; then
  echo "VM lab unexpectedly accepted an invalid disk size" >&2
  exit 1
fi
[[ ! -e "$TMP/invalid-size" ]]

# A failed image check must trigger cleanup of the newly-created output.
cat > "$TMP/mock-bin/qemu-img" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  create) shift; : > "$4" ;;
  info) printf '{"format":"qcow2","virtual-size":8589934592}\n' ;;
  check) exit 1 ;;
  *) exit 24 ;;
esac
MOCK
chmod +x "$TMP/mock-bin/qemu-img"
if bash "$APP" --output "$TMP/failure-cleanup" 2>/dev/null; then
  echo "VM lab unexpectedly ignored qemu-img check failure" >&2
  exit 1
fi
[[ ! -e "$TMP/failure-cleanup" ]]

echo "Comatozze VM lab fixture, manifest, refusal, and cleanup tests passed."
