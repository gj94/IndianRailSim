import bpy, json, hashlib
from pathlib import Path
from mathutils import Vector
import sys
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'data/interiors/exterior_doors.json'
# `-- ab2` (etc.) recounts only those families and keeps the other entries.
families=[a for a in sys.argv[sys.argv.index('--')+1:]] if '--' in sys.argv else []
result=json.loads(OUT.read_text()) if families and OUT.exists() else {}
def ab2_pin():
    upstream=json.loads((ROOT/'tools/ab2_sources.json').read_text())
    models,files=[],[]
    for entry in upstream['models']:
        path=ROOT/'.local/ab2-normalized'/(entry['id']+'.blend')
        raw=path.read_bytes()
        models.append(dict(id=entry['id'],path=path.name))
        files.append(dict(path=path.name,sha=hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()))
    return dict(revision=upstream['revision'],models=models,files=files)
# gj94 unit cars and double-decker (revision 6d8c599): [half-width, doorway x...].
# The diesel locomotives' entries are the cab sides at the driver's station.
IR_DOORWAYS={'ir_emu_dmc':[1.83,[-6.15,-.45,5.25]],'ir_memu_dmc':[1.62,[-6.35,5.35]],'ir_demu_dpc':[1.62,[-6.35,1.65]],'ir_ddeck':[1.53,[-10.85,10.95]],
    'ir_chn_dmc':[1.83,[-6.213,2.987]],'ir_chn_tc':[1.83,[-6.213,-1.613,2.987,7.587]],'ir_chn_tl':[1.83,[-6.213,-1.613,2.987,7.587]],
    'ir_wdm3a':[1.58,[4.98]],'ir_wdm3d':[1.60,[5.28]],'ir_wdp4':[1.60,[7.66]],'ir_wdp4b':[1.68,[7.66]],'ir_wdp4d':[1.68,[9.41,-9.48]]}
def ir_pin():
    """gj94 passenger stock: the normalized copies port_ir_stock.py writes."""
    upstream=json.loads((ROOT/'tools/ir_stock_sources.json').read_text())
    models,files=[],[]
    for entry in upstream['models']:
        path=ROOT/'.local/ir-normalized'/(entry['id']+'.blend')
        raw=path.read_bytes()
        models.append(dict(id=entry['id'],path=path.name))
        files.append(dict(path=path.name,sha=hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()))
    return dict(revision=upstream['revision'],models=models,files=files)
def chn_pin():
    """The Chennai suburban EMU: the copies chennai_emu/port_chn_emu.py writes; revision: the commit of its scripts."""
    models, files = [], []
    for path in sorted((ROOT/'.local/chn-emu-normalized').glob('ir_chn_*.blend')):
        raw = path.read_bytes()
        models.append(dict(id=path.stem, path=path.name))
        files.append(dict(path=path.name, sha=hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()))
    return dict(revision='f50acc306ea0594e99767ab3c6e6d814a5457f28', models=models, files=files)
for family,folder in [('coach','.local/coach-v02-source'),('vb','.local/vb-v02-source'),('wap7','.local/wap7-v02-source'),('ab2','.local/ab2-normalized'),('ir','.local/ir-normalized'),('chn','.local/chn-emu-normalized')]:
    if families and family not in families: continue
    pin=chn_pin() if family=='chn' else ab2_pin() if family=='ab2' else (ir_pin() if family=='ir' else json.loads((ROOT/f'tools/{family}_v02_sources.json').read_text()))
    for entry in pin['models']:
        path=ROOT/folder/entry['path']
        raw=path.read_bytes()
        expected=next(p['sha'] for p in pin['files'] if p['path']==entry['path'])
        assert hashlib.sha1(f'blob {len(raw)}\0'.encode()+raw).hexdigest()==expected
        bpy.ops.wm.open_mainfile(filepath=str(path),load_ui=False,use_scripts=False)
        doors=[]; candidates=[]
        for ob in bpy.data.objects:
            if ob.type!='MESH' or 'door' not in ob.name.lower(): continue
            points=[ob.matrix_world @ Vector(p) for p in ob.bound_box]
            centre=sum(points,Vector())/8
            size=[max(p[i] for p in points)-min(p[i] for p in points) for i in range(3)]
            if abs(centre.y)>1.4 and size[2]>1.5: candidates.append([ob.name,list(centre),size])
            if abs(centre.y)<1.5 or not .5<size[0]<1.3 or size[1]>.15 or size[2]<1.7: continue
            point=[round(-centre.y,4),round(-centre.x,4)]
            if any(abs(d['point'][0]-point[0])<.15 and abs(d['point'][1]-point[1])<.25 for d in doors): continue
            doors.append(dict(point=point,source_object=ob.name))
        if entry['id'].startswith('lhb_'):
            jambs=[d for d in candidates if d[0].startswith('DOOR_portal_jamb')]
            for yside in [-1,1]:
                side=sorted([d for d in jambs if d[1][1]*yside>0],key=lambda d:d[1][0])
                assert len(side)%2==0,(entry['id'],side)
                for i in range(0,len(side),2):
                    pair=side[i:i+2]
                    doors.append(dict(point=[round(-sum(d[1][1] for d in pair)/2,4),round(-sum(d[1][0] for d in pair)/2,4)],source_object=' + '.join(d[0] for d in pair)))
        if entry['id'] in IR_DOORWAYS:
            # No separate door objects in these shells: doorway centres along
            # the car and the body half-width, measured from the side profile.
            half,centres=IR_DOORWAYS[entry['id']]
            doors=[dict(point=[round(-side*half,4),round(-x,4)],source_object='cab side' if entry['id'].startswith('ir_wd') else 'side doorway') for side in (-1,1) for x in centres]
        assert len(doors)>=(2 if family in('ir','chn') else 4),(entry['id'],candidates)
        result[entry['id']]=dict(doors=doors,source_sha256=hashlib.sha256(raw).hexdigest(),revision=pin['revision'])
        print('DOORS',entry['id'],len(doors),flush=True)
OUT.write_text(json.dumps(result,indent=2)+'\n',newline='\n')
