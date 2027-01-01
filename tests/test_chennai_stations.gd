extends RefCounted
## The rows of the railway into Chennai for ways between platforms and wide platforms (docs/chennai/stations.md): each belongs to a
## station that is there with the switch on and to none without it, and no second footbridge stands beside a station's own.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Rows := preload("res://game/station_walk_links_chennai.gd")
const Links := preload("res://game/station_walk_links.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Slots := preload("res://tools/maps/chennai_crossings.gd")
static var _world

func _w() -> RailWorld:
	if _world == null:
		var was: bool = Kerala.chennai_line
		Kerala.todays_railway(false); Kerala.chennai_line = true
		_world = Kerala.build(true)
		Kerala.todays_railway(true); Kerala.chennai_line = was
	return _world

## (What is an island and what lies in Tamil Nadu is asked of the switch too, not of the built railway alone.)
func _on(ask: Callable) -> Variant:
	var was: bool = Kerala.chennai_line
	Kerala.chennai_line = true
	var answer = ask.call()
	Kerala.chennai_line = was
	return answer

func _ours() -> Array:
	var slots: Dictionary = Slots.slots()
	return _w().stations.filter(func(st): return not st.get("platform_tracks", []).is_empty() and slots.has(Slots.slot_of(_w().graph.edges[st.platform_tracks[0]].chainage_start)))

func test_every_row_has_its_halt_and_every_halt_its_way() -> Variant: return _on(_every_row_has_its_halt_and_every_halt_its_way)
func _every_row_has_its_halt_and_every_halt_its_way() -> Variant:
	var codes := {}
	for st: Dictionary in _ours():
		codes[st.code] = true
		if not st.get("through_halt", false) or st.platform_tracks.size() < 2: continue
		var faces: Array = Bands.faces(st)
		if faces.all(func(f): return f.island):
			if Rows.HALTS.has(st.code): return "%s is one island: no way between its platforms" % st.code
			continue
		if not Rows.HALTS.has(st.code): return "%s has two platforms and no row" % st.code
		var bridge := not Civil.bridge_plan(_w().graph, st).is_empty()
		var crossing := not preload("res://game/station_walk_crossing.gd").plan(_w(), st).is_empty()
		if bridge == crossing or bridge != (Rows.HALTS[st.code][0] == "bridge"): return "%s: bridge %s, crossing %s, row %s" % [st.code, bridge, crossing, Rows.HALTS[st.code]]
	for code: String in Rows.HALTS.keys() + Rows.PLACES.keys() + preload("res://game/platform_back_table_chennai.gd").STRIPS.keys():
		if not codes.has(code): return "%s is no station of this railway" % code
		if Links.HALTS.has(code) or Civil.PLACES.has(code) or preload("res://game/platform_back_table.gd").STRIPS.has(code): return "%s has a row in the shared table too" % code
	return true if codes.size() == 96 else "%d stations" % codes.size()

## Every station with more than one platform to stand on has a way across, the big ones too; and it is where its row says.
func test_no_station_is_without_its_bridge() -> Variant: return _on(_no_station_is_without_its_bridge)
func _no_station_is_without_its_bridge() -> Variant:
	for st: Dictionary in _ours():
		if st.get("through_halt", false) and Rows.HALTS.get(st.code, [""])[0] != "bridge": continue
		var islands := {}
		for f: Dictionary in Bands.faces(st):
			if Bands.usable(f): islands[f.edge if not f.island or f.primary else f.partner] = true
		if islands.size() < 2: continue # (one platform with room to stand: nowhere to go to)
		var plan := Civil.bridge_plan(_w().graph, st)
		if plan.is_empty(): return "%s has no footbridge" % st.code
		# (The other half of an island need not reach as far as the first: then half a stair hangs beside it. At Egmore, where the
		# map's place is kept, platform 8 ends 15 m before the stair does, and its ramp lies there.)
		for land: Dictionary in plan.landings.values():
			for f: Dictionary in Bands.faces(st):
				if not f.island or f.edge != land.edge or f.platform_side != land.side: continue
				var span := Civil._span(_w().graph, f.partner)
				for along: float in [-2.0, 14.0]:
					var s: float = Bands.closest_s(_w().graph, f.partner, _w().graph.position(land.edge, land.s + land.dir * along))
					if s < span.x - 16.0 or s > span.y + 16.0: return "%s: a stair where %s has ended" % [st.code, f.partner]
		if not Rows.PLACES.has(st.code): continue
		var road: String = st.platform_tracks[0]
		var at: float = Bands.closest_s(_w().graph, road, plan.p) - preload("res://game/station_furniture.gd").middle_of(_w().graph.edges[road])
		if absf(at - float(Rows.PLACES[st.code][0])) > 8.5: return "%s: the bridge is at %.0f m, not at %.0f" % [st.code, at, Rows.PLACES[st.code][0]]
	return true

func test_no_second_footbridge_stands_beside_a_stations_own() -> Variant: return _on(_no_second_footbridge_stands_beside_a_stations_own)
func _no_second_footbridge_stands_beside_a_stations_own() -> Variant:
	var drawn := []
	for tile: Array in JSON.parse_string(FileAccess.get_file_as_string("res://assets/open_trackside/works/road_bridges-chennai.json")).foot.values():
		for row: Array in tile: drawn.append(Vector2(row[0] + row[2], row[1] + row[3]) * .5)
	for st: Dictionary in _ours():
		var plan := Civil.bridge_plan(_w().graph, st)
		if plan.is_empty(): continue
		for p: Vector2 in drawn:
			var away := p - Vector2(plan.p.x, plan.p.z)
			if away.length() < 80 and absf(away.dot(Vector2(plan.f.x, plan.f.z))) < 45.0: return "%s: a mapped footbridge %.0f m along from its own" % [st.code, absf(away.dot(Vector2(plan.f.x, plan.f.z)))]
	return true if drawn.size() >= 7 else "only %d drawn" % drawn.size()

## No floor lies nearer than a coping's distance to any track beside it: neither one of another line, nor the ladder that the
## road across the island runs on into (Chengalpattu P1 lay over it for 144 m, Mambalam P1 over the suburban line for 640).
func test_no_platform_lies_over_a_track() -> Variant: return _on(_no_platform_lies_over_a_track)
func _no_platform_lies_over_a_track() -> Variant:
	var g = _w().graph; var looked := 0; var over := {}; var cells := {}
	for e: String in g.edges:
		var pts: PackedVector3Array = g.edges[e].points
		for i in range(1, pts.size()):
			var q := Rect2(pts[i].x, pts[i].z, 0, 0).expand(Vector2(pts[i - 1].x, pts[i - 1].z)).grow(12.0)
			for x in range(floori(q.position.x / 64), floori(q.end.x / 64) + 1):
				for z in range(floori(q.position.y / 64), floori(q.end.y / 64) + 1): cells.get_or_add(Vector2i(x, z), []).append([e, pts[i - 1], pts[i]])
	for st: Dictionary in _ours():
		for f: Dictionary in Bands.faces(st):
			if f.platform_width <= 0.0: continue
			var span := Civil._span(g, f.edge); var s := span.x
			while s <= span.y:
				if Civil.no_floor(g, f, s): s += 4.0; continue
				var p: Vector3 = g.position(f.edge, s); var out: Vector3 = g.tangent(f.edge, s, 1).cross(Vector3.UP) * float(f.platform_side)
				var a := Vector2(p.x, p.z); var dir := Vector2(out.x, out.z).normalized(); var far: float = Civil.EDGE + Civil.width_at(g, f, s, s)
				for seg: Array in cells.get(Vector2i(floori(a.x / 64), floori(a.y / 64)), []):
					if seg[0] == f.edge or absf(seg[1].y - p.y) > 3.0: continue
					var hit = Geometry2D.segment_intersects_segment(a + dir, a + dir * (far + Civil.EDGE), Vector2(seg[1].x, seg[1].z), Vector2(seg[2].x, seg[2].z))
					if hit != null: over[f.edge] = maxf(over.get(f.edge, 0.0), far + Civil.EDGE - a.distance_to(hit))
				looked += 1; s += 4.0
	for edge: String in over.keys():
		if over[edge] < .15: over.erase(edge)
	return true if looked > 20000 and over.is_empty() else "%d places; metres past the coping: %s" % [looked, over]

func test_without_the_switch_nobody_asks_for_a_row() -> Variant:
	var was: bool = Kerala.chennai_line
	Kerala.todays_railway(false); Kerala.chennai_line = false
	var w := Kerala.build(true)
	Kerala.todays_railway(true); Kerala.chennai_line = was
	for st: Dictionary in w.stations:
		for table: Dictionary in [Rows.HALTS, Rows.PLACES, preload("res://game/platform_back_table_chennai.gd").STRIPS]:
			if table.has(st.code): return "%s is there without the switch" % st.code
	return true

## The way out beside a building leads over no track (platforms back to back, a building beyond another line).
func test_no_way_out_crosses_a_track() -> Variant: return _on(_no_way_out_crosses_a_track)
func _no_way_out_crosses_a_track() -> Variant:
	const Front := preload("res://game/station_walk_front.gd")
	var seen := 0
	for st: Dictionary in _ours():
		for way: Dictionary in Front.ways(_w(), st):
			seen += 1
			# (From the platform to the building's back. Whether the building itself has room is station_precinct_plan.gd's.)
			var a: Vector3 = way.plan.building + way.plan.basis * Vector3(way.x, 0, way.back); var b: Vector3 = way.plan.building + way.plan.basis * Vector3(way.x, 0, way.plan.footprint.y * .5)
			if Front._track_between(_w().graph, a, b): return "%s: the way from %s crosses a track" % [st.code, way.edge]
	return true if seen > 50 else "only %d ways" % seen
