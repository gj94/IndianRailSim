extends Node3D
## Distant hills: coarse SRTM terrain (data/terrain/horizon) from the edge of
## the streamed world out to RADIUS. Render only; it never feeds simulation,
## clearance or the prepared timetables. See tools/maps/build_horizon.py.
const ROOT := "res://data/terrain/horizon/"
const RADIUS := 42000.0
const KEEP := 48000.0
const FINE_RANGE := 18000.0
const SINK := 3.0 # stays under the detailed terrain where both are drawn
const SEA := -32768
var tile_size := 8192
var samples := 65
var step := 128.0
var tiles := {}       # Vector2i -> true (available)
var built := {}       # Vector2i -> Node3D
var material: ShaderMaterial
var coordinate_origin := Vector3.ZERO
var _focus := Vector3(INF, 0, INF)
var _pending: Array = []
## The Palakkad gap's wind farms (game/wind_turbines.gd), with the Palakkad line on.
var wind: Node3D
## The dry-country tint is drawn (the Palakkad line is on).
var _dry := false

static func available() -> bool:
	return FileAccess.file_exists(ROOT + "index.json")

## Tiles a further line brought (index `with_lines`: switch -> keys), kept to that line: with
## its switch off they are neither drawn nor read for the ground (game/geographic_data.gd).
static var _off := {}
static var _off_for := ""
static func keys_switched_off() -> Dictionary:
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	var state := ""
	for name: String in Kerala.EXTRA_LINES: state += "1" if Kerala.branch_lines and Kerala.switch_on(name) else "0"
	if state == _off_for: return _off
	_off = {}; _off_for = state
	if not available(): return _off
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "index.json"))
	for name: String in index.get("with_lines", {}):
		if Kerala.branch_lines and Kerala.switch_on(name): continue
		for t in index.with_lines[name]: _off[Vector2i(int(t[0]), int(t[1]))] = true
	return _off

func setup(noise: Texture2D, origin: Vector3) -> void:
	name = "TerrainHorizon"
	coordinate_origin = origin
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "index.json"))
	tile_size = int(index.tile); samples = int(index.samples); step = float(index.step)
	for t in index.tiles: tiles[Vector2i(int(t[0]), int(t[1]))] = true
	var off := keys_switched_off()
	for name: String in index.get("with_lines", {}):
		for t in index.with_lines[name]:
			var key := Vector2i(int(t[0]), int(t[1]))
			if not off.has(key): tiles[key] = true
	material = ShaderMaterial.new()
	material.shader = load("res://game/shaders/terrain_horizon.gdshader")
	material.set_shader_parameter("macro_noise", noise)
	material.set_shader_parameter("route_origin", origin)
	const Wind := preload("res://game/wind_turbines.gd")
	_dry = Wind.wanted()
	if _dry:
		wind = Wind.new()
		add_child(wind)
		wind.build(origin)

func rebase(origin: Vector3) -> void:
	coordinate_origin = origin
	material.set_shader_parameter("route_origin", origin)
	for key in built: built[key].position = _origin(key) - origin
	if wind != null: wind.rebase(origin)

## Absolute camera position. Behind the loading screen (`budget` over 2) tiles are
## built here, at most `budget` a call. In play a tile's two meshes are made on a
## worker thread, one tile at a time, and only attached here: they are two 65x65
## grids worked out in script (relief, canopy lift, colours), 14 ms a tile on
## average and up to 31 ms (measured 5 Dec 2026), and two were built in one frame
## whenever new tiles came within RADIUS: 30-60 ms on the main thread.
const OwnThread := preload("res://game/own_thread.gd") # long jobs, not in the shared pool
const HANDS := 8
var _job := -1
var _job_key := Vector2i()
var _job_meshes := {}
func update(focus: Vector3, budget: int = 2) -> void:
	if Vector2(focus.x - _focus.x, focus.z - _focus.z).length_squared() > 1000.0 * 1000.0:
		_focus = focus
		_pending.clear()
		var reach := ceili(RADIUS / tile_size) + 1
		var cx := floori(focus.x / tile_size); var cz := floori(focus.z / tile_size)
		for x in range(cx - reach, cx + reach + 1):
			for z in range(cz - reach, cz + reach + 1):
				var key := Vector2i(x, z)
				if tiles.has(key) and not built.has(key) and _distance(key, focus) <= RADIUS: _pending.append(key)
		_pending.sort_custom(func(a, b): return _distance(a, focus) < _distance(b, focus))
		for key in built.keys():
			if _distance(key, focus) > KEEP:
				built[key].queue_free(); built.erase(key)
	if budget > 2:
		_collect(true)
		var keys := _pending.slice(0, budget).filter(func(key): return not built.has(key))
		_pending = _pending.slice(budget)
		# The first view's hundred tiles, shared among threads: 1.5 s on the main thread.
		keys_switched_off(); preload("res://game/scenery_regions.gd").tamil_far(0.0, 0.0)
		var meshes := []; meshes.resize(keys.size())
		var hands := []
		for hand in mini(HANDS, keys.size()):
			var thread := Thread.new(); hands.append(thread)
			thread.start(func() -> void:
				for i in range(hand, keys.size(), HANDS):
					preload("res://game/first_alone.gd").run("hills", func() -> void:
						var raw := _heights(keys[i])
						if raw.is_empty(): return
						var corner := _corner(keys[i])
						meshes[i] = [mesh(raw, samples, step, 1, corner), mesh(raw, samples, step, 4, corner)]))
		for thread: Thread in hands:
			while thread.is_alive() and preload("res://game/start_screen.gd").up(): preload("res://game/start_screen.gd").beat(); OS.delay_msec(2)
			thread.wait_to_finish()
		for i in keys.size():
			if meshes[i] == null: continue
			var node := _assemble(keys[i], meshes[i][0], meshes[i][1])
			add_child(node); built[keys[i]] = node
		return
	_collect(false)
	while _job < 0 and not _pending.is_empty():
		var key: Vector2i = _pending.pop_front()
		if built.has(key): continue
		_job_key = key
		_job = OwnThread.add_task(_make.bind(key), false, "Distant hills tile")

## On a worker thread: the tile's meshes, left for the main thread to attach.
func _make(key: Vector2i) -> void:
	var raw := _heights(key)
	var corner := _corner(key)
	_job_meshes = {} if raw.is_empty() else {fine = mesh(raw, samples, step, 1, corner), coarse = mesh(raw, samples, step, 4, corner)}

## Attaches the tile a worker finished (waiting for it if `wait`).
func _collect(wait: bool) -> void:
	if _job < 0 or not (wait or OwnThread.is_task_completed(_job)): return
	OwnThread.wait_for_task_completion(_job)
	_job = -1
	if not _job_meshes.is_empty() and not built.has(_job_key) and _distance(_job_key, _focus) <= KEEP:
		var node := _assemble(_job_key, _job_meshes.fine, _job_meshes.coarse)
		add_child(node); built[_job_key] = node
	_job_meshes = {}

func _exit_tree() -> void:
	if _job >= 0:
		OwnThread.wait_for_task_completion(_job)
		_job = -1

func pending() -> int:
	return _pending.size()

func _origin(key: Vector2i) -> Vector3:
	return Vector3(key.x * tile_size, 0, key.y * tile_size)

func _distance(key: Vector2i, p: Vector3) -> float:
	# Nearest point of the tile square to p, in the ground plane.
	var lo := Vector2(key.x * tile_size, key.y * tile_size)
	var q := Vector2(clampf(p.x, lo.x, lo.x + tile_size), clampf(p.z, lo.y, lo.y + tile_size))
	return q.distance_to(Vector2(p.x, p.z))

func _heights(key: Vector2i) -> PackedInt32Array:
	var bytes := FileAccess.get_file_as_bytes(ROOT + "%d_%d.bin" % [key.x, key.y])
	var out := PackedInt32Array()
	if bytes.size() != 4 + samples * samples * 2: return out
	out.resize(samples * samples)
	for i in samples * samples: out[i] = bytes.decode_s16(4 + i * 2)
	return out

## Absolute map position of a tile's first sample, for the dry-country tint; INF
## (no tint) without the Palakkad line.
func _corner(key: Vector2i) -> Vector2:
	return Vector2(key.x * tile_size, key.y * tile_size) if _dry else Vector2(INF, INF)

func _assemble(key: Vector2i, fine_mesh: Mesh, coarse_mesh: Mesh) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Horizon_%d_%d" % [key.x, key.y]
	holder.position = _origin(key) - coordinate_origin
	var fine := MeshInstance3D.new(); fine.name = "Fine"
	fine.mesh = fine_mesh
	fine.visibility_range_end = FINE_RANGE
	var coarse := MeshInstance3D.new(); coarse.name = "Coarse"
	coarse.mesh = coarse_mesh
	coarse.visibility_range_begin = FINE_RANGE
	for m in [fine, coarse]:
		m.material_override = material
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		holder.add_child(m)
	return holder

## Grid mesh from int16 decimetre heights; `stride` skips samples for LOD. `corner`:
## the absolute map position of sample 0 (the dry country's tint), INF for none.
static func mesh(raw: PackedInt32Array, n: int, spacing: float, stride: int, corner: Vector2 = Vector2(INF, INF)) -> ArrayMesh:
	var m := (n - 1) / stride + 1
	var verts := PackedVector3Array(); var normals := PackedVector3Array(); var colours := PackedColorArray()
	verts.resize(m * m); normals.resize(m * m); colours.resize(m * m)
	var h := PackedFloat32Array(); h.resize(n * n)
	var sea := PackedByteArray(); sea.resize(n * n)
	for i in n * n:
		sea[i] = 1 if raw[i] == SEA else 0
	# Relief over the local floor (lowest land within 256 m): SRTM is a surface
	# model, so coconut groves and homestead gardens stand a few metres above
	# the paddy and backwater flats around them. Lift only that land.
	var relief := PackedFloat32Array(); relief.resize(n * n)
	for z in n:
		for x in n:
			var i := z * n + x
			if sea[i]: continue
			var floor_h := raw[i] * .1
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					var k := clampi(z + dz, 0, n - 1) * n + clampi(x + dx, 0, n - 1)
					if not sea[k]: floor_h = minf(floor_h, raw[k] * .1)
			relief[i] = raw[i] * .1 - floor_h
	# The Palakkad gap and the Coimbatore plain: open dry country, few crowns.
	var dry := PackedFloat32Array(); dry.resize(n * n)
	if is_finite(corner.x):
		for z in n:
			for x in n:
				var i := z * n + x
				if not sea[i]: dry[i] = dry_country(corner.x + x * spacing, corner.y + z * spacing, raw[i] * .1)
	for i in n * n:
		var lift := canopy_lift(raw[i] * .1, relief[i])
		if dry[i] > 0.0: lift *= 1.0 - .65 * dry[i]
		h[i] = -SINK if sea[i] else raw[i] * .1 - SINK + lift
	for zi in m:
		for xi in m:
			var x := mini(xi * stride, n - 1); var z := mini(zi * stride, n - 1)
			var i := z * n + x
			var y := h[i]
			var dx := h[z * n + mini(x + 1, n - 1)] - h[z * n + maxi(x - 1, 0)]
			var dz := h[mini(z + 1, n - 1) * n + x] - h[maxi(z - 1, 0) * n + x]
			var normal := Vector3(-dx, 2.0 * spacing, -dz).normalized()
			var j := zi * m + xi
			verts[j] = Vector3(x * spacing, y, z * spacing)
			normals[j] = normal
			colours[j] = colour(raw[i] * .1, normal.y, sea[i] == 1, canopy_lift(raw[i] * .1, relief[i]) / 13.0)
			if dry[i] > 0.0: colours[j] = dry_colour(colours[j], dry[i], normal.y)
	var indices := PackedInt32Array()
	for zi in m - 1:
		for xi in m - 1:
			var a := zi * m + xi
			indices.append_array([a, a + 1, a + m, a + 1, a + m + 1, a + m])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours; arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

## Seen from kilometres away the land's skyline is its tree canopy, not the
## ground: lift land by the height of the home-garden crowns (coconut 18-25 m,
## jackfruit and mango 10-15 m) so the horizon reads as a continuous tree line
## behind the billboard canopy. Paddy tracts and backwater flats (the lowest
## land around, and anything below about 1.5 m) stay open and paddy green.
static func canopy_lift(height: float, relief: float) -> float:
	return 13.0 * smoothstep(.8, 3.0, height) * smoothstep(1.5, 4.5, relief) * (1.0 - smoothstep(600.0, 1400.0, height) * .4)

## Kerala from a distance: paddy/coconut plains, dense canopy on the hills,
## darker evergreen forest high in the Ghats, laterite showing on steep faces.
static func colour(height: float, up: float, sea: bool, grove: float = 1.0) -> Color:
	if sea: return Color(.035, .085, .11, 1.0)
	# Seen from kilometres away, coconut/home-garden canopy covers the plains.
	var plain := Color(.075, .14, .045)
	var canopy := Color(.058, .118, .04)
	var forest := Color(.038, .085, .036)
	var c := plain.lerp(canopy, smoothstep(8.0, 80.0, height)).lerp(forest, smoothstep(300.0, 1100.0, height))
	# Open paddy and backwater flats of the lowlands: lighter, yellower green.
	c = c.lerp(Color(.15, .21, .07), (1.0 - grove) * (1.0 - smoothstep(30.0, 90.0, height)) * .8)
	var steep := 1.0 - smoothstep(.82, .97, up)
	c = c.lerp(Color(.19, .14, .09), steep * .45)
	c.a = 0.0
	return c

## 0..1: how much of the Palakkad gap's and Coimbatore plain's open dry country a
## distant point is (docs/palakkad-gap-scenery.md): rising from Kanjikode eastwards,
## on the gap's floor (which climbs from about 80 m at Palakkad to 400 m at
## Coimbatore), not on the Ghats either side. 0 outside the box: every coast,
## Kottayam and Kozhikode line point is more than 47 km from where it is above 0,
## beyond the 45 km far clip (tests/test_regional_scenery.gd). With the Dindigul or the
## Pollachi line built the whole Tamil Nadu plain is dry country too (`tamil_plain`).
const DRY_WEST := 46000.0
static func dry_country(x: float, z: float, height: float) -> float:
	return maxf(palakkad_gap(x, z, height), tamil_plain(x, z, height))

## The plain in the Ghats' rain shadow from the Aralvaimozhi gap to Dindigul and Palani:
## Tamil Nadu below the hills (the plain climbs from 40 m at Tirunelveli to 300 m at
## Dindigul). Kanniyakumari district, west of the gap, stays green.
static func tamil_plain(x: float, z: float, height: float) -> float:
	if x < 60000.0: return 0.0
	var floor_h := lerpf(110.0, 330.0, 1.0 - smoothstep(-45000.0, 60000.0, z))
	var low := 1.0 - smoothstep(floor_h + 130.0, floor_h + 420.0, height)
	if low <= 0.0: return 0.0
	var wet_corner := smoothstep(168000.0, 180000.0, z) * (1.0 - smoothstep(131000.0, 140000.0, x))
	if wet_corner >= 1.0: return 0.0
	return low * (1.0 - wet_corner) * preload("res://game/scenery_regions.gd").tamil_far(x, z)

static func palakkad_gap(x: float, z: float, height: float) -> float:
	if x < DRY_WEST or z < -136000.0 or z > -60000.0: return 0.0
	var east := smoothstep(DRY_WEST, DRY_WEST + 22000.0, x)
	var band := smoothstep(-136000.0, -126000.0, z) * (1.0 - smoothstep(-72000.0, -60000.0, z))
	var floor_h := lerpf(90.0, 400.0, smoothstep(40000.0, 76000.0, x))
	return east * band * (1.0 - smoothstep(floor_h + 160.0, floor_h + 520.0, height))

## The dry country's colour from afar: khaki fields and scrub, olive where trees
## gather, browner on slopes; the coast's greens kept for the irrigated patches.
static func dry_colour(c: Color, dry: float, up: float) -> Color:
	var open := Color(.12, .112, .06)
	var scrub := Color(.072, .088, .042)
	var tint := scrub.lerp(open, .5).lerp(Color(.15, .115, .07), (1.0 - smoothstep(.82, .97, up)) * .5)
	var out := c.lerp(tint, dry * .7)
	out.a = c.a
	return out
