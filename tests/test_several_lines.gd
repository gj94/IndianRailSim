extends RefCounted
## Several lines (docs/rest-of-map.md, M0): the layout, the frames and the native
## core learn any number of lines, built from line files. Synthetic lines in
## tests/fixtures/lines/ (made by make_fixture.mjs) join the real railway near
## Kollam: fxa double from Paravur's R throat to a portal, its Up lane split onto
## its own axis between FA1 and FA2; fxb single from Sasthankotta's L throat to a
## buffer with a depot; fxc a double chord between cabin XC1 on the coast and cabin
## XC2 on fxa (a triangle); fxd single from Paravur's R throat, chained beyond fxa.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const FIXTURE := ["res://tests/fixtures/lines/fxa.json", "res://tests/fixtures/lines/fxb.json",
	"res://tests/fixtures/lines/fxc.json", "res://tests/fixtures/lines/fxd.json"]
static var _world: RailWorld

static func fixture(boundary: bool = true) -> RailWorld:
	Kerala.test_lines = FIXTURE
	var w := Kerala.build(boundary)
	Kerala.test_lines = []
	return w

func world() -> RailWorld:
	if _world == null: _world = fixture()
	return _world

func _reach(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> float:
	return w._stop_distance(from, from_dir, w.graph.edges[from].length * .5, {block=to, direction=to_dir, s=w.graph.edges[to].length * .5}, [])

func _st(w: RailWorld, code: String) -> Dictionary:
	return Frames.by_code(w, code)

## A platform road of a station on a lane (D or U).
func _road(w: RailWorld, code: String, lane: String) -> String:
	var st := _st(w, code)
	for road: String in st.platform_tracks:
		if st.platform_details[road].lane == lane and not st.platform_details[road].get("storage", false): return road
	return st.platform_tracks[0]

func test_every_switch_off_builds_todays_railway():
	# The full two-line railway with the continuation north, as at 44e52a4e.
	for name in Kerala.EXTRA_LINES:
		if Kerala.switch_on(name): return "Switch %s is on by default" % name
	var w := Kerala.build(true)
	if Snapshot.signature(w) != "a09ca7e3a054d78fb8dd1a267e93f27dc4a6dbcf436f23be8b31487dc2c4218b": return "Railway differs from 44e52a4e"
	var frames: Array = Frames.of(w)
	if frames.size() != 1 or frames[0].keys().map(func(k): return str(k)) != ["base", "length", "north", "south"]: return "The Kottayam frame changed: " + str(frames)
	if w.scenery.lines.size() != 1: return "Lines " + str(w.scenery.lines.size())
	return true

func test_fixture_lines_are_built_on_their_own_axes():
	var w := world()
	var ids: Array = w.scenery.lines.map(func(l): return l.id)
	if ids != ["kottayam", "fxa", "fxb", "fxc", "fxd"]: return "Lines " + str(ids)
	var slots: Array = Frames.of(w).map(func(f): return int(f.slot))
	if slots != [1, 2, 3, 4, 5, 6]: return "Frame slots " + str(slots)
	for st in w.stations:
		var line: String = st.get("line", "")
		var expected: int = {"": 0, "kottayam": 1, "fxa": 2, "fxb": 3, "fxc": 4, "fxd": 5}[line]
		if Frames.slot(st.s) != expected: return "%s at %.0f is not on slot %d" % [st.code, st.s, expected]
	# Cabins: in their host lines' order, with no platforms and never a call.
	var codes: Array = w.stations.map(func(s): return s.code)
	if codes.find("XC1") != codes.find("PRND") + 1 or codes.find("QLN") != codes.find("XC1") + 1: return "XC1 not between Paravur and Kollam"
	if codes.find("XC2") != codes.find("FA2") + 1 or codes.find("FA3") != codes.find("XC2") + 1: return "XC2 not between FA2 and FA3"
	for code in ["XC1", "XC2"]:
		var cabin := _st(w, code)
		if cabin.passenger_open or cabin.platform_tracks.size() != 2: return code + " is not a block station of two running lines"
		if preload("res://sim/platform_faces.gd").entries(cabin).size() != 0: return code + " has platform faces"
	if _st(w, "XC2").get("line", "") != "fxa" or _st(w, "XC1").has("line"): return "Cabins not on their host lines"
	# Two junctions chained on Paravur's R throat Down lane: the second beyond the first.
	var a: Dictionary = w.graph.nodes.PRND_AJ; var d: Dictionary = w.graph.nodes.PRND_DJ
	if not (d.chainage > a.chainage) or "PRND_DSTEM" not in a.edges: return "fxd's junction is not chained beyond fxa's"
	if w.graph.switches.PRND_AJ.reverse != "PRND_ALEAD" or w.graph.switches.PRND_DJ.reverse != "PRND_DLEAD": return "Junction points"
	# Terminus: buffers with a depot at FB2, a portal at FA3.
	if not w.graph.edges.has("FB2_END_D") or not w.graph.edges.has("FB2_DEPOT_RD_ROAD1"): return "FB2 buffer or depot missing"
	if not w.graph.edges.has("FA3_PORTAL_D") or not w.scenery.network_portals.has("FA3_PORTAL_U"): return "FA3 portal missing"
	if not w.signals.has("FB2_DEPOT_RD_ROAD1-X"): return "FB2 depot has no exit signal"
	# The split lane is on its own axis.
	if Frames.slot(w.graph.edges.FA1_FA2_U2.chainage_start) != 6 or Frames.slot(w.graph.edges.FA1_FA2_D0.chainage_start) != 2: return "Split lane not on slot 6"
	return true

func test_trains_can_be_routed_across_every_junction_both_ways():
	var w := world()
	var cases := [
		# fxa from Paravur's R throat (same sense).
		[_road(w, "PRND", "D"), 1, _road(w, "FA1", "D"), 1], [_road(w, "FA1", "U"), -1, _road(w, "PRND", "U"), -1],
		# fxb from Sasthankotta's L throat (reversed sense), single line.
		[_road(w, "STKT", "U"), -1, _road(w, "FB1", "D"), 1], [_road(w, "FB1", "D"), -1, _road(w, "STKT", "D"), 1],
		# fxd chained beyond fxa.
		[_road(w, "PRND", "D"), 1, _road(w, "FD1", "D"), 1], [_road(w, "FD1", "D"), -1, _road(w, "PRND", "U"), -1],
		# The chord: from Kollam northwards onto fxa beyond XC2 (only through the chord), and back.
		[_road(w, "QLN", "U"), -1, _road(w, "FA3", "D"), 1], [_road(w, "FA3", "U"), -1, _road(w, "QLN", "D"), 1],
		# The split lane: FA2 to FA1 on the Up lane.
		[_road(w, "FA2", "U"), -1, _road(w, "FA1", "U"), -1], [_road(w, "FA1", "D"), 1, _road(w, "FA2", "D"), 1]]
	for c in cases:
		if not is_finite(_reach(w, c[0], c[1], c[2], c[3])): return "No route %s (%d) to %s (%d)" % c
	var chord: float = _reach(w, _road(w, "QLN", "U"), -1, _road(w, "FA3", "D"), 1)
	var length: float = w.scenery.lines[3].length
	if chord < length or chord > length + 12000: return "Kollam to FA3 by the chord %.0f m" % chord
	# The split lane is longer than the line it leaves.
	var up: float = _reach(w, _road(w, "FA2", "U"), -1, _road(w, "FA1", "U"), -1)
	var down: float = _reach(w, _road(w, "FA1", "D"), 1, _road(w, "FA2", "D"), 1)
	if up < down + 30: return "Split lane %.0f m against %.0f m" % [up, down]
	return true

func test_neighbours_and_tracks_stay_on_their_own_line():
	var w := world()
	var expect := [["FA1", 1, "FA2"], ["FA1", -1, ""], ["FA3", 1, ""], ["XC2", -1, "FA2"], ["XC2", 1, "FA3"],
		["XC1", -1, "PRND"], ["XC1", 1, "QLN"], ["FB1", -1, ""], ["FB1", 1, "FB2"], ["FD1", -1, ""], ["TRTR", -1, ""], ["MVLK", 1, ""]]
	for e in expect:
		var n := Frames.neighbour(w, _st(w, e[0]), e[1])
		if n.get("code", "") != e[2]: return "neighbour(%s, %d) = %s" % [e[0], e[1], n.get("code", "")]
	var tracks := [["FB1", -1, 1], ["FB2", 1, 0], ["FA3", 1, 0], ["FA1", -1, 2], ["FD1", 1, 0], ["PRND", 1, 2], ["XC1", 1, 2], ["STKT", -1, 2]]
	for e in tracks:
		if Frames.tracks_beyond(w, _st(w, e[0]), e[1]) != e[2]: return "tracks_beyond(%s, %d) = %d" % [e[0], e[1], Frames.tracks_beyond(w, _st(w, e[0]), e[1])]
	return true

func _sample(rng: RandomNumberGenerator, frames: Array, k: int) -> float:
	if k == 0: return rng.randf_range(-190000.0, 277000.0)
	var f := Frames.frame_of_slot(frames, k)
	return float(f.base) + rng.randf_range(0.0, float(f.length))

func test_kottayam_frame_arithmetic_is_kept_to_the_bit():
	# The network's answers between the coast and the Kottayam line are the
	# four-number frame's, bit for bit, with further lines present.
	var frames: Array = Frames.of(world())
	var f: Dictionary = frames[0]
	var legacy := [{base = f.base, length = f.length, north = f.north, south = f.south}]
	var alone := [{base = f.base, length = f.length, north = f.north, south = f.south, slot = 1,
		net = Frames.network([{slot = 1, base = f.base, length = f.length, links = [{end = "start", slot = 0, s = f.north, out = -1.0}, {end = "end", slot = 0, s = f.south, out = -1.0}]}])}]
	var rng := RandomNumberGenerator.new(); rng.seed = 71
	for i in 20000:
		var x := _sample(rng, frames, rng.randi_range(0, 1)); var from := _sample(rng, frames, rng.randi_range(0, 1))
		var want := Frames.seen(legacy, x, from)
		if Frames.seen(frames, x, from) != want or Frames.seen(alone, x, from) != want: return "seen(%f, %f) differs" % [x, from]
		for d in [1, -1]:
			if Frames.sense(frames, x, from, d) != Frames.sense(legacy, x, from, d): return "sense(%f, %f) differs" % [x, from]
	# Same answers for the stations' own positions (KTYM from Ernakulam, Kollam).
	var w := world()
	for pair in [["KTYM", "ERS"], ["KTYM", "QLN"], ["KYJ", "KTYM"], ["CLT", "KTYM"], ["ALLP", "TRVL"]]:
		var x: float = _st(w, pair[0]).s; var from: float = _st(w, pair[1]).s
		if Frames.seen(frames, x, from) != Frames.seen(legacy, x, from): return "%s from %s" % pair
	return true

func test_frames_round_trip_and_close_the_triangle():
	var w := world()
	var frames: Array = Frames.of(w)
	var rng := RandomNumberGenerator.new(); rng.seed = 94
	for i in 5000:
		var kx := rng.randi_range(0, 6); var kf := rng.randi_range(0, 6)
		var x := _sample(rng, frames, kx); var from := _sample(rng, frames, kf)
		for d in [1, -1]:
			if Frames.sense(frames, from, x, Frames.sense(frames, x, from, d)) != d: return "sense round trip %f %f" % [x, from]
		# Unfolded: moving deeper into x's axis moves the seen position by sense.
		var step := 1.0
		var a := Frames.seen(frames, x, from); var b := Frames.seen(frames, x + step, from)
		if kx != kf and kx > 0 and not is_equal_approx(absf(b - a), step) and absf(absf(b - a) - step) > 1e-6: return "seen not unfolded at %f from %f" % [x, from]
		# Positions on one side see every axis alike.
		var other := _sample(rng, frames, kf)
		if Frames.side(frames, other) == Frames.side(frames, from) and Frames.seen(frames, x, other) != Frames.seen(frames, x, from): return "side() is not what seen reads of %f / %f" % [from, other]
	# The chord: from its two junction points the distances to a point on it add
	# up to its length.
	var chord: Dictionary = w.scenery.lines[3]
	var c1: float = chord.junctions[0].other_s; var c2: float = chord.junctions[1].other_s
	for i in 200:
		var y: float = chord.base + rng.randf_range(0.0, chord.length)
		var d1 := absf(Frames.seen(frames, y, c1) - c1); var d2 := absf(Frames.seen(frames, y, c2) - c2)
		if absf(d1 + d2 - chord.length) > 1e-6: return "Chord %.1f + %.1f against %.1f" % [d1, d2, chord.length]
	# Two links: fxb seen from fxd runs through the coast between their junctions.
	var fxb: Dictionary = w.scenery.lines[2]; var fxd: Dictionary = w.scenery.lines[4]
	var x: float = fxb.base + 4000.0
	var seen := Frames.seen(frames, x, fxd.base + 1000.0)
	var expected: float = fxd.base - (absf(fxd.junctions[0].other_s - fxb.junctions[0].other_s) + 4000.0)
	if absf(seen - expected) > 1e-6: return "fxb from fxd %.1f against %.1f" % [seen, expected]
	# Distances through junctions agree with the track.
	for c in [["FA2", "PRND", _road(w, "PRND", "D"), 1, _road(w, "FA2", "D"), 1], ["FB2", "STKT", _road(w, "STKT", "U"), -1, _road(w, "FB2", "D"), 1]]:
		var from: float = _st(w, c[1]).s
		var ahead: float = (Frames.seen(frames, _st(w, c[0]).s, from) - from) * c[3]
		var real := _reach(w, c[2], c[3], c[4], c[5])
		if absf(ahead - real) > 1500: return "%s to %s %.0f m against %.0f m of track" % [c[1], c[0], ahead, real]
	return true

func test_native_frames_agree_with_the_script():
	if not preload("res://sim/native_core.gd").available(): return "The native core is not built"
	var w := world()
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var f: Dictionary = Frames.of(w)[0]
	for frames in [Frames.of(w), [{base = f.base, length = f.length, north = f.north, south = f.south}], []]:
		var track = ClassDB.instantiate("RailTrack")
		var xs := PackedFloat64Array()
		var rows := PackedFloat64Array()
		var offsets := PackedInt32Array([0])
		for i in 400:
			var x := _sample(rng, Frames.of(w), rng.randi_range(0, 6) if frames.size() > 1 else rng.randi_range(0, 1))
			xs.append(x)
			rows.append_array(PackedFloat64Array([x, x, 1.0, 200.0, 0.0, 30.0, .5, -1.0]))
			offsets.append(0)
		track.set_arrivals(rows, offsets, PackedFloat64Array(), PackedFloat64Array(), Frames.packed(frames))
		for j in 50:
			var from := _sample(rng, Frames.of(w), rng.randi_range(0, 6) if frames.size() > 1 else rng.randi_range(0, 1))
			var out: PackedFloat64Array = track.arrivals(from, from)
			for i in xs.size():
				if out[xs.size() + i] != Frames.seen(frames, xs[i], from): return "native %f against %f (x %f from %f)" % [out[xs.size() + i], Frames.seen(frames, xs[i], from), xs[i], from]
	return true

## A service calling at `calls` ([code, direction]), as Kerala.build_traffic makes them.
func _service(w: RailWorld, id: String, calls: Array, departure: String) -> Train:
	var t := Train.new(id, 1)
	Stock.configure(t, "vb8", "")
	var stops := []
	for i in calls.size():
		var st := _st(w, calls[i][0])
		var block := ""
		for candidate: String in st.platform_tracks:
			if st.platform_details[candidate].get("storage", false) or not w.graph.allows(candidate, calls[i][1]): continue
			if st.platform_details[candidate].platform_width <= 0 and not st.get("cabin", false): continue
			var goal := {block = candidate, direction = calls[i][1], s = preload("res://sim/berth_clearance.gd").marker(w, t, candidate, calls[i][1])}
			if not stops.is_empty() and is_inf(w._stop_distance(stops[-1].block, stops[-1].direction, stops[-1].position_m, goal, [])): continue
			block = candidate; break
		assert(not block.is_empty(), "No road at " + st.code)
		stops.append({name = st.name, block = block, direction = calls[i][1], minutes_from_origin = 12.0 * i, dwell_minutes = 0.5,
			position_m = preload("res://sim/berth_clearance.gd").marker(w, t, block, calls[i][1])})
	t.path = [{edge = stops[0].block, dir = calls[0][1]}]
	w.trains[id] = t
	var result := w.set_timetable(id, {name = id, departure = departure, day = 1, stops = stops})
	assert(result.ok, str(result))
	w.place_train(t, stops[0].block, stops[0].position_m, calls[0][1])
	t.automatic = true
	t.controller = -1.0
	return t

func test_trains_run_across_the_junctions():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	var w := fixture(false)
	var runs := {
		A = [["PRND", 1], ["FA1", 1]], B = [["STKT", -1], ["FB1", 1]], C = [["QLN", -1], ["FA3", 1]],
		D = [["FD1", -1], ["PRND", -1]], S = [["FA2", -1], ["FA1", -1]], E = [["FB2", -1], ["STKT", 1]]}
	for id in runs: _service(w, id, runs[id], "08:00")
	w.dispatcher().enabled = true
	var seen := {}
	for i in 30 * 60 * 30:
		w.step(1.0 / 30.0)
		for id in runs:
			seen[id] = seen.get(id, {})
			for part in w.trains[id].path: seen[id][part.edge] = true
		if runs.keys().all(func(id): return w.trains[id].service_complete): break
	var must := {A = "PRND_ALEAD", B = "STKT_BLEAD", C = "XC1_CLEAD", D = "PRND_DLEAD", S = "FA1_FA2_U2", E = "STKT_BLEAD"}
	for id in runs:
		if not seen[id].has(must[id]): return "%s never ran over %s (%s, at %s, %.0f s)" % [id, must[id], w.trains[id].status, w.trains[id].path[0].edge, w.time]
		if not w.trains[id].service_complete: return "%s did not finish: %s" % [id, w.trains[id].status]
	if not seen.C.has("XC2_CLEAD"): return "C never reached XC2"
	return true

func test_maps_keep_every_line_on_its_own_axis():
	var w := world()
	var frames: Array = Frames.of(w)
	# Schematic strips: each line after the one before, none overlapping.
	var coast_end := 278048.0
	var previous := coast_end
	for f: Dictionary in frames:
		if f.has("split"): continue # drawn on its host line's strip (test_split_frames.gd)
		var a := Frames.strip(frames, coast_end, float(f.base)); var b := Frames.strip(frames, coast_end, float(f.base) + float(f.length))
		if a < previous + Frames.STRIP_GAP - 1e-6 or b <= a: return "Strip of slot %d at %.0f-%.0f" % [f.slot, a, b]
		if not is_equal_approx(a, Frames.strip_start(frames, coast_end, int(f.slot))): return "strip_start of slot %d" % f.slot
		previous = b
	if not is_equal_approx(previous, Frames.strip_end(frames, coast_end)): return "strip_end"
	# Kilometre posts per line.
	if not is_equal_approx(Frames.km(w.scenery, _st(w, "FA2").s), 9.0): return "FA2 at km %.2f" % Frames.km(w.scenery, _st(w, "FA2").s)
	# Look-ahead along a line stays on its axis.
	var edge: Dictionary = w.graph.edges[_road(w, "FA1", "D")]
	var ahead: Array = preload("res://game/stream_lookahead.gd").points(w.scenery.route, edge, 0.0, 1, 4000.0)
	if ahead.size() < 5: return "Look-ahead stopped after %d points" % ahead.size()
	var from: Vector3 = w.graph.position(_road(w, "FA1", "D"), 0.0)
	if ahead[-1].distance_to(from) > 4500.0 or ahead[-1].distance_to(from) < 3000.0: return "Look-ahead left fxa"
	# Scenery data: every axis sampled on its own, the lines' own roots listed.
	Kerala.test_lines = FIXTURE
	var data = preload("res://game/geographic_data.gd").new(w.scenery.route)
	Kerala.test_lines = []
	if data.axis_ranges.size() != 7: return "Scenery axes %d" % data.axis_ranges.size()
	if "res://data/routes/kerala_fxa/" not in data.scenery_roots: return "Roots " + str(data.scenery_roots)
	for segment in data.segments:
		if segment.has("end_s") and Frames.slot(segment.s) != Frames.slot(segment.end_s): return "A scenery segment joins two axes at %.0f" % segment.s
	return true
