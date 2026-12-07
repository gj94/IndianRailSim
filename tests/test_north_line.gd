extends RefCounted
## The coast line continued north of Ernakulam to Kozhikode (R73): negative
## coast chainage, 34 stations, the north portal at Kozhikode.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
static var _world: RailWorld

func world() -> RailWorld:
	if _world == null: _world = Kerala.build(true)
	return _world

func _reach(w: RailWorld, from: String, from_dir: int, to: String, to_dir: int) -> float:
	return w._stop_distance(from, from_dir, w.graph.edges[from].length * .5, {block=to, direction=to_dir, s=w.graph.edges[to].length * .5}, [])

func _station(w: RailWorld, code: String) -> Dictionary:
	return w.stations.filter(func(s): return s.code == code)[0]

func test_without_the_continuation_the_railway_is_the_two_line_map():
	Kerala.north_line = false
	var w := Kerala.build(true)
	Kerala.north_line = true
	if w.stations[0].code != "ERS": return "Ernakulam should be the north end"
	if Snapshot.signature(w) != "cbf0aad14d7bbf41119e45bcf1539e946e59ff54dc12fae6aead7313c5a392a4": return "Two-line railway differs from R71/R72 as changed in R89 (depot exit signals, Dhanuvachapuram's loop an island, Tiruvalla's building face)"
	return true

func test_stations_run_from_kozhikode_to_ernakulam_on_the_coast_axis():
	var w := world()
	var codes: Array = w.stations.filter(func(s): return s.get("north", false)).map(func(s): return s.code)
	if codes.size() != 34 or codes[0] != "CLT" or codes[-1] != "ERN": return "Stations " + str(codes)
	if w.stations[0].code != "CLT" or w.stations[34].code != "ERS": return "The continuation's stations come first, then Ernakulam"
	var previous := -INF
	for st in w.stations:
		if st.has("line"): break
		if st.s <= previous: return "Chainage not increasing at " + st.code
		previous = st.s
	# Published distances from Ernakulam (India Rail Info), within 600 m.
	var ers: float = _station(w, "ERS").s
	for check in [["ERN", 2.5], ["AWY", 19.5], ["TCR", 74.0], ["SRR", 107.1], ["TIR", 152.1], ["CLT", 193.3]]:
		var km: float = (ers - _station(w, check[0]).s) / 1000.0
		if absf(km - check[1]) > .6: return "%s is %.2f km from Ernakulam, published %.1f" % [check[0], km, check[1]]
	return true

func test_register_platform_counts_are_built():
	var w := world()
	# Thrissur, Vallathol Nagar and Kozhikode: the register's four platforms plus a second face
	# on road 4 towards the station building (Job C Stage 2, docs/station-fixes-2026-12-01.md).
	var expected := {ERN=2, AWY=3, AFK=3, CKI=3, TCR=5, MGK=3, VTK=5, SRR=7, TIR=3, TA=3, KUL=2, CLT=5}
	for code: String in expected:
		var st := _station(w, code)
		var faces: int = preload("res://sim/platform_faces.gd").entries(st).size()
		if faces != expected[code]: return "%s has %d platform faces" % [code, faces]
		for road: String in st.platform_tracks:
			if preload("res://sim/berth_clearance.gd").capacity(w, road) < 570: return "A full rake does not fit " + road
	return true

func test_the_existing_straight_north_of_ernakulam_is_unmoved():
	# Ernakulam's throat and stabling stand on this straight: the continuation
	# must lie exactly along it for its first 2.2 km.
	var layout = Kerala.new()
	var route: Dictionary = Kerala.merged().route
	layout.data = route; layout.distance = PackedFloat64Array(route.chainage); layout.line_start = route.line_start
	var a: Array = layout.point(0.0); var b: Array = layout.point(5.6)
	var along := Vector2(b[0] - a[0], b[2] - a[2]).normalized()
	for s in [-10.0, -500.0, -1101.4, -1811.0, -2190.0]:
		var p: Array = layout.point(s)
		var off := Vector2(p[0] - a[0], p[2] - a[2])
		if absf(off.cross(along)) > .05: return "Track at %.0f m is %.2f m off the old straight" % [s, absf(off.cross(along))]
		if absf(off.dot(along) - s) > .05: return "Chainage %.0f m is %.2f m from its place" % [s, off.dot(along) - s]
	return true

func test_each_track_takes_the_stem_in_front_of_it_at_ernakulam():
	var w := world()
	# Southbound (Down) trains arrive on the east track, Ernakulam's Up-side stem;
	# northbound trains leave by the west track, its Down-side stem.
	var down: Dictionary = w.graph.edges["ERN_ERS_D0"]; var up: Dictionary = w.graph.edges["ERN_ERS_U0"]
	if down.b != "ERS_DEPOT_LU_J" or up.b != "ERS_DEPOT_LD_J": return "Stems: %s, %s" % [down.b, up.b]
	if not (w.graph.nodes[down.a].lateral < w.graph.nodes[up.a].lateral and w.graph.nodes[down.b].lateral < w.graph.nodes[up.b].lateral): return "The two tracks cross between Ernakulam Town and Ernakulam"
	if not w.graph.allows("ERN_ERS_D0", 1) or w.graph.allows("ERN_ERS_D0", -1): return "Down line direction"
	# Left-hand running on the whole continuation: Up is west (greater lateral) of Down.
	for section: Dictionary in w.scenery.route.sections:
		if section.get("north", false) and section.up_offset - section.down_offset < 4.2: return "Lines pinched or swapped " + section.a + "–" + section.b
	return true

func test_every_ernakulam_platform_serves_the_line_north():
	var w := world()
	var ers := _station(w, "ERS")
	for road: String in ers.platform_tracks:
		if ers.platform_details[road].get("storage", false): continue
		if not is_finite(_reach(w, "ERN_P1", 1, road, 1)): return road + " cannot be reached from Ernakulam Town"
		if not is_finite(_reach(w, road, -1, "ERN_P2", -1)): return road + " cannot leave for Ernakulam Town"
	# The Kottayam line still needs a reversal at Ernakulam to reach the north.
	if is_finite(_reach(w, "TRTR_P2", -1, "ERN_P2", -1)): return "The Kottayam line reaches Ernakulam Town directly"
	return true

func test_through_run_and_portal_at_kozhikode():
	var w := world()
	var south: float = _reach(w, "CLT_P1", 1, "ERS_P1", 1)
	var north: float = _reach(w, "ERS_P2", -1, "CLT_P2", -1)
	if south < 190000 or south > 195000: return "Kozhikode to Ernakulam %.0f m" % south
	if absf(north - south) > 800: return "Up and Down runs differ: %.0f against %.0f m" % [north, south]
	var portals: Dictionary = w.scenery.network_portals
	if not portals.has("CLT_PORTAL_D") or portals.CLT_PORTAL_D.kind != "entry" or portals.CLT_PORTAL_D.boundary != "north": return "No north entry at Kozhikode"
	if not portals.has("CLT_PORTAL_U") or portals.CLT_PORTAL_U.kind != "exit": return "No north exit at Kozhikode"
	if portals.keys().any(func(k): return str(k).begins_with("ERS_")): return "Ernakulam still has a portal"
	if not is_finite(_reach(w, "CLT_PORTAL_D", 1, "TVC_P1", 1)): return "No through route from the north portal to Thiruvananthapuram"
	return true

## The day on the extended map (tools/author_north_timetable.gd).
func _day() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json"))

func _clock(service: Dictionary, stop: Dictionary) -> float:
	var parts: PackedStringArray = str(service.departure).split(":")
	return float(parts[0]) * 60.0 + float(parts[1]) + float(stop.minutes_from_origin)

func test_every_r72_train_keeps_its_times_from_ernakulam_southwards():
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-r72.json"))
	# R89 cut long calls at two-road stations (tools/timetables/cap_two_road_calls.py):
	# compare against R72 with the same change made.
	for s: Dictionary in base.services:_cap_two_road_calls(s.stops)
	var day := _day()
	var now := {}
	for s: Dictionary in day.services: now[s.id] = s
	var legs := 0
	for old: Dictionary in base.services:
		if not now.has(old.id): return "Lost " + old.id
		var s: Dictionary = now[old.id]
		var inbound: bool = str(old.stops[0].block).begins_with("ERS_PORTAL")
		var outbound: bool = str(old.stops[-1].block).begins_with("ERS_PORTAL")
		if not inbound and not outbound:
			if JSON.stringify(s.stops) != JSON.stringify(old.stops) or s.departure != old.departure: return old.id + " changed though it never ran north of Ernakulam"
			continue
		legs += 1
		# Its calls on the old map, without the portal that no longer exists.
		var kept: Array = old.stops.slice(1) if inbound else old.stops.slice(0, old.stops.size() - 1)
		var mine: Array = s.stops.filter(func(stop): return kept.any(func(k): return k.block == stop.block))
		if mine.size() != kept.size(): return old.id + " lost a call south of Ernakulam"
		for i in kept.size():
			# A train that now starts at Ernakulam has no arrival there to compare.
			if inbound and i == 0 and s.stops[0].block == kept[0].block: continue
			if absf(_clock(s, mine[i]) - _clock(old, kept[i])) > .11: return "%s moved at %s: %.1f against %.1f" % [old.id, kept[i].block, _clock(s, mine[i]), _clock(old, kept[i])]
			# Only the last call before the northern leg may stand longer.
			if not (outbound and i == kept.size() - 1) and absf(float(mine[i].dwell_minutes) - float(kept[i].dwell_minutes)) > .11: return old.id + " stands differently at " + str(kept[i].block)
	if legs != 52: return "%d trains used the old portal, expected 52" % legs
	return true

## The R89 timetable change, as tools/timetables/cap_two_road_calls.py makes it.
func _cap_two_road_calls(stops: Array) -> void:
	for i in range(1, stops.size() - 1):
		var code: String = str(stops[i].block).get_slice("_P", 0)
		var dwell: float = float(stops[i].get("dwell_minutes", 0.0))
		if code not in ["VAY", "AROR", "EZP", "TRVZ", "KAVR", "TMPY"] or dwell <= 5.0: continue
		stops[i].dwell_minutes = 5.0
		for later in stops.slice(i + 1): later.minutes_from_origin = snappedf(float(later.minutes_from_origin) - (dwell - 5.0), 0.000001)

func test_northern_legs_run_in_order_to_real_ends():
	var w := world()
	var day := _day()
	if day.services.size() != 256: return "%d services" % day.services.size()
	var through := 0
	for s: Dictionary in day.services:
		var previous := -1.0
		for stop: Dictionary in s.stops:
			if not w.graph.edges.has(stop.block): return s.id + " calls at an unknown road " + str(stop.block)
			if str(stop.block).begins_with("ERS_PORTAL"): return s.id + " still uses the portal at Ernakulam"
			if float(stop.minutes_from_origin) < previous - .001: return s.id + " runs backwards in time at " + str(stop.block)
			previous = float(stop.minutes_from_origin) + float(stop.dwell_minutes)
		if str(s.stops[0].block).begins_with("CLT_PORTAL") or str(s.stops[-1].block).begins_with("CLT_PORTAL"): through += 1
		# A train named for a station of the line starts or ends in its platforms.
		for ends in [[s.journey.origin, s.stops[0].block], [s.journey.destination, s.stops[-1].block]]:
			for name: String in ["Kozhikode", "Shoranur", "Thrissur"]:
				var code: String = {"Kozhikode": "CLT", "Shoranur": "SRR", "Thrissur": "TCR"}[name]
				if str(ends[0]).begins_with(name) and str(ends[1]).begins_with("CLT_PORTAL"): return s.id + " is named for " + name + " but runs to the portal"
	if through < 20: return "Only %d trains run through the Kozhikode portal" % through
	return true

func test_curves_north_of_ernakulam_carry_restrictions_and_the_coasts_are_unchanged():
	var w := world()
	var north: Array = w.scenery.curve_zones.filter(func(z): return z.to <= 0.0)
	if north.size() < 60: return "Only %d curve restrictions north of Ernakulam" % north.size()
	for z in north:
		if z.limit < 60.0 or z.limit >= 130.0: return "Restriction of %d km/h at %.1f km" % [z.limit, -z.from / 1000.0]
	# The 80 km/h curves between Thrissur and Shoranur.
	if not north.any(func(z): return z.limit <= 80.0 and z.from < -94000.0 and z.to > -98000.0): return "No restriction on the climb past Mullurkara"
	# Nothing on the old straight beside Ernakulam's stabling lines.
	if north.any(func(z): return z.to > -2100.0): return "A restriction on the straight north of Ernakulam"
	Kerala.north_line = false
	var before: Array = Kerala.build(true).scenery.curve_zones
	Kerala.north_line = true
	var after: Array = w.scenery.curve_zones.filter(func(z): return z.to > 0.0)
	if JSON.stringify(before) != JSON.stringify(after): return "Coast or Kottayam line restrictions changed"
	return true
