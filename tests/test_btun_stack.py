import hashlib
import pathlib
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
MOD = 'source core/btun-stack/routing.sh; source core/btun-stack/install.sh; source core/btun-stack/menu.sh; btun_stack_paths; '


class BtunStack(unittest.TestCase):
    def shell(self, script, stdin=''):
        return subprocess.run(['bash', '-c', MOD + script], cwd=ROOT, input=stdin,
                              text=True, capture_output=True, check=False)

    def test_dispatch_and_pins(self):
        out = self.shell('declare -A T TP; clear(){ :; }; source core/menu_protocolos.sh; menu_instaladores', '21\n0\n0\n')
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertIn('BTUN COMPLETO 1.0.44', out.stdout)
        self.assertIn('18.', out.stdout)
        for name in ('menu_protocolos.sh', 'btun-stack/install.sh', 'btun-stack/menu.sh', 'btun-stack/routing.sh'):
            digest = hashlib.sha256((ROOT / 'core' / name).read_bytes()).hexdigest()
            for bootstrap in ('menu.sh', 'update/menu'):
                self.assertIn(f'{digest} {name}', (ROOT / bootstrap).read_text())

    def test_different_targets_tls_and_private_raw_modes(self):
        fixtures = {
            'ssh-bhttp 80 22': ('0.0.0.0:80', '127.0.0.1:22', 'CAP_NET_BIND_SERVICE'),
            'ssh-xhttp 17443 22 /etc/tls/cert /etc/tls/key': (
                '0.0.0.0:17443', '127.0.0.1:22', 'LoadCredential=key.pem:/etc/tls/key'),
            'core 17300': ('127.0.0.1:17300', '--udp-listen=', '--auth=pam', '/dev/net/tun'),
            'dt-bhttp 17081': ('127.0.0.1:17081', '127.0.0.1:17300', 'vps-btun-routing.service'),
            'dt-xhttp 17444 22 /etc/tls/cert /etc/tls/key': (
                '0.0.0.0:17444', '127.0.0.1:17300', '--tls-cert=%d/cert.pem'),
        }
        for spec, expect in fixtures.items():
            out = self.shell(f'btun_stack_render_unit {spec}')
            self.assertEqual(out.returncode, 0, out.stderr)
            self.assertTrue(all(part in out.stdout for part in expect), out.stdout)
            self.assertNotIn('btun-bhttp2.service', out.stdout)
            self.assertNotIn('--auth=allow', out.stdout)
        self.assertNotEqual(self.shell('btun_stack_render_unit ssh-xhttp 443').returncode, 0)
        self.assertNotEqual(self.shell('btun_stack_render_unit dt-bhttp 17300').returncode, 0)
        self.assertNotEqual(self.shell('btun_stack_render_unit core 18000').returncode, 0)

    def test_routing_does_not_change_global_policy(self):
        out = self.shell('btun_stack_render_routing')
        self.assertEqual(out.returncode, 0)
        self.assertIn('iifname "$tun" drop', out.stdout)
        self.assertIn('169.254.0.0/16', out.stdout)
        self.assertIn('delete table ip "$table"', out.stdout)
        self.assertNotIn('sysctl -w', out.stdout)
        self.assertNotIn('flush ruleset', out.stdout)
        syntax = subprocess.run(['bash', '-n'], input=out.stdout, text=True)
        self.assertEqual(syntax.returncode, 0)

    def test_refuses_busy_port_and_unrecognized_zip(self):
        self.assertNotEqual(self.shell('ss(){ echo ocupado; }; btun_stack_check_port 80').returncode, 0)
        self.assertNotEqual(self.shell('btun_stack_extract /etc/os-release /tmp').returncode, 0)

    def test_routing_unit_has_coupled_core_and_pam_restricts_system_users(self):
        unit = self.shell('btun_stack_render_routing_unit').stdout
        pam = self.shell('btun_stack_render_pam').stdout
        self.assertIn('BindsTo=vps-btun-core.service', unit)
        self.assertIn('uid >= 1000', pam)
        self.assertIn('@include common-account', pam)


if __name__ == '__main__':
    unittest.main()
