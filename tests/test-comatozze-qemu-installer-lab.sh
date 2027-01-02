#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
LAB="$ROOT/scripts/comatozze-qemu-installer-lab.sh"
AGENT="$ROOT/scripts/comatozze-qemu-installer-agent.py"
UNIT="$ROOT/systemd/comatozze-qemu-installer-test.service"
PROFILE="$ROOT/scripts/create-archiso-profile.sh"

bash -n "$LAB"
# The qcow2 format drive must not receive device-only properties such as serial.
grep -Fq 'if=none,id=installer_target' "$LAB"
grep -Fq -- '-device virtio-blk-pci,drive=installer_target,serial=CZ-QEMU-INSTALL-TEST' "$LAB"
if grep -Fq 'format=qcow2,if=virtio,serial=' "$LAB"; then
  echo "QEMU disk serial must be configured on the virtio-blk device, not the qcow2 format." >&2
  exit 1
fi
python3 - "$LAB" <<'PY'
import pathlib, sys
lines = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").splitlines()
index = next(i for i, line in enumerate(lines) if line.startswith('qemu-system-x86_64 "${common[@]}" -D "$OUT/installed-boots-qemu.log"'))
assert lines[index].endswith("\\"), "installed-system QEMU command must continue onto its serial arguments"
assert not lines[index].endswith("\\\\"), "installed-system QEMU command has an escaped backslash instead of a continuation"
assert ' -serial "file:$BOOT1_LOG" -boot order=c &' in lines[index + 1]
PY
python3 -m py_compile "$AGENT"
python3 - "$AGENT" <<'PY'
import importlib.util
import pathlib
import sys
import tempfile
spec = importlib.util.spec_from_file_location("comatozze_qemu_agent_test", sys.argv[1])
agent = importlib.util.module_from_spec(spec)
spec.loader.exec_module(agent)
with tempfile.TemporaryDirectory() as temporary:
    agent.FWCFG = pathlib.Path(temporary) / "missing"
    assert agent.main() == 0
    token = pathlib.Path(temporary) / "wrong-token"
    token.write_bytes(b"not-an-opt-in-token")
    agent.FWCFG = token
    assert agent.main() == 0
PY
grep -Fq 'CZ-QEMU-INSTALL-TEST' "$AGENT"
grep -Fq 'secrets.token_urlsafe(24)' "$AGENT"
if grep -Fq 'Comatozze-QEMU-Test-2026!' "$AGENT"; then echo "QEMU agent must not embed a reusable password." >&2; exit 1; fi
grep -Fq 'by_name/opt/comatozze/installer-test/raw' "$AGENT"
grep -Fq 'Expected exactly one disposable QEMU disk' "$AGENT"
grep -Fq 'engine.install(config)' "$AGENT"
grep -Fq 'sgdisk", "--verify"' "$AGENT"
grep -Fq 'btrfs", "subvolume", "list"' "$AGENT"
grep -Fq 'EFI/BOOT/BOOTX64.EFI' "$AGENT"
grep -Fq 'grub/grub.cfg' "$AGENT"
grep -Fq 'prepare_installed_login_test(target)' "$AGENT"
grep -Fq 'COMATOZZE_QEMU_LOGIN boot=%s RESULT=PASS' "$AGENT"
grep -Fq 'WantedBy=graphical.target' "$AGENT"
grep -Fq 'comatozze-qemu-installer-agent.py' "$PROFILE"
grep -Fq 'comatozze-qemu-installer-test.service' "$PROFILE"
grep -Fq 'ConditionPathExists=/sys/firmware/efi' "$UNIT"
grep -Fq 'serial=CZ-QEMU-INSTALL-TEST' "$LAB"
grep -Fq 'Host block devices attached: no' "$LAB"
grep -Fq 'Graphical user login: two LightDM PAM autologin sessions verified across reboot' "$LAB"
# QEMU must receive only the disposable image and the ISO, never a host disk.
if grep -Eq '(/dev/(sd|nvme|vd)[a-z]|/dev/disk/by-)' "$LAB"; then
  echo "QEMU lab must not reference host block-device paths" >&2
  exit 1
fi
echo "QEMU installer lab static safety checks passed."
