"""Step 2 of the fallen trees of chaos mode (docs/chaos-nature.md): lays the scenery's own trees (dump_trees.gd) across a
track and cuts them up. No outside source: every leaf is the scenery's, trunk and stump are made here.

  python tools/chaos-trees/fell_trees.py            (numpy, Pillow)
Writes assets/models/chaos/fallen_<kind>.glb and assets/textures/chaos/cut_wood.png.

The model's own space: X from the track's middle towards the side the tree stood on, Z along the track, Y up, the stem's
axis on Y = 0 (game/chaos/tree.gd lays it). Its meshes, in the order in which the men take them:
  crown_0 .. n   boughs with their leaves, origin in their middle        log_0 .. n   the stem over the track in lengths
  butt           the stem beyond it, which stays                          stump        what still stands, its splinters
Material names: bark, leaf, cut.
"""
import json, os, struct
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, ".local", "chaos-trees"); OUT = os.path.join(ROOT, "assets", "models", "chaos")
TIP = -1.95          # nothing beyond this over the other track's side
KINDS = {
    # root: where it stood; scale; stem's radius at the butt and at its end, how long; from where on the scenery's crown is used
    "mango_tree": dict(root=7.7, scale=1.18, r0=.36, r1=.15, stem=8.6, crown_from=2.35, crowns=9, keep=.62, tall=3.1, bark=(.275, .281, .122)),
    "neem_tree": dict(root=7.9, scale=1.05, r0=.30, r1=.12, stem=8.9, crown_from=2.4, crowns=9, keep=1.0, tall=3.0, bark=(.167, .147, .11)),
    "coconut_palm": dict(root=11.7, scale=1.0, r0=.19, r1=.12, stem=11.5, crown_from=9.0, crowns=6, keep=1.0, tall=2.3, bark=(.367, .333, .233)),
}

def read(kind, s):
    b = open(os.path.join(SRC, f"{kind}_{s}.bin"), "rb").read(); n, m = struct.unpack("<2I", b[:8]); o = 8; out = []
    for c in (3, 3, 4, 2):
        out.append(np.frombuffer(b, "<f4", n * c, o).reshape(-1, c).astype(float)); o += n * c * 4
    return (*out, np.frombuffer(b, "<i4", m, o).reshape(-1, 3))

def pieces(tri, v):
    """The connected piece each triangle belongs to (corners at one place count as one)."""
    _, same = np.unique(np.round(v, 4), axis=0, return_inverse=True); same = same.reshape(-1)
    t = same[tri]; parent = np.arange(same.max() + 1)
    while True:
        low = parent[t].min(1); before = parent.copy()
        for k in range(3): np.minimum.at(parent, t[:, k], low)
        parent = parent[parent]
        if (parent == before).all(): break
    return np.unique(parent[t[:, 0]], return_inverse=True)[1].reshape(-1)

def lay(v, n, k):
    """Standing (Y up from the root) to lying: Y becomes -X, X the way along the track, Z the height; the under side crushed."""
    s = k["scale"]; t = v[:, 1] * s
    if k.get("lean") is not None: v = v - np.outer(np.clip(v[:, 1] / 11.0, 0, 1), [k["lean"], 0, 0])
    x = k["root"] - t; z = v[:, 0] * s; y = v[:, 2] * s
    over = np.maximum(-1.0 - x, 0); x = np.where(x < -1.0, -1.0 - .95 * (1 - np.exp(-over / .95)), x)
    down = np.minimum(y, 0)
    z = z * (1 + .22 * np.minimum(1, -down / 2))
    y = np.where(y < 0, -.60 * (1 - np.exp(down / .75)), k["tall"] * (1 - np.exp(-np.maximum(y, 0) / k["tall"])))
    m = np.stack([-n[:, 1], n[:, 2], n[:, 0]], 1)
    return np.stack([x, y, z], 1), m

def means(p, n, seed):
    rng = np.random.default_rng(seed); c = p[rng.choice(len(p), n, replace=False)]
    for _ in range(40):
        d = ((p[:, None] - c[None]) ** 2 * [1, .5, 1]).sum(2).argmin(1)
        c = np.array([p[d == i].mean(0) if (d == i).any() else c[i] for i in range(n)])
    return d, c

def tube(a, b, k, rng, cap_a=True, cap_b=True, jag=0.0, sides=14):
    """The stem from X = a down to X = b: bark with its hollows, and cut faces."""
    def radius(x):
        f = np.clip((k["root"] - x) / k["stem"], 0, 1); return k["r0"] + (k["r1"] - k["r0"]) * f ** .8 + .10 * k["r0"] * np.exp(-(k["root"] - x) / .5)
    def bent(x): return np.array([.05 * np.sin(x * .9 + 1.0), .10 * np.sin(x * .55 + .4)])
    rings = max(2, int(round((a - b) / .28)) + 1); V = []; N = []; U = []; T = []
    ang = np.linspace(0, 2 * np.pi, sides + 1)
    lumps = lambda x, q: 1 + .055 * np.sin(3 * q + 1.7 * x) + .035 * np.sin(5 * q - 2.3 * x + 1)
    for i in range(rings):
        x = a + (b - a) * i / (rings - 1); r = radius(x); c = bent(x)
        for j, q in enumerate(ang):
            rr = r * lumps(x, q); xx = x
            if jag and i == rings - 1: xx = x - jag * abs(np.sin(q * 2.5 + 1) * np.sin(q * 7 + .3)) * (1.4 if j % 2 else .5)
            V.append([xx, c[0] + rr * np.sin(q), c[1] + rr * np.cos(q)]); N.append([0, np.sin(q), np.cos(q)]); U.append([q * r, xx])
    for i in range(rings - 1):
        for j in range(sides):
            p = i * (sides + 1) + j; T += [[p, p + 1, p + sides + 1], [p + 1, p + sides + 2, p + sides + 1]]
    bark = [np.array(V), np.array(N), np.array(U), np.array(T)]
    V, N, U, T = [], [], [], []
    for x, on, way in ((a, cap_a, 1), (b, cap_b, -1)):
        if not on: continue
        r = radius(x); c = bent(x); base = len(V); V.append([x + (.05 * way if jag else 0), *c]); N.append([way, 0, 0]); U.append([.5, .5])
        for j, q in enumerate(ang):
            rr = r * lumps(x, q) * .995; V.append([x, c[0] + rr * np.sin(q), c[1] + rr * np.cos(q)]); N.append([way, 0, 0]); U.append([.5 + .5 * np.sin(q), .5 + .5 * np.cos(q)])
        for j in range(sides): T.append([base, base + 1 + j, base + 2 + j] if way < 0 else [base, base + 2 + j, base + 1 + j])
    return bark, [np.array(V), np.array(N), np.array(U), np.array(T)] if V else None

class Glb:
    def __init__(s): s.b = bytearray(); s.j = dict(asset=dict(version="2.0", generator="fell_trees.py"), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], accessors=[], bufferViews=[], materials=[dict(name=n) for n in ("bark", "leaf", "cut")])
    def put(s, a, kind, comp, target):
        a = np.ascontiguousarray(a, dtype={5126: "<f4", 5125: "<u4"}[comp])
        while len(s.b) % 4: s.b += b"\0"
        s.j["bufferViews"].append(dict(buffer=0, byteOffset=len(s.b), byteLength=a.nbytes, target=target)); s.b += a.tobytes()
        acc = dict(bufferView=len(s.j["bufferViews"]) - 1, componentType=comp, count=len(a), type=kind)
        if target == 34962: acc.update(min=[float(x) for x in np.atleast_1d(a.min(0))], max=[float(x) for x in np.atleast_1d(a.max(0))])
        s.j["accessors"].append(acc); return len(s.j["accessors"]) - 1
    def mesh(s, name, parts, at):
        prims = []
        for m, v, n, u, c, t in parts:
            n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
            prims.append(dict(material=m, indices=s.put(t.reshape(-1), "SCALAR", 5125, 34963), attributes=dict(POSITION=s.put(v - at, "VEC3", 5126, 34962), NORMAL=s.put(n, "VEC3", 5126, 34962), TEXCOORD_0=s.put(u, "VEC2", 5126, 34962), COLOR_0=s.put(c, "VEC4", 5126, 34962))))
        s.j["meshes"].append(dict(name=name, primitives=prims)); s.j["nodes"].append(dict(name=name, mesh=len(s.j["meshes"]) - 1, translation=[float(x) for x in at])); s.j["scenes"][0]["nodes"].append(len(s.j["nodes"]) - 1)
    def save(s, path):
        while len(s.b) % 4: s.b += b"\0"
        s.j["buffers"] = [dict(byteLength=len(s.b))]; j = json.dumps(s.j, separators=(",", ":")).encode(); j += b" " * (-len(j) % 4)
        with open(path, "wb") as f: f.write(struct.pack("<4s2I", b"glTF", 2, 28 + len(j) + len(s.b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(s.b), b"BIN\0") + s.b)

def packed(v, n, u, c, t):
    used, back = np.unique(t, return_inverse=True); return v[used], n[used], u[used], c[used], back.reshape(-1, 3)

def fell(kind, k):
    rng = np.random.default_rng(4); g = Glb(); parts = []
    if kind == "coconut_palm": k = dict(k, lean=1.15)
    for s in (0, 1):
        v, n, c, u, t = read(kind, s); of = pieces(t, v); mid = np.array([v[t[of == i]].reshape(-1, 3).mean(0) for i in range(of.max() + 1)]) if of.max() < 400 else None
        if mid is None:
            count = np.bincount(of); mid = np.stack([np.bincount(of, v[t][:, :, a].mean(1)) / count for a in range(3)], 1)
        keep = mid[:, 1] > k["crown_from"]
        if s == 1: keep &= rng.random(len(keep)) < k["keep"]
        if s == 0 and kind == "coconut_palm": keep[:] = False
        t = t[keep[of]]; of = of[keep[of]]
        # (The front of a triangle stays its front: laying it down turns it, and does not mirror it.)
        p, m = lay(v, n, k); m[:] = np.where((m ** 2).sum(1, keepdims=True) > 0, m, [0, 1, 0])
        parts.append([p, m, u, c, t, of, len(keep)])
    # Whole pieces go to a bough: by where they lie.
    mids = []; owner = []
    for q, (p, m, u, c, t, of, count) in enumerate(parts):
        if not len(t): continue
        size = np.maximum(np.bincount(of, minlength=count), 1); centre = np.stack([np.bincount(of, p[t][:, :, a].mean(1), minlength=count) / size for a in range(3)], 1)
        ids = np.unique(of); mids.append(centre[ids]); owner += [(q, i) for i in ids]
    of_bough, centre = means(np.concatenate(mids), k["crowns"], 2)
    order = np.argsort(-np.abs(centre[:, 2]) - .15 * centre[:, 1]); place = np.empty(len(order), int); place[order] = np.arange(len(order))
    bough = {o: place[b] for o, b in zip(owner, of_bough)}; tris = 0
    for b in range(k["crowns"]):
        prims = []; every = []
        for q, (p, m, u, c, t, of, count) in enumerate(parts):
            if not len(t): continue
            mine = np.array([bough[(q, i)] == b if (q, i) in bough else False for i in range(count)])[of]
            if not mine.any(): continue
            a = packed(p, m, u, c, t[mine]); prims.append((q, *a)); every.append(a[0]); tris += mine.sum()
        every = np.concatenate(every); at = np.array([every[:, 0].mean(), 0, every[:, 2].mean()]); g.mesh(f"crown_{b}", prims, at)
    colour = np.array([*k["bark"], 1 / 3])
    def stem(name, a, b, **how):
        bark, cut = tube(a, b, k, rng, **how); at = np.array([(a + b) / 2, 0, 0]); prims = [(0, bark[0], bark[1], bark[2], np.tile(colour, (len(bark[0]), 1)), bark[3])]
        if cut: prims.append((2, cut[0], cut[1], cut[2], np.ones((len(cut[0]), 4)), cut[3]))
        g.mesh(name, prims, at)
    end = max(TIP + .1, k["root"] - k["stem"]); cuts = np.linspace(3.3, end, 5)
    for i in range(4): stem(f"log_{i}", cuts[i], cuts[i + 1])
    stem("butt", k["root"] - .55, cuts[0], cap_a=True)
    # The stump stands: made as a short stem and turned up by the game (its X is up).
    kk = dict(k); kk["root"] = 0.0
    bark, cut = tube(.15, -.62, kk, rng, cap_a=False, cap_b=True, jag=.34)
    g.mesh("stump", [(0, bark[0], bark[1], bark[2], np.tile(colour, (len(bark[0]), 1)), bark[3]), (2, cut[0], cut[1], cut[2], np.ones((len(cut[0]), 4)), cut[3])], np.zeros(3))
    path = os.path.join(OUT, f"fallen_{kind}.glb"); g.save(path); print(kind, tris, "triangles of the crown,", os.path.getsize(path) // 1024, "KB")
    return g

def cut_wood():
    n = 256; y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1; r = np.hypot(x * 1.02, y * .98); a = np.arctan2(y, x); rng = np.random.default_rng(8)
    r2 = r + .02 * np.sin(3 * a + 1) + .012 * np.sin(5 * a)
    rings = .5 + .5 * np.sin(np.abs(r2) ** .8 * 95 + .6 * np.sin(2 * a)); grain = rng.normal(0, 1, (n, n))
    heart = np.clip((.45 - r2) / .2, 0, 1); col = np.array([.80, .64, .42]) * (1 - heart[..., None]) + np.array([.60, .40, .24]) * heart[..., None]
    col = col * (.86 + .14 * rings[..., None]) * (1 + .035 * grain[..., None]); crack = np.exp(-(np.abs(((a - .7 + np.pi) % (2 * np.pi)) - np.pi) * r * 60) ** 2) * (r < .7); col *= 1 - .5 * crack[..., None]
    edge = np.clip((r2 - .93) / .03, 0, 1); col = col * (1 - edge[..., None]) + np.array([.22, .17, .12]) * edge[..., None]
    Image.fromarray((np.clip(col, 0, 1) * 255).astype("uint8")).save(os.path.join(ROOT, "assets", "textures", "chaos", "cut_wood.png"))

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); cut_wood()
    for kind, k in KINDS.items(): fell(kind, k)
