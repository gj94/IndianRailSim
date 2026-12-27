"""Fittings of the author's own WAP7 cab, kept for the other cabs: parts/cab_fittings.blend.

    blender --background WAP7_detail_v02.blend --python tools/blender/pick_cab_parts.py

The source is gj94's wap7_photoreal_v02 (components/cab_interiors.py); it is not in the
repository, the picked parts are. Each group becomes one mesh in the driver's frame (X right,
Y forward, Z up), where it stood in the WAP7, modifiers applied, materials by name.
cab_kit.borrow() sets it into another cab.
"""
import bpy, os, re, sys
from mathutils import Matrix
GROUPS = {   # name: patterns of source objects ("Driver" is the left, "1" the left-hand fan)
    'seat': r'Driver_seat_(?!.*stitch).*',
    'fan': r'Crew_fan_1_(?!wall_base|support|power_lead).*',
    'ceiling_light': r'Ceiling_(tube_light|light)_.*@left',
    'ceiling_vent': r'Ceiling_vent_.*',
    'task_lamp': r'Desk_task_lamp_.*@left',
    'blind': r'Blind_.*@left',
    'rear_door': r'Rear_door_.*',
    'pedal': r'PVEF_.*',
    'footboard': r'(Driver_inclined_footboard|Footboard_).*',
    'heater': r'Footwell_heater_.*',
    'pedestal': r'Desk_(central|pedestal|access).*',
    'door_handle': r'Side_door_(handle|latch|lock).*@left',
    'socket': r'Side_service_socket_.*@left',
    'conduit': r'(Rear_bulkhead_visible_conduit|Conduit_P_).*@left',
}
TURN = Matrix(((0, -1, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))      # source: x ahead, y left
here = os.path.dirname(os.path.abspath(__file__)); deps = bpy.context.evaluated_depsgraph_get(); made = []
def middle(o): c = [o.matrix_world @ v.co for v in o.data.vertices] if o.type == 'MESH' else [o.matrix_world.translation]; return sum(p.y for p in c) / max(1, len(c))
for name, pattern in GROUPS.items():
    left = pattern.endswith('@left'); rule = re.compile('CABV02_1_' + pattern.removesuffix('@left')); verts, faces, mats, smooth, which = [], [], [], [], []
    for o in bpy.data.objects:
        if not rule.fullmatch(re.sub(r'\.\d+$', '', o.name)) or o.type not in ('MESH', 'CURVE'): continue
        if left and middle(o) < 0: continue
        me = o.evaluated_get(deps).to_mesh(); m = TURN @ o.matrix_world; b = len(verts); flip = m.determinant() < 0
        verts += [tuple(m @ v.co) for v in me.vertices]
        for p in me.polygons:
            s = me.materials[p.material_index].name if me.materials else 'none'; s = re.sub(r'\.\d+$', '', s).replace('CABV02_', '').replace('SURFV02_', '')
            if s not in mats: mats.append(s)
            f = [b + i for i in p.vertices]; faces.append(f[::-1] if flip else f); smooth.append(p.use_smooth); which.append(mats.index(s))
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces)
    for s in mats: me.materials.append(bpy.data.materials.get('PART_' + s) or bpy.data.materials.new('PART_' + s))
    for p, s, k in zip(me.polygons, smooth, which): p.use_smooth = s; p.material_index = k
    o = bpy.data.objects.new(name, me); made.append(o)
    lo = [min(v[k] for v in verts) for k in range(3)]; hi = [max(v[k] for v in verts) for k in range(3)]; me.calc_loop_triangles()
    print('PART', name, len(me.loop_triangles), [round(q, 3) for q in lo], [round(q, 3) for q in hi], mats)
for s in {m.name for o in made for m in o.data.materials}:
    old = bpy.data.materials.get('CABV02_' + s[5:]) or bpy.data.materials.get('SURFV02_' + s[5:]); p = old and old.node_tree.nodes.get('Principled BSDF')
    if p: print('MAT', s[5:], [round(q, 3) for q in p.inputs['Base Color'].default_value[:3]], p.inputs['Metallic'].default_value, round(p.inputs['Roughness'].default_value, 2), p.inputs['Base Color'].is_linked)
os.makedirs(os.path.join(here, 'parts'), exist_ok=True)
sys.path.insert(0, here); import cab_slim
for o in made: bpy.context.scene.collection.objects.link(o); cab_slim.slim(o)      # (the source's small boxes and screws have 188 and 252 triangles)
bpy.data.libraries.write(os.path.join(here, 'parts', 'cab_fittings.blend'), set(made), compress=True)
