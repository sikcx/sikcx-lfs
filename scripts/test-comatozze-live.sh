#!/usr/bin/env bash
# One-command path from an existing ISO (or a fresh local build) to a safe QEMU test.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD=0
ISO=""
SECONDS_TO_RUN=90
MEMORY=4096
OUT=""
usage() {
  cat <<'EOF'
Usage:
  bash scripts/test-comatozze-live.sh --iso FILE [--seconds N] [--memory MB] [--output DIR]
  bash scripts/test-comatozze-live.sh --build [--seconds N] [--memory MB] [--output DIR]

--iso FILE   Test an existing Comatozze ISO.
--build      Build a fresh ISO with build-comatozze-iso.sh, then test it.
--seconds N  QEMU runtime window (10..1800, default 90).
--memory MB  Guest RAM (1024..65536, default 4096).
--output DIR Retain test logs and disposable guest disk in a new directory.
--help       Show this help.

The VM has no host block devices attached. The installer is not run.
EOF
}
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
while (($#)); do
  case "$1" in
    --build) BUILD=1; shift ;;
    --iso) (($# >= 2)) || die "--iso needs a file"; ISO=$2; shift 2 ;;
    --seconds) (($# >= 2)) || die "--seconds needs a value"; SECONDS_TO_RUN=$2; shift 2 ;;
    --memory) (($# >= 2)) || die "--memory needs a value"; MEMORY=$2; shift 2 ;;
    --output) (($# >= 2)) || die "--output needs a directory"; OUT=$2; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done
if ((BUILD)); then
  [[ -z "$ISO" ]] || die "choose --build or --iso, not both"
  bash "$ROOT/scripts/build-comatozze-iso.sh"
  ISO_DIR="$ROOT/out/iso"
  ISO="$(find "$ISO_DIR" -maxdepth 1 -type f -name '*.iso' -printf '%T@ %p\n' | sort -nr | head -n1 | cut -d' ' -f2-)"
  [[ -n "$ISO" ]] || die "build completed without an ISO in $ISO_DIR"
else
  [[ -n "$ISO" ]] || { usage >&2; die "provide --iso FILE or --build"; }
fi
args=("$ISO" --memory "$MEMORY" --seconds "$SECONDS_TO_RUN")
[[ -z "$OUT" ]] || args+=(--output "$OUT")
exec bash "$ROOT/scripts/comatozze-iso-smoke-test.sh" "${args[@]}"
