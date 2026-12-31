import hashlib
import re
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]

def bash(text, *args):
    return subprocess.run(["bash", "-c", text, "test", *args], cwd=ROOT,
                          capture_output=True, text=True)

class LxprotoMenuTest(unittest.TestCase):
    def test_manifest(self):
        for entry in ("menu.sh", "update/menu"):
            menu = (ROOT / entry).read_text()
            for path in ("menu_protocolos.sh", "lxproto/menu.sh"):
                digest = hashlib.sha256((ROOT / "core" / path).read_bytes()).hexdigest()
                self.assertIn(f"\n{digest} {path}\n", menu)

    def test_menu_label_and_dispatch(self):
        r = bash('source core/menu_protocolos.sh; VMT_COLS=100; vmt_protocol_choices')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(re.sub(r"\x1b\[[0-9;]*m", "", r.stdout).count("[27] . LXPROTO PAYLOAD/SSL/BHTTP"), 1)
        r = bash('''
            source core/menu_protocolos.sh
            clear() { :; }; vmt_init() { VMT_COLS=80; VMT_THEME=other; }
            vmt_header() { :; }; vmt_snapshot() { :; }; vmt_connections() { :; }
            vmt_prompt() { :; }; vmt_after_box_input() { :; }
            vmt_run_program() { printf 'called=%s\n' "$1"; }
            menu_instaladores <<<'27'
        ''')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("called=lxproto/menu.sh", r.stdout)

    def test_installer_verifies_release_assets(self):
        menu = (ROOT / "core/lxproto/menu.sh").read_text()
        self.assertIn("PhoenixxZ2023/LXProto", menu)
        self.assertIn("releases/latest", menu)
        self.assertIn('sha256sum --status -c "$asset.sha256"', menu)
        # Não confundir com o CheckUser LXPROTO (backend 18443).
        self.assertNotIn("18443", menu.replace("127.0.0.1:18443", ""))

if __name__ == "__main__":
    unittest.main()
