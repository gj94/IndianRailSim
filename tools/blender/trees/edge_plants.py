"""What grows wild between the ballast and the trees: bushes smothered in creepers, lantana, tall grass, a young pioneer
tree, creepers up a mast's foot; and in the dry country thorn scrub and dead tall grass. Four levels and one shadow
shape each, as damp_plants.py; their leaves are edge_maps.py's. Billboards: cpu_cards.py edge, then cards.py."""
import numpy as np
from pathlib import Path
from treemesh import Mesh, unit
from garden import sheet, stem, UP
from damp_plants import bent, across, GREY

OUT = Path(__file__).resolve().parents[3] / '.local/trees'
def box(x, y, w=512, h=512, m=3): return ((x + m) / 2048, (x + w - m) / 2048, (y + m) / 1024, (y + h - m) / 1024)
CREEPER, HANG, LANTANA, BIG, CANE, CANE_DRY, THORN = box(0, 0), box(512, 0), box(1024, 0), box(1536, 0), box(0, 512), box(512, 512), box(1536, 512)
BLADE, BLADE_DRY, PLUME, STALKS = (box(1024 + 128 * i, 512, 128) for i in range(4))
SOLID = (170 / 2048, 330 / 2048, 190 / 1024, 330 / 1024)  # closed leaves in the middle of the creeper's sheet


def spots(domes, n, rng, low=-.12):
    """n places over the domes' common outside: [place, normal, dome]. A dome: middle x, z; half width x, z; height."""
    out, area = [], np.array([d[2] * d[3] + (d[2] + d[3]) * d[4] for d in domes])
    share = np.maximum((area / area.sum() * n * 1.45).astype(int), 3)
    for k, (x, z, a, b, h) in enumerate(domes):
        m = share[k]
        q = np.arange(m) + .5
        up = 1 - q / m * (1 - low)
        turn = q * 2.39996 + k * 1.7 + rng.normal(0, .15, m)
        flat = np.sqrt(np.clip(1 - up ** 2, 0, 1))
        for u, t, f in zip(up, turn, flat):
            N = unit(np.array([f * np.cos(t) / a, u / h, f * np.sin(t) / b]))
            P = np.array([x + a * f * np.cos(t), max(h * u, .05), z + b * f * np.sin(t)])
            inside = any(((P[0] - d[0]) / d[2]) ** 2 + ((P[2] - d[1]) / d[3]) ** 2 + (P[1] / d[4]) ** 2 < .60 for j, d in enumerate(domes) if j != k)
            if not inside:
                out.append((P, N, k))
    rank = rng.permutation(len(out))
    return [out[i] for i in rank]


def core(mesh, domes, share, sides, rows, surface='leaf', tone=.42):
    """The dark inside, closed: what is seen between the leaves is more leaves in the shade."""
    for x, z, a, b, h in domes:
        lat, lon = np.linspace(0, np.pi * .52, rows), np.linspace(0, 2 * np.pi, sides + 1)
        n = np.stack([np.sin(lat)[:, None] * np.cos(lon), np.repeat(np.cos(lat)[:, None], sides + 1, 1), np.sin(lat)[:, None] * np.sin(lon)], -1)
        P = n * [a * share, h * share, b * share] + [x, 0, z]
        u, v = np.meshgrid(np.abs(np.linspace(-1, 1, sides + 1)), np.linspace(0, 1, rows))
        uv = np.stack([SOLID[0] + (SOLID[1] - SOLID[0]) * u, SOLID[2] + (SOLID[3] - SOLID[2]) * v], -1)
        mesh.grid(surface, P, uv, (tone * .9, tone, tone * .85, .30), normal=unit(n / [a, h, b]))


def spray(mesh, P, N, size, uv, tone, light, rng, stand=.45, rows=2, hang=False, wide=.5):
    """A sheet of leaves on a dome: `stand` 0 lies on it, 1 stands out of it."""
    slope = unit(UP - N * N[1] + np.array([1e-3, 0, 2e-3]))
    if N[1] > .9:
        t = rng.uniform(0, 6.283); slope = np.array([np.cos(t), 0, np.sin(t)])
    d = unit(slope * (1 - stand) + N * stand + rng.normal(0, .20, 3))
    if hang:
        d = unit(UP * .95 - N * .25 + rng.normal(0, .08, 3))
        at = P + N * .10 + UP * size * .12
        line = np.stack([at - d * size, at])
    else:
        at = P - d * size * .42 + N * size * stand * .24
        line = np.stack([at + d * size * f + N * (.10 * size * np.sin(np.pi * f)) for f in np.linspace(0, 1, rows)])
    side = unit(np.cross(N, d) + rng.normal(0, .16, 3))
    sheet(mesh, 'leaf', line, side, size * wide, uv, GREY * tone, np.linspace(light * .86, light, len(line)), 2, 0, unit(N + UP * .35) * 1.2)


LEVEL = [dict(share=1.0, grow=1.0, core=(9, 4)), dict(share=.46, grow=1.38, core=(7, 3)), dict(share=.19, grow=1.95, core=(6, 3)), dict(share=.085, grow=2.6, core=(5, 2))]


def mound(level, shadow, seed, domes, n, size, cells, hangs=0, stand=.42, tips=0, tone=(1, 1, 1), inner=.70):
    rng = np.random.default_rng(seed)
    mesh = Mesh()
    if shadow:
        core(mesh, domes, .93, 6, 3, 'shadow')
        return mesh
    L = LEVEL[level]
    core(mesh, domes, inner if level < 3 else inner * 1.06, *L['core'])
    places = spots(domes, n, rng)
    high = max(d[4] for d in domes)
    for i, (P, N, k) in enumerate(places):
        r = np.random.default_rng(seed * 1000 + i)
        s = size * r.uniform(.78, 1.22)
        c = np.array(tone) * r.uniform(.84, 1.14) * [r.uniform(.94, 1.10), 1, r.uniform(.9, 1.05)]
        light = np.clip(.60 + .42 * P[1] / high + .1 * N[1], .4, 1)
        uv = cells[r.integers(len(cells))]
        if i >= L['share'] * len(places):
            continue
        spray(mesh, P, N, s * L['grow'], uv, c, light, r, stand * r.uniform(.6, 1.4), 3 if level == 0 else 2)
    for i in range(hangs):  # curtains from the shoulders
        r = np.random.default_rng(seed * 1000 + 500 + i)
        x, z, a, b, h = domes[i % len(domes)]
        t = r.uniform(0, 6.283); u = r.uniform(.45, .8); f = np.sqrt(1 - u * u)
        N = unit(np.array([f * np.cos(t) / a, u / h * .4, f * np.sin(t) / b])); P = np.array([x + a * f * np.cos(t), h * u, z + b * f * np.sin(t)])
        if i >= hangs * [1, .6, .3, 0][level]:
            continue
        spray(mesh, P, N, min(h * u * .95, r.uniform(.8, 1.3)) * [1, 1.15, 1.35, 1.5][level], HANG, np.array(tone) * r.uniform(.9, 1.1), .82, r, hang=True)
    for i in range(tips):  # shoots that reach out of the mass for something to climb
        r = np.random.default_rng(seed * 1000 + 700 + i)
        P, N, k = places[(i * 7) % len(places)]
        if level > 1 or N[1] < .3:
            continue
        spray(mesh, P + N * size * .25, N, size * r.uniform(.8, 1.15), cells[-1], np.array(tone) * 1.08, 1.0, r, .95, 2, wide=.36)
    return mesh


def thicket(level, shadow=None):
    """Bushes grown over, wider than high."""
    return mound(level, shadow, 211, [(-.9, .1, 1.25, 1.1, 1.75), (.55, -.25, 1.35, 1.15, 2.15), (1.75, .3, .95, .95, 1.35), (-.1, .75, 1.3, .8, 1.15)], 205, .74, [CREEPER] * 5 + [LANTANA, BIG], 16, .40, 16)


def smothered(level, shadow=None):
    """A young tree the creepers have climbed: a tall hump with curtains."""
    return mound(level, shadow, 223, [(0, 0, .95, .85, 3.15), (.75, .35, .95, .85, 1.9), (-.8, -.2, .85, .8, 1.45)], 215, .72, [CREEPER] * 6 + [BIG], 22, .32, 12, (.96, 1.0, .92))


def low_mat(level, shadow=None):
    """A low heap that runs out over the grass."""
    return mound(level, shadow, 227, [(-1.0, .2, 1.3, 1.1, .82), (.5, -.2, 1.45, 1.2, 1.05), (1.8, .4, 1.0, .9, .62)], 150, .66, [CREEPER] * 6 + [LANTANA], 0, .34, 10, (1.04, 1.03, .96))


def lantana(level, shadow=None):
    return mound(level, shadow, 229, [(-.45, 0, .85, .8, 1.35), (.5, .15, .85, .75, 1.15), (.05, -.45, .75, .7, 1.05)], 110, .62, [LANTANA] * 5 + [CREEPER], 0, .72, 12, (1.0, 1.0, .95), .58)


def cane(level, shadow, seed, uv_blade, uv_fan, plumes, height, n, tone):
    """Tall grass: stalks that part, long blades that arch over, some feathery heads."""
    rng = np.random.default_rng(seed)
    mesh = Mesh()
    if shadow:
        core(mesh, [(0, .0, .62, .58, height * .80)], 1.0, 6, 3, 'shadow')
        return mesh
    dry = uv_blade is BLADE_DRY
    fans = [9, 8, 6, 4][level]
    for k in range(fans):  # the mass of it
        r = np.random.default_rng(seed + 50 + k)
        a = 2.39996 * k
        out = np.array([np.cos(a), 0, np.sin(a)])
        lean = np.radians(r.uniform(4, 20))
        s = height * r.uniform(.78, 1.0) * [1, 1, 1.03, 1.08][level]
        d = out * np.sin(lean) + UP * np.cos(lean)
        root = out * r.uniform(.05, .34) - UP * .05
        uv = uv_fan if dry or r.random() > .13 else CANE_DRY
        sheet(mesh, 'leaf', np.stack([root, root + d * s * .55, root + d * s + out * s * .06]), across(a + r.normal(0, .5)), s * .48, uv, GREY * tone * r.uniform(.86, 1.12), [.42, .85, 1], 2, 0, unit(out * .8 + UP * .8))
    if level < 2:
        for k in range([n, n // 3][level]):
            r = np.random.default_rng(seed * 100 + k)
            turn = 2.39996 * k + r.normal(0, .3)
            root = np.array([np.cos(turn), 0, np.sin(turn)]) * r.uniform(.03, .34) - UP * .03
            line, t = bent(root + UP * height * r.uniform(0, .30), turn, np.radians(r.uniform(66, 86)), np.radians(r.uniform(35, 118)), height * r.uniform(.52, .84), [5, 3][level], 1.7)
            sheet(mesh, 'leaf', line, across(turn, r.normal(0, .3)), .017 * height * .5 * [1, 1.7][level], uv_blade if r.random() > (.0 if dry else .12) else BLADE_DRY, GREY * tone * r.uniform(.82, 1.2), np.interp(t, [0, .4, 1], [.5, .9, 1]), 2, 0, UP * .6)
    for k in range(plumes):
        r = np.random.default_rng(seed * 100 + 900 + k)
        if level == 3:
            break
        turn = 2.4 * k + 1
        line, t = bent(np.array([np.cos(turn), 0, np.sin(turn)]) * .15, turn, np.radians(r.uniform(76, 88)), np.radians(r.uniform(8, 26)), height * r.uniform(1.0, 1.22), 3)
        sheet(mesh, 'leaf', line[1:], across(turn + 1.2 * k), height * .045, PLUME, GREY * r.uniform(.9, 1.1), [.8, 1], 2, 0, UP * .5)
        if level == 0:
            stem(mesh, 'wood', line[:2], [.012, .008], 3, np.array([.56, .60, .34]), (.5, .8), 1.0)
    return mesh


def pioneer(level, shadow=None):
    """A young tree of cleared ground with large round leaves in tiers."""
    rng = np.random.default_rng(241)
    mesh = Mesh()
    tops = [(0, 3.5, 0, 1.0), (.62, 2.75, .25, .85), (-.55, 2.5, .38, .85), (.10, 2.15, -.70, .9), (-.35, 1.55, -.45, .7), (.55, 1.45, -.15, .7)]
    wood = 'shadow' if shadow else 'wood'
    foot = np.array([0, -.05, 0.])
    if level < 3 or shadow:
        stem(mesh, wood, [foot, [.05, 1.7, .03], [0, 3.3, 0]], [.045, .035, .015], [6, 4, 3, 3][level], np.array([.60, .60, .46]), (.6, .85))
    if level < 2 and not shadow:
        for x, y, z, s in tops[1:]:
            stem(mesh, 'wood', [[.03, y - .75, .02], [x * .6, y - .25, z * .6], [x, y - .1, z]], [.02, .014, .008], 3, np.array([.58, .60, .42]), (.6, .85))
    if shadow:
        core(mesh, [(x, z, .55 * s, .55 * s, .1) for x, y, z, s in tops[:0]] or [(0, 0, .1, .1, .1)], .5, 4, 2, 'shadow')
    for i, (x, y, z, s) in enumerate(tops):
        n = [9, 6, 4, 3][level] if not shadow else 3
        for k in range(n):
            r = np.random.default_rng(2410 + i * 20 + k)
            turn = 2.39996 * k + i
            rise = np.radians(np.interp(k / max(n - 1, 1), [0, 1], [62, -8]) + r.normal(0, 8))
            out = np.array([np.cos(turn), 0, np.sin(turn)])
            d = out * np.cos(rise) + UP * np.sin(rise)
            size = s * r.uniform(.72, .98) * [1, 1.15, 1.35, 1.55][level]
            root = np.array([x, y - .12, z])
            line = np.stack([root, root + d * size * .55, root + d * size - UP * size * .16])
            N = unit(out * .5 + UP * .9)
            if shadow:
                sheet(mesh, 'shadow', line, across(turn), size * .40, (0, 1, 0, 1), (1, 1, 1), np.ones(3), 2)
            else:
                sheet(mesh, 'leaf', line[[0, 1, 2]] if level < 2 else line[[0, 2]], across(turn, r.normal(0, .25)), size * .5, BIG, GREY * r.uniform(.88, 1.12), np.linspace(.62, 1, 3 if level < 2 else 2) * (.72 + .28 * y / 3.5), 2, 0, N)
    return mesh


def mast_foot(level, shadow=None):
    """Creepers that have climbed a mast (a round foot of .9 m, thin above), hollow: the mast stands in it."""
    rng = np.random.default_rng(251)
    mesh = Mesh()
    n = [58, 30, 14, 7][level]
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
        spray(mesh, P, N, size, CREEPER if r.random() < .8 else HANG, r.uniform(.86, 1.14) * np.array([1, 1, .95]), np.interp(y, [0, 1], [.7, 1]), r, .22, 2, wide=.5)
    return mesh


def thorn(level, shadow=None):
    """Prosopis: many thin stems from one foot, a loose low crown with air in it, bare below."""
    rng = np.random.default_rng(263)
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
                spray(mesh, P, N, size, THORN, r.uniform(.84, 1.16) * np.array([1.04, 1, .92]), .72 + .28 * np.clip(P[1] / 1.8, 0, 1), r, .6)
    return mesh


PLANTS = {
    'Thicket_A': thicket, 'Thicket_B': smothered, 'Thicket_C': low_mat, 'Lantana_A': lantana,
    'Cane_A': lambda level, shadow=None: cane(level, shadow, 233, BLADE, CANE, 4, 2.35, 84, np.array([1, 1, .95])),
    'Pioneer_A': pioneer, 'MastFoot_A': mast_foot, 'Scrub_A': thorn,
    'CaneDry_A': lambda level, shadow=None: cane(level, shadow, 239, BLADE_DRY, CANE_DRY, 3, 1.45, 66, np.array([1, 1, 1.0]))}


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
