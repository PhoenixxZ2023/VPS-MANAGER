import datetime as dt
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
MENU = ROOT / "core/menu_lumex_checkuser.sh"

class CheckUserTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)

    def script(self, function):
        return subprocess.check_output(["bash", "-c", 'source "$1"; "$2"', "_", str(MENU), function], text=True)

    def test_dispatch_and_pins(self):
        for file in ("menu.sh", "update/menu"):
            text = (ROOT / file).read_text()
            self.assertIn("10) vps_lumex_checkuser_menu ;;", text)
            for p in (MENU, ROOT / "core/menu_theme.sh"):
                self.assertIn(f"{hashlib.sha256(p.read_bytes()).hexdigest()} {p.name}", text.splitlines())

    @unittest.skipUnless(shutil.which("cc") and 1000 <= os.getuid() < 65534, "static compiler and unprivileged UID")
    def test_launcher_accepts_only_exact_operation_under_clean_environment(self):
        exe = self.base / "shell"
        c = self.base / "shell.c"
        c.write_text(self.script("vps_lxcu_c").replace("/usr/local/libexec/vps-lumex-checkuser", str(self.base)))
        (self.base / "reader.py").write_text('import json, os; print(json.dumps([os.getuid(), os.environ.get("SSH_ORIGINAL_COMMAND")]))')
        subprocess.run(["cc", "-static", "-Wall", "-Wextra", "-Werror", "-o", str(exe), str(c)], check=True)
        cmd = str(self.base / "read-v1")
        run = subprocess.run([exe, "-c", cmd],
                             env={**os.environ, "SSH_ORIGINAL_COMMAND": "untrusted"},
                             capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(run.stdout), [os.getuid(), None])
        for args in [[], ["-c", "whoami"], ["-c", cmd + " extra"], ["-c", cmd, "extra"], ["-l"]]:
            run = subprocess.run([exe, *args], capture_output=True)
            self.assertEqual(run.returncode, 126, args)
            self.assertEqual(run.stdout, b"")

    def load_reader(self):
        p = self.base / "reader.py"
        p.write_text(self.script("vps_lxcu_python"))
        spec = importlib.util.spec_from_file_location("lxcu_reader", p)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        module.STATE = str(self.base)
        return module

    def test_own_expiry_and_limits_no_password_or_cross_account_lookup(self):
        reader = self.load_reader()
        marker = self.base / "limite_cliente01"
        marker.write_text("2\n")
        marker.chmod(0o600)
        (self.base / "limite_outro").write_text("400\n")
        with patch.object(reader.pwd, "getpwuid", return_value=SimpleNamespace(pw_name="cliente01")), \
             patch.object(reader.os, "fstat", return_value=SimpleNamespace(st_mode=0o100600, st_uid=0)), \
             patch.object(reader.subprocess, "run") as chage:
            chage.return_value.stdout = "Account expires : Dec 30, 2026\n"
            self.assertEqual(reader.payload(1010, dt.date(2026, 12, 16)), {
                "schema": 1, "status": "ok", "username": "cliente01",
                "expiration_date": "2026-12-30", "expiration_days": 14, "expired": False, "limit_connections": 2})
            self.assertEqual(chage.call_args.args[0], ["/usr/bin/chage", "-l", "--", "cliente01"])
            chage.return_value.stdout = "Account expires : never\n"
            self.assertIsNone(reader.payload(1010, dt.date(2026, 12, 16))["expiration_date"])
            marker.write_text("x")
            with self.assertRaises(ValueError):
                reader.payload(1010, dt.date(2026, 12, 16))
        marker.unlink()
        marker.symlink_to(self.base / "limite_outro")
        with patch.object(reader.pwd, "getpwuid", return_value=SimpleNamespace(pw_name="cliente01")):
            with self.assertRaises(OSError):
                reader.payload(1010, dt.date(2026, 12, 16))

    def test_reader_disabled_returns_no_account_details(self):
        reader = self.base / "reader.py"
        reader.write_text(self.script("vps_lxcu_python"))
        out = subprocess.check_output(["python3", "-I", str(reader)], text=True)
        self.assertEqual(json.loads(out), {"schema": 1, "status": "unavailable"})

    @unittest.skipUnless(Path("/usr/sbin/sshd").exists() and shutil.which("ssh-keygen"),
                         "OpenSSH tools required")
    def test_policy_applies_only_to_literal_client_and_rolls_back(self):
        key = self.base / "key"
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(key)], check=True)
        dropins = self.base / "conf"
        dropins.mkdir()
        config = self.base / "sshd_config"
        config.write_text(f"HostKey {key}\nInclude {dropins}/*.conf\nPermitUserRC yes\n"
                          "UsePAM no\nSubsystem lumex-checkuser-v1 /bin/false\n")
        policy = dropins / "00-vps-lumex-checkuser-policy.conf"
        (dropins / "50-unrelated.conf").write_text("Match User outra\n    MaxSessions 3\n")
        script = r"""
source "$1"
VPS_LXCU_CONFIG=$2 VPS_LXCU_POLICY=$3 VPS_LXCU_STATE=$4
vps_lxcu_safe_dir() { [[ -d $1 && ! -L $1 ]]; }
vps_ssh_local_uid() { [[ $1 =~ ^[a-z][a-z0-9]+$ ]] && echo 1000; }
outcome=$5
systemctl() { [[ $outcome == pass ]]; }
shift 5
vps_lxcu_policy "$@"
"""
        def apply(mode, *names):
            return subprocess.run(["bash", "-c", script, "_", str(MENU), str(config),
                                   str(policy), str(self.base), mode, *names], capture_output=True)
        self.assertEqual(apply("pass", "cliente01", "cliente02").returncode, 0)
        before = policy.read_bytes()

        def effective(name, addr="127.0.0.1"):
            return subprocess.check_output(
                ["/usr/sbin/sshd", "-T", "-f", str(config), "-C",
                 f"user={name},host=localhost,addr={addr},laddr=127.0.0.1,lport=22"], text=True)

        for name in ("cliente01", "cliente02"):
            for addr in ("127.0.0.1", "192.0.2.44"):
                self.assertIn("permituserrc no\n", effective(name, addr))
        for name in ("root", "ubuntu", "outra"):
            self.assertIn("permituserrc yes\n", effective(name))
        self.assertIn("maxsessions 3\n", effective("outra"))
        self.assertNotEqual(apply("pass", "*").returncode, 0)
        self.assertNotEqual(apply("fail", "cliente03").returncode, 0)
        self.assertEqual(policy.read_bytes(), before)
        self.assertEqual(apply("pass").returncode, 0)
        self.assertIn("permituserrc yes\n", effective("cliente01"))

    def test_two_option_menu_toggles_global_flag(self):
        script = r"""
source "$1"
VPS_LXCU_DIR=$2
for f in vmt_init vmt_submenu_open vmt_submenu_title vmt_submenu_info vmt_prompt \
         vmt_after_box_input vmt_normalize_choice vps_ssh_form_start vps_ssh_pause; do
    eval "$f() { :; }"
done
vmt_group() { printf '%s|%s|%s\n' "$1" "$2" "$3"; }
vps_ssh_ask() { printf -v "$1" s; }
vps_ssh_notice() { :; }
vps_lxcu_sync() {
    echo "$1"
    if [[ $1 == on ]]; then touch "$VPS_LXCU_DIR/global-on"
    else rm -f "$VPS_LXCU_DIR/global-on"; fi
}
vps_lumex_checkuser_menu
"""
        out = subprocess.check_output(["bash", "-c", script, "_", str(MENU), str(self.base)],
                                      text=True, input="1\n1\n0\n")
        self.assertIn("GERENCIAMENTO|1|ATIVAR", out)
        self.assertIn("GERENCIAMENTO|1|DESATIVAR", out)
        self.assertEqual(out.count("NAVEGAÇÃO|0|VOLTAR"), 3)
        self.assertIn("\non\n", out)
        self.assertIn("\noff\n", out)
        self.assertFalse((self.base / "global-on").exists())
