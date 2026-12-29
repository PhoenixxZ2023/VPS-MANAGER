import base64
import hashlib
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import panel


class PanelAuthHardeningTests(unittest.TestCase):
    def test_rejects_unbounded_or_malformed_pbkdf2_parameters(self):
        salt = base64.b64encode(b"s" * 16).decode()
        digest = base64.b64encode(b"h" * 32).decode()
        for iterations in ("1", "99999", "1000001", "999999999999999999999"):
            with self.subTest(iterations=iterations):
                self.assertFalse(panel._verify_password("pw", f"pbkdf2_sha256${iterations}${salt}${digest}"))
        self.assertFalse(panel._verify_password("pw", f"pbkdf2_sha256${panel._PBKDF2_ITERS}$%%%invalid${digest}"))
        self.assertFalse(panel._verify_password("pw", f"pbkdf2_sha256${panel._PBKDF2_ITERS}${salt}${base64.b64encode(b'x').decode()}"))

    def test_accepts_valid_hash_and_rejects_wrong_password(self):
        stored = panel._hash_password("correct horse battery staple")
        self.assertTrue(panel._verify_password("correct horse battery staple", stored))
        self.assertFalse(panel._verify_password("wrong", stored))

    def test_auth_write_is_private_atomic_and_ignores_predictable_symlink(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            target = base / "sentinel"
            target.write_text("untouched", encoding="utf-8")
            predictable = base / ".panel_auth.tmp"
            predictable.symlink_to(target)
            with patch.object(panel, "BASE_DIR", str(base)), patch.object(panel, "AUTH_FILE", str(base / "panel_auth.json")):
                panel._save_auth_file("admin", "new-password-123")
                auth_path = base / "panel_auth.json"
                self.assertEqual(target.read_text(encoding="utf-8"), "untouched")
                self.assertEqual(auth_path.stat().st_mode & 0o777, 0o600)
                self.assertEqual(panel._load_auth_file()[0], "admin")
                self.assertEqual(sorted(p.name for p in base.iterdir()), [".panel_auth.tmp", "panel_auth.json", "sentinel"])

    def test_auth_loader_rejects_symlink_and_oversized_files(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            target = base / "outside.json"
            target.write_text('{"user":"admin","hash":"legacy"}', encoding="utf-8")
            link = base / "panel_auth.json"
            link.symlink_to(target)
            with patch.object(panel, "AUTH_FILE", str(link)):
                self.assertIsNone(panel._load_auth_file())
            link.unlink()
            link.write_text('{"user":"' + ("a" * 5000) + '","hash":"x"}', encoding="utf-8")
            with patch.object(panel, "AUTH_FILE", str(link)):
                self.assertIsNone(panel._load_auth_file())


if __name__ == "__main__":
    unittest.main()
