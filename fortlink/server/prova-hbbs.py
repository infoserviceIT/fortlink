# Prova completa di un hbbs FortLink in locale: PC registrati via UDP, TCP cifrato e WebSocket,
# permessi imposti dal tecnico, limiti e riflessione UDP.
# Serve: pip install pynacl websockets grpcio-tools, e nella cartella corrente
#   python3 -m grpc_tools.protoc -I<libs/hbb_common/protos> --python_out=. rendezvous.proto
# Uso: python3 prova-hbbs.py <percorso hbbs> <porta libera, es. 32116>
import asyncio,os,subprocess,sys,shutil,struct,base64,socket
import rendezvous_pb2 as R, websockets
from nacl.public import PrivateKey,PublicKey,Box
from nacl.secret import SecretBox
from nacl.signing import VerifyKey
from nacl.bindings import crypto_box
BIN,P=sys.argv[1],int(sys.argv[2]); D=f'/tmp/prova-hbbs-{P}'; shutil.rmtree(D,ignore_errors=True); os.makedirs(D)
res=[]
def ck(n,ok,extra=''): res.append(ok); print(('OK   ' if ok else 'FAIL ')+n,extra)
def frame(b):
    n=len(b)
    if n<=0x3f: return bytes([n<<2])+b
    if n<=0x3fff: return struct.pack('<H',n<<2|1)+b
    return struct.pack('<I',n<<2|2)[:3]+b
class T:
    k=None
    async def open(s,kx=False):
        s.r,s.w=await asyncio.open_connection('127.0.0.1',P)
        if kx:
            m=await s.recv(5); assert m.HasField('key_exchange')
            pk=VerifyKey(PK).verify(m.key_exchange.keys[0]); me=PrivateKey.generate(); key=os.urandom(32)
            c=crypto_box(key,bytes(24),pk,bytes(me))
            r=R.RendezvousMessage(); r.key_exchange.keys.extend([bytes(me.public_key),c]); await s.send(r)
            s.k=SecretBox(key); s.i=s.o=0
        return s
    async def raw(s,t=4):
        async def f():
            a=(await s.r.readexactly(1))[0]; h=(a&3)+1; rest=await s.r.readexactly(h-1); n=int.from_bytes(bytes([a])+rest,'little')>>2
            return await s.r.readexactly(n)
        return await asyncio.wait_for(f(),t)
    async def recv(s,t=4):
        while 1:
            b=await s.raw(t)
            if not b: await s.sendraw(b''); continue
            if s.k: s.i+=1; b=s.k.decrypt(b,s.i.to_bytes(8,'little')+bytes(16))
            m=R.RendezvousMessage(); m.ParseFromString(b); return m
    async def sendraw(s,b): s.w.write(frame(b)); await s.w.drain()
    async def send(s,m):
        b=m.SerializeToString()
        if s.k: s.o+=1; b=s.k.encrypt(b,s.o.to_bytes(8,'little')+bytes(16)).ciphertext
        await s.sendraw(b)
class W:
    async def open(s): s.c=await websockets.connect(f'ws://127.0.0.1:{P+2}',additional_headers={'X-Real-IP':'127.0.0.1'}); return s
    async def recv(s,t=4):
        while 1:
            b=await asyncio.wait_for(s.c.recv(),t)
            if not b: await s.c.send(b''); continue
            m=R.RendezvousMessage(); m.ParseFromString(b); return m
    async def send(s,m): await s.c.send(m.SerializeToString())
class U:
    async def open(s):
        s.s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.s.setblocking(False); s.s.connect(('127.0.0.1',P)); return s
    async def recv(s,t=4):
        b=await asyncio.wait_for(asyncio.get_running_loop().sock_recv(s.s,65535),t); m=R.RendezvousMessage(); m.ParseFromString(b); return m
    async def send(s,m): s.s.send(m.SerializeToString())
def reg(id):
    m=R.RendezvousMessage(); m.register_pk.id=id; m.register_pk.uuid=id.encode()[:16]; m.register_pk.pk=b'k'*32; return m
async def relay(host,id,name):
    c=await T().open(); m=R.RendezvousMessage(); q=m.request_relay; q.id=id; q.uuid='e4c181d0-41c7-4ae6-8ef0-36581b6b2b12'; q.token='segreto'; q.switch_code='sw'
    q.control_permissions.permissions=0xffff; q.controlled_context.conn_audit_ref='finto'; await c.send(m)
    g=(await host.recv()).request_relay
    ck(f'{name}: richiesta relay arriva',g.uuid==q.uuid and g.switch_code=='sw')
    ck(f'{name}: permessi, audit e token tolti',not g.HasField('control_permissions') and not g.HasField('controlled_context') and not g.token, f'(permessi ricevuti: {g.control_permissions.permissions if g.HasField("control_permissions") else "nessuno"})')
    r=R.RendezvousMessage(); r.relay_response.uuid=q.uuid; r.relay_response.socket_addr=g.socket_addr; r.relay_response.relay_server='x'; r.relay_response.id=id
    h=await T().open(); await h.send(r); a=await c.recv(); ck(f'{name}: risposta relay torna al tecnico',a.relay_response.uuid==q.uuid)
async def punch(host,id,name):
    c=await T().open(); m=R.RendezvousMessage(); q=m.punch_hole_request; q.id=id; q.licence_key=base64.b64encode(PK).decode(); await c.send(m)
    g=await host.recv(); ck(f'{name}: richiesta diretta arriva',g.WhichOneof('union') in('punch_hole','fetch_local_addr'),g.WhichOneof('union'))
async def main():
    u=await U().open(); await u.send(reg('udppc001')); ck('registrazione UDP',(await u.recv()).register_pk_response.result==0)
    m=R.RendezvousMessage(); m.register_peer.id='udppc001'; await u.send(m); ck('register_peer UDP',(await u.recv()).HasField('register_peer_response'))
    t=await T().open(True); await t.send(reg('tcppc001')); ck('registrazione TCP cifrata',(await t.recv()).register_pk_response.result==0)
    w=await W().open(); await w.send(reg('wspc0001')); ck('registrazione WebSocket',(await w.recv()).register_pk_response.result==0)
    o=await W().open(); m=R.RendezvousMessage(); m.online_request.id='x'; m.online_request.peers.extend(['udppc001','tcppc001','wspc0001','assente1']); await o.send(m)
    st=(await o.recv()).online_response.states; ck('stato online via WebSocket',st[0]==0b11100000,bin(st[0]))
    for h,i,n in((u,'udppc001','UDP'),(t,'tcppc001','TCP'),(w,'wspc0001','WS')): await relay(h,i,n); await punch(h,i,n)
    for L,exp in((253,0),(254,None)):
        x=await T().open(); await x.send(reg('a'*L)); r=(await x.recv()).register_pk_response.result; ck(f'ID di {L} caratteri {"accettato" if exp==0 else "rifiutato"} via TCP',(r==0)==(exp==0),str(r))
    c=await T().open(); m=R.RendezvousMessage(); m.request_relay.id='tcppc001'; m.request_relay.uuid='\r\nPING\r\n'; await c.send(m)
    try: g=await t.recv(1.5); ck('uuid relay con a capo scartato',False)
    except asyncio.TimeoutError: ck('uuid relay con a capo scartato',True)
    v=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); v.bind(('127.0.0.1',0)); v.settimeout(1.5)
    import ipaddress,time
    def mangle(ip,port):
        tm=int(time.time()*1e6)&0xffffffff; n=int.from_bytes(ipaddress.ip_address(ip).packed,'little'); x=((n+tm)<<49)|(tm<<17)|(port+(tm&0xffff)); return x.to_bytes(16,'little').rstrip(b'\0')
    m=R.RendezvousMessage(); m.punch_hole_sent.id='udppc001'; m.punch_hole_sent.socket_addr=mangle('127.0.0.1',v.getsockname()[1]); await u.send(m)
    try: v.recv(9999); ck('riflessione UDP bloccata',False)
    except TimeoutError: ck('riflessione UDP bloccata',True)
    print('attendo 65 s: PC TCP e WebSocket devono restare online'); 
    async def keep(h):
        try:
            while 1: await h.recv(100)
        except Exception as e: print('chiuso',repr(e))
    ks=[asyncio.create_task(keep(h)) for h in(t,w)]; await asyncio.sleep(65)
    o=await W().open(); m=R.RendezvousMessage(); m.online_request.id='x'; m.online_request.peers.extend(['tcppc001','wspc0001']); await o.send(m)
    st=(await o.recv()).online_response.states; ck('ancora online dopo 65 s',st[0]==0b11000000,bin(st[0])); [k.cancel() for k in ks]
    t.w.close(); await asyncio.sleep(1); o=await W().open(); await o.send(m); st=(await o.recv()).online_response.states; ck('offline subito alla chiusura',st[0]==0b01000000,bin(st[0]))
p=subprocess.Popen([BIN,'-p',str(P),'-k','_'],cwd=D,stdout=open(D+'/log','w'),stderr=subprocess.STDOUT)
try:
    import time; time.sleep(4); PK=base64.b64decode(open(D+'/id_ed25519.pub').read()); asyncio.run(main())
finally: p.terminate()
print(sum(res),'/',len(res)); sys.exit(0 if all(res) else 1)
