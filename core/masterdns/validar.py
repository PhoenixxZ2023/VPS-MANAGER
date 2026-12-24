import tempfile,os,subprocess
from pathlib import Path
import masterdns as m
def verify():
    binary=Path('bin/masterdns-amd64').resolve()
    with tempfile.TemporaryDirectory() as d:
        m.root=Path(d)
        m.binary=binary
        m.conf=m.root/'config'
        m.service=m.root/m.unit
        m.secret=m.root/'key'
        m.ctl=lambda *args,**options:1 if args[0]=='is-active' else 0
        m.time.sleep=lambda n:None
        def free():
            with m.socket.socket(m.socket.AF_INET,m.socket.SOCK_DGRAM) as s:
                s.bind(('0.0.0.0',0))
                return s.getsockname()[1]
        c=m.config('dns.example.test',free(),5,0)
        m.apply(c)
        before=[p.read_bytes() for p in [m.conf,m.service,m.secret]]
        assert len(m.secret.read_text().strip())==32
        assert m.secret.stat().st_mode & 0o777==0o600
        subprocess.run(['systemd-analyze','verify',str(m.service)],check=True)
        def failed(*args,**options):
            if args[0]=='restart':raise subprocess.CalledProcessError(1,'test')
            return 1
        m.ctl=failed
        try:m.apply(m.config('dns.example.test',free(),3,0),True)
        except subprocess.CalledProcessError:pass
        else:raise AssertionError()
        assert before==[p.read_bytes() for p in [m.conf,m.service,m.secret]]
        assert m.config('ssh.example.test',53,5,22)['PROTOCOL_TYPE']=='TCP'
        for domain in ('bad/zone','invalid','a..com'):
            try:m.config(domain,53,5,22)
            except ValueError:continue
            raise AssertionError()
        print('Simulação do serviço e restauração OK')
if __name__=='__main__':verify()
