"""Write data/terrain/tunnels.json from the OSM tunnel=yes railway sections in
data/routes/kerala_coast/route.json (render-only; outside the fingerprinted folder).

Run with any Python: .local/blender/blender-5.2.1-windows-x64/5.2/python/bin/python.exe tools/maps/extract_tunnels.py
"""
import json, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
NAMES = {397808847: ('thannivila', 'Thannivila Tunnel',
    'Listed: 200 m, Nemom-Balaramapuram, opened 1979 (Wikipedia: List of rail tunnels in Kerala).')}

def sections(o):
    if isinstance(o, dict):
        if o.get('tags', {}).get('tunnel') == 'yes' and 'start' in o and o.get('tags', {}).get('railway') == 'rail':
            yield o
        for v in o.values(): yield from sections(v)
    elif isinstance(o, list):
        for v in o: yield from sections(v)

route = json.loads((ROOT / 'data/routes/kerala_coast/route.json').read_text(encoding='utf-8'))
stations = sorted((s['s'], s['code']) for s in route['stations'])
rows = sorted({(o['start'], o['end'], o.get('osm_id')) for o in sections(route)})
merged = []
for a, b, osm in rows:
    if merged and a - merged[-1]['end'] < 5:
        merged[-1]['end'] = max(merged[-1]['end'], b); merged[-1]['osm'].append(osm)
    else:
        merged.append({'start': a, 'end': b, 'osm': [osm]})
tunnels = []
for t in merged:
    before = max((s for s in stations if s[0] <= t['start']), default=stations[0])[1]
    after = min((s for s in stations if s[0] >= t['end']), default=stations[-1])[1]
    known = next((NAMES[i] for i in t['osm'] if i in NAMES), None)
    ident, name, note = known or (f'{before.lower()}_{after.lower()}', f'{before}-{after} tunnel', '')
    tunnels.append({'id': ident, 'name': name, 'start': round(t['start'], 1), 'end': round(t['end'], 1), 'bores': 1,
        'between': [before, after], 'osm_ways': t['osm'],
        'source': ('OSM railway tunnel=yes (ODbL), ' + str(t['osm']) + '. ' + note).strip()})
out = {'version': 2, 'note': 'Render-only railway tunnels by route chainage (m), from OSM via tools/maps/extract_tunnels.py. '
    'Simulation and prepared timetables never read this file.', 'tunnels': tunnels}
(ROOT / 'data/terrain/tunnels.json').write_text(json.dumps(out, indent=1, ensure_ascii=False) + '\n', encoding='utf-8')
for t in tunnels: print(t['id'], t['start'], t['end'], round(t['end'] - t['start']), t['between'])
