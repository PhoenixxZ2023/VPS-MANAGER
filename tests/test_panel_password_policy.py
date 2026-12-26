import ast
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
