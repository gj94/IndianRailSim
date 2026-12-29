"""The orange Vande Bharat in background Blender: pictures, and the far form's colours.

  blender -b --factory-startup -t 4 --python tools/blender/vb_orange_scene.py -- <shot> <out.png> [samples] [width height]

Reads the game's own exported cars (assets/models/ported/vb_*.glb), their materials.json and
game/orange_vande_bharat.json, and paints them with game/shaders/vb_orange_paint.gdshaderinc,
turned into OSL here, so a picture shows the rules the game draws by. Nothing is saved into the
project but what is asked for. Shots: see SHOTS at the end. `-- far <folder> <charts.json>` writes the
far form's <model>_orange_colour.png of all seven cars (charts.json: tools/vb_orange_charts.gd)."""
import bpy, json, math, re, struct, sys
import numpy as np
from pathlib import Path
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
PORTED = ROOT / 'assets/models/ported'
PAINT = ROOT / 'game/shaders/vb_orange_paint.gdshaderinc'
DRESS = json.loads((ROOT / 'game/orange_vande_bharat.json').read_text())
FLAT = ('3b7acdb1886e', '71331155608c')
PROCEDURAL = ('3e285d10f8b2', 'b6a2ae6577d5', '229cf7ed0d8e', 'e10334554f31')

def osl(body, head):
    text = PAINT.read_text()
    text = re.sub(r'\bout vec3\b', 'output vector', text)
    text = re.sub(r'\bvec3\b', 'vector', text)
    text = re.sub(r'\b(p|n|finish|c|f)\.([xyz])\b', lambda m: '%s[%d]' % (m[1], 'xyz'.index(m[2])), text)
    return ('struct vec4 { float x; float y; float z; float w; };\nstruct vec2 { float x; float y; };\n' + text
            + '\nshader dress(' + head + ')\n{\n' + body + '\n}\n')

OUTSIDE = ('''
 vec4 a={panel_a,panel_b,panel_c,panel_d}; vec4 b={cab_a,cab_b,cab_c,cab_d}; vec2 d={door_a,door_b};
 vector fin; vector q=vb_orange_outside(P0,N0,a,b,d,.004,fin);
 if(fin[2]<.5) { q=Base; fin=vector(.4,.05,0); }
 float gone=0.0;
 if(Mode<1.5) gone=vb_orange_unlettered(P0);
 if(Mode>.5 && Mode<1.5) { if(P0[0]>11.70 && abs(P0[1])<.30) gone=1.0; q=mix(q,vector(.62,.62,.60),vb_orange_notice(P0)); }
 if(vb_orange_reaches(P0,Mode,b)<.5) { q=Base; fin=vector(Rough,Metal,0); }
 C=color(q[0],q[1],q[2]); R=fin[0]; M=fin[1]; A=1.0-gone; Painted=1.0;''',
 'vector P0=0, vector N0=0, float Mode=0, vector Base=0, float Rough=.3, float Metal=0, float panel_a=0, float panel_b=0, float panel_c=0, float panel_d=0,'
 'float cab_a=0, float cab_b=0, float cab_c=0, float cab_d=0, float door_a=0, float door_b=0,'
 'output color C=0, output float R=.3, output float M=0, output float A=1, output float Painted=1')
INSIDE = ('''
 vec4 s={seat_a,seat_b,seat_c,seat_d}; vector fin; vector q=vb_orange_inside(P0,N0,Part,s,.0015,fin);
 vector base=Base; float rough=Rough;
 if(Part<1.5) {
  float a=mod(P0[1]*65.0,1.0)-.5, b=mod((P0[0]+P0[2])*65.0,1.0)-.5;
  if(a*a+b*b<.007) base=mix(Base,vector(.072,.115,.30),.68);
 }
 if(fin[1]>.0) { base=mix(base,q,fin[1]); rough=mix(rough,fin[0],fin[1]); }
 C=color(base[0],base[1],base[2]); R=rough;''',
 'vector P0=0, vector N0=0, float Part=1, vector Base=0, float Rough=.8, float seat_a=0, float seat_b=0, float seat_c=0, float seat_d=0,'
 'output color C=0, output float R=.8')

_texts = {}
def script(tree, name, source):
    if name not in _texts:
        t = bpy.data.texts.new(name + '.osl'); t.write(osl(*source)); _texts[name] = t
    node = tree.nodes.new('ShaderNodeScript'); node.mode = 'INTERNAL'; node.script = _texts[name]
    if not node.outputs: node.update()
    assert node.outputs, 'OSL did not compile: ' + name
    return node

def attribute(tree, name):
    node = tree.nodes.new('ShaderNodeAttribute'); node.attribute_name = name
    return node.outputs['Vector']

def principled(material):
    material.use_nodes = True
    t = material.node_tree; t.nodes.clear()
    out = t.nodes.new('ShaderNodeOutputMaterial'); b = t.nodes.new('ShaderNodeBsdfPrincipled')
    t.links.new(b.outputs[0], out.inputs[0])
    return t, b

def decode(entry):
    """colour, roughness, metal, emission colour, strength, coat"""
    v = entry['source_values']; h = entry['shader'].split('_')[-1].split('.')[0]
    if h in FLAT or entry['glass']: return v[0:3], v[3], v[6], v[7:10], v[10], 0
    if h in PROCEDURAL:
        return [(a + b) / 2 for a, b in zip(v[4:7], v[8:11])], v[18], v[21], v[22:25], v[25], v[26] if len(v) > 26 else 0
    if len(v) == 43: return [a * .8 + b * .2 for a, b in zip(v[7:10], v[11:14])], .8, 0, (0, 0, 0), 0, 0
    if len(v) == 67: return v[38:41], .8, 0, (0, 0, 0), 0, 0
    if entry['name'].endswith('Speckled_non_slip_vinyl'): return (.10, .098, .09), .7, 0, (0, 0, 0), 0, 0
    return v[6:9], v[9], v[12], (0, 0, 0), 0, 0

def dress(material, key, entry, orange, clear=False):
    name = entry['name'][len(key) + 1:]
    colour, rough, metal, glow, strength, coat = decode(entry)
    t, b = principled(material)
    b.inputs['Base Color'].default_value = (*colour, 1); b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = .12
    if strength > 0:
        b.inputs['Emission Color'].default_value = (*glow, 1); b.inputs['Emission Strength'].default_value = strength
    if entry['glass']:
        b.inputs['Base Color'].default_value = (*colour, 1)
        if 'aqua' in name: b.inputs['Alpha'].default_value = .45
        elif clear: b.inputs['Alpha'].default_value = .10
        else:
            # The coach's tinted panes from outside: the saloon only just shows.
            b.inputs['Base Color'].default_value = (.010, .013, .015, 1); b.inputs['Alpha'].default_value = .80
            b.inputs['Roughness'].default_value = .04
        return
    if not orange: return
    d = DRESS['cars'][key]
    rule = DRESS['materials'].get(name)
    if rule is None: return
    if 'as' in rule: # upholstery taken from the chair car's cloth
        c = DRESS['cloth'] if rule['as'] == 'cloth' else rule['colour']
        b.inputs['Base Color'].default_value = (*c, 1)
        return
    if 'colour' in rule:
        b.inputs['Base Color'].default_value = (*rule['colour'], 1)
        return
    if 'outside' in rule:
        s = script(t, 'vb_orange_outside', OUTSIDE)
        values = dict(Mode=rule['outside'], Rough=rough, Metal=metal, panel_a=d['panel'][0], panel_b=d['panel'][1], panel_c=d['panel'][2], panel_d=d['panel'][3],
                      cab_a=d['cab'][0], cab_b=d['cab'][1], cab_c=d['cab'][2], cab_d=d['stripes'], door_a=d['doors'][0], door_b=d['doors'][1])
        t.links.new(s.outputs['M'], b.inputs['Metallic']); t.links.new(s.outputs['A'], b.inputs['Alpha'])
    else:
        s = script(t, 'vb_orange_inside', INSIDE)
        values = dict(Part=rule['inside'], Rough=rough, seat_a=d['seats'][0], seat_b=d['seats'][1], seat_c=d['seats'][2], seat_d=d['seats'][3])
    for k, v in values.items(): s.inputs[k].default_value = v
    s.inputs['Base'].default_value = colour
    t.links.new(attribute(t, 'source_p'), s.inputs['P0']); t.links.new(attribute(t, 'source_n'), s.inputs['N0'])
    t.links.new(s.outputs['C'], b.inputs['Base Color']); t.links.new(s.outputs['R'], b.inputs['Roughness'])

def car(key, orange=True, clear=False, skip=()):
    """A collection with one car, its materials dressed. Source x forward is Blender +y."""
    before = set(bpy.data.objects); had = set(bpy.data.materials)
    bpy.ops.import_scene.gltf(filepath=str(PORTED / (key + '.glb')))
    made = [o for o in bpy.data.objects if o not in before]
    index = {e['name']: e for e in json.loads((PORTED / (key + '_detail/materials.json')).read_text())['materials']}
    if orange and (PORTED / 'vb_orange_marks.glb').exists():
        old = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(PORTED / 'vb_orange_marks.glb'))
        for o in [o for o in bpy.data.objects if o not in old]:
            if o.name.split('.')[0] == 'Marks_' + key: made.append(o)
            else: bpy.data.objects.remove(o)
    group = bpy.data.collections.new(key + ('_orange' if orange else '_blue'))
    for material in [m for m in bpy.data.materials if m not in had]:
        entry = index.get(material.name.split('.')[0])
        if entry: dress(material, key, entry, orange, clear)
        elif 'marks' in material.name.lower():
            t, b = principled(material)
            c = t.nodes.new('ShaderNodeVertexColor'); c.layer_name = ''
            t.links.new(c.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .35
    for o in made:
        for c in list(o.users_collection): c.objects.unlink(o)
        group.objects.link(o)
        if o.type != 'MESH': continue
        if any(s in o.name for s in skip): o.hide_render = True; continue
        m = o.data; w = o.matrix_world
        n = len(m.vertices); co = np.empty(n * 3, 'f4'); m.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
        R = np.array(w.to_3x3()); T = np.array(w.translation)
        g = co @ R.T + T
        src = np.stack([g[:, 1], -g[:, 0], g[:, 2]], 1).astype('f4')
        m.attributes.new('source_p', 'FLOAT_VECTOR', 'POINT').data.foreach_set('vector', src.ravel())
        nn = np.empty(len(m.corner_normals) * 3, 'f4'); m.corner_normals.foreach_get('vector', nn); nn = nn.reshape(-1, 3) @ R.T
        nn = np.stack([nn[:, 1], -nn[:, 0], nn[:, 2]], 1).astype('f4')
        m.attributes.new('source_n', 'FLOAT_VECTOR', 'CORNER').data.foreach_set('vector', nn.ravel())
    return group

def place(group, centre=0.0, reverse=False):
    o = bpy.data.objects.new(group.name + '_at', None); o.instance_type = 'COLLECTION'; o.instance_collection = group
    o.location = (0, centre, 0); o.rotation_euler = (0, 0, math.pi if reverse else 0)
    bpy.context.scene.collection.objects.link(o)
    return o

def plain(name, colour, rough=.8, metal=0.0):
    m = bpy.data.materials.new(name); t, b = principled(m)
    b.inputs['Base Color'].default_value = (*colour, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    return m

def slab(name, lo, hi, material):
    bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.name = name
    o.scale = [b - a for a, b in zip(lo, hi)]; o.location = [(a + b) / 2 for a, b in zip(lo, hi)]
    o.data.materials.append(material)
    return o

def ground():
    ballast = plain('ballast', (.20, .18, .16)); t = ballast.node_tree; b = t.nodes['Principled BSDF']
    v = t.nodes.new('ShaderNodeTexVoronoi'); v.inputs['Scale'].default_value = 14
    ramp = t.nodes.new('ShaderNodeMixRGB'); ramp.inputs[1].default_value = (.10, .09, .08, 1); ramp.inputs[2].default_value = (.34, .31, .28, 1)
    g = t.nodes.new('ShaderNodeNewGeometry'); t.links.new(g.outputs['Position'], v.inputs['Vector'])
    t.links.new(v.outputs['Color'], ramp.inputs[0]); t.links.new(ramp.outputs[0], b.inputs['Base Color'])
    bump = t.nodes.new('ShaderNodeBump'); bump.inputs['Distance'].default_value = .03
    t.links.new(v.outputs['Distance'], bump.inputs['Height']); t.links.new(bump.outputs[0], b.inputs['Normal'])
    slab('Bed', (-4, -420, -.4), (4, 60, -.17), ballast)
    slab('Field', (-300, -500, -.6), (300, 200, -.42), plain('field', (.20, .17, .11), .95))
    steel = plain('rail', (.30, .27, .25), .35, .9)
    for s in (-1, 1): slab('Rail', (s * .873 - .035, -420, -.15), (s * .873 + .035, 60, 0), steel)
    concrete = plain('sleeper', (.34, .33, .31))
    one = slab('Sleeper', (-1.35, -.12, -.30), (1.35, .12, -.14), concrete)
    a = one.modifiers.new('run', 'ARRAY'); a.count = 780; a.use_relative_offset = False; a.use_constant_offset = True
    a.constant_offset_displace = (0, -.6 / one.scale[1], 0); one.location.y = 55

def sky(strength=.9, sun=4.2, angle=(50, 0, 60)):
    w = bpy.data.worlds.new('sky'); bpy.context.scene.world = w; w.use_nodes = True
    t = w.node_tree; t.nodes.clear()
    out = t.nodes.new('ShaderNodeOutputWorld'); bg = t.nodes.new('ShaderNodeBackground'); t.links.new(bg.outputs[0], out.inputs[0])
    c = t.nodes.new('ShaderNodeTexCoord'); s = t.nodes.new('ShaderNodeSeparateXYZ'); r = t.nodes.new('ShaderNodeValToRGB')
    t.links.new(c.outputs['Generated'], s.inputs[0]); t.links.new(s.outputs[2], r.inputs[0]); t.links.new(r.outputs[0], bg.inputs[0])
    r.color_ramp.elements[0].color = (.80, .83, .87, 1); r.color_ramp.elements[1].color = (.30, .45, .72, 1); r.color_ramp.elements[1].position = .6
    bg.inputs[1].default_value = strength
    l = bpy.data.lights.new('sun', 'SUN'); l.energy = sun; l.angle = .01; l.color = (1, .95, .87)
    o = bpy.data.objects.new('sun', l); o.rotation_euler = [math.radians(a) for a in angle]; bpy.context.scene.collection.objects.link(o)

def camera(at, look, lens=50, ortho=None):
    c = bpy.data.cameras.new('camera'); c.lens = lens; c.clip_start = .03; c.clip_end = 900
    if ortho: c.type = 'ORTHO'; c.ortho_scale = ortho
    o = bpy.data.objects.new('camera', c); o.location = at
    o.rotation_euler = (Vector(look) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(o); bpy.context.scene.camera = o
    return o

def source(x, y, z): return (-y, x, z)   # source frame -> Blender

def start(samples, size):
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    s = bpy.context.scene; s.render.engine = 'CYCLES'
    s.cycles.device = 'CPU'; s.cycles.shading_system = True; s.cycles.samples = samples
    s.cycles.use_denoising = True; s.cycles.max_bounces = 6; s.cycles.transparent_max_bounces = 12
    s.render.threads_mode = 'FIXED'; s.render.threads = 4
    s.render.resolution_x, s.render.resolution_y = size; s.render.resolution_percentage = 100
    s.view_settings.view_transform = 'Khronos PBR Neutral'

def room_light(points, energy=28, size=.9):
    for p in points:
        l = bpy.data.lights.new('ceiling', 'AREA'); l.shape = 'RECTANGLE'; l.size = .35; l.size_y = size; l.energy = energy; l.color = (.95, .97, 1)
        o = bpy.data.objects.new('ceiling', l); o.location = source(*p); bpy.context.scene.collection.objects.link(o)

INSIDES = ('PASSENGER_INTERIOR', 'CAB_INTERIOR', 'CAB_DESK')
FORMATION = {8: ['vb_dtc', 'vb_mc', 'vb_tc_ec', 'vb_mc2', 'vb_mc2', 'vb_tc_cc', 'vb_mc', 'vb_dtc'],
    16: ['vb_dtc', 'vb_mc', 'vb_tc_cc', 'vb_mc2', 'vb_mc', 'vb_tc_cc', 'vb_mc2', 'vb_ndtc_ec', 'vb_ndtc_ec2', 'vb_mc2', 'vb_tc_cc', 'vb_mc', 'vb_mc2', 'vb_tc_cc', 'vb_mc', 'vb_dtc']}

def nose(orange=True):
    ground(); sky()
    place(car('vb_dtc', orange, skip=('PASSENGER_INTERIOR',))); place(car('vb_mc', orange, skip=INSIDES), -24)
    camera(source(19.5, -7.4, 2.35), source(8.6, -.55, 2.12), 42)

def front(orange=True):
    ground(); sky(angle=(48, 0, 160))
    place(car('vb_dtc', orange, skip=('PASSENGER_INTERIOR',)))
    camera(source(22, -1.6, 2.5), source(11, 0, 2.15), 70)

def side(key='vb_dtc', orange=True, x=0):
    ground(); sky()
    place(car(key, orange))
    camera(source(x, -34, 2.6), source(x, 0, 2.15), 50 if x == 0 else 90)

def train(count=8):
    ground(); sky()
    groups = {k: car(k, True, skip=INSIDES) for k in set(FORMATION[count])}
    for i, k in enumerate(FORMATION[count]): place(groups[k], -24 * i, i >= count // 2)
    camera(source(34, -13.5, 4.6), source(-9, -.2, 1.1), 56)

def saloon(key, at, look, lens=20, orange=True):
    sky(strength=1.1, sun=2.0)
    place(car(key, orange, clear=True))
    room_light([(x, y, 3.40) for x in (-7, -5, -3, -1, 1, 3, 5, 7) for y in (-.62, .62)], 9)
    camera(source(*at), source(*look), lens)

def cab(orange=True):
    sky(strength=1.2, sun=2.5); ground()
    place(car('vb_dtc', orange, clear=True, skip=('PASSENGER_INTERIOR',)))
    room_light([(8.6, 0, 3.3)], 30)
    camera(source(7.62, -.35, 2.72), source(10.6, .12, 2.02), 17)

# The far form's colours (game/far_train.gd): the blue car's picture with its painted parts changed.
ATLAS = (512, 384)

def flatten(group, key, orange, whole=False):
    """Only the parts the dress paints, unlit, in the orange or in their own colour; the rest cut
    out (or with `whole` left in: the car's outline)."""
    index = {e['name']: e for e in json.loads((PORTED / (key + '_detail/materials.json')).read_text())['materials']}
    for m in {s.material for o in group.objects for s in o.material_slots if s.material}:
        name = m.name.split('.')[0]; entry = index.get(name); t = m.node_tree
        rule = DRESS['materials'].get(name[len(key) + 1:], {}) if entry else {}
        out = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL'); b = t.nodes.get('Principled BSDF')
        if 'outside' not in rule and 'marks' not in name.lower():
            t.links.new(t.nodes.new('ShaderNodeEmission' if whole else 'ShaderNodeHoldout').outputs[0], out.inputs[0]); continue
        e = t.nodes.new('ShaderNodeEmission'); feed = b.inputs['Base Color']
        if feed.links: t.links.new(feed.links[0].from_socket, e.inputs[0])
        else: e.inputs[0].default_value = feed.default_value
        end = e.outputs[0]
        if b.inputs['Alpha'].links:
            mix = t.nodes.new('ShaderNodeMixShader'); t.links.new(b.inputs['Alpha'].links[0].from_socket, mix.inputs[0])
            t.links.new(t.nodes.new('ShaderNodeBsdfTransparent').outputs[0], mix.inputs[1]); t.links.new(end, mix.inputs[2]); end = mix.outputs[0]
        t.links.new(end, out.inputs[0])

def far(charts, out, only=None):
    """charts: tools/vb_orange_charts.gd's file, where the bake tool draws each side of a car."""
    import tempfile
    s = bpy.context.scene; s.render.film_transparent = True; s.cycles.use_denoising = False; s.cycles.samples = 16
    s.view_settings.view_transform = 'Raw'; s.render.image_settings.file_format = 'OPEN_EXR'; s.render.image_settings.color_depth = '32'
    s.cycles.transparent_max_bounces = 32
    b = lambda v: Vector((v[0], -v[2], v[1]))      # Godot -> Blender
    srgb = lambda c: np.where(c <= .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - .055)
    linear = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
    temp = Path(tempfile.mkdtemp()) / 'chart.exr'
    for key, box in json.loads(Path(charts).read_text()).items():
        if only and key != only: continue
        lo, ext = Vector(box['position']), Vector(box['size']); mid = lo + ext / 2; size = ext + Vector((.1, .1, .1))
        scale = min(ATLAS[0] / size.z, (ATLAS[1] - 4) / (3 * size.y + size.x)); up = lambda v: math.ceil(v * scale - 1e-6)
        w, h, d = up(size.z), up(size.y), up(size.x)
        X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
        views = [(-Z, Y, X, 0, 0, w, h), (Z, Y, -X, 0, h, w, h), (Z, X, Y, 0, 2 * h, w, d), (X, Y, Z, 0, 2 * h + d, d, h), (-X, Y, -Z, d, 2 * h + d, d, h)]
        sheets = []
        for orange, whole in ((False, True), (False, False), (True, False)):
            for o in list(bpy.data.objects): bpy.data.objects.remove(o)
            group = car(key, orange, skip=box['hidden']); place(group); flatten(group, key, orange, whole)
            sheet = np.zeros((ATLAS[1], ATLAS[0], 4))
            for right, above, back, x, y, pw, ph in views:
                c = bpy.data.cameras.new('far'); c.type = 'ORTHO'; c.ortho_scale = max(pw, ph) / scale; c.clip_start = .05; c.clip_end = 80
                o = bpy.data.objects.new('far', c); s.collection.objects.link(o); s.camera = o
                m = Matrix.Identity(4)
                for i, axis in enumerate((right, above, back)): m.col[i].xyz = b(axis)
                m.translation = b(mid + back * 30); o.matrix_world = m
                s.render.resolution_x, s.render.resolution_y = pw * 2, ph * 2; s.render.filepath = str(temp)
                bpy.ops.render.render(write_still=True)
                im = bpy.data.images.load(str(temp)); a = np.array(im.pixels[:]).reshape(ph * 2, pw * 2, 4)[::-1]; bpy.data.images.remove(im)
                sheet[y:y + ph, x:x + pw] = a.reshape(ph, 2, pw, 2, 4).mean((1, 3))
            sheets.append(sheet)
        old = bpy.data.images.load(str(PORTED / 'far' / (key + '_colour.png'))); old.colorspace_settings.name = 'Non-Color'
        old.alpha_mode = 'CHANNEL_PACKED'
        was = np.array(old.pixels[:]).reshape(ATLAS[1], ATLAS[0], 4)[::-1]
        outline, blue, new = sheets; base = linear(was[..., :3]); full = blue[..., 3:4]
        # What the painted parts leave of each pixel, then the new paint with the blue picture's dirt.
        rest = np.minimum(np.maximum(base - blue[..., :3], 0), (1 - full) * .30)
        worn = np.clip(1 - base.mean(-1, keepdims=True) / np.maximum(blue[..., :3].mean(-1, keepdims=True), .02), 0, .5) * (full > .98)
        paint = new[..., :3] * (1 - worn * .5) + np.array([.20, .17, .13]) * worn * .5 * full
        done = np.where(full > .004, rest + paint, base)
        # Beside the car what lies next to it goes on, as in the bake: ring by ring outward.
        known = outline[..., 3] > .98; done[~known] = 0
        while not known.all():
            n = np.zeros(known.shape); total = np.zeros(done.shape)
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
                k = np.roll(known, (dy, dx), (0, 1)); n += k; total += np.roll(done, (dy, dx), (0, 1)) * k[..., None]
            ring = ~known & (n > 0); done[ring] = total[ring] / n[ring][:, None]; known |= ring
        made = np.concatenate([np.clip(srgb(done), 0, 1), was[..., 3:]], -1)
        im = bpy.data.images.new('made', ATLAS[0], ATLAS[1], alpha=True); im.colorspace_settings.name = 'Non-Color'; im.alpha_mode = 'CHANNEL_PACKED'
        im.pixels = made[::-1].astype('f4').ravel(); im.filepath_raw = str(Path(out) / (key + '_orange_colour.png')); im.file_format = 'PNG'; im.save()
        print('FAR', key, w, h, d, 'painted', round(float((full > .5).mean()), 3), 'roof', (made[2 * h + d // 2, w // 2, :3] * 255).astype(int))

SHOTS = {
    'nose': nose, 'nose_blue': lambda: nose(False), 'front': front,
    'side': lambda: side('vb_mc'), 'side_dtc': side, 'side_blue': lambda: side('vb_mc', False),
    'train': train, 'train16': lambda: train(16),
    'chair': lambda: saloon('vb_mc', (-7.6, 0, 2.72), (0, -.05, 2.05)), 'chair_blue': lambda: saloon('vb_mc', (-7.6, 0, 2.72), (0, -.05, 2.05), 20, False),
    'chair_back': lambda: saloon('vb_mc', (1.1, .02, 2.5), (-4, -.35, 1.95)),
    'executive': lambda: saloon('vb_tc_ec', (7.0, 0, 2.72), (0, -.05, 2.05)),
    'toilet': lambda: saloon('vb_mc', (-8.7, -.68, 2.75), (-9.4, -1.28, 1.85), 15),
    'cab': cab,
}

if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:]
    shot, out = args[0], args[1]
    if shot == 'far':   # -- far <folder> <charts.json> [model]
        start(16, ATLAS); far(args[2], out, args[3] if len(args) > 3 else None); sys.exit()
    start(int(args[2]) if len(args) > 2 else 48, (int(args[3]), int(args[4])) if len(args) > 4 else (1600, 900))
    SHOTS[shot]()
    if shot == 'toilet': room_light([(-9.2, -1.0, 3.2)], 12, .3)
    bpy.context.scene.render.filepath = str(Path(out).resolve())
    bpy.ops.render.render(write_still=True)
    print('PICTURE', out)
