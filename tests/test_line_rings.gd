extends RefCounted
## Positions on a railway whose lines form rings (sim/line_frames.gd, "ways"): seen the way
## a train can run, not folded back through a junction that faces the other way, and not the
## long way round; a train's own calls along its booked route, whichever way round that goes.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_the_places_of_calls_depend_on_the_side_alone"]
const Frames := preload("res://sim/line_frames.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Split := preload("res://tests/test_split_frames.gd")

## Four axes in a ring, no turning back needed anywhere: the coast (0) runs from 0 to 300 km;
## line 1 (120 km) leaves its north end onwards; line 2 (200 km) runs on from line 1's end;
## line 3 (90 km) runs on from line 2 and comes round to the coast's south end. Also a small
## triangle: line 4 leaves the coast at 150 km facing north only, and the chord (5, 1 km)
## joins it from the coast 2 km south of that, as Shoranur's does.
static func _ring_specs() -> Array:
	return [{slot=1, base=400e3, length=120e3, links=[{end="start", slot=0, s=0.0, out=-1.0}]},
		{slot=2, base=800e3, length=200e3, links=[{end="start", slot=1, s=520e3, out=1.0}]},
		{slot=3, base=1200e3, length=90e3, links=[{end="start", slot=2, s=1000e3, out=1.0}, {end="end", slot=0, s=300e3, out=1.0}]},
		{slot=4, base=1600e3, length=80e3, links=[{end="start", slot=0, s=150e3, out=1.0}]},
		{slot=5, base=2000e3, length=1e3, links=[{end="start", slot=0, s=152e3, out=-1.0}, {end="end", slot=4, s=1602e3, out=-1.0}]}]

static func _frames(specs: Array) -> Array:
	return [{base=400e3, length=120e3, slot=1, net=Frames.network(specs)}]

## Shortest run from x0 in direction d to x without turning, by walking the links (no use of
## the compiled network): INF when there is none.
static func _run(specs: Array, x0: float, d: int, x: float) -> float:
	var links := []
	for l: Dictionary in specs:
		for k: Dictionary in l.links:
			var start: bool = k.end == "start"
			var p: float = float(l.base) if start else float(l.base) + float(l.length)
			links.append([p, -1 if start else 1, float(k.s), -int(k.out)])
			links.append([float(k.s), int(k.out), p, 1 if start else -1])
	var best := INF
	var open := [[0.0, x0, d]]
	var seen := {}
	while not open.is_empty():
		open.sort_custom(func(a, b): return a[0] < b[0])
		var at: Array = open.pop_front()
		if at[0] >= best: break
		if Frames.slot(at[1]) == Frames.slot(x) and (x - at[1]) * at[2] >= 0.0: best = minf(best, at[0] + absf(x - at[1]))
		for k in links.size():
			var l: Array = links[k]
			if seen.has(k) or Frames.slot(l[0]) != Frames.slot(at[1]) or l[1] != at[2] or (l[0] - at[1]) * at[2] < 0.0: continue
			seen[k] = true
			open.append([at[0] + absf(l[0] - at[1]), l[2], l[3]])
	return best

static func _sample(rng: RandomNumberGenerator, k: int) -> float:
	return rng.randf_range(5e3, 295e3) if k == 0 else 400e3 * k + rng.randf_range(0.0, [0.0, 120e3, 200e3, 90e3, 80e3, 1e3][k])

func test_a_ring_is_seen_the_way_a_train_runs():
	var specs := _ring_specs()
	var frames := _frames(specs)
	var rng := RandomNumberGenerator.new(); rng.seed = 2212
	var folded := 0; var longer := 0
	for i in 4000:
		var kx := rng.randi_range(0, 5); var kf := rng.randi_range(0, 5)
		if kx == kf: continue
		var x := _sample(rng, kx); var from := _sample(rng, kf)
		var up := _run(specs, from, -1, x); var down := _run(specs, from, 1, x)
		if minf(up, down) == INF: continue
		var at := Frames.seen(frames, x, from) - from
		var run := down if at > 0.0 else up
		# The route of fewest links is kept while no way is WAY_MARGIN shorter.
		if absf(at) > run + 1e-3 and absf(at) <= minf(up, down) + Frames.WAY_MARGIN: longer += 1; continue
		# Reached by a train only much further round: it keeps its place by the junction.
		if minf(up, down) >= absf(at) + Frames.WAY_MARGIN: continue
		# Within the throat of a junction the position may be a turn away.
		if absf(absf(at) - run) > 1e-3 or run > minf(up, down) + Frames.WAY_MARGIN:
			var near_link := false
			for l: Dictionary in specs:
				for k: Dictionary in l.links:
					for p: float in [float(k.s), float(l.base) if k.end == "start" else float(l.base) + float(l.length)]:
						if minf(absf(from - p), absf(x - p)) <= Frames.TURN_SLACK: near_link = true
			if not near_link: return "%.0f from %.0f seen at %.0f; by the track -%.0f or +%.0f" % [x, from, at, up, down]
			folded += 1
	if folded > 200 or longer > 400: return "%d positions let off as in a throat, %d by a longer way" % [folded, longer]
	return true

func test_the_native_frames_agree_on_the_ring():
	if not preload("res://sim/native_core.gd").available(): return "The native core is not built"
	var frames := _frames(_ring_specs())
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var track = ClassDB.instantiate("RailTrack")
	var xs := PackedFloat64Array(); var rows := PackedFloat64Array(); var offsets := PackedInt32Array([0])
	for i in 500:
		var x := _sample(rng, rng.randi_range(0, 5))
		xs.append(x); rows.append_array(PackedFloat64Array([x, x, 1.0, 200.0, 0.0, 30.0, .5, -1.0])); offsets.append(0)
	track.set_arrivals(rows, offsets, PackedFloat64Array(), PackedFloat64Array(), Frames.packed(frames))
	for j in 200:
		var from := _sample(rng, rng.randi_range(0, 5))
		var out: PackedFloat64Array = track.arrivals(from, from)
		for i in xs.size():
			if out[xs.size() + i] != Frames.seen(frames, xs[i], from): return "%f from %f: native %f, script %f" % [xs[i], from, out[xs.size() + i], Frames.seen(frames, xs[i], from)]
	return true

## A train that goes the long way round has its calls ahead of it all the way; one that turns
## at a call has the calls beyond it back the other way; and the places keep while side() does.
func test_a_trains_own_calls_lie_along_its_route():
	var frames := _frames(_ring_specs())
	# From 20 km northwards round lines 1, 2 and 3 to the coast at 280 km.
	var places := Frames.calls_seen(frames, 20e3, -1, [[450e3, 1, false], [900e3, 1, false], [1250e3, 1, false], [280e3, -1, false]])
	var want := [-50e3, -(120e3 + 100e3), -(120e3 + 200e3 + 50e3), -(120e3 + 200e3 + 90e3 + 20e3)]
	for i in want.size():
		if absf(places[i] - want[i]) > 1e-6: return "Round the ring, call %d at %.0f, not %.0f" % [i, places[i], want[i]]
	# Back onto its own axis behind it: ahead, not behind.
	places = Frames.calls_seen(frames, 100e3, -1, [[50e3, -1, false], [200e3, -1, false]])
	if places[0] != 50e3 or absf(places[1] + 510e3) > 1e-6: return "Round to its own line " + str(places)
	# Turning at 149 km for line 4 by its own junction, against by the chord without turning.
	places = Frames.calls_seen(frames, 200e3, -1, [[149e3, 1, true], [1640e3, 1, false]])
	if places[0] != 149e3 or absf(places[1] - (149e3 + 41e3)) > 1e-6: return "Turning " + str(places)
	places = Frames.calls_seen(frames, 200e3, -1, [[1640e3, 1, false]])
	if absf(places[0] - (152e3 - 1e3 - 38e3)) > 1e-6: return "By the chord " + str(places)
	# Kept tables: the same side, the same places.
	var rng := RandomNumberGenerator.new(); rng.seed = 40
	var kept := {}
	for i in 6000:
		var k := rng.randi_range(0, 5); var at := _sample(rng, k)
		var d := 1 if rng.randf() < .5 else -1
		var c := rng.randi_range(0, 5)
		var x: float = 400e3 * c + [100e3, 60e3, 90e3, 45e3, 40e3, 500.0][c]
		var place: float = Frames.calls_seen(frames, at, d, [[x, 1, false]])[0]
		var key := "%d|%d|%d" % [Frames.side(frames, at), d, c]
		if absf(kept.get(key, place) - place) > 1e-6: return "Side %s: %.3f and %.3f (at %.0f)" % [key, kept[key], place, at]
		kept[key] = place
	return true

## The whole map, both new lines on (the ring round it closed): from every platform the
## stations of other lines are where the track puts them. The 7.5 km are the
## alternative running lines' (Kodaikanal Road's two lines differ by 3.7 km, the ghat's by
## 3.3 km); the D cabin
## at Ernakulam is seen by Kayamkulam from the south, 9.4 km further than by the coast.
func test_the_map_is_seen_the_way_trains_run():
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway()
	var frames: Array = Frames.of(w)
	var by := {}
	for st in w.stations: by[st.code] = st
	var pairs := 0
	for a: String in ["TCR", "ERS", "ERN", "KTYM", "TVC", "NJT", "NCJ", "TEN", "MDU", "DG", "POY", "PTJ", "PGT", "OTP", "SRR", "CLT"]:
		if not by.has(a): continue
		var best := {1: {}, -1: {}}
		for d in [1, -1]:
			for road: String in by[a].platform_tracks:
				if not w.graph.allows(road, d): continue
				var reach: Dictionary = Split._reach(w, road, d, float(by[a].s), 330000.0)
				for b: String in by:
					if Frames.slot(by[b].s) == Frames.slot(by[a].s): continue
					for r2: String in by[b].platform_tracks:
						for d2 in [1, -1]:
							if not reach.has("%s|%d" % [r2, d2]): continue
							var e: Dictionary = w.graph.edges[r2]
							var run: float = reach["%s|%d" % [r2, d2]] + float(e.length) * .5
							best[d][b] = minf(best[d].get(b, INF), run)
		for b: String in by:
			var down: float = best[1].get(b, INF); var up: float = best[-1].get(b, INF)
			var short := minf(down, up)
			if short == INF or short > 330000.0 - Frames.WAY_MARGIN: continue
			pairs += 1
			var at: float = Frames.seen(frames, by[b].s, by[a].s) - by[a].s
			var run := down if at > 0.0 else up
			if run > short + Frames.WAY_MARGIN or absf(absf(at) - run) > (10000.0 if b == "ERSD" else 7500.0):
				return "%s from %s at %.0f; by the track +%.0f or -%.0f" % [b, a, at, down, up]
	if pairs < 600: return "Only %d pairs" % pairs
	return true

## The dispatcher keeps a train's calls' places by side() and direction (Train.eta_calls,
## Train.forecast_calls): anywhere between two calls that key must give the same places,
## to the bit (12:02 on the trial day of 22 December 2026: M048 off by a rounding).
func test_the_places_of_calls_depend_on_the_side_alone():
	const Reversal := preload("res://sim/reversal.gd")
	Kerala.todays_railway(false)
	var w: RailWorld = preload("res://sim/service_pack.gd").build(JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-round-the-clock.json"))).world
	Kerala.todays_railway()
	var frames: Array = Frames.of(w)
	var checked := 0
	for t: Train in w.trains.values():
		var calls := []
		for stop in t.timetable.stops:
			var e: Dictionary = w.graph.edges[stop.block]
			var turns: bool = Reversal.is_reversal(stop)
			calls.append([lerpf(e.chainage_start, e.chainage_end, stop.s / e.length), int(stop.depart_direction) if turns else int(stop.direction), turns])
		for i in range(1, calls.size()):
			var a: float = calls[i - 1][0]; var b: float = calls[i][0]
			if Frames.slot(a) == Frames.slot(b): continue
			var kept := {}
			for k in 60:
				for q in [[a + calls[i - 1][1] * k * 517.3, calls[i - 1][1]], [b - calls[i][1] * k * 517.3, calls[i][1]]]:
					if Frames.slot(q[0]) not in [Frames.slot(a), Frames.slot(b)]: continue
					var key := [Frames.slot(q[0]), Frames.side(frames, q[0]), q[1]]
					var places := Frames.calls_seen(frames, q[0], q[1], calls.slice(i))
					checked += 1
					if not kept.has(key): kept[key] = places
					elif kept[key] != places: return "%s to call %d from %.1f" % [t.id, i, q[0]]
	if checked < 10000: return "Only %d places" % checked
	return true
