import os
import pathlib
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
        result = subprocess.run(command, cwd=ROOT, input=inputs, text=True, capture_output=True,
                                timeout=10, env=env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        screens = result.stdout.split('\x1b[H\x1b[2J')
        self.assertIn('@@PROTOCOLS@@', screens[0])
        self.assertIn('BTUN COMPLETO 1.0.44', screens[1])
        self.assertNotIn('21. 🌐', screens[1])
        self.assertIn('╭', screens[1])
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
        for number, label, accent, horizontal, result_marker, other in (
            ('5', 'VER STATUS', '\x1b[1;96m', '━', 'status:dt-bhttp', '\x1b[1;95m'),
            ('6', 'VER LOGS', '\x1b[1;95m', '┄', 'logs:dt-xhttp', '\x1b[1;96m'),
        ):
            self.assertIn(f'{accent}{number}. {accent}{label}', screens[1])
            title = f'{accent}{number}. {label}'
            chosen = [screen for screen in screens if title in screen]
            self.assertTrue(any('ESCOLHA UM PERFIL' in screen for screen in chosen))
            self.assertTrue(any('RESULTADO:' + result_marker in screen for screen in chosen))
            for screen in chosen:
                self.assertIn(accent + '╭' + horizontal * 40 + '╮', screen)
                self.assertNotIn(other, screen)
        for screen in [s for s in screens if 'CONFIGURAR PERFIL / ALTERAR PORTA' in s
                       and 'ESCOLHA UM PERFIL' in s]:
            self.assertIn('╭' + '─' * 40 + '╮', screen)
        self.assertIn('@@PROTOCOLS@@', screens[-1])

    def test_eof_in_profile_picker_exits_cleanly(self):
        result = subprocess.run(['bash', '-c', SCRIPT], cwd=ROOT, input='21\n6\n',
                                text=True, capture_output=True, timeout=4)
        self.assertEqual(result.returncode, 0)
        self.assertIn('VOLTAR PARA BTUN COMPLETO', result.stdout)


if __name__ == '__main__':
    unittest.main()
