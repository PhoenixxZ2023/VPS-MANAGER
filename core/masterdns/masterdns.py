#!/usr/bin/python3 -I
"""Módulo local do VPS-MANAGER. Nunca executa downloads ou altera o resolvedor do sistema."""
import os, sys, re, socket, subprocess, secrets, json, tempfile, time, fcntl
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
def menu():
    if os.geteuid():sys.exit('Execute como root.')
    root.mkdir(mode=0o700,exist_ok=True)
    with open(root/'lock','w') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        while True:
            print('\033[1;36m╔══════════ MASTERDNS LUMEX ══════════╗\n [01] INSTALAR SSH   [02] INSTALAR SOCKS5\n [03] DADOS DO APP   [04] DOMÍNIO E PORTA\n [05] CRIPTOGRAFIA   [06] NOVA CHAVE\n [07] STATUS         [08] REINICIAR\n [09] LOGS           [10] DESINSTALAR\n [11] PARAR          [12] INICIAR\n [00] VOLTAR\n╚═════════════════════════════════════╝\033[0m')
            try:
                op=int(input('Opção: '))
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
