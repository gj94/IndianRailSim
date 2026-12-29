extends SceneTree
## Drives custom services (docs/custom-service.md) from their start to the yard, all trains under
## AI, and says how each went. Minutes for each case; not part of the tests.
##   godot --headless --path . --script res://tools/check_custom_service.gd [-- --case=halt] [--day=round_the_clock]
## Exit 0 when every case ended with its train at its last stop.
const Check := preload("res://game/custom/check.gd")
const Roads := preload("res://game/custom/road_model.gd")
const StartRoads := preload("res://game/custom/start_roads.gd")
const Start := preload("res://game/custom/start.gd")
const Services := preload("res://game/custom/services.gd")
const Days := preload("res://persistence/operating_days.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Clock := preload("res://sim/world_clock.gd")
## name, consist, type, priority, [[station, minute of the day or -1, stand], ...], and "save": saved and loaded half way.
const CASES := [
	["halt", "memu3", "local", 0, [["QLN", 600, 0], ["PVU", -1, 1], ["VELI", -1, 1], ["TVC", -1, 0]], "save"],
	["reversal", "vb8o", "vb", 0, [["GUV", 610, 0], ["TCR", -1, 5], ["SRR", -1, 0]], ""],
	["midnight", "lhb_wdp4d", "superfast", 0, [["ERS", 1425, 0], ["ALLP", -1, 2], ["KYJ", -1, 0]], "save"],
	["long", "lhb_wag9", "superfast", 0, [["ERS", 620, 0], ["ALLP", -1, 2], ["KYJ", -1, 2], ["QLN", -1, 3], ["TVC", -1, 0]], ""],
	["runround", "icf", "mail", 60, [["TCR", 1260, 0], ["PGT", -1, 5], ["POY", -1, 0]], ""],
]
var failed := 0

func _initialize() -> void: go.call_deferred()

func option(name: String, standard: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name): return arg.get_slice("=", 1)
	return standard

func go() -> void:
	Services.file = "user://check_custom_services.json"
	var wanted := option("case", "")
	for case: Array in CASES:
		if wanted.is_empty() or case[0] in wanted.split(","): drive(case)
	print("CUSTOM %s" % ("all well" if failed == 0 else "%d cases failed" % failed))
	quit(1 if failed > 0 else 0)

func drive(case: Array) -> void:
	var day := Days.definition(option("day", "round_the_clock"))
	var plan := {id = "MY001", name = "Check " + case[0], rake = case[1], type = case[2], priority = case[3], road = "",
		stops = case[4].map(func(s): return {code = s[0], arr = s[1], stand = s[2]})}
	var held := StartRoads.of_day(day)
	var result := Check.look(Roads.model(), plan, held)
	# The next free time, as the player would take it.
	for i in 3:
		if result.ok or result.start.offers.is_empty() or not result.start.offers[0].set.has("dep"): break
		plan.stops[0].arr = int(result.start.offers[0].set.dep); result = Check.look(Roads.model(), plan, held)
	print("CUSTOM %s: %s" % [case[0], ", ".join(result.stops.map(func(s): return "%s %s %s/%s%s" % [s.code, Check.platform(Roads.model(), s.road), Check.hhmm(s.arr), Check.hhmm(s.dep), " turns" if s.reverse else ""]))])
	if not result.ok: failed += 1; print("  NOT STARTED: ", Start.fault(result)); return
	var began := Time.get_ticks_msec()
	var made := Start.prepare({plan = plan}, day.id)
	if not made.ok: failed += 1; print("  NOT STARTED: ", made.reason); return
	print("  loaded in %.1f s at %s" % [(Time.get_ticks_msec() - began) / 1000.0, made.world.clock_text()])
	var w: RailWorld = made.world
	w.dispatcher().enabled = true; w.dispatcher().predictive.execution(false, 4)
	var said := ""; var from := w.clock_seconds(); began = Time.get_ticks_msec()
	var end := float(result.stops[-1].arr) * 60.0
	var half := (from + end) * .5 if case[5] == "save" else INF
	while w.clock_seconds() < end + 5400.0:
		w.step(.2)
		if w.clock_seconds() > half:
			half = INF
			var data := Snapshot.capture(w, {})
			var again := Snapshot.restore(bytes_to_var(var_to_bytes(data)))
			var same: bool = again.ok and var_to_bytes(Snapshot.capture(again.world, {})) == var_to_bytes(data)
			print("  %s saved and loaded: %s" % [w.clock_text(), "the same railway" if same else "NOT THE SAME " + str(again.reason)])
			if not same: failed += 1; return
			w = again.world; w.dispatcher().predictive.execution(false, 4)
		if not w.trains.has(plan.id): break
		var t: Train = w.trains[plan.id]
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		var now := "stop %d, %s, %s" % [tt.index, "stands" if tt.at_stop else "runs", t.depot.get("phase", "in service")]
		if now != said: said = now; print("  %s %s · %s" % [w.clock_text(), now, t.status])
		if t.depot.get("phase", "") == "stabled": break
	var t: Train = w.trains.get(plan.id)
	var tt = null if t == null else (t.completed_timetable if t.completed_timetable != null else t.timetable)
	var there: bool = tt != null and tt.complete()
	if not there: failed += 1
	print("  %s: %s, x%.0f real time, %d events%s" % [case[0], "arrived %s" % ", ".join(range(1, tt.stops.size()).map(func(i): return "%s %+.1f min" % [result.stops[i].code, (tt.actual_arrivals[i] - tt.planned_arrival(i)) / 60.0])) if there else "NOT AT ITS LAST STOP",
		(w.clock_seconds() - from) / maxf(.001, (Time.get_ticks_msec() - began) / 1000.0), w.events.size(), "" if w.events.is_empty() else " " + str(w.events[-1])])
