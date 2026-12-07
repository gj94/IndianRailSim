extends SceneTree
## Ride traces over real track (docs/ride-dynamics.md): drives a rake of each stock family
## through Ernakulam Jn's points and along plain main line (60, 100 and 110 km/h, where ICF
## bogies hunt) and the Nilambur branch, headless, with the game's own
## train view and ride model, and records how the sprung body moves a viewpoint against the
## rigid (track-only) pose: lateral, vertical and fore-aft (metres), roll, pitch and yaw
## (radians), at 60 frames a second.
##   <godot> --headless --path . --script res://tools/ride_trace.gd -- --out=<folder>
##       [--only=<scenario>[,..]] [--families=icf,lhb,vb8,memu3] [--parts]
##       [--ride-script=res://<an earlier vehicle_ride.gd copy>]
## (The WAP-7 is the ICF rake's leading locomotive: eye wap7_cab_headout.)
## Writes <folder>/<scenario>__<family>__<eye>.csv (t, s, lat, vert, long, roll, pitch, yaw;
## s = the eye's distance past the scenario's reference switch, or travelled on plain line)
## and prints the cost of the rake's ride update (median and 95th percentile, microseconds).
## tools/ride_trace_svg.py draws old-against-new SVGs from two such folders.
## Read-only on the railway: the tool builds its own world and sets its own points.
const View := preload("res://game/ported_train_view.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Motion := preload("res://game/train_motion.gd")
const Contacts := preload("res://game/track_contacts.gd")

## route: edges in travel order; ref: the switch node the distance is measured from;
## kmh: steady speed, or [from, to, m/s²] for a speed change (controller set to match).
const SCENARIOS := [
	{name="points_straight_90", route=["ERS_P1","ERS_XLD0"], ref="ERS_XW0", kmh=90.0, before=-140.0, after=300.0},
	{name="points_diverging_30", route=["ERS_RSTEM","ERS_RLEAD_D","ERS_ROAD3_R"], ref="ERS_RD", kmh=30.0, before=-120.0, after=200.0},
	{name="crossover_30", route=["ERS_P1","ERS_XOVER_L0","ERS_XLU0"], ref="ERS_XW0", kmh=30.0, before=-120.0, after=200.0},
	{name="plain_60", route=["TZH_KVTA_D1"], ref="", kmh=60.0, before=-100.0, after=700.0},
	{name="plain_100", route=["TZH_KVTA_D1"], ref="", kmh=100.0, before=-100.0, after=700.0},
	{name="plain_110", route=["TZH_KVTA_D1"], ref="", kmh=110.0, before=-100.0, after=700.0},
	{name="branch_nilambur_60", route=["VPZ_P1"], ref="", kmh=60.0, before=60.0, after=760.0},
	{name="brake_60_to_0", route=["TZH_KVTA_D1"], ref="", kmh=[60.0, 0.0, -0.6], before=-60.0, after=900.0, time=true},
	{name="start_0_to_40", route=["TZH_KVTA_D1"], ref="", kmh=[0.0, 40.0, 0.45], before=-60.0, after=900.0, time=true},
]
## Families: the formation, then the eyes: [name, car index or -1 for the leading cab, side].
const FAMILIES := {
	"icf": {choice="icf", profile="express", eyes=[["coach3_headout",3],["wap7_cab_headout",-1]], slack_eyes=[["coach1",1],["coach11",11],["coach22",22]]},
	"lhb": {choice="lhb", profile="express", eyes=[["coach3_headout",3]], slack_eyes=[["coach1",1],["coach11",11],["coach22",22]]},
	"vb8": {choice="vb8", profile="fixed", eyes=[["cab_headout",-1],["coach2_headout",2]], slack_eyes=[["coach1",1],["coach7",7]]},
	"memu3": {choice="memu3", profile="fixed", eyes=[["cab_headout",-1]], slack_eyes=[["car1",1],["car7",7]]},
}

const WARM_UP := 4.0 # s
const LEAD_IN := 2.5 # s
var out := ""
var cost_runs := {}
## Another ride model to drive instead of the game's (an earlier copy, for old-against-new).
var ride_script: Script = null

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var only := PackedStringArray()
	var families := PackedStringArray(["icf","lhb","vb8","memu3"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--only="): only = a.substr(7).split(",", false)
		elif a.begins_with("--families="): families = a.substr(11).split(",", false)
		elif a == "--parts": View.profiling = true
		elif a.begins_with("--ride-script="): ride_script = load(a.substr(14))
	if out.is_empty(): printerr("--out=<folder> needed"); quit(2); return
	DirAccess.make_dir_recursive_absolute(out)
	var w: RailWorld = preload("res://sim/layouts/kerala_coast.gd").build(true)
	var g: TrackGraph = w.graph
	var layout := Contacts.new(g)
	var scene := Node3D.new(); root.add_child(scene)
	for family in families:
		var spec: Dictionary = FAMILIES[family]
		var train := Train.new("trace_" + family, 1)
		Stock.configure(train, spec.choice, spec.profile)
		var first: Dictionary = SCENARIOS[0]
		if not _place(g, train, first.route, 0.0): printerr("cannot place ", family); continue
		var parent := Node3D.new(); scene.add_child(parent)
		var view := View.new(); view.motion = Motion.new(train, g); view.build(train, g, parent, null)
		if ride_script != null: view.ride = ride_script.new(view)
		for scenario: Dictionary in SCENARIOS:
			if not only.is_empty() and not scenario.name in only: continue
			var eyes: Array = spec.slack_eyes if scenario.get("time", false) else spec.eyes
			if eyes.is_empty(): continue
			await _drive(g, layout, train, view, scenario, family, eyes)
		parent.free()
		await process_frame
	if View.profiling: print("RIDE_PARTS_US ", View.part_us)
	for key in cost_runs:
		var list: Array = cost_runs[key]
		list.sort()
		print("RIDE_COST %s frames=%d median_us=%.1f p95_us=%.1f max_us=%.1f" % [key, list.size(), list[list.size() / 2], list[int(list.size() * .95)], list[-1]])
	scene.free()
	quit(0)

## Points set for the route, the train's head at the start of its first edge and its
## length behind (walked back from there). Returns the route's node distances.
func _place(g: TrackGraph, train: Train, route: Array, _unused: float) -> bool:
	var dirs := _route_dirs(g, route)
	if dirs.is_empty(): return false
	for k in range(route.size() - 1):
		var node := _shared(g, route[k], route[k + 1])
		if g.switches.has(node):
			var sw: Dictionary = g.switches[node]
			if route[k] == sw.trunk: sw.reversed = route[k + 1] == sw.reverse
			elif route[k + 1] == sw.trunk: sw.reversed = route[k] == sw.reverse
	var path := [{edge = route[0], dir = dirs[0]}]
	var need: float = train.length + 5.0
	var cur := {edge = route[0], dir = dirs[0]}
	while need > 0.0:
		var seg := _behind(g, cur.edge, cur.dir)
		if seg.is_empty(): return false
		path.append(seg)
		need -= g.edges[seg.edge].length
		cur = seg
	train.path = path
	train.head_s = g.entry_s(route[0], dirs[0])
	return true

## The travel segment behind (edge, dir), as the points lie, whatever way its traffic runs.
func _behind(g: TrackGraph, edge: String, dir: int) -> Dictionary:
	var n := g.entry_node(edge, dir)
	var other := ""
	if g.switches.has(n):
		var sw: Dictionary = g.switches[n]
		if edge == sw.trunk: other = sw.reverse if sw.reversed else sw.normal
		else: other = sw.trunk
	else:
		for e in g.nodes[n].edges:
			if e != edge: other = e; break
	if other.is_empty(): return {}
	return {edge = other, dir = 1 if g.edges[other].b == n else -1}

func _shared(g: TrackGraph, a: String, b: String) -> String:
	for n in [g.edges[a].a, g.edges[a].b]:
		if n == g.edges[b].a or n == g.edges[b].b: return n
	return ""

func _route_dirs(g: TrackGraph, route: Array) -> Array:
	var dirs := []
	# One edge: the way its traffic runs (a down or up line), else a -> b.
	if route.size() == 1: return [-1 if int(g.edges[route[0]].allowed_dir) < 0 else 1]
	for k in route.size():
		if k < route.size() - 1:
			var node := _shared(g, route[k], route[k + 1])
			if node.is_empty(): printerr("edges do not join: ", route[k], " ", route[k + 1]); return []
			dirs.append(1 if g.edges[route[k]].b == node else -1)
		else:
			var node := _shared(g, route[k - 1], route[k])
			dirs.append(1 if g.edges[route[k]].a == node else -1)
	return dirs

func _drive(g: TrackGraph, layout, train: Train, view, scenario: Dictionary, family: String, eyes: Array) -> void:
	if not _place(g, train, scenario.route, 0.0): printerr("cannot place ", scenario.name); return
	var dirs := _route_dirs(g, scenario.route)
	# The reference: the route distance from the head's start to the switch node.
	var ref_at := 0.0
	if not str(scenario.ref).is_empty():
		var found := false
		for k in range(scenario.route.size() - 1):
			ref_at += g.edges[scenario.route[k]].length
			if _shared(g, scenario.route[k], scenario.route[k + 1]) == scenario.ref: found = true; break
		if not found: printerr("reference not on route ", scenario.ref); return
	var ramp: bool = scenario.kmh is Array
	var v: float = (scenario.kmh[0] if ramp else scenario.kmh) / 3.6
	var v_end: float = (scenario.kmh[1] / 3.6) if ramp else v
	var accel: float = scenario.kmh[2] if ramp else 0.0
	train.speed = v; train.controller = 0.0
	train.odometer = 1000.0
	view.motion.reset(); view.ride.ready = false
	if "buffer_hits" in view.ride: view.ride.buffer_hits.clear()
	var odo0 := train.odometer
	var dt := 1.0 / 60.0
	var rows := {}
	for eye in eyes: rows[eye[0]] = PackedStringArray(["t,s,lat,vert,long,roll,pitch,yaw"])
	var t := 0.0
	var frames := 0
	var costs := []
	var hits := 0
	var hold := 0.0
	while frames < 60 * 240:
		frames += 1
		# A speed change begins after LEAD_IN s at the first speed (a ride reset puts the
		# slack straight into the train's steady state while its reading settles).
		if ramp and t >= LEAD_IN:
			var dv := accel * dt
			if (accel < 0.0 and v <= v_end) or (accel > 0.0 and v >= v_end):
				train.controller = 0.0; hold += dt
				if hold > 6.0: break
			else:
				v = maxf(v_end, v + dv) if accel < 0.0 else minf(v_end, v + dv)
				train.controller = -0.6 if accel < 0.0 else 1.0
			train.speed = v
		view.motion.begin_tick()
		var moved := train.speed * dt
		if moved > 0.0:
			var result := train.advance(g, moved)
			if result.has("buffer"): printerr("buffer stop in ", scenario.name); break
		view.motion.end_tick(); view.motion.sample(1)
		var started := Time.get_ticks_usec()
		view.ride.update(dt, layout)
		costs.append(float(Time.get_ticks_usec() - started))
		view.update()
		t += dt
		if "buffer_hits" in view.ride:
			hits += view.ride.buffer_hits.size(); view.ride.buffer_hits.clear()
		var travelled: float = train.odometer - odo0
		var past_end := true
		for eye in eyes:
			var car: int = eye[1]
			var info := _eye(view, car)
			var s: float = travelled - info.back - ref_at
			var timed: bool = scenario.get("time", false)
			# The first seconds are the springs finding the track: not recorded.
			if (s < scenario.before or t < WARM_UP) and not timed: past_end = false; continue
			if s <= scenario.after or timed:
				past_end = false
				var o: Transform3D = view.ride.offset(info.index)
				var e: Vector3 = info.local
				var d: Vector3 = o * e - e
				var angles: Vector3 = o.basis.get_euler()
				rows[eye[0]].append("%.4f,%.3f,%.6f,%.6f,%.6f,%.7f,%.7f,%.7f" % [t, s, d.x, d.y, d.z, angles.z, angles.x, angles.y])
		if scenario.get("time", false):
			if ramp and hold > 6.0: break
		elif past_end and travelled > 50.0: break
	for eye in eyes:
		var path := "%s/%s__%s__%s.csv" % [out, scenario.name, family, eye[0]]
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string("\n".join(rows[eye[0]]) + "\n")
		f.close()
	cost_runs["%s/%s" % [family, scenario.name]] = costs
	print("TRACE %s %s frames=%d contacts=%d buffer_hits=%d vehicles=%d" % [scenario.name, family, frames, view.ride.contact_count, hits, view.cars.size()])
	await process_frame

## The eye's local position in its vehicle (constant: the camera rides the body), the
## vehicle and the eye's distance behind the head.
func _eye(view, car: int) -> Dictionary:
	var index: int = car
	var transform: Transform3D
	if car < 0:
		view.passenger_head_out = false
		index = view.cars.size() - 1 if view.train.cab_end == 2 else 0
		transform = view.head_out_transform(-1)
	else:
		index = mini(car, view.cars.size() - 1)
		view.passenger_coach = index
		view.passenger_head_out = true
		transform = view.head_out_transform(-1)
		view.passenger_head_out = false
	var local: Vector3 = view.cars[index].global_transform.affine_inverse() * transform.origin
	var back: float = view._center(index) + local.z * view._direction(index)
	return {index = index, local = local, back = back}
