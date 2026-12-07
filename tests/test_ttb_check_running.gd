extends RefCounted
## The timetable builder's minimum running times (docs/tt-builder-check.md):
## checker.gd minimum_run() from the sim's own physics, against the sim itself.
const Checker := preload("res://tools/tt_builder/check/checker.gd")
const Network := preload("res://tools/tt_builder/check/network.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Routing := preload("res://tools/tt_builder/check/routing.gd")
const Export := preload("res://tools/tt_builder/core/export_game.gd")
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")
const Builder := preload("res://tools/tt_builder/core/catalogue_build.gd")
const Pack := preload("res://sim/service_pack.gd")
const Trial := preload("res://sim/service_trial.gd")

## Legs measured on the native core with tools/tt_builder/check/measure_runs.gd
## (a lone train booked flat out, at the stock's own top speed, 7 Dec 2026):
## [stock, stations, the roads the sim's dispatcher gave it, stop at start, stop at
## end, seconds from moving to the end].
const MEASURED := [
	["memu3", ["KTYM", "KFQ"], ["KTYM_P2", "KFQ_P2"], true, true, 218.0],
	["demu", ["KZC", "CQA"], ["KZC_P1", "CQA_P1"], true, true, 424.3],
	["tejas", ["TVC", "NYY"], ["TVC_P1", "NYY_P1"], true, true, 818.8],
	["lhb", ["CLT", "TIR"], ["CLT_P4", "TIR_P1"], true, false, 1351.9],
	["lhb_wdp4", ["SRR", "OTP"], ["SRR_P1", "OTP_P1"], true, false, 531.1],
	["vb16", ["TVC", "TVCN"], ["TVC_P5", "TVCN_P2"], true, false, 372.5],
]

func test_minimum_run_is_whole():
	var r := Checker.minimum_run("memu3", ["ERS", "KUMM", "AROR"], true, true)
	if not r.ok:return r.error
	if r.by_section.size() != 2:return "Sections: %s" % r.by_section
	var total := 0.0
	for s: Dictionary in r.by_section:
		if s.seconds <= 0.0 or s.length_m <= 0.0:return "Empty section %s" % s
		total += s.seconds
	if absf(total - r.seconds) > .01:return "Sections add to %.1f s, not %.1f s" % [total, r.seconds]
	if absf(r.seconds - r.run_seconds - r.start_seconds) > .01:return "Start and run do not add up"
	if absf(r.start_seconds - Running.horn_seconds() - Running.ramp_seconds()) > .01:return "Start %.2f s" % r.start_seconds
	if r.roads.size() != 3 or str(r.roads[0]).get_slice("_P", 0) != "ERS":return "Roads %s" % r.roads
	return true

func test_flying_start_and_through_end_are_faster():
	var stopping := Checker.minimum_run("icf", ["ERS", "AROR"], true, true)
	var flying := Checker.minimum_run("icf", ["ERS", "AROR"], false, false)
	if not stopping.ok or not flying.ok:return "%s %s" % [stopping.error, flying.error]
	if flying.seconds >= stopping.seconds - 30.0:return "Passing both ends (%.0f s) is not clearly faster than stopping (%.0f s)" % [flying.seconds, stopping.seconds]
	if flying.start_seconds != 0.0:return "A pass has no start"
	return true

func test_the_class_speed_cap_holds():
	# A Vande Bharat is booked at 130 km/h, an LHB express at 110 (export_game.gd).
	var vb := Checker.minimum_run("vb16", ["ERS", "TCR"], true, true)
	var lhb := Checker.minimum_run("lhb", ["ERS", "TCR"], true, true)
	var fast := Checker.minimum_run("lhb", ["ERS", "TCR"], true, true, {speed_kmh = 130})
	if not vb.ok or not lhb.ok or not fast.ok:return "Not routed"
	if absf(vb.speed_cap_kmh - 130.0) > .01 or absf(lhb.speed_cap_kmh - 110.0) > .01:return "Caps %.0f / %.0f" % [vb.speed_cap_kmh, lhb.speed_cap_kmh]
	if lhb.top_kmh > 110.0 or fast.top_kmh <= 110.0:return "Top speeds %.1f / %.1f" % [lhb.top_kmh, fast.top_kmh]
	if fast.seconds >= lhb.seconds:return "130 km/h is not faster than 110"
	return true

func test_unknown_stock_or_station_is_refused():
	if Checker.minimum_run("steam", ["ERS", "AROR"], true, true).ok:return "Unknown stock accepted"
	if Checker.minimum_run("icf", ["ERS", "NOWHERE"], true, true).ok:return "Unknown station accepted"
	if Checker.minimum_run("icf", ["ERS"], true, true).ok:return "One station accepted"
	return true

func test_minimum_runs_agree_with_the_measured_sim():
	var m := Network.model(true)
	for row: Array in MEASURED:
		# On the roads the sim used: what minimum_run() works out for its own.
		var t := Running.train_for(row[0])
		var calls := [{station = row[1][0], road = row[2][0], stop = row[3]}, {station = row[1][1], road = row[2][1], stop = row[4]}]
		var plan := Routing.plan(m, calls, t.length, t.max_speed, t)
		if not plan.ok:return "%s %s: %s" % [row[0], row[1], plan.error]
		var pc := Routing.pieces(m, plan, 0, 1, t.length, row[3], row[4])
		var r := Running.run(t, pc.pieces, pc.end_x, row[3], row[4], pc.marks, pc.road_from, pc.zone_from)
		# The sim's run counts from the moment the train moves.
		var model: float = float(r.seconds) + (Running.ramp_seconds() if row[3] else 0.0)
		if absf(model - float(row[5])) > 6.0:return "%s %s: %.1f s, the sim ran it in %.1f s" % [row[0], row[1], model, row[5]]
		# On the fastest roads it is no slower than the sim was.
		var fastest := Checker.minimum_run(row[0], row[1], row[3], row[4], {speed_kmh = 999})
		if not fastest.ok or fastest.run_seconds > model + .5:return "%s %s: minimum_run %.1f s over %.1f s" % [row[0], row[1], fastest.run_seconds, model]
	return true

## One train alone on the native core's railway, flat out, against minimum_run.
func test_a_lone_train_in_the_sim_runs_its_minimum():
	if not RailWorld.native_core:return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var m := Network.model(true)
	# Booked on the roads the checks route it by (the dispatcher's own choice
	# here), so that the dispatcher does not send it elsewhere first.
	var t0 := Running.train_for("memu3")
	var plan := Routing.plan(m, [{station = "KTYM", stop = true}, {station = "KFQ", stop = true}, {station = "ETM", stop = true}], t0.length, t0.max_speed, t0)
	if not plan.ok:return plan.error
	var calls := [
		{"station": "KTYM", "platform": plan.calls[0].road, "arr": -1, "dep": 21600, "pass": false},
		{"station": "KFQ", "platform": plan.calls[1].road, "arr": 21601, "dep": 21661, "pass": false},
		{"station": "ETM", "platform": plan.calls[2].road, "arr": 21662, "dep": -1, "pass": false}]
	var doc := {"format": "ttb/1", "name": "Lone train", "notes": "", "services": [{"id": "L1", "name": "Lone", "stock": "memu3", "speed_kmh": 999, "calls": calls}]}
	var exported: Dictionary = Export.to_pack(doc, Catalogue.load(), null, false)
	if not exported.ok:return exported.error
	var built: Dictionary = Builder.on_shipped_railway(func(): return Pack.build(exported.pack))
	if not built.ok:return built.reason
	var w: RailWorld = built.world
	w.dispatcher().predictive.configure(true, false)
	var t: Train = w.trains["L1"]
	var trial := Trial.new(w)
	while not trial.done and not t.service_complete:trial.step(1.0)
	var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
	for i in 2:
		var stations := [str(tt.stops[i].block).get_slice("_P", 0), str(tt.stops[i + 1].block).get_slice("_P", 0)]
		var sim: float = tt.actual_arrivals[i + 1] - tt.actual_departures[i]
		var r := Checker.minimum_run("memu3", stations, true, true, {speed_kmh = 999})
		if not r.ok:return r.error
		var model: float = r.run_seconds + Running.ramp_seconds()
		if absf(model - sim) > 5.0:return "%s: the sim ran %.1f s, minimum_run says %.1f s" % [stations, sim, model]
	# The departure itself: the horns after the booked time.
	var horn: float = tt.actual_departures[0] - 21600.0
	if absf(horn - Running.horn_seconds()) > .15:return "Departed %.2f s after the booked time, horns %.2f s" % [horn, Running.horn_seconds()]
	return true
