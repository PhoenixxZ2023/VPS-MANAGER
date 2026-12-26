import ast
import base64
import hashlib
import json
import stat
from pathlib import Path
import subprocess
import tempfile
import types
import unittest

ROOT = Path(__file__).resolve().parents[1]


class PanelPasswordPolicy(unittest.TestCase):
    def test_interactive_cli_accepts_six_after_rejecting_short_and_space(self):
        with tempfile.TemporaryDirectory() as d:
            result = subprocess.run(
                ["bash", "-c", 'source core/webpanel.sh; vps_wp_new_auth "$1" && vps_wp_hash_valid "$1"', "_", f"{d}/auth.json"],
                input="admin\nA1!bc\nA1! bc\nA1!\u00a0bc\nA1!bcD\nA1!bcD\n",
                text=True, capture_output=True, cwd=ROOT, check=True,
            )
            self.assertIn("entre 6 e 256", result.stdout)
            self.assertEqual(result.stdout.count("não pode conter espaços"), 2)
            self.assertNotIn("A1!bcD", Path(d, "auth.json").read_text())

    def test_root_menu_reset_preserves_username_and_unrelated_configuration(self):
        old_auth = {
            "user": "admin",
            "hash": "pbkdf2_sha256$600000$" + base64.b64encode(bytes(16)).decode()
                    + "$" + base64.b64encode(bytes(32)).decode(),
        }
        with tempfile.TemporaryDirectory() as d:
            base = Path(d)
            mod = base / "module.sh"
            mod.write_text((ROOT / "core/webpanel.sh").read_text()
                           .replace("/etc/vps-manager", d)
                           .replace("(( EUID == 0 ))", "true"))
            (base / "webpanel").mkdir()
            https = base / "nginx.conf"
            https.write_text("HTTPS configuration unchanged")
            auth = base / "panel_auth.json"
            auth.write_text(json.dumps(old_auth))
            menu = 'source "$1"; vps_wp_local(){ return 0; }; clear(){ :; }; menu_webpanel_gestion'
            cli = ["bash", "-c", menu, "_", str(mod)]
            cancel = subprocess.run(cli, input="9\nn\n\n0\n", text=True,
                                    capture_output=True, cwd=ROOT, check=True)
            self.assertIn("ALTERAR SENHA DO PAINEL", cancel.stdout)
            self.assertEqual(json.loads(auth.read_text()), old_auth)
            reset = subprocess.run(cli, input="9\ns\nAb1!Cd\nAb1!Cd\n\n0\n", text=True,
                                   capture_output=True, cwd=ROOT, check=True)
            self.assertIn("Senha do Painel Web SSH alterada", reset.stdout)
            saved = json.loads(auth.read_text())
            self.assertEqual(saved["user"], "admin")
            name, count, salt, digest = saved["hash"].split("$")
            self.assertEqual(name, "pbkdf2_sha256")
            expected = hashlib.pbkdf2_hmac("sha256", b"Ab1!Cd", base64.b64decode(salt), int(count))
            self.assertEqual(base64.b64decode(digest), expected)
            self.assertEqual(stat.S_IMODE(auth.stat().st_mode), 0o600)
            self.assertEqual(https.read_text(), "HTTPS configuration unchanged")
            self.assertFalse(list((base / "webpanel").glob(".password.*")))

    def test_web_rotation_applies_same_policy_without_blocking_legacy_login(self):
        tree = ast.parse((ROOT / "update/panel.py").read_text())
        route = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == "change_password")
        route.decorator_list = []
        code = compile(ast.Module(body=[route], type_ignores=[]), "panel.py", "exec")
        for password, accepted in [
            ("Ab2!C", False), ("Ab2!CD", True), ("Ab2! D", False),
            ("Ab2!\u00a0D", False), ("Ab2!\x7fD", False),
            ("x" * 256, True), ("x" * 257, False),
        ]:
            with self.subTest(length=len(password), accepted=accepted):
                saved = []
                form = dict(current="old pass", new=password, confirm=password)
                ns = dict(
                    request=types.SimpleNamespace(form=form), toast=lambda *a: None,
                    get_panel_secret_material=lambda: ("admin", "old pass"),
                    _verify_password=lambda current, stored: current == stored,
                    _save_auth_file=lambda user, p: saved.append((user, p)),
                    audit=lambda *_: None, redirect=lambda x: x, url_for=lambda x: x,
                    session={}, hmac=__import__("hmac"),
                )
                exec(code, ns)
                ns["change_password"]()
                self.assertEqual(saved, [("admin", password)] if accepted else [])
