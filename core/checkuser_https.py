#!/usr/bin/env python3
"""Publica somente as duas rotas do CheckUser no Nginx do LumeX."""
import fcntl
import hashlib
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import time

PANEL = Path('/etc/nginx/sites-enabled/lumex-panel-https')
CONF = Path('/etc/nginx/conf.d/lumex-checkuser-2053.conf')
MARK = b'# VPS-MANAGER CheckUser HTTPS 2053 '
ROUTES = (('/v1/checkuser', 18443, 401), ('/v2/account', 18444, 403))


def run(*cmd):
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, text=True, timeout=30)
    if proc.returncode:
        raise RuntimeError('Falha ao executar ' + ' '.join(cmd[:2]))
    return proc.stdout


def detect(text):
    clean = re.sub(r'#[^\n]*', '', text)
    if len(re.findall(r'(?m)^\s*server\s*\{', clean)) != 1 or not re.search(
            r'(?m)^\s*listen\s+(?:0\.0\.0\.0:)?443\s+[^;]*\bssl\b', clean):
        raise ValueError('É necessário um único bloco HTTPS do painel na porta 443.')

    def one(name):
        matches = re.findall(r'(?m)^\s*' + name + r'\s+([^;]+);', clean)
        if len(matches) != 1:
            raise ValueError('Configuração ausente ou ambígua em ' + name)
        return matches[0].strip().strip('"')

    host = one('server_name').lower()
    if len(host) > 253 or '.' not in host or not all(
            re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?', part)
            for part in host.split('.')):
        raise ValueError('O painel precisa de um domínio único e válido.')
    cert, key = one('ssl_certificate'), one('ssl_certificate_key')
    for path in (cert, key):
        if not re.fullmatch(r'/[a-zA-Z0-9_./-]+', path) or '..' in Path(path).parts:
            raise ValueError('Caminho de certificado incompatível.')
    return host, cert, key


def render(host, cert, key):
    body = f'''server {{
    listen 2053 ssl;
    server_name {host};
    ssl_certificate {cert};
    ssl_certificate_key {key};
    ssl_protocols TLSv1.2 TLSv1.3;
    access_log off;
    client_max_body_size 1k;
    if ($host != "{host}") {{ return 404; }}
    if ($args != "") {{ return 400; }}
    proxy_pass_request_headers off;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Host localhost;
    proxy_set_header Authorization $http_authorization;
    proxy_set_header X-LumeX-Profile $http_x_lumex_profile;
    proxy_set_header X-LumeX-Mode $http_x_lumex_mode;
    proxy_cache off;
    proxy_connect_timeout 2s;
    proxy_read_timeout 5s;
    add_header Cache-Control "no-store" always;
    location / {{ return 404; }}
'''
    for path, port, _ in ROUTES:
        body += f'''    location = {path} {{
        limit_except GET {{ deny all; }}
        proxy_pass http://127.0.0.1:{port};
    }}
'''
    data = (body + '}\n').encode()
    return MARK + hashlib.sha256(data).hexdigest().encode() + b'\n' + data


def verify(host, port, path, expected):
    args = ['curl', '-q', '--noproxy', '*', '-sS', '--max-time', '4', '-o', '/dev/null', '-w', '%{http_code}']
    if host:
        args.extend(['--resolve', f'{host}:{port}:127.0.0.1', f'https://{host}:{port}{path}'])
    else:
        args.append(f'http://127.0.0.1:{port}{path}')
    if run(*args) != str(expected):
        raise RuntimeError(f'Resposta inesperada na porta {port} em {path}.')


def check(host):
    verify(host, 443, '/readyz', 204)
    for path, _, expected in ROUTES:
        verify(host, 2053, path, expected)
    verify(host, 2053, '/', 404)


def write(data):
    if data is None:
        CONF.unlink(missing_ok=True)
        return
    with tempfile.NamedTemporaryFile(dir=CONF.parent, delete=False) as tmp:
        tmp.write(data)
        tmp.flush()
        os.fsync(tmp.fileno())
        os.fchmod(tmp.fileno(), 0o644)
    os.replace(tmp.name, CONF)


def reload_nginx():
    run('nginx', '-t')
    run('systemctl', 'reload', 'nginx')


def apply():
    host, cert, key = detect(PANEL.read_text())
    print('Domínio do painel • ' + host, flush=True)
    if not all(Path(p).is_file() for p in (cert, key)):
        raise ValueError('Certificado ou chave do painel ausente.')
    if CONF.is_symlink() or (CONF.exists() and not CONF.is_file()):
        raise ValueError('Destino externo preservado.')
    old = CONF.read_bytes() if CONF.exists() else None
    if old is not None:
        header, _, body = old.partition(b'\n')
        if header != MARK + hashlib.sha256(body).hexdigest().encode():
            raise ValueError('Arquivo externo ou modificado. Nenhuma alteração.')
    run('systemctl', 'is-active', '--quiet', 'nginx')
    run("systemctl", "is-active", "--quiet", "lumex-lxproto-checkuser.service")
    run("systemctl", "is-active", "--quiet", "lumex-checkuser-v2.service")
    config = run('nginx', '-T')
    if not re.search(r'(?m)^\s*include\s+/etc/nginx/conf\.d/\*\.conf\s*;', config):
        raise ValueError('O Nginx não inclui conf.d/*.conf.')
    count = len(re.findall(r'(?m)^\s*listen\s+(?:[^;\s]+:)?2053(?=[;\s])', config))
    if count > int(old is not None):
        raise ValueError('A porta 2053 já está configurada no Nginx. Configuração preservada.')
    if old is None and run('ss', '-H', '-lnt', 'sport = :2053').strip():
        raise ValueError('Porta 2053 ocupada. Nenhum serviço foi interrompido.')
    verify(host, 443, '/readyz', 204)
    for path, port, expected in ROUTES:
        verify(None, port, path, expected)
    new = render(host, cert, key)
    if new == old:
        try:
            check(host)
            return host
        except RuntimeError:
            pass
    try:
        write(new)
        reload_nginx()
        for i in range(8):
            time.sleep(0.4)
            try:
                check(host)
                return host
            except RuntimeError:
                if i == 7:
                    raise
    except BaseException:
        write(old)
        print('Configuração anterior restaurada. Validando Nginx...', file=sys.stderr)
        reload_nginx()
        raise


def interrupt(*_):
    raise InterruptedError('Operação interrompida.')


if __name__ == '__main__':
    try:
        if os.geteuid():
            raise ValueError('Execute menussh como root.')
        os.environ['PATH'] = '/usr/sbin:/usr/bin:/sbin:/bin'
        for sig in (signal.SIGHUP, signal.SIGTERM, signal.SIGINT):
            signal.signal(sig, interrupt)
        with open('/run/lock/lumex-checkuser-https.lock', 'a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            domain = apply()
        print('HTTPS VALIDADO LOCALMENTE • URLs PARA O PAINEL')
        for route, _, _ in ROUTES:
            print(f'https://{domain}:2053{route}')
        print('O firewall e as regras do provedor foram preservados.')
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
