from pathlib import Path
import hashlib
import json
import os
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

    def panel_case(self, *, fail_download=False, fail_health=False, previous=False):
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
vps_wp_apply install 8182
'''
            run = subprocess.run(["bash", "-c", code, "_", d], text=True,
                                 capture_output=True, input="s\nadmin\nSenha-fixture-42\nSenha-fixture-42\n",
                                 env={**os.environ, "LOG_FILE": str(box/"log"),
                                      "FAIL_DOWNLOAD": str(int(fail_download)),
                                      "FAIL_HEALTH": str(int(fail_health)), "PREVIOUS": str(int(previous))},
                                 timeout=8)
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
                self.assertIn("PANEL_PORT=8182", (web/"panel-local.env").read_text())
                auth = base/"panel_auth.json"
                self.assertEqual(auth.stat().st_mode & 0o777, 0o600)
                self.assertRegex(json.loads(auth.read_text())["hash"], r"^pbkdf2_sha256\$600000\$")
                self.assertNotIn("Senha-fixture-42", auth.read_text()+app.read_text())

    def test_installs_hash_only_and_forces_local_binding(self):
        self.panel_case()

    def test_download_failure_is_non_destructive(self):
        self.panel_case(fail_download=True, previous=True)

    def test_failed_migration_restores_files_without_reopening_legacy(self):
        self.panel_case(fail_health=True, previous=True)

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
