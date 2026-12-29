#!/usr/bin/env bash
# Disposable QEMU test: require the live TTY, LightDM autologin, and a rendered GUI.
set -Eeuo pipefail
umask 077

usage() {
  cat <<'EOF'
Usage: comatozze-iso-smoke-test.sh ISO [--output DIR] [--memory MB] [--seconds N]
Boots the ISO in QEMU with a disposable qcow2 disk and a localhost-only VNC display.
Requires the live serial prompt, LightDM autologin, live-user PAM session, and a nonblank framebuffer.
EOF
}
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
if (($# == 1)) && [[ "$1" == "-h" || "$1" == "--help" ]]; then usage; exit 0; fi
(($# >= 1)) || { usage >&2; exit 2; }
ISO=$1; shift
OUT=""
MEMORY=4096
SECONDS_TO_RUN=300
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
[[ "$MEMORY" =~ ^[0-9]+$ ]] && ((MEMORY >= 2048 && MEMORY <= 65536)) || die "memory must be between 2048 and 65536 MiB"
[[ "$SECONDS_TO_RUN" =~ ^[0-9]+$ ]] && ((SECONDS_TO_RUN >= 30 && SECONDS_TO_RUN <= 1800)) || die "seconds must be between 30 and 1800"
for cmd in qemu-img qemu-system-x86_64 sha256sum python3; do command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"; done
if [[ -n "$OUT" ]]; then
  [[ ! -e "$OUT" ]] || die "output path already exists; refusing to reuse it"
  mkdir -p -- "$(dirname -- "$OUT")"; mkdir -- "$OUT"
else
  OUT=$(mktemp -d "${TMPDIR:-/tmp}/comatozze-iso-smoke.XXXXXXXX")
fi
OUT=$(cd -- "$OUT" && pwd -P)
DISK="$OUT/guest.qcow2"
SERIAL_LOG="$OUT/serial.log"
QEMU_LOG="$OUT/qemu.log"
MONITOR="$OUT/monitor.sock"
SCREEN="$OUT/desktop.ppm"
PID=""
SUCCESS=0
cleanup() {
  if [[ -n "$PID" ]] && kill -0 "$PID" 2>/dev/null; then kill "$PID" 2>/dev/null || true; wait "$PID" 2>/dev/null || true; fi
  if ((SUCCESS == 0)); then printf 'Graphical boot test failed; preserving diagnostics at: %s\n' "$OUT" >&2; fi
}
trap cleanup EXIT INT TERM
ISO_HASH_BEFORE=$(sha256sum -- "$ISO" | awk '{print $1}')
qemu-img create -q -f qcow2 "$DISK" 16G
qemu-system-x86_64 \
  -machine pc -accel tcg,thread=multi -m "$MEMORY" -smp 2 \
  -display vnc=127.0.0.1:99 -serial "file:$SERIAL_LOG" \
  -monitor "unix:$MONITOR,server,nowait" -no-reboot -boot order=d \
  -cdrom "$ISO" -drive "file=$DISK,format=qcow2,if=virtio" \
  -D "$QEMU_LOG" -d guest_errors &
PID=$!

deadline=$((SECONDS + SECONDS_TO_RUN))
while ((SECONDS < deadline)); do
  if ! kill -0 "$PID" 2>/dev/null; then die "QEMU exited early; inspect $QEMU_LOG"; fi
  if grep -Eiq 'comatozze-live login:' "$SERIAL_LOG" 2>/dev/null &&
     grep -Eiq 'Started Light Display Manager|Started lightdm.service' "$SERIAL_LOG" 2>/dev/null &&
     grep -Eiq 'pam_unix\\(lightdm:session\\): session opened for user comatozze' "$SERIAL_LOG" 2>/dev/null &&
     grep -Eiq 'Reached target Graphical Interface|Reached target graphical.target' "$SERIAL_LOG" 2>/dev/null; then
    break
  fi
  sleep 2
done

dump_boot_diagnostics() {
  echo "===== SERIAL LOG (last 160 lines) =====" >&2
  tail -n 160 "$SERIAL_LOG" >&2 || true
  echo "===== QEMU LOG (last 100 lines) =====" >&2
  tail -n 100 "$QEMU_LOG" >&2 || true
}
if ! grep -Eiq 'comatozze-live login:' "$SERIAL_LOG"; then
  dump_boot_diagnostics
  die "Live serial login prompt was not reached within ${SECONDS_TO_RUN}s"
fi
if ! grep -Eiq 'Started Light Display Manager|Started lightdm.service' "$SERIAL_LOG"; then
  dump_boot_diagnostics
  die "LightDM did not start"
fi
if ! grep -Eiq 'pam_unix\\(lightdm:session\\): session opened for user comatozze' "$SERIAL_LOG"; then
  dump_boot_diagnostics
  die "LightDM did not open the autologin PAM session for user comatozze"
fi
if ! grep -Eiq 'Reached target Graphical Interface|Reached target graphical.target' "$SERIAL_LOG"; then
  dump_boot_diagnostics
  die "systemd did not reach graphical.target"
fi

# Ask QEMU's human monitor for a framebuffer capture. VNC is bound to localhost only.
python3 - "$MONITOR" "$SCREEN" <<'PY'
import pathlib, socket, sys, time
sock_path, screenshot = sys.argv[1:]
deadline = time.monotonic() + 20
while time.monotonic() < deadline:
    try:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.connect(sock_path)
        break
    except (FileNotFoundError, ConnectionRefusedError):
        time.sleep(.25)
else:
    raise SystemExit("QEMU monitor socket did not become ready")
with s:
    s.settimeout(5)
    try: s.recv(4096)
    except socket.timeout: pass
    s.sendall(("screendump " + screenshot + "\n").encode())
    time.sleep(2)
    try: response = s.recv(4096).decode(errors="replace")
    except socket.timeout: response = ""
if not pathlib.Path(screenshot).is_file() or pathlib.Path(screenshot).stat().st_size < 4096:
    raise SystemExit("QEMU did not produce a usable framebuffer screenshot: " + response)
PY

python3 - "$SCREEN" <<'PY'
import pathlib, sys
data = pathlib.Path(sys.argv[1]).read_bytes()
if not data.startswith(b"P6"):
    raise SystemExit("Framebuffer is not a raw PPM image")
i = 2
tokens = []
while len(tokens) < 3:
    while i < len(data) and data[i] in b" \t\r\n": i += 1
    if i < len(data) and data[i] == 35:
        while i < len(data) and data[i] not in b"\r\n": i += 1
        continue
    start = i
    while i < len(data) and data[i] not in b" \t\r\n": i += 1
    tokens.append(int(data[start:i]))
width, height, maximum = tokens
if i >= len(data) or data[i] not in b" \t\r\n":
    raise SystemExit("PPM header is missing its pixel separator")
if data[i:i+2] == b"\r\n": i += 2
else: i += 1
pixels = data[i:]
if width < 640 or height < 480 or maximum != 255 or len(pixels) < width * height * 3:
    raise SystemExit("Framebuffer dimensions or pixel data are invalid")
sample = pixels[:width * height * 3: max(3, (width * height * 3) // 50000)]
nonblack = sum(1 for n in sample if n > 12) / max(1, len(sample))
unique = len(set(sample[:20000]))
if nonblack < 0.02 or unique < 16:
    raise SystemExit(f"Framebuffer appears blank or unrendered (nonblack={nonblack:.3f}, sampled_levels={unique})")
print(f"Framebuffer rendered: {width}x{height}; nonblack sample fraction={nonblack:.3f}; sampled intensity levels={unique}")
PY

ISO_HASH_AFTER=$(sha256sum -- "$ISO" | awk '{print $1}')
[[ "$ISO_HASH_BEFORE" == "$ISO_HASH_AFTER" ]] || die "ISO changed during the test"
qemu-img check -q "$DISK" || die "disposable guest disk failed qemu-img check"
cat > "$OUT/result.txt" <<EOF
Comatozze OS graphical boot smoke test
Result: PASS
Live serial login prompt: detected
LightDM service: started
LightDM autologin PAM session for comatozze: opened
Framebuffer: nonblank desktop/greeter image captured
ISO: $(basename -- "$ISO")
ISO SHA-256: $ISO_HASH_AFTER
Runtime limit: $SECONDS_TO_RUN seconds
Guest memory: $MEMORY MiB
Disk: disposable qcow2 (16G virtual capacity)
VNC: localhost only
Host block devices attached: no
ISO modified: no
Installer executed: no
EOF
SUCCESS=1
printf 'Graphical QEMU smoke test passed. Diagnostics: %s\n' "$OUT"
