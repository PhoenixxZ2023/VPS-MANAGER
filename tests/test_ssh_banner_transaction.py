import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class SSHBannerTransactionTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.cfg = self.tmp / 'sshd_config'
        self.banner = self.tmp / 'banner_cliente123.net'
        self.base = self.tmp / 'issue.net'
        self.base.write_text('Bem-vindo\n')
        self.original = 'Port 22\nPasswordAuthentication no\n'
        self.cfg.write_text(self.original)
        self.cfg.chmod(0o640)
        self.log = self.tmp / 'calls'
        self.log.touch()

    def run_change(self, action='set', name='cliente123', *, reject=False, reload_fail=False, real=False):
        return subprocess.run(
            ['bash', '-c', r'''
source core/menu_ssh_create.sh
sshd() {
    printf 'check %s\n' "$3" >> "$LOG"
    if [[ $3 != "$CFG" ]]; then
        cmp -s "$CFG" "$ORIGINAL" || return 2
        [[ $REJECT == 0 ]] || return 3
    fi
    if [[ $REAL == 1 ]]; then command sshd "$@"; else return 0; fi
}
systemctl() {
    printf '%s\n' "$*" >> "$LOG"
    [[ $1 == reload && $RELOAD_FAIL == 0 ]]
}
vps_ssh_banner_change "$@"
''', 'banner-test', action, name, '2027-01-31', '30', '1',
             str(self.cfg), str(self.tmp), str(self.base)], cwd=ROOT,
            env={**os.environ, 'LOG': str(self.log), 'CFG': str(self.cfg),
                 'ORIGINAL': str(self._snapshot()), 'REJECT': str(int(reject)),
                 'REAL': str(int(real)), 'RELOAD_FAIL': str(int(reload_fail))},
            capture_output=True, text=True, check=False)

    def _snapshot(self):
        path = self.tmp / 'original'
        path.write_bytes(self.cfg.read_bytes())
        return path

    def test_empty_and_invalid_user_do_not_touch_live_config(self):
        for name in ('', ' ', '*', '!root', 'client,user', 'client user', '../client', 'x\nMatch all'):
            with self.subTest(name=name):
                self.assertNotEqual(self.run_change(name=name).returncode, 0)
        self.assertEqual(self.cfg.read_text(), self.original)
        self.assertEqual(self.log.read_text(), '')
        self.assertFalse(self.banner.exists())

    def test_invalid_staged_config_is_rejected_before_publication(self):
        self.assertNotEqual(self.run_change(reject=True).returncode, 0)
        self.assertEqual(self.cfg.read_text(), self.original)
        self.assertFalse(self.banner.exists())
        self.assertNotIn('reload', self.log.read_text())

    def test_reload_failure_rolls_back_configuration_and_never_restarts(self):
        self.assertNotEqual(self.run_change(reload_fail=True).returncode, 0)
        self.assertEqual(self.cfg.read_text(), self.original)
        self.assertEqual(self.cfg.stat().st_mode & 0o777, 0o640)
        self.assertNotIn('restart', self.log.read_text())

    def test_set_is_idempotent_and_exact_removal_preserves_other_match_rules(self):
        expected = self.original + f'\nMatch User cliente123\nBanner {self.banner}\n'
        for _ in range(2):
            result = self.run_change()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(self.cfg.read_text(), expected)
        self.assertEqual(self.log.read_text().count('reload'), 1)
        self.assertIn('Bem-vindo', self.banner.read_text())
        rest = '    AllowTcpForwarding no\n\nMatch User cliente1234\n    Banner none\n'
        self.cfg.write_text(expected + rest)
        self.assertEqual(self.run_change('remove').returncode, 0)
        self.assertEqual(self.cfg.read_text(), self.original + '\nMatch User cliente123\n' + rest)
        self.assertFalse(self.banner.exists())

    def test_remove_manager_only_banner_keeps_next_match_scoped(self):
        rest = 'Match User outro123\n    AllowTcpForwarding no\n'
        self.cfg.write_text(self.original + f'Match User cliente123\n    Banner {self.banner}\n' + rest)
        self.assertEqual(self.run_change('remove').returncode, 0)
        self.assertEqual(self.cfg.read_text(), self.original + rest)

    def test_both_entrypoints_use_the_same_pinned_module(self):
        for name in ('menu.sh', 'update/menu'):
            text = (ROOT / name).read_text()
            self.assertNotIn('generar_banner_usuario', text)
            for module in ('menu_ssh_create.sh', 'menu_ssh_admin.sh'):
                digest = hashlib.sha256((ROOT / 'core' / module).read_bytes()).hexdigest()
                self.assertIn(digest + ' ' + module + '\n', text)

    @unittest.skipUnless(shutil.which('sshd') and shutil.which('ssh-keygen'), 'OpenSSH unavailable')
    def test_passes_real_openssh_parser(self):
        key = self.tmp / 'host_key'
        subprocess.run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(key)], check=True)
        self.cfg.write_text(self.original + f'HostKey {key}\n')
        checked = subprocess.run(['sshd', '-t', '-f', str(self.cfg)], capture_output=True, text=True)
        if 'Missing privilege separation directory' in checked.stderr:
            self.skipTest(checked.stderr.strip())
        self.assertEqual(checked.returncode, 0, checked.stderr)
        result = self.run_change(real=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        result = subprocess.run(['sshd', '-T', '-f', str(self.cfg),
                                 '-C', 'user=cliente123,host=localhost,addr=127.0.0.1'],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('banner ' + str(self.banner), result.stdout)


if __name__ == '__main__':
    unittest.main()
