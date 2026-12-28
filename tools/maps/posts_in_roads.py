# posts_in_roads.py: overhead posts that stand in the carriageway of a road beside the line (565 of 32,938 on 28 December 2026,
# 261 after docs/road-shifts.md). Streets the game leaves out because they lie on the rails do not count.
# Run tools/export_scenery_context.gd first; PYTHONPATH=.local/kerala-route/python. Reads only.
import sys,json,re,collections
from road_surfaces import *
import road_surfaces as R
import shifted_roads
ctx=json.load(open('.local/scenery-context.json'))
posts=set()
undrawn={w for n in ('','-extension') for w in json.load(open(f'assets/models/scenery/road-surfaces{n}.json'))['station_pedestrian_ways']}
for o in ctx['overhead']:
    posts.add((round(o['a'][0],2),round(o['a'][1],2)))
seen=set(); lines=[]; info=[]
for src in (COAST,DINDIGUL):
    for p in tile_paths(src) if 'tile_paths' in dir(R) else []:
        tx,tz=(int(v) for v in re.findall(r'-?\d+',p.stem)[-2:])
        t=json.loads(p.read_text(encoding='utf8'))
        for f in shifted_roads.apply((tx,tz),t.get('features',[])):
            if f['kind']!='road' or f['id'] in undrawn: continue
            g=f['tags']; k=g.get('highway')
            if k in ('proposed','construction','steps','footway','path','cycleway','track','pedestrian') or g.get('tunnel','no')!='no': continue
            q=affinity.translate(shape(f['geometry']),tx*512,tz*512)
            for l in getattr(q,'geoms',[q]):
                if l.length>.01: lines.append(l); info.append((f['id'],k,WIDTHS.get(k,DEFAULT_WIDTH),g.get('bridge'),g.get('name','')))
print(len(posts),'posts',len(lines),'road pieces')
tree=STRtree(lines); hit=collections.Counter(); where=collections.defaultdict(list)
for x,z in posts:
    pt=Point(x,z); best=None
    for i in tree.query(pt.buffer(6)):
        d=lines[i].distance(pt); w=info[i][2]*.5
        if d<w+.2 and (best is None or d-w<best[0]): best=(d-w,i)
    if best:
        w=info[best[1]]; hit[w[1]]+=1; where[w[0]].append((x,z,round(best[0],1)))
print(sum(hit.values()),'posts in a road',hit.most_common())
for k,v in sorted(where.items(),key=lambda a:-len(a[1]))[:15]:
    i=next(j for j,n in enumerate(info) if n[0]==k); print(len(v),info[i],v[0],v[-1])
