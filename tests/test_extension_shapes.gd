extends RefCounted
## Stage A of the Palakkad-Nagercoil extension (docs/extension-plan.md) needs shapes the
## built lines do not have: a line on the coast's last station's other throat (Nagercoil
## Jn: line A at the L throat, the coast's portal at the R end), a chord between a cabin on
## the coast and a cabin on that line before its first station (the Nagercoil bypass), stub
## lines from a further line's stations ending in portals (single-line stations at the far
## end), two stubs chained on one throat lane (Dindigul's north throat), a stub leaving a
## station's other throat against the line's chainage (Madurai's south end), and a branch
## on plain line of a further line (Virudhunagar's). Synthetic lines in tests/fixtures/lines/
## (made by make_stage_a_fixture.mjs) hang off Nagercoil Jn that way; this checks the
## schema builds them, routes trains over every junction both ways, names a portal for
## each, and what the frames make of the small ring the bypass closes.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Boundary := preload("res://sim/boundary_services.gd")
const FIXTURE := ["res://tests/fixtures/lines/fsa.json", "res://tests/fixtures/lines/fsb.json",
	"res://tests/fixtures/lines/fsc.json", "res://tests/fixtures/lines/fsd.json",
	"res://tests/fixtures/lines/fse.json", "res://tests/fixtures/lines/fsf.json"]
static var _world: RailWorld

func world() -> RailWorld:
	if _world == null:
		Kerala.test_lines = FIXTURE
		_world = Kerala.build(true)
		Kerala.test_lines = []
	return _world

func _st(w: RailWorld, code: String) -> Dictionary:
	return Frames.by_code(w, code)

func _road(w: RailWorld, code: String, lane: String) -> String:
	var st := _st(w, code)
	for road: String in st.platform_tracks:
		if st.platform_details[road].lane == lane and not st.platform_details[road].get("storage", false): return road
	return st.platform_tracks[0]

func _reach(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> float:
	return w._stop_distance(from, from_dir, w.graph.edges[from].length * .5, {block=to, direction=to_dir, s=w.graph.edges[to].length * .5}, [])

func test_stage_a_shapes_build_on_their_own_axes():
	var w := world()
	var ids: Array = w.scenery.lines.map(func(l): return l.id)
	if ids != ["kottayam", "fsa", "fsb", "fsc", "fsd", "fse", "fsf"]: return "Lines " + str(ids)
	var codes: Array = w.stations.map(func(s): return s.code)
	# The coast cabin stands between Nagercoil Town and Nagercoil Jn, which is still the
	# coast's last station; the line's cabin stands before its first station.
	if codes.find("SB1") != codes.find("NJT") + 1 or codes.find("NCJ") != codes.find("SB1") + 1: return "SB1 not between NJT and NCJ"
	if codes.find("SA1") != codes.find("SB2") + 1 or _st(w, "SB2").get("line", "") != "fsa": return "SB2 not before SA1 on fsa"
	for code in ["SB1", "SB2"]:
		var cabin := _st(w, code)
		if cabin.passenger_open or cabin.platform_tracks.size() != 2: return code + " is not a block station of two running lines"
	# Junction points: Nagercoil's L throat (line A), Dindigul-like chained stubs on SA1's R
	# throat, a stub off SA2's L throat, a plain-line branch, both ends of the chord.
	for j in [["NCJ_AJ", "NCJ_ALEAD"], ["SA1_CJ", "SA1_CLEAD"], ["SA1_DJ", "SA1_DLEAD"], ["SA2_EJ", "SA2_ELEAD"], ["SA1_FJ", "SA1_FLEAD"], ["SB1_BJ", "SB1_BLEAD"], ["SB2_BJ", "SB2_BLEAD"]]:
		if not w.graph.switches.has(j[0]) or w.graph.switches[j[0]].reverse != j[1]: return "Junction %s: %s" % [j[0], str(w.graph.switches.get(j[0], {}))]
	if not (w.graph.nodes.SA1_DJ.chainage > w.graph.nodes.SA1_CJ.chainage) or "SA1_DSTEM" not in w.graph.nodes.SA1_CJ.edges: return "fsd's junction is not chained beyond fsc's"
	# Nagercoil keeps its stabling and its portal beyond the R throat.
	if not w.depots.keys().any(func(r): return str(r).begins_with("NCJ_DEPOT_RD")): return "NCJ lost its RD stabling"
	return true

func test_every_line_end_without_a_junction_is_a_portal():
	var w := world()
	var portals := Boundary.portals(w)
	for code in ["CLT", "NCJ", "SA2", "SC1", "SD1", "SE1", "SF1"]:
		for lane in ["D", "U"]:
			var road: String = "%s_PORTAL_%s" % [code, lane]
			if not portals.has(road): return "No portal road " + road
			var p: Dictionary = portals[road]
			if p.station != code: return "%s names %s" % [road, p.station]
			# The exit runs away from the station, the entry towards it.
			var e: Dictionary = w.graph.edges[road]
			var away: float = (float(w.graph.nodes[e.b].chainage) - float(w.graph.nodes[e.a].chainage)) * float(p.direction)
			var outward: float = float(w.graph.nodes[e.a].chainage + w.graph.nodes[e.b].chainage) * .5 - float(_st(w, code).s)
			if (away * outward > 0.0) != (p.kind == "exit"): return "%s is an %s running the wrong way" % [road, p.kind]
	return true

func test_trains_can_be_routed_across_every_shape_both_ways():
	var w := world()
	var cases := [
		# Line A at Nagercoil's L throat: out of NCJ towards Nagercoil Town onto the line, and back.
		[_road(w, "NCJ", "U"), -1, _road(w, "SA1", "D"), 1], [_road(w, "SA1", "U"), -1, _road(w, "NCJ", "D"), 1],
		# The coast runs on past both junctions.
		[_road(w, "NJT", "D"), 1, _road(w, "NCJ", "D"), 1], [_road(w, "NCJ", "U"), -1, _road(w, "NJT", "U"), -1],
		# The bypass: Nagercoil Town to line A and back without Nagercoil Jn.
		[_road(w, "NJT", "D"), 1, _road(w, "SA1", "D"), 1], [_road(w, "SA1", "U"), -1, _road(w, "NJT", "U"), -1],
		# Stubs to their stations and portals, and in from them.
		[_road(w, "SA1", "D"), 1, _road(w, "SC1", "D"), 1], [_road(w, "SC1", "U"), -1, _road(w, "SA1", "U"), -1],
		[_road(w, "SA1", "D"), 1, _road(w, "SD1", "D"), 1], [_road(w, "SD1", "U"), -1, _road(w, "SA1", "U"), -1],
		[_road(w, "SA2", "U"), -1, _road(w, "SE1", "D"), 1], [_road(w, "SE1", "U"), -1, _road(w, "SA2", "D"), 1],
		[_road(w, "SA1", "D"), 1, _road(w, "SF1", "D"), 1], [_road(w, "SF1", "U"), -1, _road(w, "SA1", "U"), -1]]
	for c in cases:
		if not is_finite(_reach(w, c[0], c[1], c[2], c[3])): return "No route %s (%d) to %s (%d)" % c
	var portals := Boundary.portals(w)
	for code in ["SA2", "SC1", "SD1", "SE1", "SF1"]:
		var exit: String = code + "_PORTAL_D"; var entry: String = code + "_PORTAL_U"
		if not is_finite(_reach(w, _road(w, code, "D"), 1, exit, int(portals[exit].direction))): return "No way out through " + exit
		if not is_finite(_reach(w, entry, int(portals[entry].direction), _road(w, code, "U"), -1)): return "No way in through " + entry
	# Through the bypass the run to line A is shorter than by reversing at Nagercoil Jn.
	var bypass: float = _reach(w, _road(w, "NJT", "D"), 1, _road(w, "SA1", "D"), 1)
	var via: float = _reach(w, _road(w, "NJT", "D"), 1, _road(w, "NCJ", "D"), 1) + _reach(w, _road(w, "NCJ", "U"), -1, _road(w, "SA1", "D"), 1)
	if bypass >= via: return "Bypass %.0f m against %.0f m by Nagercoil Jn" % [bypass, via]
	return true

func test_neighbours_and_tracks_stay_on_their_own_line():
	var w := world()
	for e in [["SA1", -1, "SB2"], ["SB2", -1, ""], ["SA2", 1, ""], ["SB1", -1, "NJT"], ["SB1", 1, "NCJ"], ["NCJ", 1, ""], ["SC1", -1, ""], ["SE1", 1, ""]]:
		var n := Frames.neighbour(w, _st(w, e[0]), e[1])
		if n.get("code", "") != e[2]: return "neighbour(%s, %d) = %s" % [e[0], e[1], n.get("code", "")]
	for e in [["SC1", 1, 0], ["SC1", -1, 1], ["SA2", 1, 0], ["SB1", 1, 2], ["NCJ", -1, 2]]:
		if Frames.tracks_beyond(w, _st(w, e[0]), e[1]) != e[2]: return "tracks_beyond(%s, %d) = %d" % [e[0], e[1], Frames.tracks_beyond(w, _st(w, e[0]), e[1])]
	return true

## The bypass closes a small ring of three axes (coast, line A, chord), as the Shoranur
## chord does. Every pair is one link apart, so the frames see each axis through the
## direct link: positions on line A from the coast through line A's own junction at
## Nagercoil Jn's L throat. For a train that runs Nagercoil Town -> bypass -> line A,
## line A's positions are therefore folded onto the coast behind it (line A leaves the L
## throat towards Nagercoil Town). This pins that behaviour, so a change to the ring rule
## (docs/extension-plan.md, Stage B) is a decision, not an accident.
## The bypass makes a ring of the coast, line A and the chord. A train at Nagercoil Town takes
## the chord onto line A, so line A lies ahead of it; line A's own junction is at Nagercoil
## Jn's far end, facing the other way (seen through it, line A was folded back behind the train).
func test_the_bypass_ring_is_seen_the_way_a_train_runs():
	var w := world()
	var frames: Array = Frames.of(w)
	var fsa: Dictionary = w.scenery.lines[1]; var chord: Dictionary = w.scenery.lines[2]
	var junction: float = fsa.junctions[0].other_s
	var njt: float = _st(w, "NJT").s; var sa1: float = _st(w, "SA1").s
	var seen := Frames.seen(frames, sa1, njt)
	var along: float = sa1 - float(fsa.base)
	var c1: float = chord.junctions[0].other_s; var c2: float = chord.junctions[1].other_s
	var by_chord: float = c1 + chord.length + (sa1 - c2)
	if absf(seen - by_chord) > 1e-6: return "SA1 from NJT %.1f against %.1f" % [seen, by_chord]
	var track := _reach(w, _road(w, "NJT", "D"), 1, _road(w, "SA1", "D"), 1)
	if absf(seen - njt - track) > 1500.0: return "SA1 from NJT %.0f ahead, %.0f by the track" % [seen - njt, track]
	# From Nagercoil Jn it is seen through line A's own junction.
	var ncj: float = _st(w, "NCJ").s
	if absf(Frames.seen(frames, sa1, ncj) - (junction - along)) > 1e-6: return "SA1 from NCJ %.1f" % Frames.seen(frames, sa1, ncj)
	# The chord is seen from both its ends through its own junctions, adding up to its length.
	for k in 50:
		var y: float = chord.base + chord.length * k / 49.0
		var d1 := absf(Frames.seen(frames, y, c1) - c1); var d2 := absf(Frames.seen(frames, y, c2) - c2)
		if absf(d1 + d2 - chord.length) > 1e-6: return "Chord %.1f + %.1f against %.1f" % [d1, d2, chord.length]
	# Stubs beyond line A are seen through the chord as well.
	var sc1: float = _st(w, "SC1").s
	var stub: Dictionary = w.scenery.lines[3]
	var want: float = by_chord + (stub.junctions[0].other_s - sa1) + (sc1 - float(stub.base))
	if absf(Frames.seen(frames, sc1, njt) - want) > 1e-6: return "SC1 from NJT %.1f against %.1f" % [Frames.seen(frames, sc1, njt), want]
	return true

## The day's planner names portals "@N", "@S", "@C" (the coast's ends and Coimbatore) and,
## for any further line that ends in a portal, "@<station>" read from the layout. The three
## old names give what they gave; on today's railway "@<station>" agrees with them.
func test_the_planner_finds_every_portal_by_its_station():
	const Overtakes := preload("res://tools/timetables/kerala_overtakes.gd")
	var w := world()
	for c in [["@S", ["NCJ", 1]], ["@NCJ", ["NCJ", 1]], ["@N", ["CLT", -1]], ["@CLT", ["CLT", -1]], ["@SA2", ["SA2", 1]],
			["@SC1", ["SC1", 1]], ["@SD1", ["SD1", 1]], ["@SE1", ["SE1", 1]], ["@SF1", ["SF1", 1]], ["@SA1", []], ["@XYZ", []]]:
		if Overtakes.portal_of(w, c[0]) != c[1]: return "%s gives %s, not %s" % [c[0], str(Overtakes.portal_of(w, c[0])), str(c[1])]
	Kerala.todays_railway(false)
	var real := Kerala.build(true)
	Kerala.todays_railway()
	for token in Overtakes.PORTALS:
		var p: Array = Overtakes.PORTALS[token]
		if Overtakes.portal_of(real, "@" + str(p[0])) != p: return "%s is %s on the railway, not %s" % [token, str(Overtakes.portal_of(real, "@" + str(p[0]))), str(p)]
	return true

## A depot station along a further line (`depots` in its file: Madurai and Tirunelveli on
## line A): stabling fans at the ends that have no junction, exit signals on the groups given.
func test_a_depot_station_along_a_further_line():
	var w := world()
	var groups := {}
	for road: String in w.depots:
		if road.begins_with("SA1_DEPOT_"): groups[road.get_slice("_ROAD", 0).trim_prefix("SA1_DEPOT_")] = true
	# SA1's R throat Down lane carries the two stubs' junctions: no fan there.
	if groups.keys().size() != 3 or groups.has("RD"): return "SA1 stabling groups " + str(groups.keys())
	for road: String in w.depots:
		if not road.begins_with("SA1_DEPOT_"): continue
		var group: String = road.get_slice("_ROAD", 0).trim_prefix("SA1_DEPOT_")
		if w.signals.has(road + "-X") != (group in ["LD", "RU"]): return "Exit signal on %s: %s" % [road, str(w.signals.has(road + "-X"))]
	# A stabled rake reaches SA1's platforms and leaves for line A's portal.
	if not is_finite(_reach(w, "SA1_DEPOT_LD_ROAD1", 1, _road(w, "SA1", "D"), 1)): return "No way from the depot to SA1"
	if w.depots.keys().any(func(r): return str(r).begins_with("SA2_DEPOT_")): return "SA2 is not a depot station"
	return true
