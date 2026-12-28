#!/usr/bin/env python3
"""Static safety tests for the installer engine; no block-device commands run."""
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("installer_engine", ROOT / "lib/comatozze/installer_engine.py")
engine = importlib.util.module_from_spec(spec)
spec.loader.exec_module(engine)

class InstallerEngineSafetyTests(unittest.TestCase):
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

if __name__ == "__main__":
    unittest.main()
