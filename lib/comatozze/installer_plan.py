"""Safe, read-only disk inventory and installation-plan builder.

This module never partitions, formats, mounts, or writes to block devices.
"""
from __future__ import annotations

import hashlib
import json
import re
from collections import Counter
from typing import Any

SCHEMA = "comatozze.install-plan.v1"
MINIMUM_BYTES = 20 * 1024 ** 3
_DEVICE_PATH = re.compile(r"^/dev/[A-Za-z0-9._+-]+$")


class PlanError(ValueError):
    """Raised when a requested target is not safe for planning."""


def _walk_disks(payload: dict[str, Any]) -> list[dict[str, Any]]:
    if not isinstance(payload, dict):
        raise PlanError("lsblk inventory root must be an object")
    devices = payload.get("blockdevices")
    if not isinstance(devices, list):
        raise PlanError("lsblk inventory has no blockdevices list")
    if any(not isinstance(item, dict) for item in devices):
        raise PlanError("lsblk inventory contains a malformed device entry")
    return [item for item in devices if item.get("type") == "disk"]


def _descendants(device: dict[str, Any]):
    yield device
    children = device.get("children")
    if children is None:
        return
    if not isinstance(children, list):
        raise PlanError("lsblk device children must be a list")
    for child in children:
        if not isinstance(child, dict):
            raise PlanError("lsblk inventory contains a malformed child device")
        yield from _descendants(child)


def _swap_paths(device: dict[str, Any]) -> list[str]:
    """Return paths carrying a swap signature; exclude them conservatively."""
    paths = []
    for item in _descendants(device):
        fstype = item.get("fstype")
        if isinstance(fstype, str) and fstype.strip().lower() == "swap":
            name = item.get("path")
            if not isinstance(name, str) or not _DEVICE_PATH.fullmatch(name):
                name = item.get("name")
                name = "/dev/" + name if isinstance(name, str) and name else "unknown device"
            paths.append(name)
    return sorted(set(paths))


def _mounted_paths(device: dict[str, Any]) -> list[str]:
    mounts = []
    for item in _descendants(device):
        values = item.get("mountpoints")
        if values is not None:
            if isinstance(values, str):
                values = [values]
            if not isinstance(values, list):
                raise PlanError("lsblk mountpoints must be a list or string")
            mounts.extend(str(value).strip() for value in values
                          if value is not None and str(value).strip())
        single = item.get("mountpoint")
        if single is not None and str(single).strip():
            mounts.append(str(single).strip())
    return sorted(set(mounts))


def _flag_state(value: Any) -> bool | None:
    """Parse lsblk boolean fields; None means the input is malformed/unknown."""
    if value is True:
        return True
    if value is False:
        return False
    if isinstance(value, int) and not isinstance(value, bool):
        return value == 1 if value in (0, 1) else None
    if isinstance(value, str):
        normalized = value.strip().lower()
        if normalized in {"1", "true", "yes", "on"}:
            return True
        if normalized in {"0", "false", "no", "off"}:
            return False
    return None


def _device_path(device: dict[str, Any]) -> str:
    path = device.get("path")
    if not isinstance(path, str) or not _DEVICE_PATH.fullmatch(path):
        raise PlanError("device has no canonical /dev path")
    name = device.get("name")
    if isinstance(name, str) and name and path != "/dev/" + name:
        raise PlanError("device path does not match its lsblk name")
    return path


def _disk_path(device: dict[str, Any]) -> str:
    path = device.get("path")
    if path is None or path == "":
        name = device.get("name")
        if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z0-9._+-]+", name):
            raise PlanError("device has no canonical /dev path")
        path = "/dev/" + name
    if not isinstance(path, str):
        raise PlanError("device has no canonical /dev path")
    _device_path({"path": path, "name": device.get("name")})
    return path


def _size_bytes(device: dict[str, Any]) -> int:
    value = device.get("size")
    if isinstance(value, bool) or not isinstance(value, (int, str)):
        return 0
    try:
        size = int(value)
    except (TypeError, ValueError, OverflowError):
        return 0
    return size if size >= 0 else 0


def inspect_targets(payload: dict[str, Any]) -> list[dict[str, Any]]:
    """Return conservative eligibility information for whole-disk devices.

    Duplicate whole-disk paths invalidate every matching entry. Marking only
    the later entry would leave the first duplicate looking selectable in a UI.
    """
    results = []
    disks = _walk_disks(payload)
    path_values = []
    for disk in disks:
        try:
            path_values.append(_disk_path(disk))
        except PlanError:
            path_values.append(str(disk.get("path") or ""))
    path_counts = Counter(path for path in path_values if path)
    for disk in disks:
        try:
            path = _disk_path(disk)
            path_valid = True
        except PlanError:
            path = str(disk.get("path") or "")
            path_valid = False
        size = _size_bytes(disk)
        mounts = _mounted_paths(disk)
        swap_paths = _swap_paths(disk)
        reasons = []
        if not path_valid:
            reasons.append("device has no canonical /dev path")
        if path and path_counts[path] > 1:
            reasons.append("duplicate device path in lsblk inventory")
        removable = _flag_state(disk.get("rm"))
        read_only = _flag_state(disk.get("ro"))
        if removable is None:
            reasons.append("removable-media status is missing or malformed")
        elif removable:
            reasons.append("removable media is excluded by default")
        if read_only is None:
            reasons.append("read-only status is missing or malformed")
        elif read_only:
            reasons.append("device is read-only")
        if mounts:
            reasons.append("device or a child partition is mounted")
        if swap_paths:
            reasons.append("device contains a swap-formatted partition (excluded by default)")
        if size < MINIMUM_BYTES:
            reasons.append("device is smaller than the 20 GiB planning minimum")
        model = disk.get("model")
        transport = disk.get("tran")
        results.append({
            "path": path,
            "size_bytes": size,
            "model": model.strip() if isinstance(model, str) else "",
            "transport": transport.strip() if isinstance(transport, str) and transport.strip() else "unknown",
            "serial": str(disk.get("serial") or "").strip(),
            "wwn": str(disk.get("wwn") or "").strip(),
            "eligible_for_dry_run": not reasons,
            "reasons": reasons,
            "mounted_paths": mounts,
            "swap_paths": swap_paths,
        })
    return results


def inventory_fingerprint(payload: dict[str, Any]) -> str:
    """Hash the complete lsblk snapshot so a reviewed plan cannot silently go stale."""
    _walk_disks(payload)
    try:
        encoded = json.dumps(payload, sort_keys=True, separators=(",", ":"),
                             ensure_ascii=True, allow_nan=False).encode("utf-8")
    except (TypeError, ValueError) as exc:
        raise PlanError("lsblk inventory cannot be fingerprinted safely") from exc
    return hashlib.sha256(encoded).hexdigest()


def review_phrase(plan: dict[str, Any]) -> str:
    """Return a non-destructive phrase for confirming the displayed target."""
    if not isinstance(plan, dict) or plan.get("schema") != SCHEMA:
        raise PlanError("unsupported installation plan")
    target = plan.get("target")
    if not isinstance(target, dict) or not isinstance(target.get("path"), str):
        raise PlanError("plan has no valid target")
    path = target["path"]
    if not _DEVICE_PATH.fullmatch(path):
        raise PlanError("plan target is not a canonical /dev path")
    size = target.get("size_bytes")
    if isinstance(size, bool) or not isinstance(size, int) or size <= 0:
        raise PlanError("plan target has no valid size")
    return "REVIEW " + path + " " + str(size) + " BYTES"


def verify_review(plan: dict[str, Any], payload: dict[str, Any], typed_phrase: str) -> dict[str, Any]:
    """Verify a human review against the exact current inventory; never authorizes writes."""
    if not isinstance(plan, dict) or plan.get("schema") != SCHEMA:
        raise PlanError("unsupported installation plan")
    if plan.get("mode") != "DRY_RUN_ONLY":
        raise PlanError("only dry-run plans can be reviewed by this interface")
    safety = plan.get("safety")
    if not isinstance(safety, dict) or safety.get("destructive_operations_performed") is not False:
        raise PlanError("plan safety state is invalid")
    expected = plan.get("inventory_sha256")
    if not isinstance(expected, str) or not re.fullmatch(r"[0-9a-f]{64}", expected):
        raise PlanError("plan has no valid inventory fingerprint")
    if inventory_fingerprint(payload) != expected:
        raise PlanError("device inventory changed; discard this plan and rescan")
    phrase = review_phrase(plan)
    if not isinstance(typed_phrase, str) or typed_phrase != phrase:
        raise PlanError("typed review phrase does not match the selected target")
    targets = [entry for entry in inspect_targets(payload)
               if entry["path"] == plan["target"]["path"]]
    if len(targets) != 1 or not targets[0]["eligible_for_dry_run"]:
        raise PlanError("selected target is no longer eligible")
    if targets[0]["size_bytes"] != plan["target"].get("size_bytes"):
        raise PlanError("target size changed; discard this plan and rescan")
    return {
        "schema": "comatozze.install-review.v1",
        "reviewed_target": plan["target"]["path"],
        "inventory_sha256": expected,
        "review_phrase_matched": True,
        "destructive_operations_authorized": False,
    }


def build_plan(payload: dict[str, Any], target: str, firmware: str = "uefi") -> dict[str, Any]:
    """Build a non-executable layout proposal for a discovered whole disk."""
    if not isinstance(target, str) or not _DEVICE_PATH.fullmatch(target):
        raise PlanError("target must be a canonical whole-disk /dev path")
    if not isinstance(firmware, str) or firmware.lower() not in ("uefi", "bios"):
        raise PlanError("firmware must be uefi or bios")
    firmware = firmware.lower()
    disks = _walk_disks(payload)
    matches = []
    for disk in disks:
        try:
            path = _disk_path(disk)
        except PlanError:
            continue
        if path == target:
            matches.append(disk)
    if len(matches) > 1:
        raise PlanError("target path is ambiguous in the current lsblk inventory")
    if not matches:
        raise PlanError("target must match exactly one whole disk in the current lsblk inventory")
    disk = matches[0]
    _device_path({"path": target, "name": disk.get("name")})
    statuses = [item for item in inspect_targets(payload) if item["path"] == target]
    if len(statuses) != 1:
        raise PlanError("target path is ambiguous in the current lsblk inventory")
    status = statuses[0]
    if not status["eligible_for_dry_run"]:
        raise PlanError("target rejected: " + "; ".join(status["reasons"]))

    size = status["size_bytes"]
    boot_bytes = 1 * 1024 ** 3 if firmware == "uefi" else 2 * 1024 ** 2
    if size <= boot_bytes:
        raise PlanError("target is too small for the selected boot layout")
    if firmware == "uefi":
        partitions = [
            {"number": 1, "role": "EFI System Partition", "size_bytes": boot_bytes,
             "filesystem": "FAT32", "mountpoint": "/boot"},
            {"number": 2, "role": "Comatozze system", "size_bytes": size - boot_bytes,
             "filesystem": "Btrfs", "mountpoint": "/", "subvolumes": ["@", "@home", "@log", "@cache"]},
        ]
        boot_mode = "UEFI"
    else:
        partitions = [
            {"number": 1, "role": "BIOS boot partition", "size_bytes": boot_bytes,
             "filesystem": None, "mountpoint": None},
            {"number": 2, "role": "Comatozze system", "size_bytes": size - boot_bytes,
             "filesystem": "Btrfs", "mountpoint": "/", "subvolumes": ["@", "@home", "@log", "@cache"]},
        ]
        boot_mode = "Legacy BIOS"

    return {
        "schema": SCHEMA,
        "inventory_sha256": inventory_fingerprint(payload),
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
    if not isinstance(raw, str):
        raise PlanError("lsblk JSON input must be text")
    try:
        value = json.loads(raw)
    except (json.JSONDecodeError, TypeError) as exc:
        raise PlanError("could not parse lsblk JSON: " + str(exc)) from exc
    if not isinstance(value, dict):
        raise PlanError("lsblk JSON root must be an object")
    return value
