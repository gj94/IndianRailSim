extends Node3D
## People in the rain on the platforms near the camera (docs/wet-weather.md "People in the rain"):
## presentation only. Nothing the railway, the timetable, boarding or the walker's platform
## navigation reads is changed: the waiting crowd is where game/platform_crowd_moves.gd has it (those
## with a roof near walk under it), the people getting on and off keep their paths
## (game/passenger_crowd.gd). What changes here is what they hold: as a shower reaches a station the
## people standing in the open put umbrellas up, one after another over half a minute (the
## black Kerala umbrella mostly, some coloured), a few pull a towel or a bag over their heads;
## under the roof umbrellas stay folded; people stepping off a train into the open put theirs up
## as they go. When the rain stops they fold them again, slowly.
## One MultiMesh of umbrellas and one of towels; the crowd near the camera is listed every 0.4 s
## and looked at five times a second, whoever of it is walking every frame; the walking passengers'
## places come from passenger_crowd.gd each frame it draws them (`walkers`).
const Plan := preload("res://game/platform_crowd_plan.gd")
const Moves := preload("res://game/platform_crowd_moves.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const WeatherGround := preload("res://game/weather_ground.gd")
const Figures := preload("res://game/passenger_figures.gd")
const CrowdView := preload("res://game/platform_crowd_view.gd")
const MAX_UMBRELLAS := 160
const MAX_TOWELS := 48
const REACH := 110.0
const RAIN_UP := .12      # rain over the place at which the first umbrellas go up
const COLOURS := [Color(.035, .035, .04), Color(.035, .035, .04), Color(.035, .035, .04), Color(.04, .05, .09), Color(.20, .04, .05), Color(.05, .12, .10), Color(.30, .22, .05), Color(.18, .05, .20)]
var wv                     # game/geographic_world.gd
var game                   # the running game, when there is one
var umbrella_mm: MultiMesh
var towel_mm: MultiMesh
## id -> how far up its umbrella is 0..1 (eased).
var _open := {}
var _grips := {}           # figure and person -> Figures.hold_point (that person's hand and head)
var _wait := 0.0
var _people: Array = []    # this round's people near the camera: [Moves.Person, the rain over them, Moves]
var _moved := -1
var timing := 0.0
## Walking passengers this frame (passenger_crowd.gd fills it): [Transform3D (scene), id].
static var walkers: Array = []
## Everybody in the rain has their umbrella up at once (tools that take one picture).
static var hurry := false

func _ready() -> void:
	name = "WeatherUmbrellas"
	umbrella_mm = _multimesh(umbrella_mesh(), MAX_UMBRELLAS, "Umbrellas", _material(.42))
	towel_mm = _multimesh(towel_mesh(), MAX_TOWELS, "Towels", _material(.85))
	for n in get_children(): n.visible = false
	_ubuf.resize(MAX_UMBRELLAS * 16); _tbuf.resize(MAX_TOWELS * 16)

## (A shader: an umbrella is caught by the gusts and by the air of a passing train, about the hand
## that holds it: game/shaders/weather_umbrella.gdshader.)
func _material(rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shaders/weather_umbrella.gdshader")
	m.set_shader_parameter("rough", rough)
	return m

func _multimesh(mesh: Mesh, count: int, label: String, material: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.custom_aabb = box_about(Vector3.ZERO)
	add_child(node)
	return mm

## Where the umbrellas can be: about the camera, no wider. A box of the whole map was in reach of every lamp there is.
const BOX_STEP := 10.0
const BOX_HALF := REACH + BOX_STEP + 25.0 # (the people are read again every 0.4 s, from a train at speed too)
var _box_at := Vector3.ZERO
static func box_about(at: Vector3) -> AABB:
	return AABB(at - Vector3(BOX_HALF, 1000.0, BOX_HALF), Vector3(2.0 * BOX_HALF, 2000.0, 2.0 * BOX_HALF))

## An open umbrella in the hand's frame (origin at the hand, y up): eight gores of a shallow
## dome, the ribs' tips dipping, and the shaft down to the handle.
static func umbrella_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, .98, 0)
	var radius := .50
	var gores := 8
	for i in gores:
		var a0 := TAU * i / gores; var a1 := TAU * (i + 1) / gores
		var mid := (a0 + a1) * .5
		var p0 := Vector3(cos(a0) * radius, .80, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, .80, sin(a1) * radius)
		# A gore sags between its ribs: a middle ring a little lower and in.
		var m0 := Vector3(cos(a0) * radius * .55, .93, sin(a0) * radius * .55)
		var m1 := Vector3(cos(a1) * radius * .55, .93, sin(a1) * radius * .55)
		var sag := Vector3(cos(mid) * radius * .93, .79, sin(mid) * radius * .93)
		for tri in [[top, m0, m1], [m0, p0, sag], [m0, sag, m1], [m1, sag, p1]]:
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			if n.y < 0.0: n = -n
			for v: Vector3 in tri:
				st.set_color(Color.WHITE); st.set_normal(n); st.add_vertex(v)
	# The shaft and the hooked handle (a thin box from the hand to the top).
	_box(st, Vector3(0, .49, 0), Vector3(.018, .98, .018), Color(.3, .3, .3))
	_box(st, Vector3(0, -.02, .03), Vector3(.025, .05, .08), Color(.25, .14, .06))
	return st.commit()

## A towel or a cloth bag held over the head: a draped sheet.
static func towel_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := .26; var d := .20
	var pts := [Vector3(-w, -.10, -d), Vector3(0, .03, -d * 1.1), Vector3(w, -.10, -d), Vector3(-w, -.12, d * .6), Vector3(0, .02, d * .6), Vector3(w, -.12, d * .6)]
	for tri in [[0, 1, 4], [0, 4, 3], [1, 2, 5], [1, 5, 4]]:
		var a: Vector3 = pts[tri[0]]; var b: Vector3 = pts[tri[1]]; var c: Vector3 = pts[tri[2]]
		var n := (b - a).cross(c - a).normalized()
		if n.y < 0.0: n = -n
		for v: Vector3 in [a, b, c]:
			st.set_color(Color.WHITE); st.set_normal(n); st.add_vertex(v)
	return st.commit()

static func _box(st: SurfaceTool, c: Vector3, size: Vector3, colour: Color) -> void:
	var h := size * .5
	var faces := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD], [Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
	for f in faces:
		var n: Vector3 = f[0]; var u: Vector3 = f[1]; var r: Vector3 = f[2]
		var o := c + n * h * n.abs()
		var du := u * h.y; var dr := r * Vector3(h.x, 0, h.z).dot(r.abs())
		var q := [o - du - dr, o - du + dr, o + du + dr, o - du - dr, o + du + dr, o + du - dr]
		for v: Vector3 in q:
			st.set_color(colour); st.set_normal(n); st.add_vertex(v)

## Is a roof over this place on a face (road `eid`, `s` along it, `lateral` from its track centre)?
## The face's sheds (station_platform_civil.gd shelters()): over the column line +- half the
## roof's width, along the shed runs.
static func covered(graph, station: Dictionary, eid: String, s: float, lateral: float, runs_cache: Dictionary = {}) -> bool:
	var face: Dictionary = Bands.face(station, eid)
	if face.is_empty(): return false
	var host := face
	if face.get("island", false) and not face.get("primary", true):
		host = Bands.face(station, face.partner, -float(face.platform_side))
		if host.is_empty(): host = face
	# (A face's shed runs worked out once: per person it was half a second a big station.)
	if not runs_cache.has(eid): runs_cache[eid] = Civil.shed_runs(graph, station, face)
	var runs: Array = runs_cache[eid]
	if Civil.shade_at(runs, s) < .6: return false
	var under := roofed_strip(face)
	return lateral > under.x and lateral < under.y

## From where to where across a face its shed keeps the rain off (metres from the track's centre).
static func roofed_strip(face: Dictionary) -> Vector2:
	if face.get("island", false): return Vector2(-INF, INF)
	var width: float = face.platform_width
	var centre: float = 2.02 + width * .5
	var half: float = minf(5.0, width + 1.0) * .5 - .3
	return Vector2(centre - half, centre + half)

## `rain` the rain now at the camera (0..1); every 0.4 s the people near the camera are re-read.
func update(delta: float, rain: float) -> void:
	if wv == null: return
	var t0 := Time.get_ticks_usec()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null: return
	var origin: Vector3 = wv.coordinate_origin
	var eye := camera.global_position + origin
	if _box_at.distance_to(camera.global_position) > BOX_STEP:
		_box_at = camera.global_position
		for n in get_children(): (n as MultiMeshInstance3D).custom_aabb = box_about(_box_at)
	_wait -= delta
	if _wait <= 0.0:
		_wait = .4
		_people = []
		_near_stations = []
		if rain > .01 or not _open.is_empty():
			for st in (wv.world.stations if wv.get("world") != null else []):
				if Vector2(st.origin.x - eye.x, st.origin.z - eye.z).length() > 500.0: continue
				_near_stations.append(st)
				# The rain over the station, once a round (a look-up for every person every frame
				# cost milliseconds: review, 9 Dec 2026).
				var st_rain := _place_rain(st.origin - origin, rain)
				var here = Moves.stations.get(String(st.code))
				if here == null: continue
				var local: Vector3 = here.frame.affine_inverse() * camera.global_position
				for p: Moves.Person in here.people:
					if Vector2(p.at.x - local.x, p.at.z - local.z).length() < REACH: _people.append([p, st_rain, here])
	if _people.is_empty() and _open.is_empty() and rain <= .01:
		if umbrella_mm.visible_instance_count != 0: umbrella_mm.visible_instance_count = 0
		if towel_mm.visible_instance_count != 0: towel_mm.visible_instance_count = 0
		for n in get_children():
			if n.visible: n.visible = false
		return
	# The waiting crowd five times a second (their umbrellas open over seconds); the people walking
	# every frame, after them in the buffers.
	_static_dt += delta
	_static_wait -= delta
	if _static_wait <= 0.0 or _moved != Moves.version:
		_moved = Moves.version
		_static_wait = .2
		var su := 0; var st_n := 0
		var seen := _walker_ids
		_walking.clear()
		for entry: Array in _people:
			var p: Moves.Person = entry[0]
			seen[p.id] = true
			if p.moving:
				_walking.append(entry)
				continue
			var at: Transform3D = entry[2].frame
			var res := _hold(p.id, at * p.at, atan2(-p.fwd.x, -p.fwd.z), entry[1], p.covered, _static_dt, p.seated, su, st_n, p.figure, p.id)
			su = res.x; st_n = res.y
		for id in _open.keys():
			if not seen.has(id):
				_open.erase(id)
				_let_go(id)
		_walker_ids = {}
		_static_nu = su; _static_nt = st_n; _static_dt = 0.0
		_pushed_round = true
	var nu := _static_nu; var nt := _static_nt
	for entry: Array in _walking:
		var p: Moves.Person = entry[0]
		var at: Transform3D = entry[2].frame
		var res := _hold(p.id, at * p.at, atan2(-p.fwd.x, -p.fwd.z), entry[1], p.covered, delta, p.seated, nu, nt, p.figure, p.id)
		nu = res.x; nt = res.y
	for w: Array in walkers:
		var xf: Transform3D = w[0]
		var id: int = int(w[1]) * 31 + 7
		var abs_at := xf.origin + origin
		_on_face = String(w[2]) if w.size() > 2 else ""; _on_point = w[3] if w.size() > 3 else Vector2.ZERO
		var cov := _on_face == "-" or _roof_over(id, abs_at, t0)   # ("-": still within a coach)
		var res := _hold(id, xf.origin, atan2(xf.basis.z.x, xf.basis.z.z), rain, cov, delta, false, nu, nt, Figures.STYLE[posmod(int(w[1]), Figures.STYLE.size())], int(w[1]))
		nu = res.x; nt = res.y
		_walker_ids[id] = true
	if _since.size() > 4000: _since.clear()
	if _walker_cache.size() > 2000: _walker_cache.clear()
	# One buffer upload a frame for each (a set_instance_* call per person went through the
	# renderer's command queue one by one: milliseconds with a big station's crowd).
	# Only when something changed: the waiting crowd's round, or people walking (each push
	# waits on the renderer).
	if _pushed_round or not walkers.is_empty() or not _walking.is_empty() or nu != umbrella_mm.visible_instance_count or nt != towel_mm.visible_instance_count:
		_pushed_round = false
		# (The same places are not sent again: every writing makes the lamps near draw their shadows anew.)
		var now := [hash(_ubuf) if nu > 0 else _sent[0], hash(_tbuf) if nt > 0 else _sent[1]]
		if now[0] != _sent[0]: umbrella_mm.buffer = _ubuf
		if now[1] != _sent[1]: towel_mm.buffer = _tbuf
		_sent = now
		if umbrella_mm.visible_instance_count != nu: umbrella_mm.visible_instance_count = nu
		if towel_mm.visible_instance_count != nt: towel_mm.visible_instance_count = nt
		for n in get_children():
			var show: bool = (n as MultiMeshInstance3D).multimesh.visible_instance_count > 0
			if n.visible != show: n.visible = show
	timing = maxf(timing, (Time.get_ticks_usec() - t0) * .001)

func _place_rain(at: Vector3, rain: float) -> float:
	if CrowdView.force_rain >= 0.0: return CrowdView.force_rain
	if hurry: return rain
	var g := WeatherGround.at(Vector2(at.x, at.z))
	return maxf(g.a, rain * .0) if g != Color(0, 0, 0, 0) else rain

var _walking: Array = []   # of `_people`, those walking just now
var _walker_cache := {}      # walker -> [a roof over them?, when that was asked (microseconds), the platform road]
var _asking := 0             # microseconds spent on that this frame
var _asking_frame := 0       # the frame's own time (update()'s start)
const NOBODY := 1 << 62
var _waiting := NOBODY       # the oldest answer that had to wait this frame (0: somebody new)
var _turn := NOBODY          # the same of the frame before: no younger one goes ahead of it
var _sheds := {}             # station code -> its faces' shed runs (they never change)
var _walker_ids := {}
var _ubuf := PackedFloat32Array()
var _pushed_round := false
var _sent := [0, 0]          # what the two batches hold
var _tbuf := PackedFloat32Array()       # walkers seen since the last round of the waiting crowd
var _static_wait := 0.0
var _static_dt := 0.0
var _static_nu := 0
var _static_nt := 0
var _up := {}               # id -> [figure, seated, person, the open umbrella in their own frame, its colour]
const NONE := []
var _since := {}            # id -> when the rain over them passed their mark (real seconds)
var _near_stations: Array = []
const ASK_AGAIN := 1000000   # microseconds a walker's answer holds (a step or two)
const ASK_BUDGET := 500      # microseconds a frame for asking
## Is there a roof over this walker? Asked again every second, each walker at their own moment and
## no more than ASK_BUDGET a frame; the old answer holds until then, and somebody new counts as
## under a roof (nobody opens an umbrella in their first two seconds anyway). Until 25 December
## 2026 every answer was dropped at once every 0.4 s and all asked again in one frame, the
## station's shed runs worked out afresh for each: 20 to 40 ms, two and a half times a second,
## while the passengers of a train standing in the rain walked away (docs/train-hitches.md).
func _roof_over(id: int, abs_at: Vector3, frame: int) -> bool:
	if _asking_frame != frame:
		_asking_frame = frame; _asking = 0; _turn = _waiting; _waiting = NOBODY
	var known: Array = _walker_cache.get(id, [])
	var asked: int = 0 if known.is_empty() else known[1]
	if asked > 0 and frame - asked < ASK_AGAIN: return known[0]
	if _asking >= ASK_BUDGET or asked > _turn:
		_waiting = mini(_waiting, asked)
		return known.is_empty() or known[0]
	var began := Time.get_ticks_usec()
	var cov := false
	if _on_face != "" and _on_point != Vector2.ZERO: cov = _covered_there(_on_face, _on_point)
	else:
		_on_face = known[2] if not known.is_empty() else ""
		cov = _walker_covered(abs_at)
	_walker_cache[id] = [cov, frame, _on_face]
	_asking += Time.get_ticks_usec() - began
	return cov

var _on_face := ""           # the platform road that walker was last on: looked at first (in), found (out)
var _on_point := Vector2.ZERO   # where on it, when whoever moves that walker says so (metres along the road, metres from its centre)
## The same for a walker whose platform and place on it are known: no road is searched for them (0.2 ms each at Shoranur).
func _covered_there(road: String, point: Vector2) -> bool:
	for st in _near_stations:
		if road not in st.platform_tracks: continue
		if not _sheds.has(st.code): _sheds[st.code] = {}
		return covered(wv.world.graph, st, road, point.x, point.y, _sheds[st.code])
	return false

## A walking passenger's place: under a roof if a station's shed is over it.
func _walker_covered(abs_at: Vector3) -> bool:
	var graph = wv.world.graph
	for st in _near_stations:
		if Vector2(st.origin.x - abs_at.x, st.origin.z - abs_at.z).length() > 600.0: continue
		var roads: Array = st.platform_tracks
		if _on_face in roads:
			roads = roads.duplicate(); roads.erase(_on_face); roads.push_front(_on_face)
		for eid in roads:
			var face: Dictionary = Bands.face(st, eid)
			if face.is_empty() or float(face.get("platform_width", 0.0)) <= 0.0: continue
			var s: float = Bands.closest_s(graph, eid, abs_at)
			var p: Vector3 = graph.position(eid, s)
			var out_dir: Vector3 = graph.tangent(eid, s, 1).cross(Vector3.UP) * float(face.platform_side)
			var lateral := (abs_at - p).dot(out_dir)
			if lateral < 1.9 or lateral > 2.1 + float(face.platform_width) * (1.0 if not face.island else 1.0): continue
			_on_face = eid
			if not _sheds.has(st.code): _sheds[st.code] = {}
			return covered(graph, st, eid, s, lateral, _sheds[st.code])
	return false

## One instance into a MultiMesh buffer (TRANSFORM_3D with colours: 12 + 4 floats).
## (Written in place in the member arrays: a packed array handed to a function may be a copy.)
func _put(umbrella: bool, i: int, xf: Transform3D, c: Color) -> void:
	var o := i * 16
	var b := xf.basis
	if umbrella:
		_ubuf[o] = b.x.x; _ubuf[o + 1] = b.y.x; _ubuf[o + 2] = b.z.x; _ubuf[o + 3] = xf.origin.x
		_ubuf[o + 4] = b.x.y; _ubuf[o + 5] = b.y.y; _ubuf[o + 6] = b.z.y; _ubuf[o + 7] = xf.origin.y
		_ubuf[o + 8] = b.x.z; _ubuf[o + 9] = b.y.z; _ubuf[o + 10] = b.z.z; _ubuf[o + 11] = xf.origin.z
		_ubuf[o + 12] = c.r; _ubuf[o + 13] = c.g; _ubuf[o + 14] = c.b; _ubuf[o + 15] = c.a
	else:
		var v := [b.x.x, b.y.x, b.z.x, xf.origin.x, b.x.y, b.y.y, b.z.y, xf.origin.y, b.x.z, b.y.z, b.z.z, xf.origin.z, c.r, c.g, c.b, c.a]
		for k in 16: _tbuf[o + k] = v[k]

## The arm comes up when the umbrella is far enough open to be worth holding, and goes down after.
func _take(id: int, level: int) -> void:
	if Figures.holding.get(id, 0) != level:
		Figures.holding[id] = level
		Figures.holding_version += 1

func _let_go(id: int) -> void:
	if Figures.holding.erase(id): Figures.holding_version += 1

## Eases one person's umbrella (or towel) towards up or folded and draws it. Returns the counts.
## `angle` is the way the person faces (their -Z). `figure` (index into Figures.PEOPLE) and
## `person` (the id their seed comes from) say whose hand holds it and how tall they are: a
## schoolboy's umbrella is not a tall man's.
func _hold(id: int, at: Vector3, angle: float, rain_here: float, is_covered: bool, delta: float, seated: bool, nu: int, nt: int, figure: int, person: int) -> Vector2i:
	var h := absi(id)
	# Who goes for what: most an umbrella, some a towel or a bag, a few just get wet.
	var carries := Moves.carries(id)
	# Each at their own moment: from a light shower's first minute to its half-minute later.
	var keen := float((h / 1000) % 97) / 97.0
	var raining := not is_covered and rain_here > RAIN_UP + keen * .12 and carries < 2
	# Not all at once: each notices the rain, finds the umbrella in the bag and opens it in their own
	# time, from a couple of seconds to half a minute after the rain over them passes their mark.
	var now := Time.get_ticks_msec() * .001
	if raining and nu < MAX_UMBRELLAS and _open.get(id, 0.0) >= 1.0:
		# Fully up, and it stays up: the same umbrella in the same hand as the frame before.
		var up_now: Array = _up.get(id, NONE)
		if not up_now.is_empty() and up_now[0] == figure and up_now[1] == seated and up_now[2] == person:
			_put(true, nu, Transform3D(Basis(Vector3.UP, angle), at) * (up_now[3] as Transform3D), up_now[4])
			return Vector2i(nu + 1, nt)
	if raining:
		if not _since.has(id): _since[id] = now
	else: _since.erase(id)
	var wants := raining and (hurry or now - float(_since[id]) > 2.0 + keen * 28.0)
	var open: float = _open.get(id, 0.0)
	var target := 1.0 if wants else 0.0
	open = move_toward(open, target, delta * (.5 if wants else .25) * (1.0 + keen) * (20.0 if hurry else 1.0))
	if open <= .001:
		_open.erase(id)
		_let_go(id)
		return Vector2i(nu, nt)
	_open[id] = open
	var basis := Basis(Vector3.UP, angle)
	var grip_key := figure * 2 + (1 if seated else 0) + person * 64
	if not _grips.has(grip_key):
		if _grips.size() > 4000: _grips.clear()
		var sits := seated and figure < Figures.RIDERS; var drawn: Array = Figures.parts(Figures.PEOPLE[figure], person, sits)
		_grips[grip_key] = Figures.hold_point(drawn[0], Figures.seed_of(person)) if drawn.size() == 1 else Figures.People.Motion.hold_point(Figures.People.info(str(drawn[0]).trim_suffix("_sit")), sits, Figures.seed_of(person))
	var grip: Dictionary = _grips[grip_key]
	if carries == 0 and nu < MAX_UMBRELLAS:
		# In the raised hand, leaning back over the holder's own head and a hand's breadth
		# above it; it opens from a furled stick.
		# (The arm comes up over the first third of the opening, in eight steps.)
		var arm := clampi(ceili(clampf(open * 3.0, 0.0, 1.0) * 7.0), 1, 7)
		_take(id, arm)
		var raised := smoothstep(0.0, 1.0, float(arm) / 7.0)
		var hand: Vector3 = at + basis * (grip.down as Vector3).lerp(grip.hand, raised)
		var opening := smoothstep(0.0, 1.0, clampf(open * 1.5 - .5, 0.0, 1.0))
		# The shaft leans from the hand to a point over the holder's own head, so the canopy
		# covers them and not the platform beside them.
		var grip_at: Vector3 = grip.hand
		var over := Vector3(grip_at.x * .55, float(grip.head) + .22, grip_at.z * .5)
		var shaft: Vector3 = over - grip_at
		var up := shaft.normalized()
		var right := Vector3.RIGHT.slide(up).normalized()
		var tilt := Basis(right, up, right.cross(up))
		var reach: float = clampf(shaft.length() / .98, .4, 1.15)
		var scale := Vector3(maxf(opening, .08), reach * lerpf(.85, 1.0, opening), maxf(opening, .08))
		_put(true, nu, Transform3D(basis * tilt * Basis.from_scale(scale), hand), COLOURS[h % COLOURS.size()])
		if open >= 1.0:
			if _up.size() > 2000: _up.clear()
			_up[id] = [figure, seated, person, Transform3D(tilt * Basis.from_scale(scale), (grip.down as Vector3).lerp(grip.hand, raised)), COLOURS[h % COLOURS.size()]]
		return Vector2i(nu + 1, nt)
	_let_go(id)
	if carries == 1 and nt < MAX_TOWELS:
		var head: Vector3 = at + Vector3.UP * (float(grip.head) + .02 + (1.0 - open) * -.4)
		var cloth: Color = [Color(.75, .72, .62), Color(.55, .12, .10), Color(.20, .30, .55), Color(.85, .85, .80)][h % 4]
		_put(false, nt, Transform3D(basis * Basis.from_scale(Vector3.ONE * maxf(open, .2)), head), cloth)
		return Vector2i(nu, nt + 1)
	return Vector2i(nu, nt)
