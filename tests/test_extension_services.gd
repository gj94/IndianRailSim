extends RefCounted
## The candidate day with the Madurai and Pollachi lines' services (docs/extension-plan.md,
## section 13): what tools/author_extension_services.gd promises of its pack, read from the
## file alone. A trial of the day is what proves that it runs.
const DAY := "res://art/timetables/kerala-round-the-clock.json"
const CANDIDATE := "res://art/timetables/kerala-extension-candidate.json"
const More := preload("res://tools/timetables/kerala_extension.gd")

static func _services(path: String) -> Dictionary:
	var out := {}
	for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(path)).services:out[s.id] = s
	return out

static func _code(stop: Dictionary) -> String:
	return str(stop.block).get_slice("_P", 0)

func test_the_days_own_services_are_as_they_were():
	var day := _services(DAY); var candidate := _services(CANDIDATE)
	var carried: Array = More.EXTENDED.map(func(x):return x[0])
	for id in day:
		if not candidate.has(id):return id + " is gone"
		if str(id) not in carried:
			if candidate[id] != day[id]:return id + " is not as the day has it"
			continue
		# Carried further: the same calls on the same roads at the same times north of Nagercoil.
		var was := {}; var start := _minutes(day[id])
		for stop: Dictionary in day[id].stops:
			if _code(stop) != "NCJ":was[stop.block] = start + float(stop.minutes_from_origin)
		start = _minutes(candidate[id])
		for stop: Dictionary in candidate[id].stops:
			if was.has(stop.block):
				if absf(start + float(stop.minutes_from_origin) - was[stop.block]) > .06:return "%s at %s moved" % [id, stop.block]
				was.erase(stop.block)
		if not was.is_empty():return "%s no longer calls at %s" % [id, was.keys()[0]]
	return true if candidate.size() > day.size() else "nothing was added"

static func _minutes(s: Dictionary) -> float:
	return float(str(s.departure).get_slice(":", 0)) * 60.0 + float(str(s.departure).get_slice(":", 1))

func test_a_train_calls_at_the_station_before_a_stubs_portal():
	var candidate := _services(CANDIDATE)
	for id in candidate:
		var stops: Array = candidate[id].stops
		var gate := _code(stops[-1])
		if stops[-1].get("boundary", "") == "exit" and gate in More.GATES and _code(stops[-2]) != gate:
			return "%s would wait for ever before %s" % [id, gate]
	return true

func test_only_the_platforms_that_lead_on_are_booked():
	var day := _services(DAY); var candidate := _services(CANDIDATE)
	for id in candidate:
		if day.has(id):continue
		for stop: Dictionary in candidate[id].stops:
			if stop.has("platforms") and int(str(stop.block).get_slice("_P", 1)) not in stop.platforms.map(func(n):return int(n)):
				return "%s stands at %s, off its platforms %s" % [id, stop.block, stop.platforms]
	return true

## The whole railway is a ring: at Nagercoil Jn "can reach the next call" is true both ways
## round, 9.7 km by the line to Tirunelveli and 565 km more by Thiruvananthapuram, Shoranur and
## Pollachi. tools/ring_guard.gd is the rule the dispatcher needs; it must leave each train its
## own way and refuse it the other.
func test_the_ring_guard_refuses_only_the_long_way_round():
	const Kerala := preload("res://sim/layouts/kerala_coast.gd")
	const Trial := preload("res://sim/trial_services.gd")
	Kerala.todays_railway(false)
	var w := Kerala.build(false)
	var failure := ""
	for calls in [[["NCJ", -1], ["THX", 1]], [["NCJ", -1], ["ERL", -1]]]:
		var t: Train = Trial.service(w, "T" + str(calls[1][0]), "memu3", calls, "12:00", 60.0)
		if t == null:
			failure = "no road from Nagercoil to " + str(calls[1][0]); break
		var signal_id: String = w.next_signal(t).get("id", "")
		var guard = preload("res://tools/ring_guard.gd").new()
		var ways: Array = guard.candidates(w, t, signal_id)
		var open: Array = ways.filter(func(c): return c.eligible)
		var refused: Array = ways.filter(func(c): return str(c.reason).ends_with("km longer"))
		if open.is_empty():failure = "%s: no way left at %s" % [t.id, signal_id]
		# (Towards Thiruvananthapuram there is no long way: the ring comes into Eraniel facing south.)
		elif refused.is_empty() == (calls[1][0] == "THX"):failure = "%s: refused at %s: %s" % [t.id, signal_id, refused.map(func(c): return c.destination)]
		elif open.any(func(c): return (str(c.destination).begins_with("NBPA_NCJ") or str(c.destination).contains("ERL")) == (calls[1][0] == "THX")):failure = "%s: may go by %s" % [t.id, open.map(func(c): return c.destination)]
		if not failure.is_empty():break
		w.trains.erase(t.id)
	Kerala.todays_railway(true)
	return true if failure.is_empty() else failure
