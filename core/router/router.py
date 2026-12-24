#!/usr/bin/env python3
"""LumeX 6.2.0. Explicit named routes to local services only."""
import asyncio as aio,contextlib,datetime,ipaddress,json,os,re,socket,ssl,struct,sys
from pathlib import Path

def domain(x):
    if not isinstance(x,str) or len(x)>253 or '.' not in x or not all(re.fullmatch('[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?',p) for p in x.split('.')):
        raise ValueError('Domínio inválido. Use minúsculas e sem ponto final.')
    return x

def validate(c):
    ipaddress.IPv4Address(c['bind'])
    if not isinstance(c['routes'],list) or not 1<=len(c['routes'])<=128:raise ValueError('Use 1 a 128 rotas')
    ports=set();names=set()
    for r in c['routes']:
        p,k,n,b=r['port'],r['kind'],domain(r['name']),r['target']
        if k not in ('dns','http','tls') or any(type(x)!=int or not 1<=x<=65535 for x in (p,b)):raise ValueError('Tipo ou porta inválida')
        if (p,n) in names or any(old==p and t!=k for old,t in ports):raise ValueError('Conflito de porta ou nome')
        names.add((p,n));ports.add((p,k))
    if any(r['target'] in dict(ports) for r in c['routes']):raise ValueError('Destino aponta para porta de entrada')
    return ports

def pick(routes,name,dns=False):
    s=name.lower().rstrip('.')
    matches=[r for r in routes if s==r['name'] or (dns and s.endswith('.'+r['name']))]
    if not matches:raise ValueError('Sem rota')
    return max(matches,key=lambda x:len(x['name']))['target']

def qname(data):
    if len(data)<17 or len(data)>4096 or data[2]&248 or data[4:6]!=b'\0\1':raise ValueError()
    i=12;parts=[]
    while i<len(data) and data[i]:
        n=data[i];i+=1
        if n>63 or i+n>len(data) or i+n>266 or b'.' in data[i:i+n]:raise ValueError()
        parts.append(data[i:i+n].decode('ascii'));i+=n
    if i+5>len(data) or not parts:raise ValueError()
    return '.'.join(parts)
async def lookup(routes,data):
    port=pick(routes,qname(data),True)
    loop=aio.get_running_loop()
    with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
        s.setblocking(False);s.connect(('127.0.0.1',port))
        await loop.sock_sendall(s,data)
        ans=await aio.wait_for(loop.sock_recv(s,65535),3)
        if len(ans)<12 or ans[:2]!=data[:2] or not ans[2]&128:raise ValueError()
        return ans
class DNS(aio.DatagramProtocol):
    def __init__(self,routes):self.routes=routes;self.jobs=set()
    def connection_made(self,t):self.t=t
    def datagram_received(self,d,a):
        if len(self.jobs)>=256:return
        j=aio.create_task(self.reply(d,a));self.jobs.add(j);j.add_done_callback(self.jobs.discard)
    async def reply(self,d,a):
        with contextlib.suppress(ValueError,OSError,aio.TimeoutError):
            self.t.sendto(await lookup(self.routes,d),a)

async def detect(reader,kind):
    if kind=='http':
        h=await reader.readuntil(b'\r\n\r\n')
        hosts=[v.split(b':',1)[1].strip() for v in h.split(b'\r\n')[1:] if v.lower().startswith(b'host:')]
        if len(hosts)!=1 or len(h)>16384:raise ValueError()
        return hosts[0].split(b':')[0].decode('ascii'),h
    ctx=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    names=[]
    def take(obj,sni,ctx):
        if sni:names.append(sni)
        return ssl.ALERT_DESCRIPTION_UNRECOGNIZED_NAME
    ctx.sni_callback=take
    buf=ssl.MemoryBIO();obj=ctx.wrap_bio(buf,ssl.MemoryBIO(),server_side=True)
    raw=b''
    while len(raw)<32768:
        h=await reader.readexactly(5);size=int.from_bytes(h[3:],'big')
        if h[0]!=22 or size>16384 or not size:raise ValueError()
        record=h+await reader.readexactly(size);raw+=record;buf.write(record)
        try:obj.do_handshake()
        except ssl.SSLWantReadError:continue
        except ssl.SSLError:
            if names:return names[0],raw
            raise
    raise ValueError()
async def pipe(r,w):
    while True:
        data=await aio.wait_for(r.read(65536),600)
        if not data:
            if w.can_write_eof():w.write_eof()
            return
        w.write(data);await aio.wait_for(w.drain(),30)

clients=set()
async def client(r,w,kind,routes):
    t=aio.current_task();peer=None;tasks=[]
    if len(clients)>=256:w.close();return
    clients.add(t)
    try:
        if kind=='dns':
            for _ in range(128):
                n=int.from_bytes(await aio.wait_for(r.readexactly(2),10),'big')
                if n>4096:break
                ans=await lookup(routes,await aio.wait_for(r.readexactly(n),5))
                w.write(struct.pack('!H',len(ans))+ans);await aio.wait_for(w.drain(),5)
        else:
            name,raw=await aio.wait_for(detect(r,kind),6)
            pr,peer=await aio.wait_for(aio.open_connection('127.0.0.1',pick(routes,name)),5)
            peer.write(raw);await peer.drain()
            tasks=[aio.create_task(pipe(r,peer)),aio.create_task(pipe(pr,w))]
            await aio.gather(*tasks)
    except (OSError,ValueError,EOFError,aio.TimeoutError,aio.LimitOverrunError):pass
    finally:
        for job in tasks:job.cancel()
        if peer:peer.close()
        w.close();clients.discard(t)

async def start(c):
    ports=validate(c);handles=[]
    try:
        for port,kind in sorted(ports):
            routes=[x for x in c['routes'] if x['port']==port]
            handles.append(await aio.start_server(lambda r,w,k=kind,z=routes:client(r,w,k,z),c['bind'],port,limit=32768))
            if kind=='dns':
                u,_=await aio.get_running_loop().create_datagram_endpoint(lambda:DNS(routes),local_addr=(c['bind'],port))
                handles.append(u)
        return handles
    except BaseException:
        for h in handles:h.close()
        raise
async def run(c):
    listeners=await start(c)
    try:await aio.Event().wait()
    finally:
        for h in listeners:h.close()

def report(c):
    validate(c);out=[]
    for r in c['routes']:
        with socket.socket(2,2 if r['kind']=='dns' else 1) as s:
            s.settimeout(1)
            if r['kind']=='dns':
                try:s.bind(('127.0.0.1',r['target']));status='UDP sem escuta detectada'
                except OSError:status='Porta UDP ocupada • confirmar resposta DNS'
            else:status='TCP aberto' if s.connect_ex(('127.0.0.1',r['target']))==0 else 'TCP sem resposta'
        out.append(dict(r,status=status))
    return dict(format='lumex-router-1',time=datetime.datetime.now(datetime.timezone.utc).isoformat(),routes=out)
def check(c):
    for port,k in validate(c):
        for typ in ([1,2] if k=='dns' else [1]):
            with socket.socket(2,typ) as s:
                if typ==1:s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
                s.bind((c['bind'],port))
                if typ==1:s.listen()
    print('Portas disponíveis. Nenhum serviço alterado.')

if __name__=='__main__':
    op=sys.argv[1];c=json.loads(Path(sys.argv[2]).read_text())
    if op=='run':aio.run(run(c))
    elif op=='check':check(c)
    elif op=='validate':validate(c)
    elif op=='report':print(json.dumps(report(c),ensure_ascii=False,indent=2))
