import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
ZIP = os.environ.get("FAST_DNS_ZIP")
DIGEST = "a9d19e39ae23261628e8f21dac79548b31dceb45f959017bc50300e7ebfcad7d"

def bash(text, *args):
    return subprocess.run(["bash", "-c", text, "test", *args], cwd=ROOT,
                          capture_output=True, text=True)

class FastDnsTest(unittest.TestCase):
    def test_manifest(self):
        for entry in ("menu.sh", "update/menu"):
            menu = (ROOT / entry).read_text()
            for path in ("menu_protocolos.sh", "fast-dns/install.sh", "fast-dns/menu.sh"):
                digest = hashlib.sha256((ROOT / "core" / path).read_bytes()).hexdigest()
                self.assertIn(f"\n{digest} {path}\n", menu)

    def test_menu(self):
        for cols in (40, 100):
            with self.subTest(cols=cols):
                r = bash('source core/menu_protocolos.sh; VMT_COLS=$1; vmt_protocol_choices', str(cols))
                self.assertEqual(r.returncode, 0, r.stderr)
                for label in ("[05] . SLOWDNS / DNSTT", "[21] . BTUN COMPLETO", "[22] . FAST DNS"):
                    self.assertEqual(r.stdout.count(label), 1)

    def test_dispatch(self):
        r = bash('''
            source core/menu_protocolos.sh
            clear() { :; }; vmt_init() { VMT_COLS=80; VMT_THEME=other; }
            vmt_header() { :; }; vmt_snapshot() { :; }; vmt_connections() { :; }
            vmt_prompt() { :; }; vmt_after_box_input() { :; }
            declare -A VMT_PROGRAMS=([fast-dns/install.sh]=verified-install)
            vmt_run_program() { printf 'called=%s/%s\n' "$1" "$2"; }
            menu_instaladores <<<'22'
        ''')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("called=fast-dns/menu.sh/verified-install", r.stdout)

    def test_port_conflict(self):
        r = bash('''
            source core/fast-dns/install.sh
            ss() { echo "UNCONN 0 0 127.0.0.53:53 0.0.0.0:*"; }
            sd_port_free 192.0.2.5 && ! sd_port_free 0.0.0.0
        ''')
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_unit(self):
        r = bash('source core/fast-dns/install.sh; sd_generate_unit dns.example.org 192.0.2.5')
        self.assertEqual(r.returncode, 0, r.stderr)
        for line in ('DynamicUser=yes', 'LoadCredential=server.key:', ' -udp 192.0.2.5:53',
                     'dns.example.org 127.0.0.1:22', 'CapabilityBoundingSet=CAP_NET_BIND_SERVICE'):
            self.assertIn(line, r.stdout)
        self.assertNotIn("ExecStartPre", r.stdout)

    def test_invalid_zip(self):
        with tempfile.TemporaryDirectory() as d:
            import zipfile
            z = Path(d) / "bad.zip"
            with zipfile.ZipFile(z, "w") as f:
                f.writestr("slowdn-main/slowdns", bytes(1573712))
            r = bash('source core/fast-dns/install.sh; sd_extract "$1" "$2"', str(z), d+"/binary")
            self.assertNotEqual(r.returncode, 0)

    @unittest.skipUnless(ZIP, "ZIP original não informado")
    def test_exact_uploaded_binary(self):
        with tempfile.TemporaryDirectory() as d:
            dest = Path(d)/"slowdns"
            r = bash('source core/fast-dns/install.sh; sd_extract "$1" "$2"', ZIP, str(dest))
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(hashlib.sha256(dest.read_bytes()).hexdigest(), DIGEST)
            self.assertFalse(dest.stat().st_mode & 0o111)

if __name__ == "__main__":
    unittest.main()
