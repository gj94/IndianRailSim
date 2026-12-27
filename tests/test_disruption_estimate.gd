extends RefCounted
## The card of the line ahead while something is wrong: no time to the next stop that is none (game/journey_estimate.gd), and the mark of
## what lies on the way at the place where it is (game/disruption_facts.gd metres_to()).
const Trial := preload("res://tests/disruption_trial.gd")
const Chaos := preload("res://game/disruption_chaos.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Estimate := preload("res://game/journey_estimate.gd")
const Card := preload("res://game/line_ahead_card.gd")
const Hud := preload("res://game/journey_hud.gd")

func _with(kind: String) -> Array:
	var w: RailWorld = Trial.small_line()
	for i in 60: w.step(1.0)
	preload("res://disruptions/control.gd").choose(w, {mode = "chaos", level = "full", service = "T1", seed = 1, empty = true})
	return [w, w.trains.T1, Chaos.put(w, "T1", kind + "@2500")]

func test_before_cattle_no_time_is_shown_that_is_none():
	var made := _with("cattle"); var w: RailWorld = made[0]; var t: Train = made[1]
	if not made[2].ok: return made[2].reason
	var line = preload("res://game/line_ahead.gd").new()
	var bare := 0.0; var waited := false; var worst := 0.0; var near := INF
	for i in 1500:
		var herd = w.disruptions.run(made[2].number)
		if herd != null and herd.data.get("trains", {}).has("T1"): herd.data.trains.T1.shy = false # the horn does not move them: it has to stand
		w.step(1.0)
		var facts := Estimate.snapshot(w, t)
		if t.timetable.index > 1 or facts.get("complete", false): break
		bare = maxf(bare, preload("res://sim/service_progress.gd").snapshot(w, t).get("estimated_seconds", 0.0))
		if facts.held.is_empty(): worst = maxf(worst, facts.estimated_seconds)
		for row in Facts.driver(w, "T1"): if RegEx.create_from_string("\\d k?m ahead").search(row.text) != null: return "an old distance: " + row.text
		if t.speed > .05 or t.timetable.at_stop or herd == null or not herd.data.on: continue
		var ahead: Dictionary = line.ahead(w, t, facts)
		var stops: Array = Card.plan({scheduled = true, distance_m = facts.distance_m, estimated_seconds = facts.estimated_seconds, held = facts.held}, ahead, func(_id): return true).filter(func(item): return item.kind == "stop")
		if stops[0].eta != "waiting" or stops[0].has("delta") or stops[0].has("late"): return "standing before them: %s" % stops[0]
		if "min" in Hud.text(facts) or "min" in Hud.parts(facts).detail or "waiting" not in Hud.text(facts): return Hud.text(facts)
		if Estimate.arrival_words(w, t, 9e9, 0.0) != "Arrival not known: it waits": return "the desk: " + Estimate.arrival_words(w, t, 9e9, 0.0)
		waited = true
		near = minf(near, Facts.metres_to(w, w.disruptions.run(made[2].number), t))
	if not waited or bare < 100000.0: return "it never stood before them (%s, %.0f s)" % [waited, bare]
	if near > 400.0: return "standing, the herd is %.0f m off" % near
	return true if worst < 1200.0 else "%.0f s to the stop while it slowed down" % worst

## At a signal because of points that are wound over, or before a line that is closed: the card says wait, so the time says it too.
func test_whoever_is_told_to_wait_has_no_minutes():
	var stood := 0; var told := 0
	for kind in ["works", "signal", "tree"]:
		var made := _with(kind); var w: RailWorld = made[0]; var t: Train = made[1]
		if not made[2].ok: continue
		for i in 1500:
			w.step(1.0)
			if t.speed > .05 or t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time(): continue
			if not Facts.driver(w, "T1").any(func(r): return r.tone == "stop"): continue
			var facts := Estimate.snapshot(w, t)
			stood += 1
			if facts.held.is_empty(): return "%s: told to wait, and %.0f s to the stop" % [kind, facts.estimated_seconds]
			if facts.held.begins_with("held until "): told += 1
	return true if stood > 100 and told > 60 else "stood %d s, with a time %d s" % [stood, told]

func test_over_three_hours_late_is_no_number():
	var w: RailWorld = Trial.small_line(); var t: Train = w.trains.T1
	var facts := {estimated_seconds = 600.0, scheduled_arrival = w.clock_seconds() + 500.0, distance_m = 5000.0}
	if Estimate.mended(w, t, facts.duplicate()).held != "": return "an ordinary time is kept back"
	facts.estimated_seconds = 12000.0
	if Estimate.mended(w, t, facts).held != Estimate.UNSURE: return "a time of three hours late is shown"
	return true if Estimate.arrival_words(w, t, 12000.0, 0.0) == "Arrival not known" and Estimate.arrival_words(w, t, 100.0, 0.0).begins_with("Estimated 00:01:40") else Estimate.arrival_words(w, t, 100.0, 0.0)

func test_the_mark_of_stuck_points_is_where_they_are():
	var made := _with("points"); var w: RailWorld = made[0]; var t: Train = made[1]
	if not made[2].ok: return made[2].reason
	var run = w.disruptions.run(made[2].number)
	var node: String = run.place.points
	var line = preload("res://game/line_ahead.gd").new()
	var at := -1.0; var gone := false; var seen := 0
	for i in 1500:
		w.step(1.0)
		if t.timetable.index > 1 or t.timetable.at_stop and t.timetable.index == 1 or run.phase != "active": break
		var metres := Facts.metres_to(w, run, t)
		var passed: bool = t.path[0].edge in run.place.tracks and w.graph.exit_node(t.path[0].edge, t.path[0].dir) != node or t.path.size() > 1 and t.path[0].edge not in run.place.tracks and t.path.any(func(p): return p.edge in run.place.tracks)
		if passed:
			gone = true
			if metres > 0.0: return "past them, and still %.0f m to go" % metres
			continue
		if metres < 0.0: continue
		if at < 0.0: at = metres + t.odometer
		if absf(metres + t.odometer - at) > 2.0: return "it moves: %.1f m, was %.1f" % [metres + t.odometer, at]
		var items: Array = Card.plan({scheduled = true, distance_m = 1.0, estimated_seconds = 1.0}, line.ahead(w, t).merged({trouble = {text = "Points stuck", metres = metres, stop = false}}), func(_id): return true)
		var kinds: Array = items.map(func(item): return item.kind)
		if kinds.find("trouble") != kinds.find("stop") - 1: return "its place on the card: %s" % [kinds]
		seen += 1
	return true if seen > 100 and gone else "seen %d times, passed %s" % [seen, gone]
