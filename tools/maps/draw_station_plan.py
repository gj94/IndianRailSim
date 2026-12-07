"""Draw the laid track round a station (tools/dump_station_tracks.gd's JSON) over
the mapped track (a rails.json extract: ways with `points` in map metres), along
the coast axis: left to right is rising chainage (north to south), sideways is
stretched, west is up. Mapped ways are grey (platforms outlined), laid edges
coloured: green running, yellow platform roads, orange crossovers and turnouts,
purple depot roads; red ticks are signals, white dots switches.

  python -I tools/maps/draw_station_plan.py <dump.json> <out.png> [--rails=<rails.json>]
      [--from=-1800 --to=900 --stretch=12 --lat=45 --title=...]
"""
import json, math, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
import os
CACHE = Path(os.environ.get('KERALA_ROUTE_CACHE', ROOT/'.local/kerala-route'))
sys.path.insert(0, str(CACHE/'python'))
import numpy as np
from PIL import Image, ImageDraw


class Axis:
    """Chainage and lateral (positive to the builder's + side) of a map point on the coast axis."""
    def __init__(self, lo, hi):
        r = json.loads((ROOT/'data/routes/kerala_coast/route.json').read_text(encoding='utf-8'))
        a = np.array([[p[0], p[2]] for p in r['alignment']]); c = np.array(r['chainage'])
        i, j = np.searchsorted(c, lo), np.searchsorted(c, hi)
        self.a, self.c = a[i:j], c[i:j]

    def at(self, p):
        p = np.asarray(p, float); d = self.a[1:]-self.a[:-1]; L = (d**2).sum(1)
        t = np.clip(((p-self.a[:-1])*d).sum(1)/L, 0, 1); q = self.a[:-1]+d*t[:, None]
        i = ((p-q)**2).sum(1).argmin()
        dx, dz = d[i]/math.sqrt(L[i]); v = p-q[i]
        return float(self.c[i]+t[i]*(self.c[i+1]-self.c[i])), float(v[0]*-dz+v[1]*dx)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    opt = dict(a[2:].split('=', 1) for a in sys.argv[1:] if a.startswith('--'))
    dump = json.loads(Path(args[0]).read_text(encoding='utf-8'))
    s0 = float(dump['s']); lo = float(opt.get('from', -1800)); hi = float(opt.get('to', 900))
    stretch = float(opt.get('stretch', 12)); half = float(opt.get('lat', 45))
    axis = Axis(s0+lo-3000, s0+hi+3000)
    W = int(opt.get('width', 2600)); scale = W/(hi-lo); H = int(2*half*scale*stretch)+60
    img = Image.new('RGB', (W, H), (16, 24, 28)); draw = ImageDraw.Draw(img)

    def px(s, lat): return ((s-s0-lo)*scale, H/2-30-lat*scale*stretch+30)

    def line(points, colour, width):
        # a straight piece of map is not straight along a curving axis: points every 5 m
        dense = [points[0]]
        for p in points[1:]:
            n = max(1, int(math.dist(dense[-1], p)/5.0)); o = dense[-1]
            dense += [[o[0]+(p[0]-o[0])*k/n, o[1]+(p[1]-o[1])*k/n] for k in range(1, n+1)]
        q = [px(*axis.at(p)) for p in dense]
        q = [p for p in q if -200 < p[0] < W+200 and -400 < p[1] < H+400]
        if len(q) > 1: draw.line(q, fill=colour, width=width)

    if 'rails' in opt:
        rails = json.loads(Path(opt['rails']).read_text(encoding='utf-8'))
        for w in rails['ways']:
            t = w['tags']
            if t.get('railway') == 'platform': line(w['points'], (70, 95, 120), 1)
            elif t.get('railway') == 'rail': line(w['points'], (120, 120, 120), 3)
    for e in dump['edges']:
        i = e['id']
        colour = (110, 210, 150)
        if e['depot'] or '_DEPOT_' in i: colour = (190, 120, 220)
        elif 'XOVER' in i or 'LADDER' in i or 'LEAD' in i or 'TURN' in i or e['kmh'] <= 36: colour = (255, 170, 60)
        if i in dump['roads']: colour = (250, 235, 90)
        line(e['points'], colour, 1)
        for sig in e['signals']:
            k = min(len(e['points'])-1, max(0, int(round(sig['s']/max(e['length'], 1e-6)*(len(e['points'])-1)))))
            x, y = px(*axis.at(e['points'][k]))
            draw.line([(x, y-5), (x, y+5)], fill=(255, 60, 60), width=1)
    ends = {}
    for e in dump['edges']:
        ends[e['a']] = e['points'][0]; ends[e['b']] = e['points'][-1]
    for node in dump['switches']:
        if node in ends:
            x, y = px(*axis.at(ends[node]))
            draw.ellipse([x-2, y-2, x+2, y+2], fill=(255, 255, 255))
    for m in range(int(lo//100)*100, int(hi)+1, 100):
        x = (m-lo)*scale
        draw.line([(x, H-16), (x, H-8)], fill=(130, 130, 130))
        if m % 200 == 0: draw.text((x+2, H-14), str(m), fill=(150, 150, 150))
    for lat in range(-int(half), int(half)+1, 5):
        y = px(s0, lat)[1]
        draw.line([(0, y), (6, y)], fill=(130, 130, 130))
        if lat % 10 == 0: draw.text((8, y-5), str(lat), fill=(150, 150, 150))
    draw.text((60, 6), opt.get('title', '%s: laid track (colour) over mapped track (grey); metres south of the station node, sideways x%g, west up' % (dump['station'], stretch)), fill=(230, 230, 230))
    img.save(args[1]); print(args[1], img.size)


if __name__ == '__main__':
    main()
