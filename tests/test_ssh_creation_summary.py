from pathlib import Path
import hashlib
import os
import pty
import select
import time
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "core/menu_ssh_create.sh"


class SshCreationSummary(unittest.TestCase):
    def run_module(self, code, query=""):
        r = subprocess.run(["bash","-c",'source "$1"\n'+code,"_",str(MODULE)],
                           cwd=ROOT, input=query, text=True, capture_output=True, timeout=5)
        self.assertEqual(r.returncode,0,r.stdout+r.stderr)
        return r.stdout

    def test_install_and_update_share_the_same_create_module(self):
        digest = hashlib.sha256(MODULE.read_bytes()).hexdigest()
        for menu in ("menu.sh","update/menu"):
            text = (ROOT/menu).read_text()
            self.assertIn(f"{digest} menu_ssh_create.sh", text.splitlines())
            admin = ROOT / "core/menu_ssh_admin.sh"
            self.assertIn(f"{hashlib.sha256(admin.read_bytes()).hexdigest()} {admin.name}", text.splitlines())
            self.assertIn("1) vps_ssh_create || : ;;",text)
            self.assertNotIn('read -p "${T[Opción]:-Opción}: " tipo_creacion',text)
            self.assertNotIn(" (SSH - TOKENID)",text)

    def test_password_is_passed_verbatim_but_not_reprinted(self):
        out = self.run_module(r'''
source core/menu_theme.sh
clear(){ :; }
getent(){ return 2; }
vps_ssh_create_banner(){ :; }
vps_ssh_active_rows(){ echo '  🟢 HCR 2.0 · TCP 80 (interface de rede)'; }
vps_ssh_api(){
  if [[ $1 == ssh ]]; then
    [[ $2 == cliente && $3 == 'Ab!%2#z' && $4 == 30 && $5 == 1 ]] || return 1
    printf 'Senha: %s\nVencimento: 2027-01-10\n' "$3"
  else
    echo não
  fi
}
vps_ssh_create
''', "cliente\nAb!%2#z\n30\n1\n\n")
        self.assertNotIn("Ab!%2#z", out)
        for label in ("Usuário:", "Vencimento:", "Limite SSH:", "2027-01-10", "TCP 80", "┏", "┛"):
            self.assertIn(label,out)

    def test_invalid_fields_repeat_until_valid_and_only_then_create(self):
        out = self.run_module("""
getent(){ [[ $2 == existe ]]; }
vps_ssh_create_banner(){ :; }
vps_ssh_active_rows(){ :; }
vps_ssh_api(){
    if [[ $1 == ssh && $2 == abc12 && $3 == 'S!2@5' && $4 == 30 && $5 == 2 ]]; then
        echo 'PROVISIONED' >&3
    fi
}
vps_ssh_create 3>&1
""", "\nab12\na_bcd\n1abcd\nexiste\nabc12\n\na bcd\nfoo:12\nS!2@5\n\n3651\n30\n\n65536\n2\n\n")
        self.assertEqual(out.count("[1/4]"), 6)
        self.assertEqual(out.count("[2/4]"), 4)
        self.assertEqual(out.count("[3/4]"), 3)
        self.assertEqual(out.count("[4/4]"), 3)
        self.assertEqual(out.count("PROVISIONED"), 1)
        self.assertLess(out.index("[4/4]"), out.index("PROVISIONED"))
        self.assertIn("Esse usuário já existe", out)

    def test_empty_cancel_and_eof_never_provision(self):
        for query in ("", "\n\n\n\n", "0\n", "cliente\n0\n", "cliente\nabc12\n3\n0\n"):
            out = self.run_module("getent(){ return 2; }; vps_ssh_api(){ echo PROVISIONED >&3; }; vps_ssh_create 3>&1", query)
            self.assertNotIn("PROVISIONED", out)
            self.assertNotIn("USUÁRIO SSH CRIADO", out)

    def test_admin_actions_each_open_their_own_screen(self):
        titles = (
            "ELIMINAR USUÁRIO SSH", "RENOVAR USUÁRIO SSH", "USUÁRIOS SSH E VENCIMENTOS",
            "USUÁRIOS ONLINE", "ALTERAR LIMITE DE CONEXÕES SSH", "BLOQUEAR USUÁRIO SSH",
            "DESBLOQUEAR USUÁRIO SSH", "AUTOKILL · DESCONECTAR MULTI-LOGINS",
        )
        for choice, title in enumerate(titles, 2):
            with self.subTest(choice=choice):
                out = self.run_module("""
source core/menu_theme.sh
source core/menu_ssh_admin.sh
userdel(){ echo MUTATED; }
usermod(){ echo MUTATED; }
pkill(){ echo MUTATED; }
vps_ssh_online_menu(){ echo 'USUÁRIOS ONLINE'; }
vps_ssh_admin_action """ + str(choice), "0\n")
                self.assertIn(title, out)
                self.assertNotIn("MUTATED", out)

    def test_password_is_visible_before_pressing_enter(self):
        master, slave = pty.openpty()
        args = ["bash", "-c", 'source "$1"; clear(){ :; }; vps_ssh_create', "_", str(MODULE)]
        try:
            with subprocess.Popen(args, stdin=slave, stdout=slave, stderr=slave, cwd=ROOT) as proc:
                try:
                    def expect(needle):
                        deadline = time.monotonic() + 5
                        buf = b""
                        while needle not in buf:
                            ready, _, _ = select.select([master], [], [], max(0, deadline - time.monotonic()))
                            self.assertTrue(ready, (needle, buf))
                            buf += os.read(master, 4096)
                    expect("Usuário: ".encode())
                    os.write(master, b"cliente\n")
                    expect("Senha (visível): ".encode())
                    os.write(master, b"senha-visivel-teste")
                    expect(b"senha-visivel-teste")
                finally:
                    proc.terminate()
        finally:
            os.close(slave)
            os.close(master)

    def test_active_rows_exclude_remote_destinations_and_native_dtproto(self):
        out = self.run_module(r'''
ss(){
 cat <<'SOCKETS'
LISTEN 0 128 0.0.0.0:22 0.0.0.0:* users:(("sshd",pid=21,fd=3))
LISTEN 0 128 0.0.0.0:80 0.0.0.0:* users:(("hcr",pid=431,fd=3))
LISTEN 0 128 127.0.0.1:17443 0.0.0.0:* users:(("xhttp",pid=33,fd=3))
LISTEN 0 128 0.0.0.0:8080 0.0.0.0:* users:(("hcr-gamer",pid=98,fd=3))
LISTEN 0 128 0.0.0.0:17444 0.0.0.0:* users:(("xhttp",pid=99,fd=3))
SOCKETS
}
systemctl(){
  case "$* $1" in
    'show -p MainPID --value ssh.service show') echo 21 ;;
    'show -p MainPID --value hcr-server.service show') echo 431 ;;
    'show -p MainPID --value vps-btun-ssh-xhttp.service show') echo 33 ;;
    'show -p MainPID --value hcr-gamer.service show') echo 98 ;;
    'show -p ExecStart --value hcr-server.service show') echo ' hcr --target 127.0.0.1:22 --listen :80 ;' ;;
    'show -p ExecStart --value vps-btun-ssh-xhttp.service show') echo ' xhttp --target=127.0.0.1:22 --listen=127.0.0.1:17443 ;' ;;
    'show -p ExecStart --value hcr-gamer.service show') echo ' hcr --target 192.0.2.10:22 ;' ;;
    'is-active --quiet hcr-server.service is-active'|'is-active --quiet vps-btun-ssh-xhttp.service is-active'|
    'is-active --quiet hcr-gamer.service is-active') return 0 ;;
    *) return 1 ;;
  esac
}
vps_ssh_active_rows
'''.replace("is-active'|\n    '","is-active'|'"))
        self.assertIn("SSH direto · TCP 22",out)
        self.assertIn("HCR 2.0 · TCP 80",out)
        self.assertIn("TCP 17443 (local)",out)
        self.assertNotIn("8080",out)
        self.assertNotIn("17444",out)
