extends RefCounted
## An island whose two roads close in has less floor there than the width it is laid out by (game/station_platform_civil.gd
## reach()): nothing stands past the other road's coping, on any platform of the map. At Vanchi Maniyachchi's P3/P4 benches
## and bins stood over the rails (found on foot, 29 Dec 2026).
const Civil := preload("res://game/station_platform_civil.gd")
const Furniture := preload("res://game/station_furniture.gd")
const Kit := preload("res://game/station_life_kit.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Crowd := preload("res://game/platform_crowd_plan.gd")
const Life := preload("res://game/platform_life_plan.gd")
const Lighting := preload("res://game/station_lighting.gd")
static var _rows := []

func _kit() -> Object: return preload("res://tests/test_station_life_kit.gd").new()
func _all() -> Array:
	if _rows.is_empty(): _rows = _kit()._faces()
	return _rows

## How far past the floor something from..to that ends `out` from the road's centre reaches.
func _past(row: Array, from: float, to: float, out: float) -> float:
	var worst := -INF; var s := from
	while s <= to + .01:
		worst = maxf(worst, out - Civil.reach(_kit()._w().graph, row[1], s, s)); s += .5
	return worst

func test_nothing_stands_past_the_floor_of_an_island() -> Variant:
	var w: RailWorld = _kit()._w(); var seen := {}; var narrow := {}; var faults := []; var crowds := {}
	for row: Array in _all():
		var station: Dictionary = row[0]; var face: Dictionary = row[1]; var nav = row[2]; var things := []
		seen["faces"] = seen.get("faces", 0) + 1
		if not face.get("island", false): continue
		if not nav._floor.is_empty(): narrow[face.edge] = true
		for q: Rect2 in Furniture.footprints(w.graph, station, face, true): things.append(["furniture", q])
		for q: Rect2 in Kit.footprints(w, station, face, nav): things.append(["kit", q])
		for one: Dictionary in Kit.people(w, station, face, nav): things.append(["settled", Rect2(one.s - .2, one.lateral - .2, .4, .4)])
		for q: Rect2 in nav.obstacles: things.append(["map", q.grow(-nav.RADIUS)])
		var middle: float = Civil.EDGE + float(face.platform_width)
		if face.primary:
			for s: float in Civil.shed_columns(w.graph, station, face): things.append(["column", Rect2(s - .1, middle - .1, .2, .2)])
		var mid: float = Furniture.middle_of(w.graph.edges[face.edge])
		for s: float in Lighting.post_positions(Vector2(nav.start, nav.end), mid, 48.0 if station.get("through_halt", false) else 180.0):
			if Civil.no_floor(w.graph, face, s): continue
			things.append(["lamp", Rect2(s - .06, Civil.post_lateral(w.graph, face, s) - .06, .12, .12)])
		if not crowds.has(station.code): crowds[station.code] = Crowd.plan(w.graph, station)
		if is_equal_approx(float(face.platform_side), float(station.platform_details[face.edge].platform_side)):
			for item: Dictionary in crowds[station.code].get(face.edge, []):
				things.append(["waiting", Rect2(item.s - .2, Civil.EDGE + float(face.platform_width) * .5 + item.across - .2, .4, .4)])
		for one: Array in things:
			seen[one[0]] = seen.get(one[0], 0) + 1
			var by := _past(row, one[1].position.x, one[1].end.x, one[1].end.y)
			if by > .02: faults.append("%s %s at %.0f m is %.2f m past the floor" % [face.edge, one[0], one[1].get_center().x - nav.start, by])
	print("ISLANDS ", seen, " narrow: ", narrow.keys())
	if narrow.is_empty() or seen.get("lamp", 0) < 100 or seen.get("furniture", 0) < 100: return "nothing was looked at: %s" % seen
	return true if faults.is_empty() else "%d: %s" % [faults.size(), "; ".join(faults.slice(0, 12))]

## The walker's map ends where the floor ends, and there is a way along every narrow island all the same.
func test_the_walkers_map_ends_with_the_floor() -> Variant:
	for row: Array in _all():
		var nav = row[2]
		if nav._floor.is_empty(): continue
		var s: float = nav.start + 1.0
		while s < nav.end - 1.0:
			var most := 0.0; var y: float = Civil.EDGE + .21
			while y < Civil.EDGE + nav.width:
				if nav.allowed(Vector2(s, y)): most = y
				y += .05
			if most + nav.RADIUS > Civil.reach(nav.graph, row[1], s, s) + .06: return "%s: one may stand at %.2f m, %.0f m along, where the floor ends at %.2f" % [nav.edge, most, s - nav.start, Civil.reach(nav.graph, row[1], s, s)]
			# (An outer platform that another line's track cuts off may run out to a strip too narrow to stand on.)
			var runs_out: bool = row[1].has("cut")
			if most == 0.0 and row[1].get("island", false): # (or an island's half that goes on where the other has ended)
				var there: float = Bands.closest_s(nav.graph, row[1].partner, nav.graph.position(nav.edge, s)); var span: Vector2 = Civil._span(nav.graph, row[1].partner)
				runs_out = there <= span.x + 1.0 or there >= span.y - 1.0
				# (or it comes up from a place without any floor: Villupuram P8's first metres)
				for end: float in [nav.start, nav.end]: runs_out = runs_out or absf(s - end) < 25.0 and Civil.no_floor(nav.graph, row[1], end)
			if most == 0.0 and runs_out and minf(Civil.reach(nav.graph, row[1], s, s), nav.floor_end(s - .01, s + .01)) < Civil.EDGE + .3 + nav.RADIUS: s += 1.0; continue
			if most == 0.0: return "%s: no way past at %.0f m" % [nav.edge, s - nav.start]
			s += 1.0
	return true

## People at work and walking about keep to the floor too.
func test_station_people_keep_to_the_floor() -> Variant:
	var w: RailWorld = _kit()._w(); var looked := 0; var done := {}
	for row: Array in _all():
		if row[2]._floor.is_empty() or done.has(row[0].code): continue
		done[row[0].code] = true
		for actor: Dictionary in Life.plan(w, row[0], Vector3.ZERO).get("actors", []):
			for spot in actor.get("spots", []):
				var at = spot.get("spot") if spot is Dictionary else spot
				if not at is Vector2: continue
				for other: Array in _all():
					if other[1].edge != actor.get("road", "") or not other[1].get("island", false): continue
					looked += 1
					if _past(other, at.x, at.x, at.y) > .02: return "%s: %s stands %.2f m past the floor" % [actor.road, actor.get("role", "?"), _past(other, at.x, at.x, at.y)]
	print("ISLANDS people looked at: ", looked)
	return true if looked > 20 else "only %d looked at" % looked

## The two halves of a tapering island meet: no slot down the middle for a foot to stop at (or an eye).
func test_the_halves_meet() -> Variant:
	var w: RailWorld = _kit()._w(); var looked := 0
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route); geo.install_railway(w)
	geo.station_sites = preload("res://game/station_building_places.gd").build(w, geo)
	for st: Dictionary in w.stations:
		if not st.code in ["MEJ", "MDU", "KYJ"]: continue
		var net = preload("res://game/station_walk.gd").build(w, st, geo)
		for nav in net.navs:
			if nav._floor.is_empty(): continue
			var face: Dictionary = Bands.face(st, nav.edge)
			var s: float = nav.start + 2.0
			while s < nav.end - 2.0:
				var half := Civil.width_at(w.graph, face, s, s)
				# (Only where the other half is there too: the two need not begin at the same metre.)
				var there: float = Bands.closest_s(w.graph, face.partner, w.graph.position(nav.edge, s))
				var span := preload("res://sim/berth_clearance.gd").platform_span(w, face.partner)
				if half < float(face.platform_width) and there > span.x + 2.0 and there < span.y - 2.0:
					looked += 1
					for y: float in [-.12, -.06, 0.0, .06, .12]:
						var p: Vector3 = nav.point(Vector2(s, Civil.EDGE + half + y), net.origin)
						if net._floor(p.x, p.z, p.y - .4, p.y + .4) < 0: return "%s: no floor %.2f m from the middle of the island, %.0f m along (half %.2f; the other platform %.0f of %s)" % [nav.edge, y, s - nav.start, half, there, span]
				s += 1.0
	return true if looked > 200 else "only %d looked at" % looked

## The legs of the yellow nameboards are on the walker's map where they are drawn (geographic_railway_chunk.gd nameboards()):
## 1,623 of 1,643 were not, one walked through them everywhere and into others at the platform's back edge. (Left: a strip at
## Vanchi Maniyachchi with no room beside them: where no way past is left one walks by all the same, platform_navigation.gd
## _board_legs(), so those are not counted; and DAVM P1, without the railway into Chennai.)
func test_the_nameboards_legs_are_where_they_are_drawn() -> Variant:
	var w: RailWorld = _kit()._w(); var legs := 0; var past := 0; var missing := []; var boards := {}
	for row: Array in _all():
		var station: Dictionary = row[0]; var nav = row[2]
		if not boards.has(station.code): boards[station.code] = preload("res://game/geographic_railway_chunk.gd").nameboards(w, station)
		for board: Dictionary in boards[station.code]:
			for x: float in [-2.4, 2.4]:
				var p: Vector3 = board.position + board.basis.x * x; var s: float = Bands.closest_s(w.graph, nav.edge, p)
				var right: Vector3 = w.graph.tangent(nav.edge, s, 1).cross(Vector3.UP) * float(row[1].platform_side)
				var y: float = (p - w.graph.position(nav.edge, s)).dot(right)
				if s < nav.start or s > nav.end or y < 2.3 or y > 1.8 + nav.width: continue
				legs += 1
				if minf(y - 2.02, nav.floor_end(s, s) - y) - .07 - nav.RADIUS * 2.0 < nav.BOARD_PAST + .02: past += 1; continue
				if nav.allowed(Vector2(s, y)): missing.append("%s at %.0f m" % [nav.edge, s - nav.start])
	return true if legs > 1500 and past < legs * .02 and missing.size() <= (0 if Bands.chennai() else 4) else "%d of %d, %d without a way past: %s" % [missing.size(), legs, past, missing.slice(0, 12)]

## The roof of an island follows its floor: nothing of a shed as it is drawn, sheet, frame, gutter or pipe, reaches further over
## the other road than the usual half metre (it was 5.8 m past the coping at Madurai P7/P8), and the near eave stays where it was.
func test_no_shed_reaches_over_the_next_track() -> Variant:
	var w: RailWorld = _kit()._w(); var islands := 0; var points := 0; var over := {}; var short := {}
	for station: Dictionary in w.stations:
		for face: Dictionary in Bands.faces(station):
			if not Bands.usable(face) or not face.get("island", false) or not face.primary: continue
			var runs := Civil.shed_runs(w.graph, station, face)
			if runs.is_empty(): continue
			islands += 1
			var batch = preload("res://game/geographic_mesh.gd").new(); var from: Vector3 = w.graph.position(face.edge, runs[0][0])
			Civil.shelters(batch, w.graph, station, face, from)
			var near := INF
			for surface: String in batch.surfaces:
				var at: PackedVector3Array = (batch.surfaces[surface] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]
				for i in range(0, at.size(), 7 if surface != "roof" else 1):
					var p := at[i] + from; var s: float = Bands.closest_s(w.graph, face.edge, p)
					var out: float = (p - w.graph.position(face.edge, s)).dot(w.graph.tangent(face.edge, s, 1).cross(Vector3.UP) * float(face.platform_side))
					points += 1; near = minf(near, out)
					var past: float = out - Civil.reach(w.graph, face, s, s) - Civil.EAVE_OVER
					if past > .35: over[face.edge] = maxf(over.get(face.edge, 0.0), past)
			if absf(near - (Civil.EDGE - Civil.EAVE_OVER)) > .35: short[face.edge] = near
	return true if islands > 20 and over.is_empty() and short.is_empty() else "%d islands, %d points; past by: %s; near eave: %s" % [islands, points, over, short]
