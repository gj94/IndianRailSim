"""The palmyra, the banana clump and the bamboo clump: four levels and three shadow shapes each, as palms.py.
Their leaves are garden_maps.py's. The areca palm is in palms.py."""
import sys
from pathlib import Path
import numpy as np
from treemesh import Mesh, unit

OUT = Path(__file__).resolve().parents[3] / '.local/trees'
FAN, BLADE, SPRAY, DRY = (.002, .498, .002, .998), (.502, .748, .004, .996), (.752, .998, .004, .496), (.752, .998, .504, .996)
UP = np.array([0, 1.0, 0])


def sheet(mesh, surface, line, side, half, uv_box, colour, light, cols=3, cup=0.0, face=None):
    """A leaf along `line` (foot first), half as wide as `half` says at each row."""
    line = np.asarray(line, float)
    n = len(line)
    ahead = unit(np.gradient(line, axis=0))
    side = unit(side - ahead * (ahead * side).sum(-1, keepdims=True))
    top = np.cross(side, ahead)
    top *= np.sign(top[:, 1:2] + 1e-6)
    k = np.linspace(-1, 1, cols)
    half = np.broadcast_to(np.asarray(half, float), n)
    P = line[:, None] + side[:, None] * (k[None] * half[:, None])[..., None] + top[:, None] * (np.abs(k)[None] * half[:, None] * cup)[..., None]
    u0, u1, v0, v1 = uv_box
    uv = np.stack(np.broadcast_arrays((u0 + (u1 - u0) * (k * .5 + .5))[None], (v1 + (v0 - v1) * np.linspace(0, 1, n))[:, None]), -1)
    N = np.repeat((top if face is None else unit(top + face))[:, None], cols, 1)
    C = np.concatenate([np.broadcast_to(np.clip(colour, 0, 1), (n, cols, 3)), np.broadcast_to(np.asarray(light, float).reshape(-1, 1, 1), (n, cols, 1))], -1)
    mesh.grid(surface, P[::-1], uv[::-1], C[::-1], normal=N[::-1])


def stem(mesh, surface, path, radii, sides, tone, a=(.95, .7), v=1.6):
    path = np.asarray(path, float)
    c = np.concatenate([np.broadcast_to(tone, (len(path), 3)), np.linspace(a[0], a[1], len(path))[:, None]], -1)
    mesh.tube(surface, path, np.asarray(radii, float), sides, (0, max(round(float(np.max(radii)) * 6.3 / .9), 1), 0, 1), c, v_scale=v)


def palmyra(level, shadow=None):
    rng = np.random.default_rng(19)
    mesh = Mesh()
    H = 15.6
    wood, leaf = ('shadow', 'shadow') if shadow else ('wood', 'leaf')
    sides = [11, 7, 5, 4][level] if not shadow else 4
    y = np.array([-.3, 0, .35, 1.2, 4, 7, 10, 13, H]) if level < 2 and not shadow else np.array([-.3, .5, 7, H])
    f = np.clip(y / H, 0, 1)
    path = np.stack([.35 * f ** 1.6, y, .12 * np.sin(f * 3)], -1)
    r = .205 + .05 * np.exp(-((f - .62) / .2) ** 2) + .16 * np.exp(-np.maximum(y, 0) / .5) - .05 * f
    stem(mesh, wood, path, r, sides, np.array([.34, .33, .33]), (.95, .6))
    head = np.array([.35, H, .12 * np.sin(3)])
    n = 40
    keep = 1 if not shadow else {'shadow': 1, 'shadow_far': 2, 'shadow_least': 4}[shadow]
    for k in range(n):
        age = (k + .5) / n
        rise = np.radians(np.interp(age, [0, .15, .5, .8, 1], [84, 62, 14, -34, -74]) + rng.normal(0, 6))
        turn = 2.39996 * k + rng.normal(0, .12)
        stalk = np.interp(age, [0, .2, 1], [.7, 1.15, 1.0]) * rng.uniform(.9, 1.1)
        size = np.interp(age, [0, .15, 1], [.75, 1.0, .92]) * rng.uniform(.92, 1.08) * 1.02
        roll = rng.normal(0, .45)
        dead = age > .84
        if k % keep:
            continue
        d = np.array([np.cos(rise) * np.cos(turn), np.sin(rise), np.cos(rise) * np.sin(turn)])
        root = head + d * .16 - UP * .5 * age
        at = root + d * stalk
        side = unit(np.cross(d, UP) if abs(d[1]) < .98 else np.array([-np.sin(turn), 0, np.cos(turn)]))
        up = np.cross(side, d)
        side = unit(side * np.cos(roll) + up * np.sin(roll))
        d2 = unit(d - UP * (.25 if not dead else .7))
        tone = np.array([.5, .5, .5]) * rng.uniform(.88, 1.12) * ([1.08, 1.04, .85] if age > .6 else [1, 1, 1]) if not dead else np.array([.66, .50, .40]) * rng.uniform(.8, 1.05)
        light = np.interp(age, [0, .5, 1], [1.0, .85, .55])
        # the picture's stalk joins at .625 of its height from the top
        foot, tip = at - d2 * size * .74, at + d2 * size * 1.26
        rows = 3 if level < 2 and not shadow else 2
        line = np.stack([foot + (tip - foot) * t + d2 * 0 - UP * size * .10 * t * t for t in np.linspace(0, 1, rows)])
        if shadow:
            grow = {1: .78, 2: .95, 4: 1.2}[keep]
            c = at + d2 * size * .2
            a = np.linspace(-2.2, 2.2, 5 if keep == 1 else 4)
            ring = np.stack([c + (d2 * np.cos(q) + side * np.sin(q)) * size * grow for q in a])
            P = np.stack([np.repeat(c[None] - d2 * size * .2, len(a), 0), ring])
            mesh.grid('shadow', P, np.stack(np.meshgrid(np.linspace(0, 1, len(a)), [0., 1.]), -1), (1, 1, 1, 1))
        else:
            sheet(mesh, leaf, line, side, size, FAN, tone, np.full(rows, light) * np.linspace(.75, 1, rows), 3 if level < 2 else 2, .22 if level < 2 else 0, unit(d + UP * .6) * .6)
        if level < 2 and not shadow:
            stem(mesh, 'wood', np.stack([root, at + d2 * .05]), [.035, .018], 3, np.array([.52, .54, .34]) if not dead else np.array([.5, .42, .34]), (.4, .8))
    if level < 3 and not shadow:
        for k in range(9):  # the round fruits, in the foot of the crown
            a = k * 2.4
            mesh.ball('wood', head + np.array([np.cos(a) * .42, -.45 - .12 * (k % 3), np.sin(a) * .42]), .085, [4, 3, 2][level], [6, 5, 4][level], (0, .4, 0, .2), (.26, .20, .20, .7))
    return mesh


def banana(level, shadow=None, seed=29, stems=4):
    rng = np.random.default_rng(seed)
    mesh = Mesh()
    wood, leaf = ('shadow', 'shadow') if shadow else ('wood', 'leaf')
    skip = {None: [1, 1, 1, 2][level], 'shadow': 1, 'shadow_far': 1, 'shadow_least': 2}[shadow]
    rows = [6, 4, 3, 3][level] if not shadow else (4 if shadow == 'shadow' else 3)
    cols = [3, 3, 2, 2][level] if not shadow else 2
    for i in range(stems):
        a = i * 2.2 + rng.uniform(0, .6)
        tall = [2.7, 2.2, 1.7, 1.1, 2.4][i % 5] * rng.uniform(.94, 1.06)
        base = np.array([np.cos(a), 0, np.sin(a)]) * (.12 if i == 0 else rng.uniform(.45, .85))
        lean = np.array([base[0], 0, base[2]]) * .22
        y = np.array([-.1, .25, tall * .5, tall])
        path = base + lean * (y / tall)[:, None] + UP * y[:, None]
        thick = .105 * (tall / 2.5) ** .6
        stem(mesh, wood, path, thick * np.array([1.25, 1.1, .9, .62]), [8, 5, 4, 3][level] if not shadow else 3, np.array([.56, .60, .34]), (.8, .6), 1.4)
        head = path[-1]
        n = 9 if tall > 1.6 else 6
        for k in range(n):
            age = (k + .3) / n
            rise = np.radians(np.interp(age, [0, .3, .7, 1], [84, 62, 36, 8]) + rng.normal(0, 5))
            bend = np.radians(np.interp(age, [0, .3, .7, 1], [20, 62, 86, 92]) * rng.uniform(.85, 1.15))
            turn = 2.6 * k + a + rng.normal(0, .25)
            L = np.interp(age, [0, .15, 1], [.55, .95, 1.0]) * 2.25 * (tall / 2.6) ** .5 * rng.uniform(.9, 1.08)
            wide = .30 * (tall / 2.6) ** .3 * (np.interp(age, [0, .15], [.4, 1]))
            tilt = rng.normal(0, .3)
            tone = np.array([.5, .5, .5]) * rng.uniform(.88, 1.12) * [1.0 + .12 * age, 1, .95]
            if k % skip:
                continue
            t = np.linspace(0, 1, rows)
            fine = np.linspace(0, 1, 25)
            r = rise - bend * fine ** 1.2
            d = np.stack([np.cos(r) * np.cos(turn), np.sin(r), np.cos(r) * np.sin(turn)], -1)
            line = np.cumsum(np.concatenate([[[0, 0, 0]], (d[1:] + d[:-1]) * .5 / 24]), 0) * L + head - UP * .12 * age
            pts = np.stack([np.interp(t, fine, line[:, q]) for q in range(3)], -1)
            side = np.array([-np.sin(turn), tilt, np.cos(turn)])
            if shadow:
                half = np.interp(t, [0, .2, .8, 1], [.05, .8, .8, .15]) * wide * (1 if skip == 1 else 1.3)
                sheet(mesh, 'shadow', pts, side, half, (0, 1, 0, 1), (1, 1, 1), np.ones(rows), 2)
            else:
                sheet(mesh, 'leaf', pts, side, wide, BLADE, tone, np.interp(t, [0, .3, 1], [.55, .9, 1]) * np.interp(age, [0, 1], [1, .82]), cols, .28 if cols > 2 else 0)
        if not shadow and level < 3:
            for k in range(3 if tall > 1.6 else 1):  # old leaves hang dry along the stem
                turn = a + 1.3 + 2.1 * k
                out = np.array([np.cos(turn), 0, np.sin(turn)])
                root = head - UP * (.15 + .1 * k)
                pts = np.stack([root, root + out * .30 - UP * .18, root + out * .34 - UP * (.85 + .3 * rng.random()) * tall / 2.4])
                sheet(mesh, 'leaf', pts, np.array([-np.sin(turn), .2, np.cos(turn)]), .17, DRY, np.array([.5, .5, .5]) * rng.uniform(.8, 1.1), [.5, .7, .6], 2)
        if i == 0 and level < 3 and not shadow:  # a bunch
            out = np.array([np.cos(a + 2), 0, np.sin(a + 2)])
            for q in range(3 if level == 0 else 1):
                mesh.ball('wood', head + out * .34 - UP * (.28 + .16 * q), .13 if level == 0 else .19, 3, 6 if level == 0 else 4, (0, .5, 0, .3), (.54, .68, .28, .7), long=1.2 if level == 0 else 1.7)
    return mesh


def bamboo(level, shadow=None):
    rng = np.random.default_rng(37)
    mesh = Mesh()
    n = 30
    step = {None: [1, 1, 2, 3][level], 'shadow': 2, 'shadow_far': 3, 'shadow_least': 5}[shadow]
    share = {None: [1, .5, .26, .14][level], 'shadow': .4, 'shadow_far': .2, 'shadow_least': .10}[shadow]
    grow = {None: [1, 1.35, 1.8, 2.4][level], 'shadow': 1.3, 'shadow_far': 1.8, 'shadow_least': 2.5}[shadow]
    for k in range(n):
        a = 2.4 * k + rng.normal(0, .2)
        r = .95 * np.sqrt((k + .5) / n)
        H = rng.uniform(8.6, 12.6) * (1 - .18 * r)
        arch = rng.uniform(.6, 1.25) * (.45 + .75 * r)
        out = np.array([np.cos(a), 0, np.sin(a)])
        t = np.linspace(0, 1, [7, 5, 4, 3][level] if not shadow else 3)
        def at(t):
            t = np.asarray(t)[..., None]
            return out * r + out * (arch * 3.6 * t ** 2.6 + .3 * t) + UP * H * (t - .26 * arch * t ** 4)
        tone = np.array([.62, .66, .36]) * rng.uniform(.8, 1.08)
        if k % step == 0:
            stem(mesh, 'shadow' if shadow else 'wood', at(t), .042 * (1 - .85 * t) * (1 if step < 3 else 1.6) + .004, 3, tone, (.55, .9), 1.2)
        m = 15
        rank = rng.permutation(m)
        for j in range(m):
            f = .30 + .70 * (j + .5) / m
            d = unit(rng.normal(0, .55, 3) + out * .5 - UP * .15)
            size = rng.uniform(1.15, 1.7) * (1.1 - .3 * f)
            tn = np.array([.5, .5, .5]) * rng.uniform(.84, 1.14) * [rng.uniform(.95, 1.12), 1, .95]
            look = unit(out * .6 + UP * .6 + rng.normal(0, .5, 3))
            if rank[j] >= share * m:
                continue
            root = at(f) - d * size * (grow - 1) * .5
            L = size * grow
            pts = np.stack([root, root + d * L * .5 - UP * .08 * L, root + d * L - UP * .30 * L])
            side = np.cross(d, look)
            light = np.clip(.45 + .55 * f, 0, 1)
            if shadow:
                sheet(mesh, 'shadow', pts, side, np.array([.08, .30, .12]) * L, (0, 1, 0, 1), (1, 1, 1), np.ones(3), 2)
            elif level == 0:
                sheet(mesh, 'leaf', pts, side, L * .5, SPRAY, tn, light * np.array([.7, .9, 1]), 2, 0, look)
            else:
                sheet(mesh, 'leaf', pts[[0, 2]], side, L * .5, SPRAY, tn, light * np.array([.7, 1]), 2, 0, look)
    return mesh


PLANTS = {'Palmyra_A': palmyra, 'Banana_A': banana, 'Banana_B': lambda level, shadow=None: banana(level, shadow, 53, 2), 'Bamboo_A': bamboo}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make in PLANTS.items():
        note = []
        for level in range(4):
            mesh = make(level)
            lo, hi = mesh.bounds()
            mesh.write(OUT / f'{name}_{level}.tree')
            note.append(mesh.triangles())
            if level == 0:
                size = f'height {hi[1]:.2f} width {(hi[0] - lo[0] + hi[2] - lo[2]) * .5:.2f}'
        for step in ('shadow', 'shadow_far', 'shadow_least'):
            mesh = make(3 if step == 'shadow_least' else 2, step)
            mesh.write(OUT / f'{name}_{step}.tree', plain=('shadow',))
            note.append(mesh.triangles())
        print(f'TREE {name}: {size}, triangles {note}')


if __name__ == "__main__":
    main()
