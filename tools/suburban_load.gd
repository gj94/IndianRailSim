extends SceneTree
## What more trains cost the railway step (docs/chennai/engine.md, "Cost"): a state of the recorded
## day goes on on the same railway with made-up suburban lines added far away (60 km, a station every
## 1.9 km, automatic signals 450 m apart, terminal platforms at both ends), and EMUs that call everywhere
## and turn round at the ends (sim/turnround.gd).
##   set TRAIN_GAME_NATIVE_CORE=1
##   <godot> --headless --path . --script res://tools/suburban_load.gd -- --state=<file.bin> --work=<folder>
##     [--trains=40] [--lines=1] [--place=far|near] [--settle=120] [--seconds=300] [--profile [--slowest]] [--alone] [--sync] [--print] [--interval=2] [--spread=30]
##     [--places=430000,-250000]
## --slowest: what the slowest hundredth of the steps spends its time on. --alone: the suburban trains without the day's. --print: also a digest of the end, to show that a run repeats.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Turnround := preload("res://sim/turnround.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Clock := preload("res://sim/world_clock.gd")
const SPACING := 1900.0
const LENGTH := 60800.0
const HZ := 30

func _initialize() -> void: call_deferred("run")
func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback
func given(name: String) -> bool: return ("--" + name) in OS.get_cmdline_user_args()

static func codes(k: int) -> Array:
	var result := []
	for i in int(LENGTH / SPACING): result.append("Z%s%02d" % [char(65 + k), i])
	return result

static func line(k: int, east: float, south: float, block: float = 450.0) -> Dictionary:
	var alignment := []; var chainage := []
	for i in int(LENGTH / 25.0) + 1:
		chainage.append(i * 25.0); alignment.append([east + 40.0 * k, 5.0, south - i * 25.0])
	var stations := []; var operations := []; var sections := []
	var names := codes(k)
	for i in names.size():
		var s := 950.0 + i * SPACING
		# Every tenth station has points and four roads, as the ends have.
		var large: bool = i == 0 or i == names.size() - 1 or i % 10 == 0
		stations.append({code = names[i], name = "Load " + names[i], s = s, km = s / 1000.0, state = "TN", local_name = names[i], halt = not large, major = false}); stations[-1]["class"] = "halt"
		var roads := [{offset = -5.3, road = 1, lane = "D", service = "main", platform_side = -1, platform_width = 3.43}, {offset = 0, road = 2, lane = "U", service = "main", platform_side = 1, platform_width = 3.43}]
		if large: roads.append_array([{offset = -10.6, road = 3, lane = "D", service = "loop", platform_side = -1, platform_width = 3.43}, {offset = 5.3, road = 4, lane = "U", service = "loop", platform_side = 1, platform_width = 3.43}])
		var op := {code = names[i], through = not large, roads = roads, passenger_open = true, register_name = "Load " + names[i]}
		if not large: op.merge({half_m = 160, starters = true})
		operations.append(op)
		if i > 0:
			var before: bool = i == 1 or (i - 1) % 10 == 0
			sections.append({a = names[i - 1], b = names[i], start = s - SPACING + (500 if before else 160), end = s - (500 if large else 160), tracks = 2, parallel_offset = 0, down_offset = -5.3, up_offset = 0, block_m = block})
	var buffer := {kind = "buffer", buffer_m = 40}
	var result := {id = "load%d" % k, name = "Load %d" % k, slot = 40 + k, requires = [], spans = [], bridges = [], signs = {}, source = "made up",
		length_m = LENGTH, alignment = alignment, chainage = chainage, stations = stations, sections = sections, operations = {stations = operations}, parallel = {host = ""}, ends = {start = buffer, end = buffer}}
	result["switch"] = "test"
	return result

static func attach(w: RailWorld, count: int, lines: int) -> int:
	var made := 0
	for i in count:
		var k := i % lines
		var names := codes(k)
		var share := ceili(count / float(lines) / 2.0)
		var along: float = (i / lines / 2 + .5) / share
		var dir := 1 if (i / lines) % 2 == 0 else -1
		var at := clampi(int(along * (names.size() - 1)), 0, names.size() - 2)
		var there: Array = names.map(func(c): return [c, dir])
		var back: Array = names.map(func(c): return [c, -dir])
		if dir == -1: there.reverse()
		else: back.reverse()
		var out := Services.service(w, "ZT%03d" % i, "emu", there.slice(at), Clock.format_time(w.clock_seconds() + 30.0 + 7.0 * (i % 9)), 38.0, false, Clock.day(w.clock_seconds() + 90.0))
		if out == null: printerr("no way for train ", i); continue
		out.dispatch_priority = 40
		made += 1
		var leaves: float = out.timetable.planned_arrival(out.timetable.stops.size() - 1) + 420.0
		var next := Services.service(w, "ZR%03d" % i, "emu", back, Clock.format_time(leaves), 38.0, true, Clock.day(leaves))
		next.dispatch_priority = 40
		var no := Turnround.link(w, out, next)
		if no != "": printerr(no)
	return made

func run() -> void:
	var count := int(option("trains", "40")); var lines := int(option("lines", "1"))
	var place := option("places", "430000,-250000").split_floats(",")
	var files: Array[String] = []
	for k in lines:
		var path := option("work").path_join("load%d_%d_%d.json" % [k, int(place[0]), int(place[1])])
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(line(k, place[0], place[1]))); file.close()
		files.append(path)
	Kerala.test_lines = files
	Kerala.todays_railway(false)
	var began := Time.get_ticks_msec()
	var fresh: RailWorld = preload("res://sim/service_pack.gd").blank("kerala_coast", true)
	print("railway laid in %d ms, %d edges, %d signals" % [Time.get_ticks_msec() - began, fresh.graph.edges.size(), fresh.signals.size()])
	var data: Dictionary = preload("res://persistence/prepared_state.gd").read(option("state")).data.duplicate(true)
	# The day's state on the longer railway: what is new stands as laid.
	data.layout_signature = Snapshot.signature(fresh)
	for id in fresh.signals:
		if not data.world.signals.has(id): data.world.signals[id] = fresh.signals[id].duplicate(true)
	for id in fresh.graph.switches:
		if not data.switches.has(id): data.switches[id] = fresh.graph.switches[id].reversed
	var restored := Snapshot.restore(data)
	if not restored.ok: printerr(restored.reason); quit(1); return
	var w: RailWorld = restored.world
	if given("alone"):
		for id in w.trains.keys():
			for sid in w.signals:
				if w.signals[sid].owner == id: w.signals[sid] = fresh.signals[sid].duplicate(true)
		w.trains.clear(); w.dispatch_holds.clear(); w.depot_reservations.clear(); w.dispatcher().future_clearances.plans.clear(); w.dispatcher().states.clear()
		w.native_invalidate()
	var day := w.active_trains().size()
	var made := attach(w, count, lines) if count > 0 else 0
	w.simulation_workers = 0
	# Ideas to compare: the dispatcher's round less often, or spread over more steps.
	if option("interval") != "": w.dispatcher().interval = float(option("interval"))
	if option("spread") != "": w.dispatcher().spread = int(option("spread"))
	if given("sync") or given("print"): w.dispatcher().predictive.asynchronous = false
	preload("res://game/simulation_warmup.gd").warm(w)
	for i in int(float(option("settle", "120")) * HZ): w.step(1.0 / HZ)
	w.profile_enabled = given("profile")
	var before: Dictionary = w.profile_usec.duplicate()
	var samples := []; var moving := 0; var active := 0; var checks := 0
	var steps := int(float(option("seconds", "300")) * HZ)
	var total := 0.0
	var slow := given("slowest"); var shares := []; var last: Dictionary = w.profile_usec.duplicate()
	for i in steps:
		var t := Time.get_ticks_usec()
		w.step(1.0 / HZ)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		samples.append(ms); total += ms
		if slow:
			var part := {}
			for k in w.profile_usec: part[k] = (int(w.profile_usec[k]) - int(last.get(k, 0))) / 1000.0
			last = w.profile_usec.duplicate(); shares.append([ms, part, w.time])
		if i % (10 * HZ) == 0:
			checks += 1; active += w.active_trains().size()
			moving += w.trains.values().filter(func(x): return x.id.begins_with("Z") and x.lifecycle == "active" and x.speed > .1).size()
	samples.sort()
	print("LOAD day=%d suburban=%d active=%.0f suburban moving=%.0f | mean %.3f median %.3f p95 %.2f p99 %.2f max %.1f ms, over 33 ms: %d of %d" % [day, made, active / float(checks), moving / float(checks), total / steps, samples[steps / 2], samples[int(steps * .95)], samples[int(steps * .99)], samples[-1], samples.filter(func(x): return x > 33.3).size(), steps])
	if given("profile"):
		var rows := w.profile_usec.keys().map(func(k): return [(int(w.profile_usec[k]) - int(before.get(k, 0))) / 1000.0 / steps, k])
		rows.sort_custom(func(a, b): return a[0] > b[0])
		for row in rows.slice(0, 22): print("  %-30s %.3f ms a step" % [row[1], row[0]])
	if slow:
		shares.sort_custom(func(a, b): return a[0] > b[0])
		shares = shares.slice(0, steps / 100)
		var worst: Dictionary = shares[0][1]; var most := worst.keys(); most.sort_custom(func(a, b): return worst[a] > worst[b])
		print("the slowest step, %.1f ms at %.1f s: " % [shares[0][0], shares[0][2]], ", ".join(most.slice(0, 8).map(func(k): return "%s %.1f" % [k, worst[k]])))
		var sums := {}
		for one in shares:
			for k in one[1]: sums[k] = float(sums.get(k, 0.0)) + float(one[1][k]) / shares.size()
		var names := sums.keys(); names.sort_custom(func(a, b): return sums[a] > sums[b])
		print("the slowest hundredth of the steps, %.1f ms each:" % (shares.reduce(func(sum, one): return sum + one[0], 0.0) / shares.size()))
		for k in names.slice(0, 14): print("  %-30s %.2f ms" % [k, sums[k]])
	var held := {}
	for t: Train in w.trains.values():
		if t.id.begins_with("Z") and t.lifecycle == "active" and t.speed < .1: held[t.id] = t.status
	print("standing: ", held.size(), " ", held.values().slice(0, 6))
	print("unsafe: ", w.events.filter(func(e): return e.kind in ["spad", "safety", "warning"]).map(func(e): return e.text).slice(-3))
	if given("print"): print("PRINT ", var_to_bytes(Snapshot.capture(w)).size(), " bytes ", hash(var_to_bytes(Snapshot.capture(w))))
	quit()
