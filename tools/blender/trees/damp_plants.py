"""The plants of damp ground and shade: taro and elephant-ear, two ferns, two screwpines. Four levels and one
shadow shape each, as garden.py; their leaves are damp_maps.py's. Heights are those the older models had at a scale of 1."""
import numpy as np
from pathlib import Path
from treemesh import Mesh, unit
from garden import sheet, stem, UP

OUT = Path(__file__).resolve().parents[3] / '.local/trees'
W, H = 2048.0, 1024.0
def box(x0, y0, w, h, m=2): return ((x0 + m) / W, (x0 + w - m) / W, (y0 + m) / H, (y0 + h - m) / H)
TARO, TARO_OLD, ALOCASIA = box(0, 0, 512, 640), box(0, 640, 384, 384), box(512, 0, 512, 640)
DITCH, SWORD = box(1024, 0, 256, 1024), box(1280, 0, 192, 1024)
STRAP, STRAP_DRY, FAN, FAN_DRY = box(1472, 0, 128, 1024), box(1600, 0, 64, 1024), box(1664, 0, 384, 512), box(1664, 512, 384, 512)
GREY = np.array([.5, .5, .5])


def bent(root, turn, rise, bend, length, rows, power=1.3, kink=None):
    """A line that leaves `root` rising by `rise` and has turned down by `bend` at its end (radians)."""
    fine = np.linspace(0, 1, 33)
    fall = bend * fine ** power if kink is None else bend * np.clip((fine - kink) / .22, 0, 1) + .25 * bend * fine
    a = rise - fall
    d = np.stack([np.cos(a) * np.cos(turn), np.sin(a), np.cos(a) * np.sin(turn)], -1)
    line = np.concatenate([[[0, 0, 0]], np.cumsum((d[1:] + d[:-1]) * .5 / 32, 0)]) * length + root
    t = np.linspace(0, 1, rows)
    return np.stack([np.interp(t, fine, line[:, q]) for q in range(3)], -1), t


def across(turn, tilt=0.0):
    return np.array([-np.sin(turn), tilt, np.cos(turn)])


def ears(level, shadow, seed, plants, leaves, uv, join, stalk, size, wide, spread_, rise0, hang, tone0, old_share):
    """Leaves like hearts on long soft stalks that all come out of the ground."""
    rng = np.random.default_rng(seed)
    mesh = Mesh()
    dark = np.array([.46, .66, .30]) if seed != 7 else np.array([.52, .72, .34])
    for i in range(plants):
        a = 2.4 * i + rng.uniform(0, .7)
        base = np.array([np.cos(a), 0, np.sin(a)]) * spread_ * (0 if i == 0 else rng.uniform(.65, 1.0)) - UP * .04
        grow = (1.0 if i == 0 else rng.uniform(.62, .95))
        n = leaves if i == 0 else max(leaves - rng.integers(0, 3), 3)
        for k in range(n):
            age = (k + .4) / n
            turn = a + 2.39996 * k + rng.normal(0, .25)
            L = stalk * grow * np.interp(age, [0, .3, 1], [.85, 1.0, .80]) * rng.uniform(.93, 1.07)
            rise = np.radians(np.interp(age, [0, 1], rise0) + rng.normal(0, 4))
            line, t = bent(base, turn, rise, np.radians(np.interp(age, [0, 1], [10, 48])), L, 4)
            big = size * grow * np.interp(age, [0, .25, 1], [.62, 1.0, .95]) * rng.uniform(.9, 1.1)
            old = rng.random() < old_share and age > .7
            dip = np.radians(np.interp(age, [0, 1], hang) + rng.normal(0, 9))
            light = np.interp(age, [0, 1], [1.0, .72])
            tone = GREY * tone0 * rng.uniform(.86, 1.12) * [rng.uniform(.95, 1.08), 1, .95]
            tilt = rng.normal(0, .22)
            woody = rng.uniform(.85, 1.1)
            if level == 3 and k % 2 and not shadow:
                continue
            at = line[-1]
            d = np.array([np.cos(dip) * np.cos(turn), -np.sin(dip), np.cos(dip) * np.sin(turn)])
            d2 = unit(d - UP * .5)
            more = [1, 1, 1.05, 1.3][level] if not shadow else .95
            back, tip = big * join * more, big * (1 - join) * more
            rows = [4, 3, 2, 2][level] if not shadow else 2
            f = np.linspace(-back, tip, rows) if rows != 3 else np.array([-back, tip * .30, tip])
            pts = np.stack([at + (d * q if q < 0 else unit(d * (1 - q / tip * .5) + d2 * q / tip * .5) * q) for q in f])
            vfix = (f + back) / (back + tip)
            u0, u1, v0, v1 = uv if not old else TARO_OLD
            half = big * wide * .5 * more
            if shadow:
                sheet(mesh, 'shadow', pts, across(turn, tilt), half * np.array([.9, .45]), (0, 1, 0, 1), (1, 1, 1), np.ones(rows), 2)
                continue
            _heart(mesh, pts, across(turn, tilt), half, (u0, u1, v0, v1), vfix, tone, light * np.linspace(.95, 1, rows), [3, 3, 2, 2][level], .13 if level < 2 else 0)
            if level < 3:
                r = .017 * (L / .9) ** .8
                p = line if level == 0 else line[[0, 2, 3]] if level == 1 else line[[0, 3]]
                stem(mesh, 'wood', p, np.linspace(r * 1.5, r * .55, len(p)), 3, dark * woody, (.35, .85), 1.0)
    return mesh


def _heart(mesh, line, side, half, uv_box, v_at, colour, light, cols, cup):
    """garden.py's sheet with rows at uneven places along the leaf."""
    u0, u1, v0, v1 = uv_box
    n = len(line)
    ahead = unit(np.gradient(line, axis=0))
    s = unit(side - ahead * (ahead * side).sum(-1, keepdims=True))
    top = np.cross(s, ahead)
    top *= np.sign(top[:, 1:2] + 1e-6)
    k = np.linspace(-1, 1, cols)
    P = line[:, None] + s[:, None] * (k * half)[None, :, None] + top[:, None] * (np.abs(k) * half * cup)[None, :, None]
    uv = np.stack(np.broadcast_arrays((u0 + (u1 - u0) * (k * .5 + .5))[None], (v1 + (v0 - v1) * v_at)[:, None]), -1)
    N = np.repeat(unit(top + UP * .25)[:, None], cols, 1)
    C = np.concatenate([np.broadcast_to(np.clip(colour, 0, 1), (n, cols, 3)), np.broadcast_to(np.asarray(light, float).reshape(-1, 1, 1), (n, cols, 1))], -1)
    mesh.grid('leaf', P[::-1], uv[::-1], C[::-1], normal=N[::-1])


def taro(level, shadow=None):
    return ears(level, shadow, 5, 6, 7, TARO, .30, 1.22, .54, .82, .66, (85, 54), (34, 66), np.array([1.0, 1.0, 1.0]), .10)


def alocasia(level, shadow=None):
    return ears(level, shadow, 7, 4, 6, ALOCASIA, .22, 1.25, .82, .82, .62, (86, 54), (-38, 36), np.array([1.0, 1.02, .95]), .0)


def fern(level, shadow, seed, crowns, fronds, uv, length, ratio, spread_, rise0, bend0, tone0):
    rng = np.random.default_rng(seed)
    mesh = Mesh()
    for i in range(crowns):
        a = 2.4 * i + .5
        base = np.array([np.cos(a), 0, np.sin(a)]) * spread_ * (0 if i == 0 else rng.uniform(.7, 1.0)) - UP * .02
        grow = 1.0 if i == 0 else rng.uniform(.68, .92)
        n = fronds if i == 0 else fronds - 2
        for k in range(n):
            age = (k + .5) / n
            turn = a + 2.39996 * k + rng.normal(0, .2)
            L = length * grow * np.interp(age, [0, .2, 1], [.80, 1.0, .85]) * rng.uniform(.88, 1.08)
            rise = np.radians(np.interp(age, [0, 1], rise0) + rng.normal(0, 5))
            bend = np.radians(np.interp(age, [0, 1], bend0) * rng.uniform(.85, 1.15))
            tone = GREY * tone0 * rng.uniform(.82, 1.12) * ([1.0, 1, .95] if age < .85 or rng.random() < .5 else [1.35, .92, .7])
            tilt = rng.normal(0, .25)
            tip = np.array([1.35, .84, .62]) * .9 if rng.random() < .28 else np.ones(3)  # some dry back from the tip
            step = [1, 1, 2, 3][level] if not shadow else 3
            if k % step:
                continue
            rows, cols = ([5, 4, 3, 2][level], [3, 2, 2, 2][level]) if not shadow else (3, 2)
            line, t = bent(base, turn, rise, bend, L, rows)
            half = L * ratio * .5 * ([1, 1, 1.45, 2.0][level] if not shadow else 1.5)
            if shadow:
                sheet(mesh, 'shadow', line, across(turn, tilt), half * np.array([.3, 1, .3]), (0, 1, 0, 1), (1, 1, 1), np.ones(rows), 2)
            else:
                sheet(mesh, 'leaf', line, across(turn, tilt), half, uv, tone * np.stack([1 + (tip - 1) * k for k in np.clip((t - .55) / .3, 0, 1)])[:, None], np.interp(t, [0, .35, 1], [.30, .80, 1]) * np.interp(age, [0, 1], [1, .85]), cols, .16 if cols > 2 else 0, UP * .35)
    return mesh


def ditch_fern(level, shadow=None):
    return fern(level, shadow, 17, 4, 14, DITCH, 1.02, .30, .36, (82, 34), (52, 92), np.array([1.0, 1.0, 1.0]))


def sword_fern(level, shadow=None):
    return fern(level, shadow, 23, 5, 16, SWORD, .92, .17, .34, (84, 22), (60, 125), np.array([1.02, 1.0, .95]))


def screwpine(level, shadow, seed, heads, leaves, reach, half):
    """`heads`: (x, y, z of the leaf head; how far down its stem comes from the common foot)."""
    rng = np.random.default_rng(seed)
    mesh = Mesh()
    wood = 'shadow' if shadow else 'wood'
    grey = np.array([.55, .52, .47])
    for i, (x, y, z, size) in enumerate(heads):
        top = np.array([x, y, z])
        foot = np.array([x * .15, -.05, z * .15]) if y > .5 else np.array([x, -.05, z])
        if y > .5:
            mid = foot * .5 + top * .5 + np.array([x, 0, z]) * .22 - UP * .05
            at = [foot, mid, top + UP * .05] if level < 3 else [foot, top]
            stem(mesh, wood, at, [.062, .050, .046][:len(at)], [6, 4, 3, 3][level] if not shadow else 3, grey, (.55, .5), 1.0)
            if level < 2 and not shadow:
                for q in range(4):  # stilts
                    b = 1.6 * q + i + rng.uniform(-.3, .3)
                    root = foot * (1 - .33) + mid * .33 + UP * (.05 * q)
                    end = np.array([root[0] + .30 * np.cos(b), -.05, root[2] + .30 * np.sin(b)])
                    stem(mesh, 'wood', [root, end], [.024, .02], 3, grey * .95, (.5, .45), 1.0)
        n = int(leaves * size)
        if level >= 2 or shadow:
            m = [0, 0, 11, 6][level] if not shadow else 6
            for k in range(m):
                age = (k + .5) / m
                turn = 2.39996 * k + i
                L = reach * size * np.interp(age, [0, .4, 1], [.80, 1.0, .92])
                line, t = bent(top, turn, np.radians(np.interp(age, [0, 1], [80, 0])), np.radians(np.interp(age, [0, 1], [40, 88])), L, 3 if level == 2 or shadow else 2)
                wide = L * (.36 if level == 2 else .44)
                tone = GREY * rng.uniform(.88, 1.1)
                if shadow:
                    sheet(mesh, 'shadow', line, across(turn), wide * np.array([.25, .75, .8]), (0, 1, 0, 1), (1, 1, 1), np.ones(3), 2)
                else:
                    sheet(mesh, 'leaf', line, across(turn, rng.normal(0, .3)), wide, FAN, tone, np.interp(t, [0, .5, 1], [.4, .85, 1]) * np.interp(age, [0, 1], [1, .75]), 2, 0, UP * .4)
        else:
            for k in range(n):
                age = (k + .5) / n
                if level == 1 and k % 2:
                    continue
                turn = (k % 3) * 2 * np.pi / 3 + k * .11 + i + rng.normal(0, .07)  # three rows of leaves that wind round the stem
                L = reach * size * np.interp(age, [0, .35, 1], [.72, 1.0, .88]) * rng.uniform(.9, 1.08)
                rise = np.radians(np.interp(age, [0, 1], [86, 8]) + rng.normal(0, 5))
                fall = np.radians(np.interp(age, [0, .3, 1], [22, 78, 74]) * rng.uniform(.8, 1.2))
                line, t = bent(top - UP * .16 * age, turn, rise, fall, L, [6, 4][level], kink=rng.uniform(.42, .62))
                tone = GREY * rng.uniform(.82, 1.14) * [rng.uniform(.95, 1.08), 1, 1]
                sheet(mesh, 'leaf', line, across(turn, rng.normal(0, .12)), half * [1, 1.55][level] * size ** .5, STRAP, tone, np.interp(t, [0, .3, 1], [.38, .8, 1]) * np.interp(age, [0, 1], [1, .75]), [3, 2][level], .45 if level == 0 else 0, UP * .3)
        if level < 3 and not shadow:  # old leaves hang dry under the head
            for k in range([7, 4, 2][level]):
                turn = 2.4 * k + i * 1.3
                line, t = bent(top - UP * .16, turn, np.radians(-12), np.radians(66), min(y + .15, reach * .72) if y > .5 else reach * .5, 3)
                wide, uv = (half * .8, STRAP_DRY) if level < 2 else (reach * .22, FAN_DRY)
                sheet(mesh, 'leaf', line, across(turn, .1), wide, uv, GREY * rng.uniform(.8, 1.05), [.5, .55, .5], 2, 0)
    if level < 2 and not shadow and seed == 31:  # the fruit, like a small pineapple
        x, y, z, _ = heads[0]
        mesh.ball('wood', np.array([x + .16, y - .12, z + .10]), .085, [5, 3][level], [7, 5][level], (0, .3, 0, .2), (.66, .46, .20, .7), long=1.35)
    return mesh


def screwpine_tree(level, shadow=None):
    return screwpine(level, shadow, 31, [(.10, 1.42, .05, 1.0), (.72, 1.06, -.38, .86), (-.58, 1.14, .50, .9), (-.36, .74, -.62, .72)], 48, 1.14, .036)


def screwpine_bank(level, shadow=None):
    return screwpine(level, shadow, 37, [(0, .18, 0, 1.0), (.80, .12, .28, .84), (-.62, .14, .56, .92), (-.20, .10, -.78, .8), (.52, .75, -.52, .66)], 40, 1.34, .038)


PLANTS = {'Taro_A': taro, 'Taro_B': alocasia, 'Fern_A': ditch_fern, 'Fern_B': sword_fern, 'Screwpine_A': screwpine_tree, 'Screwpine_B': screwpine_bank}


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
