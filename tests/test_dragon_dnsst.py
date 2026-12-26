import hashlib
import os
import tempfile
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
RUN = ROOT / 'core/dragon-dnsst/run.sh'


class DragonDnsst(unittest.TestCase):
    def run_service(self, **env):
        return subprocess.run(['bash', RUN], env={'PATH': os.defpath, **env},
                              capture_output=True, text=True, check=False)

    def test_rejects_invalid_settings_before_touching_engine(self):
        for settings, message in (
            ({}, 'domínio'),
            ({'DRAGON_DOMAIN': 't..example.test'}, 'domínio'),
            ({'DRAGON_DOMAIN': 't.example.test', 'DRAGON_PORT': '53'}, '1024'),
            ({'DRAGON_DOMAIN': 't.example.test', 'DRAGON_SSH_PORT': '22 -a'}, 'OpenSSH'),
            ({'DRAGON_DOMAIN': 't.example.test'}, 'Credenciais'),
        ):
            with self.subTest(settings=settings):
                result = self.run_service(**settings)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(message, result.stderr)

    def test_fixed_target_and_engine_checksum_with_fake_engine(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            engine = root / 'fake-engine'
            engine.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
            engine.chmod(0o755)
            (root / 'server.key').write_text('synthetic fixture')
            pin = root / 'engine.sha256'
            pin.write_text(hashlib.sha256(engine.read_bytes()).hexdigest() + '\n')
            runner = root / 'run.sh'
            runner.write_text(RUN.read_text()
                              .replace('/usr/local/libexec/dragon-dnsst/dnstt-server', str(engine))
                              .replace('/etc/dragon-dnsst/engine.sha256', str(pin)))
            env = dict(PATH=os.defpath, DRAGON_DOMAIN='t.example.test',
                       CREDENTIALS_DIRECTORY=td, DRAGON_PORT='55353', DRAGON_SSH_PORT='2222')
            result = subprocess.run(['bash', runner], env=env, text=True,
                                    capture_output=True, check=False)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.splitlines(),
                             ['-ns', 't.example.test', '-udp', '127.0.0.1:55353',
                              '-privkey-file', str(root / 'server.key'),
                              '-target', '127.0.0.1:2222', '-mode', 'standard'])
            pin.write_text('0' * 64 + '\n')
            rejected = subprocess.run(['bash', runner], env=env, text=True,
                                      capture_output=True, check=False)
            self.assertNotEqual(rejected.returncode, 0)
            self.assertEqual(rejected.stdout, '')

    def test_unit_has_no_external_dns_listener_or_socks_destination(self):
        unit = (RUN.parent / 'dragon-dnsst.service').read_text()
        script = RUN.read_text()
        self.assertIn('DynamicUser=yes', unit)
        self.assertIn('IPAddressAllow=localhost', unit)
        self.assertIn('LoadCredential=server.key:', unit)
        self.assertIn('-udp "127.0.0.1:$port"', script)
        self.assertIn('-target "127.0.0.1:$ssh_port"', script)
        self.assertNotIn('-socks5', script)
