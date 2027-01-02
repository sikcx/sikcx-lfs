#!/usr/bin/env python3
"""Static safety tests for the installer engine; no block-device commands run."""
import importlib.util
import unittest
import tempfile
from unittest import mock
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("installer_engine", ROOT / "lib/comatozze/installer_engine.py")
engine = importlib.util.module_from_spec(spec)
spec.loader.exec_module(engine)

class InstallerEngineSafetyTests(unittest.TestCase):
    def test_multilib_is_enabled_from_arch_default_config(self):
        with tempfile.TemporaryDirectory() as temporary:
            config = Path(temporary) / "pacman.conf"
            config.write_text("[options]\nColor = 1\n\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n")
            self.assertTrue(engine.enable_multilib(config))
            result = config.read_text()
            self.assertIn("[multilib]\nInclude = /etc/pacman.d/mirrorlist", result)
            self.assertNotIn("#[multilib]", result)
            self.assertFalse(engine.enable_multilib(config))

    def test_multilib_section_is_added_when_missing(self):
        with tempfile.TemporaryDirectory() as temporary:
            config = Path(temporary) / "pacman.conf"
            config.write_text("[options]\n")
            engine.enable_multilib(config)
            self.assertIn("[multilib]\nInclude = /etc/pacman.d/mirrorlist", config.read_text())

    def test_multilib_replacement_preserves_config_permissions(self):
        with tempfile.TemporaryDirectory() as temporary:
            config = Path(temporary) / "pacman.conf"
            config.write_text("[options]\\n")
            config.chmod(0o640)
            engine.enable_multilib(config)
            self.assertEqual(config.stat().st_mode & 0o777, 0o640)
            self.assertFalse(list(Path(temporary).glob(".pacman.conf.comatozze-*")))

    def test_secure_boot_state_must_be_present_and_readable(self):
        with tempfile.TemporaryDirectory() as temporary:
            with self.assertRaisesRegex(engine.InstallError, "Cannot uniquely verify"):
                engine.check_secure_boot(temporary)

    def test_secure_boot_enabled_is_rejected(self):
        with tempfile.TemporaryDirectory() as temporary:
            variable = Path(temporary) / "SecureBoot-test"
            variable.write_bytes(bytes([7, 0, 0, 0, 1]))
            with self.assertRaisesRegex(engine.InstallError, "Secure Boot is enabled"):
                engine.check_secure_boot(temporary)

    def test_secure_boot_disabled_is_accepted(self):
        with tempfile.TemporaryDirectory() as temporary:
            variable = Path(temporary) / "SecureBoot-test"
            variable.write_bytes(bytes([7, 0, 0, 0, 0]))
            self.assertFalse(engine.check_secure_boot(temporary))

    def test_cleanup_does_not_unmount_a_preexisting_mount(self):
        with mock.patch.object(engine, "_INSTALLER_MOUNTED", False), \
             mock.patch.object(engine.subprocess, "run") as run_command:
            engine.cleanup_installer_mounts()
        run_command.assert_not_called()

    def test_cleanup_unmounts_only_an_installer_owned_mount(self):
        responses = [
            mock.Mock(returncode=0, stdout="", stderr=""),
            mock.Mock(returncode=0, stdout="", stderr=""),
            mock.Mock(returncode=1, stdout="", stderr=""),
        ]
        with mock.patch.object(engine, "_INSTALLER_MOUNTED", True):
            with mock.patch.object(engine.shutil, "which", return_value="/usr/bin/tool"):
                with mock.patch.object(engine.subprocess, "run", side_effect=responses) as run_command:
                    engine.cleanup_installer_mounts()
        self.assertEqual(run_command.call_args_list[1].args[0], ["umount", "-R", "/mnt"])
        self.assertEqual(run_command.call_count, 3)

    def test_cleanup_reports_failed_unmount_and_keeps_ownership_flag(self):
        responses = [
            mock.Mock(returncode=0, stdout="", stderr=""),
            mock.Mock(returncode=32, stdout="", stderr="busy"),
        ]
        with mock.patch.object(engine, "_INSTALLER_MOUNTED", True):
            with mock.patch.object(engine.shutil, "which", return_value="/usr/bin/tool"):
                with mock.patch.object(engine.subprocess, "run", side_effect=responses):
                    with self.assertRaisesRegex(engine.InstallError, "Failed to unmount"):
                        engine.cleanup_installer_mounts()
            self.assertTrue(engine._INSTALLER_MOUNTED)

    def test_cleanup_fails_closed_when_findmnt_cannot_verify_state(self):
        with mock.patch.object(engine, "_INSTALLER_MOUNTED", True):
            with mock.patch.object(engine.shutil, "which", return_value="/usr/bin/tool"):
                with mock.patch.object(engine.subprocess, "run", return_value=mock.Mock(returncode=2)):
                    with self.assertRaisesRegex(engine.InstallError, "Could not determine"):
                        engine.cleanup_installer_mounts()
            self.assertTrue(engine._INSTALLER_MOUNTED)

    def test_cleanup_confirms_mount_is_gone_before_clearing_ownership(self):
        responses = [
            mock.Mock(returncode=0, stdout="", stderr=""),
            mock.Mock(returncode=0, stdout="", stderr=""),
            mock.Mock(returncode=1, stdout="", stderr=""),
        ]
        with mock.patch.object(engine, "_INSTALLER_MOUNTED", True):
            with mock.patch.object(engine.shutil, "which", return_value="/usr/bin/tool"):
                with mock.patch.object(engine.subprocess, "run", side_effect=responses) as run_command:
                    engine.cleanup_installer_mounts()
        self.assertEqual(run_command.call_args_list[1].args[0], ["umount", "-R", "/mnt"])
        self.assertEqual(run_command.call_count, 3)

    def test_holder_detection_uses_kernel_sysfs(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            holders = root / "8:16" / "holders"
            holders.mkdir(parents=True)
            self.assertFalse(engine._device_has_holders({"maj:min": "8:16"}, root))
            (holders / "dm-0").touch()
            self.assertTrue(engine._device_has_holders({"maj:min": "8:16"}, root))

    def test_missing_kernel_device_identity_fails_closed(self):
        with self.assertRaisesRegex(engine.InstallError, "identity is missing"):
            engine._device_has_holders({})

    def test_target_with_active_device_holder_is_rejected(self):
        payload = {"blockdevices": [{
            "name": "sdb", "path": "/dev/sdb", "size": 30 * 1024**3,
            "type": "disk", "serial": "SAFE-TEST-DISK", "rm": False, "ro": False,
            "maj:min": "8:16", "children": []
        }]}
        with mock.patch.object(engine, "inventory", return_value=payload), \
             mock.patch.object(engine, "_device_has_holders", return_value=True), \
             mock.patch.object(engine.shutil, "which", return_value=None):
            with self.assertRaisesRegex(engine.InstallError, "backing another active device"):
                engine.validate_target("/dev/sdb", "serial", "SAFE-TEST-DISK")

    def test_target_accepts_unique_wwn_when_serial_is_missing(self):
        payload = {"blockdevices": [{
            "name": "nvme0n1", "path": "/dev/nvme0n1", "size": 40 * 1024**3,
            "type": "disk", "serial": "", "wwn": "eui.0011223344556677",
            "rm": False, "ro": False, "maj:min": "259:0", "children": []
        }]}
        with mock.patch.object(engine, "inventory", return_value=payload), \
             mock.patch.object(engine, "_device_has_holders", return_value=False), \
             mock.patch.object(engine.shutil, "which", return_value=None):
            disk = engine.validate_target("/dev/nvme0n1", "wwn", "eui.0011223344556677")
        self.assertEqual(disk["path"], "/dev/nvme0n1")

    def test_duplicate_wwn_is_rejected(self):
        first = {
            "name": "sda", "path": "/dev/sda", "size": 30 * 1024**3,
            "type": "disk", "serial": "", "wwn": "duplicate",
            "rm": False, "ro": False, "maj:min": "8:0", "children": []
        }
        second = dict(first, name="sdb", path="/dev/sdb", **{"maj:min": "8:16"})
        with mock.patch.object(engine, "inventory", return_value={"blockdevices": [first, second]}):
            with self.assertRaisesRegex(engine.InstallError, "missing or duplicated"):
                engine.validate_target("/dev/sda", "wwn", "duplicate")

    def test_block_device_node_identity_matches_lsblk_major_minor(self):
        node = type("StatResult", (), {"st_mode": engine.stat.S_IFBLK, "st_rdev": engine.os.makedev(259, 0)})()
        with mock.patch.object(engine.os, "stat", return_value=node):
            self.assertEqual(engine.verify_block_device_node("/dev/nvme0n1", "259:0"), "259:0")

    def test_block_device_node_rejects_regular_file(self):
        node = type("StatResult", (), {"st_mode": engine.stat.S_IFREG, "st_rdev": 0})()
        with mock.patch.object(engine.os, "stat", return_value=node):
            with self.assertRaisesRegex(engine.InstallError, "not a block-device node"):
                engine.verify_block_device_node("/tmp/disk", "259:0")

    def test_block_device_node_rejects_reassigned_device_path(self):
        node = type("StatResult", (), {"st_mode": engine.stat.S_IFBLK, "st_rdev": engine.os.makedev(259, 1)})()
        with mock.patch.object(engine.os, "stat", return_value=node):
            with self.assertRaisesRegex(engine.InstallError, "identity changed"):
                engine.verify_block_device_node("/dev/nvme0n1", "259:0")

    def test_block_device_node_fails_closed_when_missing(self):
        with mock.patch.object(engine.os, "stat", side_effect=FileNotFoundError):
            with self.assertRaisesRegex(engine.InstallError, "disappeared"):
                engine.verify_block_device_node("/dev/nvme0n1", "259:0")

    def test_partition_node_must_belong_to_selected_disk(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            device = root / "devices" / "block" / "vda" / "vda1"
            device.mkdir(parents=True)
            (device / "partition").write_text("1")
            (device.parent / "dev").write_text("8:0")
            (root / "8:1").symlink_to(device)
            node = type("StatResult", (), {
                "st_mode": engine.stat.S_IFBLK,
                "st_rdev": engine.os.makedev(8, 1)
            })()
            with mock.patch.object(engine.os, "stat", return_value=node):
                self.assertEqual(
                    engine.verify_partition_device_node("/dev/vda1", "8:0", 1, root),
                    "8:1"
                )

    def test_partition_node_rejects_partition_from_another_disk(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            device = root / "devices" / "block" / "vdb" / "vdb1"
            device.mkdir(parents=True)
            (device / "partition").write_text("1")
            (device.parent / "dev").write_text("8:16")
            (root / "8:17").symlink_to(device)
            node = type("StatResult", (), {
                "st_mode": engine.stat.S_IFBLK,
                "st_rdev": engine.os.makedev(8, 17)
            })()
            with mock.patch.object(engine.os, "stat", return_value=node):
                with self.assertRaisesRegex(engine.InstallError, "no longer belongs to the selected disk"):
                    engine.verify_partition_device_node("/dev/vdb1", "8:0", 1, root)

    def test_partition_node_rejects_wrong_partition_number(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            device = root / "devices" / "block" / "vda" / "vda2"
            device.mkdir(parents=True)
            (device / "partition").write_text("2")
            (device.parent / "dev").write_text("8:0")
            (root / "8:2").symlink_to(device)
            node = type("StatResult", (), {
                "st_mode": engine.stat.S_IFBLK,
                "st_rdev": engine.os.makedev(8, 2)
            })()
            with mock.patch.object(engine.os, "stat", return_value=node):
                with self.assertRaisesRegex(engine.InstallError, "partition number changed"):
                    engine.verify_partition_device_node("/dev/vda2", "8:0", 1, root)

    def test_username_validation(self):
        c = {"username":"valid_user","hostname":"comatozze","password":"long-password-123","timezone":"UTC"}
        self.assertEqual(engine.validate_config(c)[0], "valid_user")
        for bad in ("Root", "bad user", "-bad", "a"*32):
            c["username"] = bad
            with self.assertRaises(engine.InstallError):
                engine.validate_config(c)

    def test_hostname_validation(self):
        c = {"username":"user","hostname":"bad hostname","password":"long-password-123","timezone":"UTC"}
        with self.assertRaises(engine.InstallError):
            engine.validate_config(c)

    def test_short_password_rejected(self):
        c = {"username":"user","hostname":"pc","password":"short","timezone":"UTC"}
        with self.assertRaises(engine.InstallError):
            engine.validate_config(c)

    def test_timezone_path_traversal_rejected(self):
        c = {"username":"user","hostname":"pc","password":"long-password-123","timezone":"../../etc/shadow"}
        with self.assertRaises(engine.InstallError):
            engine.validate_config(c)

    def test_main_preserves_install_and_cleanup_errors_and_removes_config(self):
        with tempfile.TemporaryDirectory() as temporary:
            config = Path(temporary) / "installer.json"
            config.write_text('{"username":"test"}')
            argv = ["installer_engine.py", "--config", str(config)]
            with mock.patch.object(engine.sys, "argv", argv), \
                 mock.patch.object(engine, "install", side_effect=engine.InstallError("disk operation failed")), \
                 mock.patch.object(engine, "cleanup_installer_mounts", side_effect=engine.InstallError("mount busy")), \
                 mock.patch.object(engine.sys, "stderr") as stderr:
                with self.assertRaises(SystemExit) as raised:
                    engine.main()
            self.assertEqual(raised.exception.code, 1)
            self.assertFalse(config.exists())
            output = "".join(call.args[0] for call in stderr.write.call_args_list)
            self.assertIn("INSTALLATION FAILED: disk operation failed", output)
            self.assertIn("INSTALLER CLEANUP FAILED: mount busy", output)

    def test_main_removes_config_when_json_is_invalid(self):
        with tempfile.TemporaryDirectory() as temporary:
            config = Path(temporary) / "installer.json"
            config.write_text("{invalid")
            argv = ["installer_engine.py", "--config", str(config)]
            with mock.patch.object(engine.sys, "argv", argv), \
                 mock.patch.object(engine, "cleanup_installer_mounts"), \
                 mock.patch.object(engine.sys, "stderr"):
                with self.assertRaises(SystemExit):
                    engine.main()
            self.assertFalse(config.exists())

if __name__ == "__main__":
    unittest.main()
