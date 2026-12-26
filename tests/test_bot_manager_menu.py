import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
BOT = ROOT / "core/xray/botvpsmanager.sh"
THEME = ROOT / "core/menu_theme.sh"


class BotMenu(unittest.TestCase):
    def test_theme_and_choices_preserve_actions_and_status(self):
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            theme = tmp / 'theme.sh'
            code = THEME.read_text().replace('/etc/vps-manager', td)
            theme.write_text(code)
            bot = tmp / 'bot.sh'
            source = BOT.read_text()
            source = '\n'.join(s for s in source.split('\n') if not s.startswith('[ "${EUID:-'))
            source = source.replace('UNIT="/etc/systemd/system/botxray.service"', 'UNIT="' + str(tmp / 'bot.service') + '"')
            head = 'while true; do\n    bot_menu_screen'
            self.assertEqual(source.count(head), 1)
            source = source.replace(head, '''func_install_bot() { echo TEST-INSTALL; }
func_start_bot() { echo TEST-START; }
func_stop_bot() { echo TEST-STOP; }
func_view_logs() { echo TEST-LOGS; }
systemctl() { [[ $* == 'is-active --quiet botxray' && ${FIXTURE_ACTIVE:-0} == 1 ]]; }
'''+head)
            bot.write_text(source)
            for mode, width in (('ciano', 32), ('ciano', 48), ('grade', 100), ('classico', 48)):
                with self.subTest(mode=mode, width=width):
                    (tmp / 'manager-theme').write_text(mode + '\n')
                    out = subprocess.run(['bash', bot, 'no-package', 'no-provision', 'no-accounts', theme],
                                         text=True, input='01\n02\n03\n04\n00\n',
                                         capture_output=True, timeout=5,
                                         env={**os.environ, 'TERM':'dumb', 'COLUMNS':str(width)})
                    self.assertEqual(out.returncode, 0, out.stderr)
                    self.assertIn('NÃO INSTALADO', out.stdout)
                    for label in ('[01] .', '[02] .', '[03] .', '[04] .', '[00] .',
                                  'VPS ›', 'TEST-INSTALL', 'TEST-START', 'TEST-STOP', 'TEST-LOGS'):
                        self.assertIn(label, out.stdout)
                    self.assertEqual('┏' in out.stdout, mode == 'ciano')
            (tmp / 'bot.service').touch()
            out = subprocess.run(['bash', bot, '', '', '', theme], text=True, input='00\n',
                                 capture_output=True, timeout=5,
                                 env={**os.environ, 'TERM':'dumb','FIXTURE_ACTIVE':'1'})
            self.assertEqual(out.returncode, 0, out.stderr)
            self.assertIn('ATIVO E RODANDO', out.stdout)
            self.assertNotIn('TEST-START', out.stdout)


if __name__ == '__main__':
    unittest.main()
