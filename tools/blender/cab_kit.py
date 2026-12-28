"""What the build scripts of the working cabs share: the drawn sheet, frames, solid parts,
shading and export. Used by build_cab_desk_wap7.py and build_cab_desk_wap5.py.

Original geometry and drawing by gj94. Frame: the driver's. X right, Y forward, Z up, metres,
rail top 0; the glTF export makes that Godot's X right, Y up, -Z forward. An instrument board
is an empty whose local x is right along the board, y up it and z out of it towards the driver
(as Godot sees it), so a needle turns about its own z and a switch about its own x
(docs/cabs/system.md). Lettering, scales and boards are drawn as flat geometry and rendered
into one sheet.
"""
import bpy, bmesh, math, sys, os, re
from mathutils import Vector, Matrix
from math import sin, cos, pi, radians

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'models', 'cabs')
FAST = '--fast' in sys.argv
SHEET = 4096
FONT = os.path.join(bpy.utils.resource_path('LOCAL'), 'datafiles', 'fonts', 'Inter.woff2')  # SIL Open Font Licence

# Linear colours. The first ones are the author's cab's own.
DESK = (.345, .382, .365)
BLACK = (.016, .018, .018)
IVORY = (.74, .76, .70)
CREAM = (.62, .57, .43)
WHITE = (.70, .72, .66)
INK = (.012, .014, .014)
RED = (.50, .022, .012)
GREEN = (.03, .30, .10)
YELLOW = (.74, .50, .02)


NAME = ''                   # the cab's short name, before its materials' names: set by begin()

# --- the drawn sheet -------------------------------------------------------------------

class Sheet:
    """Rectangles on one square picture, each drawn in millimetres about its own middle."""
    def __init__(self):
        self.scene = bpy.data.scenes.new('sheet')
        self.rects = {}
        self.x = self.y = self.row = 0
        self.mats = {}
        self.font = bpy.data.fonts.load(FONT)
        self.cur = None
        self.z = 0.0

    def rect(self, name, w, h, px, colour):
        """w x h millimetres at px pixels a millimetre, filled with a colour; the drawing that follows goes in it."""
        pw, ph = int(math.ceil(w * px)), int(math.ceil(h * px))
        if self.x + pw + 8 > SHEET: self.x = 0; self.y += self.row + 8; self.row = 0
        assert self.y + ph + 8 <= SHEET, 'sheet full at ' + name
        self.rects[name] = (self.x + 4, self.y + 4, pw, ph, w, h)
        self.cur = (self.x + 4 + pw * .5, SHEET - (self.y + 4 + ph * .5), px)
        self.x += pw + 8; self.row = max(self.row, ph)
        self.z = 0.0
        m = 3.0 / px  # the ground runs on a little, so that the mip levels do not bleed
        self.poly([(-w / 2 - m, -h / 2 - m), (w / 2 + m, -h / 2 - m), (w / 2 + m, h / 2 + m), (-w / 2 - m, h / 2 + m)], colour)

    def mat(self, colour):
        key = tuple(round(c, 4) for c in colour)
        if key not in self.mats:
            m = bpy.data.materials.new('ink'); m.use_nodes = True; t = m.node_tree; t.nodes.clear()
            e = t.nodes.new('ShaderNodeEmission'); e.inputs[0].default_value = (*colour, 1)
            o = t.nodes.new('ShaderNodeOutputMaterial'); t.links.new(e.outputs[0], o.inputs[0])
            self.mats[key] = m
        return self.mats[key]

    def at(self, x, y):
        return (self.cur[0] + x * self.cur[2], self.cur[1] + y * self.cur[2])

    def poly(self, pts, colour):
        self.z += .01
        me = bpy.data.meshes.new('p'); me.from_pydata([(*self.at(*p), self.z) for p in pts], [], [tuple(range(len(pts)))])
        me.materials.append(self.mat(colour)); self.scene.collection.objects.link(bpy.data.objects.new('p', me))

    def line(self, x0, y0, x1, y1, w, colour):
        a, b = Vector((x0, y0)), Vector((x1, y1)); n = (b - a).normalized(); n = Vector((-n.y, n.x)) * w * .5
        self.poly([a - n, b - n, b + n, a + n], colour)

    def disc(self, x, y, r, colour, n=96):
        self.poly([(x + r * cos(2 * pi * i / n), y + r * sin(2 * pi * i / n)) for i in range(n)], colour)

    def arc(self, x, y, r0, r1, a0, a1, colour):
        """A band from a0 to a1, degrees clockwise from the top."""
        n = max(2, int(abs(a1 - a0) / 3)); self.z += .01; v = []; f = []
        for i in range(n + 1):
            a = radians(a0 + (a1 - a0) * i / n)
            v += [(*self.at(x + r0 * sin(a), y + r0 * cos(a)), self.z), (*self.at(x + r1 * sin(a), y + r1 * cos(a)), self.z)]
            if i: f.append((2 * i - 2, 2 * i - 1, 2 * i + 1, 2 * i))
        me = bpy.data.meshes.new('a'); me.from_pydata(v, [], f); me.materials.append(self.mat(colour))
        self.scene.collection.objects.link(bpy.data.objects.new('a', me))

    def box(self, x, y, w, h, colour, r=0.0):
        if r <= 0: return self.poly([(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)], colour)
        p = []
        for cx, cy, s in [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)]:
            for j in range(7): a = radians(s + 15 * j); p.append((x + cx + r * cos(a), y + cy + r * sin(a)))
        self.poly(p, colour)

    def text(self, s, x, y, h, colour=IVORY, align='CENTER', turn=0.0, bold=.018, wide=.86):
        """Capitals h millimetres high, their middle at y."""
        self.z += .01
        c = bpy.data.curves.new('t', 'FONT'); c.font = self.font; c.body = s; c.align_x = align; c.align_y = 'BOTTOM_BASELINE'
        c.size = h * self.cur[2] / .727; c.offset = bold * c.size * .5; c.resolution_u = 6; c.fill_mode = 'FRONT'
        c.materials.append(self.mat(colour))
        o = bpy.data.objects.new('t', c); a = radians(turn)
        px, py = self.at(x + sin(a) * h * .5, y - cos(a) * h * .5)
        o.location = (px, py, self.z); o.rotation_euler.z = a; o.scale = (wide, 1, 1)
        self.scene.collection.objects.link(o)

    def uv(self, name, a, b):
        """a, b in 0..1 of the rectangle, from its lower left."""
        x, y, w, h = self.rects[name][:4]
        return ((x + a * w) / SHEET, 1 - (y + (1 - b) * h) / SHEET)

    def render(self, path):
        s = self.scene
        cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = SHEET; cam.clip_end = 1000
        o = bpy.data.objects.new('c', cam); o.location = (SHEET / 2, SHEET / 2, 500); s.collection.objects.link(o); s.camera = o
        s.render.engine = 'CYCLES'; s.cycles.samples = 4 if FAST else 24; s.cycles.use_denoising = False; s.cycles.max_bounces = 0
        s.cycles.device = 'CPU'; s.cycles.pixel_filter_type = 'BOX'; s.cycles.filter_width = 1.0
        s.view_settings.view_transform = 'Standard'; s.view_settings.look = 'None'
        s.world = bpy.data.worlds.new('w'); s.world.use_nodes = True; s.world.node_tree.nodes['Background'].inputs[0].default_value = (*BLACK, 1)
        s.render.resolution_x = s.render.resolution_y = SHEET; s.render.resolution_percentage = 100
        s.render.dither_intensity = 0; s.render.image_settings.compression = 100; s.render.image_settings.file_format = 'PNG'; s.render.image_settings.color_mode = 'RGB'; s.render.filepath = path
        bpy.ops.render.render(write_still=True, scene=s.name)


# --- solid parts -----------------------------------------------------------------------

MATS = {}
def material(name, colour, rough=.5, metal=0.0, sheet=None, glow=None, alpha=1.0):
    m = bpy.data.materials.new(NAME + 'desk_' + name); m.use_nodes = True; m.use_backface_culling = True
    t = m.node_tree; p = t.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = (*colour, 1); p.inputs['Roughness'].default_value = rough; p.inputs['Metallic'].default_value = metal
    if sheet:
        i = t.nodes.new('ShaderNodeTexImage'); i.image = sheet; t.links.new(i.outputs[0], p.inputs['Base Color'])
        if glow:                      # the picture lit from behind, in the colour of its lamp
            x = t.nodes.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs[0].default_value = 1.0
            t.links.new(i.outputs[0], x.inputs[6]); x.inputs[7].default_value = (*glow, 1)
            t.links.new(x.outputs[2], p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value = 1.0
    elif glow: p.inputs['Emission Color'].default_value = (*glow, 1); p.inputs['Emission Strength'].default_value = 1.0
    if alpha < 1: p.inputs['Alpha'].default_value = alpha; m.surface_render_method = 'BLENDED'
    MATS[name] = m


class Frame:
    """A place to build in: right, up and out (towards the driver) from a point."""
    def __init__(self, c, right=(1, 0, 0), up=(0, 0, 1)):
        self.c, self.r, self.u = Vector(c), Vector(right).normalized(), Vector(up).normalized(); self.n = self.r.cross(self.u).normalized()

    def p(self, r=0.0, u=0.0, n=0.0): return self.c + self.r * r + self.u * u + self.n * n

    def matrix(self):
        """As a Blender object whose glTF node has x = right, y = up, z = out."""
        m = Matrix((self.r, -self.n, self.u)).transposed().to_4x4(); m.translation = self.c; return m

    def sub(self, r=0.0, u=0.0, n=0.0, turn=0.0):
        """The same way up, moved; turned anticlockwise about `out` (degrees)."""
        a = radians(turn); return Frame(self.p(r, u, n), self.r * cos(a) + self.u * sin(a), self.u * cos(a) - self.r * sin(a))


def board(c, yaw, tilt):
    """A board that leans back by `tilt` and is turned by `yaw` (positive: it faces right)."""
    return Frame(c, (cos(yaw), sin(yaw), 0), (-sin(yaw) * sin(tilt), cos(yaw) * sin(tilt), cos(tilt)))


def FLOOR(x, y, z): return Frame((x, y, z), (1, 0, 0), (0, 1, 0))     # lying: up = ahead, out = upwards


class Part:
    """One node: a mesh with a few materials, about `frame` (None: the vehicle's own frame)."""
    all = []
    def __init__(self, name, frame=None, parent=None):
        self.name, self.frame, self.parent = name, frame, parent
        self.v, self.f, self.m, self.uv, self.smooth, self.names = [], [], [], [], [], []
        Part.all.append(self)

    def add(self, verts, faces, mat, uvs=None, smooth=False, corners=None):
        b = len(self.v); self.v += [Vector(p) for p in verts]
        if mat not in self.names: self.names.append(mat)
        for i, f in enumerate(faces):
            self.f.append(tuple(b + k for k in f)); self.m.append(self.names.index(mat)); self.smooth.append(smooth)
            self.uv.append(corners[i] if corners else [uvs[k] for k in f] if uvs else [(0, 0)] * len(f))

    def from_bm(self, bm, mat, smooth=True):
        bm.verts.index_update(); self.add([v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces], mat, None, smooth); bm.free()

    # A part seen from a metre and more (the walls, the fittings) is made lighter: `far`.
    far = False
    def steps(self, r, n):
        """How many steps a round thing of radius r needs, n at most: its outline is out by a fifth of a millimetre, half of one on a far part."""
        return max(6, min(n, 2 * math.ceil(pi * .5 * math.sqrt(r / (2 * (.00045 if self.far else .00020))))))

    def block(self, fr, w, h, d, mat, bevel=.002, seg=2, at=0.0):
        """w right, h up, d deep; its back at `at` above the frame's face."""
        least = min(w, h, d)
        if self.far and least < .012 or least < .0025: bevel = 0
        if self.far or max(w, h, d) < .040: seg = 1
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts: c = v.co.copy(); v.co = fr.p(c.x * w, c.y * h, at + (c.z + .5) * d)
        if bevel > 0: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, w * .45, h * .45, d * .45), segments=seg, affect='EDGES', profile=.5)
        self.from_bm(bm, mat)

    def prism(self, base, up, mat, bevel=0.0, seg=2):
        """A closed outline carried along the vector `up`."""
        n = len(base); bm = bmesh.new(); a = [bm.verts.new(p) for p in base]; b = [bm.verts.new(Vector(p) + Vector(up)) for p in base]
        bm.faces.new(a); bm.faces.new(b[::-1])
        for i in range(n): bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=seg, affect='EDGES', profile=.5)
        self.from_bm(bm, mat)

    def lathe(self, fr, profile, mat, n=32, cap=True):
        """Turned about `out`: (radius, height), going round from the bottom outwards and up."""
        v, f = [], []; rows = len(profile); n = self.steps(max(r for r, _ in profile), n)
        for r, h in profile:
            for i in range(n): a = 2 * pi * i / n; v.append(fr.p(r * cos(a), r * sin(a), h))
        for k in range(rows - 1):
            for i in range(n):
                j = (i + 1) % n; a, b, c, d = k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i
                if profile[k][0] < 1e-6: f.append((a, c, d))
                elif profile[k + 1][0] < 1e-6: f.append((a, b, c))
                else: f.append((a, b, c, d))
        if cap and profile[-1][0] > 1e-6: f.append(tuple((rows - 1) * n + i for i in range(n)))
        self.add(v, f, mat, None, True)

    def ball(self, c, r, mat, n=32, rows=18):
        rows = min(rows, max(6, self.steps(r, n) // 2))
        self.lathe(FLOOR(*c), [(r * sin(pi * k / rows), -r * cos(pi * k / rows)) for k in range(rows + 1)], mat, n)

    def rod(self, a, b, r0, r1, mat, n=20):
        a, b = Vector(a), Vector(b); d = (b - a).normalized(); s = d.orthogonal().normalized()
        self.lathe(Frame(a, s, d.cross(s)), [(r0, 0), (r1, (b - a).length)], mat, n)

    def quad(self, fr, w, h, mat, rect=None, at=0.0, cut=1):
        """A flat face, cut into cells so that light and shade have somewhere to sit."""
        nx, ny = max(1, int(cut * w / max(w, h))), max(1, int(cut * h / max(w, h))); v, uv, f = [], [], []
        for j in range(ny + 1):
            for i in range(nx + 1):
                a, b = i / nx, j / ny; v.append(fr.p((a - .5) * w, (b - .5) * h, at)); uv.append(S.uv(rect, a, b) if rect else (a, b))
        for j in range(ny):
            for i in range(nx): k = j * (nx + 1) + i; f.append((k, k + 1, k + nx + 2, k + nx + 1))
        self.add(v, f, mat, uv)

    def disc(self, fr, r, mat, rect, at=0.0, n=64, dy=0.0):
        """A round face from the middle of a drawing, or `dy` metres above it."""
        w, h = S.rects[rect][4] * .001, S.rects[rect][5] * .001
        ring = [(r * cos(2 * pi * i / n), r * sin(2 * pi * i / n)) for i in range(n)]; pts = [(0, 0)] + ring
        self.add([fr.p(x, y, at) for x, y in pts], [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)], mat, [S.uv(rect, .5 + x / w, .5 + (y + dy) / h) for x, y in pts])

    def panel(self, fr, outline, holes, mat, cell=.12, at=0.0):
        """A flat sheet with openings, cut into cells so that shade has somewhere to sit."""
        bm = bmesh.new()
        for loop in [outline] + list(holes):
            vs = [bm.verts.new((x, y, 0)) for x, y in loop]
            for i in range(len(vs)): bm.edges.new((vs[i], vs[(i + 1) % len(vs)]))
        bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=bm.edges[:])
        for k in (0, 1):
            lo, hi = min(p[k] for p in outline), max(p[k] for p in outline); n = int((hi - lo) / cell); axis = (1, 0, 0) if k == 0 else (0, 1, 0)
            for i in range(1, n + 1): q = lo + (hi - lo) * i / (n + 1); bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=[q * c for c in axis], plane_no=axis)
        bm.normal_update()
        for f in bm.faces:
            if f.normal.z < 0: f.normal_flip()
        for v in bm.verts: v.co = fr.p(v.co.x, v.co.y, at)
        self.from_bm(bm, mat, False)

    def band(self, fr, w, h, r, profile, mat, n=6, smooth=True, about=(0.0, 0.0)):
        """A frame round a rounded opening w x h: (how far outside it, how high), from the outer foot over to the inner."""
        loops = [rounded(w + 2 * o, h + 2 * o, max(.001, r + o), n) for o, _ in profile]; k = len(loops[0]); v = []; f = []
        for loop, (_, z) in zip(loops, profile): v += [fr.p(x + about[0], y + about[1], z) for x, y in loop]
        for j in range(len(profile) - 1):
            for i in range(k): m = (i + 1) % k; f.append((j * k + i, j * k + m, (j + 1) * k + m, (j + 1) * k + i))
        self.add(v, f, mat, None, smooth)

    def speck(self, c):
        """Godot 4.7 uses the vertex colours of every surface of a mesh but the first: an unseen speck is the first."""
        c = Vector(c); self.add([c, c + Vector((.001, 0, 0)), c + Vector((0, 0, .001))], [(0, 1, 2)], 'dark')

    # The small things every board has.
    def screw(self, fr, r=.0042, turn=30.0, mat='nickel'):
        if self.far: self.lathe(fr, [(r, 0), (r, .0023)], mat, 8)
        else: self.lathe(fr, [(r, 0), (r, .0010), (r * .74, .0023)], mat, 10)
        s = fr.sub(turn=turn); w, h = r * .82, r * .13
        self.add([s.p(-w, -h, .00245), s.p(w, -h, .00245), s.p(w, h, .00245), s.p(-w, h, .00245)], [(0, 1, 2, 3)], 'dark')

    def lamp(self, fr, colour, r=.0150, cap=None):
        """An indicator with a domed cap, seen unlit: dark glass of its colour. `cap`: the part the glass belongs to."""
        self.lathe(fr, [(r * 1.22, 0), (r * 1.22, .003), (r * 1.12, .0045), (r * 1.06, .0045)], 'plastic', 32)
        (cap or self).lathe(fr, [(r, .003), (r, .010), (r * .97, .0125), (r * .86, .0150), (r * .62, .0172), (r * .32, .0184), (0, .0188)], colour, 32)

    def button(self, fr, colour, r=.0140):
        """A lit push button in a bright ring."""
        self.lathe(fr, [(r * 1.28, 0), (r * 1.28, .006), (r * 1.20, .0085), (r * 1.02, .0095), (r * .98, .0070)], 'steel', 36)
        self.lathe(fr, [(r * .97, .004), (r * .97, .0085), (r * .90, .0100), (r * .5, .0106), (0, .0108)], colour, 32)

    def switch_base(self, fr):
        """The bright plate a paddle switch stands in, a screw above and below."""
        self.block(fr, .0165, .056, .0016, 'nickel', .0006, 1)
        self.block(fr, .0110, .030, .0022, 'dark', .0004, 1)
        for v in (-.0225, .0225): self.screw(fr.sub(0, v, .0016), .0040, 20 + v * 3000)

    def switch_lever(self, fr, angle):
        """The black paddle, about the point `fr` stands on; angle in degrees, positive down."""
        a = radians(angle); g = Frame(fr.c, fr.r, fr.u * cos(a) + fr.n * sin(a))
        self.block(g, .0085, .0125, .030, 'plastic', 0, 1, at=.001)
        self.block(g, .0165, .0215, .0110, 'plastic', .0028, 2, at=.0255)
        self.block(g.sub(0, 0, .0365), .0085, .0012, .0004, 'ivory', 0, 1)

    def plate(self, fr, rect):
        """A small engraved plate with a screw at each end."""
        w, h = S.rects[rect][4] * .001, S.rects[rect][5] * .001
        self.block(fr, w, h, .0018, 'dark', .0004, 1); self.quad(fr, w - .0006, h - .0006, 'board', rect, .0020)
        for s in (-1, 1): self.screw(fr.sub(s * (w / 2 - .0042), 0, .0020), .0024, 40 * s)


def rounded(w, h, r, n=6):
    """A rectangle with round corners about its middle, anticlockwise."""
    p = []
    for cx, cy, s in [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)]:
        for j in range(n + 1): a = radians(s + 90 * j / n); p.append((cx + r * cos(a), cy + r * sin(a)))
    return p


# --- the author's fittings ---------------------------------------------------------------

FITTINGS = {}
PAINTS = {'Charcoal removable instrument panel': 'charcoal', 'Dry_EPDM_rubber': 'rubber', 'Chrome control shaft': 'steel', 'Satin screw heads': 'nickel',
    'Satin aluminium collars': 'alu', 'Blue vinyl seam shadow': 'seam', 'Blue vinyl crew seat': 'cloth', 'Folded desk light grey satin': 'desk', 'Black recesses': 'dark',
    'Frosted lamp diffuser': 'diffuser', 'Instrument cover glass': 'glass', 'Warm grey interior enamel': 'wall', 'Brass key and bushing': 'brass'}
def borrow(part, name, by=(0, 0, 0), about=None, scale=(1, 1, 1), turn=0.0, glass=None, paints={}, tile=None):
    """A fitting of the author's WAP7 cab (parts/cab_fittings.blend, pick_cab_parts.py), moved to
    this one; `about`: the point it is scaled and turned round; `tile`: metres of one repeat of a
    drawn cloth, laid on from the side each face looks to."""
    if not FITTINGS:
        with bpy.data.libraries.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'parts', 'cab_fittings.blend')) as (there, here): here.objects = list(there.objects)
        for o in here.objects: FITTINGS[re.sub(r'\.\d+$', '', o.name)] = o
    me = FITTINGS[name].data; c = Vector(about) if about else Vector((0, 0, 0)); m = Matrix.Rotation(radians(turn), 3, 'Z'); d = Vector(by)
    v = [m @ Vector([(q - k) * s for q, k, s in zip(p.co, c, scale)]) + c + d for p in me.vertices]; flip = scale[0] * scale[1] * scale[2] < 0
    for i, slot in enumerate(me.materials):
        paint = re.sub(r'\.\d+$', '', slot.name).removeprefix('PART_'); mat = paints.get(paint, PAINTS[paint]); to = glass if mat == 'glass' and glass else part
        for soft in (True, False):
            faces = [p for p in me.polygons if p.material_index == i and p.use_smooth == soft]
            if not faces: continue
            used = {}; fs = []; uv = []
            for p in faces:
                fs.append(tuple(used.setdefault(q, len(used)) for q in (reversed(p.vertices) if flip else p.vertices)))
                if mat == 'cloth' and tile:
                    n = m @ Vector([q * s for q, s in zip(p.normal, scale)]); k = max(range(3), key=lambda q: abs(n[q]))
                    uv.append([((v[q].y if k == 0 else v[q].x) / tile, (v[q].y if k == 2 else v[q].z) / tile) for q in (reversed(p.vertices) if flip else p.vertices)])
            to.add([v[q] for q in used], fs, mat, None, soft, uv or None)

def check_cloth(name, a, b, size=96, squares=6):
    """A small woven check as a picture that repeats: colours a and b, their mean where they cross."""
    img = bpy.data.images.new(name, size, size); px = []
    for y in range(size):
        for x in range(size):
            u, v = (x * squares // size) % 2, (y * squares // size) % 2; thread = .90 + .10 * ((x + y) % 2); k = (u + v) / 2
            px += [(p * (1 - k) + q * k) * thread for p, q in zip(a, b)] + [1.0]
    img.pixels = [c if i % 4 == 3 else (12.92 * c if c < .0031308 else 1.055 * c ** (1 / 2.4) - .055) for i, c in enumerate(px)]
    path = os.path.join(ROOT, '.local', 'cabs', NAME, name + '.png'); os.makedirs(os.path.dirname(path), exist_ok=True)
    img.filepath_raw = path; img.file_format = 'PNG'; img.save(); out = bpy.data.images.load(path); out.name = name; return out


# --- moving parts -----------------------------------------------------------------------

S = Sheet()
HOLDERS = {}                # boards and plates that moving parts belong to
frames = {}
def moving(name, fr, holder):
    """A moving part: its own node about its pivot, in the frame of its board."""
    if holder not in frames:
        e = bpy.data.objects.new('Frame_' + holder, None); bpy.context.scene.collection.objects.link(e); frames[holder] = e
    return Part(name, fr, holder)

def shift(by):
    """Everything built so far, moved: a desk drawn for one cab, set into another."""
    by = Vector(by); done = set()
    for q in Part.all: q.v = [p + by for p in q.v]
    for f in [q.frame for q in Part.all if q.frame] + list(HOLDERS.values()):
        if id(f) not in done: done.add(id(f)); f.c = f.c + by

def begin(name):
    global NAME
    NAME = name

def sheet_image():
    """The drawings, rendered. Godot takes its copy out of the .glb: <name>_desk_sheet.png."""
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(ROOT, '.local', 'cabs', NAME, 'sheet.png'); os.makedirs(os.path.dirname(path), exist_ok=True)
    if '--keep-sheet' not in sys.argv: S.render(path)
    img = bpy.data.images.load(path); img.name = 'sheet'; return img


# --- into the scene, shade, export -----------------------------------------------------

def build(part):
    me = bpy.data.meshes.new(part.name); inv = Matrix.Identity(4)
    if part.frame:
        world = HOLDERS[part.parent].matrix(); world.translation = part.frame.c; inv = world.inverted()
    me.from_pydata([inv @ p for p in part.v], [], part.f)
    for m in part.names: me.materials.append(MATS[m])
    uv = me.uv_layers.new(name='UVMap')
    for p, m, s, cs in zip(me.polygons, part.m, part.smooth, part.uv):
        p.material_index = m; p.use_smooth = s
        for k, li in enumerate(p.loop_indices): uv.data[li].uv = cs[k]
    me.set_sharp_from_angle(angle=radians(38))
    o = bpy.data.objects.new(part.name, me); bpy.context.scene.collection.objects.link(o)
    if part.frame: o.parent = frames[part.parent]; o.matrix_basis = HOLDERS[part.parent].matrix().inverted() @ world
    return o

def shade(objs, rays, around=()):
    """Occlusion into the vertex colours: how much of the room each point sees. `around`: faces that are not in the model but shade it."""
    from mathutils.bvhtree import BVHTree
    import random
    random.seed(7); v, f = [], []
    for o in objs:
        if o.name.startswith(('Glass', 'Screen', 'Faces')): continue
        b = len(v); v += [o.matrix_world @ q.co for q in o.data.vertices]; f += [tuple(b + k for k in p.vertices) for p in o.data.polygons]
    for face in around: b = len(v); v += [Vector(p) for p in face]; f.append(tuple(range(b, b + len(face))))
    tree = BVHTree.FromPolygons(v, f)
    dirs = [Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized() for _ in range(rays)]
    for o in objs:
        faced = o.name == 'Faces'; me = o.data; col = me.color_attributes.new('Shade', 'BYTE_COLOR', 'CORNER'); m3 = o.matrix_world.to_3x3(); seen = {}
        for li, loop in enumerate(me.loops):
            n = (m3 @ me.corner_normals[li].vector).normalized(); key = (loop.vertex_index, round(n.x, 2), round(n.y, 2), round(n.z, 2))
            if key not in seen:
                if o.name.startswith(('Glass', 'Screen')): seen[key] = 1.0
                else:
                    p = o.matrix_world @ me.vertices[loop.vertex_index].co + n * .0008; free = total = 0.0
                    for d in dirs:
                        w = d.dot(n)
                        if w <= .02: continue
                        total += w; hit = tree.ray_cast(p, d, .30)
                        free += w if hit[0] is None else w * min(1.0, hit[3] / .30) ** .7
                    k = free / max(total, 1e-6); seen[key] = max(.62 if faced else (.45 if o.parent else .18), k)      # a dial or a part that moves is never left dark
            k = seen[key]; col.data[li].color = (k, k, k, 1)

DARKEST = .18     # how far a corner may darken what stands still; more where a lid hangs over the boards
def bake(objs, rays, reach=.20):
    """The same by Cycles, for a whole room: a hundred times quicker, any wall within `reach` counting full."""
    s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = rays; s.cycles.use_denoising = False
    if not s.world: s.world = bpy.data.worlds.new('w')
    s.world.light_settings.distance = reach; s.render.bake.target = 'VERTEX_COLORS'
    for o in objs:
        me = o.data; col = me.color_attributes.new('Shade', 'BYTE_COLOR', 'CORNER'); me.color_attributes.active_color = col; plain = o.name.startswith(('Glass', 'Screen'))
        if plain: o.hide_render = True
    for o in objs:
        me = o.data; col = me.color_attributes['Shade']; n = len(me.loops); v = [1.0] * (n * 4)
        if not o.hide_render:
            for q in bpy.context.selected_objects: q.select_set(False)
            o.select_set(True); bpy.context.view_layer.objects.active = o; bpy.ops.object.bake(type='AO'); col = me.color_attributes['Shade']
            col.data.foreach_get('color', v); floor = .62 if o.name == 'Faces' else (.45 if o.parent else DARKEST); v = [1.0 if i % 4 == 3 else max(floor, c) for i, c in enumerate(v)]
            if o.name == 'Room': v = [.40 + .60 * c for c in v]       # wide faces with few corners: a deep shade would run far along them
        col.data.foreach_set('color', v); o.hide_render = False

def finish(around=(), baked=False):
    for o in list(bpy.context.scene.objects):
        if not o.name.startswith('Frame_'): bpy.data.objects.remove(o, do_unlink=True)
    for h, e in frames.items(): e.matrix_world = HOLDERS[h].matrix()
    objects = [build(p) for p in Part.all if p.f]
    bpy.context.view_layer.update()
    if baked: bake(objects, 8 if FAST else 1024)      # (128 left clouds on plain walls)
    else: shade(objects, 24 if FAST else 160, around)
    tris = 0
    for o in objects: o.data.calc_loop_triangles(); tris += len(o.data.loop_triangles)
    print(NAME.upper() + 'DESK triangles', tris, 'nodes', len(objects))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + '_desk.glb'), export_format='GLB', export_yup=True, export_animations=False, use_active_scene=True,
        export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_image_format='AUTO', export_cameras=False, export_lights=False)
    if '--save' in sys.argv: bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, '.local', 'cabs', NAME + '_desk.blend'))
