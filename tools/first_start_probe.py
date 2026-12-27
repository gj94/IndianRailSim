"""Times a start of the game and says what the process was doing, second by second.

    <64-bit python> tools/first_start_probe.py <name> [--fresh] [--no-driver-cache] [--exe=<TrainGame.exe>] [--project=<folder>]
        [--seconds=20] [--env=NAME=VALUE ...] [-- <game flags>]

--fresh            an empty profile (APPDATA under .local/fs/<name>); without it the profile of
                   the run of the same name is used again, a later start
--no-driver-cache  the graphics driver keeps its own compiled pipelines under the local
                   application data folder: this run gets an empty folder there too
--exe              a packaged game instead of this source tree
--cwd              with --exe: where it runs. A copy of TrainGame.exe (no .pck beside it) and
                   --cwd=<source tree> is the release engine on this source tree, no package needed
--project          another source tree
--note=<file>      adds a line with the process number to this file

Every quarter second: the processor time each thread used, and for the busy ones which DLL
they are in (the game itself compiles shaders; nvwgf2umx.dll and its helpers build
pipelines). Written to .local/fs/<name>.samples.csv; the summary goes to the screen.
Windows only; reads only the process it started.
"""
import ctypes as C, ctypes.wintypes as W, os, sys, time, subprocess, csv, shutil, re
k=C.WinDLL('kernel32',use_last_error=True);ps=C.WinDLL('psapi')
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'.local','fs');os.makedirs(OUT,exist_ok=True)
class TE(C.Structure):_fields_=[('dwSize',W.DWORD),('u',W.DWORD),('tid',W.DWORD),('pid',W.DWORD),('a',W.LONG),('b',W.LONG),('f',W.DWORD)]
class M128(C.Structure):_fields_=[('l',C.c_uint64),('h',C.c_uint64)]
class CTX(C.Structure):
    _pack_=16
    _fields_=[('home',C.c_uint64*6),('flags',W.DWORD),('mx',W.DWORD),('seg',W.WORD*6),('efl',W.DWORD),('dr',C.c_uint64*6),
      ('rax',C.c_uint64),('rcx',C.c_uint64),('rdx',C.c_uint64),('rbx',C.c_uint64),('rsp',C.c_uint64),('rbp',C.c_uint64),('rsi',C.c_uint64),('rdi',C.c_uint64),
      ('r',C.c_uint64*8),('rip',C.c_uint64),('rest',C.c_ubyte*976)]
k.OpenThread.restype=W.HANDLE;k.CreateToolhelp32Snapshot.restype=W.HANDLE
k.GetThreadContext.argtypes=[W.HANDLE,C.c_void_p];k.SuspendThread.argtypes=k.ResumeThread.argtypes=k.CloseHandle.argtypes=[W.HANDLE]
k.GetThreadTimes.argtypes=[W.HANDLE]+[C.c_void_p]*4
k.GetThreadDescription.argtypes=[W.HANDLE,C.POINTER(C.c_wchar_p)]
k.ReadProcessMemory.argtypes=[W.HANDLE,C.c_uint64,C.c_void_p,C.c_size_t,C.c_void_p]
ps.EnumProcessModulesEx.argtypes=[W.HANDLE,C.c_void_p,W.DWORD,C.c_void_p,W.DWORD]
ps.GetModuleBaseNameW.argtypes=[W.HANDLE,C.c_void_p,C.c_wchar_p,W.DWORD]
ps.GetModuleInformation.argtypes=[W.HANDLE,C.c_void_p,C.c_void_p,W.DWORD]
class MI(C.Structure):_fields_=[('base',C.c_void_p),('size',W.DWORD),('entry',C.c_void_p)]
def modules(h):
    arr=(C.c_void_p*1024)();need=W.DWORD();out=[]
    if not ps.EnumProcessModulesEx(h,arr,C.sizeof(arr),C.byref(need),3):return out
    for i in range(min(1024,need.value//8)):
        n=C.create_unicode_buffer(260);mi=MI();ps.GetModuleBaseNameW(h,arr[i],n,260);ps.GetModuleInformation(h,arr[i],C.byref(mi),C.sizeof(mi))
        out.append((mi.base or 0,(mi.base or 0)+mi.size,n.value.lower()))
    return out
def tids(pid):
    s=k.CreateToolhelp32Snapshot(4,0);te=TE();te.dwSize=C.sizeof(TE);out=[]
    ok=k.Thread32First(s,C.byref(te))
    while ok:
        if te.pid==pid:out.append(te.tid)
        ok=k.Thread32Next(s,C.byref(te))
    k.CloseHandle(s);return out
def main():
    if C.sizeof(C.c_void_p)!=8:sys.exit("needs a 64-bit Python (Blender ships one)")
    argv=sys.argv[1:];game=[]
    if '--' in argv:i=argv.index('--');game=argv[i+1:];argv=argv[:i]
    name=argv[0];opt=argv[1:];val=lambda o,d:next((a.split('=',1)[1] for a in opt if a.startswith(o+'=')),d)
    data=os.path.join(OUT,'profile-'+name)
    if '--fresh' in opt and os.path.isdir(data):shutil.rmtree(data)
    env=dict(os.environ);env['APPDATA']=os.path.join(data,'Roaming');env['GODOT_MCP_PORT']='6624';os.makedirs(env['APPDATA'],exist_ok=True)
    trace=os.path.join(OUT,name+'.trace.csv');env['TRAIN_GAME_FRAME_TRACE']=trace;env['TRAIN_GAME_FRAME_TRACE_LIGHT']='1'
    if '--no-driver-cache' in opt:
        env['USERPROFILE']=os.path.join(data,'home');env['LOCALAPPDATA']=os.path.join(data,'home','AppData','Local');os.makedirs(env['LOCALAPPDATA'],exist_ok=True)
    for a in opt:
        if a.startswith('--env='):n,v=a[6:].split('=',1);env[n]=v
    if not game:game=['--dev-service=M069','--dev-time=13:10','--dev-view=cab','--dev-weather=heavy']
    game+=['--startup-trace','--dev-shot-after='+val('--seconds','20'),'--dev-shot='+os.path.join(OUT,name+'.png')]
    exe=val('--exe','')
    if exe:cmd=[exe,'--resolution','1920x1080','--']+game
    else:
        godot=os.path.join(os.environ['LOCALAPPDATA'],'Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64.exe')
        cmd=[godot,'--path',val('--project',ROOT),'--render-thread','separate','--resolution','1920x1080','--']+game
    log=open(os.path.join(OUT,name+'.log'),'w');t0=time.time();p=subprocess.Popen(cmd,env=env,stdout=log,stderr=subprocess.STDOUT,cwd=val('--cwd','') or (os.path.dirname(exe) if exe else ROOT))
    pid=p.pid
    if val('--note',''):
        with open(val('--note',''),'a') as f:f.write('smooth %d %s\n'%(pid,time.strftime('%H:%M')))
    h=k.OpenProcess(0x1F0FFF,False,pid);h=W.HANDLE(h)
    handles={};last={};names={};rows=[];mods=[];next_mods=0
    while p.poll() is None:
        now=time.time()
        if now>next_mods:mods=modules(h) or mods;next_mods=now+5
        busy=[]
        for t in tids(pid):
            if t not in handles:handles[t]=k.OpenThread(0x1FFFFF,False,t);n=C.c_wchar_p();k.GetThreadDescription(handles[t],C.byref(n));names[t]=n.value or ''
            a=[C.c_uint64() for _ in range(4)]
            if not k.GetThreadTimes(handles[t],*[C.byref(x) for x in a]):continue
            cpu=(a[2].value+a[3].value)/1e7;d=cpu-last.get(t,cpu if t in last else 0);last[t]=cpu
            if d>.03:busy.append((d,t))
        for d,t in busy:
            c=CTX();buf=(C.c_ubyte*(C.sizeof(CTX)+16))();adr=(C.addressof(buf)+15)&~15;c=CTX.from_address(adr);c.flags=0x100001
            where='?'
            if k.SuspendThread(handles[t])!=0xffffffff:
                if k.GetThreadContext(handles[t],adr):
                    where=next((m for lo,hi,m in mods if lo<=c.rip<hi),'?')
                    if where in('ntdll.dll','kernelbase.dll','ucrtbase.dll','win32u.dll','kernel32.dll','vcruntime140.dll'):
                        st=(C.c_uint64*512)();got=C.c_size_t();k.ReadProcessMemory(h,c.rsp,st,4096,C.byref(got))
                        for v in st[:got.value//8]:
                            m=next((m for lo,hi,m in mods if lo<=v<hi),None)
                            if m and m not in('ntdll.dll','kernelbase.dll','ucrtbase.dll','win32u.dll','kernel32.dll','vcruntime140.dll'):where=m+'*';break
                k.ResumeThread(handles[t])
            rows.append((round(now-t0,2),t,names[t],round(d,3),where))
        time.sleep(max(0,.25-(time.time()-now)))
    print(name,'exit',p.returncode,'after %.1f s'%(time.time()-t0))
    with open(os.path.join(OUT,name+'.samples.csv'),'w',newline='') as f:w=csv.writer(f);w.writerow(['t','tid','thread','cpu_s','module']);w.writerows(rows)
    summary(name)
def summary(name):
    rows=[r for r in csv.DictReader(open(os.path.join(OUT,name+'.samples.csv')))]
    bins={};tot={}
    for r in rows:
        b=int(float(r['t'])//5)*5;m=r['module'].rstrip('*');m='game' if m.startswith(('godot','traingame')) else m
        bins.setdefault(b,{}).setdefault(m,0);bins[b][m]+=float(r['cpu_s']);tot[m]=tot.get(m,0)+float(r['cpu_s'])
    print('cores busy, by 5 s, by module (the time is since the process began)')
    for b in sorted(bins):print('  %3d s %5.1f | %s'%(b,sum(bins[b].values())/5,'  '.join('%s %.1f'%(m,v/5) for m,v in sorted(bins[b].items(),key=lambda x:-x[1])[:5])))
    print('  processor seconds:','  '.join('%s %.0f'%x for x in sorted(tot.items(),key=lambda x:-x[1])[:8]))
    text=open(os.path.join(OUT,name+'.log'),encoding='utf-8',errors='ignore').read();prev=0
    for l in text.splitlines():
        if re.match(r'LOAD +[\d.]+ s',l):
            t=float(l.split()[1])
            if t-prev>1.0:print('  gap %.1f -> %.1f (%.1f s) %s'%(prev,t,t-prev,l[32:130].strip()))
            prev=t
        elif 'nearby sections all in' in l or 'LOAD ==== ready' in l or 'DEVLAUNCH ready' in l or re.match('(SCRIPT |SHADER )?ERROR',l):print('  '+l[:160])
    present=os.path.join(OUT,name+'.trace.present.csv')
    if os.path.exists(present):
        at=[int(x) for x in open(present).read().split()[1:]];gaps=sorted(((b-a)/1e6,a/1e6) for a,b in zip(at,at[1:]))[::-1]
        print('  picture stood still (s, at s since the process began):',' '.join('%.1f@%.0f'%g for g in gaps[:14] if g[0]>.25),'| over 0.25 s in all: %.1f'%sum(g[0] for g in gaps if g[0]>.25))
if __name__=='__main__':
    if sys.argv[1]=='--summary':summary(sys.argv[2])
    else:main()
