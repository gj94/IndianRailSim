"""The shapes of the wild plants beside the line. What grows on a shape is not in it: game/shaders/tree_leaf.gdshaderinc
(WEED) gives each plant one of up to eight dresses, a row of weed_maps.py's map, and bends the shape a little, so one
model stands for many plants in one batch. So u runs over slots here: 0 to 1 leaves that may flower, 1 to 2 the row's
second cell and so on, 4 to 5 leaves that never flower, 7 to 8 the closed dark inside. The grasses use edge_maps.py's map as it is.
Four levels and one shadow shape each. Billboards: cpu_cards.py weed, then cards.py."""
import numpy as np
from pathlib import Path
from treemesh import Mesh, unit
from garden import sheet, stem, UP
from damp_plants import bent, across, GREY
from edge_plants import spots, LEVEL, CANE, BLADE, PLUME

OUT = Path(__file__).resolve().parents[3] / '.local/trees'
M = 5 / 512
def slot(k): return (k + M, k + 1 - M, M, 1 - M)
LEAF, BLOOM, SHOOT, DEAD, PLAIN = (slot(k) for k in range(5))
SOLID = (7.38, 7.62, .38, .62)


def core(mesh, domes, share, sides, rows, surface='leaf', tone=.42):
    """The dark inside, closed: what is seen between the leaves is more leaves in the shade."""
    for x, z, a, b, h in domes:
        lat, lon = np.linspace(0, np.pi * .52, rows), np.linspace(0, 2 * np.pi, sides + 1)
        n = np.stack([np.sin(lat)[:, None] * np.cos(lon), np.repeat(np.cos(lat)[:, None], sides + 1, 1), np.sin(lat)[:, None] * np.sin(lon)], -1)
        P = n * [a * share, h * share, b * share] + [x, 0, z]
        u, v = np.meshgrid(np.abs(np.linspace(-1, 1, sides + 1)), np.linspace(0, 1, rows))
        uv = np.stack([SOLID[0] + (SOLID[1] - SOLID[0]) * u, SOLID[2] + (SOLID[3] - SOLID[2]) * v], -1)
        mesh.grid(surface, P, uv, (tone * .9, tone, tone * .85, .30), normal=unit(n / [a, h, b]))


def spray(mesh, P, N, size, uv, tone, light, rng, stand=.45, rows=2, hang=False, wide=.5, up=False):
    """A sheet of leaves on a dome: `stand` 0 lies on it, 1 stands out of it; `up`: it grows upright."""
    slope = unit(UP - N * N[1] + np.array([1e-3, 0, 2e-3]))
    if N[1] > .9:
        t = rng.uniform(0, 6.283); slope = np.array([np.cos(t), 0, np.sin(t)])
    d = unit(slope * (1 - stand) + N * stand + rng.normal(0, .20, 3))
    if up: d = unit(UP + N * [.45, 0, .45] + rng.normal(0, .12, 3))
    if hang:
        d = unit(UP * .95 - N * .25 + rng.normal(0, .08, 3))
        at = P + N * .10 + UP * size * .12
        line = np.stack([at - d * size, at])
    else:
        at = P - d * size * .42 + N * size * stand * .24
        line = np.stack([at + d * size * f + N * (.10 * size * np.sin(np.pi * f)) for f in np.linspace(0, 1, rows)])
    side = unit(np.cross(N, d) + rng.normal(0, .16, 3))
    sheet(mesh, 'leaf', line, side, size * wide, uv, GREY * tone, np.linspace(light * .86, light, len(line)), 2, 0, unit(N + UP * .35) * 1.2)


def mound(level, shadow, seed, domes, n, size, hangs=0, stand=.42, tips=0, inner=.70):
    rng = np.random.default_rng(seed)
    mesh = Mesh()
    if shadow:
        core(mesh, domes, .86, 6, 3, 'shadow')
        return mesh
    L = LEVEL[level]
    core(mesh, domes, inner if level < 3 else inner * 1.06, *L['core'])
    places = spots(domes, n, rng)
    high = max(d[4] for d in domes)
    for i, (P, N, k) in enumerate(places):
        r = np.random.default_rng(seed * 1000 + i)
        s = size * r.uniform(.72, 1.24)
        c = np.ones(3) * r.uniform(.84, 1.14) * [r.uniform(.94, 1.10), 1, r.uniform(.9, 1.05)]
        light = np.clip(.60 + .42 * P[1] / high + .1 * N[1], .4, 1)
        if i >= L['share'] * len(places): continue
        spray(mesh, P, N, s * L['grow'], LEAF if P[1] > .35 * high or N[1] > .5 else PLAIN, c, light, r, stand * r.uniform(.6, 1.4), 3 if level == 0 else 2)
    for i in range(hangs):  # curtains from the shoulders
        r = np.random.default_rng(seed * 1000 + 500 + i)
        x, z, a, b, h = domes[i % len(domes)]
        t = r.uniform(0, 6.283); u = r.uniform(.45, .8); f = np.sqrt(1 - u * u)
        N = unit(np.array([f * np.cos(t) / a, u / h * .4, f * np.sin(t) / b])); P = np.array([x + a * f * np.cos(t), h * u, z + b * f * np.sin(t)])
        if i >= hangs * [1, .6, .3, 0][level]: continue
        spray(mesh, P, N, min(h * u * .95, r.uniform(.8, 1.3)) * [1, 1.15, 1.35, 1.5][level], SHOOT, np.ones(3) * r.uniform(.9, 1.1), .82, r, hang=True)
    for i in range(tips):  # shoots that reach out of the mass for something to climb
        r = np.random.default_rng(seed * 1000 + 700 + i)
        P, N, k = places[(i * 7) % len(places)]
        if level > 1 or N[1] < .3: continue
        spray(mesh, P + N * size * .25, N, size * r.uniform(.8, 1.15), LEAF, np.ones(3) * 1.08 * r.uniform(.95, 1.05), 1.0, r, .95, 2, wide=.36)
    return mesh


def heap(level, shadow=None):
    return mound(level, shadow, 211, [(-.9, .1, 1.25, 1.1, 1.75), (.55, -.25, 1.35, 1.15, 2.15), (1.75, .3, .95, .95, 1.35), (-.1, .75, 1.3, .8, 1.15)], 195, .76, 14, .40, 14)

def hump(level, shadow=None):
    return mound(level, shadow, 223, [(0, 0, .95, .85, 3.15), (.75, .35, .95, .85, 1.9), (-.8, -.2, .85, .8, 1.45)], 205, .73, 20, .32, 10)

def low_mat(level, shadow=None):
    return mound(level, shadow, 227, [(-1.0, .2, 1.3, 1.1, .82), (.5, -.2, 1.45, 1.2, 1.05), (1.8, .4, 1.0, .9, .62)], 142, .68, 0, .34, 8)


def shrub(level, shadow=None):
    """Many upright stems from one root, bare below, leaves in open tiers and the flowers on top."""
    mesh = Mesh()
    rng = np.random.default_rng(311)
    if shadow:
        for x, z, h in ((-.25, .1, 1.5), (.35, -.1, 1.25)):
            core(mesh, [(x, z, .62, .60, h)], 1, 6, 3, 'shadow')
        return mesh
    core(mesh, [(0, 0, .46, .44, .95)], 1, [7, 6, 5, 4][level], [3, 3, 3, 2][level], tone=.36)
    count, n = 13, 0
    for k in range(count):
        r = np.random.default_rng(3110 + k)
        a = 2.39996 * k + r.normal(0, .2)
        reach = .95 * np.sqrt((k + .5) / count) * r.uniform(.85, 1.15)
        h = (1.95 - .55 * reach) * r.uniform(.72, 1.05)
        out = np.array([np.cos(a), 0, np.sin(a)])
        end = out * reach + UP * h
        mid = out * reach * .38 + UP * h * .55 + r.normal(0, .04, 3)
        if level < 2: stem(mesh, 'wood', [out * .06 - UP * .05, mid, end], np.array([.014, .010, .005]) * [1, 1.4][level], 3, np.array([.52, .50, .40]), (.45, .85))
        for j in range(8):  # sprays up the stem
            f = .10 + .90 * (j + r.uniform(.2, .8)) / 8
            p = mid + (end - mid) * (f - .5) / .5 if f > .5 else mid * [f / .5 * .5 + .5, f / .5, f / .5 * .5 + .5]
            t = a + 2.4 * j + r.normal(0, .5)
            N = unit(np.array([np.cos(t), .55, np.sin(t)]) * .7 + out * .5)
            size = r.uniform(.46, .70) * [1, 1.34, 1.9, 2.6][level]
            tone = np.ones(3) * r.uniform(.84, 1.15) * [r.uniform(.95, 1.08), 1, r.uniform(.92, 1.05)]
            rank = (n * 7919 + 13) % 104 / 104; n += 1
            if rank >= [1, .48, .20, .09][level]: continue
            spray(mesh, p + N * .10, N, size, LEAF if j > 4 else PLAIN, tone, .58 + .42 * np.clip(p[1] / 1.7, 0, 1), r, .55, 2, wide=.52, up=j > 5 and r.random() < .5)
        if level < 2 and k % 2 == 0: spray(mesh, end - UP * .12, out, r.uniform(.55, .8), SHOOT, np.ones(3) * r.uniform(.95, 1.1), 1.0, r, .3, 2, wide=.42, up=True)
    return mesh


def broad(level, shadow=None):
    """A young tree of cleared ground with few large leaves in tiers."""
    mesh = Mesh()
    tops = [(0, 3.4, 0, 1.0), (.62, 2.75, .25, .9), (-.55, 2.45, .38, .9), (.10, 2.05, -.70, .95), (-.35, 1.5, -.45, .8), (.55, 1.4, -.15, .75)]
    wood = 'shadow' if shadow else 'wood'
    if level < 3 or shadow:
        stem(mesh, wood, [[0, -.05, 0], [.05, 1.7, .03], [0, 3.3, 0]], [.045, .035, .015], [6, 4, 3, 3][level], np.array([.60, .60, .46]), (.6, .85))
    if level < 2 and not shadow:
        for x, y, z, s in tops[1:]:
            stem(mesh, 'wood', [[.03, y - .75, .02], [x * .6, y - .25, z * .6], [x, y - .1, z]], [.02, .014, .008], 3, np.array([.58, .60, .42]), (.6, .85))
    for i, (x, y, z, s) in enumerate(tops):
        n = [8, 6, 4, 3][level] if not shadow else 3
        for k in range(n):
            r = np.random.default_rng(2410 + i * 20 + k)
            turn = 2.39996 * k + i
            rise = np.radians(np.interp(k / max(n - 1, 1), [0, 1], [62, -8]) + r.normal(0, 8))
            out = np.array([np.cos(turn), 0, np.sin(turn)])
            d = out * np.cos(rise) + UP * np.sin(rise)
            size = s * r.uniform(.72, .98) * [1, 1.15, 1.35, 1.55][level]
            root = np.array([x, y - .12, z])
            line = np.stack([root, root + d * size * .55, root + d * size - UP * size * .16])
            if shadow:
                sheet(mesh, 'shadow', line, across(turn), size * .40, (0, 1, 0, 1), (1, 1, 1), np.ones(3), 2)
            else:
                sheet(mesh, 'leaf', line if level < 2 else line[[0, 2]], across(turn, r.normal(0, .25)), size * .5, LEAF if i < 4 else PLAIN, GREY * r.uniform(.88, 1.12), np.linspace(.62, 1, 3 if level < 2 else 2) * (.72 + .28 * y / 3.5), 2, 0, unit(out * .5 + UP * .9))
    return mesh


def thorn(level, shadow=None):
    """Many thin stems from one foot, a loose low crown with air in it (prosopis, avaram)."""
    mesh = Mesh()
    ends = []
    for k in range(11):
        r = np.random.default_rng(2630 + k)
        a = 2.39996 * k
        reach, h = 1.45 * np.sqrt((k + .5) / 11) * r.uniform(.85, 1.1), r.uniform(1.25, 2.05)
        end = np.array([np.cos(a) * reach, h * (1 - .22 * reach / 1.5), np.sin(a) * reach])
        mid = end * [.45, .62, .45] + r.normal(0, .06, 3)
        ends.append((mid, end))
        if level < 3 and (level < 2 or k % 2 == 0):
            stem(mesh, 'shadow' if shadow else 'wood', [[0, -.05, 0], mid, end], np.array([.026, .017, .006]) * [1, 1.1, 1.5, 1][level], [4, 3, 3, 3][level], np.array([.50, .46, .40]), (.45, .85))
    per = [9, 5, 2, 1][level] if not shadow else 2
    for k, (mid, end) in enumerate(ends):
        for j in range(per):
            r = np.random.default_rng(26300 + k * 20 + j)
            P = mid + (end - mid) * r.uniform(.35, 1.05) + r.normal(0, .17, 3)
            N = unit(np.array([P[0], .9, P[2]]) + r.normal(0, .3, 3))
            size = r.uniform(.52, .78) * [1, 1.35, 2.0, 2.7][level]
            if shadow:
                d = unit(np.cross(N, r.normal(0, 1, 3)))
                sheet(mesh, 'shadow', np.stack([P - d * .35, P + d * .35]), np.cross(d, N), .32, (0, 1, 0, 1), (1, 1, 1), np.ones(2), 2)
            else:
                spray(mesh, P, N, size, LEAF, r.uniform(.84, 1.16) * np.array([1.04, 1, .92]), .72 + .28 * np.clip(P[1] / 1.8, 0, 1), r, .6)
    return mesh


def grass(level, shadow, seed, plumes, height, n, open_, fans0=9):
    """Tall grass: stalks that part, long blades that arch over, some feathery heads. All of it green here: how much
    is dead, and whether the heads show, is the dress's."""
    mesh = Mesh()
    if shadow:
        core(mesh, [(0, .0, .26 * height, .25 * height, height * .76)], 1.0, 6, 3, 'shadow')
        return mesh
    fans = [fans0, fans0 - 1, 6, 4][level]
    for k in range(fans):
        r = np.random.default_rng(seed + 50 + k)
        a = 2.39996 * k
        out = np.array([np.cos(a), 0, np.sin(a)])
        lean = np.radians(r.uniform(4, 20) * open_)
        s = height * r.uniform(.70, 1.0) * [1, 1, 1.03, 1.08][level]
        d = out * np.sin(lean) + UP * np.cos(lean)
        root = out * r.uniform(.05, .34) - UP * .05
        sheet(mesh, 'leaf', np.stack([root, root + d * s * .55, root + d * s + out * s * .06 * open_]), across(a + r.normal(0, .5)), s * .48, CANE, GREY * r.uniform(.86, 1.12), [.42, .85, 1], 2, 0, unit(out * .8 + UP * .8))
    if level < 2:
        for k in range([n, n // 3][level]):
            r = np.random.default_rng(seed * 100 + k)
            turn = 2.39996 * k + r.normal(0, .3)
            root = np.array([np.cos(turn), 0, np.sin(turn)]) * r.uniform(.03, .34) - UP * .03
            line, t = bent(root + UP * height * r.uniform(0, .30), turn, np.radians(r.uniform(66, 86)), np.radians(r.uniform(35, 118)), height * r.uniform(.52, .84), [5, 3][level], 1.7)
            sheet(mesh, 'leaf', line, across(turn, r.normal(0, .3)), .017 * height * .5 * [1, 1.7][level], BLADE, GREY * r.uniform(.82, 1.2), np.interp(t, [0, .4, 1], [.5, .9, 1]), 2, 0, UP * .6)
    for k in range(plumes):
        r = np.random.default_rng(seed * 100 + 900 + k)
        if level == 3 or (level == 2 and k > 2): break
        turn = 2.4 * k + 1
        line, t = bent(np.array([np.cos(turn), 0, np.sin(turn)]) * .15, turn, np.radians(r.uniform(70, 86)), np.radians(r.uniform(8, 40)), height * r.uniform(.92, 1.2), 3)
        sheet(mesh, 'leaf', line[1:], across(turn + 1.2 * k), height * .030, PLUME, GREY * r.uniform(.8, 1.05), [.8, 1], 2, 0, UP * .5)
    return mesh


def pear(level, shadow=None):
    """Prickly pear: pads that stand on pads."""
    mesh = Mesh()
    r = np.random.default_rng(331)
    pads = []
    for k in range(6):
        a = 2.39996 * k
        pads.append((np.array([np.cos(a), 0, np.sin(a)]) * (.10 + .13 * k ** .8), unit(np.array([np.cos(a) * .55, 1, np.sin(a) * .55])), r.uniform(0, 3.1), .40, 0))
    for root, d, turn, L, tier in pads:
        if tier > 2: continue
        side = unit(np.cross(d, [np.cos(turn), .1, np.sin(turn)]))
        for q in ((-.55, .55) if tier < 2 else (0.0,)):
            if r.random() < [1, .85, .6][tier]:
                dd = unit(d + side * q * 1.2 + r.normal(0, .18, 3) + UP * .15)
                pads.append((root + d * L * .93 + side * q * L * .5, dd, turn + r.normal(0, .7), L * r.uniform(.78, .98), tier + 1))
    for i, (root, d, turn, L, tier) in enumerate(pads):
        if level == 3 and tier == 3: continue
        side = unit(np.cross(d, [np.cos(turn), .1, np.sin(turn)])); face = np.cross(side, d)
        rows = [4, 3, 2, 2][level] if not shadow else 2
        for q in (-1, 1) if level < 2 and not shadow else (0,):
            f = np.linspace(0, 1, rows)
            line = root + d * L * f[:, None] + face * (q * .028 * np.sin(np.pi * np.clip(f, .02, .98)))[:, None]
            if shadow: sheet(mesh, 'shadow', line, side, L * .32, (0, 1, 0, 1), (1, 1, 1), np.ones(rows), 2)
            else: sheet(mesh, 'leaf', line, side, L * .5, DEAD, GREY * np.random.default_rng(i).uniform(.85, 1.15), np.linspace(.6, 1, rows) * (.7 + .1 * tier), 2, 0, face * (q or 1) * 4 + UP * .8)
    return mesh


def palmyra(level, shadow=None):
    """A young palmyra before it has a trunk: stiff fans out of the ground (garden_maps.py's fan)."""
    from garden import FAN
    mesh = Mesh()
    for k in range(9):
        r = np.random.default_rng(3410 + k)
        if level == 3 and k % 3 == 2: continue
        turn, rise = 2.39996 * k, np.radians(np.interp(k, [0, 8], [84, 34]) + r.normal(0, 5))
        d = np.array([np.cos(rise) * np.cos(turn), np.sin(rise), np.cos(rise) * np.sin(turn)])
        long, size = r.uniform(.55, .95), r.uniform(.52, .74)
        root = d * .04 - UP * .06; at = root + d * long
        side = unit(np.cross(d, UP) * np.cos(.5) + np.cross(np.cross(d, UP), d) * np.sin(r.normal(0, .5)))
        if level < 2 and not shadow: stem(mesh, 'wood', [root, at], [.018, .010], 3, np.array([.52, .56, .30]), (.5, .85))
        tone = np.array([.5, .5, .5]) * r.uniform(.86, 1.12) if k < 7 else np.array([.70, .54, .40])
        line = np.stack([at - d * size * .62, at + d * size * .25, at + unit(d - UP * .2) * size * .95])
        if shadow: sheet(mesh, 'shadow', line[1:] - d * size * .3, side, size * .62, (0, 1, 0, 1), (1, 1, 1), np.ones(2), 2)
        else: sheet(mesh, 'leaf', line, side, size * .80, FAN, tone, [.7, .9, 1], [3, 2, 2, 2][level], .22 if level < 2 else 0, UP * .5)
    return mesh


def cut(level, shadow=None):
    """What the clearing gang leaves: stubs cut on the slant, and what was on them, drying round them."""
    mesh = Mesh()
    for k in range(20 if level < 2 else 0):
        r = np.random.default_rng(3510 + k)
        a, d = r.uniform(0, 6.283), 1.0 * np.sqrt(r.random())
        p = np.array([np.cos(a) * d, 0, np.sin(a) * d])
        lean, h = r.normal(0, .25, 3) * [1, 0, 1], r.uniform(.10, .38)
        if shadow or (level == 1 and k % 2): continue
        stem(mesh, 'wood', [p - UP * .04, p + UP * h + lean * h], np.array([.016, .013]) * r.uniform(.7, 1.6), 3, np.array([.60, .54, .42]), (.7, 1.0))
    for k in range([8, 5, 3, 2][level]):
        r = np.random.default_rng(3550 + k)
        a, d = 2.39996 * k, .85 * np.sqrt((k + .3) / 8)
        size, turn = r.uniform(.8, 1.15) * [1, 1.2, 1.5, 1.9][level], r.uniform(0, 6.283)
        way = np.array([np.cos(turn), r.normal(0, .07), np.sin(turn)])
        at = np.array([np.cos(a) * d, .07 + .03 * k, np.sin(a) * d])
        line = np.stack([at - way * size * .5 - UP * .03, at + UP * .05, at + way * size * .5 - UP * .03])
        if shadow: sheet(mesh, 'shadow', line[[0, 2]], across(turn), size * .4, (0, 1, 0, 1), (1, 1, 1), np.ones(2), 2)
        else: sheet(mesh, 'leaf', line, across(turn, r.normal(0, .06)), size * .5, LEAF if k % 2 == 0 else BLOOM, GREY * r.uniform(.85, 1.15), np.ones(3) * .95, 2, 0, UP * 3)
    if not shadow and level < 3:
        for k in range(3):
            r = np.random.default_rng(3580 + k)
            a = 2.1 * k; at = np.array([np.cos(a), 0, np.sin(a)]) * .5 - UP * .05
            sheet(mesh, 'leaf', np.stack([at, at + unit(np.array([r.normal(0, .3), 1, r.normal(0, .3)])) * r.uniform(.45, .7)]), across(a + r.uniform(0, 3)), .38, SHOOT, GREY * r.uniform(.9, 1.15), [.7, 1], 2, 0, UP)
    return mesh


def climb(level, shadow=None):
    """Creepers that have climbed a mast (a round foot of .9 m, thin above), hollow: the mast stands in it."""
    mesh = Mesh()
    n = [56, 29, 14, 7][level]
    if shadow:
        core(mesh, [(0, 0, .42, .42, 1.5)], 1, 5, 3, 'shadow')
        return mesh
    for i in range(n):
        r = np.random.default_rng(2510 + i)
        f = (i + .5) / n
        y = 2.25 * f ** 1.25
        rad = np.interp(y, [0, .5, 1.2, 2.25], [.66, .38, .27, .18]) * r.uniform(.75, 1.3)
        turn = 2.39996 * i
        N = unit(np.array([np.cos(turn), .25 if y > .5 else .7, np.sin(turn)]))
        P = np.array([np.cos(turn) * rad, max(y, .10), np.sin(turn) * rad])
        size = np.interp(y, [0, .6, 2.25], [.72, .56, .40]) * r.uniform(.8, 1.2) * [1, 1.3, 1.7, 2.2][level]
        spray(mesh, P, N, size, LEAF if r.random() < .8 else SHOOT, r.uniform(.86, 1.14) * np.array([1, 1, .95]), np.interp(y, [0, 1], [.7, 1]), r, .22, 2, wide=.5)
    return mesh


PLANTS = {
    'Weed_Heap': heap, 'Weed_Hump': hump, 'Weed_Mat': low_mat, 'Weed_Shrub': shrub, 'Weed_Broad': broad, 'Weed_Thorn': thorn,
    'Weed_Cane': lambda level, shadow=None: grass(level, shadow, 233, 7, 2.35, 76, 1.0),
    'Weed_Tuft': lambda level, shadow=None: grass(level, shadow, 239, 6, 1.35, 56, 1.5, 8),
    'Weed_Pear': pear, 'Weed_Palmyra': palmyra, 'Weed_Cut': cut, 'Weed_Climb': climb}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make in PLANTS.items():
        note = []
        for level in range(4):
            mesh = make(level)
            if level == 0:
                lo, hi = mesh.bounds()
                size = f'height {hi[1]:.2f} width {(hi[0] - lo[0] + hi[2] - lo[2]) * .5:.2f}'
            mesh.write(OUT / f'{name}_{level}.tree')
            note.append(mesh.triangles())
        mesh = make(2, 'shadow')
        mesh.write(OUT / f'{name}_shadow.tree', plain=('shadow',))
        note.append(mesh.triangles())
        print(f'TREE {name}: {size}, triangles {note}')


if __name__ == '__main__':
    main()
