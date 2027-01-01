extends SceneTree
## Three tracks shared by all trains at real density (docs/chennai/engine.md, "Three tracks"): Chengalpattu -
## Tambaram as made-up straight track with the real distances and stopping places, EMUs calling
## everywhere each way and express trains between them.
##   <godot> --headless --path . --script res://tools/three_track_trial.gd -- --work=<folder>
##     [--ways=none,pair,join] [--emus=11] [--express=3] [--hours=2.5] [--say] [--own-line-only]
## --ways: none: two lines and no express trains; pair: two lines for all; join: the third line as well, a single
## line from each large station to the next, joined to them at both ends: the dispatcher sends any train over it.
## --own-line-only: without sim/side_line.gd, the third line only where the way along the own line is shut.
## --emus, --express: trains an hour each way.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Clock := preload("res://sim/world_clock.gd")
const Trial := preload("res://tests/disruption_trial.gd")
## Kilometres from Beach (docs/chennai/suburban.md 1.1); large: points and loops.
const PLACES := [["CGL", 59.84, 6], ["PWU", 55.59, 2], ["SKL", 51.48, 4], ["MMNK", 46.96, 2], ["CTM", 45.85, 2], ["POTI", 43.94, 2],
	["GI", 40.41, 4], ["UPM", 37.50, 2], ["VDR", 34.44, 2], ["PRGL", 32.64, 2], ["TBM", 29.14, 6]]
const FROM := 61.0
const LENGTH := 33000.0
const THIRD := -21.2

func _initialize() -> void: call_deferred("run")
static func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback

static func axis(lateral: float) -> Array:
	var points := []; var along := []
	for i in int(LENGTH / 25.0) + 1:
		along.append(i * 25.0); points.append([430000.0 + lateral, 5.0, -250000.0 - i * 25.0])
	return [points, along]

static func track(n: int, lane: String, offset: float, side: int) -> Dictionary:
	return {offset = offset, road = n, lane = lane, service = "main" if n <= 2 else "loop", platform_side = side, platform_width = 3.43}

static func base(id: String, slot: int, lateral: float) -> Dictionary:
	var a := axis(lateral)
	var l := {id = id, name = id, slot = slot, requires = [], spans = [], bridges = [], signs = {}, source = "made up", length_m = LENGTH, alignment = a[0], chainage = a[1],
		parallel = {host = ""}, ends = {start = {kind = "buffer", buffer_m = 40}, end = {kind = "buffer", buffer_m = 40}}}
	l["switch"] = "test"
	return l

static func stop(code: String, s: float, halt: bool) -> Dictionary:
	var st := {code = code, name = "Trial " + code, s = s, km = s / 1000.0, state = "TN", local_name = code, halt = halt, major = false}
	st["class"] = "halt"
	return st

static func pair() -> Dictionary:
	var l := base("trial_pair", 2, 0.0)
	l.stations = []; l.sections = []; var ops := []
	for i in PLACES.size():
		var p: Array = PLACES[i]; var s: float = (FROM - float(p[1])) * 1000.0
		var roads := [track(1, "D", -5.3, -1), track(2, "U", 0.0, 1), track(3, "D", -10.6, -1), track(4, "U", 5.3, 1), track(5, "D", -15.9, -1), track(6, "U", 10.6, 1)].slice(0, p[2])
		var halt: bool = p[2] == 2
		l.stations.append(stop(p[0] + "Q", s, halt))
		var op := {code = p[0] + "Q", through = halt, roads = roads, passenger_open = true, register_name = "Trial " + p[0]}
		if halt: op.merge({half_m = 160, starters = true})
		ops.append(op)
		if i > 0:
			var q: Array = PLACES[i - 1]; var before: float = (FROM - float(q[1])) * 1000.0
			l.sections.append({a = q[0] + "Q", b = p[0] + "Q", start = before + (160 if q[2] == 2 else 500), end = s - (160 if halt else 500), tracks = 2, parallel_offset = 0, down_offset = -5.3, up_offset = 0, block_m = 500})
	l.operations = {stations = ops}
	return l

## The third line as it is: from each of the large stations to the next, joined to their throats at both
## ends (single lines of their own, `junctions`), so that every train may take it or not.
static func joined() -> Array:
	var result := []
	var large: Array = PLACES.filter(func(p): return p[2] > 2)
	for i in large.size() - 1:
		var from: float = (FROM - float(large[i][1])) * 1000.0 + JOIN
		var to: float = (FROM - float(large[i + 1][1])) * 1000.0 - JOIN
		var l := base("trial_third%d" % i, 3 + i, THIRD)
		l.requires = ["trial_pair"]; l.parallel = {host = "trial_pair"}; l.erase("ends")
		l.length_m = to - from; l.alignment = []; l.chainage = []
		var count := ceili((to - from) / 25.0)
		for k in count + 1:
			var s: float = (to - from) * k / count
			l.chainage.append(s); l.alignment.append([430000.0 + THIRD, 5.0, -250000.0 - from - s])
		l.stations = []; l.operations = {stations = []}
		var a: String = large[i][0] + "Q"; var b: String = large[i + 1][0] + "Q"
		l.sections = [{a = a, b = b, start = 0.0, end = to - from, tracks = 1, parallel_offset = 0, block_m = 500}]
		l.junctions = [{end = "start", station = a, throat = "R", lane = "D", stem = 60.0, other_s = from, other_lateral = THIRD, heading = 1, tag = "T", single = true, lead_kmh = 50.0},
			{end = "end", station = b, throat = "L", lane = "D", stem = 60.0, other_s = to, other_lateral = THIRD, heading = 1, tag = "V", single = true, lead_kmh = 50.0}]
		result.append(l)
	return result
const JOIN := 1000.0

func run() -> void:
	Kerala.todays_railway(true)
	for way in option("ways", "none,pair,join").split(","):
		var files: Array[String] = []
		var lines := [pair()]
		if way.begins_with("join"): lines.append_array(joined())
		for l: Dictionary in lines:
			var path := option("work").path_join("%s_%s.json" % [l.id, way])
			var file := FileAccess.open(path, FileAccess.WRITE); file.store_string(JSON.stringify(l)); file.close()
			files.append(path)
		Kerala.test_lines = files
		once(way)
	quit()

func once(way: String) -> void:
	var w := Kerala.build(true)
	Trial.steady(w)
	w.clock_start = 36000.0
	w.dispatcher().enabled = true
	if "--own-line-only" in OS.get_cmdline_user_args(): w.dispatcher().rules["third_line"] = false
	var names: Array = PLACES.map(func(p): return p[0] + "Q")
	var hours := float(option("hours", "2.5"))
	var groups := {}; var missing := 0
	for dir in [1, -1]:
		var there: Array = names.map(func(c): return [c, dir])
		if dir == -1: there.reverse()
		var count := int(float(option("emus", "11")) * hours)
		for i in count:
			var calls: Array = there.duplicate(true)
			calls[0] = [calls[0][0], dir, "", [[1, 3], [2, 4]][int(dir == -1)][i % 2]]
			calls[0][3] = [calls[0][3]]
			missing += _put(w, groups, "EMU " + ("up" if dir == 1 else "down"), "E%s%02d" % ["U" if dir == 1 else "D", i], "emu", calls, 36300.0 + i * 3600.0 / float(option("emus", "11")), 48.0, 40)
		if way == "none": continue
		for i in int(float(option("express", "3")) * hours):
			var calls := [[there[0][0], dir, "", [5 if dir == 1 else 6]], [there[-1][0], dir]]
			missing += _put(w, groups, "express " + ("up" if dir == 1 else "down"), "X%s%02d" % ["U" if dir == 1 else "D", i], ["lhb", "icf"][i % 2], calls, 36300.0 + 400.0 + (300.0 if dir == -1 else 0.0) + i * 3600.0 / float(option("express", "3")), 85.0, 75)
	var seen := 0; var unsafe := []; var used := {}; var moved := {}
	while w.time < (hours + 3.0) * 3600.0 and w.trains.values().any(func(t): return not t.service_complete):
		w.step(.1)
		for e in w.events:
			if e.seq > seen and e.kind in Trial.UNSAFE: unsafe.append(e.text)
		seen = w._event_seq
		for t: Train in w.active_trains():
			if w.single_line_sections.has(t.path[0].edge): used[t.id] = true
			if not moved.has(t.id) or absf(moved[t.id][0] - t.odometer) > .5: moved[t.id] = [t.odometer, w.clock_seconds()]
			if t.service_complete and t.speed < .01 and w.clock_seconds() - _tt(t).actual_arrivals[-1] > 90.0: t.lifecycle = "stored"
	var left := w.trains.values().filter(func(t): return not t.service_complete)
	print("THREE %-5s %d EMUs and %s express an hour each way: %d not booked, %d never arrived, unsafe %d, %d trains used the third line" % [way, int(option("emus", "11")), option("express", "3") if way != "none" else "no", missing, left.size(), unsafe.size(), used.size()])
	for name in groups:
		var ways := []; var late := []; var held := []
		for t: Train in groups[name]:
			var tt = _tt(t)
			if tt.actual_arrivals[-1] < 0: continue
			ways.append((tt.actual_arrivals[-1] - tt.actual_departures[0]) / 60.0)
			held.append((tt.actual_departures[0] - tt.departure) / 60.0)
		ways.sort(); held.sort()
		if not ways.is_empty(): print("   %-13s %d trains: way %.1f min at best, %.1f middle, %.1f worst; left late %.1f middle, %.1f worst" % [name, ways.size(), ways[0], ways[ways.size() / 2], ways[-1], held[held.size() / 2], held[-1]])
	if not used.is_empty(): print("   on the third line: ", " ".join(used.keys()))
	if not unsafe.is_empty(): print("   ", unsafe.slice(0, 3))
	if not left.is_empty() and "--say" in OS.get_cmdline_user_args(): print(Trial.told(Trial.waiting(w, moved, 0.0)).left(3000))

static func _tt(t: Train): return t.timetable if t.completed_timetable == null else t.completed_timetable

static func _put(w: RailWorld, groups: Dictionary, group: String, id: String, stock: String, calls: Array, at: float, kmh: float, priority: int) -> int:
	var t := Services.service(w, id, stock, calls, Clock.format_time(at), kmh, true)
	if t == null: return 1
	t.dispatch_priority = priority
	for i in range(1, t.timetable.stops.size() - 1): t.timetable.stops[i].dwell_minutes = 0.5
	if not groups.has(group): groups[group] = []
	groups[group].append(t)
	return 0
