#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/scripts/comatozze-iso-smoke-test.sh"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT
bash -n "$APP"
help="$(bash "$APP" --help)"
grep -q 'nonblank graphical framebuffer' <<<"$help"
grep -q 'Display-manager journal wording is not a boot gate' <<<"$help"
grep -q 'VNC' <<<"$help"
! grep -q 'pam_unix' "$APP"
grep -Fq 'dump_boot_diagnostics' "$APP"
! grep -Fq 'LightDM did not open the autologin PAM session' "$APP"
grep -q 'screendump' "$APP"
grep -q 'Framebuffer appears blank or unrendered' "$APP"
grep -q 'Host block devices attached: no' "$APP"
mkdir -p "$TMP/mock-bin"
cat > "$TMP/mock-bin/qemu-img" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  create) : > "$5" ;;
  check) [[ "$2" == -q && -f "$3" ]] ;;
  *) exit 40 ;;
esac
MOCK
cat > "$TMP/mock-bin/qemu-system-x86_64" <<'MOCK'
#!/usr/bin/env python3
import os, pathlib, signal, socket, sys, threading, time
args = sys.argv[1:]
serial = next(a[5:] for a in args if a.startswith("file:") and args[args.index("-serial")+1] == a)
monitor = next(a[5:].split(",")[0] for a in args if a.startswith("unix:"))
pathlib.Path(serial).write_text(
    "Comatozze OS live environment\ncomatozze-live login: \n"
    "Started Light Display Manager.\n"
    "Reached target Graphical Interface.\n"
    "pam_unix(lightdm:session): session opened for user comatozze(uid=1000)\n"
)
try: os.unlink(monitor)
except FileNotFoundError: pass
server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
server.bind(monitor); server.listen(1); server.settimeout(.5)
def serve():
    while True:
        try: conn,_=server.accept()
        except socket.timeout: continue
        with conn:
            conn.sendall(b"QEMU mock monitor\n(qemu) ")
            command=conn.recv(4096).decode(errors="replace")
            if command.startswith("screendump "):
                target=command.split(" ",1)[1].strip()
                w,h=800,600
                with open(target,"wb") as out:
                    out.write(f"P6\n{w} {h}\n255\n".encode())
                    out.write(bytes(component for y in range(h) for x in range(w) for component in (x%256,y%256,(x+y)%256)))
                conn.sendall(b"Wrote screenshot\n")
thread=threading.Thread(target=serve,daemon=True); thread.start()
try:
    while True: time.sleep(1)
except KeyboardInterrupt: pass
MOCK
chmod +x "$TMP/mock-bin/"*
export PATH="$TMP/mock-bin:$PATH"
printf 'fake iso image bytes\n' > "$TMP/test.iso"
before="$(sha256sum "$TMP/test.iso" | awk '{print $1}')"
bash "$APP" "$TMP/test.iso" --output "$TMP/result" --memory 2048 --seconds 30
after="$(sha256sum "$TMP/test.iso" | awk '{print $1}')"
[[ "$before" == "$after" ]]

grep -q 'Graphical framebuffer: nonblank image captured' "$TMP/result/result.txt"
grep -q 'Host block devices attached: no' "$TMP/result/result.txt"
[[ -f "$TMP/result/guest.qcow2" && -s "$TMP/result/desktop.ppm" ]]
if bash "$APP" "$TMP/test.iso" --output "$TMP/invalid-memory" --memory 512 >/dev/null 2>&1; then
  echo "Smoke test unexpectedly accepted insufficient guest memory" >&2
  exit 1
fi
echo "Comatozze graphical ISO smoke-test safety and artifact tests passed."
