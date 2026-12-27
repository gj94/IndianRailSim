extends RefCounted
## The time to the next stop as it is shown (sim/service_progress.gd works it out from the train's top speed). While a disruption
## holds the train, or keeps it at next to nothing, that is no time at all: then it is said that the train waits, with the time the
## driver has been told, if there is one. A limit that lasts only a little way (cattle ahead, the caution past a failed signal) is
## not taken for the whole way to the stop. And no arrival more than three hours late is ever shown as a number.
## Read-only, for every screen that shows the estimate: `held` in the journey's facts.
const Progress := preload("res://sim/service_progress.gd")
const Prediction := preload("res://sim/dispatch_prediction.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Account := preload("res://game/disruption_account.gd")
const Lineside := preload("res://game/disruption_sources/lineside.gd")
const CRAWL := 10.0 / 3.6
const MOST := 3.0 * 3600.0
const WAITS := "waiting"
const UNSURE := "not known"

## The facts of service_progress.gd, with `held`: "" when the estimate can be shown, else what is said instead of it.
static func snapshot(w: RailWorld, t: Train) -> Dictionary: return mended(w, t, Progress.snapshot(w, t))

static func mended(w: RailWorld, t: Train, facts: Dictionary) -> Dictionary:
	if not facts.has("estimated_seconds"): return facts
	facts.held = ""
	if w.disruptions != null and not t.path.is_empty():
		facts.held = held(w, t)
		if facts.held.is_empty(): facts.estimated_seconds += _passing(w, t, facts.distance_m)
	if facts.held.is_empty() and is_finite(facts.estimated_seconds) and w.clock_seconds() + facts.estimated_seconds - facts.scheduled_arrival > MOST: facts.held = UNSURE
	return facts

## "" or "waiting" or "held until 07:13": the time that stands on the driver's card.
static func held(w: RailWorld, t: Train) -> String:
	var control = w.disruptions
	var slow: bool = control.train_speed.get(t.id, INF) < CRAWL
	if not slow and t.speed >= .1: return ""
	if t.timetable != null and t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time(): return "" # it would stand here anyway
	var rows: Array = Facts.driver(w, t.id).filter(func(r): return r.tone == "stop") # what his card tells him to wait for
	if rows.is_empty() and not slow and not control.standing.has(t.id) and not Account.touching(w, t).values().has("stops"): return ""
	for row: Dictionary in rows:
		for said: String in [row.now, row.next]:
			var clock := RegEx.create_from_string("\\d\\d:\\d\\d").search(said)
			if clock != null: return "held until " + clock.get_string()
	return WAITS

## Seconds to add (mostly to take off) when the train's top speed is lowered for a short way only.
static func _passing(w: RailWorld, t: Train, distance: float) -> float:
	var control = w.disruptions
	var own: float = control._trains.get(t.id, {}).get("max_speed", 0.0)
	if own <= t.max_speed or not is_finite(distance): return 0.0
	var caution: Dictionary = control.caution.get(t.id, {})
	if caution.is_empty() and not control.active_runs().any(func(r): return r.states("train_speed", t.id) and r.kind().has_method("order") and Lineside._for_a_train(r.kind())): return 0.0
	var now := Prediction.cruise(t)
	var then := minf(own, 130.0 / 3.6) * .85
	var left := 0.0 if caution.is_empty() else clampf(caution.until - t.odometer, 0.0, distance)
	return _running(t, distance, then) - _running(t, distance, now) + left * maxf(0.0, 1.0 / maxf(.5, caution.get("speed", then)) - 1.0 / then)

## As service_progress.gd has it.
static func _running(t: Train, distance: float, cruise: float) -> float:
	return distance / cruise + maxf(0.0, cruise - t.speed) / maxf(.1, t.max_accel) * .5 + cruise / maxf(.1, t.service_decel) * .5

## For the desk's inspector: "Estimated 07:13:20 · ..." or what stands in its place. `arrival`: the dispatcher's own forecast.
static func arrival_words(w: RailWorld, t: Train, arrival: float, booked: float) -> String:
	if w.disruptions != null and not t.path.is_empty():
		var waits := held(w, t)
		if not waits.is_empty(): return "Arrival not known: " + (waits if waits != WAITS else "it waits")
		if w.disruptions._trains.has(t.id): arrival = minf(arrival, w.clock_seconds() + snapshot(w, t).get("estimated_seconds", INF))
	if arrival - booked > MOST: return "Arrival not known"
	return "Estimated " + preload("res://sim/world_clock.gd").format_time(arrival) + " · traffic waits may extend this"
