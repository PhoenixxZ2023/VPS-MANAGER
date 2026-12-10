"""Guard the HCR 2.0 download source in both VPS Manager entry points."""
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class HcrDownload(unittest.TestCase):
    def test_install_and_update_resolve_both_downloads_to_our_repo(self):
        expected = "https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core"
        for path in ("menu.sh", "update/menu"):
            with self.subTest(path=path):
                lines = (ROOT / path).read_text().splitlines()
                assignments = [line for line in lines if line.startswith(
                    ("HCR2_BASE=", "HCR2_INSTALLER_URL=", "HCR2_BIN_URL="))]
                self.assertEqual(len(assignments), 3)
                script = '\n'.join(assignments) + '\nprintf "%s\\n" "$HCR2_INSTALLER_URL" "$HCR2_BIN_URL"'
                self.assertEqual(subprocess.check_output(["bash", "-c", script], text=True).splitlines(),
                                 [f"{expected}/hcrv2", f"{expected}/hcr-server-v2"])
