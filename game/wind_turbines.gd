extends Node3D
## Wind turbines of the Palakkad gap (docs/palakkad-gap-scenery.md). Render only.
##
## The gap is one of India's windiest corridors: the westerly gap wind blows through
## it from June to September. KSEB's first wind farm (1995, nine 225 kW machines) is
## at Kanjikode, and the plains south of the line, from Kozhinjampara in Kerala to
## Kinathukadavu and Chettipalayam in Tamil Nadu, carry rows of larger machines.
## The farms here are placed plausibly, not surveyed (OpenStreetMap maps no turbine
## in the railway's corridor): rows across the wind, rotors facing west.
##
## Each line's farms are one MultiMesh (one draw, plus its depth pass), so a farm beyond
## the far clip costs nothing: the rotors turn and the far ones widen in game/shaders/wind_turbine.gdshader, so nothing runs
## per frame here. A child of the distant hills (game/geographic_horizon.gd): hidden
## with them (graphics setting), rebased with them, built once behind the loading
## screen. Each farm only with its line on (`line`; the gap's with the Palakkad line).
const Regions := preload("res://game/scenery_regions.gd")
const HORIZON := "res://data/terrain/horizon/"
const SINK := 8.0 # the tower foot stands this far below the coarse (minimum-filtered) relief

## Farms in map metres (x east, z south). `from` is the first site, rows run along
## `row` (across the wind, north-south), the next row `gap` further east (downwind).
const FARMS := [
	# KSEB Kanjikode (1995, Kerala's first wind farm): nine 225 kW machines, hub 31.5 m,
	# rotor 27 m, in the Kanjikode industrial area of Pudussery panchayat. thewindpower.net
	# puts it at 10 47' 45" N 76 43' 57" E (marked unconfirmed): 430 m south of the line.
	# The nine sites are clear ground round that point, 30 m or more from every mapped
	# building and road and outside the industrial campuses, 600-1150 m south of the
	# line (.local/agents-1206/tamil/kseb_sites.py).
	{name = "kanjikode", points = [Vector2(47280, -91800), Vector2(47440, -91640), Vector2(47700, -91700),
		Vector2(47440, -91540), Vector2(47520, -91480), Vector2(47920, -91800), Vector2(47300, -91440),
		Vector2(46920, -91480), Vector2(47280, -91260)], hub = 31.5, radius = 13.5, rpm = 42.0, clear = 550.0},
	# KINFRA park, Kanjikode (2017, 22 MW, eleven 2 MW machines bought by KSEB): hub 80 m,
	# rotor 100 m. Eleven clear sites 250 m apart, 2-2.6 km south of the line east of
	# Kanjikode station, 40 m from every mapped building and road, outside the industrial
	# campuses (.local/agents-1206/tamil/kinfra_sites.py).
	{name = "kinfra", points = [Vector2(52280, -90720), Vector2(52360, -90480), Vector2(52520, -90800),
		Vector2(52080, -90560), Vector2(52040, -90840), Vector2(52600, -90560), Vector2(52600, -91040),
		Vector2(51840, -90680), Vector2(52800, -90720), Vector2(51920, -90360), Vector2(51800, -90960)],
		hub = 80.0, radius = 50.0, rpm = 13.0, clear = 1500.0},
	# Kozhinjampara-Pudussery, the gap's floor south of Kanjikode and Walayar: 600 kW - 1.25 MW.
	{name = "kozhinjampara", from = Vector2(53500, -89300), row = Vector2(0, 1), rows = 5, per_row = 7,
		spacing = 210.0, gap = 820.0, hub = 60.0, radius = 26.0, rpm = 24.0, keep = .82},
	# Coimbatore's wind belt south of Madukkarai and Podanur, towards Kinathukadavu: 2 MW class.
	{name = "kinathukadavu", from = Vector2(71800, -101200), row = Vector2(0, 1), rows = 7, per_row = 9,
		spacing = 290.0, gap = 1350.0, hub = 78.0, radius = 42.0, rpm = 15.0, keep = .78},
	# Chettipalayam, south-east of Podanur, on the road to Palladam.
	{name = "chettipalayam", from = Vector2(80600, -108600), row = Vector2(0, 1), rows = 4, per_row = 8,
		spacing = 300.0, gap = 1450.0, hub = 80.0, radius = 44.0, rpm = 15.0, keep = .8},
	# Tamil Nadu's own wind country, beside the Dindigul and Pollachi lines (each with its
	# line; placed plausibly, not surveyed). Muppandal, where the Aralvaimozhi gap opens on
	# the plain, is one of the largest wind farms in the world: rows on both sides of the line.
	{name = "muppandal", line = "dindigul_line", from = Vector2(137600, 188300), row = Vector2(0, 1), rows = 6, per_row = 8,
		spacing = 260.0, gap = 950.0, hub = 65.0, radius = 30.0, rpm = 21.0, keep = .85},
	{name = "panakudi", line = "dindigul_line", from = Vector2(143800, 178400), row = Vector2(0, 1), rows = 4, per_row = 7,
		spacing = 280.0, gap = 1100.0, hub = 65.0, radius = 30.0, rpm = 21.0, keep = .8},
	# Kayathar, on the black-cotton upland between Kadambur and Kovilpatti.
	{name = "kayathar", line = "dindigul_line", from = Vector2(163200, 99800), row = Vector2(0, 1), rows = 5, per_row = 7,
		spacing = 300.0, gap = 1200.0, hub = 65.0, radius = 30.0, rpm = 21.0, keep = .75},
	# The Udumalai and Palladam belt, north of the line between Gomangalam and Maivadi Road.
	{name = "udumalai", line = "pollachi_line", from = Vector2(93500, -81200), row = Vector2(0, 1), rows = 6, per_row = 8,
		spacing = 320.0, gap = 1500.0, hub = 78.0, radius = 41.0, rpm = 15.0, keep = .75},
]
const CLEAR_OF_LINE := 1100.0 # metres from the railway's axis (a farm's `clear` overrides)
const TOWNS := [[Vector2(72874, -114409), 6500.0], [Vector2(75320, -110726), 2600.0], [Vector2(70313, -103676), 1500.0]]

var count := 0

## Wanted with the Palakkad line on (today's railway, the R101 map, has no gap).
static func wanted() -> bool:
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	if Regions.GAP_OFF or not Kerala.branch_lines or not FileAccess.file_exists(HORIZON + "index.json"): return false
	for farm: Dictionary in FARMS:
		if Kerala.switch_on(_line(farm)): return true
	return false

static func _line(farm: Dictionary) -> String:
	return str(farm.get("line", "palakkad_line"))

func build(origin: Vector3) -> void:
	name = "WindTurbines"
	position = -origin
	var all := sites()
	count = all.size()
	var by_line := {}
	for site: Dictionary in all: by_line.get_or_add(site.line, []).append(site)
	var material := ShaderMaterial.new()
	material.shader = preload("res://game/shaders/wind_turbine.gdshader")
	var mesh := turbine_mesh() if count > 0 else null
	for line: String in by_line: _group(line, by_line[line], mesh, material)

func _group(line: String, all: Array, mesh: ArrayMesh, material: Material) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = all.size()
	for i in all.size():
		var site: Dictionary = all[i]
		multimesh.set_instance_transform(i, site.transform)
		multimesh.set_instance_custom_data(i, site.custom)
	var multimesh_instance := MultiMeshInstance3D.new()
	multimesh_instance.name = "Turbines_" + line
	multimesh_instance.multimesh = multimesh
	multimesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	multimesh_instance.material_override = material
	add_child(multimesh_instance)

func rebase(origin: Vector3) -> void:
	position = -origin

## Every turbine: {base (absolute ground point), hub, radius, transform (hub frame,
## absolute), custom (speed, phase, tower length)}. Deterministic.
static func sites() -> Array:
	var out := []
	var heights := {}
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	for farm: Dictionary in FARMS:
		if not Kerala.switch_on(_line(farm)): continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(farm.name)
		var points: Array = farm.get("points", [])
		if points.is_empty():
			var row: Vector2 = farm.row
			var across := Vector2(1, 0) # downwind (east)
			for k in int(farm.rows):
				for j in int(farm.per_row):
					var keep := rng.randf() < float(farm.keep)
					var jitter := Vector2(rng.randf_range(-.18, .18) * float(farm.gap), rng.randf_range(-.2, .2) * float(farm.spacing))
					if keep: points.append(farm.from + across * (float(farm.gap) * k + float(farm.spacing) * .5 * (j % 2)) + row * float(farm.spacing) * j + Vector2(jitter.x, 0) + row * jitter.y)
		for p: Vector2 in points:
				var yaw := -PI * .5 + rng.randf_range(-.1, .1) # rotor facing west, into the gap wind
				var stopped := rng.randf() < .08
				var phase := rng.randf()
				var size := rng.randf_range(.96, 1.04)
				if not _clear(p, float(farm.get("clear", CLEAR_OF_LINE))): continue
				var ground := _height(heights, p)
				if is_nan(ground): continue
				var radius: float = float(farm.radius) * size
				var hub: float = float(farm.hub) * size
				var facing := Vector3(sin(yaw), 0, cos(yaw))
				var centre := Vector3(p.x, ground + hub, p.y) + facing * radius * .13
				var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * radius)
				var speed: float = 0.0 if stopped else float(farm.rpm) * TAU / 60.0 * rng.randf_range(.85, 1.1)
				out.append({farm = farm.name, line = _line(farm), base = Vector3(p.x, ground, p.y), hub = hub, radius = radius,
					transform = Transform3D(basis, centre),
					custom = Color(speed, phase, (hub + SINK) / radius - .05, 0)})
	return out

static func _clear(p: Vector2, clear: float) -> bool:
	for town: Array in TOWNS:
		if p.distance_to(town[0]) < float(town[1]): return false
	for hit: Dictionary in Regions.locate(p.x, p.y):
		if float(hit.d) < clear: return false
	if Regions.ghat_forest(p.x, p.y) > .2: return false
	return true

## Ground under a site from the distant hills' relief (int16 decimetres, 128 m step),
## the lowest of the four samples round it, less SINK; NAN on steep or missing ground.
static func _height(cache: Dictionary, p: Vector2) -> float:
	var index: Dictionary = cache.get("index", {})
	if index.is_empty():
		index = JSON.parse_string(FileAccess.get_file_as_string(HORIZON + "index.json"))
		cache.index = index
	var tile: float = float(index.tile); var n := int(index.samples); var step: float = float(index.step)
	var key := Vector2i(floori(p.x / tile), floori(p.y / tile))
	if not cache.has(key):
		var bytes := FileAccess.get_file_as_bytes(HORIZON + "%d_%d.bin" % [key.x, key.y])
		cache[key] = bytes if bytes.size() == 4 + n * n * 2 else PackedByteArray()
	var bytes: PackedByteArray = cache[key]
	if bytes.is_empty(): return NAN
	var u := (p.x - key.x * tile) / step; var v := (p.y - key.y * tile) / step
	var i := clampi(floori(u), 0, n - 2); var j := clampi(floori(v), 0, n - 2)
	var lo := INF; var hi := -INF
	for c in [j * n + i, j * n + i + 1, (j + 1) * n + i, (j + 1) * n + i + 1]:
		var h := bytes.decode_s16(4 + c * 2)
		if h == -32768: return NAN
		lo = minf(lo, h * .1); hi = maxf(hi, h * .1)
	if hi - lo > 30.0: return NAN
	return lo - SINK

## One turbine in rotor radii, hub at the origin, rotor facing +z (see the shader for
## the parts). Proportions of a 2 MW machine: nacelle about 0.3 R long, tower 0.06 R
## across at the foot. Off-white glass-fibre and steel.
static func turbine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(.80, .81, .80)
	var grey := Color(.70, .71, .70)
	# Tower: a 12-sided taper, mesh y 0 at the top and 1 at the foot; the shader turns
	# that into a tower hanging down to the ground (mirrored in y: `flip`).
	var sides := 12
	for s in sides:
		var a0 := TAU * s / sides; var a1 := TAU * (s + 1) / sides
		var top0 := Vector3(cos(a0) * .036, 0, -.13 + sin(a0) * .036); var top1 := Vector3(cos(a1) * .036, 0, -.13 + sin(a1) * .036)
		var foot0 := Vector3(cos(a0) * .06, 1, -.13 + sin(a0) * .06); var foot1 := Vector3(cos(a1) * .06, 1, -.13 + sin(a1) * .06)
		var n0 := Vector3(cos(a0), 0, sin(a0)); var n1 := Vector3(cos(a1), 0, sin(a1))
		var out := (n0 + n1) * .5
		_tri(st, [top0, foot0, foot1], [n0, n0, n1], out, white, 2, 0.0, true)
		_tri(st, [top0, foot1, top1], [n0, n1, n1], out, white, 2, 0.0, true)
	# Nacelle: a box behind the hub, its floor on the tower top.
	_box(st, Vector3(-.045, -.05, -.31), Vector3(.045, .045, -.02), white, 0)
	# Obstruction lamp on the nacelle's roof.
	_box(st, Vector3(-.01, .045, -.27), Vector3(.01, .07, -.25), Color(.5, .05, .03), 3)
	# Spinner: an 8-sided cone pointing upwind.
	for s in 8:
		var a0 := TAU * s / 8.0; var a1 := TAU * (s + 1) / 8.0
		var r0 := Vector3(cos(a0) * .045, sin(a0) * .045, -.02); var r1 := Vector3(cos(a1) * .045, sin(a1) * .045, -.02)
		var tip := Vector3(0, 0, .1)
		var out := Vector3(cos((a0 + a1) * .5), sin((a0 + a1) * .5), .6)
		_tri(st, [r0, r1, tip], [], out, grey, 1, 0.0)
	# Three blades in the plane z = .03: root, widest chord at 0.22 R, a narrow tip.
	for b in 3:
		var angle := TAU * b / 3.0 + PI * .5
		var axis := Vector2(cos(angle), sin(angle))
		var side := Vector2(-axis.y, axis.x)
		var stations := [[.04, .035, .03], [.22, .08, .016], [1.0, .02, .005]] # radius, chord, thickness
		var rings := []
		for station: Array in stations:
			var c := axis * float(station[0])
			var chord: float = station[1]; var thick: float = station[2]
			# Leading edge ahead (+side), trailing edge behind, pitched a little out of the plane.
			var lead := c + side * chord * .35; var trail := c - side * chord * .65
			rings.append([Vector3(lead.x, lead.y, .03 + chord * .35 * .2), Vector3(c.x, c.y, .03 + thick),
				Vector3(trail.x, trail.y, .03 - chord * .65 * .2), Vector3(c.x, c.y, .03 - thick)])
		for k in 2:
			var a: Array = rings[k]; var z: Array = rings[k + 1]
			for f in 4:
				var p0: Vector3 = a[f]; var p1: Vector3 = a[(f + 1) % 4]; var q0: Vector3 = z[f]; var q1: Vector3 = z[(f + 1) % 4]
				var centre := (p0 + p1 + q0 + q1) * .25
				var on_axis := Vector2(centre.x, centre.y).dot(axis)
				var out := centre - Vector3(axis.x * on_axis, axis.y * on_axis, .03)
				_tri(st, [p0, p1, q0], [], out, white, 1, angle)
				_tri(st, [p1, q1, q0], [], out, white, 1, angle)
		# Tip cap.
		var tip: Array = rings[2]
		_tri(st, [tip[0], tip[1], tip[2]], [], Vector3(axis.x, axis.y, 0), white, 1, angle)
		_tri(st, [tip[0], tip[2], tip[3]], [], Vector3(axis.x, axis.y, 0), white, 1, angle)
	var mesh := st.commit()
	# The shader stretches the tower down to the ground (up to about 3.2 radii).
	mesh.custom_aabb = AABB(Vector3(-1.1, -3.4, -1.1), Vector3(2.2, 4.6, 2.2))
	return mesh

## One triangle facing `out`: Godot draws clockwise-wound faces (seen from the
## viewer), so the corners are ordered with their cross product pointing inwards.
## Without `normals` the face normal is used. `flip`: the shader mirrors this part
## in y, which reverses its winding.
static func _tri(st: SurfaceTool, p: Array, normals: Array, out: Vector3, colour: Color, part: int, angle: float = 0.0, flip: bool = false) -> void:
	var mirror := Vector3(1, -1, 1) if flip else Vector3.ONE
	var a: Vector3 = p[0] * mirror; var b: Vector3 = p[1] * mirror; var c: Vector3 = p[2] * mirror
	var order := [0, 1, 2]
	if (b - a).cross(c - a).dot(out * mirror) > 0.0: order = [0, 2, 1]
	var face := (b - a).cross(c - a).normalized()
	if face.dot(out * mirror) < 0.0: face = -face
	face *= mirror # back to mesh space (a mirrored normal is mirrored back)
	for k: int in order:
		st.set_normal(normals[k] if not normals.is_empty() else face)
		st.set_color(colour)
		st.set_uv(Vector2(part, angle))
		st.add_vertex(p[k])

static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, colour: Color, part: int) -> void:
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
		Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	for face: Array in [[0, 1, 2, 3, Vector3.FORWARD], [4, 5, 6, 7, Vector3.BACK], [0, 1, 5, 4, Vector3.DOWN],
			[3, 2, 6, 7, Vector3.UP], [0, 4, 7, 3, Vector3.LEFT], [1, 5, 6, 2, Vector3.RIGHT]]:
		var n: Vector3 = face[4]
		_tri(st, [c[face[0]], c[face[1]], c[face[2]]], [n, n, n], n, colour, part)
		_tri(st, [c[face[0]], c[face[2]], c[face[3]]], [n, n, n], n, colour, part)
