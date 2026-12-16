import datetime as dt
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
MENU = ROOT / "core/menu_lumex_checkuser.sh"

class CheckUserTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)

    def script(self, function):
        return subprocess.check_output(["bash", "-c", 'source "$1"; "$2"', "_", str(MENU), function], text=True)

    def test_dispatch_and_pins(self):
        for file in ("menu.sh", "update/menu"):
            text = (ROOT / file).read_text()
            self.assertIn("10) vps_lumex_checkuser_menu ;;", text)
            for p in (MENU, ROOT / "core/menu_theme.sh"):
                self.assertIn(f"{hashlib.sha256(p.read_bytes()).hexdigest()} {p.name}", text.splitlines())

    @unittest.skipUnless(shutil.which("cc") and 1000 <= os.getuid() < 65534, "static compiler and unprivileged UID")
    def test_launcher_accepts_only_exact_operation_under_clean_environment(self):
        exe = self.base / "shell"
        c = self.base / "shell.c"
        c.write_text(self.script("vps_lxcu_c").replace("/usr/local/libexec/vps-lumex-checkuser", str(self.base)))
        (self.base / "reader.py").write_text('import json, os; print(json.dumps([os.getuid(), os.environ.get("SSH_ORIGINAL_COMMAND")]))')
        subprocess.run(["cc", "-static", "-Wall", "-Wextra", "-Werror", "-o", str(exe), str(c)], check=True)
        cmd = str(self.base / "read-v1")
        run = subprocess.run([exe, "-c", cmd],
                             env={**os.environ, "SSH_ORIGINAL_COMMAND": "untrusted"},
                             capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(run.stdout), [os.getuid(), None])
        for args in [[], ["-c", "whoami"], ["-c", cmd + " extra"], ["-c", cmd, "extra"], ["-l"]]:
            run = subprocess.run([exe, *args], capture_output=True)
            self.assertEqual(run.returncode, 126, args)
            self.assertEqual(run.stdout, b"")

    def load_reader(self):
        p = self.base / "reader.py"
        p.write_text(self.script("vps_lxcu_python"))
        spec = importlib.util.spec_from_file_location("lxcu_reader", p)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        module.STATE = str(self.base)
        return module

    def test_own_expiry_and_limits_no_password_or_cross_account_lookup(self):
        reader = self.load_reader()
        marker = self.base / "limite_cliente01"
        marker.write_text("2\n")
        marker.chmod(0o600)
        (self.base / "limite_outro").write_text("400\n")
        with patch.object(reader.pwd, "getpwuid", return_value=SimpleNamespace(pw_name="cliente01")), \
             patch.object(reader.os, "fstat", return_value=SimpleNamespace(st_mode=0o100600, st_uid=0)), \
             patch.object(reader.subprocess, "run") as chage:
            chage.return_value.stdout = "Account expires : Dec 30, 2026\n"
            self.assertEqual(reader.payload(1010, dt.date(2026, 12, 16)), {
                "schema": 1, "status": "ok", "username": "cliente01",
                "expiration_date": "2026-12-30", "expiration_days": 14, "expired": False, "limit_connections": 2})
            self.assertEqual(chage.call_args.args[0], ["/usr/bin/chage", "-l", "--", "cliente01"])
            chage.return_value.stdout = "Account expires : never\n"
            self.assertIsNone(reader.payload(1010, dt.date(2026, 12, 16))["expiration_date"])
            marker.write_text("x")
            with self.assertRaises(ValueError):
                reader.payload(1010, dt.date(2026, 12, 16))
        marker.unlink()
        marker.symlink_to(self.base / "limite_outro")
        with patch.object(reader.pwd, "getpwuid", return_value=SimpleNamespace(pw_name="cliente01")):
            with self.assertRaises(OSError):
                reader.payload(1010, dt.date(2026, 12, 16))
