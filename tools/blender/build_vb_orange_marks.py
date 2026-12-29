"""Lettering and marks of the orange Vande Bharat (docs/vb-orange.md): one small mesh per car type.

  blender -b --factory-startup -t 4 --python tools/blender/build_vb_orange_marks.py

Writes assets/models/ported/vb_orange_marks.glb, a node Marks_<model> for each of the seven cars,
in the models' own frame. Every shape is drawn here from numbers and system type: no picture,
no copied artwork. The marks are told apart by vertex colour (alpha: how metallic), so a car's
marks are one surface with one material. The paint itself is game/shaders/vb_orange_paint.gdshaderinc."""
import bpy, json, math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DRESS = json.loads((ROOT / 'game/orange_vande_bharat.json').read_text())
OUT = ROOT / 'assets/models/ported/vb_orange_marks.glb'
FONTS = Path('C:/Windows/Fonts')
LATIN, HINDI = 'arialbd.ttf', 'Nirmala.ttc'

WHITE, INK, ORANGE = (.80, .81, .80, 0), (.012, .013, .014, 0), (.690, .100, .016, 0)
YELLOW, RED, GREEN, NAVY = (.80, .47, .03, 0), (.52, .02, .02, 0), (.02, .23, .04, 0), (.01, .02, .16, 0)
SAFFRON, SILVER, GLASS = (.80, .20, .02, 0), (.60, .62, .63, 1), (.004, .005, .006, 0)
NUMBERS = dict(vb_dtc=241561, vb_mc=241562, vb_tc_ec=241563, vb_mc2=241564, vb_tc_cc=241566, vb_ndtc_ec=241568, vb_ndtc_ec2=241569)

# The nose surface, as the owner's exterior.py lofts it (its own control points).
ZS = [.78, 1.04, 1.30, 1.62, 1.94, 2.18, 2.30, 2.64, 3.02, 3.22, 3.48, 3.72, 3.91, 4.00]
XS = [9.74, 9.98, 10.05, 10.043, 10.005, 9.92, 9.80, 9.38, 8.90, 8.65, 8.30, 7.96, 7.58, 7.30]
WS = [1.15, 1.36, 1.43, 1.48, 1.52, 1.55, 1.55, 1.53, 1.49, 1.44, 1.34, 1.19, .94, .65]
DX = 11.778 - 10.054231491088867
def val(arr, z):
    i = max(0, min(len(ZS) - 2, next((i for i in range(len(ZS) - 1) if ZS[i] <= z <= ZS[i + 1]), len(ZS) - 2)))
    t = (z - ZS[i]) / (ZS[i + 1] - ZS[i]); a, b, c, d = arr[max(0, i - 1)], arr[i], arr[i + 1], arr[min(len(arr) - 1, i + 2)]
    return .5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
def side_y(x, z):
    if x <= 5.65 + DX: return 1.62
    front = val(XS, z) - .24 + DX
    return 1.62 + (val(WS, z) - 1.62) * (x - 5.65 - DX) / (front - 5.65 - DX)
def nose_x(y, z): return val(XS, z) - .24 * (y / val(WS, z)) ** 2 + DX

class Marks:
    """Flat shapes in a plane (u right as read, v up), laid on a surface and gathered."""
    def __init__(self): self.v, self.f, self.c = [], [], []
    def lay(self, points, faces, colour, to):
        n = len(self.v)
        self.v += [to(u, v) for u, v in points]; self.f += [tuple(n + i for i in f) for f in faces]; self.c += [colour] * len(faces)
    def polygon(self, points, colour, to):
        from mathutils.geometry import tessellate_polygon
        from mathutils import Vector
        tris = tessellate_polygon([[Vector((u, v, 0)) for u, v in points]])
        area = lambda t: sum(points[t[i]][0] * points[t[(i + 1) % 3]][1] - points[t[(i + 1) % 3]][0] * points[t[i]][1] for i in range(3))
        self.lay(points, [t if area(t) > 0 else t[::-1] for t in tris], colour, to)
    def box(self, u, v, w, h, colour, to, cuts=1):
        us = [u - w / 2 + w * i / cuts for i in range(cuts + 1)]
        pts = [(a, v - h / 2) for a in us] + [(a, v + h / 2) for a in us]
        self.lay(pts, [(i, i + 1, cuts + 2 + i, cuts + 1 + i) for i in range(cuts)], colour, to)
    def disc(self, u, v, r, colour, to, n=32, lobes=0, deep=0.0):
        ring = [(u + r * (1 + deep * math.cos(lobes * a)) * math.cos(a), v + r * (1 + deep * math.cos(lobes * a)) * math.sin(a)) for a in (math.tau * i / n for i in range(n))]
        self.lay([(u, v)] + ring, [(0, i + 1, (i + 1) % n + 1) for i in range(n)], colour, to)
    def text(self, words, u, v, height, colour, to, font=LATIN, shear=0.0, width=None, align='CENTER'):
        """Centred on u, v; height is the capitals' (or the letter body's) height; width squeezes to fit."""
        curve = bpy.data.curves.new('t', 'FONT'); curve.body = words; curve.font = bpy.data.fonts.load(str(FONTS / font), check_existing=True)
        curve.size = 1; curve.resolution_u = 3; curve.align_x = 'LEFT'; curve.shear = shear
        o = bpy.data.objects.new('t', curve); bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.update()
        m = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        pts = [(p.co.x, p.co.y) for p in m.vertices]; faces = [tuple(p.vertices) for p in m.polygons]
        flip = sum(p.normal.z for p in m.polygons) < 0
        lo = [min(p[k] for p in pts) for k in (0, 1)]; hi = [max(p[k] for p in pts) for k in (0, 1)]
        k = height / (.716 if font == LATIN else .62); kx = k if width is None else width / (hi[0] - lo[0])
        mid = (lo[0] + hi[0]) / 2; base = 0 if font == LATIN else .0
        laid = [(u + (a - mid) * kx, v - height / 2 + (b - base) * k) for a, b in pts]
        self.lay(laid, [f[::-1] if flip else f for f in faces], colour, to)
        o.to_mesh_clear(); bpy.data.objects.remove(o)
        return (hi[0] - lo[0]) * kx
    def rail(self, x, y, z0, z1, r, colour, side):
        """A round upright handrail with its two feet."""
        n = 8; ring = [(math.cos(math.tau * i / n) * r, math.sin(math.tau * i / n) * r) for i in range(n)]
        def tube(a, b, ax, ay):
            at = len(self.v)
            for p in (a, b): self.v += [tuple(p[k] + ax[k] * q[0] + ay[k] * q[1] for k in range(3)) for q in ring]
            self.f += [(at + i, at + (i + 1) % n, at + n + (i + 1) % n, at + n + i) for i in range(n)]; self.c += [colour] * n
        out = (y + .055) * side
        tube((x, out, z0), (x, out, z1), (1, 0, 0), (0, 1, 0))
        for z in (z0 + .03, z1 - .03): tube((x, y * side, z), (x, out, z), (0, 0, 1) if side > 0 else (1, 0, 0), (1, 0, 0) if side > 0 else (0, 0, 1))

def flag(m, u, v, w, to):
    h = w * .64
    for i, c in enumerate((SAFFRON, WHITE, GREEN)): m.box(u, v + h / 3 * (1 - i), w, h / 3, c, to)
    lift = lambda a, b: to(a, b, .001)
    m.disc(u, v, h * .13, NAVY, lift, 14); m.disc(u, v, h * .095, WHITE, lambda a, b: to(a, b, .002), 14)

def emblem(m, u, v, r, to, ring=WHITE):
    """A round railway badge: rings, a halo of dots and an engine's face, drawn plainly."""
    up = lambda k: lambda a, b: to(a, b, .0009 * k)
    m.disc(u, v, r, ring, up(0)); m.disc(u, v, r * .93, RED if ring == WHITE else INK, up(1)); m.disc(u, v, r * .70, YELLOW, up(2))
    for i in range(17):
        a = math.tau * (i / 17 + .25); m.disc(u + r * .815 * math.cos(a), v + r * .815 * math.sin(a), r * .045, WHITE, up(2), 6)
    m.polygon([(u + a * r, v + b * r) for a, b in [(-.36, -.42), (.36, -.42), (.36, -.30), (.27, -.26), (.27, .16), (.17, .36), (-.17, .36), (-.27, .16), (-.27, -.26), (-.36, -.30)]], INK, up(3))
    m.disc(u, v + r * .06, r * .13, YELLOW, up(4), 14)
    for s in (-1, 1): m.box(u + s * r * .17, v - r * .17, r * .10, r * .10, YELLOW, up(4))

LION = [(-.95, -.10), (-.98, .02), (-.90, .12), (-.84, .10), (-.88, .02), (-.84, -.02), (-.72, .10), (-.60, .22), (-.30, .26), (0, .22), (.22, .28), (.32, .42),
        (.46, .52), (.62, .54), (.74, .48), (.84, .44), (.97, .34), (.98, .24), (.88, .20), (.90, .12), (.80, .08), (.72, .10), (.68, -.02), (.60, -.14), (.66, -.30), (.80, -.44),
        (.84, -.52), (.66, -.52), (.50, -.32), (.42, -.20), (.38, -.36), (.42, -.50), (.48, -.56), (.28, -.56), (.24, -.34), (.16, -.14), (-.20, -.12), (-.40, -.16), (-.44, -.30),
        (-.32, -.48), (-.28, -.56), (-.48, -.56), (-.58, -.34), (-.64, -.22), (-.72, -.34), (-.68, -.48), (-.64, -.56), (-.84, -.56), (-.88, -.32), (-.80, -.08)]

def build(key):
    d = DRESS['cars'][key]; rear, front, w0, w1 = d['panel']; m = Marks(); cab = d['cab'][0] > .5
    for side in (-1, 1):
        # As read from outside: on the side at -y the car's forward end is to the right.
        sign = 1 if side < 0 else -1
        def wall(u, v, lift=0.0, side=side, sign=sign): return (sign * u, side * ((side_y(sign * u, v) if cab else 1.62) + .0065 + lift), v)
        at = lambda x: sign * x
        stripes = d['stripes']
        m.text('भा रे  IR %d' % NUMBERS[key], at(stripes - 1.40), 3.090, .098, ORANGE, wall, HINDI)
        # The destination display in its dark field.
        end = min(stripes + 2.78, front - .72); a, b = stripes + 1.315 + .20, end + .06; mid = at((a + b) / 2)
        m.box(mid, 3.096, b - a, .150, (.03, .032, .035, 0), wall); m.box(mid, 3.096, b - a - .05, .108, GLASS, lambda u, v: wall(u, v, .001))
        lean = 1.2 * (3.19 - 1.82)
        m.text('INDIAN RAILWAYS', at(rear + lean + 2.0), 1.815, .088, INK, wall)
        m.text('भारतीय रेल', at(front + lean - 1.0), 1.805, .098, INK, wall, HINDI)
        emblem(m, at(d['badge']), 1.820, .135, wall, YELLOW)
        for x in (rear + lean - 1.05, front + lean + .75):
            m.text('75', at(x) - .10, 1.88, .115, WHITE, wall, LATIN, .2)
            for i, c in enumerate((SAFFRON, WHITE, GREEN)):
                pts = [(at(x) - .01 + .024 * k, 1.905 - i * .024 + .012 * math.sin(k * .9)) for k in range(11)]
                m.polygon(pts + [(u, v - .020) for u, v in pts[::-1]], c, wall)
            m.box(at(x) + .02, 1.785, .30, .008, YELLOW, wall); m.box(at(x) + .05, 1.765, .22, .006, YELLOW, wall)
        for x, way in ((w0 + .32, 1), (w1 - .55 if cab else front - .10, -1)):   # the flag towards the car's middle at the rear, outward in front
            card = at(x) + way * .205
            flag(m, at(x), 3.098, .20, wall); m.box(card, 3.098, .19, .128, WHITE, wall)
            m.disc(card, 3.108, .036, NAVY, lambda u, v: wall(u, v, .001), 18); m.box(card, 3.055, .11, .012, NAVY, lambda u, v: wall(u, v, .001))
        if not cab: continue
        # Cab side: the lion roundel, the script with its swoosh, the crew's door.
        c = at(7.05); up = lambda k: lambda u, v: wall(u, v, .001 * k)
        m.disc(c, 2.625, .355, WHITE, wall, 96, 8, .055)
        m.polygon([(c + u * .285, 2.665 + v * .285) for u, v in LION], INK, up(1))
        m.text('MAKE IN INDIA', c - .005, 2.690, .034, WHITE, up(2), width=.27); m.text('Indian Railways', c, 2.440, .046, ORANGE, up(1))
        script = 9.86
        m.text('वंदे भारत', at(script), 1.655, .125, WHITE, wall, HINDI, .28, .86)
        m.text('E X P R E S S', at(script) + .125, 1.508, .046, WHITE, wall, LATIN, 0, .44)
        for i, colour in enumerate((SAFFRON, WHITE, GREEN)): m.box(at(script) - .305, 1.530 - i * .020, .29, .020, colour, wall, 6)
        # The swoosh runs round the reading end of the script, whichever way the car faces.
        outer = []; inner = []
        # From above the name's end, round the point and back under to where EXPRESS stops.
        for i in range(29):
            t = i / 28; ang = math.radians(104 - 174 * t)
            outer.append((at(script) + .30 + .52 * math.cos(ang), 1.652 + .160 * math.sin(ang)))
            thick = .026 * math.sin(math.pi * min(1, t * 1.02)) ** .8 + .002
            inner.append((outer[-1][0] - thick * math.cos(ang) * 1.6, outer[-1][1] - thick * math.sin(ang)))
        for i in range(28): m.lay([outer[i], inner[i], inner[i + 1], outer[i + 1]], [(0, 1, 2, 3)], WHITE, wall)
        flag(m, at(8.80), 3.045, .21, wall)
        m.text('PILOT / TRAIN MANAGER', at(8.25), 3.135, .034, ORANGE, wall, width=.50)
        m.box(at(8.80), 3.150, .13, .052, (.02, .10, .06, 0), wall)
        for s in (-1, 1): m.disc(at(8.80) + s * .030, 3.150, .018, (.10, .75, .38, 0), up(1), 14)
        for x in (7.82, 8.68): m.rail(x, side_y(x, 2.0), 1.44, 2.42, .013, SILVER, side)
    if cab: emblem(m, 0, 2.100, .092, lambda u, v, lift=0.0: (nose_x(u, v) + .006 + lift, u, v))
    return m

def main():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    material = bpy.data.materials.new('VB_orange_marks'); material.use_nodes = True; material.use_backface_culling = True
    c = material.node_tree.nodes.new('ShaderNodeVertexColor'); c.layer_name = 'Mark'
    material.node_tree.links.new(c.outputs[0], material.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    total = 0
    for key in DRESS['cars']:
        m = build(key)
        mesh = bpy.data.meshes.new('Marks_' + key); mesh.from_pydata([(-y, x, z) for x, y, z in m.v], [], m.f)
        layer = mesh.color_attributes.new('Mark', 'FLOAT_COLOR', 'CORNER'); mesh.color_attributes.active_color = layer
        for p in mesh.polygons:
            for i in p.loop_indices: layer.data[i].color = m.c[p.index]
        mesh.polygons.foreach_set('use_smooth', [True] * len(mesh.polygons))   # flat shapes share their corners, a third of the size
        mesh.materials.append(material); mesh.update()
        o = bpy.data.objects.new('Marks_' + key, mesh); bpy.context.scene.collection.objects.link(o)
        mesh.calc_loop_triangles(); total += len(mesh.loop_triangles)
        print('MARKS', key, len(mesh.loop_triangles), 'triangles')
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', export_yup=True, export_texcoords=False, export_animations=False,
        export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_materials='EXPORT')
    print('MARKS total', total, OUT.stat().st_size, 'bytes')

main()
