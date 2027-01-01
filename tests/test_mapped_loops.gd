extends RefCounted
## The passing loops laid from the map (docs/whole-map/loops.md; tools/maps/station_loops.py):
## every station file of the switch `mapped_loops` is built as it says, every road of it is
## reached from and leads out to both sides, its platforms hold a full-length train, the
## switch leaves everything else alone, and a train calling on a loop is passed on the main.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Frames := preload("res://sim/line_frames.gd")
const Trial := preload("res://sim/trial_services.gd")
const FOLDER := "res://data/routes/kerala_coast/station_overrides/"
## The longest train of the railway (24 coaches and engine), metres.
const LONGEST := 565.0
## Loops too short for it in reality as well (Ollur's Up loop: 655 m between its turnouts;
## Aluva's two outer Up loops: 880 m with a turnout into the next one at each end).
const SHORT := ["OLR_P3", "AWY_P4", "AWY_P5"]
static var _worlds := {}
static var _files := []

static func world(loops: bool) -> RailWorld:
	if not _worlds.has(loops):
		Kerala.todays_railway(false)
		Kerala.mapped_loops = loops
		if not loops: Kerala.chennai_line = false # (that railway is older than the line into Chennai)
		_worlds[loops] = Kerala.build(true)
		Kerala.todays_railway()
	return _worlds[loops]

## The same without the line into Chennai, whose own near roads and crossing alignments tests/test_chennai_line.gd knows by name.
static func without_chennai() -> RailWorld:
	if not _worlds.has("without Chennai"):
		Kerala.todays_railway(false); Kerala.chennai_line = false
		_worlds["without Chennai"] = Kerala.build(true)
		Kerala.todays_railway()
	return _worlds["without Chennai"]

static func files() -> Array:
	if _files.is_empty():
		for name in DirAccess.get_files_at(FOLDER):
			if not name.ends_with(".json"): continue
			var o = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + name))
			if o is Dictionary and "mapped_loops" in o.get("applies_with", []): _files.append(o)
	return _files

func test_todays_railway_has_no_mapped_loops():
	Kerala.todays_railway()
	if Kerala.mapped_loops: return "todays_railway() leaves the switch on"
	Kerala.todays_railway(false)
	var on: bool = Kerala.mapped_loops
	Kerala.todays_railway()
	return true if on else "the switch is off with the further lines on"

func test_every_station_is_laid_as_its_file_says():
	if files().size() < 8: return "only %d station files" % files().size()
	var w := world(true)
	for o: Dictionary in files():
		var st := Frames.by_code(w, o.code)
		if st.through_halt: return "%s is still a halt" % o.code
		if st.platform_tracks.size() != o.roads.size(): return "%s has %d roads, its file %d" % [o.code, st.platform_tracks.size(), o.roads.size()]
		for r: Dictionary in o.roads:
			var id := "%s_P%d" % [o.code, int(r.road)]
			if not w.graph.edges.has(id): return "no road " + id
			var d: Dictionary = st.platform_details[id]
			if d.lane != r.lane or absf(float(d.offset) - float(r.offset)) > .01: return "%s is on lane %s at %.2f m" % [id, d.lane, d.offset]
			if (float(d.platform_width) > 0) != (float(r.platform_width) > 0): return "%s: platform face" % id
			# No two roads nearer each other than two trains need.
			for other: Dictionary in o.roads:
				if other.road != r.road and absf(float(other.offset) - float(r.offset)) < 4.265: return "%s: roads %d and %d are %.2f m apart" % [o.code, r.road, other.road, absf(float(other.offset) - float(r.offset))]
	return true

func test_full_length_trains_stand_clear_on_every_loop():
	var w := world(true)
	for o: Dictionary in files():
		for r: Dictionary in o.roads:
			var id := "%s_P%d" % [o.code, int(r.road)]
			# (A main with no platform is run through, not stood on: it only has to hold a MEMU.)
			var need := 270.0 if id in SHORT or (int(r.road) <= 2 and float(r.platform_width) <= 0) else LONGEST
			var plain := Berth.capacity(w, id, false)
			if plain < need: return "%s holds %.0f m clear of points and signals" % [id, plain]
			if float(r.platform_width) <= 0: continue
			if Berth.capacity(w, id) < need: return "%s: %.0f m of platform for a train" % [id, Berth.capacity(w, id)]
			var clear := Berth.limits(w, id, false)
			var laid := Berth.platform_span(w, id)
			if laid.x < clear.x - 20.0 or laid.y > clear.y + 20.0: return "%s: platform %s runs past the clear part %s" % [id, laid, clear]
	return true

func test_every_road_is_reached_from_and_leads_to_both_sides():
	var w := world(true)
	for o: Dictionary in files():
		var st := Frames.by_code(w, o.code)
		for d in [1, -1]:
			for road: String in st.platform_tracks:
				for ahead in [true, false]:
					var other := _neighbour(w, st, d if ahead else -d)
					if other.is_empty(): continue
					if not other.platform_tracks.any(func(r): return w.graph.allows(r, d) and is_finite(_way(w, road, r, d) if ahead else _way(w, r, road, d))):
						return "%s running %d: no way %s %s" % [road, d, "on to" if ahead else "from", other.code]
	return true

## A loop between the mains that both lead into in reality (Tirur, Tanur, Kadalundi, Pattambi,
## Aluva's north end): a turnout road from each, with no crossover on the way.
func test_a_middle_loop_is_entered_from_both_mains():
	var w := world(true); var seen := 0
	for o: Dictionary in files():
		for end: String in ["L", "R"]:
			var ends: Dictionary = o.get("road_ends_" + end, {})
			for road: String in ends:
				var own: Dictionary = ends[road]
				if not own.has("other_link"): continue
				seen += 1
				var node: String = own.node
				if not w.graph.switches.has(node): return node + " is no turnout"
				if w.graph.switches[node].trunk != "%s_P%s" % [o.code, road]: return "%s: the loop is not the stem" % node
				for link: String in [own.link, own.other_link]:
					var e: Dictionary = w.graph.edges[link]
					var at: String = e.a if e.b == node else e.b
					var points: Dictionary = w.graph.switches.get(at, {})
					if points.get("reverse", "") != link: return "%s does not turn out of a main at %s" % [link, at]
	return true if seen > 0 else "no middle loop"

## Between a relaid station and its neighbours the Down and the Up line stay a track's distance
## apart, wherever each of them goes over to its place in the station.
func test_the_two_mains_keep_their_distance_beside_a_station():
	var w := world(true)
	var mine: Array = files().map(func(o): return str(o.code))
	var form := RegEx.create_from_string("^([A-Z0-9]+)_([A-Z0-9]+)_([DU])\\d+(_C\\d+)?$")
	var sections := {}
	for id: String in w.graph.edges:
		var m := form.search(id)
		if m == null or not (m.get_string(1) in mine or m.get_string(2) in mine): continue
		var key := m.get_string(1) + "_" + m.get_string(2)
		if not sections.has(key): sections[key] = {D = [], U = []}
		sections[key][m.get_string(3)].append(id)
	if sections.size() < 40: return "only %d sections" % sections.size()
	for key: String in sections:
		var near := {}
		for id: String in sections[key].U:
			for p in _along(w, id, 2.0):
				var cell := Vector2i((p / 20.0).floor())
				if not near.has(cell): near[cell] = []
				near[cell].append(p)
		for id: String in sections[key].D:
			for p in _along(w, id, 10.0):
				var cell := Vector2i((p / 20.0).floor())
				for k in 9:
					for q: Vector2 in near.get(cell + Vector2i(k % 3 - 1, k / 3 - 1), []):
						if p.distance_to(q) < 4.2: return "%s: the lines are %.2f m apart" % [id, p.distance_to(q)]
	return true

## A loop with a lead to each main: its points are held until a train on the one lead is clear of
## the other lead, and a train that stands on the loop still has its whole length.
func test_the_two_leads_of_a_loop_are_guarded_until_they_are_apart():
	var w := world(true)
	var seen := 0
	for o: Dictionary in files():
		for e: String in ["L", "R"]:
			for number: String in o.get("road_ends_" + e, {}):
				var own: Dictionary = o["road_ends_" + e][number]
				if not own.has("other_link"): continue
				seen += 1
				var points: Dictionary = w.graph.switches[own.node]
				if float(points.get("standing", 0.0)) != float(own.clearance): return "%s: a standing train keeps %s m" % [own.node, points.get("standing")]
				var one: Dictionary = w.graph.edges[own.link]; var other: Dictionary = w.graph.edges[own.other_link]
				var s: float = points.clearance
				while s <= minf(one.length, other.length):
					var p: Vector3 = w.graph.position(own.link, s if one.a == own.node else one.length - s)
					var q: Vector3 = w.graph.position(own.other_link, s if other.a == own.node else other.length - s)
					if Vector2(p.x - q.x, p.z - q.z).length() < 4.0: return "%s: %.2f m apart %.0f m out, held for %.0f m" % [own.node, Vector2(p.x - q.x, p.z - q.z).length(), s, points.clearance]
					s += 5.0
	return true if seen == 10 else "only %d" % seen

## Vadippatti - Kodaikkanal Road: the two lines crossed each other twice on the level. Each now
## keeps its own side the whole way, at the line's speed, and two trains pass each other there.
func test_the_lines_past_vadippatti_do_not_cross():
	var w := world(true)
	var up := []
	for id: String in w.graph.edges:
		if id.begins_with("VDP_KQN_U"): up.append_array(Array(_along(w, id, 5.0)))
	for id: String in w.graph.edges:
		if not id.begins_with("VDP_KQN_D"): continue
		var s := 0.0
		while s <= w.graph.edges[id].length:
			var p: Vector3 = w.graph.position(id, s); var t: Vector3 = w.graph.tangent(id, s, 1)
			var here := Vector2(p.x, p.z); var ahead := Vector2(t.x, t.z)
			var near: Vector2 = up[0]
			for q: Vector2 in up:
				if q.distance_squared_to(here) < near.distance_squared_to(here): near = q
			# (x east, z south: the right of the way ahead.)
			if absf(ahead.dot(near - here)) < 6.0 and ahead.cross(near - here) < 4.2: return "%s at %.0f m: the Up line is %.1f m to the right" % [id, s, ahead.cross(near - here)]
			s += 25.0
	for id: String in w.graph.edges:
		if id.begins_with("VDP_KQN_U") and w.graph.edges[id].speed_limit * 3.6 < 109.0: return id + " is slower than the line"
	Kerala.todays_railway(false)
	var fresh := Kerala.build(true)
	Kerala.todays_railway()
	fresh.clock_start = 9.5 * 3600.0
	var south = Trial.service(fresh, "D1", "lhb", [["VDP", 1], ["KQN", 1]], "09:32", 80.0)
	var north = Trial.service(fresh, "U1", "lhb", [["KQN", -1], ["VDP", -1]], "09:32", 80.0)
	if south == null or north == null: return "no way between the two stations"
	var r := Trial.audit(fresh, 1500.0, .5)
	if not r.events.is_empty(): return "events %s" % [r.events.slice(0, 3)]
	for id: String in ["D1", "U1"]:
		if fresh.trains[id].timetable != null and fresh.trains[id].timetable.index == 0: return id + " did not leave: " + fresh.trains[id].status
		if not r.edges[id].keys().any(func(e): return str(e).begins_with("VDP_KQN_" + id[0] + "5")): return id + " did not come past the bridge: " + fresh.trains[id].status
	return true

## Two trains stand side by side on any two roads of a station: between their starters the
## roads are nowhere nearer than two coaches need (3.6 m on straight track, a little more here).
func test_two_trains_find_room_on_neighbouring_roads():
	var w := without_chennai()
	var near := []
	for st: Dictionary in w.stations:
		var roads := {}
		for id: String in st.platform_tracks:
			if st.platform_details.get(id, {}).get("storage", false): continue
			var lo := INF; var hi := -INF
			for sig: Dictionary in w.signals.values():
				if sig.edge != id: continue
				lo = minf(lo, sig.s); hi = maxf(hi, sig.s)
			if hi - lo < 100.0: continue
			var points := PackedVector2Array(); var s := lo
			while s <= hi:
				var p: Vector3 = w.graph.position(id, s)
				points.append(Vector2(p.x, p.z)); s += 10.0
			roads[id] = points
		var ids: Array = roads.keys()
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				var least := INF
				for k in roads[ids[i]].size():
					var p: Vector2 = roads[ids[i]][k]
					for m in range(1, roads[ids[j]].size()):
						# (Quick way out for the far ones: neighbours lie at about the same place.)
						if absf(p.x - roads[ids[j]][m].x) > 30.0 or absf(p.y - roads[ids[j]][m].y) > 30.0: continue
						least = minf(least, p.distance_to(Geometry2D.get_closest_point_to_segment(p, roads[ids[j]][m - 1], roads[ids[j]][m])))
				if least < 3.8: near.append("%s/%s %.2f" % [ids[i], ids[j], least])
	return true if near.is_empty() else ", ".join(near)

## The Down and the Up line of every double section, from station to station: nowhere nearer than
## 4 m between centres.
func test_the_two_lines_keep_four_metres_on_every_section():
	var w := without_chennai()
	var name := RegEx.create_from_string("^([A-Z0-9]+_[A-Z0-9]+)_([DU])\\d+(_C\\d+)?$")
	var lanes := {}
	for id: String in w.graph.edges:
		var m := name.search(id)
		if m == null: continue
		var key := m.get_string(1)
		if not lanes.has(key): lanes[key] = {D = [], U = []}
		lanes[key][m.get_string(2)].append(id)
	var near := []; var seen := 0
	for key: String in lanes:
		var cells := {}
		for id: String in lanes[key].U:
			for q: Vector2 in _along(w, id, 2.0):
				var c := Vector2i(floori(q.x / 20.0), floori(q.y / 20.0))
				if not cells.has(c): cells[c] = PackedVector2Array()
				cells[c].append(q)
		if cells.is_empty() or lanes[key].D.is_empty(): continue
		seen += 1
		var least := INF; var where := ""
		for id: String in lanes[key].D:
			var points: PackedVector2Array = _along(w, id, 5.0)
			for i in points.size():
				var c := Vector2i(floori(points[i].x / 20.0), floori(points[i].y / 20.0))
				for n in 9:
					for q: Vector2 in cells.get(c + Vector2i(n % 3 - 1, n / 3 - 1), PackedVector2Array()):
						if q.distance_to(points[i]) < least: least = q.distance_to(points[i]); where = "%s at %d m" % [id, i * 5]
		# (Measured from points 2 m apart: up to 0.13 m too much.)
		if least < 4.1: near.append("%s: %.2f m" % [where, least])
	if seen < 100: return "only %d double sections" % seen
	return true if near.is_empty() else ", ".join(near)

## Podanur: the Pollachi line passes over the two Coimbatore mains, as mapped, with room for a
## train and the wire, and no steeper than it was.
func test_the_pollachi_line_flies_over_at_podanur():
	var w := world(true)
	var over := 0
	for id: String in w.graph.edges:
		if not id.begins_with("CIM_PTJ_M"): continue
		var length: float = w.graph.edges[id].length
		var s := 0.0
		while s < length - 20.0:
			var p: Vector3 = w.graph.position(id, s); var q: Vector3 = w.graph.position(id, s + 20.0)
			if w.graph.edges[id].chainage_start > 21 * 400000.0 + 36000.0 and absf(p.y - q.y) / 20.0 > .0135: return "%s at %.0f m: 1 in %.0f" % [id, s, 20.0 / absf(p.y - q.y)]
			s += 20.0
		for other: String in w.graph.edges:
			if not other.begins_with("MDKI_PTJ_"): continue
			var a := _along(w, id, 5.0); var b := _along(w, other, 5.0)
			for i in range(1, a.size()):
				for k in range(1, b.size()):
					if absf(a[i].x - b[k].x) > 10.0 or Geometry2D.segment_intersects_segment(a[i - 1], a[i], b[k - 1], b[k]) == null: continue
					over += 1
					var up: float = w.graph.position(id, i * 5.0).y - w.graph.position(other, k * 5.0).y
					if up < 8.3: return "%s passes %s only %.1f m higher" % [id, other, up]
	return true if over == 2 else "%d places where they cross" % over

## Nagercoil: the bypass leaves the coast line there and runs beside it. The mains keep their own
## line until it has turned away, no train waits where its tail would lie over the junction behind,
## and trains for Nagercoil Junction and trains over the bypass get by each other.
func test_nagercoil_junction_and_its_bypass_do_not_shut_each_other():
	var w := world(true)
	for s in range(0, 680, 20):
		var p: Vector3 = w.graph.position("NBPA_NCJ_U0", float(s)); var least := INF
		for q: Vector2 in _along(w, "NBPA_NCJ_D0", 1.0): least = minf(least, q.distance_to(Vector2(p.x, p.z)))
		if absf(least - 6.0) > .15: return "the mains are %.1f m apart at %d m" % [least, s]
	var main := _along(w, "NBPA_NCJ_D0", 1.0)
	for id: String in ["NBPA_NBPB_M0_C0", "NBPA_NBPB_M0"]:
		var points := _along(w, id, 10.0)
		for i in points.size():
			if id.ends_with("C0") and i < 7: continue
			for q: Vector2 in main:
				if q.distance_to(points[i]) < 4.2: return "%s at %d m is %.1f m from the main" % [id, i * 10, q.distance_to(points[i])]
	for sig: Dictionary in w.signals.values():
		if sig.edge in ["NBPA_NCJ_D0", "NCJ_NBPB_D0"]: return sig.id + " still stands"
	Kerala.todays_railway(false)
	var fresh := Kerala.build(true)
	Kerala.todays_railway()
	fresh.clock_start = 9.5 * 3600.0
	var booked := {D1 = [["NJT", 1], ["NCJ", 1]], D2 = [["NJT", 1], ["NCJ", 1]], B1 = [["NJT", 1], ["THX", 1]], B2 = [["THX", -1], ["NJT", -1]], T1 = [["NCJ", -1], ["THX", 1]]}
	var at := {D1 = "09:32", D2 = "09:44", B1 = "09:38", B2 = "09:34", T1 = "09:32"}
	var known := {}
	for id: String in booked:
		if id in ["D2", "B1"]: continue # (the station holds D1 first)
		if Trial.service(fresh, id, "lhb", booked[id], at[id], 60.0) == null: return "no way for " + id
	for id: String in ["B1", "D2"]:
		if Trial.service(fresh, id, "lhb", booked[id], at[id], 60.0, true) == null: return "no way for " + id
	var r := Trial.audit(fresh, 5400.0, .5)
	if not r.events.is_empty(): return "events %s" % [r.events.slice(0, 3)]
	for id: String in booked:
		var t: Train = fresh.trains[id]
		if not preload("res://sim/depot_workings.gd").finished(fresh, t) and int(t.timetable.index) < 1: return "%s did not arrive: %s, on %s" % [id, t.status, t.path[0].edge]
	for id: String in ["B1", "B2"]:
		if not r.edges[id].has("NBPA_NBPB_M0"): return id + " did not take the bypass"
	return true

static func _along(w: RailWorld, id: String, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var s := 0.0
	while s <= w.graph.edges[id].length:
		var p: Vector3 = w.graph.position(id, s)
		out.append(Vector2(p.x, p.z)); s += step
	return out

static func _way(w: RailWorld, a: String, b: String, d: int) -> float:
	return w._stop_distance(a, d, w.graph.edges[a].length * .5, {block = b, direction = d, s = w.graph.edges[b].length * .5}, [])

## The next station of the same line that is no halt.
static func _neighbour(w: RailWorld, st: Dictionary, d: int) -> Dictionary:
	var i: int = w.stations.find(st) + d
	while i >= 0 and i < w.stations.size():
		if str(w.stations[i].get("line", "")) != str(st.get("line", "")): return {}
		if not w.stations[i].through_halt: return w.stations[i]
		i += d
	return {}

func test_the_mains_keep_their_speed_and_no_other_station_changes():
	var on := world(true); var off := world(false)
	var mine: Array = files().map(func(o): return str(o.code))
	for st: Dictionary in off.stations:
		var now := Frames.by_code(on, st.code)
		if st.code in mine:
			for k in [1, 2]:
				var id := "%s_P%d" % [st.code, k]
				if on.graph.edges[id].speed_limit < off.graph.edges[id].speed_limit - .01: return "%s: %.0f km/h, before %.0f" % [id, on.graph.edges[id].speed_limit * 3.6, off.graph.edges[id].speed_limit * 3.6]
		elif st.platform_tracks != now.platform_tracks or absf(st.s - now.s) > .001: return st.code + " changed"
	return true

## A MEMU's call at `calls[1]` with an express after it, which leaves `express[0]` at `out`:
## where the MEMU stood and where the express ran by, and whether by itself the dispatcher
## kept the MEMU until then.
func _passed(calls: Array, express: Array, dwell: float, out: String) -> Dictionary:
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway()
	w.clock_start = 9.75 * 3600.0
	var slow := Trial.service(w, "SLOW", "memu3", calls, "10:00", 60.0, true)
	var fast := Trial.service(w, "FAST", "lhb", express, out, 95.0, true)
	if slow == null or fast == null: return {error = "not booked"}
	slow.dispatch_priority = 20; fast.dispatch_priority = 80
	slow.timetable.stops[1].dwell_minutes = dwell
	for k in range(2, slow.timetable.stops.size()): slow.timetable.stops[k].minutes_from_origin += dwell - 1.0
	w.dispatcher().enabled = true
	var code: String = calls[1][0]
	var tracks: Array = Frames.by_code(w, code).platform_tracks
	var r := {stood = "", ran = "", speed = 0.0, held = false}
	for i in 6000:
		w.step(.5)
		if not w.events.is_empty(): return {error = "events: " + str(w.events.slice(0, 2).map(func(e): return e.text))}
		if r.stood == "" and slow.speed < .02 and slow.path.size() == 1 and slow.path[0].edge in tracks and slow.path[0].edge.get_slice("_P", 0) == code: r.stood = slow.path[0].edge
		if w.dispatch_holds.get("SLOW", {}).get("other", "") == "FAST": r.held = true
		for p in fast.path:
			if p.edge in tracks:
				r.ran = p.edge; r.speed = maxf(r.speed, fast.speed * 3.6)
				if r.stood == "" or slow.path[0].edge != r.stood or slow.speed > .1: return {error = "%s came by before or after the call" % fast.id}
		if r.ran != "" and not fast.path.any(func(p): return p.edge in tracks): return r
	return {error = "the express never came by (%s; %s)" % [fast.status, slow.status]}

## Ollur, northbound: the loop is the short one, and an express longer than the main is
## clear between the loop's points still runs through on it (rule short_main).
func test_an_express_passes_a_call_on_the_loop_at_ollur():
	var r := _passed([["PUK", -1], ["OLR", -1], ["TCR", -1]], [["IJK", -1], ["TCR", -1]], 12.0, "10:00")
	if r.has("error"): return r.error
	if r.stood != "OLR_P3" or r.ran != "OLR_P2": return "stood on %s, passed on %s" % [r.stood, r.ran]
	return true if r.speed > 60.0 else "passed at %.0f km/h" % r.speed

## Pudukad, southbound, a call of one minute: the dispatcher keeps the local by itself.
## Its platform is named, 4, as a booked train has it: a service made by hand without one is put on
## the first road that fits, here 3, the Up loop across the other main, and the dispatcher keeps it
## there (rule own_road). The mend for that is on the branch next/wm-own-side.
func test_the_dispatcher_overtakes_at_pudukad_by_itself():
	var r := _passed([["OLR", 1], ["PUK", 1, "", [4]], ["IJK", 1]], [["PNQ", 1], ["IJK", 1]], 1.0, "10:00")
	if r.has("error"): return r.error
	if r.stood != "PUK_P4" or r.ran != "PUK_P1": return "stood on %s, passed on %s" % [r.stood, r.ran]
	return true if r.held and r.speed > 60.0 else "held %s, passed at %.0f km/h" % [r.held, r.speed]

## Tanur, northbound: the loop between the mains leaves the Up main as well, so a train of the
## Up line calls there and the express behind it keeps the Up main.
func test_an_up_express_keeps_its_main_past_a_call_on_the_middle_loop():
	var r := _passed([["TIR", -1], ["TA", -1, "", [3]], ["PGI", -1]], [["KTU", -1], ["PGI", -1]], 12.0, "10:00")
	if r.has("error"): return r.error
	if r.stood != "TA_P3" or r.ran != "TA_P2": return "stood on %s, passed on %s" % [r.stood, r.ran]
	return true if r.speed > 60.0 else "passed at %.0f km/h" % r.speed
