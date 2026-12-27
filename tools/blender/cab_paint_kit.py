"""Shared helpers for the builders of working cabs (docs/cabs/system.md): used by build_cab_desk_memu.py.

The drawn sheet, the frames and the solid parts are taken over from build_cab_desk_wap7.py (gj94). Two things differ:
a colour is a name in PALETTE and goes into the vertex colours together with the occlusion, so that all the paint of a
cab is a few materials (FINISH); and a part may be a whole wall with window holes in it.

Frame: the driver's. X right, Y ahead, Z up, metres, rail top 0; the glTF export makes that Godot's X right, Y up,
-Z ahead. A Frame's node has x = right along its board, y = up it, z = out of it towards the driver.
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Vector, Matrix
from mathutils.geometry import delaunay_2d_cdt
from math import sin, cos, pi, radians

FONT = os.path.join(bpy.utils.resource_path('LOCAL'), 'datafiles', 'fonts', 'Inter.woff2')  # SIL Open Font Licence


def lin(code):
    """'#rrggbb' as linear light."""
    c = [int(code.lstrip('#')[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c)


# --- the drawn sheet -------------------------------------------------------------------

class Sheet:
    """Rectangles on one square picture, each drawn in millimetres about its own middle."""
    def __init__(self, size=4096, ground=(.016, .018, .018)):
        self.size, self.ground = size, ground
        self.scene = bpy.data.scenes.new('sheet')
        self.rects = {}; self.mats = {}
        self.x = self.y = self.row = 0
        self.font = bpy.data.fonts.load(FONT)
        self.cur = None; self.z = 0.0

    def rect(self, name, w, h, px, colour):
        """w x h millimetres at px pixels a millimetre, filled with a colour; the drawing that follows goes in it."""
        pw, ph = int(math.ceil(w * px)), int(math.ceil(h * px))
        if self.x + pw + 8 > self.size: self.x = 0; self.y += self.row + 8; self.row = 0
        assert self.y + ph + 8 <= self.size, 'sheet full at ' + name
        self.rects[name] = (self.x + 4, self.y + 4, pw, ph, w, h)
        self.cur = (self.x + 4 + pw * .5, self.size - (self.y + 4 + ph * .5), px)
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

    def at(self, x, y): return (self.cur[0] + x * self.cur[2], self.cur[1] + y * self.cur[2])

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
        self.poly([(x + a, y + b) for a, b in rounded(w, h, r)], colour)

    def edge(self, w, h, line, colour, inner, r=0.0, x=0.0, y=0.0):
        """A frame line round a box."""
        self.box(x, y, w, h, colour, r); self.box(x, y, w - 2 * line, h - 2 * line, inner, max(0.0, r - line))

    def text(self, s, x, y, h, colour, align='CENTER', turn=0.0, bold=.018, wide=.86, most=0.0):
        """Capitals h millimetres high, their middle at y; `most`: never wider than this."""
        self.z += .01
        c = bpy.data.curves.new('t', 'FONT'); c.font = self.font; c.body = s; c.align_x = align; c.align_y = 'BOTTOM_BASELINE'
        c.size = h * self.cur[2] / .727; c.offset = bold * c.size * .5; c.resolution_u = 6; c.fill_mode = 'FRONT'
        c.materials.append(self.mat(colour))
        o = bpy.data.objects.new('t', c); a = radians(turn)
        px, py = self.at(x + sin(a) * h * .5, y - cos(a) * h * .5)
        self.scene.collection.objects.link(o)
        if most:
            self.scene.view_layers[0].update(); full = o.dimensions.x / self.cur[2]
            if full * wide > most: wide = most / full
        o.location = (px, py, self.z); o.rotation_euler.z = a; o.scale = (wide, 1, 1)

    def ticks(self, cx, cy, r, a0, a1, n, big, mid, sizes, widths, colour):
        """Strokes inwards from r, from a0 to a1 degrees clockwise from the top."""
        for i in range(n + 1):
            a = radians(a0 + (a1 - a0) * i / n); k = 0 if i % big == 0 else 1 if mid and i % mid == 0 else 2; q = r - sizes[k]
            self.line(cx + q * sin(a), cy + q * cos(a), cx + r * sin(a), cy + r * cos(a), widths[k], colour)

    def uv(self, name, a, b):
        """a, b in 0..1 of the rectangle, from its lower left."""
        x, y, w, h = self.rects[name][:4]
        return ((x + a * w) / self.size, 1 - (y + (1 - b) * h) / self.size)

    def render(self, path, fast=False):
        s = self.scene; size = self.size
        cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = size; cam.clip_end = 1000
        o = bpy.data.objects.new('c', cam); o.location = (size / 2, size / 2, 500); s.collection.objects.link(o); s.camera = o
        s.render.engine = 'CYCLES'; s.cycles.samples = 4 if fast else 24; s.cycles.use_denoising = False; s.cycles.max_bounces = 0
        s.cycles.device = 'CPU'; s.cycles.pixel_filter_type = 'BOX'; s.cycles.filter_width = 1.0
        s.view_settings.view_transform = 'Standard'; s.view_settings.look = 'None'
        s.world = bpy.data.worlds.new('w'); s.world.use_nodes = True; s.world.node_tree.nodes['Background'].inputs[0].default_value = (*self.ground, 1)
        s.render.resolution_x = s.render.resolution_y = size; s.render.resolution_percentage = 100
        s.render.dither_intensity = 0; s.render.image_settings.compression = 100; s.render.image_settings.file_format = 'PNG'
        s.render.image_settings.color_mode = 'RGB'; s.render.filepath = path
        bpy.ops.render.render(write_still=True, scene=s.name)


TALLY = "--tally" in sys.argv
S = None          # the sheet in use: `kit.S = kit.Sheet()`


# --- places ----------------------------------------------------------------------------

def rounded(w, h, r, x=0.0, y=0.0, n=6):
    """A rectangle with round corners about (x, y), anticlockwise from the right."""
    r = min(r, w / 2 - 1e-5, h / 2 - 1e-5); out = []
    for cx, cy, s in [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)]:
        for j in range(n + 1): a = radians(s + 90.0 * j / n); out.append((x + cx + r * cos(a), y + cy + r * sin(a)))
    return out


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


def lying(x, y, z, turn=0.0): return Frame((x, y, z), (1, 0, 0), (0, 1, 0)).sub(turn=turn)     # up = ahead, out = upwards


# --- colours and finishes --------------------------------------------------------------

PALETTE = {}        # name -> (linear colour, finish)
FINISH = {}         # name -> dict(rough, metal, sheet, glow, alpha, tint)
def paint(name, colour, finish='paint'): PALETTE[name] = (lin(colour) if isinstance(colour, str) else colour, finish)
def finish(name, rough=.5, metal=0.0, sheet=False, glow=None, alpha=1.0): FINISH[name] = dict(rough=rough, metal=metal, sheet=sheet, glow=glow, alpha=alpha)


def materials(prefix, sheet):
    """One material for each finish in use. The colour is the vertex colour; a sheet's picture is multiplied by it."""
    out = {}
    for name in {PALETTE[c][1] for p in Part.all for c in p.names}:
        k = FINISH[name]; m = bpy.data.materials.new(prefix + name); m.use_nodes = True; m.use_backface_culling = True
        t = m.node_tree; p = t.nodes['Principled BSDF']; p.inputs['Roughness'].default_value = k['rough']; p.inputs['Metallic'].default_value = k['metal']
        colour = t.nodes.new('ShaderNodeVertexColor'); colour.layer_name = 'Shade'
        if k['sheet']:
            i = t.nodes.new('ShaderNodeTexImage'); i.image = sheet
            x = t.nodes.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs[0].default_value = 1.0
            t.links.new(i.outputs[0], x.inputs[6]); t.links.new(colour.outputs[0], x.inputs[7]); t.links.new(x.outputs[2], p.inputs['Base Color'])
            if k['glow']:             # the picture lit from behind, in the colour of its lamp
                y = t.nodes.new('ShaderNodeMix'); y.data_type = 'RGBA'; y.blend_type = 'MULTIPLY'; y.inputs[0].default_value = 1.0
                t.links.new(i.outputs[0], y.inputs[6]); y.inputs[7].default_value = (*k['glow'], 1)
                t.links.new(y.outputs[2], p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value = 1.0
        else:
            t.links.new(colour.outputs[0], p.inputs['Base Color'])
            if k['glow']: p.inputs['Emission Color'].default_value = (*k['glow'], 1); p.inputs['Emission Strength'].default_value = 1.0
        if k['alpha'] < 1: p.inputs['Alpha'].default_value = k['alpha']; m.surface_render_method = 'BLENDED'
        out[name] = m
    return out


# --- solid parts -----------------------------------------------------------------------

class Part:
    """One node: a mesh in the vehicle's frame, or, with a frame of its own, about that (a part that moves)."""
    all = []
    def __init__(self, name, frame=None):
        self.name, self.frame = name, frame
        self.v, self.f, self.m, self.uv, self.smooth, self.names = [], [], [], [], [], []
        Part.all.append(self)

    tally = {}
    def triangles(self): return sum(len(f) - 2 for f in self.f)

    def add(self, verts, faces, mat, uvs=None, smooth=False):
        b = len(self.v); self.v += [Vector(p) for p in verts]
        assert mat in PALETTE, mat
        if mat not in self.names: self.names.append(mat)
        k = self.names.index(mat)
        if TALLY:             # which line of the builder the triangles come from
            at = sys._getframe(1)
            while at.f_code.co_filename == __file__: at = at.f_back
            Part.tally[at.f_lineno] = Part.tally.get(at.f_lineno, 0) + sum(len(q) - 2 for q in faces)
        for f in faces:
            self.f.append(tuple(b + i for i in f)); self.m.append(k); self.smooth.append(smooth)
            self.uv.append([uvs[i] for i in f] if uvs else [(0, 0)] * len(f))

    def from_bm(self, bm, mat, smooth=True):
        bm.verts.index_update(); self.add([v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces], mat, None, smooth); bm.free()

    def block(self, fr, w, h, d, mat, bevel=.002, seg=2, at=0.0):
        """w right, h up, d deep; its back at `at` above the frame's face."""
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts: c = v.co.copy(); v.co = fr.p(c.x * w, c.y * h, at + (c.z + .5) * d)
        bm.normal_update()      # (the bevel looks at them)
        if bevel > 0: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, w * .45, h * .45, d * .45), segments=seg, affect='EDGES', profile=.5)
        self.from_bm(bm, mat)

    def box(self, lo, hi, mat, bevel=.004, seg=2):
        """A block between two corners of the vehicle."""
        lo, hi = Vector(lo), Vector(hi); m = (lo + hi) / 2
        self.block(Frame((m.x, m.y, lo.z), (1, 0, 0), (0, 1, 0)), hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, mat, bevel, seg)

    def slab(self, fr, loop, h0, h1, mat, bevel=.0012, face=None, rect=None):
        """A flat piece with the outline `loop` (metres in the frame), its edge broken; `face`: the colour of its
        front; `rect`: its front is that drawing, about the frame's middle."""
        cx = sum(p[0] for p in loop) / len(loop); cy = sum(p[1] for p in loop) / len(loop)
        w = max(p[0] for p in loop) - min(p[0] for p in loop); h = max(p[1] for p in loop) - min(p[1] for p in loop)
        sx, sy = 1 - 2 * bevel / w, 1 - 2 * bevel / h
        top = [(cx + (x - cx) * sx, cy + (y - cy) * sy) for x, y in loop]
        self.loft([[fr.p(x, y, h0) for x, y in loop], [fr.p(x, y, h1 - bevel) for x, y in loop], [fr.p(x, y, h1) for x, y in top]], mat)
        uvs = None
        if rect: rw, rh = S.rects[rect][4] * .001, S.rects[rect][5] * .001; uvs = [S.uv(rect, .5 + x / rw, .5 + y / rh) for x, y in top]
        self.add([fr.p(x, y, h1) for x, y in top], [tuple(range(len(top)))], face or mat, uvs)

    def loft(self, rings, mat, closed=True, smooth=True, flip=False):
        """Between rows of points of the same number: anticlockwise as seen from the last row's side."""
        n = len(rings[0]); v = [p for r in rings for p in r]; f = []
        for k in range(len(rings) - 1):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n; q = (k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i)
                f.append(q[::-1] if flip else q)
        self.add(v, f, mat, None, smooth)

    def panel(self, at, outline, holes, mat, cell=.10, flip=False, rect=None):
        """A sheet with holes: `at`(u, v) gives the place; outline and holes are loops in u, v. Cut into cells of
        about `cell`, so that the shade in its corners has somewhere to sit. Seen anticlockwise."""
        loops = [outline] + list(holes)
        def fine(loop):
            out = []
            for a, b in zip(loop, loop[1:] + loop[:1]):
                n = max(1, round(math.dist(a, b) / cell)); out += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n)]
            return out
        loops = [fine(l) for l in loops]; pts, edges = [], []
        for l in loops: b = len(pts); pts += l; edges += [(b + i, b + (i + 1) % len(l)) for i in range(len(l))]
        def within(p, loop):
            c = False
            for a, b in zip(loop, loop[1:] + loop[:1]):
                if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]: c = not c
            return c
        ring = list(pts); lo = [min(p[i] for p in outline) for i in (0, 1)]; hi = [max(p[i] for p in outline) for i in (0, 1)]
        nx, ny = max(1, round((hi[0] - lo[0]) / cell)), max(1, round((hi[1] - lo[1]) / cell))
        for j in range(1, ny):
            for i in range(1, nx):
                p = (lo[0] + (hi[0] - lo[0]) * i / nx, lo[1] + (hi[1] - lo[1]) * j / ny)
                if within(p, loops[0]) and not any(within(p, h) for h in loops[1:]) and min(math.dist(p, q) for q in ring) > cell * .4: pts.append(p)
        v, _, f, *_ = delaunay_2d_cdt([Vector(p) for p in pts], edges, [], 0, 1e-6)
        keep = []
        for t in f:
            c = sum((v[i] for i in t), Vector((0, 0))) / len(t)
            if within(c, loops[0]) and not any(within(c, h) for h in loops[1:]):
                a, b, d = (v[i] for i in t[:3]); left = (b - a).cross(d - a) > 0
                keep.append(tuple(t) if left != flip else tuple(t)[::-1])
        uvs = None
        if rect: uvs = [S.uv(rect, (p.x - lo[0]) / (hi[0] - lo[0]), (p.y - lo[1]) / (hi[1] - lo[1])) for p in v]
        self.add([at(p.x, p.y) for p in v], keep, mat, uvs, True)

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
        v, f = [], []; rows = len(profile)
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
        self.lathe(lying(*c), [(r * sin(pi * k / rows), -r * cos(pi * k / rows)) for k in range(rows + 1)], mat, n)

    def rod(self, a, b, r0, r1, mat, n=20):
        a, b = Vector(a), Vector(b); d = (b - a).normalized(); s = d.orthogonal().normalized()
        self.lathe(Frame(a, s, d.cross(s)), [(r0, 0), (r1, (b - a).length)], mat, n)

    def tube(self, points, r, mat, n=10, caps=True, closed=False):
        """A round bar along points."""
        p = [Vector(q) for q in points]; rings = []; s = None
        for i in range(len(p)):
            a = p[i - 1] if i or closed else p[0]; b = p[(i + 1) % len(p)] if i + 1 < len(p) or closed else p[-1]
            d = (b - a).normalized(); s = d.orthogonal().normalized() if s is None else (s - d * s.dot(d)).normalized(); t = d.cross(s)
            rings.append([p[i] + s * r * cos(2 * pi * k / n) + t * r * sin(2 * pi * k / n) for k in range(n)])
        if closed: rings.append(rings[0])
        self.loft(rings, mat)
        if caps and not closed: self.add(rings[0], [tuple(range(n))[::-1]], mat); self.add(rings[-1], [tuple(range(n))], mat)

    def bent(self, points, r, mat, n=10, round_=.03, caps=True):
        """A round bar with its corners bent round."""
        p = [Vector(q) for q in points]; out = [p[0]]
        for a, k, b in zip(p, p[1:], p[2:]):
            u, v = k + (a - k).normalized() * min(round_, (a - k).length * .45), k + (b - k).normalized() * min(round_, (b - k).length * .45)
            out += [u.lerp(k, t).lerp(k.lerp(v, t), t) for t in (0, .25, .5, .75, 1)]
        self.tube(out + [p[-1]], r, mat, n, caps)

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
        pts = [(0, 0)] + [(r * cos(2 * pi * i / n), r * sin(2 * pi * i / n)) for i in range(n)]
        self.add([fr.p(x, y, at) for x, y in pts], [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)], mat, [S.uv(rect, .5 + x / w, .5 + (y + dy) / h) for x, y in pts])

    # The small things every board has.
    def screw(self, fr, r=.0042, turn=30.0, mat='nickel', slot='dark'):
        self.lathe(fr, [(r, 0), (r * .86, .0019), (r * .5, .0024)], mat, 8)
        s = fr.sub(turn=turn); w, h = r * .82, r * .13
        self.add([s.p(-w, -h, .00245), s.p(w, -h, .00245), s.p(w, h, .00245), s.p(-w, h, .00245)], [(0, 1, 2, 3)], slot)

    def hexagon(self, fr, r=.006, h=.004, mat='nickel'):
        self.lathe(fr, [(r * 1.25, 0), (r * 1.25, .0008), (r, .0009)], mat, 16, False); self.lathe(fr, [(r, .0008), (r, h * .85), (r * .86, h)], mat, 6)

    def button(self, fr, colour, r=.0110, ring='steel', n=20):
        """A lit push button or lamp: a flat coloured disc in a bright ring."""
        self.bezel(fr, r, ring, n); self.cap(fr, colour, r, n)

    def bezel(self, fr, r=.0110, ring='steel', n=20):
        self.lathe(fr, [(r * 1.34, 0), (r * 1.31, .0058), (r * 1.06, .0072), (r * 1.0, .0050)], ring, n, False)

    def cap(self, fr, colour, r=.0110, n=20):
        self.lathe(fr, [(r, .0044), (r * .98, .0062), (r * .86, .0074)], colour, n)


def needle(q, fr, length, mat, tail=.012, wide=.0032, hub=.0052, up=0.0, rest=0.0, tip=0.0):
    """Drawn at `rest` degrees anticlockwise from the top, in the part q."""
    g = fr.sub(turn=rest)
    q.add([g.p(-wide * .5, -tail, up), g.p(wide * .5, -tail, up), g.p(wide * .55, length * .55, up), g.p(tip * .5, length, up), g.p(-tip * .5, length + 1e-5, up), g.p(-wide * .55, length * .55, up)], [(0, 1, 2, 3, 4, 5)], mat)
    q.lathe(g, [(hub, up - .0010), (hub, up + .0018), (hub * .7, up + .0030)], mat, 20)


# --- into the scene, shade, export -----------------------------------------------------

def specks():
    """Godot 4.7 leaves the vertex colours of a mesh's first surface out, unless its material is a later surface somewhere else. Where a
    material is only ever the first, an unseen speck of another goes before it."""
    kinds = {p: list(dict.fromkeys(PALETTE[c][1] for c in p.names)) for p in Part.all}
    later = {k for q in kinds.values() for k in q[1:]}
    for p, q in kinds.items():
        if not q or q[0] in later or p.name.startswith(('Glass', 'Screen')): continue
        other = 'black' if PALETTE['black'][1] != q[0] else 'dark'; c = p.v[0]; b = len(p.v); names = [other] + [n for n in p.names if n != other]
        p.m = [names.index(p.names[m]) for m in p.m] + [0]; p.names[:] = names; p.v += [c, c + Vector((.0004, 0, 0)), c + Vector((0, 0, .0004))]
        p.f.append((b, b + 1, b + 2)); p.uv.append([(0, 0)] * 3); p.smooth.append(False); later.update(q)


def build(prefix, sheet_picture, rays=160, reach=.30, floor=.18, extra=None, grime=None):
    """Every Part as an object. Occlusion and `grime`(point, normal) go into the vertex colours; `extra`: (verts, faces) of
    the vehicle that also shade. Parts named Glass or Screen are left bright, moving ones never dark."""
    from mathutils.bvhtree import BVHTree
    specks()
    mats = materials(prefix, sheet_picture); scene = bpy.context.scene; objects = []
    v, f = ([Vector(p) for p in extra[0]], [tuple(q) for q in extra[1]]) if extra else ([], [])
    for p in Part.all:
        if p.name.startswith(('Glass', 'Screen')): continue
        b = len(v); v += p.v; f += [tuple(b + k for k in q) for q in p.f]
    tree = BVHTree.FromPolygons(v, f); rng = random.Random(7)
    dirs = [Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized() for _ in range(rays)]
    for part in Part.all:
        world = part.frame.matrix() if part.frame else Matrix.Identity(4); inv = world.inverted()
        used = []
        for c in part.names:
            if PALETTE[c][1] not in used: used.append(PALETTE[c][1])
        me = bpy.data.meshes.new(part.name); me.from_pydata([inv @ p for p in part.v], [], part.f)
        for k in used: me.materials.append(mats[k])
        uv = me.uv_layers.new(name='UVMap'); col = me.color_attributes.new('Shade', 'BYTE_COLOR', 'CORNER')
        for p, m, s, cs in zip(me.polygons, part.m, part.smooth, part.uv):
            p.material_index = used.index(PALETTE[part.names[m]][1]); p.use_smooth = s
            for k, li in enumerate(p.loop_indices): uv.data[li].uv = cs[k]
        me.set_sharp_from_angle(angle=radians(38))
        plain = part.name.startswith(('Glass', 'Screen')); m3 = world.to_3x3(); seen = {}; normals = me.corner_normals
        for p, m in zip(me.polygons, part.m):
            colour, kind = PALETTE[part.names[m]]
            for li in p.loop_indices:
                vi = me.loops[li].vertex_index; n = (m3 @ normals[li].vector).normalized(); key = (vi, round(n.x, 2), round(n.y, 2), round(n.z, 2))
                if plain: k = 1.0
                else:
                    if key not in seen:
                        q = part.v[vi] + n * .0008; free = total = 0.0
                        for d in dirs:
                            w = d.dot(n)
                            if w <= .02: continue
                            total += w; hit = tree.ray_cast(q, d, reach); free += w if hit[0] is None else w * min(1.0, hit[3] / reach) ** .7
                        seen[key] = free / max(total, 1e-6)
                    k = max(.62 if kind.startswith('face') else .45 if part.frame else floor, seen[key])      # a dial or a part that moves is never left dark
                    if grime and not part.frame: k *= grime(part.v[vi], n)
                col.data[li].color = (colour[0] * k, colour[1] * k, colour[2] * k, 1)
        me.validate(); o = bpy.data.objects.new(part.name, me); o.matrix_world = world; scene.collection.objects.link(o); objects.append(o)
    bpy.context.view_layer.update()
    return objects


def export(path):
    for sc in list(bpy.data.scenes):
        if sc.name == 'sheet': bpy.data.scenes.remove(sc)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True, export_apply=False, export_animations=False, use_active_scene=True,
        export_vertex_color='MATERIAL', export_image_format='AUTO', export_cameras=False, export_lights=False, export_tangents=False)


# --- looking at it, and the vehicle's shell ---------------------------------------------

def outside(shell, middle, points, slack=.012):
    """The points that lie well inside or beyond the vehicle's wall (4.5 cm thick): `shell` is a BVHTree of its body in this frame, `middle` a
    place inside from which the whole room can be seen."""
    out = []
    for p in points:
        d = p - middle; hit = shell.ray_cast(middle, d.normalized(), d.length)
        if hit[0] is not None and hit[3] < d.length - slack: out.append((p, d.length - hit[3]))
    return out
