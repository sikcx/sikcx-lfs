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
    if not FWCFG.is_file() or FWCFG.read_bytes().strip(b"\x00\n\r ") != TOKEN:
        return 0

    emit("START")
    sys.path.insert(0, str(ENGINE_DIR))
    import installer_engine as engine

    try:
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
        engine.install(config)
        verify_installation(target)
        emit("RESULT=PASS")
        subprocess.run(["systemctl", "poweroff"], check=False)
        return 0
    except Exception as exc:
        emit("RESULT=FAIL")
        emit(f"ERROR {type(exc).__name__}: {exc}")
        traceback.print_exc()
        try:
            engine.cleanup_installer_mounts()
        except Exception as cleanup_error:
            emit(f"CLEANUP_ERROR {cleanup_error}")
        return 1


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
    finally:
        run(["umount", str(esp_mount)], check=False)
        run(["umount", str(root_mount)], check=False)


if __name__ == "__main__":
    raise SystemExit(main())
