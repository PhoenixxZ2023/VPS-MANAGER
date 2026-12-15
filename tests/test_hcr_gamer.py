import hashlib
import pathlib
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
CORE = ROOT / 'core'
INSTALL = CORE / 'hcr-gamer/install.sh'
MENU = CORE / 'hcr-gamer/menu.sh'


class HcrGamerTests(unittest.TestCase):
    def shell(self, script, data=''):
        return subprocess.run(['bash', '-c', script], cwd=ROOT,
                              input=data, text=True, capture_output=True)

    def test_pinned_module_manifest(self):
        for filename in ('menu.sh', 'update/menu'):
            manifest = (ROOT / filename).read_text()
            for name in ('menu_protocolos.sh', 'hcr-gamer/install.sh', 'hcr-gamer/menu.sh'):
                digest = hashlib.sha256((CORE / name).read_bytes()).hexdigest()
                self.assertIn(f'{digest} {name}', manifest)

    def test_dispatch_and_return_to_protocols(self):
        out = self.shell('''
          declare -A T TP
          clear() { :; }
          source core/menu_protocolos.sh
          source core/hcr-gamer/install.sh
          source core/hcr-gamer/menu.sh
          menu_instaladores
        ''', '20\n0\n0\n')
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn('[20] . HCR GAMER', out.stdout)
        self.assertIn('VPS-MANAGER  /  PROTOCOLOS', out.stdout)
        self.assertIn('PORTA:', out.stdout)

    def test_unit_is_local_and_least_privilege(self):
        for port in (80, 18882):
            out = self.shell(f'source core/hcr-gamer/install.sh; hcr_gamer_unit {port}')
            self.assertEqual(out.returncode, 0, out.stderr)
            self.assertIn(f'--listen 127.0.0.1:{port} --target 127.0.0.1:22', out.stdout)
            self.assertIn('/etc/vps-manager/hcr-gamer/hcr-gamer', out.stdout)
            for directive in ('DynamicUser=yes', 'NoNewPrivileges=yes',
                              'IPAddressDeny=any', 'IPAddressAllow=localhost'):
                self.assertIn(directive, out.stdout)
            self.assertEqual('CAP_NET_BIND_SERVICE' in out.stdout, port < 1024)
        for port in ('79', '65536', '00080', '80; echo injected'):
            out = self.shell(f'source core/hcr-gamer/install.sh; hcr_gamer_unit "{port}"')
            self.assertNotEqual(out.returncode, 0)
            self.assertNotIn('injected', out.stdout)

    def test_busy_port_and_lookup_failure(self):
        for simulated in ('printf "already used"', 'return 1'):
            out = self.shell(f'''source core/hcr-gamer/install.sh
               ss() {{ {simulated}; }}
               hcr_gamer_port_free 18882''')
            self.assertNotEqual(out.returncode, 0)


if __name__ == '__main__':
    unittest.main()
