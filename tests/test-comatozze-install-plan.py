#!/usr/bin/env python3
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "lib"))

from comatozze.installer_plan import (MINIMUM_BYTES, PlanError, build_plan,
                                      inspect_targets, review_phrase, verify_review)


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

    def test_review_requires_exact_typed_target_phrase(self):
        payload = fixture()
        plan = build_plan(payload, "/dev/vda")
        receipt = verify_review(plan, payload, review_phrase(plan))
        self.assertTrue(receipt["review_phrase_matched"])
        self.assertFalse(receipt["destructive_operations_authorized"])
        with self.assertRaisesRegex(PlanError, "does not match"):
            verify_review(plan, payload, "REVIEW /dev/sdb")

    def test_review_rejects_stale_inventory_after_mount_change(self):
        payload = fixture()
        plan = build_plan(payload, "/dev/vda")
        changed = fixture()
        changed["blockdevices"][0]["children"][0]["mountpoints"] = ["/mnt/changed"]
        with self.assertRaisesRegex(PlanError, "inventory changed"):
            verify_review(plan, changed, review_phrase(plan))

    def test_review_rejects_target_that_becomes_ineligible(self):
        payload = fixture()
        plan = build_plan(payload, "/dev/vda")
        changed = fixture(ro=True)
        with self.assertRaisesRegex(PlanError, "inventory changed"):
            verify_review(plan, changed, review_phrase(plan))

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

    def test_swap_formatted_child_is_rejected(self):
        payload = fixture()
        payload["blockdevices"][0]["children"][0]["fstype"] = "swap"
        with self.assertRaisesRegex(PlanError, "swap-formatted"):
            build_plan(payload, "/dev/vda")

    def test_swap_filesystem_detection_is_case_insensitive(self):
        payload = fixture()
        payload["blockdevices"][0]["children"][0]["fstype"] = "SWAP"
        entry = inspect_targets(payload)[0]
        self.assertFalse(entry["eligible_for_dry_run"])
        self.assertEqual(entry["swap_paths"], ["/dev/vda1"])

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
        with self.assertRaisesRegex(PlanError, "ambiguous"):
            build_plan(payload, "/dev/vda")

    def test_non_object_inventory_rejected(self):
        with self.assertRaisesRegex(PlanError, "root must be an object"):
            inspect_targets([])

    def test_malformed_top_level_device_rejected(self):
        with self.assertRaisesRegex(PlanError, "malformed device"):
            inspect_targets({"blockdevices": [None]})

    def test_malformed_children_rejected(self):
        with self.assertRaisesRegex(PlanError, "children must be a list"):
            inspect_targets(fixture(children="not-a-list"))

    def test_malformed_child_entry_rejected(self):
        with self.assertRaisesRegex(PlanError, "malformed child"):
            inspect_targets(fixture(children=[None]))

    def test_invalid_mountpoints_rejected(self):
        with self.assertRaisesRegex(PlanError, "mountpoints must"):
            inspect_targets(fixture(mountpoints={"bad": "shape"}))

    def test_whitespace_mountpoint_is_ignored(self):
        payload = fixture(mountpoints=["  "])
        self.assertTrue(inspect_targets(payload)[0]["eligible_for_dry_run"])

    def test_false_string_flags_are_not_true(self):
        for value in ("false", "no", "off", "0"):
            self.assertTrue(build_plan(fixture(rm=value, ro=value), "/dev/vda"))

    def test_unknown_device_flags_fail_closed(self):
        for field in ("rm", "ro"):
            with self.subTest(field=field):
                entry = inspect_targets(fixture(**{field: "maybe"}))[0]
                self.assertFalse(entry["eligible_for_dry_run"])
                self.assertTrue(any("missing or malformed" in reason
                                    for reason in entry["reasons"]))

    def test_out_of_range_integer_device_flags_fail_closed(self):
        for field in ("rm", "ro"):
            with self.subTest(field=field):
                with self.assertRaisesRegex(PlanError, "malformed"):
                    build_plan(fixture(**{field: 2}), "/dev/vda")

    def test_boolean_size_is_invalid(self):
        self.assertFalse(inspect_targets(fixture(size=True))[0]["eligible_for_dry_run"])

    def test_negative_size_is_invalid(self):
        self.assertFalse(inspect_targets(fixture(size=-1))[0]["eligible_for_dry_run"])

    def test_float_size_is_invalid(self):
        self.assertFalse(inspect_targets(fixture(size=64.5))[0]["eligible_for_dry_run"])

    def test_invalid_target_argument_rejected(self):
        with self.assertRaisesRegex(PlanError, "canonical"):
            build_plan(fixture(), "/dev/../vda")

    def test_mismatched_path_and_name_rejected(self):
        with self.assertRaisesRegex(PlanError, "exactly one"):
            build_plan(fixture(path="/dev/sda"), "/dev/sda")

    def test_duplicate_disk_paths_invalidate_every_matching_entry(self):
        payload = fixture()
        payload["blockdevices"].append(dict(payload["blockdevices"][0]))
        entries = inspect_targets(payload)
        self.assertEqual(len(entries), 2)
        self.assertTrue(all(not entry["eligible_for_dry_run"] for entry in entries))
        self.assertTrue(all("duplicate device path" in entry["reasons"][0]
                            or "duplicate device path" in entry["reasons"]
                            for entry in entries))

    def test_duplicate_path_inventory_rejected(self):
        payload = fixture()
        payload["blockdevices"].append(dict(payload["blockdevices"][0]))
        with self.assertRaisesRegex(PlanError, "ambiguous"):
            build_plan(payload, "/dev/vda")

    def test_case_insensitive_firmware(self):
        self.assertEqual(build_plan(fixture(), "/dev/vda", "UEFI")["boot_mode"], "UEFI")

    def test_invalid_json_input_type_rejected(self):
        from comatozze.installer_plan import load_lsblk_json
        with self.assertRaisesRegex(PlanError, "input must be text"):
            load_lsblk_json(None)


if __name__ == "__main__":
    unittest.main()
