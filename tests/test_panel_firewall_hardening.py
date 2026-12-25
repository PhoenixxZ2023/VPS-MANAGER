from pathlib import Path
import base64
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class PanelFirewallHardening(unittest.TestCase):
    def test_modules_verified_on_install_and_update(self):
        for entry in ("menu.sh", "update/menu"):
            text = (ROOT / entry).read_text()
            for mod in ("webpanel.sh", "firewall.sh"):
                digest = hashlib.sha256((ROOT / "core" / mod).read_bytes()).hexdigest()
                self.assertIn(f"{digest} {mod}", text.splitlines())
            self.assertNotIn("rogellevi/VPS-MANAGER/main/core/webpanel.sh", text)
            self.assertNotIn("/tmp/webpanel.sh", text)

    def panel_case(self, *, fail_download=False, fail_health=False, previous=False, use_menu=False, default=False):
        with tempfile.TemporaryDirectory() as d:
            box = Path(d)
            base, units = box / "conf", box / "units"
            web = base / "webpanel"
            web.mkdir(parents=True)
            units.mkdir()
            module = (ROOT / "core/webpanel.sh").read_text()
            (box / "source.sh").write_text(module.replace("/etc/vps-manager", str(base))
                                             .replace("/etc/systemd/system", str(units))
                                             .replace("(( EUID == 0 ))", "true"))
            app, unit = web / "app.py", units / "vps-webpanel.service"
            if previous:
                app.write_text("legacy unchanged on failure\n")
                unit.write_text("# old unit\n")
            code = r'''
source "$1/source.sh"
source "$THEME"
vps_wp_deps(){ return 0; }
systemd-analyze(){ return 0; }
systemctl(){
    if [[ $1 == show ]]; then return 0; fi
    printf '%s\n' "$*" >> "$LOG_FILE"
    if [[ $1 == is-active ]]; then [[ $PREVIOUS == 1 ]]; else return 0; fi
}
vps_wp_healthy(){ [[ $FAIL_HEALTH == 0 ]]; }
vps_wp_fetch(){
    if [[ $FAIL_DOWNLOAD == 1 ]]; then : > "$1"; return 1; fi
    echo '# verified candidate' > "$1"
}
if [[ $USE_MENU == 1 ]]; then
    clear(){ echo "--- NOVA TELA ---"; }
    menu_webpanel_gestion
else
    vps_wp_apply install 8182
fi
'''
            data = "s\nadmin\nSenha-fixture-42\nSenha-fixture-42\n"
            if use_menu:
                data = ("01\n\ns\nadmin\nSenha-fixture-42\nSenha-fixture-42\n\n00\n" if default else
                        "01\n443\n18281\ns\nadmin errado\nadmin\ncurta\n"
                        "Senha-fixture-42\nconfirmacao errada\nSenha-fixture-42\n\n00\n")
            run = subprocess.run(["bash", "-c", code, "_", d], text=True,
                                 capture_output=True, input=data,
                                 env={**os.environ, "LOG_FILE": str(box/"log"),
                                      "FAIL_DOWNLOAD": str(int(fail_download)),
                                      "FAIL_HEALTH": str(int(fail_health)), "PREVIOUS": str(int(previous)), "USE_MENU": str(int(use_menu)),
                                      "THEME": str(ROOT / "core/menu_theme.sh")},
                                 timeout=8)
            self.assertTrue((box/"log").exists(), run.stdout + run.stderr)
            log = (box/"log").read_text()
            if fail_download or fail_health:
                self.assertNotEqual(run.returncode, 0, run.stdout + run.stderr)
                self.assertEqual(app.read_text(), "legacy unchanged on failure\n")
                self.assertEqual(unit.read_text(), "# old unit\n")
                self.assertFalse((base/"panel_auth.json").exists())
                self.assertEqual(log.count("start vps-webpanel.service\n"), int(fail_health))
                if fail_download:
                    self.assertNotIn("stop", log)
                else:
                    self.assertIn("não foi reaberto", run.stdout)
            else:
                self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
                self.assertIn("PANEL_HOST=127.0.0.1", unit.read_text())
                expected_port = 8181 if default else 18281 if use_menu else 8182
                self.assertIn(f"PANEL_PORT={expected_port}\n", (web/"panel-local.env").read_text())
                if use_menu:
                    self.assertLess(run.stdout.index("--- NOVA TELA ---"), run.stdout.index("PAINEL WEB SSH"))
                    self.assertIn(f"127.0.0.1:{expected_port}", run.stdout)
                    self.assertIn("PAINEL ATIVADO COM SUCESSO", run.stdout)
                    self.assertIn("OPÇÕES DO PAINEL", run.stdout)
                    self.assertNotIn("Senha-fixture-42", run.stdout + run.stderr)
                    for error in ("Porta inválida", "Usuário inválido", "A senha precisa ter", "As senhas não coincidem"):
                        if default:
                            self.assertNotIn(error, run.stdout)
                        else:
                            self.assertIn(error, run.stdout)
                auth = base/"panel_auth.json"
                self.assertEqual(auth.stat().st_mode & 0o777, 0o600)
                self.assertRegex(json.loads(auth.read_text())["hash"], r"^pbkdf2_sha256\$600000\$")
                self.assertNotIn("Senha-fixture-42", auth.read_text()+app.read_text())
                credentials = json.loads(auth.read_text())
                self.assertEqual(credentials["user"], "admin")
                _, iterations, salt, expected_hash = credentials["hash"].split("$")
                self.assertEqual(hashlib.pbkdf2_hmac("sha256", b"Senha-fixture-42", base64.b64decode(salt),
                                                    int(iterations)), base64.b64decode(expected_hash))

    def test_installs_hash_only_and_forces_local_binding(self):
        self.panel_case()

    def test_install_menu_retries_each_invalid_field_and_uses_custom_port(self):
        self.panel_case(use_menu=True)

    def test_install_menu_enter_uses_default_loopback_port(self):
        self.panel_case(use_menu=True, default=True)

    def test_download_failure_is_non_destructive(self):
        self.panel_case(fail_download=True, previous=True)

    def test_failed_migration_restores_files_without_reopening_legacy(self):
        self.panel_case(fail_health=True, previous=True)

    @unittest.skipUnless(shutil.which("openssl"), "openssl ausente")
    def test_origin_tls_uses_a_unique_local_key_and_hostname(self):
        script = r'''
source "$1"
vps_wp_tls_certificate "$2" painelssh.example.test
'''
        with tempfile.TemporaryDirectory() as d:
            result = subprocess.run(["bash", "-c", script, "_", str(ROOT/"core/webpanel.sh"), d],
                                    text=True, capture_output=True, timeout=8)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            key, cert = Path(d)/"server.key", Path(d)/"server.crt"
            self.assertEqual(key.stat().st_mode & 0o777, 0o600)
            for hostname, valid in (("painelssh.example.test", True), ("painel.example.test", False)):
                verification = subprocess.run(["openssl","verify","-CAfile",str(cert),"-verify_hostname",
                                               hostname,str(cert)], capture_output=True,timeout=5)
                self.assertEqual(verification.returncode == 0, valid)

    def test_origin_tls_gateway_is_loopback_only(self):
        script = r'''
source "$1"
for value in '*.example.test' 'https://example.test' 'host:8181' 'example.test/path' 'localhost'; do
    if vps_wp_tls_valid_domain "$value"; then exit 1; fi
done
vps_wp_tls_valid_domain 'painelssh.example.test' || exit 1
vps_wp_tls_config /etc/vps-manager/webpanel-tls 8444 8181
vps_wp_tls_unit /etc/vps-manager/webpanel-tls /usr/bin/stunnel4
'''
        result = subprocess.run(["bash","-c",script,"_",str(ROOT/"core/webpanel.sh")],
                                text=True, capture_output=True,timeout=5)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("accept = 127.0.0.1:8444", result.stdout)
        self.assertIn("connect = 127.0.0.1:8181", result.stdout)
        self.assertIn("sslVersionMin = TLSv1.2", result.stdout)
        self.assertIn("DynamicUser=yes", result.stdout)
        self.assertIn("IPAddressDeny=any", result.stdout)
        self.assertIn("LoadCredential=server.key:", result.stdout)

    def test_status_separates_http_and_https_and_checks_health(self):
        script = r'''
source core/menu_theme.sh
source core/webpanel.sh
vps_wp_service_state() { [[ $1 == vps-webpanel.service ]] && echo ATIVO || echo 'NÃO CONFIGURADO'; }
vps_wp_http_port() { echo 8444; }
vps_wp_local() { return 0; }
vps_wp_http_probe() { [[ $HEALTH == yes ]]; }
vmt_init() { VMT_THEME=ciano VMT_COLS=50 VMT_OK= VMT_D= VMT_LINE= VMT_A= VMT_B= VMT_TEXT= VMT_RESET=; }
IP=192.0.2.25
HEALTH=$1
vps_wp_menu_view
'''
        for health in ("yes", "no"):
            r = subprocess.run(["bash", "-c", script, "_", health],cwd=ROOT,text=True,
                               capture_output=True,timeout=8)
            self.assertEqual(r.returncode, 0, r.stdout+r.stderr)
            self.assertIn("IP DA VPS: 192.0.2.25", r.stdout)
            self.assertIn("127.0.0.1:8444", r.stdout)
            self.assertIn("HTTPS LOCAL: NÃO CONFIGURADO", r.stdout)
            self.assertIn("PAINEL HTTP: ATIVO" if health == "yes" else "PAINEL HTTP: SEM RESPOSTA", r.stdout)
            self.assertRegex(r.stdout, r"(?m)^┣━+┫\n┃ OPÇÕES DO PAINEL")
            self.assertTrue(all(len(row) == 49 for row in r.stdout.splitlines()))

    def firewall_case(self, data):
        with tempfile.TemporaryDirectory() as d:
            src = Path(d)/"firewall.sh"
            src.write_text((ROOT/"core/firewall.sh").read_text().replace("(( EUID != 0 ))", "false"))
            code = r'''
source "$1"
ufw(){ if [[ "$*" == status ]]; then echo 'Status: active'; else printf 'UFW: %s\n' "$*"; fi; }
vps_firewall_allow_one
'''
            return subprocess.run(["bash","-c",code,"_",str(src)], text=True, input=data,
                                  capture_output=True, timeout=5)

    def test_firewall_add_is_scoped_and_must_be_confirmed(self):
        result = self.firewall_case("tcp\n443\n192.0.2.5\ns\n")
        self.assertEqual(result.returncode, 0)
        self.assertIn("UFW: allow proto tcp from 192.0.2.5/32 to any port 443 comment vps-manager", result.stdout)
        for inp in ("tcp\n443\n192.0.2.5\nn\n", "tcp\n443\n0.0.0.0/0\ns\n", "tcp\n443\n::/0\ns\n",
                    "tcp\n80:443\n192.0.2.5\ns\n"):
            self.assertNotIn("UFW: allow", self.firewall_case(inp).stdout)

    def test_no_reset_action_remains(self):
        text = (ROOT/"core/firewall.sh").read_text()
        for action in ("iptables -F", "iptables -X", "ufw reset", "ufw enable"):
            self.assertNotIn(action, text)


if __name__ == "__main__":
    unittest.main()
