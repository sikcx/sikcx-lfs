#!/usr/bin/env python3
"""Verify disposable Comatozze VM-lab fixtures without touching host devices."""
import hashlib
import json
import pathlib
import subprocess
import sys

EXPECTED = {"uefi-empty", "uefi-existing-partitions", "bios-empty", "interrupted-install", "recovery-target"}

def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key}")
        result[key] = value
    return result

def fail(message):
    raise SystemExit(f"ERROR: {message}")

def main():
    if len(sys.argv) != 2:
        fail("usage: verify-comatozze-vm-lab.py MANIFEST.json")
    manifest_path = pathlib.Path(sys.argv[1])
    if manifest_path.is_symlink() or not manifest_path.is_file():
        fail("manifest must be a non-symlink regular file")
    root = manifest_path.parent.resolve(strict=True)
    try:
        data = json.loads(manifest_path.read_text(encoding="utf-8"), object_pairs_hook=unique_object)
    except Exception as exc:
        fail(f"invalid manifest JSON: {exc}")
    if not isinstance(data, dict) or data.get("schema") != "comatozze-vm-lab/v1":
        fail("unsupported manifest root or schema")
    if data.get("host_block_devices_touched") is not False or data.get("vm_started") is not False:
        fail("manifest safety flags must both be false")
    if not isinstance(data.get("requested_size"), str):
        fail("requested_size must be a string")
    scenarios = data.get("scenarios")
    if not isinstance(scenarios, list) or len(scenarios) != len(EXPECTED):
        fail("manifest must contain exactly five scenario entries")
    seen = set()
    for entry in scenarios:
        if not isinstance(entry, dict):
            fail("invalid scenario entry")
        name = entry.get("scenario")
        if name not in EXPECTED or name in seen:
            fail("unknown or duplicate scenario")
        seen.add(name)
        image_name = f"{name}.qcow2"
        if entry.get("image") != image_name:
            fail(f"unexpected image filename for {name}")
        image, info_path = root / image_name, root / f"{name}.info.json"
        for path in (image, info_path):
            if path.is_symlink() or not path.is_file():
                fail(f"missing, non-regular, or symlinked fixture: {path.name}")
            try:
                path.resolve(strict=True).relative_to(root)
            except (OSError, ValueError):
                fail(f"fixture escapes manifest directory: {path.name}")
        digest = hashlib.sha256(info_path.read_bytes()).hexdigest()
        if entry.get("info_sha256") != digest:
            fail(f"metadata digest mismatch: {info_path.name}")
        try:
            recorded = json.loads(info_path.read_text(encoding="utf-8"), object_pairs_hook=unique_object)
        except Exception as exc:
            fail(f"invalid recorded QEMU metadata for {name}: {exc}")
        if recorded.get("format") != "qcow2" or entry.get("format") != "qcow2":
            fail(f"unexpected image format for {name}")
        size = recorded.get("virtual-size")
        if type(size) is not int or entry.get("virtual_size") != size:
            fail(f"virtual size mismatch for {name}")
        try:
            actual = subprocess.run(["qemu-img", "info", "--output=json", str(image)], check=True, capture_output=True, text=True)
            actual_info = json.loads(actual.stdout)
            if actual_info.get("format") != "qcow2" or actual_info.get("virtual-size") != size:
                fail(f"QEMU metadata mismatch for {name}")
            subprocess.run(["qemu-img", "check", "-q", str(image)], check=True, capture_output=True, text=True)
        except FileNotFoundError:
            fail("qemu-img is required")
        except subprocess.CalledProcessError:
            fail(f"qemu-img integrity check failed for {name}")
        print(f"Verified fixture: {image_name}")
    if seen != EXPECTED:
        fail("scenario set is incomplete")
    print("Comatozze VM-lab manifest and all five fixtures verified.")

if __name__ == "__main__":
    main()
