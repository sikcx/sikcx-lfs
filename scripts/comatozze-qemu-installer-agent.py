#!/usr/bin/env python3
"""Opt-in QEMU-only installer test agent.

The agent is inert unless QEMU supplies the exact fw_cfg test token. It will
only target a disk whose QEMU-provided serial is exactly
COMATOZZE-QEMU-INSTALL-TEST. It never searches for a fallback disk.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import socket
import traceback
from pathlib import Path

TOKEN = b"COMATOZZE-QEMU-INSTALL-TEST-v1"
FWCFG = Path("/sys/firmware/qemu_fw_cfg/by_name/opt/comatozze/installer-test/raw")
SERIAL = "COMATOZZE-QEMU-INSTALL-TEST"
ENGINE_DIR = Path("/usr/local/lib/comatozze")


def emit(message: str) -> None:
    line = f"COMATOZZE_QEMU_INSTALL {message}"
    print(line, flush=True)
    try:
        with open("/dev/ttyS0", "w", encoding="utf-8") as serial:
            serial.write(line + "\n")
    except OSError:
        pass


def main() -> int:
    try:
        if not FWCFG.is_file() or FWCFG.read_bytes().strip(b"\x00\n\r ") != TOKEN:
            return 0
    except OSError:
        return 0

    emit("START")
    engine = None
    try:
        sys.path.insert(0, str(ENGINE_DIR))
        import installer_engine as engine
        data = engine.inventory()
        candidates = [
            disk for disk in data.get("blockdevices", [])
            if disk.get("type") == "disk"
            and str(disk.get("serial") or "").strip() == SERIAL
        ]
        if len(candidates) != 1:
            raise engine.InstallError(
                f"Expected exactly one disposable QEMU disk with serial {SERIAL}; found {len(candidates)}."
            )
        disk = candidates[0]
        target = disk.get("path")
        if not isinstance(target, str) or not target.startswith("/dev/"):
            raise engine.InstallError("The identified QEMU test disk has no canonical device path.")

        config = {
            "target": target,
            "identity_kind": "serial",
            "identity_value": SERIAL,
            "username": "qemu-test",
            "hostname": "comatozze-qemu-test",
            "password": "Comatozze-QEMU-Test-2026!",
            "timezone": "UTC",
            "confirmation": f"ERASE {target} serial:{SERIAL}",
        }
        emit(f"TARGET {target} serial={SERIAL}")
        wait_for_network()
        engine.install(config)
        verify_installation(target)
        prepare_installed_login_test(target)
        emit("RESULT=PASS")
        subprocess.run(["systemctl", "poweroff"], check=False)
        return 0
    except Exception as exc:
        emit("RESULT=FAIL")
        emit(f"ERROR {type(exc).__name__}: {exc}")
        traceback.print_exc()
        if engine is not None:
            try:
                engine.cleanup_installer_mounts()
            except Exception as cleanup_error:
                emit(f"CLEANUP_ERROR {cleanup_error}")
        return 1


def wait_for_network() -> None:
    emit("WAITING_FOR_NETWORK")
    deadline = time.monotonic() + 300
    while time.monotonic() < deadline:
        try:
            socket.getaddrinfo("geo.mirror.pkgbuild.com", 443, type=socket.SOCK_STREAM)
            emit("NETWORK_READY")
            return
        except OSError:
            time.sleep(5)
    raise RuntimeError("QEMU guest networking/DNS did not become available within five minutes.")


def prepare_installed_login_test(target: str) -> None:
    """Add a disposable-test-only autologin probe to the qcow2 installation."""
    root = target + ("p2" if "nvme" in Path(target).name or "mmcblk" in Path(target).name else "2")
    mountpoint = Path("/run/comatozze-qemu-login-setup")
    mountpoint.mkdir(parents=True, exist_ok=True)
    run = subprocess.run
    try:
        run(["mount", "-o", "subvol=@", root, str(mountpoint)], check=True)
        run([
            "arch-chroot", str(mountpoint), "bash", "-c",
            "getent group autologin >/dev/null || groupadd --system autologin; "
            "usermod --append --groups autologin qemu-test"
        ], check=True)

        lightdm = mountpoint / "etc/lightdm/lightdm.conf.d"
        lightdm.mkdir(parents=True, exist_ok=True)
        (lightdm / "90-comatozze-qemu-test.conf").write_text(
            "[Seat:*]\nautologin-user=qemu-test\nautologin-session=plasma\n",
            encoding="utf-8",
        )

        script_path = mountpoint / "usr/local/lib/comatozze-qemu-login-check.sh"
        script_path.write_text(r'''#!/usr/bin/env bash
set -Eeuo pipefail
STATE=/var/lib/comatozze-qemu-test
mkdir -p "$STATE"
count=0
if [[ -f "$STATE/boot-count" ]]; then count=$(cat "$STATE/boot-count"); fi
[[ "$count" =~ ^[0-9]+$ ]] || exit 31
count=$((count + 1))
(( count <= 2 )) || exit 32
printf '%s\n' "$count" > "$STATE/boot-count"
for _ in $(seq 1 120); do
  if journalctl -b --no-pager -o cat 2>/dev/null | grep -Fq 'pam_unix(lightdm:session): session opened for user qemu-test'; then
    printf 'COMATOZZE_QEMU_LOGIN boot=%s RESULT=PASS\n' "$count" > /dev/ttyS0
    if (( count == 1 )); then
      sleep 15
      systemctl reboot
      exit 0
    fi
    rm -f /etc/lightdm/lightdm.conf.d/90-comatozze-qemu-test.conf
    rm -f /etc/systemd/system/comatozze-qemu-login-check.service
    rm -f /usr/local/lib/comatozze-qemu-login-check.sh
    systemctl daemon-reload
    sleep 15
    systemctl poweroff
    exit 0
  fi
  sleep 2
done
printf 'COMATOZZE_QEMU_LOGIN boot=%s RESULT=FAIL\n' "$count" > /dev/ttyS0
exit 33
''', encoding="utf-8")
        script_path.chmod(0o755)

        unit_path = mountpoint / "etc/systemd/system/comatozze-qemu-login-check.service"
        unit_path.write_text(
            "[Unit]\nDescription=Disposable Comatozze QEMU graphical login verification\n"
            "Wants=lightdm.service\nAfter=lightdm.service\n\n"
            "[Service]\nType=oneshot\nExecStart=/usr/local/lib/comatozze-qemu-login-check.sh\n"
            "TimeoutStartSec=5min\nStandardOutput=journal\nStandardError=journal\n\n"
            "[Install]\nWantedBy=graphical.target\n",
            encoding="utf-8",
        )
        wants = mountpoint / "etc/systemd/system/graphical.target.wants"
        wants.mkdir(parents=True, exist_ok=True)
        link = wants / "comatozze-qemu-login-check.service"
        link.symlink_to("/etc/systemd/system/comatozze-qemu-login-check.service")
    finally:
        run(["umount", str(mountpoint)], check=False)


def verify_installation(target: str) -> None:
    run = subprocess.run
    run(["sgdisk", "--verify", target], check=True, capture_output=True, text=True)
    if "nvme" in Path(target).name or "mmcblk" in Path(target).name:
        esp, root = target + "p1", target + "p2"
    else:
        esp, root = target + "1", target + "2"

    def output(args: list[str]) -> str:
        result = run(args, check=True, capture_output=True, text=True)
        return result.stdout

    partition_one = output(["sgdisk", "-i", "1", target])
    partition_two = output(["sgdisk", "-i", "2", target])
    if "EF00" not in partition_one:
        raise RuntimeError("Partition 1 is not marked as an EFI System Partition.")
    if "8300" not in partition_two:
        raise RuntimeError("Partition 2 is not marked as a Linux filesystem.")
    if output(["blkid", "-s", "TYPE", "-o", "value", esp]).strip() != "vfat":
        raise RuntimeError("EFI partition is not FAT/VFAT.")
    if output(["blkid", "-s", "TYPE", "-o", "value", root]).strip() != "btrfs":
        raise RuntimeError("Root partition is not Btrfs.")

    root_mount = Path("/run/comatozze-qemu-verify-root")
    esp_mount = Path("/run/comatozze-qemu-verify-esp")
    root_mount.mkdir(parents=True, exist_ok=True)
    esp_mount.mkdir(parents=True, exist_ok=True)
    try:
        run(["mount", "-o", "ro,subvol=@", root, str(root_mount)], check=True)
        run(["mount", "-o", "ro", esp, str(esp_mount)], check=True)
        fstab = (root_mount / "etc/fstab").read_text(encoding="utf-8")
        root_uuid = output(["blkid", "-s", "UUID", "-o", "value", root]).strip()
        esp_uuid = output(["blkid", "-s", "UUID", "-o", "value", esp]).strip()
        if not root_uuid or f"UUID={root_uuid}" not in fstab:
            raise RuntimeError("fstab does not contain the installed Btrfs UUID.")
        if not esp_uuid or f"UUID={esp_uuid}" not in fstab:
            raise RuntimeError("fstab does not contain the EFI partition UUID.")
        for subvol in ("@", "@home", "@log", "@cache"):
            if f"subvol={subvol}" not in fstab:
                raise RuntimeError(f"fstab is missing Btrfs subvolume {subvol}.")
        subvolumes = output(["btrfs", "subvolume", "list", str(root_mount)])
        for subvol in ("@", "@home", "@log", "@cache"):
            if not any(line.rstrip().endswith(" path " + subvol) for line in subvolumes.splitlines()):
                raise RuntimeError(f"Installed Btrfs filesystem is missing subvolume {subvol}.")
        boot_candidates = (
            esp_mount / "EFI/BOOT/BOOTX64.EFI",
            esp_mount / "EFI/Comatozze/grubx64.efi",
        )
        if not any(path.is_file() and path.stat().st_size > 0 for path in boot_candidates):
            raise RuntimeError("UEFI fallback or Comatozze GRUB EFI loader is missing.")
        grub_config = esp_mount / "grub/grub.cfg"
        if not grub_config.is_file() or grub_config.stat().st_size == 0:
            raise RuntimeError("GRUB configuration is missing from the EFI partition.")
    finally:
        run(["umount", str(esp_mount)], check=False)
        run(["umount", str(root_mount)], check=False)


if __name__ == "__main__":
    raise SystemExit(main())
