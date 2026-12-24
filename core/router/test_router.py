import asyncio as a,ssl,socket,struct
import router as g
host='127.0.0.1'
def port():
    with socket.socket() as s:s.bind((host,0));return s.getsockname()[1]
class Echo(a.DatagramProtocol):
    def connection_made(self,t):self.t=t
    def datagram_received(self,d,addr):self.t.sendto(d[:2]+bytes([128])+d[3:],addr)
async def test():
    async def respond(r,w):
        x=await r.read(65536);w.write(x);await w.drain();w.close()
    ports=[port() for _ in range(5)]
    h,t,d,b,u=ports
    upstream=await a.start_server(respond,host,b)
    loop=a.get_running_loop()
    udp,_=await loop.create_datagram_endpoint(Echo,local_addr=(host,u))
    routes=[dict(kind=k,port=p,name='test.example',target=v) for k,p,v in [('http',h,b),('tls',t,b),('dns',d,u)]]
    c=dict(bind=host,routes=routes)
    for bad in [dict(routes[0]),dict(routes[0],name='other.test',target=d)]:
        try:g.validate(dict(c,routes=routes+[bad]));raise AssertionError()
        except ValueError:pass
    assert g.pick([routes[2],dict(routes[2],name='x.test.example',target=11)],'a.x.test.example',True)==11
    g.check(c);listeners=await g.start(c)
    try:g.check(c);raise AssertionError()
    except OSError:pass
    async def tcp(p,raw):
        r,w=await a.open_connection(host,p)
        w.write(raw);await w.drain();out=await r.read(65536);w.close();return out
    raw=b'GET / HTTP/1.1\r\nHost: test.example\r\n\r\n'
    assert await tcp(h,raw)==raw
    assert await tcp(h,raw.replace(b'test.',b'bad.'))==b''
    buf=ssl.MemoryBIO()
    ob=ssl.create_default_context().wrap_bio(ssl.MemoryBIO(),buf,server_hostname='test.example')
    try:ob.do_handshake()
    except ssl.SSLWantReadError:pass
    hello=buf.read();assert await tcp(t,hello)==hello
    q=bytes.fromhex('232301000001000000000000')+b'\x01a\x04test\x07example\0\0\x10\0\1'
    ans=q[:2]+bytes([128])+q[3:]
    with socket.socket(2,2) as s:
        s.setblocking(False);s.sendto(q,(host,d));assert await loop.sock_recv(s,1024)==ans
    size=struct.pack('!H',len(q));assert await tcp(d,size+q)==size+ans
    for obj in listeners+[upstream,udp]:obj.close()
    print('HTTP + TLS SNI + DNS UDP/TCP + rejeição de nomes e conflitos OK')
a.run(a.wait_for(test(),10))
