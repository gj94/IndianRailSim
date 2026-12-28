"""Coconut palms, built leaflet card by leaflet card: near, middle, coarse and far levels and the shapes that
cast their shadows. Run with Blender's Python (numpy only), then tools/build_trees.gd:
  "C:/Program Files/Blender Foundation/Blender 5.2/5.2/python/bin/python.exe" tools/blender/trees/palms.py
Every number that makes one palm differ from another stands in PALMS.
"""
import sys
from pathlib import Path
import numpy as np
from treemesh import Mesh, unit

OUT = Path(__file__).resolve().parents[3] / '.local/trees'
DOWN = np.array([0, -1.0, 0])
# parts of palm_leaf (palm_maps.py), v from the top
ROWS = {'close': (0.0, 576 / 2048), 'loose': (576 / 2048, 1152 / 2048), 'dry': (1152 / 2048, 1664 / 2048)}
PARTS = (1664 / 2048, 1.0)
def part(x0, x1, inset=6 / 2048):
    return (x0 / 2048 + inset, x1 / 2048 - inset, PARTS[0] + inset, PARTS[1] - inset)
MIDRIB, FIBRE, FLOWER, NUT, SPATHE, STUB = part(0, 256), part(256, 768), part(768, 1280), part(1280, 1536), part(1536, 1792), part(1792, 2048)

PALMS = {
    # height of the trunk, how far its top stands out and which way it curves, thickness, fronds, their length,
    # how far the oldest hang, dry ones, bunches of nuts
    'Coconut_Tall_A': dict(seed=11, trunk=11.9, lean=1.0, curve=1.7, sway=.25, foot=.20, top=.115, fronds=33, length=4.7, oldest=-62, dry=2, bunches=4),
    'Coconut_Leaning_B': dict(seed=23, trunk=8.95, lean=3.05, curve=1.45, sway=-.35, foot=.21, top=.125, fronds=31, length=4.6, oldest=-55, dry=2, bunches=5),
    'Coconut_Juvenile_C': dict(seed=37, trunk=.75, lean=.05, curve=1.0, sway=0, foot=.17, top=.13, fronds=14, length=4.1, oldest=4, dry=1, bunches=0, young=True),
    'Coconut_Old_D': dict(seed=41, trunk=17.2, lean=1.9, curve=2.1, sway=.55, foot=.19, top=.095, fronds=27, length=4.0, oldest=-68, dry=3, bunches=3),
    'Coconut_Garden_E': dict(seed=59, trunk=5.6, lean=.45, curve=1.3, sway=.12, foot=.22, top=.14, fronds=35, length=4.8, oldest=-48, dry=2, bunches=6),
    # the areca: a ringed pole as thick as an arm, a smooth green shaft, a handful of short broad fronds
    'Areca_A': dict(seed=67, trunk=12.6, lean=.35, curve=1.3, sway=.18, foot=.085, top=.060, fronds=10, length=2.35, oldest=-34, dry=0, bunches=1, shaft=.95),
}
# Levels: leaflet cards a side, rows along a leaflet, midrib segments and sides, trunk rings a metre and sides, nut rings
LEVELS = [
    dict(cards=14, rows=4, rib=7, rib_sides=3, trunk=1.6, sides=11, nut=(5, 7), fibre=8, flower=3),
    dict(cards=8, rows=3, rib=5, rib_sides=3, trunk=1.0, sides=7, nut=(3, 5), fibre=6, flower=2),
    dict(cards=5, rows=3, rib=4, rib_sides=0, trunk=.6, sides=5, nut=(2, 4), fibre=4, flower=1),
    dict(cards=3, rows=2, rib=3, rib_sides=0, trunk=.4, sides=4, nut=None, fibre=3, flower=0),
]


def curve_at(x, xs, ys):
    return float(np.interp(x, xs, ys))


class Palm:
    def __init__(self, name):
        self.name, self.p = name, PALMS[name]
        p = self.p
        rng = np.random.default_rng(p['seed'])
        h = p['trunk']
        self.crown = np.array([p['lean'] + p['sway'] * 0, h, 0.0])
        self.fronds = []
        n = p['fronds']
        dry_from = n - p['dry']
        for k in range(n):
            age = (k / (n - 1)) ** .88
            if p.get('young'):
                rise = curve_at(age, [0, .3, .7, 1], [86, 76, 60, p['oldest'] + 34])
                arch = curve_at(age, [0, .4, 1], [18, 56, 84])
                length = p['length'] * curve_at(age, [0, .25, 1], [.70, 1.0, .86])
            else:
                rise = curve_at(age, [0, .10, .32, .58, .82, 1], [84, 70, 46, 16, -20, p['oldest']])
                arch = curve_at(age, [0, .10, .35, .7, 1], [14, 38, 62, 60, 34])
                length = p['length'] * curve_at(age, [0, .10, .25, .8, 1], [.62, .86, 1.0, 1.0, .90])
            self.fronds.append(dict(
                turn=np.radians(137.5 * k + 71 * p['seed'] + rng.normal(0, 9)), age=age, rise=np.radians(rise + rng.normal(0, 5)),
                arch=np.radians(arch * rng.uniform(.8, 1.2)), length=length * rng.uniform(.92, 1.06),
                twist=np.radians(rng.normal(0, 34)) * min(1.0, age * 2.2), swing=np.radians(rng.normal(0, 9)),
                lift=curve_at(age, [0, .2, .5, 1], [.70, .36, .08, -.15]),
                droop=curve_at(age, [0, .15, .5, 1], [.50, 1.30, 2.05, 2.3]) * rng.uniform(.78, 1.22),
                row='dry' if k >= dry_from else ('close' if rng.random() < .38 else 'loose'), offset=int(rng.integers(0, 64)) / 64.0,
                tone=self._tone(age, k >= dry_from, rng), foot=h - .10 - .42 * age if not p.get('young') else .30 + .35 * (1 - age),
                rough=rng.normal(0, 1, (2, 17, 3))))

    @staticmethod
    def _tone(age, dry, rng):
        """Tint: the spear and young fronds yellow-green, the crown's middle deep green, the old ones yellow."""
        jitter = rng.uniform(.90, 1.10)
        if dry:
            return np.array([1.12, 1.0, .92]) * jitter
        t = np.array([curve_at(age, [0, .12, .35, .75, .9, 1], [1.22, 1.10, .98, 1.0, 1.32, 1.55]),
                      curve_at(age, [0, .12, .35, .75, .9, 1], [1.18, 1.08, 1.0, .98, 1.08, 1.12]),
                      curve_at(age, [0, .12, .35, .75, .9, 1], [.95, .95, 1.0, .95, .80, .70])])
        return t * jitter

    def trunk_at(self, y):
        p = self.p
        f = np.clip(np.asarray(y) / p['trunk'], 0, 1)
        x = p['lean'] * f ** p['curve'] + p['sway'] * np.sin(f * np.pi) * .5
        z = p['sway'] * np.sin(f * np.pi * 2) * .35
        return np.stack([x, np.asarray(y, float), z], -1)

    def radius(self, y):
        p = self.p
        f = np.clip(np.asarray(y) / p['trunk'], 0, 1)
        return p['top'] + (p['foot'] * .82 - p['top']) * (1 - f) ** 1.4 + p['foot'] * .95 * np.exp(-np.asarray(y) / .38)

    def rachis(self, f, s):
        """Points along a frond's midrib and its frame: ahead, up (off its upper face), side."""
        s = np.asarray(s, float)
        fine = np.linspace(0, 1, 65)
        rise = f['rise'] - f['arch'] * fine ** 1.35
        turn = f['turn'] + f['swing'] * fine ** 2
        d = np.stack([np.cos(rise) * np.cos(turn), np.sin(rise), np.cos(rise) * np.sin(turn)], -1)
        step = np.concatenate([[[0, 0, 0]], (d[1:] + d[:-1]) * .5 / 64], 0)
        line = np.cumsum(step, 0) * f['length']
        root = self.trunk_at(min(f['foot'], self.p['trunk'])) + np.array([0, f['foot'] - min(f['foot'], self.p['trunk']), 0])
        root = root + np.array([np.cos(f['turn']), 0, np.sin(f['turn'])]) * self.p['top'] * .7
        at = np.stack([np.interp(s, fine, line[:, k]) for k in range(3)], -1) + root
        ahead = unit(np.stack([np.interp(s, fine, d[:, k]) for k in range(3)], -1))
        t = np.interp(s, fine, turn)
        side = np.stack([-np.sin(t), 0 * t, np.cos(t)], -1)
        up = np.cross(side, ahead)
        up *= np.sign(up[:, 1:2] + 1e-6) if f['rise'] > -.5 else 1
        roll = f['twist'] * s ** 1.5
        c, n = np.cos(roll)[:, None], np.sin(roll)[:, None]
        return at, ahead, up * c + side * n, side * c - up * n

    def leaflets(self, f, s, sign, t, rough):
        """Leaflets rooted at s on one side of the frond: their points at each share t of their length."""
        at, ahead, up, side = self.rachis(f, s)
        k = np.clip((s - .2) / .8, 0, 1)
        long = np.interp(k, [0, .12, .4, .75, 1], [.58, .88, 1.0, .78, .36]) * 1.18 * (f['length'] / 4.7) ** .5
        forward = np.radians(np.interp(k, [0, .5, 1], [18, 34, 62]) + rough[:, 0] * 8)
        lift = f['lift'] * np.interp(k, [0, 1], [1.1, .7]) + rough[:, 1] * .24
        droop = f['droop'] * np.exp(rough[:, 2] * .34)
        d = unit(sign * side * np.cos(forward)[:, None] + ahead * np.sin(forward)[:, None] + up * lift[:, None])
        fine = 12
        p, points, last = at.copy(), [at.copy()], 0.0
        steps = np.linspace(0, 1, fine + 1)
        track = [at.copy()]
        for i in range(fine):
            m = (steps[i] + steps[i + 1]) * .5
            now = unit(d + DOWN * (droop * m ** 1.1)[:, None])
            p = p + now * (long / fine)[:, None]
            track.append(p.copy())
        track = np.array(track)
        return np.stack([[np.interp(t, steps, track[:, j, a]) for a in range(3)] for j in range(len(s))], 0).transpose(2, 0, 1), long

    def build(self, level):
        q = LEVELS[level]
        mesh = Mesh()
        p = self.p
        # trunk
        n = max(int(p['trunk'] * q['trunk']), 2)
        y = np.concatenate([[-.25, 0, .22, .55, 1.1], np.linspace(1.1, p['trunk'] + .02, n + 1)[1:]]) if level < 2 else np.concatenate([[-.25, .35], np.linspace(1.1, p['trunk'], n)])
        if p.get('young'):
            y = np.array([-.2, .1, .4, p['trunk']])
        light = np.interp(y, [0, 1.5, p['trunk'] - 2.0, p['trunk']], [.72, 1.0, 1.0, .55])
        colour = np.stack([np.full_like(y, .5)] * 3 + [light], -1)
        path = self.trunk_at(np.maximum(y, 0)); path[:, 1] = y
        mesh.tube('wood', path, self.radius(np.maximum(y, 0)), q['sides'], (0, 1, 0, 0), colour, v_scale=2.4)
        # the fibre round the feet of the fronds
        rng = np.random.default_rng(p['seed'] + 7)
        top = self.trunk_at(p['trunk'])
        k = q['fibre']
        a = np.linspace(0, 2 * np.pi, k + 1)
        low, high = (-.62, .52) if not p.get('young') else (-.45, .5)
        ring = np.stack([np.cos(a), 0 * a, np.sin(a)], -1)
        if p.get('shaft'):
            rows = np.stack([top + ring * (p['top'] * 1.1) + [0, -p['shaft'], 0], top + ring * p['top'] * 1.55 + [0, -p['shaft'] * .72, 0], top + ring * .045 + [0, .25, 0]])
            uu = np.linspace(MIDRIB[0], MIDRIB[1], k + 1)
            mesh.grid('leaf', rows, np.stack([np.stack([uu, np.full(k + 1, v)], -1) for v in (MIDRIB[3], (MIDRIB[2] + MIDRIB[3]) * .5, MIDRIB[2])]), (.42, .52, .40, .8), normal=np.repeat(ring[None], 3, 0))
        base = top + ring * (p['top'] + .02) + np.array([0, low, 0])
        mid = top + ring * (p['top'] + .16) + np.array([0, (low + high) * .5, 0])
        head = top + ring * .13 + np.array([0, high, 0])
        u = np.linspace(FIBRE[0], FIBRE[1], k + 1)
        uv = np.stack([np.stack([u, np.full(k + 1, v)], -1) for v in (FIBRE[3], (FIBRE[2] + FIBRE[3]) * .5, FIBRE[2])], 0)
        if not p.get('shaft'):
            mesh.grid('leaf', np.stack([base, mid, head]), uv, (.5, .5, .5, .5))
        for f in self.fronds:
            self.frond(mesh, f, q, level)
        if p['bunches']:
            self.fruit(mesh, q, rng)
        return mesh

    def frond(self, mesh, f, q, level):
        tone = np.clip(f['tone'] * .5, 0, 1)
        start = .20 if not self.p.get('young') else .16
        edges = np.linspace(start, 1.0, q['cards'] + 1)
        # closer together towards the tip, where the leaflets are short
        v0, v1 = ROWS[f['row']]
        t = np.linspace(0, 1, q['rows'])
        inner = np.interp(f['age'], [0, .5, 1], [.92, .80, .74])
        for side, sign in enumerate((1, -1)):
            # Each card's own set of leaflets hangs a little differently; the coarser levels take the average.
            fine = np.linspace(start, 1.0, 17)
            for i in range(q['cards']):
                a, b = edges[i], edges[i + 1]
                mid = (a + b) * .5
                rough = np.array([np.interp(mid, fine, f['rough'][side][:, j]) for j in range(3)]) * (1.0 if level < 2 else .6)
                over = (b - a) * (.10 if level == 0 else 0.0)
                s = np.array([a - over, b + over])
                points, _ = self.leaflets(f, np.clip(s, start, 1.0), sign, t, np.stack([rough, rough]))
                u = (s - start) / (1 - start) + f['offset'] + side * .37
                if sign < 0:
                    pass
                uv = np.stack(np.broadcast_arrays(u[None], (v1 - 4 / 2048 + (v0 - v1 + 6 / 2048) * t)[:, None]), -1)
                k = (s - start) / (1 - start)
                light = np.clip(inner * (.50 + .50 * np.minimum(k * 3.0, 1.0)), 0, 1)[None] * (.86 + .14 * t[:, None])
                c = np.concatenate([np.broadcast_to(tone, (len(t), 2, 3)), light[..., None]], -1)
                mesh.grid('leaf', points, uv, c)
        # midrib
        s = np.linspace(0, .97, q['rib'] + 1)
        at, ahead, up, across = self.rachis(f, s)
        wide = np.interp(s, [0, .05, .2, 1], [.085, .055, .034, .008]) * (1.0 if level < 2 else 1.4)
        shade = np.clip(np.interp(s, [0, .25, 1], [.45, .85, 1.0]) * (.75 + .25 * inner), 0, 1)
        rib_tone = tone if f['row'] != 'dry' else np.array([.50, .40, .34])
        C = np.concatenate([np.broadcast_to(rib_tone, (len(s), 3)), shade[:, None]], -1)
        V = np.interp(s, [0, 1], [MIDRIB[3], MIDRIB[2]])
        if q['rib_sides']:
            ring = [across, up * .55, -across, -up * .8, across]
            P = np.stack([at + r * wide[:, None] for r in ring], 1)
            N = np.stack([unit(r) for r in ring], 1)
            U = np.array([0, .5, 1, .5, 0]) * (MIDRIB[1] - MIDRIB[0]) + MIDRIB[0]
            uv = np.stack(np.broadcast_arrays(U[None], V[:, None]), -1)
            mesh.grid('leaf', P, uv, np.repeat(C[:, None], 5, 1), normal=N)
        else:
            P = np.stack([at + across * wide[:, None], at - across * wide[:, None]], 1)
            uv = np.stack(np.broadcast_arrays(np.array([MIDRIB[0], MIDRIB[1]])[None], V[:, None]), -1)
            mesh.grid('leaf', P, uv, np.repeat(C[:, None], 2, 1), normal=np.repeat(up[:, None], 2, 1))

    def fruit(self, mesh, q, rng):
        p = self.p
        top = self.trunk_at(p['trunk'])
        for b in range(p['bunches']):
            turn = 2.4 * b + rng.normal(0, .25)
            out = np.array([np.cos(turn), 0, np.sin(turn)])
            heart = top + out * .42 + np.array([0, -.42 - .12 * (b % 3), 0])
            nuts = int(rng.integers(5, 10))
            ripe = b / max(p['bunches'] - 1, 1)
            tint = np.array([.46 + .12 * ripe, .52 - .02 * ripe, .46 - .06 * ripe])
            spots = [(rng.normal(0, .13, 3) * [1, 1.15, 1], rng.uniform(.095, .135)) for _ in range(nuts)]
            if q['nut']:
                for offset, r in spots:
                    mesh.ball('leaf', heart + offset, r, q['nut'][0], q['nut'][1], NUT, (*np.clip(tint, 0, 1), .62), axis=unit(out + rng.normal(0, .3, 3)))
            else:
                mesh.ball('leaf', heart, .25, 2, 4, NUT, (*np.clip(tint, 0, 1), .55))
        for k in range(q['flower']):
            turn = 1.1 + 2.1 * k
            out = np.array([np.cos(turn), 0, np.sin(turn)])
            side = np.array([-np.sin(turn), 0, np.cos(turn)])
            root = top + out * .15 + np.array([0, .05, 0])
            tip = root + out * .75 + np.array([0, .30, 0])
            P = np.stack([np.stack([tip - side * .38, tip + side * .38]), np.stack([root - side * .30, root + side * .30])])
            uv = np.array([[[FLOWER[0], FLOWER[2]], [FLOWER[1], FLOWER[2]]], [[FLOWER[0], FLOWER[3]], [FLOWER[1], FLOWER[3]]]])
            mesh.grid('leaf', P, uv, (.5, .5, .5, .85))

    def shadow(self, teeth, trunk_sides=5, share=1.0):
        """What casts the palm's shadow: the trunk and one narrow blade for every few leaflets, solid, so the
        shadow map needs no picture and the shadow still has fingers."""
        mesh = Mesh()
        p = self.p
        y = np.array([-.2, .4, p['trunk'] * .35, p['trunk'] * .7, p['trunk'] + .3]) if not p.get('young') else np.array([-.2, .4, 1.1])
        path = self.trunk_at(np.clip(y, 0, p['trunk'])); path[:, 1] = y
        mesh.tube('shadow', path, self.radius(np.maximum(y, 0)), trunk_sides, (0, 1, 0, 1), (1, 1, 1, 1))
        for f in self.fronds:
            edges = np.linspace(.2, 1.0, teeth + 1)
            for side, sign in enumerate((1, -1)):
                fine = np.linspace(.2, 1.0, 17)
                rough = np.stack([[np.interp(m, fine, f['rough'][side][:, j]) for j in range(3)] for m in edges], 0)
                points, _ = self.leaflets(f, edges, sign, np.array([0, .55, .97]), rough)
                thick = (.5 if f['row'] == 'dry' else .82) * share
                for i in range(teeth):
                    a, b = points[:, i], points[:, i + 1]
                    m = (a + b) * .5
                    a0, b0 = m[0] + (a[0] - m[0]) * thick * 1.1, m[0] + (b[0] - m[0]) * thick * 1.1
                    a1, b1 = m[1] + (a[1] - m[1]) * thick, m[1] + (b[1] - m[1]) * thick
                    P = np.stack([np.stack([a0, b0]), np.stack([a1, b1]), np.stack([m[2], m[2]])])
                    mesh.grid('shadow', P, np.stack(np.broadcast_arrays(np.array([0., 1.])[None], np.array([0., .5, 1.])[:, None]), -1), (1, 1, 1, 1))
        return mesh


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    only = next((a[7:].split(',') for a in sys.argv if a.startswith('--only=')), list(PALMS))
    for name in only:
        palm = Palm(name)
        for level in range(len(LEVELS)):
            mesh = palm.build(level)
            lo, hi = mesh.bounds()
            mesh.write(OUT / f'{name}_{level}.tree')
            print(f'PALM {name} level {level}: {mesh.triangles()} triangles, {lo.round(2)} to {hi.round(2)}, crown {palm.crown.round(2)}')
        for step, teeth in (('shadow', 14), ('shadow_far', 7), ('shadow_least', 3)):
            mesh = palm.shadow(teeth, {14: 6, 7: 4, 3: 3}[teeth], {14: 1.0, 7: 1.0, 3: .9}[teeth])
            mesh.write(OUT / f'{name}_{step}.tree', plain=('shadow',))
            print(f'PALM {name} {step}: {mesh.triangles()} triangles')


if __name__ == '__main__':
    main()
