extends SceneTree
## Kayamkulam on its mapped track (docs/kayamkulam-junction.md): a train in from
## Kottayam, one out to Kottayam and coast trains both ways through the station
## at the same time, under the dispatcher; prints when each moved inside station
## limits and for how long several moved there together. tests/
## test_kayamkulam_junction.gd runs the same services.
##   <godot> --headless --path . --script res://tools/trial_kayamkulam.gd
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Trial := preload("res://sim/trial_services.gd")
## [id, calls ([code, direction, "", [platform numbers]]), departure]: in from
## Kottayam to platform 4 and on to Kollam; out to Kottayam from platform 3 (the
## rake comes from the south stabling fan); the coast Up train by platform 1 and
## the coast Down train by platform 2.
const SERVICES := [["KIN", [["MVLK", 1], ["KYJ", 1, "", [4]], ["KPY", 1]], "08:07"],
	["KOUT", [["KYJ", -1, "", [3]], ["MVLK", -1]], "08:11"],
	["CUP", [["KPY", -1], ["KYJ", -1, "", [1]], ["HAD", -1]], "08:00"],
	["CDN", [["HAD", 1], ["KYJ", 1, "", [2]], ["KPY", 1]], "08:03"]]
func _initialize() -> void:
	call_deferred("_run")

static func inside(edge: String) -> bool:
	return edge.begins_with("KYJ_T") or edge.begins_with("KYJ_XOVER") or edge.begins_with("KYJ_P")

## The world with the four services placed, or null (with `problem` printed).
static func world() -> RailWorld:
	Kerala.todays_railway(false)
	var w: RailWorld = Kerala.build(false)
	Kerala.todays_railway(true)
	w.clock_start = 8.0 * 3600.0
	for i in SERVICES.size():
		if Trial.service(w, SERVICES[i][0], "vb8", SERVICES[i][1], SERVICES[i][2], 60.0, i > 0) == null:
			printerr("No service ", SERVICES[i][0]); return null
	return w

## Runs `w` under its dispatcher. {moving: {id: [seconds it was moving on a track
## of the station]}, edges: {id: {edge: true}}, together: {"A+B+C": seconds all
## of them were moving there at once}, events}.
static func run(w: RailWorld, seconds: float) -> Dictionary:
	w.dispatcher().enabled = true
	var moving := {}; var edges := {}; var together := {}
	var elapsed := 0.0
	while elapsed < seconds:
		w.step(.5); elapsed += .5
		var now := []
		for t: Train in w.trains.values():
			if t.path.is_empty() or t.lifecycle != "active": continue
			var here := false
			for part: Dictionary in t.path:
				if inside(str(part.edge)):
					here = true
					if not edges.has(t.id): edges[t.id] = {}
					edges[t.id][str(part.edge)] = true
			if not here or absf(t.speed) < 1.0: continue
			if not moving.has(t.id): moving[t.id] = []
			moving[t.id].append(elapsed); now.append(t.id)
		now.sort()
		if now.size() > 1:
			var key := "+".join(now)
			together[key] = float(together.get(key, 0.0)) + .5
	return {moving = moving, edges = edges, together = together, events = w.events.map(func(e): return "%s %s %s" % [e.kind, e.train, e.text])}

func _run() -> void:
	var w := world()
	if w == null:
		quit(1); return
	for t: Train in w.trains.values(): print(t.id, " ", t.timetable.stops.map(func(s): return s.block))
	var r := run(w, 1800.0)
	for id: String in r.moving:
		var used: Array = r.edges[id].keys(); used.sort()
		print("%s moving in the station %.0f..%.0f s (%.0f s): %s" % [id, r.moving[id][0], r.moving[id][-1], r.moving[id].size() * .5, " ".join(used)])
	for key: String in r.together: print("together %s: %.0f s" % [key, r.together[key]])
	print("events: ", r.events)
	quit(0)
