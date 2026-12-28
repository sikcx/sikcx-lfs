#!/usr/bin/env bash
# Run a bounded, disposable QEMU runtime smoke test for a Comatozze ISO.
# This does not install the OS or write to host block devices.
set -Eeuo pipefail
umask 077

usage() {
  cat <<'EOF'
Usage: comatozze-iso-smoke-test.sh ISO [--output DIR] [--memory MB] [--seconds N]

Boot the ISO in QEMU with a newly-created disposable qcow2 disk.
The ISO is attached read-only as a CD-ROM. No host disks are attached.

Options:
  --output DIR   New directory for the disk and logs (must not exist).
  --memory MB    Guest RAM in MiB (default: 4096).
  --seconds N    Boot window before QEMU is stopped (default: 180).
  -h, --help     Show this help.

This test does not install the OS. It is a QEMU runtime smoke test, not proof that the desktop or installer works.
EOF
}
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
if (($# == 1)) && [[ "$1" == "-h" || "$1" == "--help" ]]; then usage; exit 0; fi
(($# >= 1)) || { usage >&2; exit 2; }
ISO=$1; shift
OUT=""
MEMORY=4096
SECONDS_TO_RUN=180
while (($#)); do
  case "$1" in
    --output) (($# >= 2)) || die "--output needs a directory"; OUT=$2; shift 2 ;;
    --memory) (($# >= 2)) || die "--memory needs a value"; MEMORY=$2; shift 2 ;;
    --seconds) (($# >= 2)) || die "--seconds needs a value"; SECONDS_TO_RUN=$2; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ -f "$ISO" && ! -L "$ISO" && -r "$ISO" && -s "$ISO" ]] || die "ISO must be a readable, non-empty, non-symlink regular file"
[[ "$MEMORY" =~ ^[0-9]+$ ]] && ((MEMORY >= 1024 && MEMORY <= 65536)) || die "memory must be between 1024 and 65536 MiB"
[[ "$SECONDS_TO_RUN" =~ ^[0-9]+$ ]] && ((SECONDS_TO_RUN >= 10 && SECONDS_TO_RUN <= 1800)) || die "seconds must be between 10 and 1800"
for cmd in qemu-img qemu-system-x86_64 timeout sha256sum; do
  command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
done
if [[ -n "$OUT" ]]; then
  [[ ! -e "$OUT" ]] || die "output path already exists; refusing to reuse it"
  mkdir -p -- "$(dirname -- "$OUT")"
  mkdir -- "$OUT"
else
  OUT=$(mktemp -d "${TMPDIR:-/tmp}/comatozze-iso-smoke.XXXXXXXX")
fi
OUT=$(cd -- "$OUT" && pwd -P)
SUCCESS=0
cleanup() {
  if ((SUCCESS == 0)); then
    printf 'Smoke-test failed; preserving diagnostic logs at: %s\n' "$OUT" >&2
  fi
}
trap cleanup EXIT INT TERM
ISO_HASH_BEFORE=$(sha256sum -- "$ISO" | awk '{print $1}')
DISK="$OUT/guest.qcow2"
SERIAL_LOG="$OUT/serial.log"
QEMU_LOG="$OUT/qemu.log"
qemu-img create -q -f qcow2 "$DISK" 16G
set +e
timeout --signal=TERM --kill-after=5s "${SECONDS_TO_RUN}s" \
  qemu-system-x86_64 \
    -machine pc -accel tcg,thread=multi \
    -m "$MEMORY" -smp 2 \
    -display none -serial "file:$SERIAL_LOG" -monitor none \
    -no-reboot -boot order=d \
    -cdrom "$ISO" \
    -drive "file=$DISK,format=qcow2,if=virtio" \
    -D "$QEMU_LOG" -d guest_errors
QEMU_STATUS=$?
set -e
if ((QEMU_STATUS != 124 && QEMU_STATUS != 137)); then
  die "QEMU exited before the smoke-test window (status $QEMU_STATUS); inspect $QEMU_LOG"
fi
if ! grep -Eiq 'comatozze-live login:' "$SERIAL_LOG"; then
  die "The guest did not reach the Comatozze live login prompt within ${SECONDS_TO_RUN}s; inspect $SERIAL_LOG and $QEMU_LOG"
fi
ISO_HASH_AFTER=$(sha256sum -- "$ISO" | awk '{print $1}')
[[ "$ISO_HASH_BEFORE" == "$ISO_HASH_AFTER" ]] || die "ISO changed during the test"
qemu-img check -q "$DISK" || die "disposable guest disk failed qemu-img check"
cat > "$OUT/result.txt" <<EOF
Comatozze OS ISO runtime smoke test
Result: Comatozze live login prompt detected on the serial console.
ISO: $(basename -- "$ISO")
ISO SHA-256: $ISO_HASH_AFTER
Runtime window: $SECONDS_TO_RUN seconds
Guest memory: $MEMORY MiB
Disk: guest.qcow2 (disposable qcow2, 16G virtual capacity)
Host block devices attached: no
ISO modified: no
Installer executed: no
Serial login prompt confirms the live root reached a usable TTY. It does not prove desktop readiness or installer functionality.
EOF
SUCCESS=1
printf 'QEMU runtime smoke test completed.\nArtifacts: %s\n' "$OUT"
