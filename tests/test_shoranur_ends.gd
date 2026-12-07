extends RefCounted
## Shoranur Junction's two ends as mapped (docs/shoranur-junction.md, "The ends as
## mapped"; tools/maps/shoranur_ends.py): the Nilambur branch is the platform 1
## road's own track, and each of the two single legs at the east end is fed from
## its own side of the yard. Pinned to the mapped track (OSM, Geofabrik Southern
## Zone, 1 October 2026; world x, z) and proved in play on the native core.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Trial := preload("res://sim/trial_services.gd")
const Rest := preload("res://tests/test_rest_of_map.gd")
## The branch (way 57373433) beside the Kozhikode line, 950 to 1,200 m west of the station.
const BRANCH := [Vector2(-3781.4, -88024.94), Vector2(-3853.11, -88082.18), Vector2(-3912.02, -88131.88), Vector2(-3965.72, -88183.7)]
## The north roads' feed to the Palakkad leg (1316519429, 1316519436), 588 to 716 m east.
const FEED := [Vector2(-2357.84, -87535.42), Vector2(-2331.93, -87533.73), Vector2(-2301.95, -87533.27), Vector2(-2271.99, -87534.84), Vector2(-2242.21, -87538.45), Vector2(-2211.57, -87543.42)]
const FEED_JOINS := Vector2(-2180.294, -87549.136) # node 5996987806: the Palakkad leg is single from here
const UP_JOINS := Vector2(-2261.406, -87504.515) # node 5996987799: the Up main's continuation meets the Thrissur leg
const NECK_TURNOUT := Vector2(-2348.716, -87522.29) # node 571782457: the headshunt leaves the Up side's feed
const KOZHIKODE_SIDE := ["SRR_XL", "SRR_BLINK", "SRR_LADDER_L", "SRR_P1", "SRR_P2", "SRR_P4", "SRR_P6"]

static func _nearest(w: RailWorld, p: Vector2, ids: Array) -> float:
	var best := INF
	for id: String in ids:
		var e: Dictionary = w.graph.edges[id]
		var s := 0.0
		while s <= float(e.length):
			var q: Vector3 = w.graph.position(id, s)
			best = minf(best, p.distance_to(Vector2(q.x, q.z)))
			s += 1.0
	return best

static func _reaches(w: RailWorld, road: String, dir: int, to: String, to_dir: int) -> Array:
	return Trial.route(w, road, dir, to, to_dir)

func test_the_nilambur_branch_is_the_platform_1_roads_own_track():
	var w := Rest.world("PNC")
	if not Rest._errors["PNC/portal"].is_empty(): return Rest._errors["PNC/portal"]
	for id in ["SRR_NS", "SRR_NJ"]:
		if w.graph.nodes.has(id): return "Node %s is still built" % id
	for id in ["SRR_NLEAD", "SRR_NSTEM"]:
		if w.graph.edges.has(id): return "Edge %s is still built" % id
	var srr := Frames.by_code(w, "SRR")
	# Where it leaves: the platform 1 road ends on its own turnout 325 m west of the
	# station; the branch is the straight road there, the ladder's link the other.
	var road: Dictionary = w.graph.edges.SRR_P8
	var points: Dictionary = w.graph.switches.get("SRR_NB", {})
	if road.a != "SRR_NB" or absf(float(w.graph.nodes.SRR_NB.chainage) - srr.s + 325.0) > .5 or absf(float(w.graph.nodes.SRR_NB.lateral) + 54.8) > .01: return "Platform 1 road's west end: %s at %.1f" % [road.a, float(w.graph.nodes.SRR_NB.chainage) - srr.s]
	if points.is_empty() or points.trunk != "SRR_P8" or points.normal != "SRR_BLEAD" or points.reverse != "SRR_LADDER_LD8": return "The branch's turnout: %s" % [points]
	# Its length to where the line's own alignment begins (1,225 m west), and its
	# alignment: on the mapped branch from 890 m west of the station.
	var own := ["SRR_BLEAD", "SRR_BLEAD_W"]
	var length := Rest._along(w, own)
	if absf(length - 896.3) > 3.0: return "The branch's own track is %.1f m long (896)" % length
	if w.graph.edges.SRR_BLEAD_W.a != "SRR_BS" or not w.graph.nodes.SRR_BS.edges.has("SRR_VDKS_M0_C0"): return "The branch's own track does not run into the Nilambur line"
	for p: Vector2 in BRANCH:
		var off := _nearest(w, p, own + ["SRR_VDKS_M0_C0"])
		if off > 1.5: return "The branch is %.1f m from the mapped track at %s" % [off, p]
	# The line's first 430 m lie on the mapped branch too (they eased out from the old junction).
	for p: Vector2 in [Vector2(-4026.43, -88244.61), Vector2(-4058.4, -88280.78), Vector2(-4103.55, -88335.22), Vector2(-4154.39, -88404.6)]:
		var off := _nearest(w, p, ["SRR_VDKS_M0_C0"])
		if off > 1.5: return "The Nilambur line is %.1f m from the mapped track at %s" % [off, p]
	# 12 to 15 m north of the Down line all the way, and clear of the Down side's ladder.
	for id: String in own:
		var e: Dictionary = w.graph.edges[id]
		var s := 0.0
		while s <= float(e.length):
			var q: Vector3 = w.graph.position(id, s)
			var p := Vector2(q.x, q.z)
			var clear := _nearest(w, p, ["SRR_XLD1", "SRR_XLD0", "SRR_XLD0_W", "SRR_LADDER_LD0", "SRR_LADDER_LD1", "SRR_P1"])
			if clear < 5.2 : return "The branch is %.1f m from the Kozhikode Down line or its ladder, %.0f m along %s" % [clear, s, id]
			s += 10.0
	# A train between platform 1 road and Nilambur touches no Kozhikode line; one from the
	# Kozhikode side still reaches the road (the ladder's link).
	for pair in [[["SRR_P8", -1], ["SRR_VDKS_M0", 1]], [["SRR_VDKS_M0", -1], ["SRR_P8", 1]]]:
		var path := _reaches(w, pair[0][0], pair[0][1], pair[1][0], pair[1][1])
		if path.is_empty(): return "No route %s" % [pair]
		for part: Dictionary in path:
			if KOZHIKODE_SIDE.any(func(k): return str(part.edge).begins_with(k)): return "A Nilambur train on platform 1 road runs over " + str(part.edge)
	if _reaches(w, "SRR_XLD1", 1, "SRR_P8", 1).is_empty() or _reaches(w, "SRR_P8", -1, "SRR_XLU1", -1).is_empty(): return "Platform 1 road is cut off from the Kozhikode line"
	# The Down side's roads reach the branch by the link off the Down main (635768024);
	# the Up side's do not (mapped: platform 4's south road does not; its north road,
	# the Up main, does: not built).
	for n in [1, 4, 6]:
		var path := _reaches(w, "SRR_P%d" % n, -1, "SRR_VDKS_M0", 1)
		if not path.any(func(p): return p.edge == "SRR_BLINK"): return "Road %d does not reach the branch by the link" % n
	for n in [2, 5]:
		if not _reaches(w, "SRR_P%d" % n, -1, "SRR_VDKS_M0", 1).is_empty(): return "Road %d reaches the branch" % n
	return true

func test_each_leg_is_fed_from_its_own_side_of_the_yard():
	var w := Rest.world("PNC")
	var srr := Frames.by_code(w, "SRR")
	# The mapped places: the Up side meets the Thrissur leg 688 m out, the north feed
	# meets the Palakkad leg 738 m out, the headshunt leaves the Up side's feed 599 m out.
	if Rest._xz(w, "SRR_RM").distance_to(UP_JOINS) > 4.0: return "The Thrissur leg begins %.1f m from the mapped junction" % Rest._xz(w, "SRR_RM").distance_to(UP_JOINS)
	if Rest._xz(w, "SRR_PN").distance_to(FEED_JOINS) > 2.0: return "The feed joins the Palakkad leg %.1f m from the mapped junction" % Rest._xz(w, "SRR_PN").distance_to(FEED_JOINS)
	if Rest._xz(w, "SRR_DEPOT_SY_NJ").distance_to(NECK_TURNOUT) > 3.0: return "The headshunt's turnout is %.1f m from the mapped one" % Rest._xz(w, "SRR_DEPOT_SY_NJ").distance_to(NECK_TURNOUT)
	for p: Vector2 in FEED:
		var off := _nearest(w, p, ["SRR_FEED_W", "SRR_FEED", "SRR_FEED_E"])
		if off > 2.0: return "The north feed is %.1f m from the mapped track at %s" % [off, p]
	# Single track begins where it does on the map: both legs' sections, and nothing before them.
	for e: String in w.graph.edges:
		var single: bool = w.single_line_sections.has(e)
		if (e.begins_with("SRR_SRRB_M") or e.begins_with("SRR_SRRA_M")) != single and e.begins_with("SRR_") and not e.begins_with("SRR_VDKS") and not e.begins_with("SRR_KRKD"):
			return "%s is %s" % [e, "single" if single else "not single"]
	if absf(Rest._along(w, w.graph.edges.keys().filter(func(e): return e.begins_with("SRR_SRRB_M"))) - 537.0) > 5.0: return "Thrissur leg's single track"
	if absf(Rest._along(w, w.graph.edges.keys().filter(func(e): return e.begins_with("SRR_SRRA_M"))) - 697.0) > 5.0: return "Palakkad leg's single track"
	# The home signal of the Palakkad leg stands outside the feed's turnout.
	var home: Dictionary = w.signals["SRR_SRRA_M0-NH"]
	if home.edge != "SRR_SRRA_M0_C0" or w.graph.edges.SRR_SRRA_M0_C0.a != "SRR_PN" or float(home.s) < 40.0: return "Palakkad leg's home signal %s" % [home]
	# Which roads reach which leg (roads 8, 6, 4, 1 north to south on the Down side, 2, 5 the Up side).
	var legs := {T = "SRR_SRRB_M0", P = "SRR_SRRA_M0"}
	var expect := {8: "P", 6: "TP", 4: "TP", 1: "TP", 2: "TP", 5: "TP"}
	for n: int in expect:
		for leg: String in legs:
			var out := _reaches(w, "SRR_P%d" % n, 1, legs[leg], 1)
			var back := _reaches(w, legs[leg], -1, "SRR_P%d" % n, -1)
			if out.is_empty() != back.is_empty(): return "Road %d and leg %s: one way only" % [n, leg]
			if out.is_empty() == (leg in str(expect[n])): return "Road %d %s leg %s" % [n, "does not reach" if out.is_empty() else "reaches", leg]
	# By which way: platform 1 road by the feed alone; the Up side to Thrissur beside the
	# Down side, to Palakkad across to the Down side (crossover 635768018) and the split.
	var feed := _reaches(w, "SRR_P8", 1, "SRR_SRRA_M0", 1).map(func(p): return str(p.edge))
	var up := _reaches(w, "SRR_P2", 1, "SRR_SRRB_M0", 1).map(func(p): return str(p.edge))
	var across := _reaches(w, "SRR_P5", 1, "SRR_SRRA_M0", 1).map(func(p): return str(p.edge))
	var down := _reaches(w, "SRR_P1", 1, "SRR_SRRB_M0", 1).map(func(p): return str(p.edge))
	if not feed.has("SRR_FEED") or not feed.has("SRR_FEED_E") or feed.any(func(e): return e.begins_with("SRR_PSTEM") or e.begins_with("SRR_RLEAD") or e == "SRR_PLEAD"): return "Platform 1 road to Palakkad: %s" % [feed]
	if not up.has("SRR_RLEAD_U") or up.any(func(e): return e.begins_with("SRR_PSTEM") or e == "SRR_RLEAD_D" or e.begins_with("SRR_FEED")): return "Up main to Thrissur: %s" % [up]
	if not across.has("SRR_XOVER_R0") or not across.has("SRR_PLEAD"): return "Up side to Palakkad: %s" % [across]
	if not down.has("SRR_RLEAD_D") or down.any(func(e): return e.begins_with("SRR_RLEAD_U")): return "Down main to Thrissur: %s" % [down]
	# A Thrissur-leg move from the Up side and a Palakkad-leg move from the north roads
	# share no track and no turnout.
	var nodes := {}
	for e: String in up: nodes[w.graph.edges[e].a] = true; nodes[w.graph.edges[e].b] = true
	for e: String in feed:
		if up.has(e) or nodes.has(w.graph.edges[e].a) or nodes.has(w.graph.edges[e].b): return "The two legs' moves meet at " + e
	return true

func test_the_ends_are_built_with_their_own_line_only():
	# The branch alone: the east end as today's (platform 1 road on the ladder there).
	var n := Rest.world("N")
	if n.graph.edges.SRR_P8.a != "SRR_NB" or n.graph.edges.SRR_P8.b != "SRR_RD1" or n.graph.nodes.has("SRR_FN"): return "With the branch alone: road 8 %s -> %s" % [n.graph.edges.SRR_P8.a, n.graph.edges.SRR_P8.b]
	# The Palakkad line alone: the west end as today's.
	var p := Rest.world("P")
	if p.graph.edges.SRR_P8.a != "SRR_LD1" or p.graph.edges.SRR_P8.b != "SRR_FB" or p.graph.nodes.has("SRR_NB"): return "With the Palakkad line alone: road 8 %s -> %s" % [p.graph.edges.SRR_P8.a, p.graph.edges.SRR_P8.b]
	return true

## Steps `w` until trains `a` and `b` are both running (over 2 m/s) with their heads on
## edges beginning with `on_a` / `on_b`; "" when they were, else what happened.
static func _together(w: RailWorld, a: String, on_a: Array, b: String, on_b: Array, seconds: float) -> String:
	w.dispatcher().enabled = true
	var elapsed := 0.0
	var stood := {a: 0.0, b: 0.0}
	var seen := {a: {}, b: {}}
	while elapsed < seconds:
		w.step(.5); elapsed += .5
		var at := {}
		for id: String in [a, b]:
			var t: Train = w.trains[id]
			if t.lifecycle != "active": continue
			var head: String = t.path[0].edge
			seen[id][head] = true
			if t.speed > 2.0: at[id] = head
			elif t.timetable != null and not (t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time()): stood[id] += .5
		if at.size() == 2 and on_a.any(func(k): return str(at[a]).begins_with(k)) and on_b.any(func(k): return str(at[b]).begins_with(k)): return ""
	return "%s and %s were never running together there by %s (stood %s; %s over %s, %s over %s; events %s)" % [a, b, w.clock_text(), stood, a, seen[a].keys(), b, seen[b].keys(), w.events.slice(0, 2).map(func(e): return "%s %s" % [e.kind, e.text])]

static func _play() -> RailWorld:
	Rest.switches(Rest.COMBINATIONS.PNC)
	var w := Kerala.build(false)
	Rest.switches([])
	w.clock_start = 8.0 * 3600.0
	return w

func test_a_nilambur_train_and_a_kozhikode_train_use_the_west_end_together():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	# Both leave at 08:00: the Nilambur train from platform 1 road, the Kozhikode train
	# from platform 4 through the west throat (before: one after the other at SRR_NJ).
	var w := _play()
	if Trial.service(w, "N1", "memu3", [["SRR", -1, "", [1]], ["VPZ", 1], ["AAM", 1], ["NIL", 1]], "08:00") == null: return "No Nilambur departure from platform 1"
	if Trial.service(w, "K1", "memu3", [["SRR", -1, "", [4]], ["PTB", -1]], "08:00") == null: return "No Kozhikode departure from platform 4"
	if w.trains.N1.timetable.stops[0].block != "SRR_P8": return "N1 booked on " + str(w.trains.N1.timetable.stops[0].block)
	var out := _together(w, "N1", ["SRR_BLEAD"], "K1", ["SRR_LADDER_L", "SRR_XL", "SRR_XOVER_L"], 300.0)
	if not out.is_empty(): return "Departures: " + out
	# A Nilambur arrival into platform 1 road while a Kozhikode-line train arrives
	# through the west throat on the Down line.
	# (The Kozhikode train's departure is tried minute by minute until the two meet.)
	for minute in 8:
		w = _play()
		if Trial.service(w, "N2", "memu3", [["VDKS", -1], ["SRR", 1, "", [1]]], "08:00") == null: return "No Nilambur arrival"
		if Trial.service(w, "K2", "memu3", [["KRKD", 1], ["SRR", 1, "", [5]]], "08:%02d" % minute, 60.0, minute > 0) == null: return "No Kozhikode arrival"
		out = _together(w, "N2", ["SRR_BLEAD"], "K2", ["SRR_XL", "SRR_P1"], 900.0)
		if out.is_empty(): break
	if not out.is_empty(): return "Arrivals: " + out
	for i in 1200:
		w.step(.5)
	for id in ["N2", "K2"]:
		if not w.trains[id].service_complete: return "%s did not arrive (%s on %s)" % [id, w.trains[id].status, w.trains[id].path[0].edge]
	# The rake from Nilambur faces east on platform 1 road, which leads on only to the
	# Palakkad leg (the nearest stabling that way is Coimbatore's): it changes ends and
	# stables in Shoranur's west fan (`turn_depots`, sim/yard_turn.gd).
	var n2: Train = w.trains.N2
	for i in 4800:
		if preload("res://sim/depot_workings.gd").finished(w, n2): break
		w.step(.5)
	if not preload("res://sim/depot_workings.gd").finished(w, n2) or not (str(n2.depot.get("road", "")).begins_with("SRR_DEPOT_LD_ROAD") or str(n2.depot.get("road", "")).begins_with("SRR_DEPOT_LU_ROAD")) or not n2.depot.get("turned", false): return "N2's rake: %s (%s)" % [n2.status, n2.depot.get("road", "")]
	if not w.events.is_empty(): return "Events: " + str(w.events.slice(0, 3))
	return true

func test_a_thrissur_leg_move_and_a_palakkad_leg_move_at_the_same_time():
	if not RailWorld.native_core: return "Run with TRAIN_GAME_NATIVE_CORE=1"
	# The Up main to Thrissur with platform 1 road to Palakkad (the north feed).
	var w := _play()
	if Trial.service(w, "T1", "memu3", [["SRR", 1, "", [6]], ["WKI", 1]], "08:00") == null: return "No Thrissur departure from the Up main"
	if Trial.service(w, "P1", "memu3", [["SRR", 1, "", [1]], ["OTP", 1]], "08:00") == null: return "No Palakkad departure from platform 1"
	var out := _together(w, "T1", ["SRR_RLEAD_U", "SRR_SRRB_M"], "P1", ["SRR_FLEAD", "SRR_FEED", "SRR_SRRA_M"], 300.0)
	if not out.is_empty(): return "North feed: " + out
	# The Up main to Thrissur with the Down main to Palakkad (the split).
	w = _play()
	if Trial.service(w, "T2", "memu3", [["SRR", 1, "", [6]], ["WKI", 1]], "08:00") == null: return "No Thrissur departure"
	if Trial.service(w, "P2", "memu3", [["SRR", 1, "", [5]], ["OTP", 1]], "08:00") == null: return "No Palakkad departure from the Down main"
	out = _together(w, "T2", ["SRR_RLEAD_U", "SRR_SRRB_M"], "P2", ["SRR_PSTEM", "SRR_PLEAD", "SRR_PLINK", "SRR_XOVER_R1", "SRR_FEED", "SRR_SRRA_M"], 300.0)
	if not out.is_empty(): return "Split: " + out
	# An arrival off the Thrissur leg into the Down main while platform 1 road leaves for Palakkad.
	w = _play()
	if Trial.service(w, "T3", "memu3", [["VTK", -1], ["SRR", -1, "", [5]]], "08:00") == null: return "No Thrissur arrival"
	if Trial.service(w, "P3", "memu3", [["SRR", 1, "", [1]], ["OTP", 1]], "08:03") == null: return "No Palakkad departure"
	out = _together(w, "T3", ["SRR_SRRB_M", "SRR_RLEAD_D", "SRR_PSTEM", "SRR_P1"], "P3", ["SRR_FLEAD", "SRR_FEED", "SRR_SRRA_M"], 900.0)
	if not out.is_empty(): return "Arrival and departure: " + out
	if not w.events.is_empty(): return "Events: " + str(w.events.slice(0, 3))
	return true
