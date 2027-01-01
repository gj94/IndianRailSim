"""Bring the built coaches into the game: assets/models/ported/ir_chn_*.glb and their manifest entries.

The same road as the older EMU (tools/blender/port_ir_stock.py), with the seats of layout.py. The masters are not kept
in git: build_chn_emu.py makes them again. No geometry is simplified.

  blender -b --factory-startup --python port_chn_emu.py -- <masters folder> [dmc tc tl]
"""
import hashlib
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent)]
sys.dont_write_bytecode = True
import layout as L
import port_amrit_bharat as ab
import port_ir_stock as ir
import port_tf3_assets as fleet

EYE = (9.26, .62, 2.72)   # the driver's, on the left, 1.1 m behind the front


def seats(kind):
    def place(holder):
        for n, (x, y, f) in enumerate(L.seats(kind)): ir.seat(f'PAX_{n:03d}', x, y, L.FLOOR, f, holder)
        return len(L.seats(kind))
    return place


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    ir.SOURCE = Path(args[0])
    ir.NORMALIZED = ir.ROOT / '.local/chn-emu-normalized'
    path = fleet.OUT / 'manifest.json'
    for key in args[1:] or list(L.KINDS):
        name, model = f'CHN_EMU_{key.upper()}', f'ir_chn_{key}'
        raw = (ir.SOURCE / f'{name}.blend').read_bytes()
        kind = L.KINDS[key]
        ir.SEATS[model] = seats(kind)
        entry = dict(id=model, path=f'{name}.blend', object=name, kind='mu' if kind == 'dmc' else 'coach', sha=ab.blob_sha(raw))
        if kind == 'dmc': ir.CAB_EYES[model] = [EYE]
        out, extra = ir.normalize(entry)
        pin = dict(revision='built', files=[dict(path=out.name, sha=ab.blob_sha(out.read_bytes()))])
        result = fleet.convert(dict(id=model, path=out.name), ir.NORMALIZED, pin, False)
        result.update(source='tools/blender/chennai_emu/build_chn_emu.py', source_sha256=hashlib.sha256(raw).hexdigest(), source_revision='built', family='ir', kind=entry['kind'])
        result.update({k: v for k, v in extra.items() if k != 'pantographs'})
        if 'pantographs' in extra: result['pantographs'] = extra['pantographs']
        report = json.loads(path.read_text()); report[model] = result
        path.write_text(json.dumps(report, indent=2) + '\n', newline='\n')
        print('BUILT', model, 'triangles', result['triangles'], 'pitch', result['pitch'], 'coupling', extra['coupling'], 'seats', extra['seats'], flush=True)


main()
