import json,math,zlib,struct,sys
d=json.load(open('rails.json',encoding='utf-8'))
cx,cz=24135.8,86753.7
# station axis: north-north-east
ax=(384+109, 1001+366); n=math.hypot(*ax); ux,uy=ax[0]/n,ax[1]/n   # (east,north) unit along
A0,A1=-800,2600; LAT=float(sys.argv[1]) if len(sys.argv)>1 else 10.0
W,H=1700,620
img=bytearray(b'\x10\x18\x1c'*(W*H))
def px(x,y,c):
    if 0<=x<W and 0<=y<H:
        i=(y*W+x)*3; img[i:i+3]=bytes(c)
def to(e,nn):
    a=e*ux+nn*uy; l=e*uy-nn*ux   # lateral: + to the right (east side) looking north
    return (a-A0)/(A1-A0)*W, H/2+l*LAT/ (A1-A0)*W
def line(p,q,c,t=1):
    x0,y0=p;x1,y1=q; s=int(max(abs(x1-x0),abs(y1-y0)))+1
    for i in range(s+1):
        x=x0+(x1-x0)*i/s; y=y0+(y1-y0)*i/s
        for dx in range(-t+1,t):
            for dy in range(-t+1,t): px(int(x)+dx,int(y)+dy,c)
F={'0':'111101101101111','1':'010110010010111','2':'111001111100111','3':'111001111001111','4':'101101111001001','5':'111100111001111','6':'111100111101111','7':'111001001001001','8':'111101111101111','9':'111101111001111','-':'000000111000000'}
def text(x,y,s,c):
    for ch in s:
        g=F.get(ch)
        if g:
            for r in range(5):
                for k in range(3):
                    if g[r*3+k]=='1':
                        for a in range(2):
                            for b in range(2): px(int(x)+k*2+a,int(y)+r*2+b,c)
        x+=8
COL={'main':(110,200,170),'crossover':(255,190,80),'siding':(150,150,255),'yard':(200,120,220),'platform':(90,110,130)}
ids={}
for w in d['ways']:
    pts=[(p[0]-cx,cz-p[1]) for p in w['points']]
    if not any(-500<e<900 and -900<nn<2700 for e,nn in pts): continue
    t=w['tags']
    kind='platform' if t.get('railway')=='platform' or 'ref' in t and t.get('name')=='Kayamkulam Junction' else t.get('service','main')
    c=COL.get(kind,(200,200,200))
    q=[to(e,nn) for e,nn in pts]
    for i in range(len(q)-1): line(q[i],q[i+1],c,2 if kind=='main' else 1)
    k=len(ids)+1; ids[k]=(w['id'],kind)
    m=q[len(q)//2]
    if 0<m[0]<W and 0<m[1]<H: text(m[0],m[1]-14 if k%2 else m[1]+5,str(k),(255,255,255))
# scale ticks each 200 m along
for a in range(A0,A1+1,200):
    x=(a-A0)/(A1-A0)*W
    for y in range(H-14,H): px(int(x),y,(120,120,120))
    text(x+3,H-12,str(a),(150,150,150))
raw=b''.join(b'\x00'+bytes(img[y*W*3:(y+1)*W*3]) for y in range(H))
def ch(t,dd): return struct.pack('>I',len(dd))+t+dd+struct.pack('>I',zlib.crc32(t+dd)&0xffffffff)
open('../kyj/kyj-map.png','wb').write(b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',W,H,8,2,0,0,0))+ch(b'IDAT',zlib.compress(raw))+ch(b'IEND',b''))
for k,v in ids.items(): print(k,v)
