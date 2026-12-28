"""The broad-leaved trees and the bushes: a trunk, limbs that reach for clumps, sprays of leaves on the clumps.
Four levels and three shadow shapes each, as palms.py. Run the same way, then tools/build_trees.gd.
A spray is a card with a picture of a twig (twig_maps.py); its normals lean towards the outside of its clump,
so a crown is lit as rounded masses with dark hollows, as a real one is.
"""
import sys
from pathlib import Path
import numpy as np
from treemesh import Mesh, unit
from palms import PALMS

OUT = Path(__file__).resolve().parents[3] / '.local/trees'
CELLS = ['mango', 'mango_flush', 'jack', 'jack_open', 'rubber', 'rubber_open', 'neem', 'neem_open',
         'fine', 'fine_open', 'thorn', 'thorn_open', 'teak', 'bush', 'bush_flower', 'bush_long']

# height, width: as made; base: where the leaves begin; fork: where the trunk parts; foot: its radius at breast height
# shape: how the clumps lie: dome, umbrella (a wide shallow top), oval, tiers (a leading trunk with side limbs)
# clumps, sprays a clump, the length of a spray (m); hang: how far sprays bend down
# masses: how many rounded masses the crown is made of (MASSES by shape), pull: how far each draws its clumps together:
# the more, the wider the dark seams and the gaps the sky shows through
TREES = {
    'Mango_A': dict(seed=3, height=9.6, width=9.2, base=1.5, fork=1.7, foot=.27, limbs=5, clumps=30, sprays=15, spray=1.45, cells=['mango'] * 7 + ['mango_flush'], shape='dome', hang=.35, tone=(1, 1, 1)),
    'Mango_B': dict(seed=8, height=13.2, width=8.8, base=2.0, fork=2.6, foot=.34, limbs=6, clumps=38, sprays=15, spray=1.6, cells=['mango'], shape='oval', hang=.35, tone=(.95, .98, .95)),
    'Jackfruit_A': dict(seed=13, height=11.4, width=7.2, base=1.9, fork=2.4, foot=.22, limbs=6, clumps=27, sprays=15, spray=1.35, cells=['jack', 'jack', 'jack_open'], shape='oval', hang=.15, tone=(1, 1, 1), fruit=6),
    'Forest_A': dict(seed=17, height=16.5, width=9.0, base=6.0, fork=6.2, foot=.24, limbs=6, clumps=31, sprays=14, spray=1.7, cells=['jack', 'jack_open', 'mango'], shape='oval', hang=.2, tone=(1.0, 1.02, .95)),
    'Rain_A': dict(seed=21, height=12.0, width=17.0, base=5.2, fork=2.9, foot=.42, limbs=7, clumps=46, sprays=13, spray=1.75, cells=['fine', 'fine_open'], shape='umbrella', hang=.12, tone=(1.02, 1.02, .95)),
    'Tamarind_A': dict(seed=27, height=11.6, width=11.6, base=2.7, fork=2.2, foot=.38, limbs=6, clumps=36, sprays=15, spray=1.55, cells=['fine', 'fine', 'fine_open'], shape='dome', hang=.45, tone=(.95, .96, .95)),
    'Rubber_A': dict(seed=31, height=14.2, width=5.6, base=6.6, fork=5.4, foot=.115, limbs=4, clumps=14, sprays=11, spray=1.35, cells=['rubber', 'rubber_open'], shape='oval', hang=.35, tone=(1, 1, 1), upright=True, pale=True),
    'Rubber_B': dict(seed=36, height=12.6, width=5.0, base=5.4, fork=4.6, foot=.10, limbs=3, clumps=12, sprays=11, spray=1.3, cells=['rubber_open', 'rubber'], shape='oval', hang=.35, tone=(1.06, 1.03, .95), upright=True, pale=True),
    'Neem_A': dict(seed=43, height=9.8, width=8.8, base=2.6, fork=2.3, foot=.21, limbs=5, clumps=28, sprays=13, spray=1.3, cells=['neem', 'neem_open'], shape='dome', hang=.4, tone=(1, 1, 1)),
    'Neem_B': dict(seed=47, height=12.4, width=9.6, base=3.4, fork=2.9, foot=.27, limbs=6, clumps=32, sprays=13, spray=1.45, cells=['neem_open', 'neem'], shape='dome', hang=.4, tone=(1.05, 1.02, .92)),
    'Thorn_A': dict(seed=51, height=4.4, width=6.0, base=1.0, fork=.35, foot=.085, limbs=6, clumps=22, sprays=9, spray=1.0, cells=['thorn', 'thorn_open'], shape='umbrella', hang=.25, tone=(1, 1, 1), stems=True),
    'Thorn_B': dict(seed=56, height=6.4, width=5.8, base=1.8, fork=1.2, foot=.10, limbs=4, clumps=20, sprays=10, spray=1.1, cells=['thorn_open', 'thorn'], shape='dome', hang=.35, tone=(1.05, 1.0, .95)),
    'Teak_A': dict(seed=61, height=14.6, width=6.0, base=5.0, fork=12.0, foot=.17, limbs=9, clumps=20, sprays=10, spray=1.5, cells=['teak'], shape='tiers', hang=.2, tone=(1, 1, 1), pale=True),
    'Banyan_A': dict(seed=67, height=13.6, width=17.0, base=3.8, fork=2.4, foot=.62, limbs=8, clumps=52, sprays=15, spray=1.7, cells=['jack', 'jack_open'], shape='dome', hang=.15, tone=(.98, 1.02, .92), roots=16, masses=13, pull=.46),
    'Cashew_A': dict(seed=71, height=5.4, width=7.6, base=.9, fork=.8, foot=.15, limbs=6, clumps=25, sprays=12, spray=1.2, cells=['jack_open', 'jack'], shape='dome', hang=.15, tone=(1.12, 1.08, .95)),
    'Garden_A': dict(seed=77, height=4.7, width=3.9, base=.15, fork=.5, foot=.055, limbs=6, clumps=17, stems=True, sprays=10, spray=.85, cells=['bush', 'jack_open'], shape='dome', hang=.15, tone=(1.05, 1.05, 1)),
    'Garden_B': dict(seed=83, height=5.4, width=3.7, base=.6, fork=.9, foot=.05, limbs=4, clumps=13, sprays=9, spray=.95, cells=['bush_long', 'neem_open'], shape='oval', hang=.4, tone=(1.05, 1.05, 1)),
    'Casuarina_A': dict(seed=89, height=15.5, width=5.0, base=2.6, fork=13.5, foot=.14, limbs=16, clumps=19, sprays=8, spray=1.25, cells=['thorn', 'thorn_open'], shape='tiers', hang=.75, tone=(.68, .78, .80)),
    'Bush_A': dict(seed=91, height=1.75, width=2.0, base=0, fork=.08, foot=.022, limbs=5, clumps=9, sprays=9, spray=.74, cells=['bush', 'bush'], shape='mound', hang=.1, tone=(1, 1, 1), stems=True, small=True),
    'Bush_B': dict(seed=95, height=1.9, width=1.7, base=.05, fork=.10, foot=.02, limbs=5, clumps=9, sprays=9, spray=.74, cells=['bush_flower', 'bush', 'bush'], shape='mound', hang=.1, tone=(1, 1, 1), stems=True, small=True),
    'Bush_C': dict(seed=99, height=1.6, width=2.2, base=0, fork=.06, foot=.02, limbs=6, clumps=9, sprays=9, spray=.76, cells=['bush_long', 'fine_open'], shape='mound', hang=.3, tone=(1.08, 1.02, .85), stems=True, small=True),
    # a pepper vine on an areca palm: a column of leaves about its trunk (palms.py Areca_A), from the ground to two thirds
    'Pepper_A': dict(seed=103, height=8.4, width=1.15, base=.1, fork=.1, foot=.02, limbs=1, clumps=13, sprays=9, spray=.52, cells=['bush', 'jack', 'jack_open'], shape='column', hang=.55, tone=(.92, .98, .90), stems=True, small=True, bare=True),
}
# share of the sprays, how much larger the rest are, whether they are folded, sides of trunk, limb and branch
# A real crown is many small tufts with dark gaps between them: so many more clumps than the table says, of smaller sprays
DENSE, SMALLER = 2.4, .92
MASSES = dict(dome=(8, .40), oval=(9, .40), umbrella=(14, .52), mound=(4, .28))
# Less leaf area in the farther levels (0.6, 0.5 and 0.4 of the first) was tried: no faster at Lakkiti at 4K, and holes in the crowns.
LEVELS = [
    dict(share=1.0, grow=1.0, fold=False, trunk=10, limb=6, branch=4, rings=9),
    dict(share=.42, grow=1.42, fold=False, trunk=7, limb=4, branch=3, rings=6),
    dict(share=.17, grow=2.05, fold=False, trunk=5, limb=3, branch=0, rings=4),
    dict(share=.075, grow=2.8, fold=False, trunk=4, limb=0, branch=0, rings=3),
]
SHADOWS = dict(shadow=(.19, 1.95, 5, 3), shadow_far=(.08, 2.8, 4, 3), shadow_least=(.055, 3.2, 3, 0))


def bezier(a, b, c, t):
    t = np.asarray(t)[:, None]
    return a * (1 - t) ** 2 + b * 2 * t * (1 - t) + c * t ** 2


class Tree:
    def __init__(self, name):
        self.name, self.p = name, TREES[name]
        p = self.p
        rng = np.random.default_rng(p['seed'])
        H, W, base = p['height'], p['width'], p['base']
        r = W * .5
        s = p['spray'] * SMALLER
        self.middle = np.array([0, base + (H - base) * (.42 if p['shape'] != 'umbrella' else .2), 0])
        # -- clump middles: evenly over the crown's skin, a few inside
        n = int(p['clumps'] * DENSE)
        k = np.arange(n) + .5
        golden = np.pi * (3 - 5 ** .5)
        up = 1 - k / n * 1.62
        turn = golden * k + p['seed']
        flat = np.sqrt(np.clip(1 - up ** 2, 0, 1))
        inner = np.where(rng.random(n) < .30, rng.uniform(.30, .72, n), rng.uniform(.84, 1.04, n))
        reach = r - s * .62
        cx = np.cos(turn) * flat * reach * inner
        cz = np.sin(turn) * flat * reach * inner
        top, low = H - s * .60, base + s * .35
        if p['shape'] == 'umbrella':
            out = np.sqrt(np.clip((k - .5) / n, 0, 1)) ** .9
            cx, cz = np.cos(turn) * out * reach, np.sin(turn) * out * reach
            cy = low + (top - low) * (1 - out ** 2.2) * rng.uniform(.55, 1.0, n) + rng.uniform(0, .10, n) * (top - low)
            cy[0] = top
        elif p['shape'] == 'tiers':
            f = (k / n) ** .9
            out = np.clip(np.sin(np.pi * np.clip(.16 + .84 * f, 0, 1)) ** .7, .12, 1)
            cx, cz = np.cos(turn) * out * reach * rng.uniform(.5, 1, n), np.sin(turn) * out * reach * rng.uniform(.5, 1, n)
            cy = top - (top - low) * f
        elif p['shape'] == 'column':
            areca = PALMS['Areca_A']
            cy = low + (top - low) * k / n
            f = cy / areca['trunk']
            wide = .15 * np.interp(k / n, [0, .12, .75, 1], [.7, 1.25, 1, .45])
            cx = areca['lean'] * f ** areca['curve'] + areca['sway'] * np.sin(f * np.pi) * .5 + np.cos(turn) * wide
            cz = areca['sway'] * np.sin(f * np.pi * 2) * .35 + np.sin(turn) * wide
        elif p['shape'] == 'mound':
            up = 1 - k / n * 1.05
            flat = np.sqrt(np.clip(1 - up ** 2, 0, 1))
            cx, cz = np.cos(turn) * flat * reach * inner, np.sin(turn) * flat * reach * inner
            cy = low * .5 + (top - low * .5) * np.maximum(up, 0) * inner
        else:
            mid = low + (top - low) * (.36 if p['shape'] == 'dome' else .45)
            cy = np.where(up > 0, mid + (top - mid) * up * inner, mid + (mid - low) * up * inner / .62)
        self.clumps = np.stack([cx, cy, cz], -1) + rng.normal(0, .10 * s, (n, 3))
        # a crown is never quite round
        a = np.arctan2(self.clumps[:, 2], self.clumps[:, 0])
        uneven = 1 + .10 * np.sin(a * 2 + p['seed']) + .07 * np.sin(a * 3 + 1.7 * p['seed'])
        self.clumps[:, 0] *= uneven
        self.clumps[:, 2] *= uneven
        self.size = s * rng.uniform(.70, 1.12, n)
        self.gather()
        # -- wood
        lean = np.array([rng.normal(0, .035), 1, rng.normal(0, .035)])
        self.lean = lean
        self.fork = lean * p['fork']
        self.bow = rng.normal(0, .02, 2) * p['fork']
        self.limbs = []
        L = p['limbs']
        if p['shape'] == 'tiers':
            for c in range(0, n, 2):
                y = min(max(self.clumps[c][1] - np.hypot(*self.clumps[c][[0, 2]]) * .55, base * .8), p['fork'])
                root = lean * y
                self.limbs.append(dict(root=root, joint=root + (self.clumps[c] - root) * .55 + [0, .1, 0], ends=[c], r=.32 * self.thick(y)))
        else:
            order = np.argsort(np.arctan2(self.clumps[:, 2], self.clumps[:, 0]) + rng.normal(0, .25, n))
            for g, group in enumerate(np.array_split(order, L)):
                centre = self.clumps[group].mean(0)
                y = p['fork'] * (1 - .22 * (g % 3) / 2) if not p.get('stems') else p['fork'] * .3
                root = lean * y
                joint = root + (centre - root) * (.52 if not p.get('upright') else .44)
                joint[1] = root[1] + (centre[1] - root[1]) * (.62 if p['shape'] != 'umbrella' else .74)
                self.limbs.append(dict(root=root, joint=joint, ends=list(group), r=self.thick(p['fork']) * (.62 if L > 4 else .72) * rng.uniform(.85, 1.1)))
        # -- sprays: root, direction, the way the card's face looks, cell, size, tone
        self.sprays = []
        for c in range(n):
            m = max(int(p['sprays'] * (self.size[c] / (s * .8)) ** 1.2), 4)
            away = unit(self.clumps[c] - self.middle + np.array([0, .25 * r, 0]))
            if p['shape'] == 'column':
                away = unit(np.array([np.cos(turn[c]), .15, np.sin(turn[c])]))
            j = np.arange(m) + .5
            u = 1 - 2 * j / m
            t = golden * j + c * 1.7
            f = np.sqrt(1 - u ** 2)
            d = np.stack([np.cos(t) * f, u, np.sin(t) * f], -1)
            d = unit(d + away * .62 + rng.normal(0, .18, (m, 3)))
            rank = rng.permutation(m)
            for i in range(m):
                look = unit(away * .6 + np.array([0, .5, 0]) + rng.normal(0, .60, 3))
                look = unit(look - d[i] * np.dot(look, d[i]))
                self.sprays.append(dict(clump=c, d=d[i], look=look, first=rank[i] == 0, rank=(rank[i] + .5) / m, cell=CELLS.index(p['cells'][int(rng.integers(len(p['cells'])))]),
                                        long=self.size[c] * rng.uniform(.95, 1.22), tone=rng.uniform(.74, 1.24) * self.fresh[c] * np.array([rng.uniform(.93, 1.10), 1, rng.uniform(.9, 1.06)]),
                                        mirror=rng.random() < .5, away=away, gap=rng.uniform(0, .28)))

    def gather(self):
        """The crown's clumps drawn together into a few masses, each a limb's own: a real crown is no even shell."""
        p = self.p
        rng = np.random.default_rng(p['seed'] + 11)
        n = len(self.clumps)
        self.mass, self.masses, self.fresh = np.zeros(n, int), None, np.ones((n, 3))
        if p['shape'] not in MASSES:
            return
        many, pull = MASSES[p['shape']]
        many, pull = p.get('masses', many), p.get('pull', pull)
        half = np.array([p['width'] * .5, max(p['height'] - self.middle[1], .1), p['width'] * .5])
        rel = (self.clumps - self.middle) / half
        outer = np.where(np.linalg.norm(rel, axis=-1) > .62)[0]
        pick = [outer[np.argmax(rel[outer][:, 1])]]
        while len(pick) < min(many, len(outer)):
            near = np.min([np.linalg.norm(rel[outer] - rel[k], axis=-1) for k in pick], 0)
            pick.append(outer[np.argmax(near * rng.uniform(.75, 1, len(outer)))])
        self.mass = np.argmin([np.linalg.norm(rel - rel[k], axis=-1) for k in pick], 0)
        flat = np.array([1, 1.7, 1]) if p['shape'] == 'umbrella' else np.ones(3)
        centres = []
        for m in range(len(pick)):
            own = np.where(self.mass == m)[0]
            centre = self.clumps[own].mean(0)
            # some masses stand out of the crown, some lie back in it; none above or beyond the tree's size
            shift = (centre - self.middle) * (rng.uniform(-.20, .02) if m else 0)
            self.clumps[own] += (centre - self.clumps[own]) * np.clip(pull * flat, 0, .85) + shift
            centres.append(centre + shift)
        self.masses = np.array(centres)
        # younger leaves are lighter and yellower, a mass at a time
        young = rng.random(len(pick))[:, None]
        self.fresh = (.90 + .22 * young + np.array([.05, 0, -.05]) * (young - .5) * 2)[self.mass]
        # drawing in made it smaller: out to the size it had
        for axis, target in ((0, p['width'] * .5), (2, p['width'] * .5)):
            now = np.max(np.abs(self.clumps[:, axis])) + self.size.max() * .5
            self.clumps[:, axis] *= np.clip(target / now, 1, 1.25)
            self.masses[:, axis] *= np.clip(target / now, 1, 1.25)
        rise = p['height'] - .55 * self.size.max() - self.clumps[:, 1].max()
        if rise > 0:
            part = np.clip((self.clumps[:, 1] - self.middle[1]) / max(self.clumps[:, 1].max() - self.middle[1], .1), 0, 1)
            self.clumps[:, 1] += rise * part

    def seam(self, at, c):
        """Dark on the side of a mass that looks into the crown and at its next mass."""
        if self.masses is None:
            return 1.0
        centre = self.masses[self.mass[c]]
        way = unit(centre - self.middle + np.array([0, .35 * self.p['width'], 0]))
        size = np.linalg.norm(self.clumps[self.mass == self.mass[c]] - centre, axis=-1).max() + self.size[c]
        return np.clip(.74 + .34 * ((at - centre) @ way) / size, .42, 1)

    def thick(self, y):
        p = self.p
        y = np.asarray(y, float)
        f = np.clip(y / max(p['height'] * .92, .1), 0, 1)
        return p['foot'] * (1 - f) ** .85 * 1.08 + .012 + p['foot'] * .62 * np.exp(-y / (p['foot'] * 1.5))

    def light(self, at, t):
        """How open to the sky a place is: dark inside the crown, under it and at the roots of the sprays."""
        p = self.p
        rel = (at - self.middle) / np.array([p['width'] * .5, max(p['height'] - self.middle[1], .1), p['width'] * .5])
        if p['shape'] == 'column':
            rel = rel * [1, 0, 1]
        out = np.clip(np.linalg.norm(rel, axis=-1), 0, 1)
        under = np.clip(.5 + .5 * rel[..., 1] / np.maximum(out, .3), 0, 1)
        return np.clip((.22 + .78 * out ** 1.4) * (.62 + .38 * under) * (.55 + .45 * t), .08, 1)

    def wood(self, mesh, q, surface='wood', plain=False):
        p = self.p
        if p.get('bare'):
            return
        rng = np.random.default_rng(p['seed'] + 5)
        tone = np.array([.5, .5, .5]) * (1.14 if p.get('pale') else .96)

        def tube(path, radii, sides, a0, a1):
            c = np.concatenate([np.broadcast_to(np.clip(tone, 0, 1), (len(path), 3)), np.linspace(a0, a1, len(path))[:, None]], -1)
            wide = max(round(float(np.max(radii)) * 6.3 / .9), 1)
            mesh.tube(surface, path, radii, sides, (0, wide, 0, 1), c, v_scale=1.8)
        if not p.get('stems'):
            top = p['fork'] * 1.02
            y = np.concatenate([[-.25, .02, .22, .6], np.linspace(1.2, top, max(q['rings'] - 4, 2))]) if top > 1.4 and q['rings'] > 4 else np.array([-.2, .3, top])
            f = np.clip(y / max(p['fork'], .1), 0, 1)
            path = self.fork * f[:, None] + np.stack([self.bow[0] * np.sin(f * np.pi), 0 * f, self.bow[1] * np.sin(f * np.pi)], -1)
            path[:, 1] = y
            tube(path, self.thick(np.maximum(y, 0)), q['trunk'], .95, .55)
        if q['limb']:
            for limb in self.limbs:
                a, b = limb['root'], limb['joint']
                far = np.linalg.norm(b - a)
                bow = a + (b - a) * .45 + np.array([0, (b[1] - a[1]) * .10, 0]) + rng.normal(0, .04, 3) * far
                t = np.linspace(0, 1, 5 if q['limb'] > 4 else 3)
                tube(bezier(a, bow, b, t), limb['r'] * (1 - .52 * t), q['limb'], .6, .5)
                if not q['branch']:
                    continue
                for c in limb['ends']:
                    if q['branch'] and c % 2 and p['shape'] != 'tiers':
                        continue
                    e = self.clumps[c]
                    start = bezier(a, bow, b, [rng.uniform(.62, 1.0)])[0]
                    far = np.linalg.norm(e - start)
                    m = start + (e - start) * .5 + (rng.normal(0, .07, 3) + np.array([0, .06, 0])) * far
                    rows = 4 if q['branch'] > 3 else 3
                    tube(bezier(start, m, e, np.linspace(0, 1, rows)), limb['r'] * np.linspace(.40, .10, rows) + .004, q['branch'], .5, .4)
        elif q['trunk'] and p['shape'] != 'tiers':
            for limb in self.limbs:
                tube(np.stack([limb['root'], limb['joint']]), limb['r'] * np.array([1.0, .5]), 3, .6, .5)
        if p.get('roots') and q['limb']:
            for k in range(p['roots'] if q['branch'] else p['roots'] // 2):
                limb = self.limbs[k % len(self.limbs)]
                at = limb['root'] + (limb['joint'] - limb['root']) * rng.uniform(.5, 1.0)
                foot = at * [1, 0, 1] + rng.normal(0, .15, 3) * [1, 0, 1] if k % 2 else at - [0, rng.uniform(.8, 1.6), 0]
                tube(np.stack([at, (at + foot) * .5 + rng.normal(0, .05, 3), foot]), np.array([.03, .025, .035 if k % 2 else .008]), 3, .5, .7)
        if p.get('fruit') and q['branch'] and not plain:
            for k in range(p['fruit']):
                y = rng.uniform(.9, p['fork'] * 1.0)
                a = rng.uniform(0, 2 * np.pi)
                r = rng.uniform(.10, .17)
                at = self.fork * (y / p['fork']) + np.array([np.cos(a), 0, np.sin(a)]) * (self.thick(y) + r * .8)
                near = q['limb'] > 4
                mesh.ball(surface, at, r, 4 if near else 3, 7 if near else 5, (0, 1.5, 0, .6), (.62, .74, .24, .9), axis=(0, 1, 0), long=1.55)

    def crown(self, mesh, share, grow, fold, solid=False):
        p = self.p
        for s in self.sprays:
            if s['rank'] > share and not s['first']:
                continue
            c = self.clumps[s['clump']]
            L = s['long'] * grow
            tip = c + s['d'] * s['long'] * (1.0 + .12 * (grow - 1) + s['gap'])
            root = tip - s['d'] * L
            side = np.cross(s['d'], s['look'])
            t = np.array([0.0, .55, 1.0]) if not solid else np.array([.12, .62, 1.0])
            line = root + s['d'] * (t * L)[:, None] - np.array([0, 1.0, 0]) * (p['hang'] * L * .42 * t ** 2)[:, None]
            if solid:
                w = (np.array([.10, .36, .16]) * L)[:, None]
                uv = np.zeros((3, 2, 2))
                uv[..., 0] = [0, 1]
                uv[..., 1] = t[:, None]
                mesh.grid('shadow', np.stack([line - side * w, line + side * w], 1)[[2, 1, 0]], uv, (1, 1, 1, 1))
                continue
            half = L * .5
            i, j = s['cell'] % 4, s['cell'] // 4
            e = 4 / 2048
            u0, u1, v0, v1 = i / 4 + e, (i + 1) / 4 - e, j / 4 + e, (j + 1) / 4 - e
            if s['mirror']:
                u0, u1 = u1, u0
            if fold:
                cup = s['look'] * L * .11
                rows = [2, 1, 0]
                P = np.stack([line - side * half + cup, line - cup * .3, line + side * half + cup], 1)[rows]
                uu = np.array([u0, (u0 + u1) * .5, u1])
            else:
                rows = [2, 0]
                P = np.stack([line - side * half, line + side * half], 1)[rows]
                uu = np.array([u0, u1])
            tt = t[rows]
            uv = np.stack(np.broadcast_arrays(uu[None], (v1 + (v0 - v1) * tt)[:, None]), -1)
            outward = unit(P - c + s['away'] * s['long'] * .35)
            N = unit(outward * .62 + s['look'] * .52)
            # dark at the heart of its tuft and on the tuft's under side, light at the tips
            rel = (P - c) / (s['long'] * 1.1)
            tuft = np.clip(.42 + .42 * np.linalg.norm(rel, axis=-1) + .30 * rel[..., 1], .3, 1)
            a = self.light(P, tt[:, None]) * tuft * self.seam(P, s['clump'])
            C = np.concatenate([np.broadcast_to(np.clip(.5 * s['tone'] * np.array(p['tone']), 0, 1), (*a.shape, 3)), a[..., None]], -1)
            mesh.grid('leaf', P, uv, C, normal=N)

    def build(self, level):
        q = LEVELS[level]
        mesh = Mesh()
        if self.p.get('small'):
            q = dict(q, limb=3 if level == 0 else 0, branch=0, trunk=0)
        self.wood(mesh, q)
        self.crown(mesh, q['share'], q['grow'], q['fold'])
        return mesh

    def shadow(self, step):
        share, grow, trunk, limb = SHADOWS[step]
        mesh = Mesh()
        if not self.p.get('small'):
            self.wood(mesh, dict(trunk=trunk, limb=limb, branch=0, rings=3), 'shadow', True)
        self.crown(mesh, share, grow, False, True)
        return mesh


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    only = next((a[7:].split(',') for a in sys.argv if a.startswith('--only=')), list(TREES))
    for name in only:
        tree = Tree(name)
        note = []
        for level in range(len(LEVELS)):
            mesh = tree.build(level)
            lo, hi = mesh.bounds()
            mesh.write(OUT / f'{name}_{level}.tree')
            note.append(mesh.triangles())
            if level == 0:
                size = f'height {hi[1]:.2f} width {(hi[0] - lo[0] + hi[2] - lo[2]) * .5:.2f} middle {tree.middle.round(2)}'
        for step in SHADOWS:
            mesh = tree.shadow(step)
            mesh.write(OUT / f'{name}_{step}.tree', plain=('shadow',))
            note.append(mesh.triangles())
        print(f'TREE {name}: {size}, triangles {note}')


if __name__ == '__main__':
    main()
