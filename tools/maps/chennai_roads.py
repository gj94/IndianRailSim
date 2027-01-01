"""The roads beside the railway into Chennai (docs/chennai/scenery.md, docs/road-shifts.md, docs/road-bridges.md).

The map's road tools, run on that railway's tiles alone and writing files of their own beside the shared ones
(<name>-chennai.json, read by game/scenery_tables.gd with the switch on). No rule is changed here: only which tiles are
read, where the result goes and which gates, works and houses count. The shared road files stay byte for byte as they are.

  python chennai_roads.py context          the exported context cut down to these tracks (once after tools/export_scenery_context.gd
                                           with TRAIN_GAME_CHENNAI_LINE=1) -> .local/scenery-context-chennai.json
  python chennai_roads.py water            one level for one lake
  python chennai_roads.py gates            gates that stand on a railway bridge      (--cuts: how deep the roads below lie)
  python chennai_roads.py course           the course of the roads                   (--cuts: end the streets at the ramps)
  python chennai_roads.py heights          their heights                             (--cuts: only which streets end at a ramp)
  python chennai_roads.py bridges          decks, ramps and piers
  python chennai_roads.py overbridges      where a road crosses above the railway
  python chennai_roads.py wide --nodes MAP the map's own gates beside these tracks; then `wide LOG`: the wide roads over the
                                           rails, from the log of `heights`; then `added --wide` and `decks`
  python chennai_roads.py survey           what is left that looks wrong
  python chennai_roads.py audit NAME       the repository's own audits on these roads (after chennai_works.gd -- roads)
  python chennai_roads.py check            whether anything the road heights were made from has changed since (the Windows
                                           build's own check, tools/verify-road-surfaces.mjs, does not know this railway)
"""
import json, math, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE)); sys.path.insert(0, str(HERE.parent))
import shifted_roads as shifted
import road_surfaces as S
import road_shifts as RS

TILES = ROOT/'data/routes/kerala_chennai'
LOCAL = ROOT/'.local'
FULL, CONTEXT = LOCAL/'scenery-context-all.json', LOCAL/'scenery-context-chennai.json'
beside = lambda p: p.with_name(p.stem+'-chennai'+p.suffix)
SITES = beside(ROOT/'data/terrain/level_crossings.json')
DRAWN = beside(ROOT/'assets/models/scenery/level-crossings.json')
HEIGHTS = beside(ROOT/'assets/models/scenery/road-surfaces.json')


def tile_paths(source):
    """Only that railway's tiles, as one set (the tools go through two)."""
    return sorted((TILES/'tiles').glob('*.json')) if source == S.DINDIGUL else []


S.tile_paths = RS.tile_paths = tile_paths
S.ELEVATION_ROOTS = S.ELEVATION_ROOTS+[TILES]
S.DRAWN = DRAWN
for name in ('OUTPUT', 'WORKS', 'DECKS', 'LEVELS', 'ADDED'): setattr(shifted, name, beside(getattr(shifted, name)))
WIDE, NODES = HERE/'wide_roads-chennai.json', HERE/'map_gates-chennai.json'
# (paths that stand as a default in a function's head)
for f, path in ((S.level_crossings, SITES), (S.ends_at_the_line, WIDE)):
    assert len(f.__defaults__) == 1 and isinstance(f.__defaults__[0], Path); f.__defaults__ = (path,)
RS.OUTPUT = shifted.OUTPUT
_girders = S.Ground.girders


def girders(self, p):
    """The girders of that railway's bridges stand in the file beside the shared one."""
    if not hasattr(self, 'rooms'):
        shared = ROOT/'assets/open_trackside/works/rail_bridges.json'
        self.rooms = {round(r['start']): r['room'] for path in (shared, beside(shared)) for r in json.loads(path.read_text(encoding='utf8'))['bridges'] if 'room' in r}
    return _girders(self, p)


S.Ground.girders = girders
_houses = RS.houses


def houses(root=ROOT/'assets/open_trackside_chennai'):
    return _houses(root) if (root/'index.json').exists() else ([], set())


RS.houses = houses


def context():
    """What lies within 3 km of those tiles: the rest of the map would only cost time."""
    c = json.loads(FULL.read_text(encoding='utf8')); n = {k: len(v) for k, v in c.items() if hasattr(v, '__len__')}
    near = set()
    for p in tile_paths(S.DINDIGUL):
        x, z = map(int, p.stem.split('_')); near |= {((x+dx*3)//4, (z+dz*3)//4) for dx in (-1, 0, 1) for dz in (-1, 0, 1)}
    at = lambda x, z: (math.floor(x/2048), math.floor(z/2048)) in near
    c['rails'] = [r for r in c['rails'] if any(at(p[0], p[2]) for p in r['points'][::20]+r['points'][-1:])]
    c['ground_segments'] = [s for s in c['ground_segments'] if at(s['a'][0], s['a'][2])]
    c['overhead'] = [o for o in c['overhead'] if at(*o['a'])]
    for k in ('platforms', 'zones'): c[k] = [r for r in c[k] if at(*r['ring'][0])]
    CONTEXT.write_text(json.dumps(c, separators=(',', ':')), encoding='utf8')
    print('CONTEXT', {k: (n[k], len(c[k])) for k in n})


def edited(module, *changes):
    """A tool with other file names in its text, for those that write them out where they use them: each must be there."""
    import types
    text = (HERE/f'{module}.py').read_text(encoding='utf8') if (HERE/f'{module}.py').exists() else (HERE.parent/f'{module}.py').read_text(encoding='utf8')
    for old, new in changes:
        if old not in text: raise SystemExit(f'{module}.py has no {old} any more')
        text = text.replace(old, new)
    m = types.ModuleType(module); m.__file__ = str(HERE/f'{module}.py'); sys.modules[module] = m
    exec(compile(text, m.__file__, 'exec'), m.__dict__)
    return m


def patched(module, **names):
    m = __import__(module)
    for k, v in names.items():
        if not hasattr(m, k): raise SystemExit(f'{module}.py has no {k} any more')
        setattr(m, k, v)
    return m


def off_the_ballast(roads, lines, cuts):
    """More cuts, as `heights --cuts` gives them. A street that ends at the line is cut in a circle about the place where it meets the
    track; where it comes in aslant, what is left of it, or its round end, still lies in the ballast. And a footpath that the map
    takes over the tracks at less than 20 degrees would lie along them. Both stop where their edge and end would come within 2.75 m."""
    import math
    from shapely import STRtree, union_all
    from shapely.geometry import LineString, Point
    rails = [LineString([(p[0], p[2]) for p in r['points']]) for r in json.loads(CONTEXT.read_text(encoding='utf8'))['rails']]
    tree = STRtree(rails); out = dict(zones=[], ways={})
    held = {w: union_all([LineString(cuts['zones'][k][0]).buffer(cuts['zones'][k][1]+1.0) for k in own]) for w, own in cuts['ways'].items()}
    bridges = beside(ROOT/'assets/open_trackside/works/road_bridges.json')
    up = set(json.loads(bridges.read_text(encoding='utf8'))['ways']) if bridges.exists() else set()
    for i, r in enumerate(roads):
        t = r['tags']; foot = t.get('highway') in ('footway', 'path', 'pedestrian', 'cycleway', 'track')
        if r['id'] in up or t.get('bridge', 'no') != 'no' or t.get('tunnel', 'no') != 'no' or not (foot or r['id'] in held): continue
        line = LineString(lines.get(i, r['line'])); room = 2*r['half']+3.2
        for k in tree.query(line, predicate='dwithin', distance=room):
            rail = rails[int(k)]; near = line.intersection(rail.buffer(room, cap_style=2))
            for part in getattr(near, 'geoms', [near]):
                if part.geom_type != 'LineString' or part.length < .3: continue
                if foot:
                    a, b = part.coords[0], part.coords[-1]; s = rail.project(part.interpolate(.5, normalized=True)); u, v = rail.interpolate(s-1), rail.interpolate(s+1)
                    size = math.dist(a, b)*u.distance(v)
                    if size == 0 or abs((b[0]-a[0])*(v.x-u.x)+(b[1]-a[1])*(v.y-u.y))/size < .94: continue
                elif part.distance(held[r['id']]) > .5: continue      # (it crosses here at a gate)
                out['ways'].setdefault(r['id'], []).append(len(out['zones'])); out['zones'].append([[list(p) for p in part.coords], -.5])
    print(len(out['zones']), 'pieces more taken off the ballast, of', len(out['ways']), 'roads:', sorted(out['ways']))
    return out


def short_links(rows, junctions, most=15.0):
    """Rows for the last metres of a street that meets a raised road and has no height there. `prepare` takes a side street off a ramp
    (high_joins), so that it ends at the foot of the wall. Where all that is left without a height is a few metres between two
    raised places - the gap between two carriageways, or a street that has come up already - it is the road there that is missing."""
    import math
    from shapely.geometry import LineString, Point
    import check_road_junctions as J
    write = LOCAL/'heights-now-chennai.json'; write.write_text(json.dumps(dict(segments=rows)), encoding='utf8'); known = J.Profiles(write); write.unlink()
    of = {}
    for path in tile_paths(S.DINDIGUL):
        tx, tz = map(int, path.stem.split('_'))
        for f in shifted.apply((tx, tz), json.loads(path.read_bytes())['features']):
            if f['kind'] == 'road': of.setdefault(f['id'], []).extend([(x+tx*512, z+tz*512) for x, z in line] for line in shifted.pieces(f['geometry']))
    cells = {}
    for r in rows: cells.setdefault((math.floor(r[1]/64), math.floor(r[2]/64)), []).append(r)
    def height(way, p, last):
        """The street's own height there, or at its other end that of the road it meets (which may lie a hand's breadth off in the map)."""
        own = known.sample(way, p)
        if own is not None or not last: return own
        best = (.3, None)
        for a in (-1, 0, 1):
            for b in (-1, 0, 1):
                for r in cells.get((math.floor(p[0]/64)+a, math.floor(p[1]/64)+b), ()):
                    line = LineString([(r[1], r[2]), (r[4], r[5])]); d = line.distance(Point(p))
                    if d < best[0]: best = (d, r[3]+(r[6]-r[3])*line.project(Point(p), normalized=True))
        return best[1]
    out, done = [], []
    for j in junctions:
        p = j['point']
        for way, other in ((j['way'], j['other']), (j['other'], j['way'])):
            top = known.sample(other, p)
            if top is None or known.sample(way, p) is not None: continue
            for line in of.get(way, []):
                for own in (line, line[::-1]):
                    if math.dist(own[0], p) > .06: continue
                    run = LineString(own); s = .25; far = None
                    while s < min(most, run.length)+.25 and far is None:
                        s = min(s, run.length); q = run.interpolate(s); far = height(way, (q.x, q.y), s >= run.length); s += .25
                    if far is None or abs(far-top) > .12*(s-.25): continue
                    end = s-.25; marks = [0.0]+[v for v in (run.project(Point(c)) for c in own[1:]) if .05 < v < end-.05]+[end]
                    at = [(run.interpolate(v), top+(far-top)*v/end) for v in marks]
                    out += [[way, round(a.x, 3), round(a.y, 3), round(h, 4), round(b.x, 3), round(b.y, 3), round(g, 4), 0] for (a, h), (b, g) in zip(at, at[1:])]
                    done.append((way, round(end, 1), round(top, 1), round(far, 1)))
    print(len(done), 'short links between raised roads given their height (road, metres, from, to):', done)
    return out


def main():
    step, more = sys.argv[1], sys.argv[2:]
    read = lambda p: json.loads(Path(p).read_text(encoding='utf8'))
    write = lambda p, v: Path(p).write_text(json.dumps(v, separators=(',', ':'))+'\n', encoding='utf8', newline='\n')
    cuts = LOCAL/'cuts-chennai.json'; report = LOCAL/'road-course-report-chennai.json'
    if step == 'context': context()
    elif step == 'water':
        m = patched('water_levels', OUTPUT=shifted.LEVELS); sys.argv = ['x']; m.main()
    elif step == 'gates':
        m = patched('gates_at_bridges', WORKS=shifted.WORKS, SITES=SITES, BRIDGES=beside(ROOT/'assets/open_trackside/works/rail_bridges.json'))
        works = m.cuts(read(CONTEXT), read(m.WORKS)) if '--cuts' in more else m.plan(read(CONTEXT))
        write(m.WORKS, works); print({k: len(v) for k, v in works.items() if k != 'note'})
    elif step == 'course':
        import pickle, time
        from types import SimpleNamespace
        m = patched('road_course', BRIDGES=beside(ROOT/'assets/open_trackside/works/road_bridges.json')); began = time.time(); keep = LOCAL/'road-course-chennai.pickle'
        if '--cuts' in more:
            roads, lines = pickle.loads(keep.read_bytes()); net = SimpleNamespace(roads=roads)
            aside = LOCAL/'cuts-ballast-chennai.json'; write(aside, off_the_ballast(roads, lines, read(cuts)))
            lines, caps = m.end_at_ramps(net, lines, [cuts, aside])
        else:
            caps = []; net, lines = m.settle_all(SimpleNamespace(context=CONTEXT, sites=SITES, report=report, area=None), began)
            keep.write_bytes(pickle.dumps(([{k: r[k] for k in ('tile', 'id', 'nth', 'part', 'line', 'tags', 'half')} for r in net.roads], lines)))
            lines = {i: [l] for i, l in lines.items()}
        up = set(read(m.BRIDGES)['ways']) if m.BRIDGES.exists() else set()
        tiles, corners = m.pack(net, lines), m.pack_corners(m.corners(net.roads, lines, up)+caps)
        # A tile here takes the place of a shared one: where none of its roads moved it says so, or the shared row would be used.
        import base64, zlib
        none = [2, base64.b64encode(zlib.compress(bytes(2), 9)).decode()]
        for key in read(TILES/'index.json')['replaces']:
            for rows in (tiles, corners): rows.setdefault(f'{key[0]}_{key[1]}', none)
        Path(shifted.OUTPUT).write_text(json.dumps(dict(revision=2, note='Made by tools/maps/chennai_roads.py course; see docs/road-shifts.md', tiles=tiles, corners=corners), separators=(',', ':'), sort_keys=True)+'\n', encoding='utf8', newline='\n')
        print(f'{len(lines)} road pieces in {len(tiles)} tiles, {len(caps)} street ends, {shifted.OUTPUT.stat().st_size/1e6:.1f} MB; {time.time()-began:.0f} s')
    elif step == 'heights':
        S.prepare(read(CONTEXT), S.DINDIGUL, HEIGHTS, LOCAL/'road-surfaces-chennai-report.json', CONTEXT, cuts if '--cuts' in more else None)
        if '--cuts' not in more:
            # The list of inputs names the shared tables; what was read is the ones beside them.
            data = read(HEIGHTS)
            # A road that a shared file has too (where the lines meet) keeps that file's heights: it goes on into line A's tiles.
            shared = [r for n in ('road-surfaces', 'road-surfaces-extension') for r in read(ROOT/f'assets/models/scenery/{n}.json')['segments']]
            own = {r[0] for r in data['segments']}; both = {r[0] for r in shared} & own
            data['segments'] = [r for r in data['segments'] if r[0] not in both]+[r for r in shared if r[0] in both]
            print(f"{len(both)} roads that go on into line A's tiles keep their heights: {sorted(both)}")
            data['segments'] += short_links(data['segments'], read(LOCAL/'road-surfaces-chennai-report.json')['junctions'])
            for n in [n for n in data['inputs'] if n.endswith('.json') and n.startswith(('assets/models/scenery/', 'tools/maps/')) and not n.endswith('road-finishes.json')]:
                data['inputs'].pop(n); own = beside(ROOT/n)
                data['inputs'][own.relative_to(ROOT).as_posix()] = S.file_digest(own) if own.exists() else None
            write(HEIGHTS, data)
    elif step == 'bridges':
        m = patched('road_bridges', OUTPUT=beside(ROOT/'assets/open_trackside/works/road_bridges.json')); build, foot = m.build, m.footbridges
        own = [(S.DINDIGUL, HEIGHTS)]
        m.OWN = m.OWN | {'w30747652'}   # Pallavaram: the station's own stands for it (game/station_walk_links_chennai.gd PLACES)
        m.build = lambda sources, c: build(own, c); m.footbridges = lambda c, sources: foot(c, own)
        sys.argv = ['x', f'--context={CONTEXT}', f"--report={LOCAL/'road-bridges-chennai-report.json'}"]; m.main()
    elif step == 'overbridges':
        import os
        os.chdir(ROOT)
        m = edited('find_road_overbridges', ('sorted(os.listdir(ROOT))', f'["{TILES.name}"]'), ('"data/terrain/road_overbridges.json"', '"data/terrain/road_overbridges-chennai.json"'))
        m.main()
    elif step in ('wide', 'added', 'decks', 'survey'):
        names = [(f'"{n}.json"', f'"{n}-chennai.json"') for n in ('added_gates', 'wide_roads', 'map_gates')]
        W = edited('wide_roads', *names, ('scenery/level-crossings.json', 'scenery/level-crossings-chennai.json'))
        W.HEIGHTS = [HEIGHTS]
        sys.argv = [step, *more, f'--context={CONTEXT}']
        if step == 'wide':
            if '--nodes' in more: import kerala_route
            else: sys.argv += ['--heights', str(W.HEIGHTS[0]), str(W.HEIGHTS[0])]
            m = W
        elif step == 'added': m = edited('added_gates', *names, ('data/terrain/level_crossings.json")["crossings"]', 'data/terrain/level_crossings-chennai.json")["crossings"]'))
        elif step == 'decks':
            m = edited('decks_over', ('road-decks.json"\nPAST', 'road-decks-chennai.json"\nPAST'), ('added_gates.json"', 'added_gates-chennai.json"'), ('.local/scenery-context.json', '.local/scenery-context-chennai.json'))
            sys.argv = [step]
        else:
            text = (HERE/'survey_roads.py').read_text(encoding='utf8')
            old = 'ROOT/"data/terrain/level_crossings.json"'
            assert old in text
            sys.argv += [f'--file={shifted.OUTPUT}', f'--report={report}']
            exec(compile(text.replace(old, 'ROOT/"data/terrain/level_crossings-chennai.json"'), str(HERE/'survey_roads.py'), 'exec'), dict(__name__='__main__', __file__=str(HERE/'survey_roads.py')))
            return
        m.main()
    elif step == 'audit':
        # `audit road_surfaces|parallel_roads|road_support|road_junctions`, over what chennai_works.gd -- roads wrote.
        name = more[0]; module = dict(road_surfaces='audit_road_surfaces', parallel_roads='audit_parallel_roads', road_support='check_road_support', road_junctions='check_road_junctions')[name]
        m = edited(module, ('data/routes/kerala_coast', 'data/routes/kerala_chennai'), *([('road-surfaces.json', 'road-surfaces-chennai.json')] if name in ('road_support', 'road_junctions') else []))
        sys.argv = [name, f'--context={CONTEXT}', f"--output={LOCAL/f'audit-{name}-chennai.json'}"]
        if name == 'road_junctions': sys.argv += [f'--profiles={HEIGHTS}', f"--report={LOCAL/'road-surfaces-chennai-report.json'}"]
        else: sys.argv += [f"--triangles={LOCAL/'road-render-chennai.jsonl'}"]
        text = (HERE/f'{module}.py').read_text(encoding='utf8'); i = text.index('if __name__')
        code = 'if True:\n'+text[i:].split('\n', 1)[1]      # (what the tool does when it is started by itself)
        exec(compile(code.replace('data/routes/kerala_coast', 'data/routes/kerala_chennai'), module, 'exec'), m.__dict__)
    elif step == 'check':
        data = read(HEIGHTS); wrong = [n for n, d in data['inputs'].items() if (S.file_digest(ROOT/n) if (ROOT/n).exists() else None) != d]
        print(f"{len(data['inputs'])} inputs of the road heights, {len(wrong)} changed since: {wrong[:8]}; {len(data['segments'])} pieces")
        raise SystemExit(1 if wrong else 0)
    else: raise SystemExit(__doc__)


if __name__ == '__main__':
    main()
