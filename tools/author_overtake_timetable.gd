extends SceneTree
## Author the Coastal Overtakes day (predictive V2 only) from
## sim/timetables/kerala_overtakes.gd and print the booked plan summary.
## --check compares with the committed pack instead of writing it.
## --coast-services writes the fallback day (no trains on the Kottayam line) to --output.
var PATH := "res://art/timetables/kerala-coast-overtakes-v2.json"
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var check_only: bool = "--check" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):PATH = arg.trim_prefix("--output=")
	if "--units-as-built" in OS.get_cmdline_user_args():load("res://tools/timetables/kerala_overtakes.gd").units_as_built = true
	if "--coast-services" in OS.get_cmdline_user_args():load("res://tools/timetables/kerala_overtakes.gd").via_kottayam = false
	if "--free" not in OS.get_cmdline_user_args() and "--coast-services" not in OS.get_cmdline_user_args():load("res://tools/timetables/kerala_overtakes.gd").pinned = true
	var w = load("res://sim/layouts/kerala_coast.gd").build(true)
	var day: Dictionary = load("res://tools/timetables/kerala_overtakes.gd").pack(w, true)
	if not day.ok:printerr(day.reason);quit(1);return
	if "--log" in OS.get_cmdline_user_args():
		for l in day.log:print("LOG ", l)
	var checked: Dictionary = load("res://sim/service_pack.gd").build(day.data)
	if not checked.ok:printerr(checked.reason);quit(1);return
	var passed := {}; var passers := {}; var places := {}
	for o in day.overtakes:
		passed[o.passed] = passed.get(o.passed, 0) + 1
		passers[o.passer] = passers.get(o.passer, 0) + 1
		places[o.station] = places.get(o.station, 0) + 1
	var waits := {}
	for s in day.data.services:
		var booked := 0.0
		for stop in s.stops:booked += stop.get("booked_wait_minutes", 0.0)
		var c: String = s.journey.category
		waits[c] = waits.get(c, []) + [booked]
	print("services=%d planned_overtakes=%d locations=%d unresolved=%d" % [day.data.services.size(), day.overtakes.size(), places.size(), day.unresolved.size()])
	for u in day.unresolved:print("UNRESOLVED ", u.train, " ", u.conflict)
	if not day.dropped.is_empty():print("DROPPED technical halts without a reachable face: ", day.dropped)
	for c in waits:
		var list: Array = waits[c]; list.sort()
		print("%-10s n=%d booked wait median %.0f max %.0f min" % [c, list.size(), list[list.size() / 2], list[-1]])
	var top := passed.keys(); top.sort_custom(func(a, b):return passed[a] > passed[b])
	print("most passed: ", top.slice(0, 10).map(func(k):return "%s:%d" % [k, passed[k]]))
	top = passers.keys(); top.sort_custom(func(a, b):return passers[a] > passers[b])
	print("most passing: ", top.slice(0, 10).map(func(k):return "%s:%d" % [k, passers[k]]))
	top = places.keys(); top.sort_custom(func(a, b):return places[a] > places[b])
	print("places: ", top.map(func(k):return "%s:%d" % [k, places[k]]))
	if "--log" in OS.get_cmdline_user_args():
		for o in day.overtakes:print("OVT ", o)
	var text := JSON.stringify(checked.data, "\t") + "\n"
	if check_only:
		if JSON.parse_string(FileAccess.get_file_as_string(PATH)) != JSON.parse_string(JSON.stringify(checked.data)):
			printerr("Authored pack differs from definitions: ", PATH);quit(1);return
		print("REPRODUCED ", PATH);quit();return
	FileAccess.open(PATH, FileAccess.WRITE).store_string(text)
	FileAccess.open(PATH.replace("-v2.json", "-plan.json"), FileAccess.WRITE).store_string(JSON.stringify({overtakes=day.overtakes, unresolved=day.unresolved}, "\t") + "\n")
	print("AUTHORED ", PATH, " services=", checked.world.trains.size())
	quit()
