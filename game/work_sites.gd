extends Node3D
## Engineering work sites at the temporary speed restrictions (R62). The
## simulation owns the restriction (sim/layouts/kerala_coast.gd WORKS and the
## edges' `restriction`); this only renders the gang: high-visibility workers
## in the cess with tools, a flag-man lookout at each end, and the materials
## (new sleepers, ballast, rails) laid out beside the line. Lookouts raise
## their flags as a train approaches; the gang stands back and faces it.
## People are the registered MPFB passenger figures (docs/assets.md).
const Clearance := preload("res://game/scenery_clearance.gd")
const PEOPLE := ["pax_man_trousers", "pax_man_mundu", "pax_man_trousers", "pax_elder_mundu"]
const VIEW := 900.0
const ALERT := 700.0           # metres: lookouts warn the gang of a train
var world: RailWorld
var origin := Vector3.ZERO
var sites: Array = []          # {node, anchor, centre, flags: [Node3D], gang: [{node, home, aside}]}
var _people := {}
var _mat := {}
var _clock := 0.0

static func plan(w: RailWorld) -> Array:
	# One site per work entry: the restricted pieces of that line, in order.
	var out := []
	for z: Dictionary in preload("res://sim/layouts/kerala_coast.gd").WORKS:
		var edges := []
		for id: String in w.graph.edges:
			var e: Dictionary = w.graph.edges[id]
			if e.get("restriction", "") != "works:" + z.work or id.get_slice("_", 2).left(1) != z.lane:continue
			if e.chainage_start < z.to and e.chainage_end > z.from:edges.append(id)
		if not edges.is_empty():out.append({work=z.work, lane=z.lane, edges=edges})
	return out

func setup(w: RailWorld, coordinate_origin: Vector3, geo = null) -> void:
	world = w; origin = coordinate_origin; name = "WorkSites"
	_materials()
	var clearance = Clearance.of(w.graph)
	for group in plan(w):
		preload("res://game/start_screen.gd").beat()
		group.edges.sort_custom(func(a, b):return w.graph.edges[a].chainage_start < w.graph.edges[b].chainage_start)
		var first: String = group.edges[0]; var last: String = group.edges[-1]
		var s0: float = w.graph.edges[first].chainage_start; var s1: float = w.graph.edges[last].chainage_end
		var length := s1 - s0
		var mid := _locate(group.edges, s0 + length * .5)
		var anchor: Vector3 = w.graph.position(mid[0], mid[1])
		var node := Node3D.new(); node.name = "Works_" + group.work.replace(" ", "_")
		node.position = anchor - origin
		add_child(node)
		var site := {node=node, anchor=anchor, centre=anchor, flags=[], gang=[], s0=s0, s1=s1}
		var rng := RandomNumberGenerator.new(); rng.seed = hash(first)
		# Gang: three groups in the middle third; materials between them.
		var k := 0
		for g in 3:
			var at := s0 + length * (.36 + g * .14)
			for m in (3 if g == 1 else 2):
				var spot := _cess(clearance, group.edges, at + m * 2.6 - 2.6, 3.0 + rng.randf() * .8, geo)
				if spot.is_empty():continue
				var person := _worker(PEOPLE[k % PEOPLE.size()], k % 3 == 1, rng)
				_place(node, person, anchor, spot.point, spot.inward)
				site.gang.append({node=person, home=person.position, inward=spot.inward})
				k += 1
		for f in [.3, .5, .66]:
			var spot := _cess(clearance, group.edges, s0 + length * f, 4.6, geo)
			if spot.is_empty():continue
			var heap := _materials_heap(int(f * 10) % 3)
			_place(node, heap, anchor, spot.point, spot.forward.cross(Vector3.UP))
		# Lookouts with flags beyond both ends of the gang.
		for f in [.12, .88]:
			var spot := _cess(clearance, group.edges, s0 + length * f, 3.4, geo)
			if spot.is_empty():continue
			var lookout := _worker("pax_man_trousers", false, rng, true)
			_place(node, lookout, anchor, spot.point, spot.inward)
			if lookout.has_meta("alive"): continue
			var flag := _flag()
			flag.position = Vector3(.32, 1.0, 0)
			lookout.add_child(flag)
			site.flags.append(flag)
		sites.append(site)

func _locate(edges: Array, s: float) -> Array:
	for id in edges:
		var e: Dictionary = world.graph.edges[id]
		if s >= e.chainage_start and s <= e.chainage_end:
			return [id, (s - e.chainage_start) / maxf(1.0, e.chainage_end - e.chainage_start) * e.length]
	var e: Dictionary = world.graph.edges[edges[0]]
	return [edges[0], clampf(s - e.chainage_start, 0, e.length)]

## A clear standing place beside the worked line, away from any other track: the
## gauge's 1.905-2.36 m (docs/lineside-clearance.md) and half a metre for a worker's
## arms and tools or a heap's spread. The worked line itself stands `offset` off.
const CLEAR := 2.9
func _cess(clearance, edges: Array, s: float, offset: float, geo) -> Dictionary:
	var at := _locate(edges, s)
	var p: Vector3 = world.graph.position(at[0], at[1])
	var f: Vector3 = world.graph.tangent(at[0], at[1], 1)
	var left := Vector3.UP.cross(f).normalized()
	for side in [1.0, -1.0]:
		var distance := offset
		while distance < offset + 4.0:
			var c: Vector3 = p + left * side * distance
			if clearance.clear_point(c, minf(CLEAR, distance - .05)):
				var ground: float = p.y - .3
				if geo != null:ground = maxf(geo.ground_at(c.x, c.z), p.y - .45)
				c.y = ground
				return {point=c, inward=-left * side, forward=f}
			distance += .5
	return {}

func _place(parent: Node3D, item: Node3D, anchor: Vector3, point: Vector3, facing: Vector3) -> void:
	parent.add_child(item)
	item.position = point - anchor
	# Figures face -Z: look at the track.
	item.basis = Basis.looking_at(facing.normalized(), Vector3.UP)

func _person(kind: String) -> Mesh:
	if not _people.has(kind):
		var source: Node3D = (load("res://assets/models/people/" + kind + ".glb") as PackedScene).instantiate()
		var mesh: Mesh = null
		var stack: Array = [source]
		while not stack.is_empty() and mesh == null:
			var c = stack.pop_back()
			if c is MeshInstance3D:mesh = c.mesh
			for ch in c.get_children():stack.append(ch)
		source.free()
		_people[kind] = mesh
	return _people[kind]

const LineLife := preload("res://game/line_life.gd")
func _worker(kind: String, crouch: bool, rng: RandomNumberGenerator, lookout := false) -> Node3D:
	# The new people do it themselves (docs/line-life.md): work with the bar, stand clear as the train comes, show the flag.
	var alive := LineLife.somebody(kind.trim_prefix("pax_"), LineLife.LOOKOUT if lookout else LineLife.GANG, LineLife.HIVIS + LineLife.NIGHT + LineLife.RAIN, ["helmet", "red_flag", "umbrella"] if lookout else ["helmet", "bar", "umbrella"], rng.randf(), VIEW)
	if alive != null:
		alive.rotation.y = rng.randf_range(-.3, .3); alive.set_meta("alive", true)
		return alive
	var root := Node3D.new()
	var body := MeshInstance3D.new(); body.mesh = _person(kind)
	body.visibility_range_end = VIEW
	root.add_child(body)
	# High-visibility vest with two reflective bands, and a safety helmet.
	var vest := MeshInstance3D.new(); var shell := CylinderMesh.new()
	shell.top_radius = .2; shell.bottom_radius = .21; shell.height = .52; shell.radial_segments = 10
	vest.mesh = shell; vest.material_override = _mat.vest
	vest.position = Vector3(0, 1.13, -.035); vest.scale = Vector3(1.12, 1, .78)
	vest.visibility_range_end = VIEW
	root.add_child(vest)
	for y in [1.0, 1.2]:
		var band := MeshInstance3D.new(); var ring := CylinderMesh.new()
		ring.top_radius = .214; ring.bottom_radius = .215; ring.height = .035; ring.radial_segments = 10
		band.mesh = ring; band.material_override = _mat.reflective
		band.position = Vector3(0, y, -.035); band.scale = Vector3(1.12, 1, .78)
		band.visibility_range_end = VIEW * .6
		root.add_child(band)
	var helmet := MeshInstance3D.new(); var dome := SphereMesh.new()
	dome.radius = .135; dome.height = .135; dome.is_hemisphere = true; dome.radial_segments = 12; dome.rings = 4
	helmet.mesh = dome; helmet.material_override = _mat.helmet if rng.randf() < .7 else _mat.helmet_white
	helmet.position = Vector3(0, 1.61, -.03)
	helmet.visibility_range_end = VIEW
	root.add_child(helmet)
	# Tools: crowbar, shovel or beater pick held at the side.
	var tool := MeshInstance3D.new(); var shaft := CylinderMesh.new()
	shaft.top_radius = .018; shaft.bottom_radius = .018; shaft.height = 1.45; shaft.radial_segments = 6
	tool.mesh = shaft; tool.material_override = _mat.steel if rng.randf() < .5 else _mat.wood
	tool.position = Vector3(.3, .72, -.12); tool.rotation = Vector3(.12, 0, .08)
	tool.visibility_range_end = VIEW * .5
	root.add_child(tool)
	if crouch:
		body.scale = Vector3(1, .82, 1); vest.position.y *= .82; helmet.position.y *= .82
		for c in root.get_children():
			if c != body and c != vest and c != helmet and c != tool:c.position.y *= .82
	root.rotation.y = rng.randf_range(-.3, .3)
	return root

func _flag() -> Node3D:
	var pivot := Node3D.new()
	var pole := MeshInstance3D.new(); var stick := CylinderMesh.new()
	stick.top_radius = .012; stick.bottom_radius = .012; stick.height = .7
	pole.mesh = stick; pole.material_override = _mat.wood; pole.position = Vector3(0, .35, 0)
	pivot.add_child(pole)
	var cloth := MeshInstance3D.new(); var quad := QuadMesh.new(); quad.size = Vector2(.42, .32)
	cloth.mesh = quad; cloth.material_override = _mat.flag; cloth.position = Vector3(.22, .58, 0)
	if preload("res://game/world_motion.gd").enabled(): # agent motion: the lookout's flag flies in the wind (docs/world-motion.md)
		quad.subdivide_width = 5; cloth.material_override = preload("res://game/world_motion.gd").lookout_flag()
	pivot.add_child(cloth)
	for c in pivot.get_children():(c as GeometryInstance3D).visibility_range_end = VIEW
	pivot.rotation.z = 1.9   # held down by the side until a train comes
	return pivot

func _materials_heap(kind: int) -> Node3D:
	var root := Node3D.new()
	match kind:
		0:  # stacked PSC sleepers
			for layer in 4:
				for i in 5:
					var box := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(2.75, .21, .25)
					box.mesh = b; box.material_override = _mat.concrete
					box.position = Vector3(0, .105 + layer * .23, (i - 2) * .32 + (.16 if layer % 2 else 0.0))
					box.visibility_range_end = VIEW
					root.add_child(box)
		1:  # ballast heap
			var heap := MeshInstance3D.new(); var cone := CylinderMesh.new()
			cone.top_radius = .35; cone.bottom_radius = 1.9; cone.height = .85; cone.radial_segments = 12
			heap.mesh = cone; heap.material_override = _mat.ballast; heap.position.y = .42
			heap.scale = Vector3(1.6, 1, .9); heap.visibility_range_end = VIEW
			root.add_child(heap)
		_:  # new rails lying in the cess along the line: local X (_place turns -Z across
			# it; a rotation here was overwritten there and the rails lay across the tracks)
			for i in 3:
				var rail := MeshInstance3D.new(); var r := BoxMesh.new(); r.size = Vector3(13.0, .16, .07)
				rail.mesh = r; rail.material_override = _mat.rail
				rail.position = Vector3(0, .08, i * .32 - .32); rail.visibility_range_end = VIEW
				root.add_child(rail)
	return root

func _materials() -> void:
	for pair in [["vest", Color("ff6a10"), .55, 0.0, .35], ["reflective", Color("d9dcd6"), .3, .5, .0],
			["helmet", Color("f0b81c"), .4, 0.0, 0.0], ["helmet_white", Color("e8e6de"), .4, 0.0, 0.0],
			["steel", Color("4d4f4c"), .5, .7, 0.0], ["wood", Color("6b4a2c"), .85, 0.0, 0.0],
			["flag", Color("c81e1e"), .8, 0.0, .15], ["concrete", Color("a8a59c"), .92, 0.0, 0.0],
			["ballast", Color("77736c"), 1.0, 0.0, 0.0], ["rail", Color("5a4b40"), .6, .6, 0.0]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = pair[1]; m.roughness = pair[2]; m.metallic = pair[3]
		if pair[4] > 0.0:
			m.emission_enabled = true; m.emission = pair[1]; m.emission_energy_multiplier = pair[4]
		if pair[0] == "flag":m.cull_mode = BaseMaterial3D.CULL_DISABLED
		preload("res://game/weather_soak.gd").add(m, float({vest = .55, flag = .7, wood = .7, concrete = .7, ballast = .6}.get(pair[0], .1)))
		_mat[pair[0]] = m

func rebase(coordinate_origin: Vector3) -> void:
	origin = coordinate_origin
	for site in sites:site.node.position = site.anchor - origin

func _process(delta: float) -> void:
	if world == null:return
	_clock += delta
	if _clock < .2:return
	_clock = 0.0
	# Where the trains' heads are, once for all sites; and only for sites whose people can be seen soon.
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var heads := PackedVector3Array()
	for site in sites:
		if camera != null and site.node.global_position.distance_to(camera.global_position) > VIEW + 400.0: continue
		if heads.is_empty():
			for t: Train in world.active_trains(): heads.append(world.graph.position(t.path[0].edge, t.head_s))
		var near := INF
		for p: Vector3 in heads: near = minf(near, p.distance_to(site.anchor))
		var alert := near < ALERT
		for flag: Node3D in site.flags:
			flag.rotation.z = lerpf(flag.rotation.z, .35 if alert else 1.9, .35)
		for member in site.gang:
			# Stand back a pace from the track while a train passes.
			var target: Vector3 = member.home - member.inward * (.9 if alert else 0.0)
			member.node.position = member.node.position.lerp(target, .3)
