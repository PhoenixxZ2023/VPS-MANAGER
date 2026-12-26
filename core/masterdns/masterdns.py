#!/usr/bin/python3 -I
"""Módulo local do VPS-MANAGER. Nunca executa downloads ou altera o resolvedor do sistema."""
import os, sys, re, socket, subprocess, secrets, json, tempfile, time, fcntl
from shutil import get_terminal_size
from pathlib import Path
os.umask(0o077)
unit='lumex-masterdns.service'
root=Path('/etc/lumex-masterdns')
conf=root/'server.json'
secret=root/'secret'
binary=Path('/usr/local/lib/lumex-masterdns/server')
service=Path('/etc/systemd/system')/unit
def write(file,data,mode=0o600):
    file.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=file.parent,delete=False) as f:
        f.write(data);os.fchmod(f.fileno(),mode);f.flush();os.fsync(f.fileno())
    os.replace(f.name,file)
def ctl(*args,check=True):
    return subprocess.run(['systemctl',*args],check=check).returncode
def config(domain,port,method,ssh):
    if len(domain)>253 or '.' not in domain or not all(re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?',s) for s in domain.split('.')):
        raise ValueError('Domínio inválido.')
    if not (1<=port<=65535 and 0<=ssh<=65535 and method in (2,3,4,5)):raise ValueError('Confira as portas e o método.')
    return dict(PROTOCOL_TYPE='TCP' if ssh else 'SOCKS5',UDP_HOST='0.0.0.0',UDP_PORT=port,DOMAIN=[domain],
        FORWARD_IP='127.0.0.1',FORWARD_PORT=ssh or 22,DATA_ENCRYPTION_METHOD=method,LOG_LEVEL='WARN',
        ENCRYPTION_KEY_FILE='/run/credentials/'+unit+'/secret')
def service_text(c):
    deny='' if c['PROTOCOL_TYPE']=='TCP' else 'IPAddressDeny=localhost link-local 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 fc00::/7'
    return f"""[Unit]
Description=LumeX MasterDNS
After=network-online.target
StartLimitBurst=3
StartLimitIntervalSec=60
[Service]
DynamicUser=yes
RuntimeDirectory=lumex-masterdns
WorkingDirectory=/run/lumex-masterdns
LoadCredential=secret:{secret}
LoadCredential=server.json:{conf}
ExecStart={binary} -nowait -json %d/server.json
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
PrivateTmp=yes
ProtectHome=yes
ProtectSystem=strict
UMask=0077
{deny}
Restart=on-failure
RestartSec=5
[Install]
WantedBy=multi-user.target
"""
def generate(method):
    return secrets.token_hex({2:16,3:8,4:12,5:16}[method])
def confirm(text):
    return input(text+' [s/N] ').strip().lower()=='s'
def apply(c,rotate=False):
    if service.exists() and 'Description=LumeX MasterDNS' not in service.read_text():raise ValueError('Serviço já ocupado.')
    if c['PROTOCOL_TYPE']=='TCP':
        with socket.create_connection(('127.0.0.1',c['FORWARD_PORT']),timeout=3) as sock:
            if not sock.recv(255).startswith(b'SSH-'):raise ValueError('SSH local não identificado.')
    before={p:p.read_bytes() if p.exists() else None for p in (conf,secret,service)}
    active=ctl('is-active','--quiet',unit,check=False)==0
    if not active or not conf.exists() or json.loads(conf.read_text())['UDP_PORT']!=c['UDP_PORT']:
        with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:s.bind(('0.0.0.0',c['UDP_PORT']))
    try:
        if rotate or not secret.exists():write(secret,(generate(c['DATA_ENCRYPTION_METHOD'])+'\n').encode())
        write(conf,json.dumps(c).encode());write(service,service_text(c).encode(),0o644)
        ctl('daemon-reload');ctl('restart',unit);time.sleep(2);ctl('is-active','--quiet',unit);ctl('enable',unit)
    except (Exception,KeyboardInterrupt):
        ctl('stop',unit,check=False)
        for p,old in before.items():
            if old is not None:write(p,old,0o644 if p==service else 0o600)
            elif p.exists():p.unlink()
        ctl('daemon-reload',check=False)
        if active:ctl('start',unit,check=False)
        raise
    print('MasterDNS ativo. Confira a delegação DNS e a porta UDP no provedor.')
def number(label,default):
    return int(input(f'{label} [{default}] ').strip() or default)

MENU_OPTIONS = (
    (1, 'INSTALAR SSH'), (2, 'INSTALAR SOCKS5'), (3, 'DADOS DO APP'),
    (4, 'DOMÍNIO E PORTA'), (5, 'CRIPTOGRAFIA'), (6, 'NOVA CHAVE'),
    (7, 'STATUS'), (8, 'REINICIAR'), (9, 'LOGS'), (10, 'DESINSTALAR'),
    (11, 'PARAR'), (12, 'INICIAR'), (0, 'VOLTAR'),
)


def menu_screen(columns, use_color, theme="ciano"):
    # Repete a apresentação do tema Ciano sem depender dos scripts Bash.
    ciano, text, muted, bold, yellow, red, reset = (
        ('\033[1;38;5;80m', '\033[38;5;255m', '\033[38;5;109m',
         '\033[1m', '\033[1;93m', '\033[1;31m', '\033[0m')
        if use_color else ('',) * 7
    )
    choices = [
        (f'{yellow}[{red}{n:02d}{yellow}]{reset} . {bold}{text}{label}{reset}', len(label) + 7)
        for n, label in MENU_OPTIONS
    ]
    title = 'MASTERDNS LUMEX'
    names = {'ciano': 'CIANO', 'grade': 'GRADE', 'classico': 'CONSOLE CLÁSSICO'}
    header = 'VPS-MANAGER  /  ' + names.get(theme, names['ciano'])
    if use_color and theme in ('grade', 'classico'):
        ciano = '\033[1;35m' if theme == 'grade' else '\033[1;33m'
    prompt = 'Digite a opção:'
    if columns < 32 or theme != 'ciano':
        return '\n'.join([f'{ciano}{header}{reset}', f'{bold}{text}{title}{reset}',
                          *(f' {line}' for line, _ in choices)]), False, f'{ciano}VPS ›{reset}  {muted}{prompt}{reset} '

    width = min(columns - 1, 68)
    if width >= 55:
        prompt = 'Digite a opção e pressione Enter'
    footer = f'VPS ›  {prompt}'

    def border(left, right):
        return f'{ciano}{left}{"━" * (width - 2)}{right}{reset}'

    def row(content, visible):
        return f'{ciano}┃{reset} {content}{" " * (width - 4 - visible)} {ciano}┃{reset}'

    lines = [border('┏', '┓'), row(f'{ciano}{header}{reset}', len(header)),
             row(f'{bold}{text}{title}{reset}', len(title)), border('┣', '┫')]
    lines.extend(row(content, visible) for content, visible in choices)
    lines.extend([border('┣', '┫'),
                  row(f'{ciano}VPS ›{reset}  {muted}{prompt}{reset}', len(footer)),
                  border('┗', '┛')])
    return '\n'.join(lines), True, footer


def read_menu_option():
    terminal = sys.stdout.isatty() and os.environ.get('TERM', 'dumb') != 'dumb'
    screen, framed, prompt = menu_screen(get_terminal_size((48, 24)).columns,
                                         terminal and 'NO_COLOR' not in os.environ,
                                         os.environ.get('VMT_MASTERDNS_THEME', 'ciano'))
    print(screen)
    if not framed:
        return input(prompt)
    if terminal and sys.stdin.isatty():
        # Reposiciona o cursor no rodapé depois de desenhar a borda inferior.
        print(f'\033[2A\033[{len(prompt) + 4}G', end='', flush=True)
        try:
            return input()
        finally:
            print()
    return input()


def menu():
    if os.geteuid():sys.exit('Execute como root.')
    root.mkdir(mode=0o700,exist_ok=True)
    with open(root/'lock','w') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        while True:
            try:
                op=int(read_menu_option())
                if op==0:return
                if op in (1,2):
                    if conf.exists() and not confirm('Substituir esta instância e trocar a chave?'):continue
                    host=input('Domínio delegado: ').strip().lower()
                    port=number('Porta UDP',53)
                    ssh=number('Porta do SSH local',22) if op==1 else 0
                    if op==1 and ssh<1:raise ValueError('Porta SSH obrigatória.')
                    apply(config(host,port,5,ssh),True);continue
                if not conf.exists():print('Instale primeiro.');continue
                c=json.loads(conf.read_text())
                if op==3:
                    print('Modo',c['PROTOCOL_TYPE'],'• domínio',c['DOMAIN'][0],'• UDP',c['UDP_PORT'],'• método',c['DATA_ENCRYPTION_METHOD'])
                    if c['PROTOCOL_TYPE']=='TCP':
                        print('SSH local',c['FORWARD_PORT'])
                        for pub in Path('/etc/ssh').glob('ssh_host_*_key.pub'):subprocess.run(['ssh-keygen','-lf',str(pub)])
                    if confirm('Exibir chave na tela privada?'):print(secret.read_text().strip())
                elif op==4:
                    ssh=c['FORWARD_PORT'] if c['PROTOCOL_TYPE']=='TCP' else 0
                    apply(config(input('Domínio delegado: ').strip().lower() or c['DOMAIN'][0],number('Porta UDP',c['UDP_PORT']),c['DATA_ENCRYPTION_METHOD'],ssh))
                elif op in (5,6):
                    if op==5:
                        method=number('2 ChaCha20 / 3 AES128 / 4 AES192 / 5 AES256',5)
                        if method not in (2,3,4,5):raise ValueError('Método inválido.')
                        c['DATA_ENCRYPTION_METHOD']=method
                    if confirm('Trocar a chave e exigir atualização nos celulares?'):apply(c,True)
                elif op in (7,8,11,12):ctl('--no-pager',{7:'status',8:'restart',11:'stop',12:'start'}[op],unit,check=False)
                elif op==9:subprocess.run(['journalctl','-u',unit,'-n','40','--no-pager'])
                elif op==10 and confirm('Remover serviço, configuração e chave do MasterDNS LumeX?'):
                    ctl('disable','--now',unit)
                    for p in (secret,conf,service):
                        if p.exists():p.unlink()
                    ctl('daemon-reload')
            except (ValueError,OSError,subprocess.CalledProcessError) as e:print('Operação não concluída:',e)
if __name__=='__main__':
    os.environ["PATH"]="/usr/sbin:/usr/bin:/sbin:/bin"
    try:menu()
    except (KeyboardInterrupt,EOFError):pass
