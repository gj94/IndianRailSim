"""Starts the game under a small debugger and says where it crashes (Windows, 64-bit Python).

    <64-bit python> tools/crash_catch.py <name> --exe=<TrainGame.exe> [--times=10] [--keep] [--cwd=<folder>]
        [--at=<text in the log>] [--for=<seconds>] [--env=NAME=VALUE ...] -- <game flags>

Each time: a new profile and an empty driver cache (as tools/first_start_probe.py --fresh
--no-driver-cache; --keep uses the first one again; the debugger goes on when the log has --at and
the game is stopped --for seconds later), then a wait for the game's own end. On an
unhandled exception it writes .local/fs/<name>-<n>.crash.txt (the thread and its name, the
registers, module+offset for every return address on its stack, the same for every other
thread) and a minidump beside it, and stops the series. The release engine has no symbols:
offsets are the same for every start of the same TrainGame.exe.
Reads and stops only the processes it started.
"""
import ctypes as C, ctypes.wintypes as W, os, sys, time, subprocess, shutil, threading
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'.local','fs')
k=C.WinDLL('kernel32',use_last_error=True);ps=C.WinDLL('psapi');dh=C.WinDLL('dbghelp')
class REC(C.Structure):pass
REC._fields_=[('code',W.DWORD),('flags',W.DWORD),('rec',C.c_void_p),('addr',C.c_uint64),('n',W.DWORD),('info',C.c_uint64*15)]
class EXC(C.Structure):_fields_=[('rec',REC),('first',W.DWORD)]
class U(C.Union):_fields_=[('exc',EXC),('pad',C.c_ubyte*160)]
class EV(C.Structure):_fields_=[('code',W.DWORD),('pid',W.DWORD),('tid',W.DWORD),('u',U)]
class M128(C.Structure):_fields_=[('l',C.c_uint64),('h',C.c_uint64)]
REGS=['rax','rcx','rdx','rbx','rsp','rbp','rsi','rdi']+['r%d'%i for i in range(8,16)]+['rip']
class CTX(C.Structure):
    _fields_=[('home',C.c_uint64*6),('flags',W.DWORD),('mx',W.DWORD),('seg',W.WORD*6),('efl',W.DWORD),('dr',C.c_uint64*6)]+[(r,C.c_uint64) for r in REGS]+[('rest',C.c_ubyte*976)]
class MI(C.Structure):_fields_=[('base',C.c_void_p),('size',W.DWORD),('entry',C.c_void_p)]
class TE(C.Structure):_fields_=[('dwSize',W.DWORD),('u',W.DWORD),('tid',W.DWORD),('pid',W.DWORD),('a',W.LONG),('b',W.LONG),('f',W.DWORD)]
k.OpenProcess.restype=k.OpenThread.restype=k.CreateToolhelp32Snapshot.restype=k.CreateFileW.restype=W.HANDLE
k.GetThreadContext.argtypes=[W.HANDLE,C.c_void_p];k.CloseHandle.argtypes=[W.HANDLE]
k.GetThreadDescription.argtypes=[W.HANDLE,C.POINTER(C.c_wchar_p)]
k.ReadProcessMemory.argtypes=[W.HANDLE,C.c_uint64,C.c_void_p,C.c_size_t,C.c_void_p]
k.Thread32First.argtypes=k.Thread32Next.argtypes=[W.HANDLE,C.c_void_p]
k.CreateFileW.argtypes=[W.LPCWSTR,W.DWORD,W.DWORD,C.c_void_p,W.DWORD,W.DWORD,W.HANDLE]
ps.EnumProcessModulesEx.argtypes=[W.HANDLE,C.c_void_p,W.DWORD,C.c_void_p,W.DWORD]
ps.GetModuleBaseNameW.argtypes=[W.HANDLE,C.c_void_p,C.c_wchar_p,W.DWORD]
ps.GetModuleInformation.argtypes=[W.HANDLE,C.c_void_p,C.c_void_p,W.DWORD]
dh.MiniDumpWriteDump.argtypes=[W.HANDLE,W.DWORD,W.HANDLE,W.DWORD,C.c_void_p,C.c_void_p,C.c_void_p]
def modules(h):
    a=(C.c_void_p*1024)();need=W.DWORD();ps.EnumProcessModulesEx(h,a,C.sizeof(a),C.byref(need),3);out=[]
    for m in a[:need.value//8]:
        i=MI();n=C.create_unicode_buffer(260)
        if m and ps.GetModuleInformation(h,m,C.byref(i),C.sizeof(i)):ps.GetModuleBaseNameW(h,m,n,260);out.append((i.base,i.base+i.size,n.value))
    return out
def where(mods,a):
    for lo,hi,n in mods:
        if lo<=a<hi:return '%s+%x'%(n,a-lo)
def threads(pid):
    s=k.CreateToolhelp32Snapshot(4,0);e=TE();e.dwSize=C.sizeof(e);out=[];ok=k.Thread32First(s,C.byref(e))
    while ok:
        if e.pid==pid:out.append(e.tid)
        ok=k.Thread32Next(s,C.byref(e))
    k.CloseHandle(s);return out
def stack(h,mods,tid,deep):
    t=k.OpenThread(0x1FFFFF,False,tid);n=C.c_wchar_p();k.GetThreadDescription(t,C.byref(n))
    raw=(C.c_ubyte*(C.sizeof(CTX)+16))();adr=(C.addressof(raw)+15)&~15;c=CTX.from_address(adr);c.flags=0x10000B
    if not k.GetThreadContext(t,adr):k.CloseHandle(t);return 'thread %d: no context'%tid
    mem=(C.c_uint64*deep)();got=C.c_size_t();k.ReadProcessMemory(h,c.rsp,mem,deep*8,C.byref(got))
    rows=[x for x in (where(mods,v) for v in mem[:got.value//8]) if x]
    text='thread %d "%s" at %s\n'%(tid,n.value or '',where(mods,c.rip) or hex(c.rip))
    if deep>1024:text+='  '+' '.join('%s=%x'%(r,getattr(c,r)) for r in REGS)+'\n'
    k.CloseHandle(t);return text+'  '+'\n  '.join(rows)
def run(name,exe,cwd,env,game,log,at,kill):
    p=subprocess.Popen([exe,'--resolution','1920x1080','--']+game,env=env,stdout=log,stderr=subprocess.STDOUT,cwd=cwd)
    # A start takes four times as long with a debugger on it: it goes on when the log says so.
    while at:
        time.sleep(.05)
        if p.poll() is not None:return 'exit %d before the debugger was on'%p.returncode,None
        with open(os.path.join(OUT,name+'.log'),encoding='utf-8',errors='ignore') as f:
            if at in f.read():break
    if not k.DebugActiveProcess(p.pid):p.kill();raise SystemExit('cannot attach: %d'%C.get_last_error())
    k.DebugSetProcessKillOnExit(True);h=W.HANDLE(k.OpenProcess(0x1F0FFF,False,p.pid));ev=EV();began=time.time();first={}
    while True:
        if kill and time.time()-began>kill:k.TerminateProcess(h,0);kill=0
        if not k.WaitForDebugEvent(C.byref(ev),1000):
            if time.time()-began>400:p.kill();return 'took too long',None
            continue
        go=0x00010002
        if ev.code==1:
            r=ev.u.exc.rec
            if r.code in (0x80000003,0x4000001F):pass
            elif ev.u.exc.first:first[(r.code,r.addr)]=first.get((r.code,r.addr),0)+1;go=0x80010001
            else:
                mods=modules(h);path=os.path.join(OUT,name+'.crash.txt')
                with open(path,'w',encoding='utf-8') as f:
                    f.write('exception %x at %s, info %s, %.1f s after the start\n\n'%(r.code,where(mods,r.addr) or hex(r.addr),[hex(x) for x in r.info[:r.n]],time.time()-began))
                    f.write(stack(h,mods,ev.tid,8192)+'\n\n--- the others\n')
                    for t in threads(p.pid):
                        if t!=ev.tid:f.write(stack(h,mods,t,600)+'\n')
                d=k.CreateFileW(os.path.join(OUT,name+'.dmp'),0x40000000,0,None,2,0,None)
                dh.MiniDumpWriteDump(h,p.pid,d,0x1|0x40|0x1000,None,None,None);k.CloseHandle(d)
                k.TerminateProcess(h,1);go=0x80010001
                k.ContinueDebugEvent(ev.pid,ev.tid,go);p.wait();return 'crashed',path
        elif ev.code in (3,6):
            f=C.cast(ev.u.pad,C.POINTER(C.c_void_p))[0]
            if f:k.CloseHandle(f)
        elif ev.code==5:
            k.ContinueDebugEvent(ev.pid,ev.tid,go);p.wait();return 'exit %d'%p.returncode,None
        k.ContinueDebugEvent(ev.pid,ev.tid,go)
if __name__=='__main__':
    cut=sys.argv.index('--') if '--' in sys.argv else len(sys.argv);opt=sys.argv[1:cut];game=sys.argv[cut+1:];name=opt[0]
    val=lambda n,d:next((a.split('=',1)[1] for a in opt if a.startswith(n+'=')),d)
    exe=val('--exe','');cwd=val('--cwd',os.path.dirname(exe))
    for i in range(int(val('--times','10'))):
        one='%s-%d'%(name,i);data=os.path.join(OUT,'profile-'+name)
        if '--keep' not in opt and os.path.isdir(data):shutil.rmtree(data,ignore_errors=True)
        env=dict(os.environ);env['APPDATA']=os.path.join(data,'Roaming');env['USERPROFILE']=os.path.join(data,'home');env['LOCALAPPDATA']=os.path.join(data,'home','AppData','Local');env['GODOT_MCP_PORT']='6625'
        for a in ('APPDATA','LOCALAPPDATA'):os.makedirs(env[a],exist_ok=True)
        for a in opt:
            if a.startswith('--env='):n,v=a[6:].split('=',1);env[n]=v
        t=time.time()
        with open(os.path.join(OUT,one+'.log'),'w') as log:said,path=run(one,exe,cwd,env,game+['--dev-shot='+os.path.join(OUT,one+'.png')],log,val('--at',''),float(val('--for','0')))
        print(one,said,'after %.0f s'%(time.time()-t),path or '',flush=True)
        if path:break
