import hashlib
import re
from pathlib import Path
import subprocess
import unittest
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "core/Slowdns.sh"


def bash(actions, stdin="", prefix=""):
    return subprocess.run(
        ["bash", "-c", prefix + '\nsource "$1"\n' + actions, "test", str(MODULE)],
        cwd=ROOT, input=stdin, text=True, capture_output=True, timeout=5,
    )


class SlowDNS(unittest.TestCase):
    def test_valid_and_invalid_domain(self):
        result = bash(r"""
            set -e
            for name in example.org dns4.example.org A-B.example.Org; do sd_domain_valid "$name"; done
            for name in 'x..org' 'x.-bad.org' 'x.org.' 'localhost' 'x.org;evil' $'x.org\nElse.here'; do
                if sd_domain_valid "$name"; then exit 1; fi
            done
        """)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_conflict_checks_wildcards_and_leaves_stub_alone(self):
        result = bash(r"""
            set -e
            ss() { printf '%s\n' "$mock_sockets"; }
            mock_sockets='UNCONN 0 0 127.0.0.53%lo:53 0.0.0.0:*'
            sd_port_free 192.0.2.4
            ! sd_port_free 0.0.0.0
            mock_sockets='UNCONN 0 0 192.0.2.4:53 0.0.0.0:*'
            ! sd_port_free 192.0.2.4
            mock_sockets='UNCONN 0 0 [::]:53 [::]:*'
            ! sd_port_free 192.0.2.4
            mock_sockets=''
            sd_port_free 0.0.0.0
            ss() { return 1; }
            ! sd_port_free 0.0.0.0
        """)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("UDP 53 ocupada", result.stderr)

    def test_preparation_blocks_conflict_before_build(self):
        result = bash(r"""
            sd_dir=/nonexistent/test; sd_unit=/nonexistent/test.service
            command() { return 0; }
            go() { printf go1.26.0; }
            ss() { echo 'UNCONN 0 0 0.0.0.0:53 0.0.0.0:*'; }
            curl() { echo 'unexpected download'; return 1; }
            sd_prepare
        """, "dns.example.org\n\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("UDP 53 ocupada", result.stderr)
        self.assertNotIn("unexpected download", result.stdout)

    def test_unit_is_non_root_and_uses_protected_key(self):
        result = bash("sd_generate_unit dns.example.org 192.0.2.4")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("DynamicUser=yes", result.stdout)
        self.assertIn("NoNewPrivileges=yes", result.stdout)
        self.assertIn(' -udp 192.0.2.4:53 -privkey-file "${CREDENTIALS_DIRECTORY}/server.key" ', result.stdout)
        self.assertNotIn("%d/server.key", result.stdout)
        self.assertIn("dns.example.org 127.0.0.1:22", result.stdout)

    def test_protocol_menu_dispatch_and_integrity(self):
        prefix = r"""
            source core/menu_theme.sh
            source core/menu_protocolos.sh
            clear() { :; }
            vmt_snapshot() { :; }
            vmt_connections() { :; }
            vmt_run_program() { printf 'DISPATCH:%s %s\n' "$1" "$2"; }
        """
        result = bash("menu_instaladores", "05\n23\n00\n", prefix=prefix)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("DISPATCH:Slowdns.sh --menu", result.stdout)
        self.assertIn("DISPATCH:Slowdns.sh --newslow", result.stdout)
        for width in (40, 100):
            rendered = bash(f"COLUMNS={width}; menu_instaladores", "00\n", prefix=prefix)
            self.assertEqual(rendered.returncode, 0, rendered.stderr)
            rows = re.sub(r"\x1b\[[0-9;]*m", "", rendered.stdout).splitlines()
            fast = next(i for i, row in enumerate(rows) if "[22]" in row and "FAST DNS" in row)
            self.assertIn("[23] . NEW-SLOW (HTTP CUSTOM)", rows[fast + 1])
            self.assertEqual(rows[fast].index("[22]"), rows[fast + 1].index("[23]"))
        for entry in ("menu.sh", "update/menu"):
            menu = (ROOT / entry).read_text()
            for file in ("menu_protocolos.sh", "Slowdns.sh"):
                digest = hashlib.sha256((ROOT / "core" / file).read_bytes()).hexdigest()
                self.assertIn(f"{digest} {file}\n", menu)
            self.assertIn("Slowdns.sh|hcr.sh", menu)

    def test_download_rejects_empty_and_wrong_digest(self):
        with TemporaryDirectory() as tmp:
            import shlex
            result = bash("tmp=" + shlex.quote(tmp) + r"""
                set -e
                curl() {
                    local f
                    while (( $# )); do
                        if [[ $1 == -o ]]; then f=$2; break; fi
                        shift
                    done
                    printf '%s' "$payload" > "$f"
                }
                digest=$(printf verified | sha256sum); digest=${digest%% *}
                payload=''
                if sd_fetch "$tmp/source.zip" https://example.test/source.zip "$digest"; then exit 9; fi
                payload='corrupted'
                if sd_fetch "$tmp/source.zip" https://example.test/source.zip "$digest"; then exit 9; fi
                payload='verified'
                sd_fetch "$tmp/source.zip" https://example.test/source.zip "$digest"
            """)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_start_requires_socket_of_service_and_leaves_other_services_alone(self):
        with TemporaryDirectory() as tmp:
            import shlex
            for state in ("matching", "wrong"):
                with self.subTest(state=state):
                    result = bash("sd_dir=" + shlex.quote(tmp) + "; mode=" + state + r"""
                        sd_unit=$sd_dir/mock.unit
                        touch "$sd_unit"
                        for path in dnstt-server server.key server.pub; do echo fixture > "$sd_dir/$path"; done
                        chmod +x "$sd_dir/dnstt-server"
                        echo 0.0.0.0 > "$sd_dir/listen"
                        active=0
                        systemctl() {
                            case "$1" in
                                start) active=1; echo "START=$2" ;;
                                stop) echo "STOP=$2" ;;
                                is-active) (( active )) ;;
                                show) echo 1729 ;;
                            esac
                        }
                        sd_ssh_ready() { :; }
                        sleep() { :; }
                        ss() {
                            (( active )) || return 0
                            if [[ $mode == matching ]]; then echo 'users:(("dnstt",pid=1729,fd=4))'
                            else echo 'users:(("other",pid=1730,fd=4))'; fi
                        }
                        sd_start
                    """)
                    self.assertIn("START=vps-manager-slowdns.service", result.stdout)
                    self.assertEqual(result.returncode, 0 if state == "matching" else 1)
                    self.assertEqual("STOP=vps-manager-slowdns.service" in result.stdout, state == "wrong")

    def test_newslow_submenu_keeps_service_and_configuration_separate(self):
        result = bash(r"""
            set -e
            vmt_init() { :; }
            sd_menu() {
                [[ $sd_variant == newslow ]]
                [[ $sd_service == vps-manager-newslow.service ]]
                [[ $sd_dir == /etc/vps-manager/newslow-managed ]]
                [[ $sd_unit == /etc/systemd/system/vps-manager-newslow.service ]]
                sd_generate_unit dns.example.org 0.0.0.0
            }
            sd_newslow_menu
            [[ $sd_variant == official && $sd_service == vps-manager-slowdns.service ]]
        """)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("/newslow-managed/newslow -udp 0.0.0.0:53", result.stdout)
        self.assertIn("DynamicUser=yes", result.stdout)
        self.assertNotIn("-mtu", result.stdout)

    def test_newslow_renders_the_manager_frame(self):
        result = bash(r"""
            source core/menu_theme.sh
            systemctl() { return 0; }
            sd_title='NEW-SLOW / HTTP CUSTOM'
            COLUMNS=65 sd_newslow_render ''
        """)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("┏", result.stdout)
        self.assertIn("NEW-SLOW / HTTP CUSTOM", result.stdout)
        self.assertNotIn("CIANO", result.stdout)
        self.assertIn("STATUS: ATIVO", result.stdout)
        self.assertIn("[01] . INSTALAR / PREPARAR", re.sub(r"\x1b\[[0-9;]*m", "", result.stdout))
        self.assertIn("[07] . VER SHA-256 DO BINÁRIO", re.sub(r"\x1b\[[0-9;]*m", "", result.stdout))
        self.assertIn("[08] . VER PACOTE EM PORTUGUÊS", re.sub(r"\x1b\[[0-9;]*m", "", result.stdout))

    def test_vendored_newslow_binary_matches_managed_installer_pin(self):
        package = ROOT / "vendor/new-slow"
        self.assertEqual(
            {file.name for file in package.iterdir()},
            {".gitignore", "README.md", "slowdns", "install.sh", "install-new-vps.sh", "manage.sh"},
        )
        digest = hashlib.sha256((package / "slowdns").read_bytes()).hexdigest()
        self.assertIn(f"sd_newslow_digest={digest}\n", MODULE.read_text())

    def test_vendored_newslow_scripts_are_localized(self):
        package = ROOT / "vendor/new-slow"
        for name in ("install.sh", "install-new-vps.sh", "manage.sh"):
            result = subprocess.run(["bash", "-n", str(package / name)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
        for name, title in (("install.sh", "Instalador do SlowDNS"), ("manage.sh", "Gerenciador SlowDNS")):
            result = subprocess.run(["bash", str(package / name), "--help"], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn(title, result.stdout)
        bootstrap = (package / "install-new-vps.sh").read_text()
        for name, var in (("install.sh", "INSTALL_SHA256"), ("manage.sh", "MANAGE_SHA256")):
            digest = hashlib.sha256((package / name).read_bytes()).hexdigest()
            self.assertIn(f"{var}={digest}\n", bootstrap)
        self.assertIn("APAGAR TUDO", (package / "README.md").read_text())

    def test_newslow_rejects_arm_before_download(self):
        result = bash(r"""
            sd_variant=newslow
            sd_dir=/nonexistent/test
            sd_unit=/nonexistent/test.service
            uname() { echo aarch64; }
            sd_fetch() { echo "unexpected download"; }
            sd_prepare
        """)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("x86-64", result.stderr)
        self.assertNotIn("unexpected download", result.stdout)

    def test_newslow_uses_same_safe_udp_conflict_check(self):
        result = bash(r"""
            sd_variant=newslow
            sd_dir=/nonexistent/test
            sd_unit=/nonexistent/test.service
            uname() { echo x86_64; }
            id() { return 0; }
            command() { return 0; }
            ss() { echo 'UNCONN 0 0 0.0.0.0:53 0.0.0.0:*'; }
            sd_fetch() { echo "unexpected download"; }
            sd_prepare
        """, "dns.example.org\n\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("UDP 53 ocupada", result.stderr)
        self.assertNotIn("unexpected download", result.stdout)

    def test_no_network_services_or_firewall_modified(self):
        script = MODULE.read_text()
        for forbidden in ("systemd-resolved", "killall", "iptables", "nft ", "ufw ", "systemctl enable"):
            self.assertNotIn(forbidden, script)


if __name__ == "__main__":
    unittest.main()
