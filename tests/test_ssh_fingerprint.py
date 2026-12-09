"""Exercise configured backends with public-key responses and fake systemd."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Fingerprints(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.d = Path(d.name)
        self.proc = self.d / "123"
        self.proc.mkdir()
        original = (ROOT / "core/menu_ssh_fingerprint.sh").read_text()
        (self.d / "fp.sh").write_text(original.replace("/proc/", f"{self.d}/"))
        (self.d / "systemctl").write_text("""#!/bin/bash
case $1 in
    is-active) [[ $* == *"$ACTIVE_UNIT" ]];;
    show) echo 123;;
esac
""")
        (self.d / "ssh-keyscan").write_text("""#!/bin/bash
echo "$*" >>"$SCAN_LOG"
printf 'localhost '
cut -d ' ' -f1,2 "$PUBLIC_KEY"
""")
        for executable in ("systemctl", "ssh-keyscan"):
            (self.d / executable).chmod(0o755)
        self.pub = self.d / "key.pub"
        subprocess.run(["ssh-keygen", "-q", "-N", "", "-t", "ed25519", "-f", str(self.pub.with_suffix(""))], check=True)
        self.expected = subprocess.check_output(["ssh-keygen", "-E", "sha256", "-lf", self.pub], text=True).split()[1]
        self.scan_log = self.d / "scans"

    def menu(self, mode, unit, argv, modo="principal"):
        (self.proc / "cmdline").write_bytes(("\0".join(argv) + "\0").encode())
        env = dict(os.environ, PATH=f"{self.d}:{os.environ['PATH']}", ACTIVE_UNIT=unit,
                   SCAN_LOG=str(self.scan_log), PUBLIC_KEY=str(self.pub))
        return subprocess.check_output(["bash", "-c", 'source "$1"; vps_ssh_fingerprint_menu "$2" "$3"', "_",
                                        self.d / "fp.sh", mode, modo], env=env, text=True)

    def test_hcr_uses_active_ssh_port_and_full_fingerprint(self):
        out = self.menu("HCR", "hcr-server.service", ["/bin/hcr", "--target", "127.0.0.1:2222"])
        self.assertIn("HCR 2.0", out)
        self.assertIn(self.expected, out)
        self.assertIn("-p 2222", self.scan_log.read_text())

    def test_bhttp_uses_the_live_backend_port(self):
        out = self.menu("BHTTP", "superflash-bhttp.service",
                        ["/bin/bhttp", "--backend-host", "127.0.0.1", "--backend-port", "2201"])
        self.assertIn("SUPERFLASH BHTTP", out)
        self.assertIn(self.expected, out)
        self.assertIn("-p 2201", self.scan_log.read_text())

    def test_ecdsa_recommendation_and_separate_alternatives(self):
        ecdsa = self.d / "ecdsa"
        subprocess.run(["ssh-keygen", "-q", "-N", "", "-t", "ecdsa", "-f", str(ecdsa)], check=True)
        ec_public = ecdsa.with_suffix(".pub")
        ec_fingerprint = subprocess.check_output(
            ["ssh-keygen", "-E", "sha256", "-lf", ec_public], text=True).split()[1]
        scanner = self.d / "ssh-keyscan"
        with scanner.open("a") as f:
            f.write(f"printf 'localhost '; cut -d ' ' -f1,2 '{ec_public}'\n")
        args = ("HCR", "hcr-server.service", ["/bin/hcr", "--target", "127.0.0.1:2222"])
        recommended = self.menu(*args)
        self.assertIn(ec_fingerprint, recommended)
        self.assertNotIn(self.expected, recommended)
        self.assertIn("COPIE O SHA256 RECOMENDADO", recommended)
        alternatives = self.menu(*args, modo="outras")
        self.assertIn(self.expected, alternatives)
        self.assertNotIn(ec_fingerprint, alternatives)

    def test_remote_target_is_not_queried_or_mistaken_for_local(self):
        out = self.menu("HCR", "hcr-server.service", ["/bin/hcr", "--target", "ssh.example.test:22"])
        self.assertIn("CONFIRME O SHA256 NO CONSOLE", out)
        self.assertNotIn(self.expected, out)
        self.assertFalse(self.scan_log.exists())

    def test_inactive_services_do_not_scan(self):
        out = self.menu("HCR", "not-a-relay.service", ["other"])
        self.assertIn("NENHUM SERVIÇO HCR ATIVO", out)
        self.assertFalse(self.scan_log.exists())
