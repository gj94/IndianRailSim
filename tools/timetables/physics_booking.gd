extends RefCounted
## Booked running times from the trains' own physics (7 Dec 2026,
## docs/round-the-clock-timetable.md, "Running times from physics").
##
## The path planner (path_planner.gd) used to time a train between stations by a
## share of the line speed (kerala_overtakes.gd RUNNING_SHARE) with a fixed start
## and stop allowance by class. The timetable checks (tools/tt_builder/check/,
## docs/tt-builder-check.md) found a fifth of the shipped day's runs booked faster
## than the trains can run them. With this, each run from one stop to the next is
## booked at its technical minimum running time plus a recovery allowance:
##
## - the minimum is the checks' own (running.gd): the Train the sim runs (its stock,
##   rake, booked family and speed cap), on the track's speed limits as the
##   road-level model (network.gd) carries them, driven as sim/automatic_control.gd
##   drives, from the booked departure (the horns and the handle coming up) to the
##   stand at the next stop, every station between timed where the head passes the
##   middle of its road;
## - the roads are the quickest a train stopping or passing there can take
##   (routing.gd), as the checks take them where the dispatcher chooses;
## - the allowance is a share of the minimum (`allowance`), spread over the run in
##   proportion to the minimum, so a train on time arrives early by that share and a
##   late one can make it up.
##
## Nothing names a station or a line: the model is read from whatever railway the
## sim builds, so it times a grown map the same way. A run the model cannot route
## is reported (`failed`) and left to the planner's old timing.
const Network := preload("res://tools/tt_builder/check/network.gd")
const Routing := preload("res://tools/tt_builder/check/routing.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Quick := preload("res://tools/tt_builder/check/quick.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

## Recovery allowance: a share of the technical minimum running time.
var allowance := .07
## "replace": every run between stations is booked at the minimum plus allowance.
## "floor": that is only a floor under the planner's own timing (a share of the line
## speed): runs booked faster than the train can run them are lengthened to it, every
## other run keeps its old booking (path_planner.gd _floor_times).
var mode := "replace"
## Where the recovery allowance is booked (8 Dec 2026, docs/timetable-realism.md).
## Empty (the default): `allowance` spread over every run in proportion to it.
## {spread = share, major_seconds = s}: as the real railway books it, an allowance
## of `spread` spread over every run (the engineering allowance), and `major_seconds`
## more on every run that ends at a call at a major station (majors(); the traffic
## recovery time before a junction or a terminal), all of it on the arrival there:
## a train on time arrives that much before its booked arrival and waits for its
## departure; a late one makes it up there.
var slack := {}
## Major stations by code (majors()), when `slack` is set.
var major := {}
## The road-level model of the railway (network.gd).
var m: Dictionary = {}
## Station codes by the planner's station index.
var codes: Array = []
## Runs that could not be routed: "<stations> (<why>)".
var failed: Array = []
## Runs worked out (not counting those found in the cache).
var computed := 0
var _cache := {}
var _signals := {}

## `w`: the railway the day is planned on; its station list gives the planner's
## indices. `model`: network.gd's model of the same railway.
func _init(w, model: Dictionary, share: float) -> void:
	m = model
	codes = w.stations.map(func(s): return str(s.code))
	allowance = share
	# For trials (never for the pack): --slack=<spread share>,<seconds before a call at a
	# major station>. A day books it with set_slack() from its BOOKING.slack.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--slack="):
			var v := arg.trim_prefix("--slack=").split(",")
			set_slack({"spread": float(v[0]), "major_seconds": float(v[1]) if v.size() > 1 else 0.0})

## The Train the sim runs for a service (sim/service_pack.gd build()): its stock and
## rake; a booked family's mass, power, adhesion and top speed; its speed cap.
static func sim_train(stock: String, rake: String, booked: String, booked_rake: String, cap_kmh: float) -> Train:
	var t := Train.new("booking", 1.0)
	Stock.configure(t, stock, rake)
	if not booked.is_empty():
		var reference := Train.new("booking", 1.0)
		Stock.configure(reference, booked, booked_rake)
		t.mass = reference.mass
		t.max_power = reference.max_power
		t.max_accel = reference.max_accel
		t.max_speed = reference.max_speed
	t.max_speed = cap_kmh / 3.6
	return t

## What makes two trains run alike (the cache key's first part).
static func train_key(t: Train) -> String:
	return "%.3f|%.1f|%.5f|%.5f|%.5f|%.5f|%.3f" % [t.mass, t.max_power, t.max_accel, t.drag_factor, t.service_decel, t.max_speed, t.length]

## Booked seconds from leaving `stations[0]` (its booked departure when the train
## stops there, else its passing) to each of `stations` (planner indices, in running
## order, each passed except the last when `stop_b`): the technical minimum times
## 1 + allowance. [] when the run cannot be routed. `clock`: the departure's time
## of day, for limits that change with it.
func booked(t: Train, key: String, stations: Array, stop_a: bool, stop_b: bool, clock: float) -> Array:
	var minimum := minimum_run(t, key, stations, stop_a, stop_b, clock)
	if minimum.is_empty():return []
	var share := _share()
	var out: Array = minimum.map(func(s): return float(s) * share)
	if stop_b and is_major(stations[-1]):out[-1] = float(out[-1]) + float(slack.get("major_seconds", 0.0))
	return out

## 1 + the allowance spread over every run.
func _share() -> float:
	return 1.0 + (float(slack.get("spread", allowance)) if not slack.is_empty() else allowance)

## Sets the slack placement (see `slack`); {} spreads the whole allowance again.
func set_slack(settings: Dictionary) -> void:
	slack = settings.duplicate()
	major = majors(m) if not slack.is_empty() else {}

## Whether the station of planner index `i` is a major one where slack is booked.
func is_major(i: int) -> bool:
	return not slack.is_empty() and i >= 0 and i < codes.size() and major.has(codes[i])

## The railway's major stations by code, from the road-level model alone (no station
## named): a station with three platform faces or more that is a junction of lines
## (three neighbouring stations or more, a cabin between seen through) or the end of
## the railway (one neighbouring station at most), or that has a depot (trains start
## and end there), and any station with `BIG` platform faces or more.
## docs/timetable-realism.md "Kinds of station".
static func majors(model: Dictionary) -> Dictionary:
	var out := {}
	for code: String in model.get("stations", {}):
		var st: Dictionary = model.stations[code]
		if bool(st.get("halt", false)) or bool(st.get("cabin", false)):continue
		var faces := 0
		for r: String in st.roads:
			if bool(model.roads.get(r, {}).get("face", false)):faces += 1
		if faces < 3:continue
		var near := neighbours(model, code)
		if faces >= BIG or near.size() >= 3 or near.size() <= 1 or bool(st.get("depot", false)):out[code] = true
	return out

## Platform faces that make a station major by themselves (majors()).
const BIG := 6

## The stations next to `code` on the railway (by the model's links from its roads,
## either way), cabins seen through to the stations beyond them.
static func neighbours(model: Dictionary, code: String) -> Dictionary:
	var out := {}
	var seen := {code: true}
	var todo := [code]
	while not todo.is_empty():
		var at: String = todo.pop_back()
		for r: String in model.stations[at].roads:
			for d in [1, -1]:
				for link: Array in model.links.get(r + "|" + str(d), []):
					var other := str(model.roads.get(str(link[0]), {}).get("station", ""))
					if other.is_empty() or seen.has(other):continue
					seen[other] = true
					if bool(model.stations.get(other, {}).get("cabin", false)):todo.append(other)
					else:out[other] = true
	return out

## The block signals of the plain line the same run passes (as booked()), each
## [signal (its edge, direction and place), head, sighting, clear, j]: booked
## seconds from the start when the head passes the signal, when it reaches the
## point where its driver must see the signal clear not to brake, and when its tail
## has passed the next signal (-1: not before it leaves stations[-1] again); j: the
## last of `stations` before the signal. The timetable checks' headway rule
## (quick.gd _blocks and _headway_checks) compares these between trains.
func signals(t: Train, key: String, stations: Array, stop_a: bool, stop_b: bool, clock: float) -> Array:
	if minimum_run(t, key, stations, stop_a, stop_b, clock).is_empty():return []
	var share := _share()
	return _signals[_key(key, stations, stop_a, stop_b, clock)].map(func(x): return [x[0], float(x[1]) * share, float(x[2]) * share, float(x[3]) * share if float(x[3]) >= 0.0 else -1.0, x[4]])

func _key(key: String, stations: Array, stop_a: bool, stop_b: bool, clock: float) -> String:
	var names := PackedStringArray()
	for i: int in stations:names.append(codes[i] if i >= 0 and i < codes.size() else "?")
	return "%s|%s|%d%d|%s" % [key, ",".join(names), int(stop_a), int(stop_b), _timed_state(clock)]

## The technical minimum seconds to each station of the run (as booked()).
func minimum_run(t: Train, key: String, stations: Array, stop_a: bool, stop_b: bool, clock: float) -> Array:
	var names := PackedStringArray()
	for i: int in stations:names.append(codes[i] if i >= 0 and i < codes.size() else "?")
	var text := _key(key, stations, stop_a, stop_b, clock)
	var kept = _cache.get(text)
	if kept != null:return kept
	var out := []
	var blocks := []
	var calls := []
	for k in names.size():
		var stop: bool = (k == 0 and stop_a) or (k == names.size() - 1 and stop_b)
		calls.append({station = names[k], road = "", stop = stop})
	if not m.stations.has(names[0]) or not m.stations.has(names[-1]):
		failed.append("%s (not in the railway's model)" % "-".join(names))
	else:
		var p := Routing.plan(m, calls, t.length, t.max_speed, t)
		if not p.ok:
			failed.append("%s (%s)" % ["-".join(names), p.error])
		else:
			var pc := Routing.pieces(m, p, 0, names.size() - 1, t.length, stop_a, stop_b, clock)
			var r := Running.run(t, pc.pieces, pc.end_x, stop_a, stop_b, pc.marks, pc.road_from, pc.zone_from)
			# From the booked departure: the horns, then the handle coming up.
			var start: float = Running.horn_seconds() + Running.ramp_seconds() if stop_a else 0.0
			for mark in r.marks:out.append(float(mark) + start)
			var run := {pc = pc, r = r}
			for b: Array in Quick._blocks(m, run, t):
				var j := 0
				while j < pc.marks.size() - 2 and float(pc.marks[j + 1]) <= float(b[0]):j += 1
				var beyond: float = float(b[2]) + t.length
				blocks.append([b[3], start + Quick._t_at(run, b[0]), start + Quick._t_at(run, b[1]), start + Quick._t_at(run, beyond) if beyond <= float(pc.end_x) else -1.0, j])
			computed += 1
	_cache[text] = out
	_signals[text] = blocks
	return out

## The variants of the timed limits in force at a clock time ("" when none), as
## the checks key their runs (quick.gd _timed_state).
func _timed_state(clock: float) -> String:
	if m.timed.is_empty():return ""
	var minute := fposmod(clock / 60.0, 1440.0)
	var parts := PackedStringArray()
	for z: Dictionary in m.timed:
		var on := -1
		for i in z.variants.size():
			var v: Dictionary = z.variants[i]
			if (minute >= v.from and minute < v.to) if v.from <= v.to else (minute >= v.from or minute < v.to):
				on = i
				break
		parts.append(str(on))
	return ",".join(parts)
