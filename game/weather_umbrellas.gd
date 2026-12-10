extends Node3D
## People in the rain on the platforms near the camera (docs/wet-weather.md "People in the rain"):
## presentation only. Nothing the railway, the timetable, boarding or the walker's platform
## navigation reads is changed: the waiting crowd keeps its places (game/platform_crowd_plan.gd,
## where navigation blocks them), the people getting on and off keep their paths
## (game/passenger_crowd.gd). What changes is what they hold: as a shower reaches a station the
## people standing in the open put umbrellas up, one after another over half a minute (the
## black Kerala umbrella mostly, some coloured), a few pull a towel or a bag over their heads;
## under the roof umbrellas stay folded; people stepping off a train into the open put theirs up
## as they go. When the rain stops they fold them again, slowly.
## One MultiMesh of umbrellas and one of towels; the crowd's places are worked out once per
## station (the plan is deterministic) and re-checked every 0.4 s; the walking passengers'
## places come from passenger_crowd.gd each frame it draws them (`walkers`).
const Plan := preload("res://game/platform_crowd_plan.gd")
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
var _stations := {}        # station code -> [{at: Vector3 absolute, covered: bool, id: int, angle: float, seated: bool}]
var _wait := 0.0
var _people: Array = []    # this round's people near the camera: [at (absolute), id, covered, angle]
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

func _material(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	add_child(node)
	return mm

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

## The waiting crowd's people of one station, absolute, and whether a roof is over each.
## A station's crowd as worked out (on a worker: the first look at a big station's plan took
## milliseconds); empty until it is in.
func _crowd_ready(station: Dictionary) -> Array:
	var code := String(station.code)
	_mutex.lock()
	var have: bool = _stations.has(code)
	var out: Array = _stations.get(code, [])
	_mutex.unlock()
	if have:
		if _working.has(code):
			WorkerThreadPool.wait_for_task_completion(_working[code]); _working.erase(code)
		return out
	if not _working.has(code):
		# The station's footbridge plan is cached in a shared dictionary: made here, on the main
		# thread, so the worker only reads it.
		if wv != null and wv.get("world") != null: Civil.bridge_plan(wv.world.graph, station)
		_working[code] = WorkerThreadPool.add_task(func():
			var list := _crowd_of(station)
			_mutex.lock(); _stations[code] = list; _mutex.unlock(), false, "umbrella crowd")
	return []

func _exit_tree() -> void:
	for code in _working: WorkerThreadPool.wait_for_task_completion(_working[code])
	_working.clear()

func _crowd_of(station: Dictionary) -> Array:
	var code := String(station.code)
	var graph = wv.world.graph if wv != null and wv.get("world") != null else null
	var out := []
	if graph != null:
		var plan: Dictionary = Plan.plan(graph, station)
		var runs_cache := {}
		var n := 0
		for eid in plan:
			var road_hash := hash(code + eid)
			var detail: Dictionary = Bands.face(station, eid)
			var side: float = detail.platform_side
			for item in plan[eid]:
				n += 1
				var forward: Vector3 = graph.tangent(eid, item.s, 1)
				var out_dir: Vector3 = forward.cross(Vector3.UP) * side
				var lateral: float = 2.02 + detail.platform_width * .5 + item.across
				var at: Vector3 = graph.position(eid, item.s) + out_dir * lateral + Vector3.UP * 1.27
				var facing: Vector3 = forward * cos(item.angle) + out_dir * sin(item.angle)
				# The id the station's builder gives this person (game/geographic_railway_chunk.gd), so
				# the umbrella knows whose hand and head it goes with. Seated people face the bench's way.
				var is_seated: bool = item.get("seated", false)
				if is_seated: facing = (-out_dir if item.get("facing_track", false) else -forward.cross(Vector3.UP))
				out.append({at = at, id = road_hash + (n - 1) * 7919, covered = covered(graph, station, eid, item.s, lateral, runs_cache), angle = atan2(-facing.x, -facing.z), seated = is_seated})
	# People talking in pairs have turned to each other (game/platform_crowd_view.gd).
	var spots := []
	for p: Dictionary in out: spots.append([p.at, p.seated, p.id, CrowdView.figure_of(p.id, p.seated)])
	var pairs := CrowdView.talkers(spots)
	for i: int in pairs: out[i].angle = atan2(-pairs[i].facing.x, -pairs[i].facing.z)
	return out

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
	var width: float = face.platform_width
	if face.get("island", false): return true
	var centre: float = 2.02 + width * .5
	var half: float = minf(5.0, width + 1.0) * .5
	return absf(lateral - centre) < half - .3

## `rain` the rain now at the camera (0..1); every 0.4 s the people near the camera are re-read.
func update(delta: float, rain: float) -> void:
	if wv == null: return
	var t0 := Time.get_ticks_usec()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null: return
	var origin: Vector3 = wv.coordinate_origin
	var eye := camera.global_position + origin
	_wait -= delta
	if _wait <= 0.0:
		_wait = .4
		_people = []
		_near_stations = []
		_walker_cache.clear()
		if rain > .01 or not _open.is_empty():
			for st in (wv.world.stations if wv.get("world") != null else []):
				if Vector2(st.origin.x - eye.x, st.origin.z - eye.z).length() > 500.0: continue
				_near_stations.append(st)
				# The rain over the station, once a round (a look-up for every person every frame
				# cost milliseconds: review, 9 Dec 2026).
				var st_rain := _place_rain(st.origin - origin, rain)
				for p: Dictionary in _crowd_ready(st):
					if Vector2(p.at.x - eye.x, p.at.z - eye.z).length() < REACH:
						p.rain = st_rain
						_people.append(p)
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
	if _static_wait <= 0.0:
		_static_wait = .2
		var su := 0; var st_n := 0
		var seen := _walker_ids
		for p: Dictionary in _people:
			var res := _hold(p.id, p.at - origin, p.angle, float(p.get("rain", rain)), p.covered, _static_dt, p.seated, su, st_n, CrowdView.figure_of(p.id, p.seated), p.id)
			su = res.x; st_n = res.y
			seen[p.id] = true
		for id in _open.keys():
			if not seen.has(id):
				_open.erase(id)
				_let_go(id)
		_walker_ids = {}
		_static_nu = su; _static_nt = st_n; _static_dt = 0.0
		_pushed_round = true
	var nu := _static_nu; var nt := _static_nt
	for w: Array in walkers:
		var xf: Transform3D = w[0]
		var id: int = int(w[1]) * 31 + 7
		var abs_at := xf.origin + origin
		# (Worked out once a round per walker: a station's faces for every walker every frame was
		# thousands of look-ups.)
		var cov: bool
		if _walker_cache.has(id): cov = _walker_cache[id]
		else:
			cov = _walker_covered(abs_at)
			_walker_cache[id] = cov
		var res := _hold(id, xf.origin, atan2(xf.basis.z.x, xf.basis.z.z), rain, cov, delta, false, nu, nt, Figures.STYLE[posmod(int(w[1]), Figures.STYLE.size())], int(w[1]))
		nu = res.x; nt = res.y
		_walker_ids[id] = true
	if _since.size() > 4000: _since.clear()
	# One buffer upload a frame for each (a set_instance_* call per person went through the
	# renderer's command queue one by one: milliseconds with a big station's crowd).
	# Only when something changed: the waiting crowd's round, or people walking (each push
	# waits on the renderer).
	if _pushed_round or not walkers.is_empty() or nu != umbrella_mm.visible_instance_count or nt != towel_mm.visible_instance_count:
		_pushed_round = false
		if nu > 0: umbrella_mm.buffer = _ubuf
		if nt > 0: towel_mm.buffer = _tbuf
		if umbrella_mm.visible_instance_count != nu: umbrella_mm.visible_instance_count = nu
		if towel_mm.visible_instance_count != nt: towel_mm.visible_instance_count = nt
		for n in get_children():
			var show: bool = (n as MultiMeshInstance3D).multimesh.visible_instance_count > 0
			if n.visible != show: n.visible = show
	timing = maxf(timing, (Time.get_ticks_usec() - t0) * .001)

func _place_rain(at: Vector3, rain: float) -> float:
	if hurry: return rain
	var g := WeatherGround.at(Vector2(at.x, at.z))
	return maxf(g.a, rain * .0) if g != Color(0, 0, 0, 0) else rain

var _walker_cache := {}
var _walker_ids := {}
var _ubuf := PackedFloat32Array()
var _pushed_round := false
var _tbuf := PackedFloat32Array()       # walkers seen since the last round of the waiting crowd
var _static_wait := 0.0
var _static_dt := 0.0
var _static_nu := 0
var _static_nt := 0
var _mutex := Mutex.new()
var _working := {}          # station code -> its worker task
var _since := {}            # id -> when the rain over them passed their mark (real seconds)
var _near_stations: Array = []
## A walking passenger's place: under a roof if a station's shed is over it.
func _walker_covered(abs_at: Vector3) -> bool:
	var graph = wv.world.graph
	for st in _near_stations:
		if Vector2(st.origin.x - abs_at.x, st.origin.z - abs_at.z).length() > 600.0: continue
		for eid in st.platform_tracks:
			var face: Dictionary = Bands.face(st, eid)
			if face.is_empty() or float(face.get("platform_width", 0.0)) <= 0.0: continue
			var s: float = Bands.closest_s(graph, eid, abs_at)
			var p: Vector3 = graph.position(eid, s)
			var out_dir: Vector3 = graph.tangent(eid, s, 1).cross(Vector3.UP) * float(face.platform_side)
			var lateral := (abs_at - p).dot(out_dir)
			if lateral < 1.9 or lateral > 2.1 + float(face.platform_width) * (1.0 if not face.island else 1.0): continue
			return covered(graph, st, eid, s, lateral)
	return false

## One instance into a MultiMesh buffer (TRANSFORM_3D with colours: 12 + 4 floats).
## (Written in place in the member arrays: a packed array handed to a function may be a copy.)
func _put(umbrella: bool, i: int, xf: Transform3D, c: Color) -> void:
	var o := i * 16
	var b := xf.basis
	var v := [b.x.x, b.y.x, b.z.x, xf.origin.x, b.x.y, b.y.y, b.z.y, xf.origin.y, b.x.z, b.y.z, b.z.z, xf.origin.z, c.r, c.g, c.b, c.a]
	if umbrella:
		for k in 16: _ubuf[o + k] = v[k]
	else:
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
	var pick := float(h % 1000) / 1000.0
	# Who goes for what: most an umbrella, some a towel or a bag, a few just get wet.
	var carries := 0 if pick < .74 else (1 if pick < .90 else 2)
	# Each at their own moment: from a light shower's first minute to its half-minute later.
	var keen := float((h / 1000) % 97) / 97.0
	var raining := not is_covered and rain_here > RAIN_UP + keen * .12 and carries < 2
	# Not all at once: each notices the rain, finds the umbrella in the bag and opens it in their own
	# time, from a couple of seconds to half a minute after the rain over them passes their mark.
	var now := Time.get_ticks_msec() * .001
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
		_grips[grip_key] = Figures.hold_point(Figures.kind(Figures.PEOPLE[figure], seated and figure < Figures.RIDERS), Figures.seed_of(person))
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
		return Vector2i(nu + 1, nt)
	_let_go(id)
	if carries == 1 and nt < MAX_TOWELS:
		var head: Vector3 = at + Vector3.UP * (float(grip.head) + .02 + (1.0 - open) * -.4)
		var cloth: Color = [Color(.75, .72, .62), Color(.55, .12, .10), Color(.20, .30, .55), Color(.85, .85, .80)][h % 4]
		_put(false, nt, Transform3D(basis * Basis.from_scale(Vector3.ONE * maxf(open, .2)), head), cloth)
		return Vector2i(nu, nt + 1)
	return Vector2i(nu, nt)
