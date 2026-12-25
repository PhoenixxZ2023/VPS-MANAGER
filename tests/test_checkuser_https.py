import hashlib
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('https_cu', ROOT/'core/checkuser_https.py')
cu = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cu)


class Https(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.file = self.base/'cu.conf'
        self.panel = self.base/'panel'
        self.cert = self.base/'cert.pem'
        self.key = self.base/'key.pem'
        self.key.touch()
        self.cert.touch()
        self.panel.write_text(f"""server {{
 listen 443 ssl;
 server_name vpn.example.net;
 ssl_certificate {self.cert};
 ssl_certificate_key {self.key};
}}""")
        self.calls=[]
        self.occupied=False
        def command(*args):
            self.calls.append(args)
            if args[0]=='ss' and self.occupied:
                return 'LISTEN'
            if args[:2]==('nginx','-T'):
                return 'include /etc/nginx/conf.d/*.conf;'
            return ''
        for item in (patch.object(cu,'CONF',self.file), patch.object(cu,'PANEL',self.panel),
                     patch.object(cu,'run',command),patch.object(cu,'verify'),patch.object(cu.time,'sleep')):
            item.start()
            self.addCleanup(item.stop)

    def test_success_repeat(self):
        self.assertEqual(cu.apply(),'vpn.example.net')
        contents=self.file.read_text()
        self.assertIn('listen 2053 ssl;',contents)
        self.assertNotIn('listen 443',contents)
        self.assertIn('location = /v1/checkuser',contents)
        self.assertIn('location = /v2/account',contents)
        cu.apply()
        self.assertEqual(self.calls.count(('systemctl','reload','nginx')),1)

    def test_revert_new(self):
        with patch.object(cu,'check',side_effect=RuntimeError('failed')), self.assertRaises(RuntimeError):
            cu.apply()
        self.assertFalse(self.file.exists())
        self.assertEqual(self.calls.count(('systemctl','reload','nginx')),2)

    def test_revert_old(self):
        old=cu.render('old.example.net','/file','/key')
        self.file.write_bytes(old)
        with patch.object(cu,'reload_nginx',side_effect=[RuntimeError('invalid'),None]), self.assertRaises(RuntimeError):
            cu.apply()
        self.assertEqual(self.file.read_bytes(),old)

    def test_conflict(self):
        self.occupied=True
        with self.assertRaises(ValueError): cu.apply()
        self.assertFalse(self.file.exists())
        self.file.write_text('other')
        with self.assertRaises(ValueError): cu.apply()
        self.assertEqual(self.file.read_text(),'other')

    def test_ambiguous(self):
        for name in ['*.example.net','a.example.net b.example.net','bad$host.org']:
            with self.assertRaises(ValueError): cu.detect(self.panel.read_text().replace('vpn.example.net',name))

    def test_pins(self):
        for filename in ['menu.sh','update/menu']:
            text=(ROOT/filename).read_text()
            self.assertIn(hashlib.sha256((ROOT/'core/checkuser_https.py').read_bytes()).hexdigest()+' checkuser_https.py',text)

    def test_numbers(self):
        script=r"""
source core/menu_theme.sh
source core/menu_lumex_checkuser.sh
for f in vmt_init vmt_submenu_open vmt_submenu_title vmt_group vmt_prompt vmt_after_box_input; do eval "$f() { :; }"; done
for n in {01..17};do vps_cu_choose_mode modo <<<"$n" || exit 2;echo "$modo";done
! vps_cu_choose_mode modo <<<00
"""
        modes=(ROOT/'core/checkuser-v2/account.py').read_text().split('MODES = "')[1].split('"')[0].split()
        self.assertEqual(subprocess.check_output(['bash','-c',script],cwd=ROOT,text=True).splitlines(),modes)
