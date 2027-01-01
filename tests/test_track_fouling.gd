extends RefCounted
## Where two trains on neighbouring tracks would touch (sim/track_fouling.gd): the one list the
## interlocking, the planner and the map's check read.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_suburban_emu_runs_only_where_the_list_for_wide_trains_is"]
const Fouling := preload("res://sim/track_fouling.gd")
const Spacing := preload("res://tools/track_spacing.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Maps := preload("res://tests/test_mapped_loops.gd")

class Said:
	var wrong := PackedStringArray()
	func check(right: bool, words: String) -> void:
		if not right: wrong.append(words)
	func said(): return true if wrong.is_empty() else "%d: %s" % [wrong.size(), "; ".join(wrong.slice(0, 5))]

static func _graph(tracks: Array) -> TrackGraph:
	var g := TrackGraph.new()
	for t: Array in tracks:
		for end in [[t[1], t[3][0]], [t[2], t[3][-1]]]:
			if not g.nodes.has(end[0]): g.add_node(end[0], end[1])
		g.add_edge(t[0], t[1], t[2], t[3].slice(1, -1))
	return g

## Two tracks that cross on the level without points: one row, with the metres on both about the crossing.
func test_a_crossing_without_points_is_one_row():
	var t := Said.new()
	var g := _graph([["A", "a", "b", [Vector3(0, 0, 0), Vector3(400, 0, 0)]], ["B", "c", "d", [Vector3(100, 0, -20), Vector3(300, 0, 20)]]])
	var rows := Fouling.measure(g)
	t.check(rows.size() == 1, "one row: %s" % [rows])
	if rows.size() != 1: return t.said()
	var r: Dictionary = rows[0]
	t.check(r.a == "A" and r.b == "B" and r.apart < .6, "%s" % r)
	# 3.59 m apart at 18 m from the crossing, the line rising 1 in 5.
	t.check(r.a0 > 170 and r.a0 < 181 and r.a1 > 219 and r.a1 < 230, "along A %.1f-%.1f" % [r.a0, r.a1])
	t.check(r.b0 > 70 and r.b0 < 83 and r.b1 > 121 and r.b1 < 134, "along B %.1f-%.1f" % [r.b0, r.b1])
	return t.said()

## A flyover, and two tracks with room between them, are not in it; two that come close twice are two rows.
func test_room_beside_and_above_counts():
	var t := Said.new()
	var a := ["A", "a", "b", [Vector3(0, 0, 0), Vector3(400, 0, 0)]]
	t.check(Fouling.measure(_graph([a, ["B", "c", "d", [Vector3(100, 7, -20), Vector3(300, 7, 20)]]])).is_empty(), "a flyover")
	t.check(Fouling.measure(_graph([a, ["B", "c", "d", [Vector3(0, 0, 4.0), Vector3(400, 0, 4.0)]]])).is_empty(), "4.0 m apart")
	var beside := Fouling.measure(_graph([a, ["B", "c", "d", [Vector3(0, 0, 3.4), Vector3(400, 0, 3.4)]]]))
	t.check(beside.size() == 1 and beside[0].a0 == 0.0 and beside[0].a1 >= 400.0 and beside[0].b1 >= 400.0, "3.4 m apart all along: %s" % [beside])
	var twice := Fouling.measure(_graph([a, ["B", "c", "d", [Vector3(0, 0, 3), Vector3(150, 0, 8), Vector3(250, 0, 8), Vector3(400, 0, 3)]]]))
	t.check(twice.size() == 2 and twice[0].a1 < 60 and twice[1].a0 > 340, "twice: %s" % [twice])
	return t.said()

## Two roads from the same points are the points' affair as far as their fouling distance, and no further.
func test_points_cover_only_their_own_distance():
	var t := Said.new()
	var g := _graph([["S", "s", "p", [Vector3(-200, 0, 0), Vector3(0, 0, 0)]], ["A", "p", "b", [Vector3(0, 0, 0), Vector3(400, 0, 0)]], ["B", "p", "d", [Vector3(0, 0, 0), Vector3(400, 0, 16)]]])
	g.add_switch("p", "S", "A", "B")
	g.switches.p.clearance = 120.0
	t.check(Fouling.measure(g).is_empty(), "3.59 m apart by 90 m: %s" % [Fouling.measure(g)])
	g.switches.p.clearance = 50.0
	var rows := Fouling.measure(g)
	t.check(rows.size() == 1 and rows[0].a0 >= 40 and rows[0].a0 <= 50 and rows[0].a1 > 88, "from the points' distance on: %s" % [rows])
	return t.said()

## On the real railway the list holds every place the slow search of the map's check finds, and the body's width is the drawn one.
func test_the_list_misses_nothing_on_the_railway():
	var t := Said.new()
	t.check(absf(Spacing.half_width() - Fouling.HALF) < .001, "half the widest body %.3f" % Spacing.half_width())
	var g = Maps.world(true).graph
	var rows := Fouling.measure(g); var by := {}
	for r: Dictionary in rows:
		t.check(r.a < r.b and r.a0 < r.a1 and r.b0 < r.b1 and r.a1 <= g.edges[r.a].length + .11 and r.b1 <= g.edges[r.b].length + .11, "%s" % r)
		by.get_or_add(r.a + "|" + r.b, []).append(r)
	for p: Dictionary in Spacing.measure(g, 0.0).pairs:
		var s: float = p.s if p.a < p.b else p.t; var u: float = p.t if p.a < p.b else p.s
		var found: Array = by.get(p.a + "|" + p.b if p.a < p.b else p.b + "|" + p.a, [])
		t.check(found.any(func(r): return s >= r.a0 - .01 and s <= r.a1 + .01 and u >= r.b0 - .01 and u <= r.b1 + .01) or _by_the_next(g, by, p), "%s %.0f / %s %.0f is not in the list" % [p.a, p.s, p.b, p.t])
	# What is stored beside the map is of this railway: run tools/build_track_fouling.gd again after a change of the tracks.
	var stored = Fouling._stored(Fouling.key(g))
	t.check(stored != null, "the stored list is of another railway: run tools/build_track_fouling.gd")
	if stored != null: t.check(JSON.stringify(stored) == JSON.stringify(JSON.parse_string(JSON.stringify(rows))), "the stored list differs from the railway's")
	return t.said()

## The slow search takes two places up to 2.75 m past each other along the track as side by side, the list 1.4 m. Where a track ends
## just short of the other (Villupuram's VM_TM4_2, 2.8 m before roads 1 and 5 begin) they are not beside each other: the next track
## is, whichever way the points lie, and has to be in the list with the other or to share points with it. A train at the end of the
## one is on the next as well, or has its route over it (tests/test_chennai_line.gd tries it with trains).
static func _by_the_next(g, by: Dictionary, p: Dictionary) -> bool:
	for q in [[p.a, p.s, p.b, p.t], [p.b, p.t, p.a, p.s]]:
		var e: Dictionary = g.edges[q[0]]
		if q[1] > .01 and e.length - q[1] > .01: continue
		var node: String = e.a if q[1] <= .01 else e.b
		var next: Array = g.nodes[node].edges.filter(func(id): return id != q[0])
		# (Over points a leg leads to the trunk alone, not to the other leg.)
		if g.switches.has(node) and q[0] != g.switches[node].trunk: next = [g.switches[node].trunk]
		if not next.is_empty() and next.all(func(id):
			var s: float = 0.0 if g.edges[id].a == node else g.edges[id].length
			if Fouling._held(g, g.edges[id], s, g.edges[q[2]], q[3]): return true
			return by.get(id + "|" + q[2] if id < q[2] else q[2] + "|" + id, []).any(func(r):
				var first: bool = r.a == id
				return s >= (r.a0 if first else r.b0) - .01 and s <= (r.a1 if first else r.b1) + .01 and q[3] >= (r.b0 if first else r.a0) - .01 and q[3] <= (r.b1 if first else r.a1) + .01)): return true
	return false

## Two roads of a station that foul each other along a train's length: the interlocking's net would close
## one of them for good. These are laid so today and have to be moved apart; the list may only grow shorter.
const TOO_CLOSE := []
## The same on the line to Chennai, with its switch on (docs/chennai/map.md). Three pairs run together before their common points
## for more than 100 m, and no train stands there: the signals of both roads lie before that place (tests/test_chennai_line.gd,
## test_trains_stand_and_wait_clear_of_every_other_track). The fourth is so on the map: Tiruchchirappalli's road 1, without a
## platform, joins road 7 beside platform 1; the two take one train between them, and the dispatcher counts them as one road.
const TOO_CLOSE_TO_CHENNAI := ["MS_P2/MS_P3", "OLA_P2/OLA_P4", "PUG_P1/PUG_P4", "TPJ_P1/TPJ_P7"]
func test_no_more_station_roads_lie_too_close():
	var t := Said.new()
	var found := {}; var g = Maps.world(true).graph
	var known: Array = TOO_CLOSE + (TOO_CLOSE_TO_CHENNAI if g.edges.has("MS_P2") else [])
	for r: Dictionary in Fouling.roads_too_close(Fouling.measure(g)): found[r.a + "/" + r.b] = r.apart
	for pair: String in found: t.check(pair in known, "%s are %.2f m apart" % [pair, found[pair]])
	for pair: String in known: t.check(found.has(pair), "%s are mended: take them off this list" % pair)
	return t.said()

## A suburban EMU (3.66 m) may be in a timetable only where the railway has the second list of close tracks, the one for wide
## trains. It comes with the line into Chennai.
static func _emu_without_its_list(text: String, w: RailWorld) -> bool:
	return RegEx.create_from_string("\"stock\"\\s*:\\s*\"emu(_chn)?\"").search(text) != null and not w._fouls.has("wide")

func test_a_suburban_emu_runs_only_where_the_list_for_wide_trains_is():
	var t := Said.new()
	var bare: RailWorld = Kerala.build(true)
	Kerala.todays_railway(false)
	var shipped: RailWorld = Kerala.build(true)
	Kerala.todays_railway()
	for path in ["res://art/timetables/kerala-round-the-clock.json"]:
		var text := FileAccess.get_file_as_string(path)
		t.check(text.contains("\"stock\"") and not _emu_without_its_list(text, shipped), path)
	for stock in ["emu", "emu_chn"]: t.check(_emu_without_its_list("{\"stock\": \"%s\"}" % stock, bare) != bare._fouls.has("wide"), stock)
	return t.said()
