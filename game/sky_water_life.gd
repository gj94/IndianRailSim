extends RefCounted
## Life in the sky and on the water, as a traveller on a Kerala train sees it (agent
## skywater, 13 Dec 2026, docs/sky-water-life.md): egrets standing and stalking in the wet
## fields and at the water's edge, lifting off in a group as the train comes; brahminy kites
## wheeling over the backwaters; cormorants drying their wings on stakes; pigeons wheeling
## over stations; egrets and crows crossing the sky to roost at dusk.
##
## Movement is in the vertex shader (game/shaders/sky_water_bird.gdshader): a bird is one
## MultiMesh instance and its path comes from its instance data and a clock. No node of
## these has a script. `add(c)` runs once per detailed tile on a builder thread (from
## game/kerala_scenery.gd `dress`) and only reads shared data; everything is seeded from
## absolute map metres, so a rebuilt tile is identical. One keeper node (`attach`) sets the
## clock on a handful of shared materials each frame, the hour's and the rain's share of
## birds once a second, and five times a second looks for a group of egrets ahead of a
## moving camera to put up.
##
## TRAIN_GAME_NO_SKY_WATER_LIFE (any value) leaves all of it out; TRAIN_GAME_LIFE_STATS=1
## prints the keeper's main-thread time (average and worst a frame).

const Meshes := preload("res://game/sky_water_meshes.gd")
const Sites := preload("res://game/coastal_station_sites.gd")
const Planting := preload("res://game/geographic_planting_site.gd")
const WaterSurface := preload("res://game/geographic_water_surface.gd")
const WeatherState := preload("res://game/weather_state.gd")
const BIRD_SHADER := preload("res://game/shaders/sky_water_bird.gdshader")
const BOAT_SHADER := preload("res://game/shaders/sky_water_boat.gdshader")
const WAKE_SHADER := preload("res://game/shaders/sky_water_wake.gdshader")
const FIREFLY_SHADER := preload("res://game/shaders/sky_water_firefly.gdshader")
const FIREFLIES_A_TILE := 240
const BOAT_CELL := 96.0       # boats' beats are looked for on this lattice (absolute metres)
const BOATS_A_TILE := 4

const WRAP := 3600.0          # the renderer's TIME wraps here (rendering/limits/time/time_rollover_secs)
const EGRET_GROUPS := 8       # groups of egrets a tile at most
const FLUSH_AHEAD := 100.0    # a group this far ahead of a moving camera goes up (crows on the ground: 60 m)
const FLUSH_ASIDE := 120.0
const FLUSH_SPEED := 4.0      # metres a second: a train moving, not a camera turned
const STAKE_CELL := 40.0
const GAUGE := 16.0           # nothing of this module stands nearer a track centre (metres)

## Each kind of bird behaviour: the mesh and the shader's settings. `range`: metres it is drawn to.
const KINDS := {
	"egret_field": {mesh = "egret", mode = 0, flap_rate = 2.9, flap_amp = .80, speed = 10.5, loop_shape = Vector4(75, 45, 11, 23),
		stalk = 1.5, strike = .5, spread = 9.0, range = 420.0},
	"egret_wade": {mesh = "egret", mode = 0, flap_rate = 2.9, flap_amp = .80, speed = 10.5, loop_shape = Vector4(70, 42, 10, 22),
		stalk = .55, strike = .6, spread = 7.0, range = 420.0},
	"crow_ground": {mesh = "crow", mode = 0, flap_rate = 3.9, flap_amp = .9, glide = .08, speed = 9.0, loop_shape = Vector4(36, 24, 6.5, 10.5),
		stalk = .45, strike = .75, spread = 5.0, range = 260.0},
	"cormorant": {mesh = "cormorant", mode = 0, flap_rate = 4.5, flap_amp = .8, speed = 11.0, loop_shape = Vector4(60, 40, 5, 18),
		stalk = 0.0, strike = 0.0, spread = 3.0, range = 300.0},
	"crow_mast": {mesh = "crow", mode = 0, flap_rate = 3.8, flap_amp = .9, glide = .1, speed = 9.0, loop_shape = Vector4(22, 12, 3.2, 8.5),
		sortie_period = 95.0, stalk = 0.0, strike = .25, spread = 0.0, range = 260.0},
	"crow_wander": {mesh = "crow", mode = 1, flap_rate = 3.7, flap_amp = .85, glide = .14, speed = 9.0, spread = 0.0, range = 450.0},
	"wire_bird": {mesh = "drongo", mode = 0, flap_rate = 5.0, flap_amp = .9, glide = .2, speed = 8.0, loop_shape = Vector4(13, 8, 2.4, 6.0),
		sortie_period = 120.0, stalk = 0.0, strike = 0.0, spread = 0.0, range = 170.0},
	"wire_kingfisher": {mesh = "kingfisher", mode = 0, flap_rate = 7.0, flap_amp = .9, speed = 9.0, loop_shape = Vector4(16, 9, 1.0, 6.0),
		sortie_period = 90.0, stalk = 0.0, strike = 0.0, spread = 0.0, range = 150.0},
	"egret_wander": {mesh = "egret", mode = 1, flap_rate = 2.8, flap_amp = .78, speed = 10.0, spread = 0.0, range = 600.0},
	"kite": {mesh = "kite", mode = 1, flap_rate = 2.4, flap_amp = .45, glide = .9, speed = 8.5, spread = 0.0, range = 1100.0},
	"tern": {mesh = "tern", mode = 1, flap_rate = 3.4, flap_amp = .75, glide = .2, speed = 9.0, spread = 14.0, range = 520.0},
	"pigeon": {mesh = "pigeon", mode = 1, flap_rate = 6.5, flap_amp = 1.0, glide = .22, speed = 13.0, spread = 11.0, range = 650.0},
	"egret_line": {mesh = "egret", mode = 2, flap_rate = 2.7, flap_amp = .75, speed = 10.5, spread = 16.0, formation = .8, line_length = 2000.0, range = 1200.0},
	"bat_line": {mesh = "bat", mode = 2, flap_rate = 2.3, flap_amp = .95, speed = 8.0, spread = 70.0, formation = 0.0, line_length = 2000.0, range = 900.0},
	"crow_line": {mesh = "crow", mode = 2, flap_rate = 3.6, flap_amp = .85, glide = .12, speed = 9.5, spread = 55.0, formation = 0.0, line_length = 2000.0, range = 1100.0},
}

static var OFF := OS.get_environment("TRAIN_GAME_NO_SKY_WATER_LIFE") != ""
## The engine's ticks when this script was loaded (at start-up, a moment before the first
## frame): the keeper's first guess at where the renderer's TIME began.
static var LOADED_AT := Time.get_ticks_usec()
static var STATS := OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"
## Read-only once `prepare` has run (the builders only read them).
## Tests only: keep each batch's transforms and data on its node (the headless renderer
## cannot read a MultiMesh back).
static var KEEP := OS.get_environment("TRAIN_GAME_SKYWATER_FOLLOW") != ""
static var ready := false
static var meshes := {}
static var materials := {}
## Scripts this one calls into from the builders, found once on the main thread (they
## load this script themselves, so they cannot be preloaded here).
static var Kerala: GDScript
static var Land: GDScript
static var stake_mesh: Mesh
static var stake_material: Material

# --- start-up (main thread, before the tile builders) --------------------------------------

static func prepare() -> void:
	if OFF or ready: return
	Kerala = load("res://game/kerala_scenery.gd")
	Land = load("res://game/land_scenery.gd")
	var made := {}
	for kind: String in Meshes.BIRDS: made[kind] = Meshes.bird(kind)
	var mats := {}
	for name: String in KINDS:
		var spec: Dictionary = KINDS[name]
		var m := ShaderMaterial.new()
		m.shader = BIRD_SHADER
		for key: String in spec:
			if key in ["mesh", "range"]: continue
			m.set_shader_parameter(key, spec[key])
		m.set_shader_parameter("neck_pivot", Meshes.neck_pivot(spec.mesh))
		mats[name] = m
	var post := CylinderMesh.new()
	post.top_radius = .035; post.bottom_radius = .05; post.height = 3.0
	post.radial_segments = 5; post.rings = 1; post.cap_bottom = false
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(.16, .13, .10)
	wood.roughness = .9
	stake_mesh = post; stake_material = wood
	for kind: String in Meshes.BOATS:
		var spec: Dictionary = Meshes.BOATS[kind]
		made[kind] = Meshes.boat(kind)
		var parts := ["", "_wake"] if spec.get("wake", true) else [""]
		if parts.size() > 1: made[kind + "_wake"] = Meshes.wake(spec.length, spec.length * .2)
		for part: String in parts:
			var m := ShaderMaterial.new()
			m.shader = BOAT_SHADER if part == "" else WAKE_SHADER
			m.set_shader_parameter("turn_radius", spec.turn)
			m.set_shader_parameter("stroke", spec.stroke)
			m.set_shader_parameter("surge", spec.surge)
			m.set_shader_parameter("rock", 1.0 if spec.length < 10.0 else .25)
			mats[kind + part] = m
	made["aircraft"] = Meshes.aircraft()
	var flight := ShaderMaterial.new()
	flight.shader = preload("res://game/shaders/sky_water_aircraft.gdshader")
	mats["aircraft"] = flight
	var flat := PlaneMesh.new()
	flat.size = Vector2(1, 1)
	made["rise"] = flat
	var rings := ShaderMaterial.new()
	rings.shader = preload("res://game/shaders/sky_water_ring.gdshader")
	mats["rise"] = rings
	made["flutter"] = Meshes.flutterer()
	var wings := ShaderMaterial.new()
	wings.shader = preload("res://game/shaders/sky_water_flutter.gdshader")
	mats["flutter"] = wings
	made["lily"] = Meshes.lily_patch()
	var pads := StandardMaterial3D.new()
	pads.vertex_color_use_as_albedo = true
	pads.roughness = .55
	pads.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats["lily"] = pads
	var spark := QuadMesh.new()
	made["firefly"] = spark
	var glow := ShaderMaterial.new()
	glow.shader = FIREFLY_SHADER
	mats["firefly"] = glow
	meshes = made; materials = mats
	ready = true

## The keeper: one node under the world's root (game/geographic_world.gd).
static func attach(world, root: Node) -> void:
	if OFF or not ready: return
	var keeper: Node = load("res://game/sky_water_keeper.gd").new()
	keeper.name = "SkyWaterLife"
	keeper.world = world
	root.add_child(keeper)
	# The far aircraft: one mesh for the whole sky, placed by its shader about the camera.
	var plane := MeshInstance3D.new()
	plane.name = "SkyWaterAircraft"
	plane.mesh = meshes["aircraft"]
	plane.material_override = materials["aircraft"]
	plane.custom_aabb = AABB(Vector3(-1e7, -1e5, -1e7), Vector3(2e7, 2e5, 2e7))
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	keeper.add_child(plane)

# --- shares by hour and weather ------------------------------------------------------------

static func _bump(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))

## How many of each kind are out, 0..1. hour 0..24, rain 0..1 (WeatherState.rain),
## dark 0..1 (the cloud's darkening).
static func shares(hour: float, rain: float, dark: float, damp := 0.0, standing := 0.0) -> Dictionary:
	var day := _bump(hour, 5.9, 6.5, 18.2, 18.7)
	var wet := clampf(rain, 0.0, 1.0)
	var roost := maxf(_bump(hour, 5.8, 6.1, 7.4, 8.0), _bump(hour, 17.2, 17.6, 18.5, 18.8))
	# Boats (and duck rafts): off the water as it rises after long rain. `standing` is the
	# weather's standing water (WeatherState.puddles); the floods of the water shader rise
	# with it, and a boat here does not rise with them.
	var afloat := 1.0 - smoothstep(.3, .6, standing)
	var out := {}
	for kind: String in Meshes.BOATS:
		out[kind] = afloat; out[kind + "_wake"] = afloat
	out.merge({
		"egret_field": day * (1.0 - .55 * wet),
		"egret_wade": day * (1.0 - .45 * wet),
		"cormorant": day * (1.0 - .8 * smoothstep(.2, .7, wet)),
		"crow_mast": day * (1.0 - .75 * smoothstep(.1, .6, wet)),
		"crow_ground": day * (1.0 - .7 * smoothstep(.1, .6, wet)),
		"wire_bird": day * (1.0 - .8 * smoothstep(.1, .5, wet)),
		"wire_kingfisher": day * (1.0 - .6 * smoothstep(.2, .7, wet)),
		"egret_wander": day * (1.0 - .6 * wet),
		"crow_wander": day * (1.0 - .8 * smoothstep(.1, .6, wet)),
		"tern": day * (1.0 - .7 * smoothstep(.2, .7, wet)),
		# Kites ride thermals: the sun well up, no rain, not under a storm.
		"kite": _bump(hour, 7.6, 9.2, 17.3, 18.2) * (1.0 - smoothstep(.05, .35, wet)) * (1.0 - .7 * smoothstep(.5, .9, dark)),
		"pigeon": day * (1.0 - smoothstep(.15, .6, wet)),
		"egret_line": maxf(.12 * day, roost) * (1.0 - .7 * wet),
		# Flying foxes leave their roost trees as the light goes.
		"bat_line": _bump(hour, 18.25, 18.55, 19.2, 19.6) * (1.0 - .7 * wet),
		# Butterflies and dragonflies: warm daylight, no rain, fewer under heavy cloud.
		"flutter": _bump(hour, 6.8, 8.0, 17.2, 18.0) * (1.0 - smoothstep(.03, .2, wet)) * (1.0 - .6 * smoothstep(.4, .9, dark)),
		# Fish rise on quiet water; in rain the rain's own rings take over.
		"rise": 1.0 - smoothstep(.08, .3, wet),
		# The far aircraft: seen through broken cloud, not under a deck or in rain.
		"aircraft": (1.0 - smoothstep(.45, .75, damp)) * (1.0 - smoothstep(.02, .2, wet)) * (1.0 - smoothstep(.3, .6, dark)),
		# Fireflies: full dark, most on a damp night, none in a downpour.
		"firefly": (1.0 - _bump(hour, 5.2, 5.7, 18.9, 19.4)) * lerpf(.35, 1.0, clampf(damp, 0.0, 1.0)) * (1.0 - smoothstep(.3, .7, wet)),
		"crow_line": maxf(.06 * day, _bump(hour, 17.5, 17.9, 18.6, 18.9)) * (1.0 - .6 * wet),
	})
	return out

## The shader's mode 0 flight (loop_at), for tests: where a bird put up is, u 0..1 through
## its flight, relative to where it stood. `away` a unit vector, `turn` +1 or -1.
static func loop_at(kind: String, u: float, away: Vector2, turn: float, lateral: Vector2 = Vector2.ZERO, lift := 1.0) -> Vector3:
	var shape: Vector4 = KINDS[kind].loop_shape
	var spread: float = KINDS[kind].spread
	var a := TAU * u
	var tg := Vector2(-away.y, away.x) * turn
	var air := smoothstep(0.0, .12, u) * (1.0 - smoothstep(.86, 1.0, u))
	var xz := away * shape.x * (.5 - .5 * cos(a)) + tg * shape.y * sin(a)
	xz += (tg * lateral.x + away * lateral.y) * spread * air
	var y := shape.z * (.75 + .5 * lift) * (smoothstep(0.0, .22, u) - smoothstep(.72, 1.0, u)) + lift * spread * .3 * air
	return Vector3(xz.x, y, xz.y)

## The boat shader's beat (boat_place), for tests and the development camera: where a boat
## is at `clock`, relative to its instance's origin in the instance's own axes (x right,
## z back), and its heading (radians, turning left from -Z). xyz + w.
static func boat_place(kind: String, data: Color, clock: float) -> Vector4:
	var spec: Dictionary = Meshes.BOATS[kind]
	var length := data.g * 1000.0
	var speed := data.b * 10.0
	var r: float = spec.turn
	var around := 2.0 * length + TAU * r
	var run := clock * speed
	if float(spec.stroke) > 0.0: run -= float(spec.surge) * speed * float(spec.stroke) / TAU * sin(clock * TAU / float(spec.stroke) + data.r * 40.0)
	var s := fposmod(run + data.a * around, around)
	if speed <= 0.0: return Vector4.ZERO
	if s < length: return Vector4(r, 0, length * .5 - s, 0)
	if s < length + PI * r:
		var a := (s - length) / r
		return Vector4(r * cos(a), 0, -length * .5 - r * sin(a), a)
	if s < 2.0 * length + PI * r: return Vector4(-r, 0, -length * .5 + (s - length - PI * r), PI)
	var a2 := (s - 2.0 * length - PI * r) / r
	return Vector4(-r * cos(a2), 0, length * .5 + r * sin(a2), PI + a2)

## The renderer's TIME from the keeper's probe: four readings of 0..1, each good to one
## part in 255: TIME's fraction, TIME / 16's, TIME / 256's, and TIME / 4096. Each finer one
## corrects the coarser.
static func decode_time(fine: float, by16: float, by256: float, by4096: float) -> float:
	var time := by4096 * 4096.0
	var m256 := by256 * 256.0
	time = roundf((time - m256) / 256.0) * 256.0 + m256
	var m16 := by16 * 16.0
	time = roundf((time - m16) / 16.0) * 16.0 + m16
	return maxf(0.0, roundf(time - fine) + fine)

# --- a tile (builder thread) ---------------------------------------------------------------

static func _h(p: Vector2, salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(p.x * 4.0), roundi(p.y * 4.0), salt)), 100000)) / 100000.0

static func _in_tile(p: Vector2, margin := 1.0) -> bool:
	return p.x >= margin and p.y >= margin and p.x <= 512.0 - margin and p.y <= 512.0 - margin

static func _paddy(c, p: Vector2) -> bool:
	if not _in_tile(p): return false
	var land: int = c._class_at(p.x, p.y)
	# Paddy, grass, and the open low ground the map leaves unnamed (wet scrub and fallow).
	return land == 2 or land == 1 or (land == 0 and c.open_flat(c._relief_at(p.x, p.y)) > .75)

## Whether a tile point is in a water: the polygon's box first (kept on the tile's own
## copy of the geometry, as the chunk keeps its compiled rings there), then the chunk's
## exact test. Most points asked about are nowhere near the water asked about.
static func _in(c, p: Vector2, geometry: Dictionary) -> bool:
	if not geometry.has("sky_water_box"):
		var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
		var polys: Array = geometry.coordinates if geometry.type == "MultiPolygon" else [geometry.coordinates]
		for poly: Array in polys:
			if poly.is_empty(): continue
			for v in poly[0]:
				lo = lo.min(Vector2(v[0], v[1])); hi = hi.max(Vector2(v[0], v[1]))
		geometry["sky_water_box"] = Rect2(lo, hi - lo) if lo.x <= hi.x else Rect2()
	var box: Rect2 = geometry["sky_water_box"]
	if p.x < box.position.x or p.y < box.position.y or p.x > box.end.x or p.y > box.end.y: return false
	return c._inside(p, geometry)

static func _rail(c, a: Vector2) -> Dictionary:
	return c.geo.nearest_rail(a.x, a.y)

## Whether a bird put up at `a` (absolute) and flying off along `away` meets no other line
## on its way out: the land 35 m and 70 m out is still 22 m and more from any track.
static func _clear_way(c, a: Vector2, away: Vector2, reach := 70.0) -> bool:
	for d in [reach * .5, reach]:
		var q: Vector2 = a + away * float(d)
		if float(_rail(c, q).distance) < 22.0 or c._near_mapped_rail(q - Vector2(c.origin.x, c.origin.z), 22.0): return false
	return true

## Unit vector away from the nearest line.
static func _away(c, a: Vector2) -> Vector2:
	var dx: float = float(_rail(c, a + Vector2(1, 0)).distance) - float(_rail(c, a - Vector2(1, 0)).distance)
	var dz: float = float(_rail(c, a + Vector2(0, 1)).distance) - float(_rail(c, a - Vector2(0, 1)).distance)
	var g := Vector2(dx, dz)
	return g.normalized() if g.length() > .01 else Vector2(0, 1)

static func _bird(at: Vector3, yaw: float, scale: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), at)

static func add(c) -> Dictionary:
	var counts := {egret_groups = 0, egrets = 0, waders = 0, kites = 0, pigeons = 0, stakes = 0, cormorants = 0, crows = 0, egrets_on_the_wing = 0, ground_crows = 0, terns = 0, egret_line = 0, crow_line = 0, bat_line = 0, boats = 0, fireflies = 0, lilies = 0, rises = 0, flutterers = 0}
	if OFF or not ready: return counts
	var began := Time.get_ticks_usec()
	var parts := PackedStringArray()
	var t_egrets := Time.get_ticks_usec()
	_egrets(c, counts)
	if STATS: parts.append("egrets %.0f" % ((Time.get_ticks_usec() - t_egrets) * .001))
	var t_stakes := Time.get_ticks_usec()
	_stakes(c, counts)
	if STATS: parts.append("stakes %.0f" % ((Time.get_ticks_usec() - t_stakes) * .001))
	var t_kites := Time.get_ticks_usec()
	_kites(c, counts)
	if STATS: parts.append("kites %.0f" % ((Time.get_ticks_usec() - t_kites) * .001))
	var t_crows := Time.get_ticks_usec()
	_crows(c, counts)
	if STATS: parts.append("crows %.0f" % ((Time.get_ticks_usec() - t_crows) * .001))
	var t_terns := Time.get_ticks_usec()
	_terns(c, counts)
	if STATS: parts.append("terns %.0f" % ((Time.get_ticks_usec() - t_terns) * .001))
	var t_pigeons := Time.get_ticks_usec()
	_pigeons(c, counts)
	if STATS: parts.append("pigeons %.0f" % ((Time.get_ticks_usec() - t_pigeons) * .001))
	var t_lines := Time.get_ticks_usec()
	_lines(c, counts)
	if STATS: parts.append("lines %.0f" % ((Time.get_ticks_usec() - t_lines) * .001))
	var t_boats := Time.get_ticks_usec()
	_boats(c, counts)
	if STATS: parts.append("boats %.0f" % ((Time.get_ticks_usec() - t_boats) * .001))
	var t_fireflies := Time.get_ticks_usec()
	_fireflies(c, counts)
	if STATS: parts.append("fireflies %.0f" % ((Time.get_ticks_usec() - t_fireflies) * .001))
	var t_lilies := Time.get_ticks_usec()
	_lilies(c, counts)
	if STATS: parts.append("lilies %.0f" % ((Time.get_ticks_usec() - t_lilies) * .001))
	var t_rises := Time.get_ticks_usec()
	_rises(c, counts)
	if STATS: parts.append("rises %.0f" % ((Time.get_ticks_usec() - t_rises) * .001))
	var t_flutterers := Time.get_ticks_usec()
	_flutterers(c, counts)
	if STATS: parts.append("flutterers %.0f" % ((Time.get_ticks_usec() - t_flutterers) * .001))
	c.root.set_meta("sky_water_life", counts)
	if STATS:
		# (The places are listed only where the batches kept their data, KEEP: reading a
		# MultiMesh back from the renderer on a builder thread can wait seconds for it.)
		var built := (Time.get_ticks_usec() - began) * .001
		var sites := []
		for node in c.root.get_children():
			if node.has_meta("sky_water_kind") and node.has_meta("transforms") and not (node.get_meta("transforms") as Array).is_empty():
				var at: Vector3 = (node.get_meta("transforms")[0] as Transform3D).origin + c.origin
				sites.append("%s xz:%d,%d" % [node.get_meta("sky_water_kind"), at.x, at.z])
		print("SKYWATER tile %s built in %.1f ms (%s) %s %s" % [str(c.origin), built, ", ".join(parts), str(counts), " ".join(sites)])
	return counts

## How far a boat's beat can run from `p` along `d` and back along -d with `half` of clear
## water either side: [metres forward, metres back], in 12 m steps to `most`.
static func _reach(c, p: Vector2, d: Vector2, half: float, most: float, geometry: Dictionary) -> Array:
	var o := Vector2(c.origin.x, c.origin.z)
	var side := d.orthogonal() * half
	var out := [0.0, 0.0]
	for way in 2:
		var dir := d if way == 0 else -d
		var s := 0.0
		while s < most:
			var q := p + dir * (s + 12.0)
			if not _in_tile(q, half + 4.0) or not _in(c, q, geometry) or not _in(c, q + side, geometry) or not _in(c, q - side, geometry): break
			if float(_rail(c, q + o).distance) < 30.0 + half or c._near_mapped_rail(q, 24.0 + half): break
			s += 12.0
		out[way] = s
	return out

## Canoes made fast at the bank: along the shores 33-200 m from the line, every 30 m of
## shore about one place in nine, lying along the bank two metres off it, clear of the
## older still boats (game/kerala_scenery.gd) and of anything else that has taken the place.
static func _moored(c, counts: Dictionary, sets: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var others := []
	if c.library != null:
		for kind in ["country_canoe", "fishing_skiff", "land_kettuvallam"]:
			for t: Transform3D in c.library.placements.get(kind, []): others.append(Vector2(t.origin.x, t.origin.z))
	var placed := 0
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water" or WaterSurface.kind_of(feature) == WaterSurface.KIND_SEA: continue
		var level: float = feature.get("water_height", 0.0)
		var geometry: Dictionary = feature.geometry
		var polys: Array = geometry.coordinates if geometry.type == "MultiPolygon" else [geometry.coordinates]
		for poly: Array in polys:
			if poly.is_empty(): continue
			var ring: Array = poly[0]
			for i in range(1, ring.size()):
				if placed >= 5: return
				var a := Vector2(ring[i - 1][0], ring[i - 1][1]); var b := Vector2(ring[i][0], ring[i][1])
				var length := a.distance_to(b)
				if length < 6.0: continue
				var t := (b - a) / length
				var n := Vector2(-t.y, t.x)
				if not _in(c, (a + b) * .5 + n * 2.0, geometry): n = -n
				var s := ceilf((a + o).dot(t) / 30.0) * 30.0 - (a + o).dot(t)
				while s < length:
					var shore := a + t * s
					s += 30.0
					if _h(shore + o, 1801) > .11: continue
					var p := shore + n * 2.1
					if not _in_tile(p, 6.0): continue
					var rd := float(_rail(c, p + o).distance)
					if rd < 33.0 or rd > 200.0 or c._near_mapped_rail(p, 24.0): continue
					if Sites.contains(c.geo.station_sites, p.x + o.x, p.y + o.y, 12.0): continue
					if not _in(c, p, geometry) or not _in(c, p + t * 2.6, geometry) or not _in(c, p - t * 2.6, geometry) or not _in(c, p + n * 1.2, geometry): continue
					if not c.occupancy.clear(p, 2.5): continue
					var near := false
					for q: Vector2 in others:
						if q.distance_to(p) < 9.0: near = true; break
					if near: continue
					others.append(p)
					if not sets.has("moored"): sets["moored"] = {transforms = [], customs = [], points = []}
					var at := Vector3(p.x, level + WaterSurface.LIFT, p.y)
					var along := t if _h(shore + o, 1803) < .5 else -t
					sets["moored"].transforms.append(Transform3D(Basis(Vector3.UP, atan2(-along.x, -along.y)), at))
					sets["moored"].customs.append(Color(_h(shore + o, 1805), .001, 0.0, 0.0))
					sets["moored"].points.append(at)
					placed += 1; counts.boats += 1

## Boats under way: a country boat poled along, a fisherman's canoe, and on the wide
## backwaters a houseboat or a ferry. Each has a beat of its own inside one water, 30 m and
## more from the railway (so never under its bridges), out along one side and back along the
## other; the shader moves it.
static func _boats(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var sets := {}
	var fishers := 0
	# On the Madurai and Pollachi lines' tanks and rivers only a fisherman's canoe now and then.
	var plain := preload("res://game/scenery_regions.gd").on_extension(o.x + 256.0, o.y + 256.0)
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water": continue
		var water := WaterSurface.kind_of(feature)
		if water == WaterSurface.KIND_SEA: continue
		var area := WaterSurface._area(feature)
		if area < 1500.0: continue
		var wide := water in [WaterSurface.KIND_BACKWATER, WaterSurface.KIND_RIVER] and area > 40000.0
		var level: float = feature.get("water_height", 0.0)
		var geometry: Dictionary = feature.geometry
		var z := ceilf(o.y / BOAT_CELL) * BOAT_CELL
		while z < o.y + 512.0:
			var x := ceilf(o.x / BOAT_CELL) * BOAT_CELL
			while x < o.x + 512.0:
				var cell := Vector2(x, z)
				x += BOAT_CELL
				if counts.boats >= (BOATS_A_TILE * 2 if wide else BOATS_A_TILE): break
				if _h(cell, 901) > (.16 if plain else .7 if wide else .5): continue
				var p := cell + Vector2(_h(cell, 903) - .5, _h(cell, 905) - .5) * 60.0 - o
				if not _in_tile(p, 12.0) or not _in(c, p, geometry): continue
				var rail := _rail(c, p + o)
				if float(rail.distance) < 36.0 or float(rail.distance) > 520.0: continue
				if Sites.contains(c.geo.station_sites, p.x + o.x, p.y + o.y, 20.0): continue
				# What sails here: the big boats only on wide water in their own country.
				var kind := "canoe" if plain or _h(cell, 907) < .55 else "vallam"
				# Ducks: Kuttanad's flocks on any water, a few village ducks elsewhere.
				if _h(cell, 919) < .07 + .3 * float(Land.kuttanad(float(rail.s))): kind = "ducks"
				elif wide and not plain:
					var roll := _h(cell, 909)
					if roll < .22 * float(Land.barge_country(float(rail.s))) + .08: kind = "houseboat"
					elif roll > 1.0 - .16 * maxf(float(Land.barge_country(float(rail.s))), float(Land.net_country(float(rail.s)))): kind = "ferry"
				var spec: Dictionary = Meshes.BOATS[kind]
				var half: float = float(spec.turn) + float(spec.length) * .3 + 2.0
				var best := [0.0, 0.0]; var best_d := Vector2.ZERO
				# Two ways tried: along the railway (the bridge's travellers see the boat broadside) and
				# a quarter turn off it; the first long enough is taken.
				var along_rail := _away(c, p + o).orthogonal()
				for k in 2:
					var d := along_rail.rotated((k * .5 + (_h(cell, 911) - .5) * .3) * PI * .5)
					var reach := _reach(c, p, d, half, 144.0 if float(spec.length) < 10.0 else 228.0, geometry)
					if float(reach[0]) + float(reach[1]) > float(best[0]) + float(best[1]): best = reach; best_d = d
					if float(best[0]) + float(best[1]) > float(spec.length) * 6.0: break
				var run := float(best[0]) + float(best[1]) - 2.0 * (float(spec.turn) + float(spec.length) * .5)
				if run < maxf(24.0, float(spec.length) * 3.0): continue
				var mid := p + best_d * (float(best[0]) - float(best[1])) * .5
				var speed: float = float(spec.speed) * lerpf(.8, 1.2, _h(cell, 913))
				# A third of the canoes are at work where they lie: the man fishing, the boat only rocking.
				if kind == "canoe" and _h(cell, 921) < .34: speed = 0.0
				# A whole number of rounds of its beat in the renderer's hour, so that the boat
				# does not jump when TIME wraps.
				var around := 2.0 * run + TAU * float(spec.turn)
				if speed > 0.0: speed = maxf(1.0, roundf(WRAP * speed / around)) * around / WRAP
				if not sets.has(kind): sets[kind] = {transforms = [], customs = [], points = []}
				var at := Vector3(mid.x, level + WaterSurface.LIFT, mid.y)
				sets[kind].transforms.append(Transform3D(Basis(Vector3.UP, atan2(-best_d.x, -best_d.y)), at))
				sets[kind].customs.append(Color(_h(cell, 915), run / 1000.0, speed / 10.0, _h(cell, 917)))
				sets[kind].points.append(at + Vector3(best_d.x, 0, best_d.y) * (run * .5 + float(spec.turn)))
				sets[kind].points.append(at - Vector3(best_d.x, 0, best_d.y) * (run * .5 + float(spec.turn)))
				counts.boats += 1
			z += BOAT_CELL
		# Fishermen at work in their canoes where a rider sees them: 36-190 m from the line,
		# on an absolute 48 m lattice, the boat lying to and rocking.
		var fz := ceilf(o.y / 48.0) * 48.0
		while fz < o.y + 512.0:
			var fx := ceilf(o.x / 48.0) * 48.0
			while fx < o.x + 512.0:
				var cell := Vector2(fx, fz)
				fx += 48.0
				if fishers >= 6: break
				if _h(cell, 931) > (.05 if plain else .3 if wide else .14): continue
				var p := cell + Vector2(_h(cell, 933) - .5, _h(cell, 935) - .5) * 36.0 - o
				if not _in_tile(p, 8.0): continue
				var open := true
				for d in [Vector2.ZERO, Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
					if not _in(c, p + d, geometry): open = false; break
				if not open: continue
				var rd := float(_rail(c, p + o).distance)
				if rd < 36.0 or rd > 190.0 or c._near_mapped_rail(p, 30.0): continue
				if Sites.contains(c.geo.station_sites, p.x + o.x, p.y + o.y, 20.0): continue
				# Four in ten are on their feet casting a net; that needs clear water ahead of the bow.
				var heading := _h(cell, 937) * TAU
				var bow := Vector2(-sin(heading), -cos(heading))
				var who := "caster" if _h(cell, 941) < .4 and _in(c, p + bow * 7.0, geometry) and float(_rail(c, p + bow * 7.0 + o).distance) > 30.0 else "canoe"
				if not sets.has(who): sets[who] = {transforms = [], customs = [], points = []}
				var at := Vector3(p.x, level + WaterSurface.LIFT, p.y)
				sets[who].transforms.append(Transform3D(Basis(Vector3.UP, heading), at))
				sets[who].customs.append(Color(_h(cell, 939), .001, 0.0, 0.0))
				sets[who].points.append(at)
				fishers += 1; counts.boats += 1
			fz += 48.0
	_moored(c, counts, sets)
	for kind: String in sets:
		var spec: Dictionary = Meshes.BOATS[kind]
		var set: Dictionary = sets[kind]
		for i in set.transforms.size(): # what drifting hyacinth keeps off (game/water_drift.gd): the beat, and how far to its sides
			var t: Transform3D = set.transforms[i]; var run := Vector2(t.basis.z.x, t.basis.z.z).normalized() * (float(set.customs[i].g) * 500.0 + float(spec.length) * .5)
			c.root.set_meta("water_beats", c.root.get_meta("water_beats", []) + [[Vector2(t.origin.x, t.origin.z) - run, Vector2(t.origin.x, t.origin.z) + run, float(spec.turn) + float(spec.length) * .4 + .5]])
		var box := _box_of(set.points, Vector3(1, 0, 1) * (float(spec.turn) + float(spec.length) * 3.0) + Vector3(0, 6, 0))
		for part: String in (["", "_wake"] if spec.get("wake", true) else [""]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[kind + part]
			mm.instance_count = set.transforms.size()
			for i in set.transforms.size():
				mm.set_instance_transform(i, set.transforms[i])
				mm.set_instance_custom_data(i, set.customs[i])
			mm.custom_aabb = box
			var node := MultiMeshInstance3D.new()
			node.name = "SkyWater_" + kind + part
			node.multimesh = mm
			node.material_override = materials[kind + part]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = float(spec.range) * (1.0 if part == "" else .6)
			node.visibility_range_end_margin = 40.0
			node.set_meta("sky_water_kind", kind + part)
			node.add_to_group(&"sky_water_all")
			if KEEP:
				node.set_meta("transforms", set.transforms); node.set_meta("customs", set.customs)
				node.add_to_group(&"sky_water_kept")
			c.root.add_child(node)

const MAST_TOP := 8.0         # game/geographic_ohe_layout.gd MAST: an ordinary cantilever mast's height
const MAST_BIRDS := 24        # crows a stretch of overhead line at most

## Crows on the tops of the overhead line's masts: about one mast in six, some with a
## second bird. Called for each support of a stretch from game/geographic_railway_chunk.gd
## `build_ohe` (a builder thread). Only ordinary cantilever masts on the open line (not
## portals, not under bridges, not anchor masts, not at stations). A mast stands 3.1 m and
## more from the track centre; a crow leaving it flies along the line and out over the
## land, never over the track (its kind's `spread` is 0, tests/test_sky_water_life.gd).
static func mast(chunk, plan: Dictionary) -> void:
	(load("res://game/track_edges.gd") as GDScript).mast(chunk, plan) # creepers up its foot (docs/track-edges.md)
	if OFF or not ready or plan.get("portal", false) or plan.get("soffit", false): return
	var posts: Array = plan.get("posts", [])
	for i in posts.size():
		var base: Vector3 = posts[i]
		var a := Vector2(base.x + chunk.origin.x, base.z + chunk.origin.z)
		if _h(a, 951) > .17: continue
		var anchors: Array = plan.get("anchors", [])
		if anchors.is_empty(): continue
		var ends := false
		for other: Dictionary in anchors:
			if other.has("terminate") and int(other.terminate.post) == i: ends = true
		if ends: continue
		if chunk.geo != null and Sites.contains(chunk.geo.station_sites, a.x, a.y, 25.0): continue
		var contact: Vector3 = anchors[0 if i == 0 else anchors.size() - 1].contact
		var away := Vector2(base.x - contact.x, base.z - contact.z)
		if away.length() < 2.4: continue
		away = away.normalized()
		# No other track on the side the crow flies off to (a yard, a second line).
		if chunk.geo != null:
			var crowded := false
			for d in [7.0, 14.0, 22.0]:
				if float(chunk.geo.nearest_rail(a.x + away.x * d, a.y + away.y * d).distance) < 6.0: crowded = true
			if crowded: continue
		var node := chunk.root.get_node_or_null("SkyWater_crow_mast") as MultiMeshInstance3D
		if node == null:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes["crow"]
			mm.instance_count = MAST_BIRDS
			mm.visible_instance_count = 0
			node = MultiMeshInstance3D.new()
			node.name = "SkyWater_crow_mast"
			node.multimesh = mm
			node.material_override = materials["crow_mast"]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = float(KINDS["crow_mast"].range)
			node.visibility_range_end_margin = 30.0
			node.set_meta("sky_water_kind", "crow_mast")
			node.add_to_group(&"sky_water_all")
			node.set_meta("box", AABB(base, Vector3.ZERO))
			if KEEP:
				node.set_meta("transforms", []); node.set_meta("customs", [])
				node.add_to_group(&"sky_water_kept")
			chunk.root.add_child(node)
		var mm2 := node.multimesh
		for k in 2 if _h(a, 953) < .25 else 1:
			var n := mm2.visible_instance_count
			if n >= MAST_BIRDS: return
			var at := base + Vector3(away.x, 0, away.y) * (.04 * k) + Vector3(-away.y, 0, away.x) * (.13 * k) + Vector3.UP * MAST_TOP
			var t := _bird(at, _h(a, 955 + k) * TAU, lerpf(1.35, 1.6, _h(a, 957 + k)))
			var data := Color(_h(a, 959 + k), -1.0, fposmod(away.angle() / TAU, 1.0), 0.0)
			mm2.set_instance_transform(n, t)
			mm2.set_instance_custom_data(n, data)
			mm2.visible_instance_count = n + 1
			var box: AABB = (node.get_meta("box") as AABB).expand(at)
			node.set_meta("box", box)
			mm2.custom_aabb = AABB(box.position - Vector3(40, 3, 40), box.size + Vector3(80, 12, 80))
			if KEEP: node.get_meta("transforms").append(t); node.get_meta("customs").append(data)

## Water lilies on ponds: patches a few metres in from the bank, on the ponds the hyacinth
## has not carpeted (game/land_scenery.gd carpets about half the small ones: the same roll).
static func _lilies(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var transforms := []
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water" or WaterSurface.kind_of(feature) != WaterSurface.KIND_POND: continue
		var geometry: Dictionary = feature.geometry
		var polys: Array = geometry.coordinates if geometry.type == "MultiPolygon" else [geometry.coordinates]
		if polys.is_empty() or polys[0].is_empty(): continue
		var ring: Array = polys[0][0]
		var key := Vector2(ring[0][0], ring[0][1]) + o
		var area := WaterSurface._area(feature)
		if area < 2500.0 and _h(key, 173) < .45: continue # carpeted with hyacinth
		if _h(key, 1101) > .6: continue                   # not every pond has lilies
		var level: float = feature.get("water_height", 0.0)
		for i in range(1, ring.size()):
			var a := Vector2(ring[i - 1][0], ring[i - 1][1]); var b := Vector2(ring[i][0], ring[i][1])
			var length := a.distance_to(b)
			if length < 3.0: continue
			var t := (b - a) / length
			var n := Vector2(-t.y, t.x)
			if not _in(c, (a + b) * .5 + n * 2.0, geometry): n = -n
			var s := ceilf((a + o).dot(t) / 5.0) * 5.0 - (a + o).dot(t)
			while s < length and transforms.size() < 70:
				var p := a + t * s
				s += 5.0
				var ap := p + o
				if _h(ap, 1103) > .55: continue
				for row in 1 + int(_h(ap, 1105) * 2.4):
					var q := p + n * (3.0 + row * 2.6 + _h(ap, 1107 + row)) + t * (_h(ap, 1109 + row) - .5) * 2.0
					var open := _in_tile(q, 4.0)
					for d in [Vector2.ZERO, Vector2(2.2, 0), Vector2(-2.2, 0), Vector2(0, 2.2), Vector2(0, -2.2)]:
						if open and not _in(c, q + d, geometry): open = false
					if not open: continue
					if float(_rail(c, q + o).distance) < GAUGE or c._near_mapped_rail(q, 12.0): continue
					if Sites.contains(c.geo.station_sites, q.x + o.x, q.y + o.y, 6.0): continue
					transforms.append(Transform3D(Basis(Vector3.UP, _h(ap, 1111 + row) * TAU).scaled(Vector3.ONE * lerpf(.8, 1.3, _h(ap, 1113 + row))), Vector3(q.x, level + WaterSurface.LIFT, q.y)))
	if transforms.is_empty(): return
	counts.lilies = transforms.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = meshes["lily"]
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = "SkyWater_lily"
	node.multimesh = mm
	node.material_override = materials["lily"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 190.0
	node.visibility_range_end_margin = 20.0
	node.set_meta("sky_water_kind", "lily")
	node.add_to_group(&"sky_water_all")
	if KEEP:
		node.set_meta("transforms", transforms)
		node.add_to_group(&"sky_water_kept")
	c.root.add_child(node)

## Fish rising: on ponds, canals and backwaters within 150 m of the line, a rise every so
## often somewhere in a few metres round each place on an absolute 24 m lattice (a quarter
## of its cells), 4 m and more inside the bank.
static func _rises(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var transforms := []; var customs := []; var points := []
	var waters := []
	for feature: Dictionary in c.tile_features:
		if feature.kind == "water" and WaterSurface.kind_of(feature) not in [WaterSurface.KIND_SEA, WaterSurface.KIND_RIVER]: waters.append(feature)
	if waters.is_empty(): return
	var z := ceilf(o.y / 24.0) * 24.0
	while z < o.y + 512.0:
		var x := ceilf(o.x / 24.0) * 24.0
		while x < o.x + 512.0:
			var cell := Vector2(x, z)
			x += 24.0
			if transforms.size() >= 48: break
			if _h(cell, 1401) > .25: continue
			var p := cell + Vector2(_h(cell, 1403) - .5, _h(cell, 1405) - .5) * 18.0 - o
			if not _in_tile(p, 8.0): continue
			for feature: Dictionary in waters:
				var geometry: Dictionary = feature.geometry
				if not _in(c, p, geometry): continue
				var open := true
				for d in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
					if not _in(c, p + d, geometry): open = false; break
				if not open: break
				var rd := float(_rail(c, p + o).distance)
				if rd < GAUGE + 6.0 or rd > 150.0: break
				var at := Vector3(p.x, float(feature.get("water_height", 0.0)) + WaterSurface.LIFT + .02, p.y)
				transforms.append(Transform3D(Basis(), at))
				customs.append(Color(_h(cell, 1407), 0.0, 0.0, 0.0))
				points.append(at)
				break
		z += 24.0
	if transforms.is_empty(): return
	counts.rises = transforms.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = meshes["rise"]
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
	mm.custom_aabb = _box_of(points, Vector3(7, .5, 7))
	var node := MultiMeshInstance3D.new()
	node.name = "SkyWater_rise"
	node.multimesh = mm
	node.material_override = materials["rise"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 150.0
	node.visibility_range_end_margin = 20.0
	node.set_meta("sky_water_kind", "rise")
	node.add_to_group(&"sky_water_all")
	if KEEP:
		node.set_meta("transforms", transforms)
		node.add_to_group(&"sky_water_kept")
	c.root.add_child(node)

## Butterflies in the verge and dragonflies over wet ground: threes to sixes on an absolute
## 32 m lattice (a third of its cells), 10-45 m from the line, knee to head high. Seen from
## a standing or a slow train; drawn to 70 m.
static func _flutterers(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var transforms := []; var customs := []; var points := []
	var z := ceilf(o.y / 32.0) * 32.0
	while z < o.y + 512.0:
		var x := ceilf(o.x / 32.0) * 32.0
		while x < o.x + 512.0:
			var cell := Vector2(x, z)
			x += 32.0
			if transforms.size() >= 180: break
			if _h(cell, 1501) > .33: continue
			var centre := cell + Vector2(_h(cell, 1503) - .5, _h(cell, 1505) - .5) * 26.0
			var p := centre - o
			if not _in_tile(p, 8.0): continue
			if c._class_at(p.x, p.y) in [4, 5, 6, 7, 8]: continue
			var rd := float(_rail(c, centre).distance)
			if rd < 13.0 or rd > 45.0: continue
			if Sites.contains(c.geo.station_sites, centre.x, centre.y, 6.0): continue
			var wet := false
			for water in c.water_levels:
				if _in(c, p, water.geometry): wet = true; break
			if wet: continue
			var dragon := 1.0 if _paddy(c, p) and _h(cell, 1507) < .6 else 0.0
			var ground: float = c._ground(p.x, p.y)
			for i in 3 + int(_h(cell, 1509) * 3.6):
				var at := Vector3(p.x + (_h(cell, 1511 + i * 3) - .5) * 5.0, ground + lerpf(.5, 1.5, _h(cell, 1512 + i * 3)) + dragon * .4, p.y + (_h(cell, 1513 + i * 3) - .5) * 5.0)
				transforms.append(Transform3D(Basis(), at))
				customs.append(Color(_h(cell, 1550 + i), _h(cell, 1570 + i), dragon, 0.0))
				points.append(at)
		z += 32.0
	if transforms.is_empty(): return
	counts.flutterers = transforms.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = meshes["flutter"]
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
	mm.custom_aabb = _box_of(points, Vector3(4, 2, 4))
	var node := MultiMeshInstance3D.new()
	node.name = "SkyWater_flutter"
	node.multimesh = mm
	node.material_override = materials["flutter"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 70.0
	node.visibility_range_end_margin = 10.0
	node.set_meta("sky_water_kind", "flutter")
	node.add_to_group(&"sky_water_all")
	if KEEP:
		node.set_meta("transforms", transforms); node.set_meta("customs", customs)
		node.add_to_group(&"sky_water_kept")
	c.root.add_child(node)

## Fireflies: clusters in the growth 16-75 m from the line (each fly within 6 m of its cluster's middle) on an absolute 48 m lattice, half
## a metre to a few metres over the ground. Seen on damp nights only (the keeper's shares).
static func _fireflies(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var transforms := []; var customs := []; var points := []
	var z := ceilf(o.y / 48.0) * 48.0
	while z < o.y + 512.0:
		var x := ceilf(o.x / 48.0) * 48.0
		while x < o.x + 512.0:
			var cell := Vector2(x, z)
			x += 48.0
			if transforms.size() >= FIREFLIES_A_TILE: break
			if _h(cell, 1001) > .55: continue
			var centre := cell + Vector2(_h(cell, 1003) - .5, _h(cell, 1005) - .5) * 40.0
			var p := centre - o
			if not _in_tile(p, 8.0): continue
			if c._class_at(p.x, p.y) in [4, 5, 6, 7, 8]: continue
			var rd := float(_rail(c, centre).distance)
			if rd < 16.0 or rd > 75.0: continue
			if Sites.contains(c.geo.station_sites, centre.x, centre.y, 6.0): continue
			var wet := false
			for water in c.water_levels:
				if _in(c, p, water.geometry): wet = true; break
			if wet: continue
			var ground: float = c._ground(p.x, p.y)
			for i in 5 + int(_h(cell, 1007) * 9.0):
				var q := p + Vector2(_h(cell, 1011 + i * 3) - .5, _h(cell, 1012 + i * 3) - .5) * 12.0
				var at := Vector3(q.x, ground + lerpf(.5, 3.6, _h(cell, 1013 + i * 3)), q.y)
				transforms.append(Transform3D(Basis(), at))
				customs.append(Color(_h(cell, 1050 + i), _h(cell, 1009), 0.0, 0.0))
				points.append(at)
		z += 48.0
	if transforms.is_empty(): return
	counts.fireflies = transforms.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = meshes["firefly"]
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
	mm.custom_aabb = _box_of(points, Vector3(3, 2, 3))
	var node := MultiMeshInstance3D.new()
	node.name = "SkyWater_firefly"
	node.multimesh = mm
	node.material_override = materials["firefly"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 130.0
	node.visibility_range_end_margin = 20.0
	node.set_meta("sky_water_kind", "firefly")
	node.add_to_group(&"sky_water_all")
	if KEEP:
		node.set_meta("transforms", transforms); node.set_meta("customs", customs)
		node.add_to_group(&"sky_water_kept")
	c.root.add_child(node)

const WIRE_BIRDS := 40        # drongos a stretch of overhead line at most
const WIRE_CLEAR := .8        # a bird sits only where the catenary is this far over the contact wire

## Drongos on the catenary: a row of two to six on about one span in eleven, on the upper
## (catenary) wire in the first metres from a support, where it runs a metre over the
## contact wire the pantograph touches (7 m over the rail); mid-span, where the two wires
## close, none. Each now and then sallies out to the side and comes back to its place.
## Called for each span from game/geographic_railway_chunk.gd `build_ohe` (a builder
## thread). Not at stations; not where tracks lie on both sides.
static func wire(chunk, span: Dictionary) -> void:
	if OFF or not ready or str(span.get("kind", "")) != "run": return
	var messengers: Array = span.get("messengers", []); var contacts: Array = span.get("contacts", [])
	if messengers.size() < 2 or contacts.size() < 2: return
	var from: Vector3 = messengers[0]; var to: Vector3 = messengers[1]
	var a := Vector2(from.x + chunk.origin.x, from.z + chunk.origin.z)
	var roll := _h(a, 1601)
	if roll > .115: return
	# (Mostly a row of drongos; on one span in forty a single kingfisher instead.)
	var kind := "wire_bird" if roll <= .09 else "wire_kingfisher"
	var along := Vector3(to.x - from.x, 0, to.z - from.z)
	var run := along.length()
	if run < 4.0 or from.y - float(contacts[0].y) < WIRE_CLEAR: return
	along /= run
	if chunk.geo != null:
		if Sites.contains(chunk.geo.station_sites, a.x, a.y, 25.0): return
	# The side they sally to: the one with no other track within reach.
	var side := Vector2(-along.z, along.x) * (1.0 if _h(a, 1603) < .5 else -1.0)
	if chunk.geo != null:
		var free := false
		for attempt in 2:
			var crowded := false
			for d in [4.0, 9.0, 14.0]:
				if float(chunk.geo.nearest_rail(a.x + side.x * float(d), a.y + side.y * float(d)).distance) < 3.2: crowded = true
			if not crowded: free = true; break
			side = -side
		if not free: return
	var node := chunk.root.get_node_or_null("SkyWater_" + kind) as MultiMeshInstance3D
	if node == null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[KINDS[kind].mesh]
		mm.instance_count = WIRE_BIRDS
		mm.visible_instance_count = 0
		node = MultiMeshInstance3D.new()
		node.name = "SkyWater_" + kind
		node.multimesh = mm
		node.material_override = materials[kind]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = float(KINDS[kind].range)
		node.visibility_range_end_margin = 20.0
		node.set_meta("sky_water_kind", kind)
		node.add_to_group(&"sky_water_all")
		node.set_meta("box", AABB(from, Vector3.ZERO))
		if KEEP:
			node.set_meta("transforms", []); node.set_meta("customs", [])
			node.add_to_group(&"sky_water_kept")
		chunk.root.add_child(node)
	var mm2 := node.multimesh
	var at_metres := 1.0 + _h(a, 1605) * 1.5
	for k in (2 + int(_h(a, 1607) * 4.6) if kind == "wire_bird" else 1):
		var n := mm2.visible_instance_count
		if n >= WIRE_BIRDS or at_metres > run - .3: return
		var t := at_metres / run
		var at: Vector3 = from.lerp(to, t)
		# (Only while the wire is still well over the contact wire.)
		if at.y - lerpf(float(contacts[0].y), float(contacts[1].y), t) < WIRE_CLEAR: return
		var facing := side * (1.0 if _h(a, 1611 + k) < .7 else -1.0)
		var bird := _bird(at, atan2(-facing.x, -facing.y), lerpf(1.25, 1.5, _h(a, 1621 + k)))
		var data := Color(_h(a, 1631 + k), -1.0, fposmod(side.angle() / TAU, 1.0), 0.0)
		mm2.set_instance_transform(n, bird)
		mm2.set_instance_custom_data(n, data)
		mm2.visible_instance_count = n + 1
		var box: AABB = (node.get_meta("box") as AABB).expand(at)
		node.set_meta("box", box)
		mm2.custom_aabb = AABB(box.position - Vector3(28, 3, 28), box.size + Vector3(56, 9, 56))
		if KEEP: node.get_meta("transforms").append(bird); node.get_meta("customs").append(data)
		at_metres += lerpf(.3, .8, _h(a, 1641 + k))

## One MultiMesh of birds under the tile's root. `box`: everything they can reach (tile metres).
static func _emit(c, name: String, transforms: Array, customs: Array, box: AABB) -> MultiMeshInstance3D:
	var spec: Dictionary = KINDS[name]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = meshes[spec.mesh]
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
	mm.custom_aabb = box
	var node := MultiMeshInstance3D.new()
	node.name = "SkyWater_" + name
	node.multimesh = mm
	node.material_override = materials[name]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = float(spec.range)
	node.visibility_range_end_margin = 40.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.set_meta("sky_water_kind", name)
	node.add_to_group(&"sky_water_all")
	if KEEP:
		node.set_meta("transforms", transforms); node.set_meta("customs", customs)
		node.add_to_group(&"sky_water_kept")
	c.root.add_child(node)
	return node

static func _box_of(points: Array, grow: Vector3) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points: box = box.expand(p)
	return AABB(box.position - grow, box.size + grow * 2.0)

## Egrets: groups in the wet fields 24-220 m from the line, and ones and twos wading at the
## edge of ponds, canals and backwaters. Each group is listed for the keeper, which puts it
## up as the train comes.
static func _egrets(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var field := {transforms = [], customs = [], groups = [], points = []}
	var wade := {transforms = [], customs = [], groups = [], points = []}
	# Fields: an absolute 64 m lattice, about half its cells tried.
	var x0 := ceilf(o.x / 64.0) * 64.0
	var z0 := ceilf(o.y / 64.0) * 64.0
	var z := z0
	while z < o.y + 512.0:
		var x := x0
		while x < o.x + 512.0:
			var cell := Vector2(x, z)
			x += 64.0
			if counts.egret_groups >= EGRET_GROUPS: break
			if _h(cell, 601) > .5: continue
			var centre := cell + Vector2(_h(cell, 603) - .5, _h(cell, 605) - .5) * 44.0
			var p := centre - o
			if not _paddy(c, p): continue
			var rail := _rail(c, centre)
			if float(rail.distance) < 24.0 or float(rail.distance) > 220.0: continue
			# Most where a rider sees them best: half the cells within 100 m, a fifth beyond.
			if float(rail.distance) > 100.0 and _h(cell, 601) > .2: continue
			var away := _away(c, centre)
			if not _clear_way(c, centre, away): continue
			var first: int = field.transforms.size()
			var n := 2 + int(_h(cell, 607) * 6.0)
			for i in n:
				var q := p + Vector2(_h(cell, 611 + i * 7) - .5, _h(cell, 613 + i * 7) - .5) * 15.0
				if not Kerala.dry_clear(c, q, .5): continue
				var y: float = Planting.height(c, q, .3)
				if not is_finite(y): continue
				field.transforms.append(_bird(Vector3(q.x, y, q.y), _h(cell, 617 + i * 7) * TAU, lerpf(1.25, 1.7, _h(cell, 619 + i * 7))))
				field.customs.append(Color(_h(cell, 621 + i * 7), -1.0, fposmod(away.angle() / TAU + (_h(cell, 623) - .5) * .12, 1.0), 0.0))
				field.points.append(Vector3(q.x, y, q.y))
			var placed: int = field.transforms.size() - first
			if placed == 0: continue
			field.groups.append({at = Vector3(p.x, c._ground(p.x, p.y), p.y), first = first, count = placed, until = 0})
			counts.egret_groups += 1; counts.egrets += placed
		z += 64.0
	# The water's edge: every 24 m of shore, about a third tried; one to three birds a few
	# metres apart, standing in the shallows.
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water": continue
		if WaterSurface.kind_of(feature) == WaterSurface.KIND_SEA: continue
		var level: float = feature.get("water_height", 0.0)
		var geometry: Dictionary = feature.geometry
		var polys: Array = geometry.coordinates if geometry.type == "MultiPolygon" else [geometry.coordinates]
		for poly: Array in polys:
			if poly.is_empty(): continue
			var ring: Array = poly[0]
			for i in range(1, ring.size()):
				if counts.egret_groups >= EGRET_GROUPS + 4: break
				var a := Vector2(ring[i - 1][0], ring[i - 1][1]); var b := Vector2(ring[i][0], ring[i][1])
				var length := a.distance_to(b)
				if length < 3.0: continue
				var t := (b - a) / length
				var n := Vector2(-t.y, t.x)
				if not _in(c, (a + b) * .5 + n * 2.0, geometry): n = -n
				var s := ceilf((a + o).dot(t) / 24.0) * 24.0 - (a + o).dot(t)
				while s < length:
					var p := a + t * s
					s += 24.0
					var ap := p + o
					if _h(ap, 631) > .42 or not _in_tile(p, 6.0): continue
					var rd := float(_rail(c, ap).distance)
					if rd < GAUGE or rd > 220.0: continue
					if Sites.contains(c.geo.station_sites, ap.x, ap.y, 8.0): continue
					var away := _away(c, ap)
					if not _clear_way(c, ap, away): continue
					var first: int = wade.transforms.size()
					for k in 1 + int(_h(ap, 633) * 2.6):
						var q := p + n * lerpf(1.3, 2.2, _h(ap, 635 + k)) + t * (k * 3.4 - 2.0)
						if not _in_tile(q, 2.0) or not _in(c, q, geometry) or not _in(c, q + n * .8, geometry): continue
						if float(_rail(c, q + o).distance) < GAUGE or c._near_mapped_rail(q, 12.0): continue
						var at := Vector3(q.x, level + WaterSurface.LIFT - .13, q.y)
						wade.transforms.append(_bird(at, _h(ap, 637 + k) * TAU, lerpf(1.25, 1.7, _h(ap, 639 + k))))
						wade.customs.append(Color(_h(ap, 641 + k), -1.0, fposmod(away.angle() / TAU + (_h(ap, 643) - .5) * .12, 1.0), 0.0))
						wade.points.append(at)
					var placed: int = wade.transforms.size() - first
					if placed == 0: continue
					wade.groups.append({at = Vector3(p.x, level, p.y), first = first, count = placed, until = 0})
					counts.egret_groups += 1; counts.waders += placed
	# Crows on the ground beside the line: ones to threes picking over open ground 23-70 m
	# out (an absolute 64 m lattice, a sixth of its cells), up and away as the train comes.
	var crows := {transforms = [], customs = [], groups = [], points = []}
	z = z0
	while z < o.y + 512.0:
		var x := x0
		while x < o.x + 512.0:
			var cell := Vector2(x + 32.0, z + 32.0)
			x += 64.0
			if crows.groups.size() >= 5: break
			if _h(cell, 1301) > .17: continue
			var centre := cell + Vector2(_h(cell, 1303) - .5, _h(cell, 1305) - .5) * 44.0
			var p := centre - o
			if not _in_tile(p, 8.0) or c._class_at(p.x, p.y) in [4, 5, 6, 7, 8]: continue
			var rd := float(_rail(c, centre).distance)
			if rd < 23.0 or rd > 70.0: continue
			var away := _away(c, centre)
			if not _clear_way(c, centre, away, 36.0): continue
			var first: int = crows.transforms.size()
			for i in 1 + int(_h(cell, 1307) * 2.7):
				var q := p + Vector2(_h(cell, 1311 + i * 7) - .5, _h(cell, 1313 + i * 7) - .5) * 5.0
				if not Kerala.dry_clear(c, q, .4): continue
				var y: float = Planting.height(c, q, .3)
				if not is_finite(y): continue
				crows.transforms.append(_bird(Vector3(q.x, y, q.y), _h(cell, 1317 + i * 7) * TAU, lerpf(1.3, 1.6, _h(cell, 1319 + i * 7))))
				crows.customs.append(Color(_h(cell, 1321 + i * 7), -1.0, fposmod(away.angle() / TAU + (_h(cell, 1323) - .5) * .12, 1.0), 0.0))
				crows.points.append(Vector3(q.x, y, q.y))
			var placed: int = crows.transforms.size() - first
			if placed == 0: continue
			crows.groups.append({at = Vector3(p.x, c._ground(p.x, p.y), p.y), first = first, count = placed, until = 0})
			counts.ground_crows += placed
		z += 64.0
	for pair in [["egret_field", field], ["egret_wade", wade], ["crow_ground", crows]]:
		var set: Dictionary = pair[1]
		if set.transforms.is_empty(): continue
		var shape: Vector4 = KINDS[pair[0]].loop_shape
		var reach := shape.x + shape.y + 20.0
		var node := _emit(c, pair[0], set.transforms, set.customs, _box_of(set.points, Vector3(reach, shape.z * 1.5 + 8.0, reach)))
		# For the keeper: the groups, and every bird's own data to write back with a new clock.
		node.set_meta("flush_groups", set.groups)
		if pair[0] == "crow_ground": node.set_meta("flush_ahead", 60.0)
		node.set_meta("flush_customs", PackedColorArray(set.customs))
		node.add_to_group(&"sky_water_flush")

## Fishing stakes in the backwaters, rivers and bigger ponds, a cormorant drying its wings
## on some: ones to threes on an absolute 40 m lattice, 6 m or more from the bank.
static func _stakes(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var stakes := []; var birds := []; var customs := []; var points := []
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water": continue
		var kind := WaterSurface.kind_of(feature)
		if kind == WaterSurface.KIND_SEA or kind == WaterSurface.KIND_CANAL: continue
		if kind == WaterSurface.KIND_POND and WaterSurface._area(feature) < 6000.0: continue
		var level: float = feature.get("water_height", 0.0)
		var geometry: Dictionary = feature.geometry
		var z := ceilf(o.y / STAKE_CELL) * STAKE_CELL
		while z < o.y + 512.0:
			var x := ceilf(o.x / STAKE_CELL) * STAKE_CELL
			while x < o.x + 512.0:
				var cell := Vector2(x, z)
				x += STAKE_CELL
				if stakes.size() >= 18: break
				if _h(cell, 651) > .2: continue
				var p := cell + Vector2(_h(cell, 653) - .5, _h(cell, 655) - .5) * 28.0 - o
				if not _in_tile(p, 8.0): continue
				var open := true
				for d in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
					if not _in(c, p + d, geometry): open = false; break
				if not open: continue
				# Near a bank: stakes stand in the shallows, not out in the channel.
				var near_bank := false
				for d in [Vector2(26, 0), Vector2(-26, 0), Vector2(0, 26), Vector2(0, -26)]:
					if not _in(c, p + d, geometry): near_bank = true; break
				if not near_bank and _h(cell, 657) > .25: continue
				var rd := float(_rail(c, p + o).distance)
				if rd < 22.0 or rd > 320.0 or c._near_mapped_rail(p, 20.0): continue
				var along := Vector2.from_angle(_h(cell, 659) * TAU)
				for k in 1 + int(_h(cell, 661) * 2.8):
					var q := p + along * (k * 2.6) + along.orthogonal() * (_h(cell, 663 + k) - .5) * .8
					if not _in(c, q, geometry): continue
					var top := lerpf(.8, 1.7, _h(cell, 667 + k))
					stakes.append(Transform3D(Basis(Vector3(1, 0, .3).normalized(), (_h(cell, 669 + k) - .5) * .12), Vector3(q.x, level + top - 1.5, q.y)))
					counts.stakes += 1
					if _h(cell, 671 + k) < .6:
						var at := Vector3(q.x, level + top, q.y)
						birds.append(_bird(at, _h(cell, 673 + k) * TAU, lerpf(.95, 1.15, _h(cell, 675 + k))))
						customs.append(Color(_h(cell, 677 + k), -1.0, 0.0, 0.0))
						points.append(at)
						counts.cormorants += 1
			z += STAKE_CELL
	if stakes.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stake_mesh
	mm.instance_count = stakes.size()
	for i in stakes.size(): mm.set_instance_transform(i, stakes[i])
	var node := MultiMeshInstance3D.new()
	node.name = "SkyWater_stakes"
	node.multimesh = mm
	node.material_override = stake_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 380.0
	node.visibility_range_end_margin = 30.0
	node.set_meta("sky_water_kind", "stakes")
	node.add_to_group(&"sky_water_all")
	if KEEP: node.set_meta("transforms", stakes)
	c.root.add_child(node)
	if not birds.is_empty(): _emit(c, "cormorant", birds, customs, _box_of(points, Vector3(2, 2, 2)))

## Brahminy kites: a pair wheeling over most tiles with wide water, one over a few others.
static func _kites(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var water := 0.0
	var wet: Array = []
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water": continue
		var area := WaterSurface._area(feature)
		water += area
		if area > 4000.0: wet.append(feature)
	var roll := _h(o, 701)
	if roll > (.8 if water > 15000.0 else .25): return
	var centre := Vector2(96.0 + _h(o, 703) * 320.0, 96.0 + _h(o, 705) * 320.0)
	for attempt in 14:
		var p := Vector2(60.0 + _h(o, 707 + attempt) * 392.0, 60.0 + _h(o, 727 + attempt) * 392.0)
		var inside := false
		for feature: Dictionary in wet:
			if _in(c, p, feature.geometry): inside = true; break
		if inside: centre = p; break
	var ground: float = c._ground(centre.x, centre.y)
	var transforms := []; var customs := []; var points := []
	var n := 2 if _h(o, 741) < .55 else 1
	for i in n:
		var radius := lerpf(28.0, 70.0, _h(o, 743 + i))
		var height := lerpf(38.0, 90.0, _h(o, 745 + i))
		var at := Vector3(centre.x + (_h(o, 747 + i) - .5) * 60.0, ground, centre.y + (_h(o, 749 + i) - .5) * 60.0)
		transforms.append(_bird(at, 0.0, lerpf(1.25, 1.45, _h(o, 751 + i))))
		customs.append(Color(_h(o, 753 + i), radius / 100.0, height / 100.0, _h(o, 755 + i)))
		points.append(at)
		counts.kites += 1
	_emit(c, "kite", transforms, customs, _box_of(points, Vector3(130, 110, 130)))

## Crows about their business: one to four to a tile, each flying its own wide wandering
## round at tree-top height, 18 m and more over the highest ground near its middle (so
## over the masts wherever it crosses the line).
static func _crows(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var transforms := []; var customs := []; var points := []
	for i in 2 + int(_h(o, 831) * 4.6):
		var centre := Vector2(110.0 + _h(o, 833 + i) * 292.0, 110.0 + _h(o, 843 + i) * 292.0)
		var ground := -INF
		for d in [Vector2.ZERO, Vector2(70, 0), Vector2(-70, 0), Vector2(0, 70), Vector2(0, -70)]:
			ground = maxf(ground, float(c._ground(centre.x + d.x, centre.y + d.y)))
		var rail := _rail(c, centre + o)
		if float(rail.distance) < 200.0: ground = maxf(ground, float(rail.height))
		var at := Vector3(centre.x, ground, centre.y)
		transforms.append(_bird(at, 0.0, lerpf(1.3, 1.6, _h(o, 853 + i))))
		customs.append(Color(_h(o, 863 + i), lerpf(45.0, 100.0, _h(o, 873 + i)) / 100.0, lerpf(20.0, 30.0, _h(o, 883 + i)) / 100.0, _h(o, 893 + i)))
		points.append(at)
		counts.crows += 1
	_emit(c, "crow_wander", transforms, customs, _box_of(points, Vector3(190, 45, 190)))
	# An egret or two on the wing over wet country: across the fields at tree-top height,
	# white against the green, the same wide rounds as the crows'.
	var wet: bool = not c.water_levels.is_empty()
	if not wet:
		for probe in [Vector2(128, 128), Vector2(384, 128), Vector2(128, 384), Vector2(384, 384), Vector2(256, 256)]:
			if _paddy(c, probe): wet = true; break
	if not wet: return
	transforms = []; customs = []; points = []
	for i in 1 + int(_h(o, 1701) * 2.5):
		var centre := Vector2(110.0 + _h(o, 1703 + i) * 292.0, 110.0 + _h(o, 1713 + i) * 292.0)
		var ground := -INF
		for d in [Vector2.ZERO, Vector2(70, 0), Vector2(-70, 0), Vector2(0, 70), Vector2(0, -70)]:
			ground = maxf(ground, float(c._ground(centre.x + d.x, centre.y + d.y)))
		var rail := _rail(c, centre + o)
		if float(rail.distance) < 200.0: ground = maxf(ground, float(rail.height))
		var at := Vector3(centre.x, ground, centre.y)
		transforms.append(_bird(at, 0.0, lerpf(1.25, 1.7, _h(o, 1723 + i))))
		customs.append(Color(_h(o, 1733 + i), lerpf(50.0, 110.0, _h(o, 1743 + i)) / 100.0, lerpf(20.0, 34.0, _h(o, 1753 + i)) / 100.0, _h(o, 1763 + i)))
		points.append(at)
		counts.egrets_on_the_wing += 1
	_emit(c, "egret_wander", transforms, customs, _box_of(points, Vector3(200, 50, 200)))

## Terns working low over wide water: a loose flock of four to nine wheeling 6-14 m over
## the surface, its middle 95 m and more from the railway and 60 m from any bank, so the
## whole wandering wheel stays over open water and clear of the bridge.
static func _terns(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var flocks := 0
	for feature: Dictionary in c.tile_features:
		if feature.kind != "water" or flocks >= 2: continue
		var kind := WaterSurface.kind_of(feature)
		if kind not in [WaterSurface.KIND_BACKWATER, WaterSurface.KIND_RIVER] or WaterSurface._area(feature) < 40000.0: continue
		var geometry: Dictionary = feature.geometry
		for attempt in 10:
			var p := Vector2(70.0 + _h(o, 1201 + attempt + flocks * 17) * 372.0, 70.0 + _h(o, 1221 + attempt + flocks * 17) * 372.0)
			var open := true
			for d in [Vector2.ZERO, Vector2(60, 0), Vector2(-60, 0), Vector2(0, 60), Vector2(0, -60)]:
				if not _in(c, p + d, geometry): open = false; break
			if not open: continue
			var rd := float(_rail(c, p + o).distance)
			if rd < 95.0 or rd > 420.0 or c._near_mapped_rail(p, 90.0): continue
			var at := Vector3(p.x, float(feature.get("water_height", 0.0)), p.y)
			var radius := lerpf(18.0, 32.0, _h(o, 1241 + flocks))
			var height := lerpf(6.0, 14.0, _h(o, 1243 + flocks))
			var phase := _h(o, 1245 + flocks)
			var transforms := []; var customs := []
			for i in 4 + int(_h(o, 1247 + flocks) * 5.6):
				transforms.append(_bird(at, 0.0, lerpf(1.2, 1.5, _h(o, 1251 + i + flocks * 31))))
				customs.append(Color(_h(o, 1281 + i + flocks * 31), radius / 100.0, height / 100.0, phase))
			counts.terns += transforms.size()
			_emit(c, "tern", transforms, customs, AABB(at - Vector3(75, 0, 75), Vector3(150, 30, 150)))
			flocks += 1
			break

## Pigeons wheeling over a station: one flock over each station whose site's centre is in
## this tile, 17 m and more over the ground (over the masts and the footbridge).
static func _pigeons(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var seen := {}
	var key := Vector2i(floori(o.x / 512.0 + .5), floori(o.y / 512.0 + .5))
	for zone: Dictionary in c.geo.station_sites.get(key, []):
		if zone.get("access_zone", false) or zone.get("standin", false) or seen.has(zone.get("code", "")): continue
		var centre: Vector3 = zone.centre
		var p := Vector2(centre.x, centre.z) - o
		if not _in_tile(p, 0.0): continue
		seen[zone.get("code", "")] = true
		var site := Vector2(centre.x, centre.z)
		var transforms := []; var customs := []
		var radius := lerpf(24.0, 40.0, _h(site, 763))
		var height := lerpf(19.0, 30.0, _h(site, 765))
		var phase := _h(site, 767)
		var at := Vector3(p.x, centre.y, p.y)
		for i in 6 + int(_h(site, 769) * 17.0):
			transforms.append(_bird(at, 0.0, lerpf(1.1, 1.3, _h(site, 771 + i))))
			customs.append(Color(_h(site, 811 + i), radius / 100.0, height / 100.0, phase))
			counts.pigeons += 1
		_emit(c, "pigeon", transforms, customs, AABB(at - Vector3(90, 0, 90), Vector3(180, 60, 180)))

## Birds crossing the sky on a line through the tile: egrets in a loose V and crows in a
## straggling stream, mostly at dusk and dawn (the keeper's shares), a few by day.
static func _lines(c, counts: Dictionary) -> void:
	var o := Vector2(c.origin.x, c.origin.z)
	var ground: float = c._ground(256.0, 256.0)
	for pair in [["egret_line", .55, 5, 12, 781], ["crow_line", .5, 9, 22, 791], ["bat_line", .45, 7, 18, 801]]:
		var name: String = pair[0]
		var salt: int = pair[4]
		if _h(o, salt) > float(pair[1]): continue
		var at := Vector3(256.0, ground, 256.0)
		var heading := _h(o, salt + 1)
		var height := lerpf(28.0, 95.0, _h(o, salt + 2))
		var phase := _h(o, salt + 3)
		var transforms := []; var customs := []
		for i in int(pair[2]) + int(_h(o, salt + 4) * float(pair[3])):
			transforms.append(_bird(at, 0.0, lerpf(1.15, 1.45, _h(o, salt + 20 + i))))
			customs.append(Color(_h(o, salt + 60 + i), heading, height / 100.0, phase))
		counts[name] += transforms.size()
		_emit(c, name, transforms, customs, AABB(at - Vector3(1150, 0, 1150), Vector3(2300, 140, 2300)))
