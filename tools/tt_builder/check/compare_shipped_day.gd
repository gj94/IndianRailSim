extends SceneTree
## The checks against the game's own day (docs/tt-builder-check.md, "Validation").
##
## 1. Every run between two stops of the shipped Round the Clock day as the game
##    made it (data/timetables/round_the_clock/audit.json: what each train did,
##    in full traffic, on the native core) against the checks' technical minimum
##    for the same train and roads: no train may have beaten the minimum by more
##    than the checks' tolerance. Also how the day's own booking compares.
## 2. The day as a ttb/1 document (the stops of each service, minus the portal
##    calls at the map's edges) through quick(): how long it takes, and what it finds.
##
## <godot> --headless --path . --script res://tools/tt_builder/check/compare_shipped_day.gd -- [--limit=N] [--out=res://.local/ttbcheck/shipped.json]
const Network := preload("res://tools/tt_builder/check/network.gd")
const Routing := preload("res://tools/tt_builder/check/routing.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Quick := preload("res://tools/tt_builder/check/quick.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Clock := preload("res://sim/world_clock.gd")
const PACK := "res://art/timetables/kerala-round-the-clock.json"
const AUDIT := "res://data/timetables/round_the_clock/audit.json"

func _initialize() -> void:call_deferred("run")

## The train a pack service runs as: its stock and rake, a booked family's
## performance, its speed cap (sim/service_pack.gd build()).
static func train_of(s: Dictionary) -> Train:
	var t := Running.train_for(str(s.stock), 0.0, str(s.get("rake", "")))
	var booked := str(s.get("booked", ""))
	if not booked.is_empty():
		var reference := Running.train_for(booked, 0.0, str(s.get("booked_rake", "")))
		t.mass = reference.mass
		t.max_power = reference.max_power
		t.max_accel = reference.max_accel
		t.max_speed = reference.max_speed
	t.max_speed = float(s.get("speed_limit_kmh", t.max_speed * 3.6)) / 3.6
	return t

func run() -> void:
	var limit := 100000
	var out_path := "res://.local/ttbcheck/shipped.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--limit="):limit = int(arg.trim_prefix("--limit="))
		if arg.begins_with("--out="):out_path = arg.trim_prefix("--out=")
	var m := Network.model(true)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PACK))
	var audit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AUDIT)).services
	var legs := []
	var beaten := []
	var booked_fast := []
	var began := Time.get_ticks_msec()
	var count := 0
	var skipped := []
	var close := []
	for s: Dictionary in pack.services:
		if count >= limit:break
		count += 1
		var made: Dictionary = audit.get(s.id, {})
		if made.is_empty():continue
		# The record must be of these stops (a rake out of a yard has a move
		# before them in its timetable).
		var blocks: Array = made.get("booked_stops", []).map(func(x): return str(x.block))
		if blocks != s.stops.map(func(x): return str(x.block)) or made.actual_arrivals.size() != s.stops.size():
			skipped.append(s.id)
			continue
		var t := train_of(s)
		var stops: Array = s.stops
		var dep0 := Clock.parse_time(str(s.departure)) + (int(s.get("day", 1)) - 1) * 86400.0
		for k in stops.size() - 1:
			var a: Dictionary = stops[k]
			var b: Dictionary = stops[k + 1]
			if a.has("boundary") or b.has("boundary"):continue
			var actual: float = float(made.actual_arrivals[k + 1]) - float(made.actual_departures[k])
			if float(made.actual_arrivals[k + 1]) < 0 or float(made.actual_departures[k]) < 0:continue
			var code_a := str(a.block).get_slice("_P", 0)
			var code_b := str(b.block).get_slice("_P", 0)
			if not m.stations.has(code_a) or not m.stations.has(code_b) or not m.roads.has(a.block) or not m.roads.has(b.block):continue
			var calls := [{station = code_a, road = str(a.block), stop = true}, {station = code_b, road = str(b.block), stop = true}]
			var p := Routing.plan(m, calls, t.length, t.max_speed, t)
			if not p.ok:continue
			# A reversing call leaves the other way (the plan finds that itself for
			# an intermediate call; here the leg starts at it).
			var clock: float = made.actual_departures[k]
			var pc := Routing.pieces(m, p, 0, 1, t.length, true, true, clock)
			var r := Running.run(t, pc.pieces, pc.end_x, true, true, pc.marks, pc.road_from, pc.zone_from)
			# From the moment it moved (the audit's departure) to its stand.
			var minimum: float = float(r.seconds) + Running.ramp_seconds()
			var booked: float = (float(b.minutes_from_origin) - float(a.minutes_from_origin) - float(a.dwell_minutes)) * 60.0
			var tolerance := maxf(Quick.TOLERANCE_SECONDS, minimum * Quick.TOLERANCE_SHARE)
			var row := {id = s.id, from = code_a, to = code_b, stock = s.stock, actual = actual, minimum = minimum, booked = booked, metres = pc.end_x}
			legs.append(row)
			# Faster than the minimum on its booked roads (by more than lone trains
			# ever were, 6 s and 1%): the dispatcher may have given it others.
			if actual < minimum - maxf(6.0, minimum * .01):
				var fastest := Routing.fastest(m, [{station = code_a, road = "", stop = true}, {station = code_b, road = "", stop = true}], t, true, true, clock)
				if fastest.ok:
					row.fastest = float(fastest.r.seconds) + Running.ramp_seconds()
					row.minimum = minf(minimum, float(row.fastest))
				var under: float = float(row.minimum) - actual
				if under > maxf(6.0, float(row.minimum) * .01):close.append(row)
				if not fastest.ok or under > maxf(Quick.TOLERANCE_SECONDS, float(row.minimum) * Quick.TOLERANCE_SHARE):beaten.append(row)
			# The day's own booking from booked departure to booked arrival,
			# against the minimum from the booked departure (with the horns).
			if booked < minimum + Running.horn_seconds() - tolerance:booked_fast.append(row)
	var ratios := legs.map(func(l): return float(l.actual) / maxf(1.0, float(l.minimum)))
	ratios.sort()
	var booked_ratios := legs.map(func(l): return float(l.booked) / maxf(1.0, float(l.minimum) + Running.horn_seconds()))
	booked_ratios.sort()
	var pick := func(list: Array, q: float): return list[clampi(int(q * (list.size() - 1)), 0, list.size() - 1)] if not list.is_empty() else 0.0
	print("SHIPPED DAY: %d services, %d legs between stops in %.0f s; %d services whose record is not of their stops left out %s" % [count, legs.size(), (Time.get_ticks_msec() - began) * .001, skipped.size(), skipped])
	print("actual / minimum: min %.3f p1 %.3f median %.3f p90 %.3f" % [pick.call(ratios, 0.0), pick.call(ratios, .01), pick.call(ratios, .5), pick.call(ratios, .9)])
	var worst := 0.0
	var worst_share := 0.0
	for row: Dictionary in close:
		worst = maxf(worst, float(row.minimum) - float(row.actual))
		worst_share = maxf(worst_share, (float(row.minimum) - float(row.actual)) / float(row.minimum))
	print("legs under the minimum by more than 6 s and 1%%: %d (at most %.1f s, %.1f%%); beyond the checks' tolerance: %d" % [close.size(), worst, worst_share * 100.0, beaten.size()])
	for row: Dictionary in beaten.slice(0, 20):print("  BEATEN %s" % row)
	print("booked / minimum: min %.3f p1 %.3f median %.3f p90 %.3f; booked under the minimum: %d (%.1f%%)" % [pick.call(booked_ratios, 0.0), pick.call(booked_ratios, .01), pick.call(booked_ratios, .5), pick.call(booked_ratios, .9), booked_fast.size(), 100.0 * booked_fast.size() / maxf(1, legs.size())])
	for row: Dictionary in booked_fast.slice(0, 10):print("  BOOKED FAST %s" % row)
	# 2. The day through quick().
	var doc := as_document(pack, m)
	var t0 := Time.get_ticks_msec()
	var findings := Quick.run(doc)
	var first := (Time.get_ticks_msec() - t0) * .001
	t0 = Time.get_ticks_msec()
	findings = Quick.run(doc)
	var again := (Time.get_ticks_msec() - t0) * .001
	var kinds := {}
	for f: Dictionary in findings:kinds["%s %s" % [f.severity, f.kind]] = int(kinds.get("%s %s" % [f.severity, f.kind], 0)) + 1
	print("QUICK on the day: %d services, first %.1f s, again %.2f s; findings %s" % [doc.services.size(), first, again, kinds])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path.get_base_dir()))
	FileAccess.open(out_path, FileAccess.WRITE).store_string(JSON.stringify({legs = legs, beaten = beaten, booked_fast = booked_fast, findings = findings}, "\t"))
	quit(0)

## The pack's services as a ttb/1 document: each stop a call on its booked road,
## the portal calls at the map's edges left out.
static func as_document(pack: Dictionary, m: Dictionary) -> Dictionary:
	var services := []
	for s: Dictionary in pack.services:
		var dep0 := Clock.parse_time(str(s.departure)) + (int(s.get("day", 1)) - 1) * 86400.0
		var calls := []
		for stop: Dictionary in s.stops:
			if stop.has("boundary"):continue
			var code := str(stop.block).get_slice("_P", 0)
			if not m.stations.has(code):continue
			var arr := roundi(dep0 + float(stop.minutes_from_origin) * 60.0)
			# The game's dispatcher chooses the platforms of its own day as it goes.
			calls.append({"station": code, "platform": "", "arr": arr, "dep": arr + roundi(float(stop.dwell_minutes) * 60.0), "pass": false})
		if calls.size() < 2:continue
		# A train from or to beyond the map does not begin or end where it first and last calls.
		if s.stops[0].has("boundary"):calls[0].edge_arr = calls[0].arr
		if s.stops[-1].has("boundary"):calls[-1].edge_dep = calls[-1].dep
		calls[0].arr = -1
		calls[-1].dep = -1
		var klass: String = {30: "local", 55: "mail", 75: "superfast", 95: "vande_bharat"}.get(int(s.get("priority", 55)), "mail")
		services.append({"id": str(s.id), "name": str(s.name), "stock": str(s.stock), "rake": str(s.get("rake", "")), "class": klass,
			"speed_kmh": float(s.get("speed_limit_kmh", 110.0)), "calls": calls})
	return {"format": "ttb/1", "name": str(pack.name), "notes": "", "services": services}
