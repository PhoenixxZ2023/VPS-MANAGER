import hashlib
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class WebPanelNginx(unittest.TestCase):
    def run_shell(self, script, *args):
        return subprocess.run(
            ["bash", "-c", "source core/menu_webpanel_nginx.sh; " + script, "_", *args],
            cwd=ROOT, text=True, capture_output=True, timeout=8,
        )

    def test_manifest_pins_new_module(self):
        module = ROOT / "core/menu_webpanel_nginx.sh"
        digest = hashlib.sha256(module.read_bytes()).hexdigest()
        for entry in ("menu.sh", "update/menu"):
            self.assertIn(f"{digest} menu_webpanel_nginx.sh", (ROOT / entry).read_text().splitlines())

    def test_only_single_usable_ip_is_accepted(self):
        for value in ("192.0.2.2", "192.0.2.0/24", "0.0.0.0", "127.0.0.1", "a; return 200;"):
            with self.subTest(value):
                r = self.run_shell('vps_wp_nginx_ipv4 "$1"', value)
                self.assertEqual(r.returncode == 0, value == "192.0.2.2")

    def test_acme_never_forwards_to_admin_panel(self):
        r = self.run_shell("vps_wp_nginx_config acme painelssh.example.test 443 192.0.2.2 8181 /var/www/acme '' ''")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("listen 80;", r.stdout)
        self.assertIn("/.well-known/acme-challenge/", r.stdout)
        self.assertIn("return 404;", r.stdout)
        self.assertNotIn("proxy_pass", r.stdout)

    def test_ip_and_domain_configs_enforce_tls_and_peer_address(self):
        for mode, host, port in (("ip", "192.0.2.1", "9443"), ("domain", "painelssh.example.test", "443")):
            with self.subTest(mode):
                r = self.run_shell('vps_wp_nginx_config "$1" "$2" "$3" 192.0.2.2 8181 /var/www/acme /tmp/cert /tmp/key',
                                   mode, host, port)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertIn(f"listen {port} ssl;", r.stdout)
                self.assertIn(f"server_name {host};", r.stdout)
                self.assertIn("proxy_pass http://127.0.0.1:8181;", r.stdout)
                self.assertIn('if ($realip_remote_addr !~ "^(127[.]0[.]0[.]1|192[.]0[.]2[.]2)$") { return 403; }', r.stdout)
                self.assertIn("allow 192.0.2.2;", r.stdout)
                self.assertIn("deny all;", r.stdout)
                self.assertIn("proxy_cookie_flags gp_session secure httponly samesite=lax;", r.stdout)

    def test_other_process_on_requested_port_stops_setup(self):
        r = self.run_shell('ss(){ echo \'LISTEN users:(("haproxy",pid=10,fd=3))\'; }; vps_wp_nginx_ports_safe 443')
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("outro serviço", r.stderr)

    def test_unloaded_or_duplicate_nginx_site_is_not_reloaded(self):
        for output in ("conflicting server name", "# configuration file /outro.conf:"):
            with self.subTest(output=output):
                r = self.run_shell('nginx(){ echo "$1" "$OUTPUT"; }; systemctl(){ echo RELOAD; }; '
                                   'OUTPUT="$1"; vps_wp_nginx_reload /site.conf', output)
                self.assertNotEqual(r.returncode, 0)
                self.assertNotIn("RELOAD", r.stdout)
