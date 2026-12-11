"""Guard the HCR 2.0 download source in both VPS Manager entry points."""
from pathlib import Path
import hashlib
import re
import tempfile
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class HcrDownload(unittest.TestCase):
    def test_install_and_update_resolve_both_downloads_to_our_repo(self):
        expected = "https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core"
        for path in ("menu.sh", "update/menu"):
            with self.subTest(path=path):
                source = ROOT / "core/menu_hcr.sh"
                module_hash = hashlib.sha256(source.read_bytes()).hexdigest()
                self.assertIn(f"{module_hash} menu_hcr.sh", (ROOT / path).read_text().splitlines())
                lines = source.read_text().splitlines()
                assignments = [line for line in lines if line.startswith(
                    ("HCR2_BASE=", "HCR2_INSTALLER_URL=", "HCR2_BIN_URL="))]
                self.assertEqual(len(assignments), 3)
                script = '\n'.join(assignments) + '\nprintf "%s\\n" "$HCR2_INSTALLER_URL" "$HCR2_BIN_URL"'
                self.assertEqual(subprocess.check_output(["bash", "-c", script], text=True).splitlines(),
                                 [f"{expected}/hcrv2", f"{expected}/hcr-server-v2"])


    def test_local_bootstrap_loads_modularized_menus_without_system_changes(self):
        module_names = ("menu_bhttp.sh", "menu_fail2ban.sh", "menu_torrents.sh", "menu_hcr.sh")
        for path in ("menu.sh", "update/menu"):
            with self.subTest(path=path), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                entry = (ROOT / path).read_text()
                rows = dict((name, digest) for digest, name in re.findall(
                    r"^([a-f0-9]{64}) (\S+)$", entry, re.M))
                for name in module_names:
                    self.assertEqual(rows[name], hashlib.sha256((ROOT / "core" / name).read_bytes()).hexdigest())
                    self.assertEqual(entry.count(" " + name + "\n"), 1)
                self.assertNotIn("core/mod/", entry)
                bootstrap = entry.split("if [[ ${1:-} == --preparar-modulos ]]; then", 1)[0]
                bootstrap = bootstrap.replace("/etc/vps-manager/core/menus", str(root / "cache"))
                script = root / "bootstrap.sh"
                script.write_text(bootstrap)
                code = """
set -e
source "$1"
carregar_modulos "$2"
declare -F menu_bhttp menu_bhttp_v2 menu_fail2ban menu_torrents menu_hcr menu_hcr_v2 >/dev/null
declare -A T=() TP=()
clear(){ :; }
systemctl(){ return 1; }
command(){ if [[ $* == '-v iptables' ]]; then return 1; fi; builtin command "$@"; }
set +e
menu_bhttp <<< 0
menu_fail2ban <<< 0
menu_torrents <<< 0
menu_hcr <<< 0
"""
                result = subprocess.run(["bash", "-c", code, "_", str(script), str(ROOT)],
                                        capture_output=True, text=True, timeout=5, check=True)
                for label in ("INSTALAR BHTTP PROXY", "FAIL2BAN", "BLOQUEO DE TORRENTS", "INSTALAR HCR NATIVO"):
                    self.assertIn(label, result.stdout)
                self.assertEqual(len(list((root / "cache").iterdir())), len(rows))
        self.assertFalse((ROOT / "core/mod").exists())
