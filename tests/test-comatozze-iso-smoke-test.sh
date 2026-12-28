#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/scripts/comatozze-iso-smoke-test.sh"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
bash -n "$APP"
bash "$APP" --help >/dev/null
help="$(bash "$APP" --help)"
grep -q 'does not install the OS' <<<"$help"
mkdir -p "$TMP/mock-bin"
cat > "$TMP/mock-bin/qemu-img" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  create) shift; : > "$4" ;;
  check) [[ "$2" == -q && -f "$3" ]] ;;
  *) exit 40 ;;
esac
MOCK
cat > "$TMP/mock-bin/timeout" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$1" == --signal=TERM && "$2" == --kill-after=5s ]] || exit 41
shift 2
[[ "$1" =~ ^[0-9]+s$ ]] || exit 42
shift
if "$@"; then status=0; else status=$?; fi
[[ "$status" == 124 || "$status" == 137 ]]
exit "$status"
MOCK
cat > "$TMP/mock-bin/qemu-system-x86_64" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
printf '%s\n' "$@" > "$QEMU_ARGS_CAPTURE"
while (($#)); do
  case "$1" in
    -cdrom) [[ -f "$2" ]] || exit 43; shift 2 ;;
    -serial)
      if [[ "${MOCK_NO_LOGIN:-0}" != 1 && "$2" == file:* ]]; then
        printf 'Comatozze OS live environment\\ncomatozze-live login: ' > "${2#file:}"
      fi
      shift 2
      ;;
    -drive) [[ "$2" == file=*,format=qcow2,if=virtio ]] || exit 44; shift 2 ;;
    *) shift ;;
  esac
done
exit 124
MOCK
chmod +x "$TMP/mock-bin/"*
export PATH="$TMP/mock-bin:$PATH"
export QEMU_ARGS_CAPTURE="$TMP/qemu-args"
printf 'fake iso image bytes\n' > "$TMP/test.iso"
before="$(sha256sum "$TMP/test.iso" | awk '{print $1}')"
bash "$APP" "$TMP/test.iso" --output "$TMP/result" --memory 2048 --seconds 10
after="$(sha256sum "$TMP/test.iso" | awk '{print $1}')"
[[ "$before" == "$after" ]]
grep -q -- '-cdrom' "$QEMU_ARGS_CAPTURE"
grep -q -- '-drive' "$QEMU_ARGS_CAPTURE"
grep -q 'Host block devices attached: no' "$TMP/result/result.txt"
grep -q 'does not prove desktop readiness' "$TMP/result/result.txt"
[[ -f "$TMP/result/guest.qcow2" ]]
if MOCK_NO_LOGIN=1 bash "$APP" "$TMP/test.iso" --output "$TMP/no-login" --seconds 10 > "$TMP/no-login.log" 2>&1; then
  echo "Smoke test unexpectedly accepted a guest without a live login prompt" >&2
  exit 1
fi
grep -q 'did not reach the Comatozze live login prompt' "$TMP/no-login.log"
if bash "$APP" "$TMP/test.iso" --output "$TMP/result" >/dev/null 2>&1; then
  echo "Smoke test unexpectedly reused an existing output directory" >&2
  exit 1
fi
if bash "$APP" "$TMP/test.iso" --memory 512 >/dev/null 2>&1; then
  echo "Smoke test unexpectedly accepted insufficient guest memory" >&2
  exit 1
fi
echo "Comatozze ISO smoke-test safety and artifact tests passed."
