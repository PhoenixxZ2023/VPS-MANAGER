import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class WebPanelNginx(unittest.TestCase):
    def run_shell(self, script, *args, data=None):
        return subprocess.run(
            ["bash", "-c", "source core/menu_webpanel_nginx.sh; " + script, "_", *args],
            cwd=ROOT, text=True, capture_output=True, timeout=8, input=data,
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

    def test_ip_is_restricted_and_domain_allows_any_peer_with_login_limits(self):
        for mode, host, port in (("ip", "192.0.2.1", "9443"), ("domain", "painelssh.example.test", "443")):
            with self.subTest(mode):
                r = self.run_shell('vps_wp_nginx_config "$1" "$2" "$3" 192.0.2.2 8181 /var/www/acme /tmp/cert /tmp/key /tmp/identity.conf',
                                   mode, host, port)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertIn(f"listen {port} ssl;", r.stdout)
                self.assertIn(f"server_name {host};", r.stdout)
                self.assertIn("proxy_pass http://127.0.0.1:8181;", r.stdout)
                if mode == "ip":
                    self.assertIn('if ($realip_remote_addr !~ "^(127[.]0[.]0[.]1|192[.]0[.]2[.]2)$") { return 403; }', r.stdout)
                    self.assertIn("allow 192.0.2.2;", r.stdout)
                    self.assertIn("deny all;", r.stdout)
                    self.assertIn('X-VPS-Manager-Proxy-Token "";', r.stdout)
                else:
                    self.assertNotIn("deny all;", r.stdout)
                    self.assertNotIn("allow 192.0.2.2;", r.stdout)
                    self.assertIn("include /tmp/identity.conf;", r.stdout)
                    self.assertIn("X-VPS-Manager-Client-IP $realip_remote_addr;", r.stdout)
                    self.assertIn('"POST:/login" $realip_remote_addr;', r.stdout)
                    self.assertIn("limit_req_status 429;", r.stdout)
                self.assertIn('proxy_cookie_path "~^/$" "/; Secure";', r.stdout)
                self.assertNotRegex(r.stdout, r"(?m)^\s*proxy_cookie_flags\s")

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

    def test_domain_port_accepts_default_and_custom_and_retries(self):
        shell = 'vps_wp_valid_port() { [[ $1 =~ ^[1-9][0-9]{3,4}$ && $1 -ge 1024 && $1 -le 65535 ]]; }; vps_wp_nginx_domain_port 8181 painelssh.example.test /tmp'
        for data, expected in (("\n", "443"), ("2083\n", "2083"), ("80\n8181\n65536\n8443\n", "8443")):
            with self.subTest(data):
                r = self.run_shell(shell, data=data)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(r.stdout.strip(), expected)

    def test_empty_input_preserves_managed_port_for_same_hostname(self):
        shell = 'vps_wp_valid_port() { [[ $1 =~ ^[1-9][0-9]{3,4}$ && $1 -ge 1024 && $1 -le 65535 ]]; }; vps_wp_nginx_domain_port 8181 "$1" "$2"'
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "vps-manager-webpanel-domain.conf"
            p.write_text("# vps-manager-webpanel domain painelssh.example.test\n    listen 2083 ssl;\n")
            saved = self.run_shell(shell, "painelssh.example.test", d, data="\n")
            other = self.run_shell(shell, "outro.example.test", d, data="\n")
            self.assertEqual(saved.stdout.strip(), "2083")
            self.assertEqual(other.stdout.strip(), "443")

    def test_domain_custom_port_does_not_check_443_or_change_anything_before_confirming(self):
        with tempfile.TemporaryDirectory() as d:
            module = Path(d)/"module.sh"
            module.write_text((ROOT/"core/menu_webpanel_nginx.sh").read_text()
                              .replace("(( EUID == 0 ))", "true"))
            shell = r'''
source "$1"
vps_wp_local(){ return 0; }
vps_wp_http_port(){ echo 8181; }
vps_wp_http_probe(){ return 0; }
vps_wp_display_ip(){ echo 192.0.2.10; }
vps_wp_tls_valid_domain(){ return 0; }
vps_wp_nginx_dns_matches(){ return 0; }
vps_wp_valid_port(){ [[ $1 =~ ^[1-9][0-9]{3,4}$ && $1 -ge 1024 && $1 -le 65535 ]]; }
nginx(){ echo ALTERACAO_INDEVIDA; }
certbot(){ echo ALTERACAO_INDEVIDA; }
systemctl(){ echo ALTERACAO_INDEVIDA; }
ss(){ echo "CONSULTA $*" >&2; }
vps_wp_nginx_setup domain
'''
            r = self.run_shell(shell, str(module), data="painelssh.example.test\n2083\nn\n")
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("sport = :80", r.stderr)
            self.assertIn("sport = :2083", r.stderr)
            self.assertNotIn("sport = :443", r.stderr)
            self.assertIn("painelssh.example.test:2083", r.stdout)
            self.assertIn("de qualquer rede", r.stdout)
            self.assertNotIn("ALTERACAO_INDEVIDA", r.stdout)

    def test_alternate_https_port_keeps_acme_on_80(self):
        r = self.run_shell("vps_wp_nginx_config domain painelssh.example.test 2083 192.0.2.25 8181 /var/www/acme /tmp/cert /tmp/key /tmp/identity.conf")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("listen 80;", r.stdout)
        self.assertIn("listen 2083 ssl;", r.stdout)
        self.assertNotIn("listen 443 ssl;", r.stdout)

    def test_manual_81_is_redirect_only_and_tls_stays_443(self):
        r = self.run_shell("vps_wp_nginx_config domain painelssh.example.test 443 '' 8181 /unused /tmp/cert /tmp/key /tmp/identity.conf manual81")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn("listen 80;", r.stdout)
        self.assertNotIn("acme-challenge", r.stdout)
        self.assertIn("listen 443 ssl;", r.stdout)
        redirect, tls = r.stdout.split('map "$request_method:$uri"', 1)
        self.assertIn("listen 81;", redirect)
        self.assertIn("return 308 https://painelssh.example.test$request_uri;", redirect)
        self.assertIn("return 405;", redirect)
        self.assertNotIn("proxy_pass", redirect)
        self.assertIn("proxy_pass http://127.0.0.1:8181;", tls)
        denied = self.run_shell("vps_wp_nginx_config domain painelssh.example.test 2083 '' 8181 /unused /tmp/cert /tmp/key /tmp/id manual81")
        self.assertNotEqual(denied.returncode, 0)

    def test_manual_certbot_requires_dns_and_no_token(self):
        r = self.run_shell('''certbot(){ printf "%s\\n" "$@"; }
            vps_wp_nginx_issue_manual painelssh.example.test vps-ssh-painelssh.example.test-dns''')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.splitlines(), ["certonly", "--manual", "--preferred-challenges",
            "dns", "--cert-name", "vps-ssh-painelssh.example.test-dns",
            "-d", "painelssh.example.test", "--agree-tos", "--keep-until-expiring"])

    def test_81_probe_rejects_an_unrelated_listener(self):
        fixture = r'''curl(){ printf "HTTP/1.1 %s\r\nLocation: %s\r\n" "$STATUS" "$DEST"; }
            vps_wp_nginx_probe_http81 painelssh.example.test'''
        for status, dest, valid in (
            ("308 Permanent Redirect", "https://painelssh.example.test/login", True),
            ("308 Permanent Redirect", "https://other.example.test/login", False),
            ("200 OK", "https://painelssh.example.test/login", False),
        ):
            r = self.run_shell('STATUS="$1"; DEST="$2"; ' + fixture, status, dest)
            self.assertEqual(r.returncode == 0, valid, r.stderr)
