"""Chennai suburban EMU (ICF, 25 kV, WAU-4 type): driving motor coach, trailer, ladies' and first-class trailer.

Built on the owner's own generators (gj94/Amrit-Bharat scripts/: ablib, stocklib, bogielib, interiors, coach), which
also made the game's older EMU; a pinned copy of them is read from .local/amrit-bharat-source.
Frame of the masters: metres, rail top z = 0, the cab towards +Y. Sources and licences: docs/chennai/emu.md.

  blender -b --factory-startup --python build_chn_emu.py -- <out folder> [dmc tc tl]
"""
import math
import sys
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(HERE), str(ROOT / '.local/amrit-bharat-source/scripts')]
sys.dont_write_bytecode = True
import bmesh
import bpy
from mathutils import Matrix, Vector
import ablib
from ablib import MB, UVQuads, assign_materials, boolean_diff, coll, empty, front_text, plane_x, plane_y, rrect, side_text, smooth_by_angle
import stocklib as sl
import bogielib as bl
import interiors as ints
import coach
import layout as L

GREEN, CREAM, ROOF, END = 'AB_PaintGreen', 'AB_Cream', 'AB_PaintGrey', 'AB_PaintMaroon'
HL, HW, T, ZF, ZC = L.LENGTH / 2, L.WIDTH / 2, L.SHEET, L.FLOOR, L.CANT
TOP = L.HEIGHT - T - .03                       # under the ceiling
FRONT = [(1.0, .03), (1.25, 0), (2.0, 0), (2.3, .02), (3.2, .10), (3.42, .15), (3.58, .30), (3.72, .56), (3.81, .95)]
PLAIN = [(1.0, 0), (2.0, 0), (3.42, 0), (3.79, 0), (3.81, .025)]
SCREEN = (2.72, .84, 2.755)                    # windscreen: width, height, middle (M)
CORNER = .22


def fy(z):
    return HL - sl.sil_interp(FRONT, z)


def on_front(u, v, d=0.0):
    return Vector((u, fy(v) + d, v))


def roof_z(x):
    return ZC + (L.HEIGHT - ZC) * max(0, 1 - (abs(x) / HW) ** 2.6) ** (1 / 2.6)


def materials():
    mk = ablib._mk
    sl.extra_materials(); bl.extra_materials(); ints.materials()
    mk(GREEN, '#1C4438', rough=.48, coat=.1, tex='paint', nrm='paint_n')
    mk(CREAM, '#DDD09A', rough=.48, coat=.1, tex='paint', nrm='paint_n')
    mk(ROOF, '#A9AFB3', rough=.5, tex='paint', nrm='paint_n')
    mk(END, '#4A1D1B', rough=.6, tex='paint', nrm='paint_n')
    mk('AB_SashBlue', '#5F7F93', rough=.45)
    mk('AB_Seat', '#53291D', rough=.42, tex='leather')       # brown benches (photograph, 2012)
    mk('AB_Wall', '#CFCBBE', rough=.5, tex='panel')
    mk('AB_Ceiling', '#DAD8CF', rough=.5, tex='panel')
    mk('AB_Floor', '#777A7B', rough=.6, tex='floor')
    mk('AB_PlateCream', '#EFE6C4', rough=.5)
    mk('AB_LetterRed', '#B4261C', rough=.5)
    mk('AB_LetterGreen', '#1F5B45', rough=.5)
    mk('AB_LetterWhite', '#E9E9E2', rough=.5)
    mk('AB_LensRed', '#5A0E0A', rough=.15)                   # unlit; game/coach_ends.gd lights it at the tail
    mk('AB_HatchRed', '#B3382B', rough=.5)
    mk('AB_HatchGreen', '#3E7A5C', rough=.5)
    mk('AB_CabBlue', '#3F6EA3', rough=.6)
    mk('AB_CabGreen', '#A5C2B2', rough=.5)                   # the cab's walls and desk (docs/cabs/chn_emu.md)
    if 'AB_Stainless' not in ablib.MATS: mk('AB_Stainless', '#C4C7C8', metal=1.0, rough=.32, tex='brushed')
    if 'AB_EquipGrey' not in ablib.MATS: mk('AB_EquipGrey', '#8E9395', rough=.5)


class Car:
    def __init__(self, key, number):
        self.key, self.kind, self.number = key, L.KINDS[key], number
        self.cab = self.kind == 'dmc'
        n = self.name = 'CHN_EMU_' + key.upper()
        self.c = coll(n); self.root = empty(n, (0, 0, 0), self.c)
        self.ext, self.dec, self.inn = MB(n + '_Exterior'), MB(n + '_Decals'), MB(n + '_Interior')
        self.glass, self.cut, self.weather = MB(n + '_Glass'), MB(n + '_cutter'), UVQuads(n + '_Weathering')
        self.doors = [L.y(r) for r in L.DOORS[self.kind]]
        self.shut = [L.y(r) for r in L.SHUT[self.kind]]
        self.open = [d for d in self.doors if d not in self.shut]
        w = L.PAIR
        self.windows = [L.y(r) + e for r in L.WINDOWS[self.kind] for e in (-w, w)] + [L.y(r) for r in L.SINGLE[self.kind]]
        self.end = L.y(L.HT_WALL) if self.cab else HL - T      # where the saloon ends

    # ------------------------------------------------------------ shell
    def shell(self):
        front = FRONT if self.cab else PLAIN
        sil = [(-HL + sb, z) for z, sb in PLAIN] + [(HL - sb, z) for z, sb in reversed(front)]
        ob = sl.loft_body(self.name + '_Shell', self.c, sil, L.WIDTH, ZC, corner_r=CORNER, end_depth=.9, nx=9, t=T, round_ends=(self.cab, False))
        boolean_diff(ob, self.cut.finish(self.c))
        # the cutting joins level faces again: part the sheet where the colours change
        bm = bmesh.new(); bm.from_mesh(ob.data)
        for co, no in (((0, 0, L.WAIST), (0, 0, 1)), ((0, 0, ZC + .02), (0, 0, 1)), ((0, HL - .32, 0), (0, 1, 0))) + (((0, L.y(L.CAB_WALL), 0), (0, 1, 0)),) * self.cab:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no, dist=1e-5)
        bm.to_mesh(ob.data); bm.free()

        def paint(c, n):
            yy = c.y - max(-HL + .6, min(HL - .6, c.y))
            inside = n.dot(Vector((c.x, yy * 2, c.z - 2.4))) < 0
            if inside and self.cab and c.y > L.y(L.CAB_WALL) and c.z < ZC: return 'AB_CabGreen'
            if inside:
                return 'AB_Wall' if c.z < ZC else 'AB_Ceiling'
            if n.z < -.9: return 'AB_Under'
            if n.y < -.6 or (n.y > .6 and not self.cab): return END
            if c.z > ZC + .02 and not (self.cab and n.y > .3 and n.z < .4): return ROOF
            return GREEN if c.z < L.WAIST else CREAM
        assign_materials(ob, paint); smooth_by_angle(ob, 32)
        return ob

    # ------------------------------------------------------------ sides
    def leaf(self, s, a, b, louvres):
        """A shut leaf in the body's colours with louvred panels, standing a little back in its frame."""
        e, P = self.ext, plane_x(0)
        m = (a + b) / 2; z0, z1 = ZF + .01, ZC - .07
        x0, x1 = sorted((s * (HW - .03), s * (HW - .008)))
        e.rbox(GREEN, (x0, x1), (a + .015, b - .015), (z0, L.WAIST), r=.006, seg=1)
        e.rbox(CREAM, (x0, x1), (a + .015, b - .015), (L.WAIST, z1), r=.006, seg=1)
        e.rbox('AB_SteelDark', sorted((s * (HW - .012), s * (HW + .02))), (b - .16, b - .13), (1.95, 2.13), r=.006, seg=1)
        for zc, h, colour in louvres:
            e.frame(colour, rrect(b - a - .22, h + .08, .03, 3, m, zc), rrect(b - a - .3, h, .015, 3, m, zc), P, s * (HW - .01), s * (HW + .006))
            n = int(h / .055)
            for k in range(n):
                z = zc - h / 2 + (k + .15) * h / n
                q = [(HW - .010, z), (HW + .004, z), (HW - .002, z + .036), (HW - .010, z + .036)]
                e.prism(colour, [(s * x, zz) for x, zz in (q if s > 0 else q[::-1])], lambda u, v, d=0.0: Vector((u, d, v)), a + .16, b - .16)

    def side(self, s):
        e, g, P = self.ext, self.glass, plane_x(0)
        out = lambda a, b: sorted((s * (HW + a), s * (HW + b)))
        # doorways
        for d in self.doors:
            a, b = d - L.DOOR / 2, d + L.DOOR / 2
            z1 = ZC - .06
            self.cut.prism('AB_Black', rrect(b - a, z1 - ZF, .03, 3, d, (z1 + ZF) / 2), P, s * (HW - T - .1), s * (HW + .1))
            e.rbox('AB_Stainless', out(-T, .02), (a, b), (ZF - .035, ZF + .006), r=.004, seg=1)
            for yy in (a, b): e.rbox('AB_SteelDark', out(-T, .006), (yy - .018, yy + .018), (ZF, z1), r=.004, seg=1)
            e.rbox('AB_SteelDark', out(-T, .012), (a - .03, b + .03), (z1 - .02, z1 + .03), r=.004, seg=1)
            if d in self.shut:
                self.leaf(s, a, b, [(2.55, .84, CREAM), (1.62, .5, GREEN)])
            else:
                # the leaf stands open in its pocket: its edge and handle show
                e.rbox('AB_Stainless', sorted((s * (HW - .034), s * (HW - .012))), (b - .13, b - .02), (ZF + .01, z1 - .02), r=.004, seg=1)
                e.rbox('AB_SteelDark', sorted((s * (HW - .012), s * (HW + .006))), (b - .11, b - .08), (2.05, 2.3), r=.004, seg=1)
                for yy in (a - .10, b + .10):
                    e.tube('AB_Steel', [(s * HW, yy, 1.62), (s * (HW + .045), yy, 1.67), (s * (HW + .045), yy, 2.33), (s * HW, yy, 2.38)], .012, seg=6)
        # windows: the upper sash is a tinted shutter, the lower half stands open behind bars
        w, h, zm = L.WINDOW
        for yc in self.windows:
            r = rrect(w, h, .05, 3, yc, zm)
            self.cut.prism('AB_Black', r, P, s * (HW - T - .1), s * (HW + .1))
            e.frame('AB_SashBlue', rrect(w + .075, h + .075, .07, 3, yc, zm), r, P, s * (HW - .004), s * (HW + .012))
            e.frame('AB_SashBlue', r, rrect(w - .07, h - .07, .03, 3, yc, zm), P, s * (HW - T), s * (HW - .016), back=False)
            e.box('AB_SashBlue', sorted((s * (HW - .034), s * (HW - .008))), (yc - w / 2 + .02, yc + w / 2 - .02), (zm - .022, zm + .022))
            x = s * (HW - .024)
            q = [(x, yc - w / 2 + .03, zm + .02), (x, yc + w / 2 - .03, zm + .02), (x, yc + w / 2 - .03, zm + h / 2 - .03), (x, yc - w / 2 + .03, zm + h / 2 - .03)]
            g.face('AB_GlassTint', q)
            for k in range(1, 5):
                z = zm - h / 2 + .03 + k * (h / 2 - .05) / 5
                e.cyl('AB_Steel', (s * (HW - .012), yc - w / 2 + .02, z), (s * (HW - .012), yc + w / 2 - .02, z), .007, seg=6, caps=False)
            e.cyl('AB_Steel', (s * (HW - .012), yc, zm - h / 2 + .02), (s * (HW - .012), yc, zm), .007, seg=6, caps=False)
            e.rbox(CREAM, out(0, .028), (yc - w / 2 - .06, yc + w / 2 + .06), (zm + h / 2 + .055, zm + h / 2 + .075), r=.004, seg=1)
        # gutter, waist bead, sole bar rivets
        front = HL - (.24 if self.cab else .02)
        e.rbox(CREAM, out(-.002, .03), (-HL + .02, front), (ZC - .012, ZC + .02), r=.006, seg=1)
        ya = -HL + .02
        stops = [(d - L.DOOR / 2 - .03, d + L.DOOR / 2 + .03) for d in self.doors]
        for a, b in stops + [(front, front)]:
            ws = sorted(y for y in self.windows if ya < y < a)
            edge = ya
            for y in ws:
                e.box(GREEN, out(-.001, .004), (edge, y - w / 2 - .04), (L.WAIST - .012, L.WAIST + .006)); edge = y + w / 2 + .04
            if a - edge > .02: e.box(GREEN, out(-.001, .004), (edge, a), (L.WAIST - .012, L.WAIST + .006))
            ya = b
        sl.bolt_row(e, s, HW, -HL + .3, front - .3, 1.05, step=.42, m=GREEN)
        e.rbox('AB_SteelDark', out(-.05, .004), (-HL + .02, front), (.955, 1.0), r=.004, seg=1)
        sl.weather_side(self.weather, s, HW, -HL + .05, front - .1, L.SOLE, ZC - .03, seed=len(self.number) + ord(self.key[-1]), n=12, band=.5)
        self.letters(s)

    def letters(self, s):
        e, x = self.ext, s * (HW + .0032)
        text = lambda body, size, m, y, z, deva=False: side_text(e, body, size, m, x, y, z, s, deva=deva)
        text(self.number, .12, 'AB_LetterGreen', -HL + .42, 3.06)
        for d in self.open: text('II', .13, 'AB_LetterGreen', d + s * .0 - .78, 3.03)
        if self.cab:
            text('SR', .17, 'AB_LetterGreen', HL - 2.98, 3.07)
            text(self.number, .13, 'AB_LetterWhite', HL - 2.98, 1.42)
        if self.key == 'tl':
            # ladies' section at the plain end, first class at the other: hatching beside and above the windows, and the words
            self.hatch(s, 2.0, 2.4, 'AB_HatchGreen'); self.hatch(s, 19.70, 1.95, 'AB_HatchRed')
            for r in (3.12, 5.18):
                text('LADIES', .085, 'AB_LetterGreen', L.y(r), 2.12)
                text('\u092e\u093f\u0939\u0932\u093e', .10, 'AB_LetterGreen', L.y(r), 2.28, True)      # drawn order: the letters are not reshaped
                text('\u0bae\u0b95\u0bb3\u0bbf\u0bb0\u0bcd', .085, 'AB_LetterGreen', L.y(r), 2.43, True)
            text('FIRST CLASS', .085, 'AB_LetterRed', L.y(18.93), 2.12)
            text('I', .15, 'AB_LetterRed', L.y(18.93), 2.42)

    def hatch(self, s, r, length, colour):
        z0, z1 = 2.985, 3.15
        y, a, b = L.y(r), -length / 2 + .05, length / 2 - .05
        x = s * (HW + .0026)
        n = int(length / .16)
        for k in range(n):
            u = y + a + k * (b - a - .16) / max(1, n - 1)
            q = [(x, u, z0), (x, u + .07, z0), (x, u + .16, z1), (x, u + .09, z1)]
            self.dec.face(colour, q if s > 0 else q[::-1])

    # ------------------------------------------------------------ cab front
    def front(self):
        e, P = self.ext, on_front
        w, h, zm = SCREEN
        r = rrect(w, h, .09, 5, 0, zm)
        self.cut.prism('AB_Black', r, plane_y(0), HL - .6, HL + .3)
        self.glass.face('AB_GlassCab', [(x, fy(z) - .022, z) for x, z in r])
        e.frame('AB_Rubber', rrect(w + .05, h + .05, .11, 5, 0, zm), r, P, -.03, .016)
        e.frame(CREAM, rrect(w + .36, h + .30, .20, 5, 0, zm), rrect(w + .27, h + .21, .16, 5, 0, zm), P, -.004, .030)
        e.frame(CREAM, rrect(w + .27, h + .21, .16, 5, 0, zm), rrect(w + .05, h + .05, .11, 5, 0, zm), P, -.004, .012)
        # cream comes down over the green in a bell to the middle
        def low(x): return L.WAIST - .84 * (.5 + .5 * math.cos(math.pi * min(1, abs(x) / 1.56))) ** 1.25
        xs = [-1.56 + 3.12 * i / 36 for i in range(37)]
        for a, b in zip(xs, xs[1:]):
            for f0, f1 in ((lambda x: low(x), lambda x: max(1.25, low(x))), (lambda x: max(1.25, low(x)), lambda x: L.WAIST + .001)):
                q = [(b, f0(b)), (a, f0(a)), (a, f1(a)), (b, f1(b))]
                if max(z for _, z in q[2:]) - min(z for _, z in q[:2]) > .002: self.dec.face(CREAM, [(x, fy(z) + .003, z) for x, z in q])
        # number plate, letters
        yp = fy(1.99)
        e.rbox('AB_PlateCream', (-.47, .47), (yp - .01, yp + .012), (1.83, 2.13), r=.01, seg=1)
        e.frame('AB_LetterRed', rrect(.90, .26, .01, 2, 0, 1.98), rrect(.88, .24, .01, 2, 0, 1.98), plane_y(yp), .012, .0135)
        front_text(e, self.number, .19, 'AB_LetterRed', 0, yp + .014, 1.98)
        front_text(e, 'YZZS', .13, 'AB_LetterWhite', 1.22, fy(1.45) + .003, 1.45)
        front_text(e, 'SR', .11, 'AB_LetterWhite', -1.22, fy(1.45) + .003, 1.45)
        # destination display behind the head of the glass
        yd = fy(3.06) - .09
        e.rbox('AB_Black', (-.66, .66), (yd - .07, yd), (2.97, 3.165), r=.01, seg=1)
        front_text(e, 'CHENNAI BEACH', .135, 'AB_LEDRed', 0, yd + .003, 3.065)
        # twin headlamp in an oval housing at the edge of the roof
        yh = HL - .27
        oval = rrect(.50, .27, .134, 7, 0, 3.66)
        e.prism('AB_PaintGrey', oval, plane_y(0), yh - .55, yh)
        e.frame('AB_SteelDark', rrect(.53, .30, .149, 7, 0, 3.66), rrect(.45, .22, .109, 7, 0, 3.66), plane_y(yh), -.02, .014)
        e.prism('AB_BlackGloss', rrect(.45, .22, .109, 7, 0, 3.66), plane_y(0), yh - .01, yh + .002)
        for x in (-.105, .105):
            e.lathe('AB_Steel', (x, yh + .002, 3.66), (0, 1, 0), [(0, .098), (.012, .098), (.012, .086), (0, .080)], seg=18)
            e.cyl('AB_Headlamp', (x, yh + .002, 3.66), (x, yh + .006, 3.66), .080, seg=18)
        # flasher lamp at the roof's edge
        yf = fy(3.5) + .02
        e.rbox('AB_Black', (.94, 1.20), (yf - .22, yf + .05), (3.42, 3.62), r=.015)
        e.lathe('AB_Black', (1.07, yf + .05, 3.52), (0, 1, 0), [(0, .085), (.05, .09), (.05, .08), (0, .07)], seg=16)
        e.cyl('AB_BlackGloss', (1.07, yf + .045, 3.52), (1.07, yf + .055, 3.52), .068, seg=16)
        # round lamp where the cream comes to a point: the tail lamp (its use is assumed)
        yt = fy(1.50)
        e.lathe('AB_PaintGrey', (0, yt, 1.50), (0, 1, 0), [(0, .155), (.05, .150), (.055, .125), (.02, .115), (0, .115)], seg=24)
        e.cyl('AB_BlackGloss', (0, yt, 1.50), (0, yt + .018, 1.50), .118, seg=24)
        e.cyl('AB_LensRed', (0, yt + .018, 1.50), (0, yt + .024, 1.50), .062, seg=16)
        for k in range(4):
            a = math.radians(45 + 90 * k)
            e.cyl('AB_SteelDark', (.137 * math.cos(a), yt + .05, 1.5 + .137 * math.sin(a)), (.137 * math.cos(a), yt + .06, 1.5 + .137 * math.sin(a)), .010, seg=6)
        # wiper hung from the head of the glass, handles, last-vehicle board hook, corner steps
        y1, y2 = fy(3.2) + .03, fy(2.5) + .022
        e.cyl('AB_Black', (-.92, fy(3.24) - .02, 3.24), (-.92, fy(3.24) + .045, 3.24), .028, seg=10)
        e.tube('AB_Black', [(-.92, y1 + .01, 3.24), (-.70, y2 + .012, 2.62)], .010, seg=6)
        e.tube('AB_Black', [(-.74, fy(2.95) + .022, 2.95), (-.64, fy(2.38) + .022, 2.38)], .009, seg=5)
        for s in (1, -1):
            y0 = fy(2.2)
            e.tube('AB_Steel', [(s * .72, y0, 2.215), (s * .72, y0 + .055, 2.215), (s * 1.12, y0 + .055, 2.215), (s * 1.12, y0, 2.215)], .011, seg=6)
            e.tube('AB_Steel', [(s * 1.42, fy(1.3), 1.25), (s * 1.42, fy(1.3) + .06, 1.27), (s * 1.42, fy(1.8) + .06, 1.78), (s * 1.42, fy(1.8), 1.80)], .011, seg=6)
            e.rbox('AB_SteelDark', (s * .52 - .11, s * .52 + .11), (HL - .04, HL + .07), (1.13, 1.33), r=.02)
            e.tube('AB_Black', [(s * .52, HL + .05, 1.15), (s * .54, HL + .16, .98), (s * .58, HL + .06, .84)], .024, seg=7)
        e.rbox('AB_SteelDark', (.88, .92), (fy(1.6), fy(1.6) + .03), (1.62, 1.68), r=.004, seg=1)
        # headstock, side buffers with white faces, coupler, hoses, rail guard over the full width
        e.rbox('AB_PaintBlack', (-1.52, 1.52), (HL - .30, HL + .02), (.84, 1.02), r=.02)
        sl.cbc(e, HL, 1, L.PITCH / 2, z=1.03)
        sl.side_buffers(e, HL, 1, L.PITCH / 2, z=1.09, x=.978)
        for s in (1, -1): e.lathe('AB_White', (s * .978, L.PITCH / 2 - .001, 1.09), (0, 1, 0), [(0, .222), (.003, .222), (.006, .15), (.007, 0)], seg=24, closed=False)
        sl.hoses(e, HL, 1, xs=((.36, 'AB_Black'), (-.36, 'AB_Black')), z=.90)
        yg = HL + .12
        for z in (.26, .50, .74): e.rbox('AB_PaintBlack', (-1.45, 1.45), (yg - .03, yg + .03), (z - .025, z + .025), r=.006, seg=1)
        for k in range(19):
            x = -1.42 + k * 2.84 / 18
            e.box('AB_PaintBlack', (x - .012, x + .012), (yg - .012, yg + .012), (.26, .74))
        for s in (1, -1):
            for x in (.5, 1.4): e.tube('AB_PaintBlack', [(s * x, yg, .74), (s * x, HL - .15, .86)], .025, seg=6)
            e.tube('AB_PaintBlack', [(s * 1.42, yg, .28), (s * 1.42, HL - .5, .80)], .022, seg=6)

    def cab_sides(self, s):
        """The driver's door with its drop window, handrails and steps."""
        e, P = self.ext, plane_x(0)
        a, b = HL - 1.70, HL - 1.08
        m = (a + b) / 2; z1 = ZC - .10
        out = lambda p, q: sorted((s * (HW + p), s * (HW + q)))
        wr = rrect(.44, .66, .05, 3, m, 2.62)
        self.cut.prism('AB_Black', wr, P, s * (HW - T - .1), s * (HW + .1))
        self.glass.face('AB_GlassCab', [(s * (HW - .02), y, z) for y, z in wr])
        e.frame('AB_SashBlue', rrect(.50, .72, .07, 3, m, 2.62), wr, P, s * (HW - .02), s * (HW + .010))
        for z0, z2, colour in ((ZF, L.WAIST, GREEN), (L.WAIST, z1, CREAM)):
            for yy in (a, b): e.box(colour, out(-.002, .009), (yy - .014, yy + .014), (z0, z2))
        e.box(CREAM, out(-.002, .009), (a, b), (z1 - .014, z1 + .014))
        e.box('AB_Rubber', out(-.002, .003), (a + .014, a + .022), (ZF, z1)); e.box('AB_Rubber', out(-.002, .003), (b - .022, b - .014), (ZF, z1))
        e.rbox('AB_Steel', out(0, .035), (a + .05, a + .17), (2.06, 2.09), r=.006, seg=1)
        for f in (.2, .5, .85): e.rbox(GREEN if f < .4 else CREAM, out(0, .018), (b - .03, b + .03), (ZF + f * 1.9, ZF + f * 1.9 + .12), r=.005, seg=1)
        for yy in (a - .10, b + .10):
            e.tube('AB_Steel', [(s * HW, yy, 1.30), (s * (HW + .055), yy, 1.35), (s * (HW + .055), yy, 2.75), (s * HW, yy, 2.80)], .013, seg=7)
        for z in (.52, .78): e.rbox('AB_SteelDark', out(-.24, -.02), (m - .20, m + .20), (z, z + .025), r=.004, seg=1)
        for yy in (m - .2, m + .2): e.box('AB_SteelDark', out(-.06, -.04), (yy - .015, yy + .015), (.52, .98))

    # ------------------------------------------------------------ inside
    def handrail(self, s, y0):
        """The bent tube over a bench or partition: high by the side wall, down to the aisle."""
        z = lambda q: ZF + q
        xa = s * (L.INNER - L.BENCH - .02)
        self.inn.tube('AB_Stainless', [(s * (L.INNER - .10), y0, z(.96)), (s * (L.INNER - .10), y0, z(1.36)), (s * (L.INNER - .17), y0, z(1.44)),
                                       (s * (L.INNER - .30), y0, z(1.44)), (xa + s * .16, y0, z(1.16)), (xa + s * .03, y0, z(1.05)), (xa, y0, z(.94)), (xa, y0, z(0))], .016, seg=7)
        self.inn.tube('AB_Stainless', [(s * (L.INNER - .72), y0, z(.94)), (s * (L.INNER - .72), y0, z(1.29))], .011, seg=6)

    def bench(self, s, r, f, n):
        i, y0 = self.inn, L.y(r)
        x0, x1 = s * (L.INNER - .015), s * (L.INNER - .06 - n * L.SEAT_W)
        for k in range(n):
            a, b = L.INNER - .05 - k * L.SEAT_W, L.INNER - .05 - (k + 1) * L.SEAT_W
            i.rbox('AB_Seat', sorted((s * (a - .006), s * (b + .006))), sorted((y0 + f * .05, y0 + f * .48)), (ZF + .385, ZF + .435), r=.018)
            i.rbox('AB_Seat', sorted((s * (a - .006), s * (b + .006))), sorted((y0 + f * .012, y0 + f * .045)), (ZF + .47, ZF + .83), r=.012)
        i.box('AB_SteelDark', sorted((x0, x1)), sorted((y0 + f * .06, y0 + f * .46)), (ZF + .36, ZF + .386))
        i.box('AB_Stainless', sorted((x0, x1)), sorted((y0 + f * .004, y0 + f * .014)), (ZF + .30, ZF + .95))
        i.rbox('AB_Stainless', sorted((x0, x1)), sorted((y0 + f * .004, y0 + f * .04)), (ZF + .84, ZF + .95), r=.008, seg=1)
        for d in (.10, .42): i.rbox('AB_SteelDark', sorted((x1, x1 + s * .035)), sorted((y0 + f * d, y0 + f * (d + .035))), (ZF, ZF + .37), r=.004, seg=1)
        i.box('AB_SteelDark', sorted((x1, x1 + s * .03)), sorted((y0 + f * .05, y0 + f * .47)), (ZF + .33, ZF + .362))

    def interior(self):
        i, inner = self.inn, L.INNER
        i.box('AB_Floor', (-inner, inner), (-HL + T, HL - (.2 if self.cab else T)), (ZF - .05, ZF))
        rows = L.benches(self.kind)
        for s in (1, -1):
            for r, f, n in rows: self.bench(s, r, f, n)
            for r in sorted({round(r + (.02 if f < 0 else -.02) if any(abs(r - q) < .05 and q != r for q, _, _ in rows) else r, 3) for r, f, n in rows if n == 3}):
                if .2 < r < L.LENGTH - .2: self.handrail(s, L.y(r))
            # stainless partitions beside the doorways, poles inside them, racks over the windows
            edges = [-HL + T] + [v for d in self.doors for v in (d - L.DOOR / 2, d + L.DOOR / 2)] + [self.end]
            for a, b in zip(edges[0::2], edges[1::2]):
                for yy, far in ((a + .045, a == edges[0]), (b - .045, b == edges[-1])):
                    if far: continue
                    i.rbox('AB_Stainless', sorted((s * (inner - .02), s * (inner - L.BENCH + .02))), (yy - .006, yy + .006), (ZF + .20, ZF + .97), r=.004, seg=1)
                ints.grab_rack(i, s, inner, a + .15, b - .15, ZF + 1.83)
            for d in self.open:
                i.cyl('AB_Stainless', (s * (inner - .10), d, ZF), (s * (inner - .10), d, ZC + .10), .019, seg=10)
            for d in self.doors:
                for e_ in (-1, 1):
                    yy = d + e_ * (L.DOOR / 2 + .05)
                    i.cyl('AB_Stainless', (s * (inner - L.BENCH - .02), yy, ZF + .9), (s * (inner - L.BENCH - .02), yy, TOP), .019, seg=10)
                if d in self.shut: i.rbox('AB_WallGrey', sorted((s * (HW - T), s * (HW - .032))), (d - L.DOOR / 2, d + L.DOOR / 2), (ZF, ZC - .06), r=.004, seg=1)
        # three rails with hand loops, two rows of fans, lamps
        y0, y1 = -HL + .35, self.end - .3
        for x in (-.52, 0, .52):
            z = TOP - .24
            i.tube('AB_Stainless', [(x, y0, z), (x, y1, z)], .015, seg=7)
            y = y0 + .3
            k = 0
            while y < y1:
                if k % 4 == 0: i.cyl('AB_Stainless', (x, y, z), (x, y, TOP + .03), .008, seg=5, caps=False)
                yy = y + (.12 if x == 0 else 0)
                m = 'AB_Black' if (k + int(x * 10)) % 3 else 'AB_WallGrey'
                i.cyl(m, (x, yy, z + .01), (x, yy, z - .10), .012, seg=5, caps=False)
                loop = [(x, yy + .062 * math.sin(q) * (1 if math.cos(q) > -.5 else 1.05), z - .165 + .065 * math.cos(q)) for q in [math.tau * j / 9 for j in range(9)]]
                i.tube(m, loop + loop[:2], .008, seg=4, caps=False)
                y += .46; k += 1
        n = 9 if self.kind == 'tc' else 7
        for k in range(n):
            for x in (-.98, .98): coach.fan(i, x, y0 + .7 + (y1 - y0 - 1.4) * k / (n - 1), TOP - .06)
        for k in range(8):
            yc = y0 + .9 + (y1 - y0 - 1.8) * k / 7
            for x in (-.27, .27):
                i.rbox('AB_WallGrey', (x - .06, x + .06), (yc - .62, yc + .62), (TOP - .012, TOP + .02), r=.006, seg=1)
                i.box('AB_Lamp', (x - .042, x + .042), (yc - .58, yc + .58), (TOP - .018, TOP - .012))
        # end walls: brown above, light below, an emergency chain by the first doorway
        walls = [(-HL + T + .004, 1)] + ([] if self.cab else [(HL - T - .004, -1)])
        for yy, f in walls:
            i.box('AB_Seat', (-inner + .02, inner - .02), sorted((yy, yy + f * .012)), (ZF + 1.05, ZF + 1.75))
            i.box('AB_Stainless', (-inner + .02, inner - .02), sorted((yy, yy + f * .016)), (ZF + 1.03, ZF + 1.05))
        for s in (1, -1):
            i.rbox('AB_Red', sorted((s * (inner - .05), s * inner)), (self.doors[0] + .75, self.doors[0] + .93), (ZF + 1.74, ZF + 1.80), r=.008, seg=1)
        if self.cab:
            for yy, m in ((L.y(L.CAB_WALL), 'AB_CabGreen'), (self.end, 'AB_WallGrey')):
                i.prism(m, [(-inner, ZF), (inner, ZF)] + [(q / 10, roof_z(q / 10) - T - .012) for q in range(17, -18, -1)], plane_y(0), yy - .02, yy + .02)
            yy = self.end - .022
            i.frame('AB_SteelDark', rrect(.78, 1.86, .03, 3, 0, ZF + .97), rrect(.70, 1.80, .02, 3, 0, ZF + .96), plane_y(yy), -.012, 0)
            i.rbox('AB_Steel', (.26, .30), (yy - .035, yy), (ZF + .95, ZF + 1.07), r=.006, seg=1)
            ints.plate_y(i, '25 kV  DANGER', 0, yy - .004, ZF + 1.5, -1, size=.06, m='AB_Red', tm='AB_White')
            # (The generators give every bevelled edge the first paint of the mesh; the cab's edges have their own.)
            ablib.bmesh = SimpleNamespace(ops=SimpleNamespace(bevel=lambda *a, **k: bmesh.ops.bevel(*a, material=-1, **k)))
            self.cab_at_rest(i)
            ablib.bmesh = bmesh
        for v in i.bm.verts:           # keep everything under the roof
            v.co.z = min(v.co.z, roof_z(v.co.x) - T - .004)

    def cab_at_rest(self, i):
        """The desk and seats as every cab shows them that the player is not in; the working ones, in the same places,
        are tools/blender/build_cab_desk_chn_emu.py (game/cab/chn_emu.gd takes these away for them)."""
        G, B, D, S = 'AB_CabGreen', 'AB_Black', 'AB_SteelDark', 'AB_Steel'
        i.rbox(G, (-1.275, 1.765), (9.70, 10.24), (1.97, 2.03), r=.028, seg=3)
        i.rbox(G, (-.30, 1.74), (9.80, 10.12), (ZF, 1.968), r=.006, seg=1)
        i.prism_yz(G, [(9.985, 2.03), (10.24, 2.03), (10.24, 2.325), (10.116, 2.325)], -.79, .60)
        lean = lambda v: 10.05 + v * math.tan(math.radians(24)) - .003
        def dial(x, v, r):
            out = lambda d: (x, lean(v) - .914 * d, 2.1775 + v + .407 * d)
            i.cyl(B, out(-.01), out(.018), r * 1.3, seg=20); i.cyl('AB_BlackGloss', out(.018), out(.019), r, seg=20)
        for x in (-.672, -.462): dial(x, .02, .065)
        def plate(m, x0, x1, v0, v1, d=.006):
            q = [(lean(v) - d, 2.1775 + v) for v in (v0, v1)]
            i.prism_yz(m, [q[0], (lean(v0) + .02, 2.1775 + v0), (lean(v1) + .02, 2.1775 + v1), q[1]], x0, x1)
        for x in (-.22, -.105, .01): plate(B, x - .05, x + .05, .035, .127, .02); plate('AB_White', x - .040, x + .040, .043, .119, .022)
        plate('AB_WallGrey', -.281, .071, -.11, .002)
        for j in range(2):
            for k in range(5): plate(D, -.264 + .068 * k, -.224 + .068 * k, -.036 - .055 * j, -.018 - .055 * j, .012)
        plate('AB_HatchGreen', .22, .58, -.12, .12)
        for j in range(2):
            for k in range(5): plate(B, .252 + .068 * k, .270 + .068 * k, .045 - .11 * j, .075 - .11 * j, .03)
        i.rbox('AB_WallGrey', (-.74, -.35), (9.78, 9.93), (2.028, 2.038), r=.003, seg=1)
        for j in range(2):
            for k in range(7): i.box(B, (-.714 + .054 * k, -.700 + .054 * k), (9.815 + .068 * j, 9.830 + .068 * j), (2.036, 2.088))
        for x, m in ((-.245, B), (-.13, 'AB_Yellow'), (-.02, 'AB_Red')): i.cyl(m, (x, 9.85, 2.03), (x, 9.85, 2.065), .018, seg=10)
        # brake controller in its cabinet, master controller on its box
        i.rbox(G, (-1.762, -1.27), (9.62, 10.02), (ZF, 2.19), r=.02); i.rbox('AB_EquipGrey', (-1.763, -1.265), (9.618, 10.03), (2.19, 2.215), r=.008, seg=1)
        i.cyl(S, (-1.505, 9.815, 2.215), (-1.505, 9.815, 2.31), .030, seg=14); i.tube(S, [(-1.505, 9.815, 2.30), (-1.62, 9.93, 2.30)], .012, seg=8)
        i.rbox('AB_EquipGrey', (-1.147, -.943), (9.745, 10.015), (2.03, 2.104), r=.014); i.rbox(G, (-1.145, -.945), (9.80, 10.06), (ZF, 1.975), r=.01, seg=1)
        i.cyl(S, (-1.015, 9.942, 2.10), (-1.015, 9.942, 2.16), .022, seg=12); i.tube(S, [(-1.015, 9.942, 2.155), (-1.02, 9.805, 2.235)], .012, seg=8)
        i.lathe('AB_PlateCream', (-1.02, 9.80, 2.23), (0, 0, 1), [(0, .013), (.03, .014), (.055, .030), (.075, .024), (.085, 0)], seg=16)
        # speed recorder on the left pillar, the guard's panel and gauges at the right
        c, s = math.cos(math.radians(50)), math.sin(math.radians(50))
        m = Matrix.Translation((-1.585, 9.925, 2.795)) @ Matrix(((c, -s, 0, 0), (s, c, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))
        i.rbox('AB_EquipGrey', (-.098, .098), (0, .070), (-.135, .135), r=.010, seg=1, mtx=m)
        at = lambda u, d, z: tuple(m @ Vector((u, d, z)))
        i.cyl(B, at(0, .002, .038), at(0, -.008, .038), .068, seg=24); i.cyl('AB_White', at(0, -.008, .038), at(0, -.009, .038), .061, seg=24)
        i.rbox(G, (1.755, 1.768), (9.54, 9.74), (2.535, 2.865), r=.004, seg=1)
        for j in range(4):
            for k in range(3): i.box('AB_Red' if k < 2 else B, (1.735, 1.757), (9.572 + .06 * k, 9.588 + .06 * k), (2.59 + .076 * j, 2.62 + .076 * j))
        for z in (2.432, 2.237): i.cyl(B, (1.768, 9.64, z), (1.748, 9.64, z), .055, seg=18)
        i.rbox('AB_Red', (.98, 1.06), (9.83, 9.97), (2.03, 2.10), r=.012, seg=1)
        i.cyl('AB_Red', (1.46, 9.90, 2.03), (1.46, 9.90, 2.10), .040, seg=14); i.tube('AB_Red', [(1.46, 9.90, 2.09), (1.335, 9.858, 2.096)], .012, seg=7)
        # cupboards at the back, two plain seats, two lamps
        yb = L.y(L.CAB_WALL) + .035
        for q in (-1, 1):
            i.rbox(G, (q * 1.13 - .56, q * 1.13 + .56), (yb, yb + .075), (ZF + .02, 3.10), r=.006, seg=1)
            for u in (-.275, .275):
                for z0, z1 in ((1.27, 2.53), (2.55, 3.05)): i.rbox(G, (q * 1.13 + u - .262, q * 1.13 + u + .262), (yb + .07, yb + .084), (z0, z1), r=.004, seg=1)
            x = q * .92
            i.tube(G, [(x + .02, 8.89, ZF), (x + .02, 8.89, 1.50), (x, 9.05, 1.66), (x, 9.05, 1.83)], .030, seg=10)
            i.rbox('AB_CabBlue', (x - .215, x + .215), (8.85, 9.25), (1.835, 1.915), r=.025); i.rbox('AB_CabBlue', (x - .205, x + .205), (8.79, 8.855), (1.93, 2.29), r=.025)
            i.lathe('AB_Lamp', (q * .80, 9.45, 3.50), (0, 0, -1), [(0, .095), (.03, .088), (.06, .03), (.065, 0)], seg=20)

    # ------------------------------------------------------------ roof and below the floor
    def vent(self, x, yc, length=.95):
        """A long low roof ventilator lying on the roof's slope."""
        z = roof_z(x); d = .12
        tilt = math.atan2(roof_z(x - d) - roof_z(x + d), 2 * d)
        m = Matrix.Translation((x, yc, z)) @ Matrix.Rotation(tilt, 4, 'Y')
        self.ext.rbox(ROOF, (-.13, .13), (-length / 2, length / 2), (-.03, .065), r=.022, seg=2, mtx=m)
        self.ext.box('AB_Black', (-.135, .135), (-length / 2 + .06, length / 2 - .06), (.0, .022), mtx=m)

    def roof(self):
        e = self.ext
        yp = HL - 7.9 if self.cab else None
        y = -HL + 1.1; free = (yp - 1.6) if self.cab else HL - .6
        while y < HL - 1.6:
            for s in (1, -1): self.vent(s * 1.10, y)
            y += 1.53
        for yy in [-HL + 2.3 + 3.06 * k for k in range(7)]:
            if yy < free: e.rbox(ROOF, (-.30, .30), (yy - .24, yy + .24), (L.HEIGHT - .02, L.HEIGHT + .075), r=.03)
        for q in range(1, 7):       # welded seams, on the facets of the sheet
            e.tube(ROOF, [(x, -HL + q * L.LENGTH / 7, roof_z(x)) for x in [HW * math.sin(math.radians(10 * k)) for k in range(-8, 9)]], .010, seg=5)
        if not self.cab: return
        top = L.HEIGHT
        e.rbox('AB_RoofDark', (-.85, .85), (HL - 7.4, HL - 2.0), (top - .015, top + .012), r=.004, seg=1)   # insulating mat
        # roof gear from the front: surge arrester, circuit breaker on its insulators, bus bar, isolator
        sl.insulator(e, (.45, HL - 2.35, top), .42, r=.065, sheds=6, m='AB_PaintMaroon')
        e.cyl('AB_Steel', (.45, HL - 2.35, top + .42), (.45, HL - 2.35, top + .46), .08, seg=12)
        for yy in (HL - 2.75, HL - 3.55): sl.insulator(e, (-.05, yy, top), .30, r=.07, sheds=4, m='AB_PaintMaroon')
        e.cyl('AB_PaintMaroon', (-.05, HL - 3.62, top + .40), (-.05, HL - 2.95, top + .40), .11, seg=16)
        for k in range(6): e.cyl('AB_PaintMaroon', (-.05, HL - 3.55 + k * .10, top + .40), (-.05, HL - 3.525 + k * .10, top + .40), .155, seg=16)
        e.rbox('AB_Steel', (-.20, .10), (HL - 2.95, HL - 2.68), (top + .29, top + .51), r=.02)
        e.rbox('AB_PaintGrey', (-.45, .30), (HL - 3.9, HL - 3.62), (top, top + .24), r=.03)
        for k in range(5):
            yy = HL - 4.35 - k * .50
            for x in (-.32, .32): sl.insulator(e, (x, yy, top), .30, r=.06, sheds=4, m='AB_PaintMaroon')
        for x in (-.32, .32): e.tube('AB_Steel', [(x, HL - 4.2, top + .32), (x, HL - 6.7, top + .32), (x * .9, HL - 7.25, top + .26)], .014, seg=6)
        e.tube('AB_Steel', [(-.32, HL - 4.2, top + .32), (-.05, HL - 3.62, top + .40)], .014, seg=6)
        e.tube('AB_Steel', [(-.05, HL - 2.68, top + .42), (.45, HL - 2.35, top + .46)], .012, seg=6)
        sl.pantograph(self.name + '_Panto', self.c, self.root, yp, 1, top + .02)

    def under(self):
        e = self.ext
        ends = ((-1, -HL),) if self.cab else ((-1, -HL), (1, HL))
        for f, y in ends:
            e.rbox('AB_Under', (-1.46, 1.46), sorted((y - f * .22, y + f * .02)), (.82, 1.0), r=.02)
            sl.cbc(e, y, f, f * L.PITCH / 2, z=1.03)
            for s in (1, -1):
                # inter-coach cables and air hoses, corner ladder and grab irons on the end wall
                e.rbox('AB_SteelDark', (s * .78 - .10, s * .78 + .10), sorted((y, y + f * .08)), (1.08, 1.34), r=.02)
                e.tube('AB_Black', [(s * .78, y + f * .06, 1.12), (s * .76, y + f * .24, .90), (s * .72, y + f * .43, .86)], .034, seg=8)
                e.tube('AB_Black', [(s * .42, y, .90), (s * .42, y + f * .22, .80), (s * .38, y + f * .43, .74)], .022, seg=7)
                for q in range(6 if s > 0 else 0): e.tube('AB_SteelDark', [(s * 1.18, y, 1.30 + q * .36), (s * 1.18, y + f * .06, 1.30 + q * .36), (s * 1.50, y + f * .06, 1.30 + q * .36), (s * 1.50, y, 1.30 + q * .36)], .011, seg=5)
            e.rbox(END, (-.62, .62), sorted((y, y + f * .012)), (1.35, 3.0), r=.006, seg=1)
        for s in (1, -1): e.rbox('AB_Under', sorted((s * 1.36, s * 1.50)), (-HL + .1, HL - .3), (.86, 1.0), r=.01, seg=1)
        for y in [-HL + 1.2 + k * 1.31 for k in range(15)]: e.box('AB_Under', (-1.40, 1.40), (y - .04, y + .04), (.90, 1.0))
        def case(x0, x1, a, b, z0, m='AB_Under', lid=True, ribs=0):
            e.rbox(m, sorted((x0, x1)), (a, b), (z0, .93), r=.03)
            o = max(x0, x1, key=abs); s = 1 if o > 0 else -1
            if lid:
                n = max(1, round((b - a) / .8))
                for k in range(n):
                    p, q = a + (b - a) * k / n + .05, a + (b - a) * (k + 1) / n - .05
                    e.rbox('AB_SteelDark', sorted((o, o + s * .018)), (p, q), (z0 + .08, .86), r=.006, seg=1)
                    e.rbox('AB_Steel', sorted((o + s * .018, o + s * .034)), ((p + q) / 2 - .05, (p + q) / 2 + .05), (z0 + .24, z0 + .27), r=.004, seg=1)
            for k in range(ribs): e.box(m, sorted((o, o + s * .05)), (a + .08 + k * (b - a - .16) / max(1, ribs - 1) - .01, a + .08 + k * (b - a - .16) / max(1, ribs - 1) + .01), (z0 + .05, .88))
        tank = lambda x, a, b, z=.62, r=.17: (e.cyl('AB_Under', (x, a, z), (x, b, z), r, seg=18), [e.box('AB_SteelDark', (x - r - .01, x + r + .01), (q - .025, q + .025), (z - .02, .95)) for q in (a + .2, b - .2)])
        if self.cab:
            case(-.95, .95, -1.5, 1.3, .30, lid=False)                                    # transformer, oil-cooled
            for s in (1, -1): case(s * .9, s * 1.02, -1.4, 1.2, .36, lid=False, ribs=16)
            case(.55, 1.40, 1.75, 4.3, .40); case(-.55, -1.40, 1.75, 3.6, .38)            # rectifier, camshaft and contactors
            case(.60, 1.40, -4.3, -1.9, .40, ribs=0); case(-.60, -1.40, -3.4, -1.9, .42)  # smoothing reactor, resistances
            tank(-1.05, -4.6, -3.6)
            for k in range(7): e.box('AB_SteelDark', (-1.36, -.6), (-3.30 + k * .2, -3.27 + k * .2), (.36, .42))
        else:
            case(.62, 1.40, -3.6, -1.2, .42); case(-.62, -1.40, -4.2, -1.6, .40)          # battery, auxiliary converter
            case(.62, 1.30, .3, 1.7, .36, lid=False, ribs=8)                              # compressor
            e.cyl('AB_Under', (.95, .5, .50), (.95, 1.5, .50), .24, seg=18)
            tank(-1.02, -.9, 1.0); tank(-1.02, 1.3, 3.2); tank(1.05, 2.3, 3.7, r=.15)
        for x, r in ((1.22, .018), (-1.22, .018), (.30, .03)): e.tube('AB_Black', [(x, -HL + .3, .955), (x, HL - .5, .955)], r, seg=6)
        for s in (1, -1): e.tube('AB_SteelDark', [(s * .18, -HL + 2.4, .80), (s * .18, HL - 2.4, .80)], .018, seg=6)

    def build(self):
        for s in (1, -1):
            self.side(s)
            if self.cab:
                self.cab_sides(s)
                a, b = L.y(L.HATCH[0]), L.y(L.HATCH[1])
                z1 = ZC - .10
                e, out = self.ext, lambda p, q: sorted((s * (HW + p), s * (HW + q)))
                self.cut.prism('AB_Black', rrect(b - a, z1 - ZF, .03, 3, (a + b) / 2, (z1 + ZF) / 2), plane_x(0), s * (HW - .034), s * (HW + .1))
                self.leaf(s, a, b, [(2.55, .84, CREAM), (1.62, .5, GREEN)])
                for yy in (a, b): e.box('AB_Rubber', out(-.03, .004), (yy - .008, yy + .008), (ZF, z1))
        if self.cab: self.front()
        shell = self.shell()
        self.interior(); self.roof(); self.under()
        sl.finish_vehicle(self.root, self.c, shell, [self.ext, self.dec, self.inn, self.glass], self.weather)
        for y, end in ((L.BOGIES / 2, 'F'), (-L.BOGIES / 2, 'R')):
            bl.icf_bogie(f'{self.name}_Bogie{end}', self.c, y, parent=self.root, R=L.WHEEL, wb=L.WHEELBASE, motors=self.cab)
        return self.root


NUMBERS = {'dmc': '12164', 'tc': '12164 A', 'tl': '12164 B'}   # made up, in the style of the fleet's


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    out = Path(args[0]); out.mkdir(parents=True, exist_ok=True)
    for key in args[1:] or list(L.KINDS):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ablib.MATS.clear(); ablib.TEX.clear(); ablib.FONT_LATIN = ablib.FONT_DEVA = None
        ablib.make_materials(); materials()
        Car(key, NUMBERS[key]).build()
        bpy.context.view_layer.update()
        path = out / f'CHN_EMU_{key.upper()}.blend'
        bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=False)
        tris = {}
        for o in bpy.data.objects:
            if o.type == 'MESH':
                o.data.calc_loop_triangles(); tris[o.name.split('_', 3)[-1]] = len(o.data.loop_triangles)
        print('BUILT', path, sum(tris.values()), tris, flush=True)


main()
