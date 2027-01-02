#!/usr/bin/env bash
# Full destructive installer exercise against one freshly-created qcow2 disk.
# QEMU receives no host block device: only the ISO and this new regular file.
set -Eeuo pipefail
umask 077

usage() {
  cat <<'EOF'
Usage: comatozze-qemu-installer-lab.sh ISO [--output NEW_DIR] [--memory MiB] [--install-timeout SEC]

Boots the actual ISO under UEFI, invokes the real installer engine through an
opt-in fw_cfg test agent, verifies GPT/FAT32/Btrfs/fstab/subvolumes/GRUB, then
boots the installed disk twice and captures screenshots and logs.

Requires qemu-system-x86_64, qemu-img, OVMF firmware, Python 3 and sha256sum.
The only writable guest disk is a newly-created qcow2 file with a fixed test
serial. No host block device is passed to QEMU.
EOF
}
die(){ printf 'ERROR: %s\n' "$*" >&2; exit 1; }
(($#)) || { usage >&2; exit 2; }
ISO=$1; shift
OUT=""
MEMORY=4096
INSTALL_TIMEOUT=4500
while (($#)); do
  case "$1" in
    --output) (($# >= 2)) || die "--output needs a path"; OUT=$2; shift 2 ;;
    --memory) (($# >= 2)) || die "--memory needs a value"; MEMORY=$2; shift 2 ;;
    --install-timeout) (($# >= 2)) || die "--install-timeout needs a value"; INSTALL_TIMEOUT=$2; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ -f "$ISO" && ! -L "$ISO" && -s "$ISO" ]] || die "ISO must be a non-empty regular file"
[[ "$MEMORY" =~ ^[0-9]+$ ]] && ((MEMORY >= 2048 && MEMORY <= 65536)) || die "memory must be 2048..65536 MiB"
[[ "$INSTALL_TIMEOUT" =~ ^[0-9]+$ ]] && ((INSTALL_TIMEOUT >= 300 && INSTALL_TIMEOUT <= 14400)) || die "install timeout must be 300..14400 seconds"
for cmd in qemu-system-x86_64 qemu-img sha256sum python3; do command -v "$cmd" >/dev/null 2>&1 || die "missing command: $cmd"; done

find_first() { for candidate in "$@"; do [[ -f "$candidate" ]] && { printf '%s\n' "$candidate"; return 0; }; done; return 1; }
CODE=$(find_first /usr/share/OVMF/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/edk2-ovmf/x64/OVMF_CODE.fd) || die "OVMF_CODE firmware not found"
VARS_TEMPLATE=$(find_first /usr/share/OVMF/OVMF_VARS.fd /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/edk2/x64/OVMF_VARS.4m.fd /usr/share/edk2-ovmf/x64/OVMF_VARS.fd) || die "OVMF_VARS template not found"

if [[ -n "$OUT" ]]; then
  [[ ! -e "$OUT" && ! -L "$OUT" ]] || die "output path already exists"
  mkdir -p -- "$(dirname -- "$OUT")"; mkdir -- "$OUT"
else
  OUT=$(mktemp -d "${TMPDIR:-/tmp}/comatozze-qemu-install.XXXXXXXX")
fi
OUT=$(cd -- "$OUT" && pwd -P)
DISK="$OUT/installer-target.qcow2"
VARS="$OUT/OVMF_VARS.fd"
INSTALL_LOG="$OUT/install-serial.log"
INSTALL_QEMU_LOG="$OUT/install-qemu.log"
BOOT1_LOG="$OUT/installed-boot1-serial.log"
BOOT2_LOG="$OUT/installed-boot2-serial.log"
MONITOR="$OUT/monitor.sock"
SCREEN1="$OUT/installed-boot1.ppm"
SCREEN2="$OUT/installed-boot2.ppm"
PID=""
cleanup(){ if [[ -n "$PID" ]] && kill -0 "$PID" 2>/dev/null; then kill "$PID" 2>/dev/null || true; wait "$PID" 2>/dev/null || true; fi; }
trap cleanup EXIT INT TERM

ISO_HASH=$(sha256sum "$ISO" | awk '{print $1}')
cp -- "$VARS_TEMPLATE" "$VARS"
qemu-img create -q -f qcow2 "$DISK" 32G
qemu-img check -q "$DISK"

common=(
  -machine q35 -accel tcg,thread=multi -cpu max -m "$MEMORY" -smp 2
  -drive "if=pflash,format=raw,readonly=on,file=$CODE"
  -drive "if=pflash,format=raw,file=$VARS"
  -drive "file=$DISK,format=qcow2,if=none,id=installer_target"
  -device virtio-blk-pci,drive=installer_target,serial=CZ-QEMU-INSTALL-TEST
  -netdev user,id=net0 -device virtio-net-pci,netdev=net0
  -display vnc=127.0.0.1:99 -monitor "unix:$MONITOR,server,nowait"
)

printf '[lab] booting actual ISO under UEFI; disposable disk=%s\n' "$DISK"
qemu-system-x86_64 "${common[@]}" -D "$INSTALL_QEMU_LOG" -d guest_errors -serial "file:$INSTALL_LOG" -cdrom "$ISO" -boot order=d \
  -fw_cfg name=opt/comatozze/installer-test,string=COMATOZZE-QEMU-INSTALL-TEST-v1 &
PID=$!
deadline=$((SECONDS + INSTALL_TIMEOUT))
while ((SECONDS < deadline)); do
  kill -0 "$PID" 2>/dev/null || break
  if grep -Fq 'COMATOZZE_QEMU_INSTALL RESULT=PASS' "$INSTALL_LOG" 2>/dev/null; then break; fi
  if grep -Fq 'COMATOZZE_QEMU_INSTALL RESULT=FAIL' "$INSTALL_LOG" 2>/dev/null; then
    tail -n 160 "$INSTALL_LOG" >&2 || true
    die "real installer integration agent reported failure"
  fi
  sleep 3
done
grep -Fq 'COMATOZZE_QEMU_INSTALL RESULT=PASS' "$INSTALL_LOG" || {
  tail -n 160 "$INSTALL_LOG" >&2 || true
  tail -n 100 "$INSTALL_QEMU_LOG" >&2 || true
  die "installer did not finish and verify the installed disk within timeout"
}
wait "$PID" || true
PID=""
qemu-img check -q "$DISK" || die "installed qcow2 failed integrity check"

capture_screenshot() {
  local screenshot=$1
  python3 - "$MONITOR" "$screenshot" <<'PY'
import pathlib, socket, sys, time
monitor, target = sys.argv[1:]
deadline = time.monotonic() + 30
while time.monotonic() < deadline:
    try:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.connect(monitor); break
    except OSError: time.sleep(.25)
else: raise SystemExit("QEMU monitor unavailable")
with s:
    s.settimeout(8)
    try: s.recv(4096)
    except OSError: pass
    s.sendall(("screendump " + target + "\n").encode())
    time.sleep(1)
    try: s.recv(4096)
    except OSError: pass
p = pathlib.Path(target)
if not p.is_file() or p.stat().st_size < 4096: raise SystemExit("missing/empty framebuffer screenshot")
PY
  python3 - "$screenshot" <<'PY'
import pathlib, sys
data=pathlib.Path(sys.argv[1]).read_bytes()
if not data.startswith(b"P6"): raise SystemExit("not a PPM framebuffer")
i=2; tokens=[]
while len(tokens)<3:
    while i<len(data) and data[i] in b" \t\r\n": i+=1
    if i<len(data) and data[i]==35:
        while i<len(data) and data[i] not in b"\r\n": i+=1
        continue
    start=i
    while i<len(data) and data[i] not in b" \t\r\n": i+=1
    tokens.append(int(data[start:i]))
w,h,m=tokens
if i>=len(data): raise SystemExit("invalid PPM header")
i += 2 if data[i:i+2]==b"\r\n" else 1
pixels=data[i:]
if w<640 or h<480 or m!=255 or len(pixels)<w*h*3: raise SystemExit("invalid framebuffer data")
sample=pixels[:w*h*3:max(3,(w*h*3)//50000)]
if sum(v>12 for v in sample)/max(1,len(sample))<0.02: raise SystemExit("framebuffer appears blank")
print(f"Captured nonblank {w}x{h} framebuffer")
PY
}
wait_for_login_marker() {
  local marker=$1
  local deadline=$((SECONDS + 360))
  while ((SECONDS < deadline)); do
    grep -Fq "$marker" "$BOOT1_LOG" 2>/dev/null && return 0
    if grep -Fq 'COMATOZZE_QEMU_LOGIN' "$BOOT1_LOG" 2>/dev/null && grep -Fq 'RESULT=FAIL' "$BOOT1_LOG"; then
      tail -n 160 "$BOOT1_LOG" >&2 || true
      die "installed graphical login test failed"
    fi
    kill -0 "$PID" 2>/dev/null || { tail -n 120 "$BOOT1_LOG" >&2 || true; die "installed VM powered off before login verification"; }
    sleep 2
  done
  tail -n 160 "$BOOT1_LOG" >&2 || true
  die "timed out waiting for installed graphical login marker: $marker"
}

printf '[lab] booting installed system; verifying graphical autologin twice across reboot\n'
qemu-system-x86_64 "${common[@]}" -D "$OUT/installed-boots-qemu.log" -d guest_errors \
  -serial "file:$BOOT1_LOG" -boot order=c &
PID=$!
wait_for_login_marker 'COMATOZZE_QEMU_LOGIN boot=1 RESULT=PASS'
capture_screenshot "$SCREEN1"
wait_for_login_marker 'COMATOZZE_QEMU_LOGIN boot=2 RESULT=PASS'
capture_screenshot "$SCREEN2"
wait "$PID" || true
PID=""
ISO_HASH_AFTER=$(sha256sum "$ISO" | awk '{print $1}')
[[ "$ISO_HASH" == "$ISO_HASH_AFTER" ]] || die "ISO changed during QEMU testing"

cat > "$OUT/result.txt" <<EOF
Comatozze OS QEMU installer integration lab
Result: INSTALLER_TWO_GRAPHICAL_LOGINS_AND_REBOOT_PASS
ISO: $(basename "$ISO")
ISO SHA-256: $ISO_HASH
Guest memory: $MEMORY MiB
Firmware: OVMF UEFI; Secure Boot disabled
Writable guest disk: newly-created qcow2 only (32 GiB virtual)
QEMU test disk serial: CZ-QEMU-INSTALL-TEST
Installer engine: executed from the actual live ISO
Verified by guest agent: GPT, EFI FAT32, Btrfs, @/@home/@log/@cache, fstab entries, EFI bootloader
Installed-system boots: two
Graphical framebuffer screenshots: two nonblank captures
Host block devices attached: no
Graphical user login: two LightDM PAM autologin sessions verified across reboot
EOF
printf '[lab] PASS; evidence retained in %s\n' "$OUT"
