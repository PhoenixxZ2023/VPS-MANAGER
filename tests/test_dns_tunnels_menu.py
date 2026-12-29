import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

class DnsTunnelsMenuTest(unittest.TestCase):
    def test_shell_syntax(self):
        for path in ("core/dns-tunnels/menu.sh", "core/menu_protocolos.sh"):
            result = subprocess.run(["bash", "-n", str(ROOT / path)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)

    def test_protocol_menu_entry_and_dispatch(self):
        menu = (ROOT / "core/menu_protocolos.sh").read_text()
        self.assertIn("TÚNEIS DNS (VAYDNS / SLIPSTREAM / SOAR)", menu)
        self.assertIn("26) vmt_run_program dns-tunnels/menu.sh", menu)

    def test_upstream_revisions_are_pinned(self):
        script = (ROOT / "core/dns-tunnels/menu.sh").read_text()
        for name in ("VAY_COMMIT", "SLIP_COMMIT", "SOAR_COMMIT"):
            value = next(line.split("=", 1)[1] for line in script.splitlines() if line.startswith(name + "="))
            self.assertRegex(value, r"^[0-9a-f]{40}$")

    def test_soar_is_restricted_to_single_public_ssh_endpoint(self):
        patch = (ROOT / "core/dns-tunnels/patches/soar-ssh-only.patch").read_text()
        script = (ROOT / "core/dns-tunnels/menu.sh").read_text()
        self.assertIn("sshTarget", patch)
        self.assertIn('host != *sshTarget || port != "22"', patch)
        self.assertIn("-allow-ports 22 -ssh-target", script)
        self.assertNotIn("-allow-private", script)

    def test_systemd_credentials_are_runtime_expansions(self):
        script = (ROOT / "core/dns-tunnels/menu.sh").read_text()
        self.assertIn(r"\u005c${CREDENTIALS_DIRECTORY}", script) if False else self.assertIn(r"\${CREDENTIALS_DIRECTORY}", script)

if __name__ == "__main__":
    unittest.main()
