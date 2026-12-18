import os
import pathlib
import re
import shutil
import shlex
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = """
declare -A T TP
clear(){ echo '@@PROTOCOLS@@'; }
source core/menu_protocolos.sh
source core/btun-stack/install.sh
source core/btun-stack/menu.sh
btun_stack_owned_dir(){ return 1; }
btun_stack_manage(){ printf 'RESULTADO:%s:%s\\n' "$1" "$2"; }
btun_stack_prepare(){ echo 'RESULTADO:instalar'; }
btun_stack_configure(){ printf 'RESULTADO:config:%s:%s\\n' "$1" "$2"; }
btun_stack_remove(){ echo 'RESULTADO:remover'; }
menu_instaladores
"""


class BtunMenu(unittest.TestCase):
    @unittest.skipUnless(shutil.which('script'), 'terminal util-linux indisponível')
    def test_terminal_screens_have_separate_actions_and_back_navigation(self):
        command = ['script', '-qec', 'bash -c ' + shlex.quote(SCRIPT), '/dev/null']
        inputs = '21\n1\n\n2\n1\n80\n22\n\n3\n2\n\n4\n3\n\n5\n4\n\n6\n5\n\n6\n0\n8\n\n0\n0\n'
        env = os.environ.copy()
        env.pop('NO_COLOR', None)
        env['TERM'] = 'xterm'
        env['COLUMNS'] = '70'
        result = subprocess.run(command, cwd=ROOT, input=inputs, text=True, capture_output=True,
                                timeout=10, env=env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        screens = result.stdout.split('\x1b[H\x1b[2J')
        self.assertIn('@@PROTOCOLS@@', screens[0])
        self.assertIn('BTUN COMPLETO 1.0.44', screens[1])
        self.assertNotIn('21. 🌐', screens[1])
        self.assertIn('┏', screens[1])
        self.assertEqual(result.stdout.count('@@PROTOCOLS@@'), 2)
        for action in ('instalar', 'config:ssh-bhttp:80', 'start:ssh-xhttp',
                       'stop:core', 'status:dt-bhttp', 'logs:dt-xhttp', 'remover'):
            screen, = [s for s in screens if 'RESULTADO:'+action in s]
            self.assertNotIn('ESCOLHA UM PERFIL', screen)
            self.assertIn('ENTER PARA VOLTAR', screen)
            self.assertIn('BTUN COMPLETO 1.0.44', screen)
        for screen in [s for s in screens if 'ESCOLHA UM PERFIL' in s]:
            self.assertNotIn('RESULTADO:', screen)
            self.assertNotIn('21. 🌐', screen)
        plain_menu = re.sub(r'\x1b\[[0-9;]*m', '', screens[1])
        self.assertIn('[05] . VER STATUS', plain_menu)
        self.assertIn('[06] . VER LOGS', plain_menu)
        for screen in [s for s in screens if 'ESCOLHA UM PERFIL' in s]:
            self.assertIn('┏', screen)
            self.assertIn('┛', screen)
        # A saída da ação continua separada e mantém o estilo de status e logs.
        for accent, horizontal, result_marker in (
            ('\x1b[1;96m', '━', 'status:dt-bhttp'),
            ('\x1b[1;95m', '┄', 'logs:dt-xhttp'),
        ):
            screen, = [s for s in screens if 'RESULTADO:' + result_marker in s]
            self.assertIn(accent + '╭' + horizontal * 40 + '╮', screen)
        self.assertIn('@@PROTOCOLS@@', screens[-1])

    def test_menu_lists_only_ports_owned_by_active_services(self):
        mocks = """
btun_stack_owned_dir(){ return 0; }
btun_stack_owned_unit(){ [[ "$1" != dt-xhttp ]]; }
systemctl(){
    [[ "$1" == show ]] || return 1
    case "${!#}" in
        vps-btun-ssh-bhttp.service) printf 'MainPID=81\\nActiveState=active\\n';;
        vps-btun-ssh-xhttp.service) printf 'ActiveState=inactive\\nMainPID=0\\n';;
        vps-btun-core.service) printf 'ActiveState=active\\nMainPID=23\\n';;
        vps-btun-dt-bhttp.service) printf 'ActiveState=active\\nMainPID=55\\n';;
        *) return 1;;
    esac
}
ss(){
    [[ "$*" == "-H -ltnp" ]] || return 1
    cat <<'SOCKETS'
LISTEN 0 128 0.0.0.0:9999 0.0.0.0:* users:(("outro",pid=810,fd=3))
LISTEN 0 128 0.0.0.0:9998 0.0.0.0:* users:(("outro",pid=550,fd=3))
LISTEN 0 128 0.0.0.0:18080 0.0.0.0:* users:(("bhttp",pid=81,fd=3))
LISTEN 0 128 127.0.0.1:17300 0.0.0.0:* users:(("core",pid=23,fd=3))
SOCKETS
}
"""
        script = SCRIPT.replace('menu_instaladores', mocks + '\nmenu_instaladores')
        result = subprocess.run(['bash', '-c', script], cwd=ROOT, input='21\n0\n0\n',
                                text=True, capture_output=True, timeout=4)
        self.assertEqual(result.returncode, 0, result.stderr)
        for row in ('BHTTP PARA SSH: ATIVO · TCP 18080', 'SSH_XHTTP (TLS): PARADO',
                    'DTPROTO TCP: ATIVO · TCP 17300 LOCAL', 'LXPROTO BHTTP: PORTA INCERTA',
                    'LXPROTO XHTTP (TLS): SEM CONFIG.'):
            self.assertIn(row, result.stdout)
        self.assertNotIn('9999', result.stdout)
        self.assertNotIn('9998', result.stdout)

    def test_dt_bhttp_menu_selects_local_or_external_on_tcp_80(self):
        script = SCRIPT.replace(
            "menu_instaladores\n",
            """btun_stack_configure(){ printf 'CONFIG:%s:%s:%s\\n' "$1" "$2" "$6"; }
menu_instaladores
""",
        )
        result = subprocess.run(
            ['bash', '-c', script], cwd=ROOT, input='21\n2\n4\n\n\n\n2\n4\n\ns\n\n0\n0\n',
            text=True, capture_output=True, timeout=4,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('LXPROTO BHTTP (LOCAL / REDE)', result.stdout)
        self.assertIn('LXPROTO XHTTP (TLS)', result.stdout)
        self.assertNotRegex(result.stdout, r'DTPROTO (BHTTP|XHTTP)')
        self.assertIn('CONFIG:dt-bhttp:80:local', result.stdout)
        self.assertIn('CONFIG:dt-bhttp:80:external', result.stdout)

    def test_eof_in_profile_picker_exits_cleanly(self):
        result = subprocess.run(['bash', '-c', SCRIPT], cwd=ROOT, input='21\n6\n',
                                text=True, capture_output=True, timeout=4)
        self.assertEqual(result.returncode, 0)
        self.assertIn('VOLTAR PARA BTUN COMPLETO', result.stdout)


if __name__ == '__main__':
    unittest.main()
