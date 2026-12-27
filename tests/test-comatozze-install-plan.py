#!/usr/bin/env python3
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "lib"))

from comatozze.installer_plan import MINIMUM_BYTES, PlanError, build_plan, inspect_targets


def fixture(**overrides):
    disk = {
        "name": "vda", "path": "/dev/vda", "type": "disk",
        "size": 64 * 1024 ** 3, "model": "Disposable VM disk",
        "tran": "virtio", "rm": False, "ro": False, "mountpoints": [None],
        "children": [{"name": "vda1", "path": "/dev/vda1", "type": "part",
                      "size": 512 * 1024 ** 2, "mountpoints": [None]}],
    }
    disk.update(overrides)
    return {"blockdevices": [disk]}


class InstallerPlanTests(unittest.TestCase):
    def test_eligible_disk_gets_uefi_plan(self):
        plan = build_plan(fixture(), "/dev/vda")
        self.assertEqual(plan["schema"], "comatozze.install-plan.v1")
        self.assertEqual(plan["boot_mode"], "UEFI")
        self.assertEqual(plan["partitions"][0]["filesystem"], "FAT32")
        self.assertEqual(plan["partitions"][1]["filesystem"], "Btrfs")
        self.assertFalse(plan["safety"]["destructive_operations_performed"])

    def test_bios_plan_is_supported(self):
        plan = build_plan(fixture(), "/dev/vda", "bios")
        self.assertEqual(plan["boot_mode"], "Legacy BIOS")
        self.assertEqual(plan["partitions"][0]["role"], "BIOS boot partition")

    def test_mounted_child_is_rejected(self):
        payload = fixture()
        payload["blockdevices"][0]["children"][0]["mountpoints"] = ["/"]
        with self.assertRaisesRegex(PlanError, "mounted"):
            build_plan(payload, "/dev/vda")

    def test_removable_disk_is_rejected(self):
        with self.assertRaisesRegex(PlanError, "removable"):
            build_plan(fixture(rm=True), "/dev/vda")

    def test_read_only_disk_is_rejected(self):
        with self.assertRaisesRegex(PlanError, "read-only"):
            build_plan(fixture(ro=True), "/dev/vda")

    def test_string_boolean_flags_are_normalized(self):
        for field in ("rm", "ro"):
            with self.subTest(field=field):
                with self.assertRaises(PlanError):
                    build_plan(fixture(**{field: "true"}), "/dev/vda")

    def test_noncanonical_device_path_is_rejected(self):
        with self.assertRaisesRegex(PlanError, "canonical"):
            build_plan(fixture(path="/dev/../sda"), "/dev/../sda")

    def test_small_disk_is_rejected(self):
        with self.assertRaisesRegex(PlanError, "20 GiB"):
            build_plan(fixture(size=MINIMUM_BYTES - 1), "/dev/vda")

    def test_partition_is_not_accepted_as_target(self):
        with self.assertRaisesRegex(PlanError, "whole disk"):
            build_plan(fixture(), "/dev/vda1")

    def test_unknown_firmware_is_rejected(self):
        with self.assertRaisesRegex(PlanError, "firmware"):
            build_plan(fixture(), "/dev/vda", "unknown")

    def test_multiple_matching_devices_are_rejected(self):
        payload = fixture()
        payload["blockdevices"].append(dict(payload["blockdevices"][0]))
        with self.assertRaisesRegex(PlanError, "exactly one"):
            build_plan(payload, "/dev/vda")


if __name__ == "__main__":
    unittest.main()
