"""The closed verge (docs/ground-as-it-is.md): plants modelled leaf by leaf and photographed.

Everything is one ribbon leaf (a curved, folded strip with a width profile), so a creeper, a
fern, a grass tussock and a layer of fallen leaves are lists of the same thing. Two jobs:

  carpets  tileable views from straight above (3.2 m square, the mesh is drawn 3 x 3 so
           it wraps): leaf (creepers and broad weeds), grass, litter (fallen leaves on earth).
           <name>_col.png  rgb the leaves' own colour with the shade between them, a the height
           <name>_nor.png  tangent normal
  sprigs   4 x 4 cells seen from the side, each a whole plant with air round it:
           sprigs_col.png (a cover), sprigs_nor.png

  blender --background --factory-startup --python tools/blender/scenery_carpet.py -- \
      --out=<folder> [--only=leaf,grass,litter,sprigs] [--size=2048] [--samples=24]
      --out=<folder> --level=leaf      only level() the finished picture there (once: a new one is levelled already)
No photographs and no downloads: made here (gj94), CC0.
"""
import bpy, sys, os, math
import numpy as np

ARGS = {}
for a in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []:
    k, _, v = a.lstrip("-").partition("=")
    ARGS[k] = v
OUT = os.path.abspath(ARGS.get("out", "assets/textures/carpet"))
SIZE = int(ARGS.get("size", 2048))
SAMPLES = int(ARGS.get("samples", 24))
ONLY = ARGS.get("only", "leaf,grass,litter,sprigs").split(",")
TILE = 3.2

# --- the one ribbon leaf ------------------------------------------------------------------
N = 9  # stations along a leaf
T = np.linspace(0, 1, N)
PROFILES = np.array([
    np.interp(T, [0, .08, .3, .7, 1], [.35, .8, 1, .7, .02]),             # 0 grass blade
    np.interp(T, [0, .06, .2, .35, .6, .85, 1], [.25, .82, 1, .96, .62, .22, .0]),  # 1 heart (Mikania)
    np.interp(T, [0, .1, .3, .5, .75, .92, 1], [.1, .5, .92, 1, .72, .3, .0]),      # 2 ovate
    np.interp(T, [0, .15, .4, .7, 1], [.1, .7, 1, .7, .0]),               # 3 lance
    np.full(N, 1.0),                                                       # 4 stem
    np.interp(T, [0, .05, .3, .6, .9, 1], [.6, .95, 1, .85, .35, .0]),    # 5 taro shield
    np.interp(T, [0, .1, .5, .9, 1], [.7, .9, 1, .8, .3]),                # 6 pinna, seed head
])


class Leaves:
    def __init__(self):
        self.rows = []

    def add(self, base, az, el, bend, length, width, prof, col, fold=.25, roll=0.0, kind=0.0):
        """Arrays or scalars, broadcast to n leaves. el and bend in radians: the elevation at the
        foot and how far it falls to the tip. kind 0 a veined leaf, 1 a blade, 2 bark."""
        base = np.atleast_2d(np.asarray(base, float))
        n = max([len(base)] + [np.size(x) if np.ndim(x) else 1 for x in (az, el, bend, length, width, fold, roll, prof)])
        f = lambda x: np.broadcast_to(np.asarray(x, float), (n,))
        self.rows.append(dict(base=np.broadcast_to(base, (n, 3)), az=f(az), el=f(el), bend=f(bend), length=f(length),
                              width=f(width), prof=f(prof).astype(int), col=np.broadcast_to(np.asarray(col, float), (n, 3)),
                              fold=f(fold), roll=f(roll), kind=f(kind)))
        return self

    def tips(self):
        return None

    def mesh(self, name, seed=1):
        r = np.random.default_rng(seed)
        R = {k: np.concatenate([x[k] for x in self.rows]) for k in self.rows[0]}
        n = len(R["az"])
        el = R["el"][:, None] - R["bend"][:, None] * T[None, :]
        step = R["length"][:, None] / (N - 1)
        ca, sa = np.cos(R["az"]), np.sin(R["az"])
        run = np.cos(el) * step
        rise = np.sin(el) * step
        run = np.concatenate([np.zeros((n, 1)), np.cumsum(run[:, :-1], 1)], 1)
        rise = np.concatenate([np.zeros((n, 1)), np.cumsum(rise[:, :-1], 1)], 1)
        mid = R["base"][:, None, :] + np.stack([run * ca[:, None], run * sa[:, None], rise], -1)
        along = np.stack([np.cos(el) * ca[:, None], np.cos(el) * sa[:, None], np.sin(el)], -1)
        side = np.stack([-sa, ca, np.zeros(n)], -1)[:, None, :] * np.ones((1, N, 1))
        up = np.cross(along, side)
        cr, sr = np.cos(R["roll"])[:, None, None], np.sin(R["roll"])[:, None, None]
        side, up = side * cr + up * sr, up * cr - side * sr
        w = (PROFILES[R["prof"]] * R["width"][:, None] * .5)[..., None]
        lift = up * w * R["fold"][:, None, None]
        verts = np.stack([mid + side * w + lift, mid, mid - side * w + lift], 2)  # n,N,3,3
        v = verts.reshape(-1, 3)
        base = (np.arange(n) * N * 3)[:, None, None, None]
        i = np.arange(N - 1)[None, :, None, None]
        j = np.arange(2)[None, None, :, None]
        a = base + i * 3 + j
        faces = np.concatenate([a, a + 1, a + 4, a + 3], -1).reshape(-1, 4)
        me = bpy.data.meshes.new(name)
        me.vertices.add(len(v)); me.vertices.foreach_set("co", v.astype(np.float32).ravel())
        me.loops.add(len(faces) * 4); me.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
        me.polygons.add(len(faces))
        me.polygons.foreach_set("loop_start", np.arange(0, len(faces) * 4, 4, dtype=np.int32))
        me.update(calc_edges=True)
        # u along, v across (-1..1), kind; the leaf's colour and a number of its own.
        t = np.broadcast_to(T[None, :, None], (n, N, 3)).ravel()
        s = np.broadcast_to(np.array([1.0, 0.0, -1.0])[None, None, :], (n, N, 3)).ravel()
        k = np.broadcast_to(R["kind"][:, None, None], (n, N, 3)).ravel()
        at = me.attributes.new("leaf", "FLOAT_VECTOR", "POINT")
        at.data.foreach_set("vector", np.stack([t, s, k], -1).astype(np.float32).ravel())
        c = np.repeat(R["col"] * r.uniform(.82, 1.18, (n, 1)), N * 3, 0)
        at = me.attributes.new("tone", "FLOAT_VECTOR", "POINT")
        at.data.foreach_set("vector", c.astype(np.float32).ravel())
        me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
        me.materials.append(MAT)
        return me


# --- material: one emission, switched between what is photographed -----------------------
def material():
    m = bpy.data.materials.new("photo"); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    N_ = nt.nodes.new; L = nt.links.new
    out = N_("ShaderNodeOutputMaterial"); em = N_("ShaderNodeEmission"); L(em.outputs[0], out.inputs[0])
    leaf = N_("ShaderNodeAttribute"); leaf.attribute_name = "leaf"
    tone = N_("ShaderNodeAttribute"); tone.attribute_name = "tone"
    sep = N_("ShaderNodeSeparateXYZ"); L(leaf.outputs["Vector"], sep.inputs[0])

    def math_(op, a, b=None, c=None):
        n = N_("ShaderNodeMath"); n.operation = op
        for i, x in enumerate((a, b, c)):
            if x is None: continue
            if isinstance(x, (int, float)): n.inputs[i].default_value = x
            else: L(x, n.inputs[i])
        return n.outputs[0]
    t, s, k = sep.outputs
    across = math_("ABSOLUTE", s)
    veined = math_("LESS_THAN", k, .5)
    rib = math_("SUBTRACT", 1.0, math_("MINIMUM", math_("MULTIPLY", across, 9.0), 1.0))
    # Side veins run forward from the midrib.
    ph = math_("SUBTRACT", math_("MULTIPLY", t, 44.0), math_("MULTIPLY", across, 13.0))
    vein = math_("MULTIPLY", math_("POWER", math_("ABSOLUTE", math_("SINE", ph)), 14.0), .35)
    pale = math_("MULTIPLY", math_("MAXIMUM", math_("MULTIPLY", rib, .55), vein), veined)
    blade = math_("MULTIPLY", math_("MULTIPLY", rib, .35), math_("COMPARE", k, 1.0, .1))
    pale = math_("ADD", pale, blade)
    noise = N_("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value = 38.0
    mott = math_("ADD", .84, math_("MULTIPLY", noise.outputs[0], .32))
    base = N_("ShaderNodeVectorMath"); base.operation = "SCALE"; L(tone.outputs["Vector"], base.inputs[0]); L(mott, base.inputs["Scale"])
    mix = N_("ShaderNodeMix"); mix.data_type = "RGBA"; L(pale, mix.inputs["Factor"])
    L(base.outputs[0], mix.inputs["A"])
    light = N_("ShaderNodeVectorMath"); light.operation = "MULTIPLY_ADD"
    L(base.outputs[0], light.inputs[0]); light.inputs[1].default_value = (1.35, 1.25, 1.35); light.inputs[2].default_value = (.03, .035, .012)
    L(light.outputs[0], mix.inputs["B"])
    ao = N_("ShaderNodeAmbientOcclusion"); ao.samples = 8; ao.inputs["Distance"].default_value = .16
    occ = math_("ADD", .22, math_("MULTIPLY", math_("POWER", ao.outputs["AO"], 1.25), .86))
    shaded = N_("ShaderNodeVectorMath"); shaded.operation = "SCALE"; L(mix.outputs["Result"], shaded.inputs[0]); L(occ, shaded.inputs["Scale"])
    # Normals towards the eye on both faces, in the picture's axes.
    geo = N_("ShaderNodeNewGeometry")
    vt = N_("ShaderNodeVectorTransform"); vt.vector_type = "NORMAL"; vt.convert_from = "WORLD"; vt.convert_to = "CAMERA"
    L(geo.outputs["Normal"], vt.inputs[0])
    enc = N_("ShaderNodeVectorMath"); enc.operation = "MULTIPLY_ADD"; L(vt.outputs[0], enc.inputs[0])
    enc.inputs[1].default_value = (.5, .5, -.5); enc.inputs[2].default_value = (.5, .5, .5)
    pos = N_("ShaderNodeSeparateXYZ"); L(geo.outputs["Position"], pos.inputs[0])
    hi = math_("MULTIPLY", math_("ADD", pos.outputs[2], .02), 1 / .34)
    comb = N_("ShaderNodeCombineXYZ")
    for i in range(3): L(hi, comb.inputs[i])
    m["dummy"] = 1
    PASS.update(col=shaded.outputs[0], nor=enc.outputs[0], hgt=comb.outputs[0], em=em, nt=nt)
    return m


PASS = {}
MAT = material()


def show(kind):
    PASS["nt"].links.new(PASS[kind], PASS["em"].inputs[0])


def setup(res, ortho, loc, rot, transparent):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.samples = SAMPLES; sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 0; sc.cycles.pixel_filter_type = "BLACKMAN_HARRIS"
    sc.render.resolution_x = res[0]; sc.render.resolution_y = res[1]; sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = "Raw"; sc.render.film_transparent = transparent
    sc.render.image_settings.file_format = "OPEN_EXR"; sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "16"
    cam = bpy.data.objects.get("cam")
    if cam is None:
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"; cam.data.ortho_scale = ortho; cam.data.clip_end = 100
    cam.location = loc; cam.rotation_euler = rot
    sc.camera = cam
    if sc.world is None: sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0, 0, 0, 1)
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"; prefs.get_devices()
        for d in prefs.devices: d.use = d.type == "OPTIX"
        sc.cycles.device = "GPU"
    except Exception as e:
        print("CPU", e)


def shoot(kind):
    show(kind)
    path = os.path.join(bpy.app.tempdir, kind + ".exr")
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(path); im.colorspace_settings.name = "Non-Color"
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(a)
    a = a.reshape(im.size[1], im.size[0], 4).copy(); bpy.data.images.remove(im)
    return a


def save(name, a, srgb):
    a = np.clip(a, 0, 1)
    if srgb:
        c = a[..., :3]
        a = np.concatenate([np.where(c <= .0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 1e-9), 1 / 2.4) - .055), a[..., 3:]], -1)
    h, w, n = a.shape
    if n == 3: a = np.concatenate([a, np.ones((h, w, 1))], -1)
    im = bpy.data.images.new(name, w, h, alpha=True, float_buffer=False)
    im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(a.astype(np.float32).ravel())
    im.filepath_raw = os.path.join(OUT, name + ".png"); im.file_format = "PNG"; im.save()
    bpy.data.images.remove(im)
    print("CARPET wrote", name, w, h, "mean", a[..., :3].mean((0, 1)), "alpha", a[..., 3].mean())


# --- what grows -----------------------------------------------------------------------------
YOUNG = np.array([.150, .275, .048])
LEAF = np.array([.088, .190, .036])
DEEP = np.array([.048, .115, .028])
GRASS = np.array([.120, .215, .040])
GRASS2 = np.array([.090, .165, .036])
STRAW = np.array([.34, .275, .135])
BROWN = np.array([.150, .092, .048])
STEM = np.array([.105, .110, .040])
RUSSET = np.array([.23, .125, .055])


def mixcol(r, n, *cols, w=None):
    c = np.stack(cols); k = r.choice(len(cols), n, p=w)
    out = c[k] * (1 + r.normal(0, .07, (n, 3)))
    return np.clip(out, .004, 1)


def creeper(L, r, start, runs, length, size, h0=.02, h1=.2, prof=1, cols=(LEAF, YOUNG, DEEP), w=(.5, .34, .16), node=.07):
    """Runners that wander over the ground (or over what is below), a pair of leaves at every node."""
    for q in range(runs):
        p = np.array(start(r), float); a = r.uniform(0, 2 * np.pi); z = r.uniform(h0, h1)
        n = max(3, int(length * r.uniform(.6, 1.3) / node)); pts = []
        for i in range(n):
            pts.append((p[0], p[1], max(.004, z)))
            a += r.normal(0, .28); p[:2] += np.array([math.cos(a), math.sin(a)]) * node; z += r.normal(0, .018); z = min(max(z, h0), h1)
        pts = np.array(pts)
        d = np.diff(pts, axis=0); ln = np.linalg.norm(d, axis=1)
        L.add(pts[:-1], np.arctan2(d[:, 1], d[:, 0]), np.arcsin(d[:, 2] / ln), 0, ln * 1.1, .005, 4, STEM, 0, 0, 2)
        for s in (-1, 1):
            m = len(pts); grow = np.interp(np.arange(m), [0, m * .7, m - 1], [1, .95, .35])
            az = np.concatenate([np.arctan2(d[:, 1], d[:, 0]), [a]]) + s * r.uniform(.7, 1.5, m)
            stalk = size * .5
            b = pts + np.stack([np.cos(az) * stalk, np.sin(az) * stalk, np.full(m, stalk * .5)], -1)
            L.add(b, az, r.uniform(.0, .55, m), r.uniform(.2, .9, m), size * grow * r.uniform(.8, 1.25, m),
                  size * grow * r.uniform(.7, .95, m), prof, mixcol(r, m, *cols, w=w), r.uniform(.05, .35, m), r.normal(0, .3, m))


def weed(L, r, at, height, size, pairs, cols, w, prof=2, lean=.25, flowers=None, wide=.5):
    """An upright weed: a stem with opposite leaves, larger in its middle."""
    az0 = r.uniform(0, 6.28); el = np.pi / 2 - abs(r.normal(0, lean)); dirv = np.array([math.cos(az0) * math.cos(el), math.sin(az0) * math.cos(el), math.sin(el)])
    L.add(at, az0, el, .1, height, .008, 4, STEM, 0, 0, 2)
    for i in range(pairs):
        f = (i + .8) / pairs; q = np.asarray(at) + dirv * height * f; a = i * 1.57 + r.uniform(-.3, .3) + az0
        sz = size * (1.15 - .75 * abs(f - .45) * 1.3)
        for s in (0, np.pi):
            L.add(q, a + s, r.uniform(.1, .7), r.uniform(.5, 1.2), sz * r.uniform(.8, 1.2), sz * wide, prof, mixcol(r, 1, *cols, w=w), .2, r.normal(0, .25))
    for i in range(4):
        L.add(np.asarray(at) + dirv * height, r.uniform(0, 6.28), r.uniform(.4, 1.1), .5, size * .5, size * .22, prof, mixcol(r, 1, YOUNG), .3)
    if flowers is not None:
        L.add(np.tile(np.asarray(at) + dirv * height + [0, 0, .01], (6, 1)), np.arange(6) * 1.047, .35, .2, .012, .008, 2, flowers, 0, 0, 1)


def tussock(L, r, at, n, height, cols, w, spread=.5, width=.009, foot=.05, droop=1.1, dead=.12, seeds=0):
    a = r.uniform(0, 6.28, n); rad = foot * np.sqrt(r.uniform(0, 1, n))
    b = np.asarray(at) + np.stack([np.cos(a) * rad, np.sin(a) * rad, np.zeros(n)], -1)
    az = a + r.normal(0, .7, n); el = np.pi / 2 - np.abs(r.normal(0, spread, n)); h = height * r.uniform(.45, 1.15, n)
    c = mixcol(r, n, *cols, w=w); k = r.uniform(size=n) < dead; c[k] = STRAW * r.uniform(.7, 1.1, (k.sum(), 1))
    L.add(b, az, el, r.uniform(.3, 1.0, n) * droop, h, width * r.uniform(.7, 1.3, n), 0, c, .3, r.normal(0, .5, n), 1)
    for i in range(seeds):
        a1 = r.uniform(0, 6.28); e1 = np.pi / 2 - abs(r.normal(0, .2)); h1 = height * r.uniform(1.1, 1.5)
        L.add(at, a1, e1, .25, h1, .004, 4, STRAW * .8, 0, 0, 2)
        top = np.asarray(at) + np.array([math.cos(a1) * math.cos(e1 - .1), math.sin(a1) * math.cos(e1 - .1), math.sin(e1 - .1)]) * h1 * .97
        m = 14
        L.add(top - np.outer(np.linspace(0, .2 * h1, m), [math.cos(a1) * .15, math.sin(a1) * .15, 1]), r.uniform(0, 6.28, m), r.uniform(.4, 1.1, m), .6,
              .10 * h1 * r.uniform(.5, 1, m), .004, 6, STRAW * [.8, .72, .62], 0, 0, 2)


def fern(L, r, at, n, length, cols=(LEAF, DEEP), w=(.6, .4)):
    for i in range(n):
        az = r.uniform(0, 6.28); el = r.uniform(.75, 1.35); bend = r.uniform(.9, 1.6); l = length * r.uniform(.6, 1.1); c = mixcol(r, 1, *cols, w=w)
        m = 22; tt = np.linspace(.12, .98, m); e = el - bend * tt; dl = l / m
        run = np.cumsum(np.cos(e)) * dl; rise = np.cumsum(np.sin(e)) * dl
        q = np.asarray(at) + np.stack([run * math.cos(az), run * math.sin(az), rise], -1)
        L.add(at, az, el, bend, l, .006, 4, STEM, 0, 0, 2)
        ln = l * .2 * np.sin(np.pi * np.clip(tt * .82 + .16, 0, 1)) ** .8
        for s in (-1, 1):
            L.add(q, az + s * 1.25, e * .4 + .1, .35, ln, l * .036, 3, c * r.uniform(.85, 1.15, (m, 1)), .1)


def taro(L, r, at, n, height, size):
    for i in range(n):
        az = r.uniform(0, 6.28); el = r.uniform(1.0, 1.45); h = height * r.uniform(.6, 1.1)
        L.add(at, az, el, .25, h, .016, 4, LEAF * 1.1, 0, 0, 2)
        top = np.asarray(at) + np.array([math.cos(az) * math.cos(el - .12), math.sin(az) * math.cos(el - .12), math.sin(el - .12)]) * h
        s = size * r.uniform(.7, 1.15)
        L.add(top - np.array([math.cos(az), math.sin(az), 0]) * s * .3, az, r.uniform(-.5, .1), r.uniform(.4, .9), s, s * .78, 5, mixcol(r, 1, LEAF, DEEP, YOUNG, w=[.5, .25, .25]), .18, r.normal(0, .2))


def spray(L, r, at, az, el, length, size, prof, cols, w, twigs=5, wide=.5, flowers=None):
    """A shrub's branch: twigs either side, leaves along them."""
    L.add(at, az, el, .35, length, .011, 4, BROWN, 0, 0, 2)
    for i in range(twigs):
        f = (i + .6) / twigs; e = el - .35 * f
        q = np.asarray(at) + np.array([math.cos(az) * math.cos(e), math.sin(az) * math.cos(e), math.sin(e)]) * length * f
        for s in (-1, 1):
            a = az + s * r.uniform(.4, 1.2); tl = length * .5 * (1.15 - f) + size; te = e + r.uniform(-.35, .45); m = max(3, int(tl / (size * .42)))
            L.add(q, a, te, .3, tl, .006, 4, STEM, 0, 0, 2)
            tt = np.linspace(.15, 1, m)
            b = q + np.outer(tt * tl, [math.cos(a) * math.cos(te - .1), math.sin(a) * math.cos(te - .1), math.sin(te - .1)])
            for s2 in (-1, 1):
                L.add(b, a + s2 * r.uniform(.5, 1.3, m), r.uniform(-.2, .8, m), r.uniform(.3, 1.0, m), size * r.uniform(.7, 1.2, m), size * wide * r.uniform(.8, 1.2, m), prof,
                      mixcol(r, m, *cols, w=w), .2, r.normal(0, .35, m))
            if flowers is not None and r.uniform() < .6:
                L.add(np.tile(b[-1] + [0, 0, .015], (8, 1)) + r.normal(0, .008, (8, 3)), np.arange(8) * .785, .5, .2, .012, .010, 2, flowers[r.integers(len(flowers))], 0, 0, 1)


def ground_plane(col, half=TILE * 1.6):
    me = bpy.data.meshes.new("earth"); n = 193; g = np.linspace(-half, half, n)
    # Repeats every TILE, like the plants.
    X, Y = np.meshgrid(g, g); k = 2 * np.pi / TILE
    Z = sum(a * np.sin(k * (i * X + j * Y) + p) for a, i, j, p in [(.006, 3, 2, 0), (.005, -4, 5, 1), (.004, 7, -3, 2), (.003, 11, 9, 3), (.003, -13, 8, 4)]) - .012
    v = np.stack([X, Y, Z], -1).reshape(-1, 3); i = np.arange(n * n).reshape(n, n)
    f = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    me.from_pydata(v.tolist(), [], f.tolist())
    at = me.attributes.new("leaf", "FLOAT_VECTOR", "POINT"); at.data.foreach_set("vector", np.tile([.5, .5, 2.0], len(v)).astype(np.float32))
    at = me.attributes.new("tone", "FLOAT_VECTOR", "POINT"); at.data.foreach_set("vector", np.tile(col, len(v)).astype(np.float32))
    me.polygons.foreach_set("use_smooth", np.ones(len(f), bool)); me.materials.append(MAT)
    return me


def level(a, strength=.85, sigma=.06):
    """The broad ups and downs of a repeating picture taken out, colour and height (a hollow or a hump in it
    comes back in ranks, every tile, plain to see from above); the leaves keep theirs."""
    h, w = a.shape[:2]
    f2 = (np.fft.fftfreq(h, 1 / h)[:, None] ** 2 + np.fft.fftfreq(w, 1 / w)[None, :] ** 2)
    g = np.exp(-2 * np.pi ** 2 * sigma ** 2 * f2)
    low = np.stack([np.fft.ifft2(np.fft.fft2(a[..., i]) * g).real for i in range(4)], -1); mean = low.mean((0, 1))
    out = a.copy()
    out[..., :3] *= (mean[:3] / np.maximum(low[..., :3], .02)) ** strength
    out[..., 3] -= (low[..., 3] - mean[3]) * strength
    return np.clip(out, 0, 1)


def carpet(name, L, earth):
    for o in list(bpy.data.objects):
        if o.name != "cam": bpy.data.objects.remove(o)
    me = L.mesh(name, 5); sc = bpy.context.scene
    for x in (-1, 0, 1):
        for y in (-1, 0, 1):
            o = bpy.data.objects.new("p", me); o.location = (x * TILE, y * TILE, 0); sc.collection.objects.link(o)
    sc.collection.objects.link(bpy.data.objects.new("earth", ground_plane(earth)))
    setup((SIZE, SIZE), TILE, (0, 0, 5), (0, 0, 0), False)
    col = shoot("col"); hgt = shoot("hgt"); nor = shoot("nor")
    col[..., 3] = hgt[..., 0]
    col = level(col)
    n = nor[..., :3] * 2 - 1; n[..., 2] = np.maximum(n[..., 2], .25); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    save(name + "_col", col, True); save(name + "_nor", n * .5 + .5, False)


def anywhere(r): return (r.uniform(-TILE / 2, TILE / 2), r.uniform(-TILE / 2, TILE / 2), 0)


def lumps(r, k=9):
    c = r.uniform(-TILE / 2, TILE / 2, (k, 2)); s = r.uniform(.25, .6, k)

    def at(rr):
        i = rr.integers(k); q = c[i] + rr.normal(0, s[i], 2); return (q[0], q[1], 0)
    return at


def make_leaf():
    r = np.random.default_rng(11); L = Leaves()
    creeper(L, r, anywhere, 420, .7, .062, .01, .10)
    creeper(L, r, lumps(r), 420, .8, .074, .08, .26, cols=(LEAF, YOUNG), w=(.55, .45))
    creeper(L, r, lumps(r), 160, .5, .035, .05, .2, prof=2, cols=(DEEP, LEAF), w=(.6, .4), node=.035)
    f = lumps(r, 12)
    for i in range(150): weed(L, r, f(r), r.uniform(.12, .3), r.uniform(.06, .1), 5, (LEAF, YOUNG, DEEP), [.4, .4, .2], flowers=(.75, .55, .05) if i % 9 == 0 else None)
    for i in range(110): tussock(L, r, anywhere(r), 16, r.uniform(.18, .34), (GRASS, GRASS2), [.6, .4])
    n = 260; L.add([anywhere(r) for _ in range(n)], r.uniform(0, 6.28, n), r.uniform(0, .5, n), .4, r.uniform(.05, .09, n), .035, 2, mixcol(r, n, BROWN, STRAW, RUSSET), .3, r.normal(0, .5, n))
    carpet("leaf", L, (.045, .036, .024))


def make_grass():
    r = np.random.default_rng(12); L = Leaves()
    for i in range(1500): tussock(L, r, anywhere(r), 22, r.uniform(.08, .2), (GRASS, GRASS2, YOUNG), [.5, .3, .2], spread=.75, width=.0065, foot=.06, dead=.14)
    f = lumps(r, 10)
    for i in range(420): tussock(L, r, f(r), 26, r.uniform(.2, .36), (GRASS, GRASS2), [.6, .4], spread=.6, width=.008, foot=.05, dead=.16)
    creeper(L, r, lumps(r, 7), 90, .5, .04, .03, .16)
    for i in range(70): weed(L, r, anywhere(r), r.uniform(.08, .2), r.uniform(.05, .08), 4, (LEAF, YOUNG), [.5, .5])
    carpet("grass", L, (.060, .046, .030))


def make_litter():
    r = np.random.default_rng(13); L = Leaves()
    n = 5200; L.add([(*anywhere(r)[:2], r.uniform(.0, .02)) for _ in range(n)], r.uniform(0, 6.28, n), r.normal(0, .22, n), r.normal(0, .5, n), r.uniform(.05, .13, n), r.uniform(.025, .055, n), r.choice([2, 3], n),
                    mixcol(r, n, BROWN, BROWN * .62, RUSSET, STRAW * .75, [.12, .115, .04], w=[.36, .26, .2, .13, .05]), r.uniform(-.4, .5, n), r.normal(0, .35, n))
    n = 380; L.add([(*anywhere(r)[:2], .012) for _ in range(n)], r.uniform(0, 6.28, n), 0, .1, r.uniform(.08, .35, n), .006, 4, BROWN * .8, 0, 0, 2)
    creeper(L, r, lumps(r, 6), 70, .4, .045, .02, .12, cols=(LEAF, DEEP), w=(.5, .5))
    for i in range(170): tussock(L, r, anywhere(r), 9, r.uniform(.07, .18), (GRASS2, LEAF), [.6, .4])
    for i in range(90): weed(L, r, anywhere(r), r.uniform(.08, .18), r.uniform(.05, .08), 3, (LEAF, DEEP), [.5, .5])
    carpet("litter", L, (.075, .050, .032))


# --- the plants from the side -------------------------------------------------------------
CELL_W = 1.12
def make_sprigs():
    W = (LEAF, YOUNG, DEEP)
    def c_creep(seed, lump):
        def f(L, r):
            creeper(L, r, lambda q: (q.normal(0, .13), q.uniform(-.2, .2), 0), 46, .34, .075, .02, lump, node=.06)
            for i in range(9): weed(L, r, (r.normal(0, .17), r.uniform(-.1, .1), 0), r.uniform(.2, lump + .15), .085, 5, W, [.4, .4, .2])
        return f
    def c_weed(h, n, size, wide=.5, fl=None):
        def f(L, r):
            for i in range(n): weed(L, r, (r.normal(0, .13), r.uniform(-.12, .12), 0), h * r.uniform(.6, 1.1), size, 7, W, [.5, .3, .2], lean=.3, wide=wide, flowers=fl)
            for i in range(5): tussock(L, r, (r.normal(0, .15), 0, 0), 12, h * .5, (GRASS, GRASS2), [.6, .4])
        return f
    def c_grass(h, n, cols, w, dead, seeds, spread=.42, width=.011, tufts=5):
        def f(L, r):
            for i in range(tufts): tussock(L, r, (r.normal(0, .09), r.uniform(-.1, .1), 0), n, h * r.uniform(.75, 1.05), cols, w, spread=spread, width=width, dead=dead, seeds=seeds, droop=1.4)
        return f
    def c_fern(L, r):
        for i in range(3): fern(L, r, (r.normal(0, .07), r.uniform(-.05, .05), 0), 8, .55)
    def c_fern2(L, r):
        for i in range(5): fern(L, r, (r.normal(0, .14), r.uniform(-.1, .1), 0), 7, .42, (YOUNG, LEAF))
    def c_taro(L, r):
        for i in range(3): taro(L, r, (r.normal(0, .1), r.uniform(-.1, .1), 0), 5, .62, .27)
    def c_spray(size, prof, cols, w, wide, fl=None, n=5):
        def f(L, r):
            for i in range(n):
                spray(L, r, (r.normal(0, .05), r.uniform(-.05, .05), 0), r.uniform(0, 6.28), r.uniform(.95, 1.5), r.uniform(.45, .7), size, prof, cols, w, 5, wide, fl)
        return f
    def c_hang(L, r):  # a curtain of creeper, hung from the top of its cell
        for i in range(46):
            x = r.uniform(-.38, .38); l = r.uniform(.25, .86) * (1 - abs(x) * .5); n = int(l / .05); z = 1.04 - np.arange(n) * .05
            q = np.stack([x + np.cumsum(r.normal(0, .006, n)), r.uniform(-.06, .06) + np.zeros(n), z], -1)
            L.add(q, 0, -np.pi / 2, 0, .055, .005, 4, STEM, 0, 0, 2)
            for s in (-1, 1): L.add(q, s * r.uniform(.2, 1.4, n) + r.choice([0, np.pi], n), r.uniform(-.9, .1, n), r.uniform(.3, .8, n), .075 * r.uniform(.7, 1.2, n), .058, 1, mixcol(r, n, *W, w=[.5, .3, .2]), .15, r.normal(0, .4, n))
    def c_elephant(L, r):
        for i in range(9):
            at = np.array([r.normal(0, .1), r.uniform(-.1, .1), 0]); h = r.uniform(.45, .8); a = r.uniform(0, 6.28); el = np.pi / 2 - abs(r.normal(0, .12))
            L.add(at, a, el, .1, h, .012, 4, GRASS * .9, 0, 0, 2); m = 11; tt = np.linspace(.12, 1, m)
            q = at + np.outer(tt * h, [math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)])
            L.add(q, np.arange(m) * np.pi + r.normal(0, .5, m) + a, r.uniform(.8, 1.25, m), r.uniform(1.2, 2.0, m), r.uniform(.28, .46, m), .02, 0, mixcol(r, m, GRASS, GRASS2, STRAW, w=[.55, .35, .1]), .3, 0, 1)
    PINK = [(.55, .10, .16), (.70, .38, .06)]
    cells = [c_creep(1, .22), c_creep(2, .34), c_weed(.62, 9, .13), c_weed(.45, 14, .10, .62, (.75, .55, .05)),
             c_grass(.78, 34, (GRASS, GRASS2, YOUNG), [.5, .3, .2], .12, 0), c_grass(.66, 30, (GRASS, GRASS2), [.6, .4], .2, 2),
             c_grass(.38, 26, (GRASS, YOUNG, GRASS2), [.5, .25, .25], .1, 0, .6, .008, 9), c_grass(.62, 32, (STRAW, STRAW * .8, GRASS2), [.5, .35, .15], .3, 2),
             c_fern, c_fern2, c_taro, c_spray(.12, 2, W, [.55, .3, .15], .55),
             c_spray(.075, 2, (LEAF, DEEP, YOUNG), [.5, .35, .15], .62, PINK, 6), c_spray(.05, 3, (GRASS2, DEEP, STRAW * .7), [.5, .35, .15], .45, None, 7), c_hang, c_elephant]
    size = SIZE // 4; col = np.zeros((SIZE, SIZE, 4), np.float32); nor = np.zeros((SIZE, SIZE, 4), np.float32)
    for i, f in enumerate(cells):
        for o in list(bpy.data.objects):
            if o.name != "cam": bpy.data.objects.remove(o)
        r = np.random.default_rng(100 + i); L = Leaves(); f(L, r); me = L.mesh("s%d" % i, i)
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("s", me))
        tilt = math.radians(76)  # a little from above, as from a train
        # The foot stands at the bottom of the cell.
        d = np.array([0, -math.sin(tilt), math.cos(tilt)]); up = np.array([0, math.cos(tilt), math.sin(tilt)])
        setup((size, size), CELL_W, tuple(up * .53 + d * 5), (tilt, 0, 0), True)
        c = shoot("col"); n = shoot("nor")
        a = np.clip(c[..., 3:], 0, 1)
        for img, src in ((col, c), (nor, n)):
            v = src[..., :3] / np.maximum(a, 1e-3)
            v = bleed(v, a[..., 0])
            y = (3 - i // 4) * size; x = (i % 4) * size  # row 0 at the top of the picture
            img[y:y + size, x:x + size, :3] = v; img[y:y + size, x:x + size, 3] = a[..., 0]
        edge = max(a[:, 0].max(), a[:, -1].max(), a[-1].max() if i != 14 else 0)
        print("CARPET cell", i, "cover %.2f" % a.mean(), "edge %.2f" % edge)
    save("sprigs_col", col, True); save("sprigs_nor", nor[..., :3], False)


def bleed(v, a):
    """The plant's colour spread into the air round it, or the mip levels darken its edge."""
    w = (a > .5).astype(np.float32); acc = v * w[..., None]; out = v.copy(); done = w > 0; k = 1
    while k < v.shape[0]:
        aw = w.copy(); ac = acc.copy()
        for dy, dx in ((k, 0), (-k, 0), (0, k), (0, -k)):
            aw += np.roll(w, (dy, dx), (0, 1)); ac += np.roll(acc, (dy, dx), (0, 1))
        new = (aw > 0) & ~done; out[new] = ac[new] / aw[new][:, None]; done |= new
        acc = np.where(aw[..., None] > 0, ac / np.maximum(aw[..., None], 1e-6), 0); w = (aw > 0).astype(np.float32)
        k *= 2
    return out


os.makedirs(OUT, exist_ok=True)
if "level" in ARGS:
    im = bpy.data.images.load(os.path.join(OUT, ARGS["level"] + "_col.png")); im.colorspace_settings.name = "Non-Color"; im.alpha_mode = "CHANNEL_PACKED"
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(im.size[1], im.size[0], 4)
    save(ARGS["level"] + "_col", level(a), False)
    ONLY = []
for what in ONLY:
    {"leaf": make_leaf, "grass": make_grass, "litter": make_litter, "sprigs": make_sprigs}[what]()
