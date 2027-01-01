"""Where things are in the Chennai suburban EMU's coaches: one place for the builder, the seat markers and the checks.

Metres. r runs from the coach's plain rear end towards its front (the cab, in a motor coach); y = r - LENGTH / 2.
Sources of every number: docs/chennai/emu.md. (P) published, (M) measured by perspective on a photograph, (A) assumed.
"""
LENGTH, PITCH, WIDTH, HEIGHT = 20.726, 21.6, 3.658, 3.81  # P: over body, over couplers, body, roof
SOLE, FLOOR, WAIST, CANT = 1.0, 1.22, 2.0, 3.22             # A, A, M (cream above, green below), A
BOGIES, WHEELBASE, WHEEL = 14.63, 2.896, .476               # P
SHEET = .045
INNER = WIDTH / 2 - SHEET
DOOR = 1.25                                                 # M
DOORS = {'dmc': (4.15, 8.75, 13.35), 'tc': (4.15, 8.75, 13.35, 17.95)}  # M
SHUT = {'dmc': (8.75,), 'tc': ()}                           # M: this leaf is shut in every photograph
WINDOW = (.85, .98, 2.43)                                   # M: width, height, middle above the rail
PAIR = .52                                                  # M: half the distance between the two windows of a pair
WINDOWS = {'dmc': (1.85, 6.45, 11.05, 15.45), 'tc': (1.85, 6.45, 11.05, 15.65)}
SINGLE = {'dmc': (), 'tc': (19.70,)}
CAB_WALL, HT_WALL = LENGTH - 1.80, LENGTH - 4.20            # A within P: cab about 1 m clear, equipment room up to 3.5 m
HATCH = (LENGTH - 3.66, LENGTH - 2.27)                      # M: louvred door of the equipment room
BENCH, SEAT_W, BENCH_DEPTH = 1.32, .42, .50                 # A: three to a bench
KINDS = {'dmc': 'dmc', 'tc': 'tc', 'tl': 'tc'}


def y(r):
    return r - LENGTH / 2


def benches(kind):
    """[(r of the bench's back, facing +1 front / -1 rear, places)], the same on both sides of the aisle."""
    out, d = [], DOOR / 2 + .06
    doors = DOORS[kind]
    bays = [(.06, doors[0] - d)] + [(a + d, b - d) for a, b in zip(doors, doors[1:])]
    for a, b in bays:
        m = (a + b) / 2
        out += [(a, 1, 3), (m - .02, -1, 3), (m + .02, 1, 3), (b, -1, 3)]
    if kind == 'tc':
        out += [(doors[-1] + d, 1, 3), (LENGTH - .06, -1, 3)]
    else:
        out.append((HT_WALL - .04, -1, 2))
    return out


def seats(kind):
    """[(x, y, facing)]: 76 in a motor coach, 108 in a trailer (P)."""
    return [(s * (INNER - .06 - SEAT_W * (i + .5)), y(r) + f * .30, f)
            for r, f, n in benches(kind) for s in (1, -1) for i in range(n)]


if __name__ == '__main__':
    print({k: len(seats(k)) for k in DOORS})
