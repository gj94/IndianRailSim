extends RefCounted
## What the driver is told of stuck points that chaos put on his way (disruptions/kinds/points_stuck.gd,
## docs/chaos-screens.md): that he waits for them and how far the men are, and that he is taken to another platform
## than booked. The speed over points wound by hand is a limit like any other, and has its row.
const KIND := "chaos_points"
const Roads := preload("res://disruptions/roads.gd")
const COMING := 8000.0 # metres before the station at which its other platform is worth a row

func usable() -> bool: return true

func driver(w: RailWorld, id: String) -> Array:
	var rows := []
	for run in w.disruptions.active_runs():
		if run.kind().id() != KIND or str(run.stage).is_empty(): continue
		var row := _waits(w, run, w.trains[id])
		if row.is_empty(): row = _elsewhere(w, run, w.trains[id])
		if not row.is_empty(): rows.append(row)
	return rows

func _waits(w: RailWorld, run, t: Train) -> Dictionary:
	if t.speed >= .1: return {}
	var asked := {}
	for r: Dictionary in w.disruptions.authority.open(t.id):
		if r.run == run.number() and r.what == "wind": asked = r
	var chaos = w.disruptions.get("chaos")
	if asked.is_empty() and (chaos == null or t.id not in chaos.holds(run.number())): return {}
	var Facts := load("res://game/disruption_facts.gd")
	var ahead := w.next_signal(t)
	var row := {key = "run:%d" % run.number(), run = run.number(), rank = 2, tone = "stop", kmh = 0, metres = float(ahead.get("distance", -1.0)), state = "%s %s" % [run.stage, not asked.is_empty()],
		title = "Wait at signal %s" % ahead.id if not ahead.is_empty() else "Wait here", text = "Points %s have failed." % run.place.where, answers = []}
	match str(run.stage):
		"being wound over", "winding":
			var left: float = float(run.data.get("until", run.now())) - run.now()
			row.now = "They are being wound over by hand" + (": about %s more." % Facts.minutes(left) if left > 5.0 else ", as soon as no train is on them.")
			row.next = "Then by the signal, slowly over them."
		"stuck":
			row.now = "Wait: a man is on his way with the crank handle."
			row.next = "You go sooner if another road comes free."
		_:
			if asked.is_empty():
				row.now = "Wait: the men are at the points."
				row.next = "They are wound over by hand when no other road comes free."
			else:
				row.now = "Ask control to have them wound over by hand."
				row.next = "Control says yes by itself at %s at the latest. It takes about three minutes." % Facts.hhmm(asked.due + 59.0)
				row.answers = [{id = "ask:%d" % asked.number, text = "Ask control"}]
	return row

## While he comes to the station where he gets another platform.
func _elsewhere(w: RailWorld, run, t: Train) -> Dictionary:
	var other := elsewhere(w, run, t)
	if other.is_empty() or other.metres > COMING: return {}
	return {key = "run:%d" % run.number(), run = run.number(), rank = 40, tone = "info", state = "elsewhere " + other.to, title = "%s %s" % [other.to.left(1).to_upper() + other.to.substr(1), run.place.where],
		text = "You are taken there, not to %s: a set of points has failed." % other.from, metres = other.metres, now = "Go by the signals: they take you there.", next = "Stop there as booked."}

## The platform the train chaos meant it for is taken to instead of its own: {from, to, metres: to its stop}, or {}.
static func elsewhere(w: RailWorld, run, t: Train) -> Dictionary:
	var place: Dictionary = run.place
	if run.kind().id() != KIND or place.get("train", "") != t.id or t.timetable == null or t.service_complete or t.timetable.at_stop or t.timetable.index != int(place.call): return {}
	var stop: Dictionary = t.timetable.stops[t.timetable.index]
	if str(stop.block) == str(place.road): return {}
	var far: float = w._stop_distance(t.path[0].edge, t.path[0].dir, t.head_s, stop, [])
	return {from = Roads.name_of(w, place.road), to = Roads.name_of(w, stop.block), metres = far} if is_finite(far) else {}

## What the straight way over those points would let it run, m/s.
static func straight(w: RailWorld, run, t: Train) -> float:
	var free := 0.0
	for edge: String in run.place.tracks: free = maxf(free, w.disruptions.own_limit(edge))
	return minf(free, t.max_speed)
