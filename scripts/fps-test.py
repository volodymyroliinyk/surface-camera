import sys,os,time,importlib.util as u
sys.dont_write_bytecode=True
s=u.spec_from_file_location('b',os.path.expanduser('~/surface-camera/bridge/surface-camera-bridge.py')); b=u.module_from_spec(s); s.loader.exec_module(b)
p=b.start_capture(); os.set_blocking(p.stdout.fileno(),True)
t=time.time(); got=0; g0=None; buf=bytearray()
while time.time()-t<12:
    d=os.read(p.stdout.fileno(),b.SIZE)
    if not d: break
    got+=len(d); buf+=d; buf=buf[-2*b.SIZE:]
    if g0 is None and time.time()-t>4: g0,t0=got,time.time()
print('fps after settling %.1f'%((got-g0)/b.SIZE/(time.time()-t0)))
off=b.SIZE-(got-len(buf))%b.SIZE; off%=b.SIZE
f=buf[off:off+b.SIZE]; y=f[:b.W*b.H]; print('mean luma %.0f'%(sum(y)/len(y)))
b.stop_capture(p)
