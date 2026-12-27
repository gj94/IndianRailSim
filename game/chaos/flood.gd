extends Node3D
## A flooded piece of line (docs/chaos-nature.md): brown water, level across, over the sleepers and the low ground to
## both sides, meeting the land by the shape of the land; a marked post beside it; afterwards silt on the ballast and a
## line of straw and leaves where it stood. What is drawn is the row's `water` and `stage` alone (docs/chaos-contract.md).
## The surface is a mesh of its own (game/shaders/chaos_flood.gdshader); the track's wetness shaders are not touched.
const Way := preload("res://game/chaos/way.gd")
const TEX := "res://assets/textures/chaos/"
const BEYOND := 60.0            # metres past the event's ends in which it runs out
const STEP := 4.0
const REACH := [3.55, 5.0, 7.0, 9.5, 12.5, 16.0, 20.5, 26.0, 33.0, 42.0, 53.0, 66.0, 80.0]
const ROWS_A_STEP := 2
const STRAWS := 5
const NEAR := 260.0             # the wake and the splashes only this near
const BOGIES := 14
const WATER_LAYER := 1 << 17    # the silt on the ground is not to colour the water over it
static var _shared := {}

var view
var kit
var row := {}
var anchor := Vector3.ZERO
var ready_to_show := false
var _line: Array = []
var _roads: Array = []
var _done := 0
var _columns := 0
var _data := {}
var _surface: MeshInstance3D
var _water: ShaderMaterial
var _splash: MultiMeshInstance3D
var _mud: Array = []
var _wrack: MultiMeshInstance3D
var _man: Node3D
var _shown := -9.0             # the height drawn now, eased to the row's
var _train_near := false
var _wakes := [{id = "", life = 0.0, front = 0.0, rear = 0.0, speed = 0.0, lane = 0.0}, {id = "", life = 0.0, front = 0.0, rear = 0.0, speed = 0.0, lane = 0.0}]
var _pack := PackedFloat32Array()

static func shared() -> Dictionary:
	if not _shared.is_empty(): return _shared
	var noise: Texture2D = load(TEX + "flood_noise.png")
	var water := ShaderMaterial.new(); water.shader = load("res://game/shaders/chaos_flood.gdshader")
	water.set_shader_parameter("noise_tex", noise)
	var drops := ShaderMaterial.new(); drops.shader = load("res://game/shaders/chaos_splash.gdshader")
	drops.set_shader_parameter("noise_tex", noise)
	var post := StandardMaterial3D.new(); post.albedo_texture = load(TEX + "gauge.png"); post.roughness = .7
	post.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var straw := StandardMaterial3D.new(); straw.vertex_color_use_as_albedo = true; straw.roughness = .8; straw.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shared = {water = water, drops = drops, post = post, straw = straw, mud = load(TEX + "mud.png"), mud_orm = load(TEX + "mud_orm.png"),
		quads = _splash_mesh(), wrack = _wrack_mesh(), gauge = _post_mesh()}
	return _shared

## Everything this kind draws, once each, to be seen behind the loading screen.
static func warm(_kit = null) -> Array:
	var s := shared()
	var out := []
	var pane := MeshInstance3D.new(); pane.mesh = _plain_water(); pane.material_override = s.water; out.append(pane)
	for pair in [[s.quads, s.drops], [s.wrack, s.straw]]:
		var drops: bool = pair[1] == s.drops
		var some := MultiMesh.new(); some.transform_format = MultiMesh.TRANSFORM_3D; some.use_custom_data = drops; some.mesh = pair[0]; some.instance_count = 1
		var one := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, .3, 0, 0, 1, 0])
		if drops: one.append_array(PackedFloat32Array([.3, 1.0, 0, 0]))
		some.buffer = one
		var node := MultiMeshInstance3D.new(); node.multimesh = some; node.material_override = pair[1]; out.append(node)
	var post := MeshInstance3D.new(); post.mesh = s.gauge; post.material_override = s.post; out.append(post)
	out.append(_patch(1.0))
	if _kit != null: out.append_array(Way.men(_kit, ["staff"], ["man_mundu"]))
	return out

static func _patch(strength: float) -> Decal:
	var s := shared()
	var d := Decal.new(); d.texture_albedo = s.mud; d.texture_orm = s.mud_orm
	d.cull_mask = 1048575 & ~WATER_LAYER; d.size = Vector3(9, 1.0, 26); d.upper_fade = .2; d.lower_fade = .2; d.modulate = Color(.60, .63, .68, strength)
	d.distance_fade_enabled = true; d.distance_fade_begin = 260.0; d.distance_fade_length = 80.0
	return d

func setup(chaos_view, first: Dictionary) -> void:
	view = chaos_view; row = first; kit = view.kit; anchor = get_meta("anchor")
	set_process(false)
	view.later(self, _lay_out)

func _lay_out() -> void:
	shared()
	var g: TrackGraph = view.world.graph
	var half: float = maxf(20.0, float(row.metres) * .5) + BEYOND
	_line = Way.rows(g, row.edge, row.s, -half, half, STEP)
	view.later(self, func(): _roads = Way.beside(view.world.graph, _line))
	view.later(self, _begin)

func _begin() -> void:
	_water = _shared.water.duplicate()
	var rng := RandomNumberGenerator.new(); rng.seed = int(row.seed)
	# It runs across the line, from the higher ground's side to the other.
	var mid: Dictionary = Way.at(_line, 0.0)
	var high: float = _land(anchor.x + mid.r.x * 45.0, anchor.z + mid.r.z * 45.0) - _land(anchor.x - mid.r.x * 45.0, anchor.z - mid.r.z * 45.0)
	var way: Vector3 = (mid.r * (-1.0 if high > 0.0 else 1.0) + mid.f * rng.randf_range(-.5, .5)).normalized() * rng.randf_range(.12, .20)
	_water.set_shader_parameter("drift", Vector2(way.x, way.z))
	_start_mesh()
	for k in ceili(_line.size() / float(ROWS_A_STEP)): view.later(self, _some_rows)
	for step in [_finish, _post, _splashes_made, _silt] + range(STRAWS).map(func(i): return _straw.bind(i)) + [_wrack_made, _patrolman]: view.later(self, step)
	view.later(self, func(): ready_to_show = true; show_row(row))

func _some_rows() -> void:
	for k in ROWS_A_STEP:
		if _done < _line.size(): _row_of(_done); _done += 1

func _start_mesh() -> void:
	var n: int = _roads[0].size()
	_columns = REACH.size() * 2 + n * 3 + (n - 1)    # each road's centre and its ballast's two toes; the middles between
	_data = {v = PackedVector3Array(), n = PackedVector3Array(), uv = PackedVector2Array(), uv2 = PackedVector2Array(), c = PackedFloat32Array(), tops = []}
	# The rail top along the line: the water lies by this, evened out.
	for r: Dictionary in _line: _data.tops.append(r.p.y - anchor.y + Way.RAIL_TOP)

func _row_of(k: int) -> void:
	var r: Dictionary = _line[k]
	var roads: Array = _roads[k]
	var top := 0.0; var count := 0
	for j in range(maxi(0, k - 4), mini(_line.size(), k + 5)): top += _data.tops[j]; count += 1
	top /= count
	var out: float = absf(r.a) - float(row.metres) * .5
	var sunk := smoothstep(0.0, BEYOND, out) * 1.25
	var ends := 1.0 - smoothstep(BEYOND * .35, BEYOND, out)
	# The outline wanders: no straight edge on open ground.
	var wander: float = .82 + .18 * sin(r.a * .061 + float(int(row.seed) % 97)) * sin(r.a * .023 + 1.7)
	var offsets := []
	for i in range(REACH.size() - 1, -1, -1): offsets.append(roads[0] - REACH[i])
	for i in roads.size():
		if i > 0: offsets.append((roads[i - 1] + roads[i]) * .5)
		for o in [-2.66, 0.0, 2.66]:
			# (Roads closer than their beds are wide: the toes stop short of the middle.)
			var x: float = roads[i] + o
			if i > 0: x = maxf(x, (roads[i - 1] + roads[i]) * .5 + .01)
			if i < roads.size() - 1: x = minf(x, (roads[i] + roads[i + 1]) * .5 - .01)
			offsets.append(x)
	for x in REACH: offsets.append(roads[-1] + x)
	for o: float in offsets:
		var p: Vector3 = r.p + r.r * o
		var near := INF
		for x: float in roads: near = minf(near, absf(o - x))
		var ground: float = _land(p.x, p.z) - anchor.y
		if near < 4.4: ground = maxf(ground, r.p.y - anchor.y - lerpf(.11, .72, smoothstep(3.55, 4.45, near)))
		var side := 1.0 - smoothstep(26.0 * wander, REACH[-1] * wander, near)
		_data.v.append(Vector3(p.x - anchor.x, top, p.z - anchor.z)); _data.n.append(r.f)
		_data.uv.append(Vector2(o, r.a)); _data.uv2.append(Vector2(ground, r.p.y - anchor.y))
		_data.c.append_array(PackedFloat32Array([near, minf(side, ends), top, sunk]))
	if k == 0: return
	for c in _columns - 1:
		var a := (k - 1) * _columns + c
		_index.append_array(PackedInt32Array([a, a + _columns, a + 1, a + 1, a + _columns, a + _columns + 1]))

var _index := PackedInt32Array()

func _finish() -> void:
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _data.v; arrays[Mesh.ARRAY_NORMAL] = _data.n; arrays[Mesh.ARRAY_TEX_UV] = _data.uv; arrays[Mesh.ARRAY_TEX_UV2] = _data.uv2
	arrays[Mesh.ARRAY_CUSTOM0] = _data.c; arrays[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_surface = MeshInstance3D.new(); _surface.name = "Water"; _surface.mesh = mesh; _surface.material_override = _water
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _surface.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; _surface.layers = WATER_LAYER
	_surface.extra_cull_margin = 2.0; _surface.visible = false
	add_child(_surface)
	_data = {}; _index = PackedInt32Array()

func _rng(more: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new(); rng.seed = int(row.seed) + more
	return rng

func _post() -> void:
	var side: float = float(row.side) if int(row.side) != 0 else 1.0
	var here: Dictionary = Way.at(_line, 5.0)
	var foot: Vector3 = here.p + here.r * side * 3.15
	var post := MeshInstance3D.new(); post.name = "Gauge"; post.mesh = _shared.gauge; post.material_override = _shared.post
	# Its marks count from the rail's top.
	post.transform = Transform3D(Basis.looking_at(here.f, Vector3.UP) * Basis(Vector3.UP, .35 * side), Vector3(foot.x, here.p.y + Way.RAIL_TOP, foot.z) - anchor)
	post.visibility_range_end = 220.0
	add_child(post)

func _splashes_made() -> void:
	var some := MultiMesh.new(); some.transform_format = MultiMesh.TRANSFORM_3D; some.use_custom_data = true; some.mesh = _shared.quads; some.instance_count = BOGIES
	_pack.resize(BOGIES * 16); _pack.fill(0.0); some.buffer = _pack
	some.custom_aabb = AABB(Vector3(-200, -5, -200), Vector3(400, 10, 400))
	_splash = MultiMeshInstance3D.new(); _splash.name = "Splashes"; _splash.multimesh = some; _splash.material_override = _shared.drops
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _splash.visible = false
	add_child(_splash)

func _silt() -> void:
	var rng := _rng(7)
	# Silt over the ballast, end to end, and a few wider patches beside it.
	var half: float = float(row.metres) * .5
	var a := -half - 6.0; var turn := 0
	while a < half + 6.0 and _mud.size() < 12:
		var r: Dictionary = Way.at(_line, a + 12.0)
		var d := _patch(0.0); d.size = Vector3(rng.randf_range(8.0, 11.0), 1.0, 27.0)
		d.transform = Transform3D(Basis.looking_at(r.f if turn % 2 else -r.f, Vector3.UP), r.p - anchor + r.r * rng.randf_range(-.8, .8))
		add_child(d); _mud.append([d, rng.randf_range(.75, 1.0)])
		a += 21.0; turn += 1
	for k in 4:
		var r: Dictionary = Way.at(_line, rng.randf_range(-half, half))
		var p: Vector3 = r.p + r.r * rng.randf_range(7.0, 11.0) * (1.0 if k % 2 else -1.0)
		var d := _patch(0.0); d.size = Vector3(rng.randf_range(9.0, 14.0), 2.4, rng.randf_range(18.0, 30.0))
		d.transform = Transform3D(Basis.looking_at(r.f, Vector3.UP), Vector3(p.x, _land(p.x, p.z), p.z) - anchor)
		add_child(d); _mud.append([d, .8])

var _heaps := PackedFloat32Array()
func _straw(part: int) -> void:
	var rng := _rng(8 + part)
	# The line of what floated, where the water stood: along the shoulders, against the rails, on the cess.
	var a: float = float(row.metres) * (part / float(STRAWS) - .5); var end: float = a + float(row.metres) / STRAWS; var count := 0
	while a < end and count < 420 / STRAWS:
		a += rng.randf_range(.25, 1.1)
		var r: Dictionary = Way.at(_line, a)
		var wave := .16 * sin(a * .35) + .08 * sin(a * 1.1 + 2.0)
		var spots := [[1.78 + wave, .30], [-1.78 - wave * .7, .30], [2.95 + wave * 2.0, -.10], [-2.95 + wave * 2.0, -.10], [.80, .285], [-.95, .285]]
		var spot: Array = spots[rng.randi() % spots.size()]
		var p: Vector3 = r.p - anchor + r.r * spot[0] + Vector3(0, spot[1] + .012, 0)
		var b := Basis(Vector3.UP, atan2(r.f.x, r.f.z) + rng.randf_range(-.5, .5)).scaled(Vector3.ONE * rng.randf_range(.6, 1.5))
		_heaps.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z])); count += 1

func _wrack_made() -> void:
	var litter := MultiMesh.new(); litter.transform_format = MultiMesh.TRANSFORM_3D; litter.mesh = _shared.wrack; litter.instance_count = _heaps.size() / 12; litter.buffer = _heaps; _heaps = PackedFloat32Array()
	_wrack = MultiMeshInstance3D.new(); _wrack.name = "Wrack"; _wrack.multimesh = litter; _wrack.material_override = _shared.straw
	_wrack.visibility_range_end = 140.0; _wrack.visible = false; _wrack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wrack)

## The patrolman who watches it: at the edge of the water, feeling the ground before him with his staff.
func _patrolman() -> void:
	if kit == null: return
	# (There the water is only as deep as his sandals: _some_rows() lets it run out over BEYOND.)
	var at: Dictionary = kit.along(row.edge, row.s, float(row.metres) * .5 + 27.0)
	var side: int = (int(row.side) if int(row.side) != 0 else 1) * int(at.way)
	var place: Dictionary = kit.clear_place(at.edge, at.s, side, 3.5)
	if place.is_empty(): return
	var stands: Transform3D = kit.beside(place.edge, place.s, place.side, place.metres, anchor)
	var over := Vector3(-stands.origin.x, 0, -stands.origin.z)      # (the middle of it is this part's own place)
	if over.length() > 1.0: stands.basis = Basis.looking_at(over.normalized(), Vector3.UP)
	_man = Node3D.new(); _man.name = "Patrolman"; add_child(_man)
	kit.man(_man, {pose = "staff", person = "man_mundu", at = stands, seed = fposmod(int(row.seed) * .618, 1.0)})

func show_row(now: Dictionary) -> void:
	row = now
	if not ready_to_show: return
	var stage := str(row.stage)
	var water: float = float(row.get("water", -1.0)) if stage != "after" else -1.0
	if absf(water - _shown) > .08: _shown = water      # just come to: no easing
	var left := 1.0 if stage in ["after", "falling"] else (clampf((float(row.clock) - float(row.since)) / 240.0, 0.0, 1.0) if stage == "water" else 0.0)
	for pair in _mud:
		(pair[0] as Decal).modulate.a = pair[1] * left; (pair[0] as Decal).visible = left > .01
	_wrack.visible = stage in ["after", "falling"]
	_surface.visible = water > -.95
	if _man != null: _man.visible = stage != "after"
	_find_trains()
	_put()
	_tell_people()
	set_process(_surface.visible)

func _put() -> void:
	_water.set_shader_parameter("flood_level", _shown)

## Those who are always about beside the line (game/line_life.gd) are not to stand in it: their shaders leave out who
## has his feet under this height within this radius. (Four times a second; the scene's own coordinates.)
static var _telling = null
var _told := Vector3.INF
func _tell_people() -> void:
	if not ProjectSettings.has_setting("shader_globals/chaos_water"): return
	if _telling != null and is_instance_valid(_telling) and _telling != self and _telling._eye_from_here() < _eye_from_here(): return
	_telling = self; _told = global_position
	var on: bool = _surface.visible
	RenderingServer.global_shader_parameter_set(&"chaos_water", Vector4(global_position.x, global_position.y + Way.RAIL_TOP + _shown, global_position.z, float(row.metres) * .5 + 45.0) if on else Vector4.ZERO)

func _exit_tree() -> void:
	if _telling == self:
		_telling = null
		RenderingServer.global_shader_parameter_set(&"chaos_water", Vector4.ZERO)

func _process(delta: float) -> void:
	var water: float = float(row.get("water", -1.0))
	if absf(water - _shown) > .00005:
		_shown = move_toward(lerpf(_shown, water, 1.0 - exp(-delta * 1.5)), water, delta * .0002); _put()
	if _telling == self and global_position != _told: _tell_people()    # (the scene was moved to a new origin)
	if _train_near: _wake(delta)

# ------------------------------------------------------------------ a train in the water

func _eye_from_here() -> float:
	var eye = _eye()
	return INF if eye == null else (eye as Vector3).length()

## The camera, from this part's own place.
func _eye():
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return null if camera == null else camera.global_position - global_position

## Which trains are in it or close by (with show_row, four times a second at most).
func _find_trains() -> void:
	_train_near = _wakes.any(func(w): return w.life > 0.0)
	if not _surface.visible or _eye_from_here() > NEAR + float(row.metres): return
	var g: TrackGraph = view.world.graph
	for t: Train in view.world.active_trains():
		if t.path.is_empty(): continue
		var head: Vector3 = g.position(t.path[0].edge, t.head_s)
		if head.distance_to(anchor) > float(row.metres) + t.length + 60.0: continue
		var place = _measure(head)
		if place == null: continue
		var slot := -1
		for k in 2:
			if _wakes[k].id == t.id: slot = k; break
			if slot < 0 and _wakes[k].id.is_empty(): slot = k
		if slot < 0: continue
		if _wakes[slot].id != t.id: _wakes[slot] = {id = t.id, life = .001, front = place.x, rear = place.x, speed = 0.0, lane = place.y}
		_train_near = true

## Metres along and across of a place on the railway, in the water's own measure (null when it is on no road of it).
func _measure(p: Vector3):
	var best := INF; var found := Vector2(0, INF)
	for r: Dictionary in _line:
		var d: Vector3 = p - r.p
		var far := d.length_squared()
		if far < best: best = far; found = Vector2(r.a + d.dot(r.f), d.dot(r.r))
	return found if absf(found.y) < 14.0 else null

func _wake(delta: float) -> void:
	var g: TrackGraph = view.world.graph
	var lines := []; var lives := []; var any := false
	var on := []
	for w: Dictionary in _wakes:
		var t: Train = view.world.trains.get(w.id) if not w.id.is_empty() else null
		if t != null and not t.path.is_empty():
			var way := signf(g.tangent(t.path[0].edge, t.head_s, t.path[0].dir).dot(_line[_line.size() / 2].f))
			var place = _measure(g.position(t.path[0].edge, t.head_s))
			w.speed = absf(t.speed) * way
			# Steps come thirty times a second: carried on between them, drawn gently to the true place.
			w.front += w.speed * delta
			if place != null:
				w.front = place.x if absf(place.x - w.front) > 3.0 else lerpf(w.front, place.x, minf(1.0, delta * 8.0))
				w.lane = lerpf(w.lane, place.y, minf(1.0, delta * 4.0))
			w.rear = w.front - way * t.length
			w.life = move_toward(w.life, clampf(absf(t.speed) / 1.2, 0.0, 1.0), delta * .5)
			var ends: float = float(row.metres) * .5 + BEYOND
			if w.rear * way > ends + 25.0 or w.front * way < -ends - 80.0: w.id = ""; w.life = 0.0
			else: on.append(w)
		else:
			w.id = ""; w.life = move_toward(w.life, 0.0, delta * .25)
		any = any or w.life > 0.0 or not w.id.is_empty()
		lines.append(Vector4(w.front, w.rear, w.speed if absf(w.speed) > .01 else .01, w.lane)); lives.append(w.life)
	_water.set_shader_parameter("wake", lines); _water.set_shader_parameter("wake_life", PackedFloat32Array(lives))
	_splashes(on)
	_train_near = any

func _splashes(on: Array) -> void:
	var eye = _eye()
	var count := 0
	if eye != null and _shown > -.16 and not on.is_empty():
		_pack.fill(0.0)
		var from: Vector3 = eye
		for w: Dictionary in on:
			if absf(w.speed) < .8: continue
			var way := signf(w.speed); var length := absf(w.front - w.rear)
			var hard := clampf(absf(w.speed) / 4.5, .2, 1.3) * smoothstep(-.16, .0, _shown)
			var b := 0
			while count < BOGIES:
				var behind := floorf(b * .5) * 23.2 + (4.2 if b % 2 == 0 else 19.0)
				b += 1
				if behind > length: break
				var a: float = w.front - way * behind
				if absf(a) > float(row.metres) * .5 + 20.0: continue
				var r: Dictionary = Way.at(_line, a)
				var p: Vector3 = r.p - anchor + r.r * w.lane + Vector3(0, Way.RAIL_TOP + _shown, 0)
				if p.distance_squared_to(from) > 90.0 * 90.0: continue
				var x: Vector3 = r.f * way; var z := x.cross(Vector3.UP); var i := count * 16
				_pack[i] = x.x; _pack[i + 2] = z.x; _pack[i + 3] = p.x; _pack[i + 5] = 1.0; _pack[i + 7] = p.y
				_pack[i + 8] = x.z; _pack[i + 10] = z.z; _pack[i + 11] = p.z; _pack[i + 12] = fposmod(b * .618, 1.0); _pack[i + 13] = hard
				count += 1
	if count > 0: _splash.multimesh.buffer = _pack
	_splash.visible = count > 0

# ------------------------------------------------------------------ meshes

static func _plain_water() -> ArrayMesh:
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-2, 0, 2), Vector3(-2, 0, -2), Vector3(2, 0, 2), Vector3(2, 0, -2)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(-2, 0), Vector2(-2, 4), Vector2(2, 0), Vector2(2, 4)])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(-3, -1), Vector2(-3, -1), Vector2(-3, -1), Vector2(-3, -1)])
	arrays[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([2, 1, 1, 0, 2, 1, 1, 0, 2, 1, 1, 0, 2, 1, 1, 0]); arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh

static func _splash_mesh() -> ArrayMesh:
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var index := PackedInt32Array()
	for q in 16:
		for c in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]: v.append(Vector3(c.x, c.y, q * .01)); uv.append(c); uv2.append(Vector2(q, 0))
		index.append_array(PackedInt32Array([q * 4, q * 4 + 1, q * 4 + 2, q * 4 + 2, q * 4 + 1, q * 4 + 3]))
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_TEX_UV2] = uv2; arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## The marked post, 20 cm wide: 60 cm over the rail's top and 1 m under it, marked on both faces.
static func _post_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := .10; var t := .035; var up := .60; var down := -1.0
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * .5)
		var half := w if side % 2 == 0 else t; var out := t if side % 2 == 0 else w
		var u0 := 0.0 if side % 2 == 0 else .45; var u1 := 1.0 if side % 2 == 0 else .55
		var q := [Vector3(-half, down, out), Vector3(half, down, out), Vector3(-half, up, out), Vector3(half, up, out)]
		var uv := [Vector2(u0, 1), Vector2(u1, 1), Vector2(u0, 0), Vector2(u1, 0)]
		for i in [0, 2, 1, 1, 2, 3]: st.set_normal(turn * Vector3.BACK); st.set_uv(uv[i]); st.add_vertex(turn * q[i])
	for p in [[Vector3(-w, up, t), Vector3(-w, up, -t), Vector3(w, up, t)], [Vector3(w, up, t), Vector3(-w, up, -t), Vector3(w, up, -t)]]:
		for v in p: st.set_normal(Vector3.UP); st.set_uv(Vector2(.7, .02)); st.add_vertex(v)
	return st.commit()

## A small tangle of straw, leaves and twigs, about half a metre long.
static func _wrack_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 26:
		var leaf := k % 3 == 0
		var at := Vector3(rng.randfn() * .05, rng.randf() * .025, rng.randf_range(-.28, .28))
		var d: Vector3 = (Basis(Vector3.UP, rng.randfn() * .7) * Vector3(0, rng.randf_range(-.12, .16), 1)).normalized() * (rng.randf_range(.03, .06) if leaf else rng.randf_range(.06, .22))
		var s: Vector3 = d.cross(Vector3.UP).normalized() * (rng.randf_range(.012, .024) if leaf else .0035)
		var colour := Color(.20, .15, .07).lerp(Color(.09, .06, .035), rng.randf()) if leaf else Color(.34, .27, .15).lerp(Color(.12, .08, .05), rng.randf())
		var quad := [at - d, at - s, at + s, at + d] if leaf else [at - d - s, at - d + s, at + d - s, at + d + s]
		for i in [0, 1, 2, 2, 1, 3]: st.set_normal(Vector3.UP); st.set_color(colour); st.add_vertex(quad[i])
	return st.commit()

## For the ear (game/chaos/sounds.gd): the wheels in the water nearest to `ear` (absolute): {at (absolute), speed}, {} if none.
func wheels(ear: Vector3) -> Dictionary:
	if not _train_near or _shown < -.18: return {}
	var here = _measure(ear)
	var a: float = here.x if here != null else 0.0
	var ends: float = float(row.metres) * .5; var best := {}; var least := INF
	for w: Dictionary in _wakes:
		if w.id.is_empty() or absf(w.speed) < .4: continue
		var from := maxf(minf(w.front, w.rear), -ends); var to := minf(maxf(w.front, w.rear), ends)
		if from >= to: continue
		var at := clampf(a, from, to)
		if absf(at - a) + absf(w.lane) >= least: continue
		least = absf(at - a) + absf(w.lane)
		var place: Vector3 = Way.at(_line, at).p if Way.at(_line, at) is Dictionary else anchor
		best = {at = place, speed = absf(w.speed)}
	return best

## The ground's height; without a map (tests) a metre under the track.
func _land(x: float, z: float) -> float: return view.geo.ground_at(x, z) if view.geo != null else anchor.y - 1.0
