"""Safe, read-only disk inventory and installation-plan builder.

This module never partitions, formats, mounts, or writes to block devices.
"""
from __future__ import annotations

import json
from pathlib import PurePosixPath
from typing import Any

SCHEMA = "comatozze.install-plan.v1"
MINIMUM_BYTES = 20 * 1024 ** 3


class PlanError(ValueError):
    """Raised when a requested target is not safe for planning."""


def _walk_disks(payload: dict[str, Any]) -> list[dict[str, Any]]:
    devices = payload.get("blockdevices")
    if not isinstance(devices, list):
        raise PlanError("lsblk inventory has no blockdevices list")
    return [item for item in devices if isinstance(item, dict) and item.get("type") == "disk"]


def _descendants(device: dict[str, Any]):
    yield device
    children = device.get("children") or []
    if isinstance(children, list):
        for child in children:
            if isinstance(child, dict):
                yield from _descendants(child)


def _mounted_paths(device: dict[str, Any]) -> list[str]:
    mounts = []
    for item in _descendants(device):
        values = item.get("mountpoints") or []
        if isinstance(values, str):
            values = [values]
        if isinstance(values, list):
            mounts.extend(str(value) for value in values if value)
        single = item.get("mountpoint")
        if single:
            mounts.append(str(single))
    return sorted(set(mounts))


def _flag_enabled(value: Any) -> bool:
    """Normalize lsblk boolean representations conservatively."""
    if value is True or value == 1:
        return True
    if isinstance(value, str):
        return value.strip().lower() in {"1", "true", "yes", "on"}
    return False


def _device_path(device: dict[str, Any]) -> str:
    path = device.get("path")
    if (not isinstance(path, str) or not path.startswith("/dev/")
            or path == "/dev/" or ".." in PurePosixPath(path).parts):
        raise PlanError("device has no canonical /dev path")
    return path


def inspect_targets(payload: dict[str, Any]) -> list[dict[str, Any]]:
    """Return conservative eligibility information for whole-disk devices."""
    results = []
    for disk in _walk_disks(payload):
        path = disk.get("path") or ("/dev/" + str(disk.get("name", "")))
        try:
            size = int(disk.get("size") or 0)
        except (TypeError, ValueError):
            size = 0
        mounts = _mounted_paths(disk)
        reasons = []
        if _flag_enabled(disk.get("rm")):
            reasons.append("removable media is excluded by default")
        if _flag_enabled(disk.get("ro")):
            reasons.append("device is read-only")
        if mounts:
            reasons.append("device or a child partition is mounted")
        if size < MINIMUM_BYTES:
            reasons.append("device is smaller than the 20 GiB planning minimum")
        if not isinstance(path, str) or not path.startswith("/dev/"):
            reasons.append("device has no canonical /dev path")
        results.append({
            "path": path,
            "size_bytes": size,
            "model": str(disk.get("model") or "").strip(),
            "transport": disk.get("tran") or "unknown",
            "eligible_for_dry_run": not reasons,
            "reasons": reasons,
            "mounted_paths": mounts,
        })
    return results


def build_plan(payload: dict[str, Any], target: str, firmware: str = "uefi") -> dict[str, Any]:
    """Build a non-executable layout proposal for a discovered whole disk."""
    if firmware not in ("uefi", "bios"):
        raise PlanError("firmware must be uefi or bios")
    matches = [disk for disk in _walk_disks(payload)
               if (disk.get("path") or ("/dev/" + str(disk.get("name", "")))) == target]
    if len(matches) != 1:
        raise PlanError("target must match exactly one whole disk in the current lsblk inventory")
    disk = matches[0]
    _device_path(disk)
    status = next((item for item in inspect_targets(payload) if item["path"] == target), None)
    if not status or not status["eligible_for_dry_run"]:
        reasons = status["reasons"] if status else ["target is not eligible"]
        raise PlanError("target rejected: " + "; ".join(reasons))

    size = status["size_bytes"]
    if firmware == "uefi":
        boot_bytes = 1 * 1024 ** 3
        partitions = [
            {"number": 1, "role": "EFI System Partition", "size_bytes": boot_bytes,
             "filesystem": "FAT32", "mountpoint": "/boot"},
            {"number": 2, "role": "Comatozze system", "size_bytes": size - boot_bytes,
             "filesystem": "Btrfs", "mountpoint": "/", "subvolumes": ["@", "@home", "@log", "@cache"]},
        ]
        boot_mode = "UEFI"
    else:
        boot_bytes = 2 * 1024 ** 2
        partitions = [
            {"number": 1, "role": "BIOS boot partition", "size_bytes": boot_bytes,
             "filesystem": None, "mountpoint": None},
            {"number": 2, "role": "Comatozze system", "size_bytes": size - boot_bytes,
             "filesystem": "Btrfs", "mountpoint": "/", "subvolumes": ["@", "@home", "@log", "@cache"]},
        ]
        boot_mode = "Legacy BIOS"

    return {
        "schema": SCHEMA,
        "product": "Comatozze OS",
        "mode": "DRY_RUN_ONLY",
        "target": {"path": target, "size_bytes": size,
                   "model": status["model"], "transport": status["transport"]},
        "partition_table": "GPT",
        "boot_mode": boot_mode,
        "partitions": partitions,
        "safety": {
            "destructive_operations_performed": False,
            "requires_human_review": True,
            "warning": "Proposal only. No partitioning, formatting, mounting, or installation was performed.",
        },
    }


def load_lsblk_json(raw: str) -> dict[str, Any]:
    try:
        value = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise PlanError("could not parse lsblk JSON: " + str(exc)) from exc
    if not isinstance(value, dict):
        raise PlanError("lsblk JSON root must be an object")
    return value
