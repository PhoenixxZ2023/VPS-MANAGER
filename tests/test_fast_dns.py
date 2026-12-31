import hashlib
import re
import os
import pty
import select
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
DIGEST = "a9d19e39ae23261628e8f21dac79548b31dceb45f959017bc50300e7ebfcad7d"

def bash(text, *args):
    return subprocess.run(["bash", "-c", text, "test", *args], cwd=ROOT,
                          capture_output=True, text=True)

class FastDnsTest(unittest.TestCase):
    def test_manifest(self):
        for entry in ("menu.sh", "update/menu"):
            menu = (ROOT / entry).read_text()
            for path in ("menu_protocolos.sh", "fast-dns/setup.sh", "fast-dns/menu.sh"):
                digest = hashlib.sha256((ROOT / "core" / path).read_bytes()).hexdigest()
                self.assertIn(f"\n{digest} {path}\n", menu)

    def test_menu(self):
        for cols in (40, 100):
            with self.subTest(cols=cols):
                r = bash('source core/menu_protocolos.sh; VMT_COLS=$1; vmt_protocol_choices', str(cols))
                self.assertEqual(r.returncode, 0, r.stderr)
                for label in ("[05] . SLOWDNS / DNSTT", "[21] . BTUN COMPLETO", "[22] . FAST DNS"):
                    self.assertEqual(re.sub(r"\x1b\[[0-9;]*m", "", r.stdout).count(label), 1)

    def test_dispatch(self):
        r = bash('''
            source core/menu_protocolos.sh
            clear() { :; }; vmt_init() { VMT_COLS=80; VMT_THEME=other; }
            vmt_header() { :; }; vmt_snapshot() { :; }; vmt_connections() { :; }
            vmt_prompt() { :; }; vmt_after_box_input() { :; }
            declare -A VMT_PROGRAMS=([fast-dns/setup.sh]=verified-setup)
            vmt_run_program() { printf 'called=%s/%s\n' "$1" "$2"; }
            menu_instaladores <<<'22'
        ''')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("called=fast-dns/menu.sh/verified-setup", r.stdout)

    def test_binary_matches_original(self):
        binary = (ROOT / "core/fast-dns/slowdns").read_bytes()
        self.assertEqual(len(binary), 1573712)
        self.assertEqual(hashlib.sha256(binary).hexdigest(), DIGEST)

    def test_setup_downloads_from_manager(self):
        setup = (ROOT / "core/fast-dns/setup.sh").read_text()
        self.assertIn('REPO_RAW="https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/fast-dns"', setup)
        self.assertIn('curl -fsSL "$REPO_RAW/slowdns"', setup)
        self.assertIn('curl -fsSL "$REPO_RAW/install.sh"', setup)
        self.assertIn('@REPO_RAW@/setup.sh', setup)
        self.assertIn('bash "$DIR/install.sh" install', setup)

    def test_installer_help_is_read_only(self):
        r = bash("bash core/fast-dns/install.sh --help")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("FAST DNS installer", r.stdout)

    def test_wrapper_conflict_and_setup_dispatch(self):
        # Exercise actual input and wrapper branches using a test-only copy.
        script = (ROOT / "core/fast-dns/menu.sh").read_text()
        script = script.replace("(( EUID == 0 ))", "true")
        script = script.replace("menu=/usr/local/bin/sdns", "menu=/does-not-exist/sdns")
        for active in ("vps-slowdns.service", "none"):
            r = bash('''
                source core/menu_theme.sh
                active=$1
                systemctl() { [[ ${*: -1} == "$active" ]]; }
                bash() { printf 'setup-called=%s\\n' "$1"; return 1; }
                source <(printf '%s\\n' "$2") core/fast-dns/setup.sh <<< $'01\\n00'
            ''', active, script)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual("setup-called=core/fast-dns/setup.sh" in r.stdout, active == "none")

    def test_wrapper_uses_manager_frame_and_keeps_notice(self):
        script = (ROOT / "core/fast-dns/menu.sh").read_text()
        script = script.replace("(( EUID == 0 ))", "true")
        script = script.replace("menu=/usr/local/bin/sdns", "menu=/does-not-exist/sdns")
        for cols in (32, 42, 90):
            with self.subTest(cols=cols):
                r = bash(r'''
                    source core/menu_theme.sh
                    vmt_init() {
                        VMT_THEME=ciano VMT_COLS=$cols
                        VMT_A= VMT_B= VMT_D= VMT_WARN= VMT_RESET= VMT_TEXT=
                    }
                    cols=$1
                    source <(printf '%s\n' "$2") core/fast-dns/setup.sh <<< $'02\n00'
                ''', str(cols), script)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(r.stderr, "")
                self.assertEqual(r.stdout.count("┏"), 2)
                self.assertEqual(r.stdout.count("┛"), 2)
                for label in ("VPS-MANAGER  /  CIANO", "FAST DNS", "[01]", "[02]", "[00]", "Instale o FAST DNS"):
                    self.assertIn(label, r.stdout)

    def test_wrapper_clears_interactive_output(self):
        script = (ROOT / "core/fast-dns/menu.sh").read_text()
        script = script.replace("(( EUID == 0 ))", "true")
        script = script.replace("menu=/usr/local/bin/sdns", "menu=/does-not-exist/sdns")
        master, slave = pty.openpty()
        try:
            # Only stdout needs to be a TTY to clear; input remains the regular
            # menu input, never consumed by the screen renderer.
            proc = subprocess.run(
                ["bash", "-c", r'''
                    source core/menu_theme.sh
                    export TERM=xterm NO_COLOR= COLUMNS=42
                    clear() { printf '[[CLEAR]]\n'; }
                    source <(printf '%s\n' "$1") core/fast-dns/setup.sh <<< $'02\n00'
                ''', "test", script],
                cwd=ROOT, stdout=slave, stderr=subprocess.PIPE, text=True, timeout=10,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertTrue(select.select([master], [], [], 1)[0])
            output = os.read(master, 16384).decode()
            self.assertTrue(output.startswith("[[CLEAR]]"))
            self.assertEqual(output.count("[[CLEAR]]"), 2)
        finally:
            os.close(slave)
            os.close(master)


    def test_existing_sdns_updates_without_installing(self):
        with tempfile.TemporaryDirectory() as path:
            target = Path(path)
            (target / "slowdns.env").touch()
            original = "#!/usr/bin/env bash\nD=/root/slowdns\nbash \"$D/install.sh\" uninstall\n"
            (target / "sdns").write_text(original)
            setup = (ROOT / "core/fast-dns/setup.sh").read_text()
            setup = setup.replace("/usr/local/bin", path).replace("DIR=/root/slowdns", f"DIR={path}")
            r = bash(r'''
                id() { echo 0; }
                curl() { printf 'UNEXPECTED NETWORK\n'; exit 90; }
                systemctl() { printf 'UNEXPECTED SERVICE ACTION\n'; exit 91; }
                source <(printf '%s\n' "$1") --atualizar-menu
            ''', setup)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(r.stdout, "")
            generated = (target / "sdns").read_text()
            self.assertIn("sdns_screen()", generated)
            self.assertNotIn("@REPO_RAW@", generated)
            self.assertEqual((target / "sdns").stat().st_mode & 0o777, 0o755)
            self.assertEqual(sorted(f.name for f in target.iterdir()), ["sdns", "slowdns.env"])

    def test_inner_menu_layout_and_legacy_actions(self):
        setup = (ROOT / "core/fast-dns/setup.sh").read_text()
        body = setup.split("<<'MENU'\n", 1)[1].split("\nMENU\n", 1)[0]
        for cols, active in ((28, 1), (32, 0), (48, 1), (100, 0)):
            with self.subTest(cols=cols, active=active):
                r = bash(r'''
                    export COLUMNS=$1
                    active=$2
                    id() { echo 0; }
                    systemctl() {
                        if [[ $1 == is-active ]]; then (( active )); else printf 'ACTION=%s\n' "$*"; fi
                    }
                    journalctl() { printf 'ACTION=%s\n' "$*"; }
                    source <(printf '%s\n' "$3") <<< $'03\n5\n\n00'
                ''', str(cols), str(active), body)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(r.stderr, "")
                self.assertIn("STATUS: " + ("ATIVO" if active else "PARADO"), r.stdout)
                self.assertIn("[01] . VER CHAVE PÚBLICA", r.stdout)
                label = "LOGS AO VIVO (Ctrl+C para sair)" if cols >= 42 else "LOGS (Ctrl+C sai)"
                self.assertIn(f"[03] . {label}", r.stdout)
                self.assertNotIn("CTRL+C PARA SAIR", r.stdout)
                self.assertIn("ACTION=-u slowdns -f", r.stdout)
                self.assertIn("ACTION=stop slowdns", r.stdout)
                frame = [len(line) for line in r.stdout.splitlines() if line.startswith(("┏", "┣", "┃", "┗"))]
                self.assertEqual(set(frame), {min(cols,64)} if cols >= 32 else set())

    def test_identity_queries_via_menu(self):
        setup = (ROOT / "core/fast-dns/setup.sh").read_text()
        body = setup.split("<<'MENU'\n", 1)[1].split("\nMENU\n", 1)[0]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            env = root / "slowdns.env"
            config = 'SLOWDNS_UPSTREAM_ADDR="127.0.0.1:2222"\nSLOWDNS_BINARY="slowdns"\n'
            env.write_text(config)
            (root / "slowdns").write_bytes(b"installed binary fixture")
            (root / "server.key").write_text("private-key-must-not-appear")
            (root / "server.pub").write_text("DNSTT-public-key")
            fingerprints = []
            records = []
            for algo in ("ecdsa", "ed25519", "rsa"):
                path = root / algo
                subprocess.run(["ssh-keygen", "-q", "-t", algo, "-N", "", "-f", str(path)], check=True)
                public = path.with_suffix(".pub").read_text().split()
                records.append("[127.0.0.1]:2222 " + " ".join(public[:2]))
                fp = subprocess.check_output(["ssh-keygen", "-E", "sha256", "-lf", str(path.with_suffix(".pub"))], text=True).split()
                fingerprints.append(f"{fp[-1]} {fp[1]}")
            r = bash(r'''
                records=$2; id() { echo 0; }
                systemctl() {
                    [[ "$1" == is-active ]] || { echo "UNEXPECTED SERVICE ACTION"; exit 90; }
                    return 0
                }
                ssh-keyscan() {
                    [[ "$*" == "-T 3 -p 2222 -t ecdsa,ed25519,rsa -- 127.0.0.1" ]] || exit 91
                    printf '%s\n' "$records"
                }
                source <(printf '%s\n' "$1") <<< $'09\n\n10\n\n00'
            ''',
                body.replace("D=/root/slowdns", f"D={tmp}"), "\n".join(records))
            self.assertEqual(r.returncode, 0, r.stderr)
            for fp in fingerprints:
                self.assertIn(fp, r.stdout)
            self.assertIn(hashlib.sha256(b"installed binary fixture").hexdigest(), r.stdout)
            self.assertIn("[09] . VER FINGERPRINT SSH", r.stdout)
            self.assertIn("[10] . SHA-256 DO BINÁRIO", r.stdout)
            self.assertNotIn("private-key-must-not-appear", r.stdout + r.stderr)
            self.assertNotIn("UNEXPECTED SERVICE ACTION", r.stdout)
            self.assertEqual(env.read_text(), config)

    def test_identity_queries_reject_remote_or_untrusted_config(self):
        setup = (ROOT / "core/fast-dns/setup.sh").read_text()
        body = setup.split("<<'MENU'\n", 1)[1].split("\nMENU\n", 1)[0]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            config = 'SLOWDNS_UPSTREAM_ADDR="192.0.2.1:22"\nSLOWDNS_BINARY="server.key"\n'
            (root / "slowdns.env").write_text(config)
            (root / "server.key").write_text("private fixture")
            r = bash(r'''
                id() { echo 0; }
                systemctl() { [[ "$1" == is-active ]] || exit 90; }
                marker=$2/scanned; ssh-keyscan() { touch "$marker"; exit 91; }
                source <(printf '%s\n' "$1") <<< $'09\n\n10\n\n00'
            ''', body.replace("D=/root/slowdns", f"D={tmp}"), tmp)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("Destino SSH não local", r.stdout)
            self.assertIn("Nome do binário não reconhecido", r.stdout)
            self.assertFalse((root / "scanned").exists())
            self.assertEqual((root / "slowdns.env").read_text(), config)

    def test_change_domain_via_menu(self):
        setup = (ROOT / "core/fast-dns/setup.sh").read_text()
        body = setup.split("<<'MENU'\n", 1)[1].split("\nMENU\n", 1)[0]
        config = 'SLOWDNS_DOMAIN="ns1.example.net"\nSLOWDNS_UDP_ADDR=":53"\nSLOWDNS_UPSTREAM_ADDR="127.0.0.1:22"\n'
        updated = config.replace("ns1.example.net", "nr1.example.net")
        for mode, entry, expected, restarts, message in (
            ("running", "NR1.example.net.\ns", updated, 1, "Domínio salvo"),
            ("stopped", "nr1.example.net\ns", updated, 0, "continuou parado"),
            ("failure", "nr1.example.net\ns", config, 2, "Domínio anterior restaurado"),
            ("running", "bad name.example.net\ns", config, 0, "Domínio inválido"),
            ("running", "nr1.example.net\nn", config, 0, "Trocar para"),
            ("running", "ns1.example.net", config, 0, "já está configurado"),
        ):
            with self.subTest(mode=mode, entry=entry), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                env = root / "slowdns.env"
                env.write_text(config)
                env.chmod(0o600)
                (root / "server.key").write_text("private fixture")
                (root / "server.pub").write_text("public fixture")
                r = bash(r'''
                    mode=$1; count=0
                    id() { echo 0; }
                    sleep() { :; }
                    systemctl() {
                        case "$1" in
                            is-active) [[ $mode != stopped ]] ;;
                            restart)
                                (( count += 1 ))
                                printf 'RESTART=%s\n' "$2"
                                [[ $mode != failure || $count != 1 ]]
                                ;;
                            *) return 99 ;;
                        esac
                    }
                    source <(printf '%s\n' "$2") <<< $'08\n'"$3"$'\n\n00'
                ''', mode, body.replace("D=/root/slowdns", f"D={tmp}"), entry)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertIn("[08] . ALTERAR DOMÍNIO NS", r.stdout)
                self.assertIn(message, r.stdout + r.stderr)
                self.assertEqual(r.stdout.count("RESTART=slowdns"), restarts)
                self.assertEqual(env.read_text(), expected)
                self.assertEqual(env.stat().st_mode & 0o777, 0o600)
                self.assertEqual((root / "server.key").read_text(), "private fixture")
                self.assertEqual((root / "server.pub").read_text(), "public fixture")
                backups = list(root.glob("slowdns.env.bak.*"))
                self.assertEqual(len(backups), int(expected == updated))
                if backups:
                    self.assertEqual(backups[0].read_text(), config)

if __name__ == "__main__":
    unittest.main()
