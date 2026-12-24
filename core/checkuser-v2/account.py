#!/usr/bin/python3
"""Consulta local de dados administrativos. A autenticação do túnel é independente."""
import argparse
import datetime as dt
import fcntl
import hashlib
import http.server
import json
import os
from pathlib import Path
import re
import secrets
import tempfile

DB = Path('/etc/lumex-checkuser-v2/accounts.json')
MODES = "DTPROTO_TCP V2RAY VLESS VMESS TROJAN SHADOWSOCKS WIREGUARD HYSTERIA1 HYSTERIA2 UDP_CUSTOM OVPN_PROXY OVPN_SSL OVPN_TCP OVPN_UDP OVPN_WS OVPN_WSS MASTERDNS_SOCKS5".split()


def records():
    return json.loads(DB.read_text()) if DB.is_file() else {}


def issue(rows, mode, profile, username, expires, limit, plan):
    if mode not in MODES or not re.fullmatch(r'[A-Za-z0-9_.-]{1,96}', profile):
        raise ValueError('Modo ou ID inválido')
    if not re.fullmatch(r'[A-Za-z0-9_.-]{1,32}', username):
        raise ValueError('Usuário inválido')
    if limit is not None and not 1 <= limit <= 65535:
        raise ValueError('Limite inválido')
    if len(plan) > 48 or not plan.isprintable():
        raise ValueError('Plano inválido')
    if expires:
        expires = dt.date.fromisoformat(expires).isoformat()
    token = secrets.token_urlsafe(32)
    key = '/'.join((mode, profile, username))
    rows[key] = dict(mode=mode, profile=profile, username=username, expiration_date=expires,
                     plan=plan, limit_connections=limit, digest=hashlib.sha256(token.encode()).hexdigest())
    return token


def lookup(rows, auth, profile, mode):
    if not re.fullmatch('Bearer [A-Za-z0-9_-]{43}', auth):
        return
    digest = hashlib.sha256(auth[7:].encode()).hexdigest()
    for item in rows.values():
        if not secrets.compare_digest(item['digest'], digest):
            continue
        if profile != item['profile'] or mode != item['mode']:
            return
        result = item.copy()
        del result['digest']
        expires = result['expiration_date']
        days = max(0, (dt.date.fromisoformat(expires) - dt.datetime.now(dt.timezone.utc).date()).days) if expires else None
        return dict(result, schema=1, status='ok', expiration_days=days, expired=days == 0)


class Handler(http.server.BaseHTTPRequestHandler):
    timeout = 5

    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.path != '/v2/account':
            self.send_error(404)
            return
        try:
            item = lookup(records(), self.headers.get('Authorization', ''),
                          self.headers.get('X-LumeX-Profile'), self.headers.get('X-LumeX-Mode'))
        except (OSError, ValueError, TypeError, KeyError):
            self.send_error(503)
            return
        data = (json.dumps(item or {}, ensure_ascii=False, separators=(',', ':')) + '\n').encode()
        self.send_response(200 if item else 403)
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest='action', required=True)
    sub.add_parser('serve')
    sub.add_parser('listar')
    add = sub.add_parser('emitir')
    add.add_argument('modo', choices=MODES)
    add.add_argument('perfil')
    add.add_argument('usuario')
    add.add_argument('--vence')
    add.add_argument('--limite', type=int)
    add.add_argument('--plano', default='')
    sub.add_parser('revogar').add_argument('registro')
    args = parser.parse_args()
    if args.action == 'serve':
        http.server.HTTPServer(('127.0.0.1', 18444), Handler).serve_forever()
        return
    if os.geteuid():
        parser.error('Execute como administrador')
    with (DB.parent / '.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        rows = records()
        if args.action == 'listar':
            for key, row in rows.items():
                print(key, row['expiration_date'], row['limit_connections'], row['plan'])
            return
        if args.action == 'emitir':
            try:
                token = issue(rows, args.modo, args.perfil, args.usuario, args.vence or None, args.limite, args.plano)
            except ValueError as error:
                parser.error(str(error))
        elif rows.pop(args.registro, None) is None:
            parser.error('Registro inexistente')
        with tempfile.NamedTemporaryFile(mode='w', dir=DB.parent, delete=False) as out:
            json.dump(rows, out)
            out.flush()
            os.fsync(out.fileno())
            os.fchown(out.fileno(), 0, DB.parent.stat().st_gid)
            os.fchmod(out.fileno(), 0o640)
        os.replace(out.name, DB)
        if args.action == 'emitir':
            print('Código individual (guarde agora):', token)
        else:
            print('Revogado')


if __name__ == '__main__':
    main()
