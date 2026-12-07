extends SceneTree
## Validation of the checks' minimum running times (running.gd) against the
## sim itself: each case is one train run alone on the native core with the
## game's dispatcher, booked impossibly early so that nothing but its own
## physics and the signals hold it (as tools/lib/timetable_physics.gd probes do).
## Every leg between timed calls is then compared with the minimum the checks
## work out for the same train on the roads the sim actually used.
##
## <godot> --headless --path . --script res://tools/tt_builder/check/measure_runs.gd -- [--out=res://.local/ttbcheck/measure.json] [--cases=0,3,5]
## (TRAIN_GAME_NATIVE_CORE=1). About a minute a case.
const Network := preload("res://tools/tt_builder/check/network.gd")
const Routing := preload("res://tools/tt_builder/check/routing.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Export := preload("res://tools/tt_builder/core/export_game.gd")
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")
const Builder := preload("res://tools/tt_builder/core/catalogue_build.gd")
const Runner := preload("res://tools/tt_builder/check/sim_runner.gd")
const Pack := preload("res://sim/service_pack.gd")
const Trial := preload("res://sim/service_trial.gd")

## [stock, departure clock, calls]: a call "CODE*" stops, "CODE" is timed passing.
const CASES := [
	["icf", "05:30", ["ERS*", "KUMM*", "AROR*", "EZP*", "TUVR*", "VAY*", "SRTL*", "TRVZ*", "MAKM*", "KAVR*", "TMPY*", "ALLP*"]],
	["memu3", "06:10", ["KTYM*", "KFQ*", "ETM*", "KRPP*", "KDTY*", "VARD*", "PVRD*", "KPTM*", "MNTT*", "KFE*", "TRTR*", "ERS*"]],
	["vb16", "07:00", ["TVC*", "TVCN", "QLN*", "KYJ*", "HAD", "ALLP*", "SRTL", "ERS*"]],
	["lhb", "08:15", ["CLT*", "TIR", "SRR*", "TCR*", "AWY", "ERN*", "ERS*"]],
	["demu", "09:20", ["SRR*", "VDKS*", "VPZ*", "KZC*", "CQA*", "AAM*", "PKQ*", "MLTR*", "TUV*", "TDPM*", "VNB*", "NIL*"]],
	["lhb_wdp4", "10:30", ["SRR*", "OTP", "PGT*", "KJKD", "PTJ", "CBE*"]],
	["ab2", "11:00", ["ERS*", "ALLP*", "KYJ*", "QLN*", "TVC*"]],
	["tejas", "12:40", ["TVC*", "NYY*", "NCJ*"]],
	["memu3", "13:50", ["TCR*", "AMLR*", "GUV*"]],
	["icf_wdm3a", "14:30", ["NCJ*", "NJT*", "VRLR", "ERL*", "PYD*", "KZT*", "KZTW*", "PASA*", "DAVM*", "AMVA*", "NYY*", "BRAM*", "NEM*", "TVC*"]],
	["garibrath", "15:45", ["ERS*", "KTYM*", "CGY*", "TRVL*", "CNGR*", "KYJ*", "QLN*"]],
	["vb8", "22:30", ["ERS*", "TCR*", "PGT*", "CBE*"]],
]

func _initialize() -> void:call_deferred("run")

func run() -> void:
	var out_path := "res://.local/ttbcheck/measure.json"
	var only := []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out_path = arg.trim_prefix("--out=")
		if arg.begins_with("--cases="):only = Array(arg.trim_prefix("--cases=").split(",")).map(func(x): return int(x))
	var m := Network.model(true)
	var world := Builder.shipped_world()
	var results := []
	for i in CASES.size():
		if not only.is_empty() and i not in only:continue
		var began := Time.get_ticks_msec()
		var result := measure(m, i, world)
		result.wall_seconds = (Time.get_ticks_msec() - began) * .001
		results.append(result)
		print_case(result)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path.get_base_dir()))
	FileAccess.open(out_path, FileAccess.WRITE).store_string(JSON.stringify(results, "\t"))
	var all := []
	for r: Dictionary in results:
		for leg: Dictionary in r.get("legs", []):all.append(leg)
	summarize(all)
	quit(0)

## One case: a document with the one service booked flat out.
func measure(m: Dictionary, i: int, world: RailWorld) -> Dictionary:
	var case: Array = CASES[i]
	var stock: String = case[0]
	var dep0: float = preload("res://sim/world_clock.gd").parse_time(case[1])
	var calls := []
	var clock := dep0
	for k in case[2].size():
		var code: String = case[2][k]
		var stop := code.ends_with("*")
		code = code.trim_suffix("*")
		var call := {"station": code, "platform": "", "arr": -1, "dep": -1, "pass": not stop}
		if k == 0:call.dep = dep0
		else:
			call.arr = clock + 1.0
			if k < case[2].size() - 1:call.dep = call.arr + (60.0 if stop else 0.0)
			clock = call.dep if k < case[2].size() - 1 else call.arr
		calls.append(call)
	# At the stock's own top speed (the export caps it at it).
	var doc := {"format": "ttb/1", "name": "measure", "notes": "", "services": [{"id": "M%02d" % i, "name": "Measure %d" % i, "stock": stock, "speed_kmh": 999, "calls": calls}]}
	var exported: Dictionary = Export.to_pack(doc, Catalogue.load(), world, false)
	if not exported.ok:return {index = i, stock = stock, error = exported.error + " " + str(exported.findings.filter(func(f): return f.severity == "error"))}
	var built: Dictionary = Builder.on_shipped_railway(func(): return Pack.build(exported.pack))
	if not built.ok:return {index = i, stock = stock, error = built.reason}
	var w: RailWorld = built.world
	w.dispatcher().predictive.configure(true, false)
	var t: Train = w.trains.values()[0]
	var trial := Trial.new(w)
	trial.deadline = w.clock_start + 2 * 86400.0
	# Timed passes: when the head crosses the middle of a road of a passed station.
	var pass_codes := {}
	for k in calls.size():
		if calls[k]["pass"]:pass_codes[calls[k].station] = k
	var passed := {}
	var seen_roads := []
	while not trial.done:
		trial.step(1.0)
		if t.lifecycle != "active" or t.path.is_empty():continue
		var head: Dictionary = t.path[0]
		if not m.roads.has(head.edge):continue
		if seen_roads.is_empty() or seen_roads[-1] != head.edge:seen_roads.append(head.edge)
		var code: String = m.roads[head.edge].station
		if not pass_codes.has(code) or passed.has(code):continue
		var ahead: float = (t.head_s - Network.centre(m, head.edge)) * head.dir
		if ahead >= 0.0 and t.speed > .1:
			passed[code] = {clock = w.clock_seconds() - ahead / t.speed, road = head.edge, dir = int(head.dir), kmh = t.speed * 3.6}
	if not trial.ok:return {index = i, stock = stock, error = trial.report}
	var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
	# What the sim did at each call, and the roads it used.
	var stops_of: Array = Array(exported.calls["M%02d" % i]).map(func(x): return int(x)) if exported.get("calls", {}).has("M%02d" % i) else Runner.call_stops(doc.services[0], exported.pack.services[0], m)
	var sim := []
	var forced := []
	for k in calls.size():
		var s := stops_of[k] as int
		if s >= 0:
			sim.append({arr = tt.actual_arrivals[s], dep = tt.actual_departures[s], road = str(tt.stops[s].block)})
			forced.append({station = calls[k].station, road = str(tt.stops[s].block), stop = true})
		else:
			var p: Dictionary = passed.get(calls[k].station, {})
			sim.append({arr = p.get("clock", -1.0), dep = p.get("clock", -1.0), road = p.get("road", ""), kmh = p.get("kmh", 0.0)})
			forced.append({station = calls[k].station, road = str(p.get("road", "")), stop = false})
	# The checks' minimum for the same train on the same roads.
	var train := Running.train_for(stock, 0.0, str(exported.pack.services[0].rake))
	var plan := Routing.plan(m, forced, train.length, train.max_speed, train)
	if not plan.ok:return {index = i, stock = stock, error = "model: " + plan.error}
	var legs := []
	var a := 0
	for b in range(1, calls.size()):
		if not forced[b].stop and b < calls.size() - 1:continue
		var pc := Routing.pieces(m, plan, a, b, train.length, true, true, sim[a].dep)
		var r := Running.run(train, pc.pieces, pc.end_x, true, true, pc.marks, pc.road_from, pc.zone_from)
		for k in range(a, b):
			var model: float = float(r.marks[k + 1 - a]) - float(r.marks[k - a]) + (Running.ramp_seconds() if k == a else 0.0)
			var measured: float = float(sim[k + 1].arr) - float(sim[k].dep)
			var length: float = float(pc.marks[k + 1 - a]) - float(pc.marks[k - a])
			legs.append({stock = stock, from = calls[k].station, to = calls[k + 1].station, from_stop = forced[k].stop, to_stop = forced[k + 1].stop,
				metres = length, sim = measured, model = model, diff = measured - model, ratio = measured / model if model > 0 else 0.0})
		a = b
	var dwell := []
	for k in range(1, calls.size() - 1):
		if forced[k].stop:dwell.append(float(sim[k].dep) - float(sim[k].arr))
	return {index = i, stock = stock, departure_delay = float(sim[0].dep) - dep0, legs = legs, dwells = dwell, roads = forced.map(func(f): return f.road), plan_roads = plan.calls.map(func(c): return c.road)}

func print_case(r: Dictionary) -> void:
	if r.has("error"):
		print("CASE %d %s ERROR %s" % [r.index, r.stock, r.error])
		return
	print("CASE %d %s start+%.1fs wall %.0fs dwells %s" % [r.index, r.stock, r.departure_delay, r.wall_seconds, str(r.dwells.map(func(x): return roundi(x)))])
	for leg: Dictionary in r.legs:
		print("  %-5s%s -> %-5s%s %7.0f m  sim %7.1f  model %7.1f  diff %+6.1f s (%+.1f%%)" % [leg.from, "*" if leg.from_stop else " ", leg.to, "*" if leg.to_stop else " ", leg.metres, leg.sim, leg.model, leg.diff, (leg.ratio - 1.0) * 100.0])

func summarize(legs: Array) -> void:
	if legs.is_empty():return
	var diffs := legs.map(func(l): return float(l.diff))
	var ratios := legs.map(func(l): return float(l.ratio) - 1.0)
	diffs.sort()
	ratios.sort()
	var mean := 0.0
	for d in diffs:mean += d
	mean /= diffs.size()
	print("LEGS %d  diff s: min %.1f median %.1f mean %.1f max %.1f  ratio-1: min %.2f%% median %.2f%% max %.2f%%" % [legs.size(), diffs[0], diffs[diffs.size() / 2], mean, diffs[-1], ratios[0] * 100, ratios[ratios.size() / 2] * 100, ratios[-1] * 100])
