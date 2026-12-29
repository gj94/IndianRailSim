extends RefCounted
## The banks and walls at bridge ends (game/bridge_end_banks.gd, docs/flyover-works.md).
const Ends := preload("res://game/bridge_end_banks.gd")
const GeoData := preload("res://game/geographic_data.gd")

static var _made: Array = []
static func _world() -> Array:
	# (The runner starts each test on the old map, and the land is read by the same switches.)
	var Kerala := preload("res://sim/layouts/kerala_coast.gd")
	Kerala.todays_railway(false)
	if _made.is_empty():
		var w = Kerala.build(true)
		var geo = GeoData.new(w.scenery.route)
		geo.install_railway(w)
		_made = [w, geo]
	return _made

static func _ends() -> Array:
	var out := {}
	for list: Array in Ends.bins().values():
		for end: Dictionary in list: out[end] = true
	return out.keys()

## The file is of the railway as it is built now.
func test_the_rows_fit_the_railway():
	var w: RailWorld = _world()[0]
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(Ends.FILE)).ends
	for row: Dictionary in rows:
		if not w.graph.edges.has(row.edge): return "%s is gone: run tools/build_bridge_end_banks.gd" % row.edge
		var e: Dictionary = w.graph.edges[row.edge]
		var p: Vector3 = w.graph.position(row.edge, (row.chain - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length)
		if Vector2(p.x, p.z).distance_to(Vector2(row.at[0], row.at[1])) > .3 or absf(p.y - .15 - row.top) > .3: return "%s has moved: run tools/build_bridge_end_banks.gd" % row.edge
	return true if rows.size() > 300 else "only %d rows" % rows.size()

## Every way the game asks for the ground gives the same height there: the native library's and the script's, a
## worker's copy, a tile as it is drawn, the ghat's own profile and the weather's map.
func test_every_path_gives_the_same_ground():
	var geo = _world()[1]
	if geo._native_ground() == null: return "no native library"
	var worker = GeoData.new(_world()[0].scenery.route, geo)
	worker.share_railway(geo); worker.station_sites = geo.station_sites
	var changed := 0; var looked := 0; var rain := 0
	var ends := _ends()
	for i in range(0, ends.size(), 12):
		var end: Dictionary = ends[i]
		var key := Vector2i(floori(end.at.x / 512), floori(end.at.y / 512))
		var chunk = preload("res://game/geographic_scenery_chunk.gd").new(geo, {}, null)
		chunk.origin = Vector3(key.x * 512, 0, key.y * 512)
		var job = preload("res://game/weather_ground_land.gd").Job.new()
		job.geo = geo; job.roots = geo.scenery_roots if geo.elevation_roots == null else geo.elevation_roots
		var level = preload("res://game/weather_ground_land.gd").Level.new(16, 8.0)
		level.ix0 = floori(end.at.x / 8) - 8; level.iz0 = floori(end.at.y / 8) - 8
		job._heights(level, true)
		var plain = preload("res://game/weather_ground_land.gd").Level.new(16, 8.0)
		plain.ix0 = level.ix0; plain.iz0 = level.iz0
		var bins: Dictionary = Ends.swap({}); job._heights(plain, true); Ends.swap(bins)
		for a: float in [-6.0, -1.0, 1.0, 2.5, 5.0, 11.0, 22.0, 33.0]:
			for b: float in [-22.0, -14.0, -10.0, -7.0, -4.0, 0.0, 4.0, 7.0, 10.0, 14.0, 22.0]:
				var p: Vector2 = end.at + end.u * a + end.r * b
				var y: float = geo.ground_at(p.x, p.y); looked += 1
				for other: Array in [["script", geo._script_ground(p.x, p.y)], ["worker", worker.ground_at(p.x, p.y)], ["tile", chunk._ground(p.x - chunk.origin.x, p.y - chunk.origin.z)]]:
					if absf(other[1] - y) > .03: return "%s: %.2f, native %.2f at %.1f, %.1f" % [other[0], other[1], y, p.x, p.y]
				var kept: Dictionary = Ends.swap({}); var had: float = geo.ground_at(p.x, p.y); Ends.swap(kept)
				if absf(had - y) > .3: changed += 1
		for k in 256:
			var x: float = (level.ix0 + k % 16 + .5) * 8.0; var z: float = (level.iz0 + k / 16 + .5) * 8.0
			var kept: Dictionary = Ends.swap({}); var had: float = geo.ground_at(x, z); Ends.swap(kept)
			var y: float = geo.ground_at(x, z)
			if absf(had - y) < .3: continue
			rain += 1
			# (its map leaves out roads' cuttings and the stations' sites; elsewhere no further off than it was)
			if absf(level.h[k] - y) > absf(plain.h[k] - had) + .1 and geo._made_ground(x, z, 0.0) == Ends.ground(geo, x, z, 0.0) and not _cut(geo, x, z): return "the weather's map: %.2f, ground %.2f at %.1f, %.1f" % [level.h[k], y, x, z]
	if changed < 200 or rain < 20: return "too few places on changed ground: %d of %d, weather %d" % [changed, looked, rain]
	return true

static func _cut(geo, x: float, z: float) -> bool:
	var E := preload("res://game/geographic_earthworks.gd")
	return E.underpass(geo, x, z, geo.nearest_rail(x, z), 100000.0) < 99999.0

## The ghat works' own short cut to the ground (ghat_works.gd ground_beside).
func test_the_ghats_profile_is_the_ground():
	var w: RailWorld = _world()[0]; var geo = _world()[1]; var looked := 0
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(Ends.FILE)).ends:
		var e: Dictionary = w.graph.edges[row.edge]; var scale: float = e.length / (e.chainage_end - e.chainage_start)
		var u := Vector2(row.u[0], row.u[1])
		for a: float in [6.0, 12.0]:
			for k in 2:
				if row.sides[k] == null: continue
				var way: float = signf(w.graph.tangent(row.edge, (row.chain - e.chainage_start) * scale, 1).dot(Vector3(u.x, 0, u.y))) * signf(scale)
				var s: float = row.chain + way * a / absf(scale)
				var at: float = (s - e.chainage_start) * scale
				if at < 1.0 or at > e.length - 1.0 or not geo.bridge_at(s).is_empty(): continue
				var p: Vector3 = w.graph.position(row.edge, at); var right: Vector3 = w.graph.tangent(row.edge, at, 1).cross(Vector3.UP).normalized()
				for d: float in [6.0, 9.0]:
					for side: float in [-1.0, 1.0]:
						var q := p + right * side * d
						var rail: Dictionary = geo.nearest_rail(q.x, q.z)
						if absf(rail.distance - d) > .05 or absf(rail.s - s) > .5 or _cut(geo, q.x, q.z): continue
						if geo._made_ground(q.x, q.z, 0.0) != Ends.ground(geo, q.x, q.z, 0.0): continue
						var y: float = geo.ground_at(q.x, q.z); looked += 1
						var short: float = preload("res://game/ghat_works.gd").ground_beside({geo = geo}, {p = p, right = right}, s, side, d)
						if absf(short - y) > .1: return "%s: %.2f, ground %.2f" % [row.edge, short, y]
	return true if looked > 100 else "only %d places" % looked

## The tracks keep their bed, and nothing stands within 2.2 m of one.
func test_the_tracks_keep_their_bed():
	var w: RailWorld = _world()[0]; var geo = _world()[1]
	for end: Dictionary in _ends():
		for id: String in w.graph.edges:
			var e: Dictionary = w.graph.edges[id]
			if end.chain < minf(e.chainage_start, e.chainage_end) or end.chain > maxf(e.chainage_start, e.chainage_end): continue
			for a in range(-40, 41, 4):
				var s: float = (end.chain - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length + a
				if s < 0.0 or s > e.length: continue
				var p: Vector3 = w.graph.position(id, s)
				for k in 2:
					if end.sides[k] == null: continue
					var v: Vector2 = Vector2(p.x, p.z) - end.at; var b := v.dot(end.r) * (-1.0 if k == 0 else 1.0)
					if absf(v.dot(end.u)) < 1.0 and b > float(end.sides[k][0]) - 2.2 and b < float(end.sides[k][0]) + float(end.sides[k][2]) + 2.2: return "the wall at %.0f stands at %s" % [end.chain, id]
				var y: float = geo.ground_at(p.x, p.z)
				var kept: Dictionary = Ends.swap({}); var had: float = geo.ground_at(p.x, p.z); Ends.swap(kept)
				if had - y > .05: return "%s lost %.2f m of its bed at %.0f, %.0f" % [id, had - y, p.x, p.z]
	return true

## A path or a stream ends at a wall's foot; everything else on the tile stays as it was.
func test_a_path_does_not_climb_a_wall():
	_world()
	var end: Dictionary = {}
	for e: Dictionary in _ends():
		var q: Vector2 = e.at.posmod(512.0)
		if e.sides[1] != null and q.x > 60 and q.x < 450 and q.y > 60 and q.y < 450: end = e; break
	var corner := Vector3(floorf(end.at.x / 512) * 512, 0, floorf(end.at.y / 512) * 512)
	var at: Vector2 = end.at - Vector2(corner.x, corner.z) + end.r * (float(end.sides[1][0]) + 1.0)
	var a: Vector2 = at - end.u * 20.0; var b: Vector2 = at + end.u * 30.0
	var line := {type = "LineString", coordinates = [[a.x, a.y], [b.x, b.y]]}
	var out: Array = Ends.clipped([{kind = "stream", geometry = line}, {kind = "road", tags = {highway = "path"}, geometry = line}, {kind = "road", tags = {highway = "primary"}, geometry = line}], corner)
	if out.size() != 5: return "%d pieces, not 5" % out.size()
	for piece: Dictionary in out.slice(0, 4):
		for c: Array in piece.geometry.coordinates:
			var in_from_wall: float = (Vector2(c[0], c[1]) - at).dot(end.u)
			if in_from_wall > -.3 and in_from_wall < Ends.BEHIND + 2.3: return "a piece still stands %.1f m behind the wall's face" % in_from_wall
	return true if out[4].geometry == line else "the main road was cut"

## No bridge guessed from a stream in a tunnel (it left a trench across the mouth); the roads over a mouth have a deck.
func test_the_hill_over_a_tunnel_stays():
	var geo = _world()[1]
	const Tunnels := preload("res://game/geographic_tunnels.gd")
	const Surface := preload("res://game/geographic_road_surface.gd")
	for span: Dictionary in geo.bridges:
		if not span.get("mapped_bridge", true) and not Tunnels.at((span.start + span.end) * .5, 5.0).is_empty(): return "a guessed bridge at %.0f, in a tunnel" % span.start
	for place: Vector2 in [Vector2(105776, 185704), Vector2(108780, 191172)]:
		var corner := Vector3(floorf(place.x / 512) * 512, 0, floorf(place.y / 512) * 512); var decks := 0
		for f: Dictionary in Ends.clipped(geo.tile(Vector2i(roundi(corner.x / 512), roundi(corner.z / 512))).features, corner):
			if f.geometry.type != "LineString": continue
			var points: Array[Vector3] = []; var profiled: Array[bool] = []; var line: Array = f.geometry.coordinates
			for i in range(1, line.size()):
				var a := Vector2(line[i - 1][0], line[i - 1][1]); var b := Vector2(line[i][0], line[i][1])
				for m in ceili(a.distance_to(b) / 2.0):
					var q := a.move_toward(b, m * 2.0); var near := q.distance_to(place - Vector2(corner.x, corner.z))
					if f.kind == "stream" and near < 12.0: return "a stream on the track in the tunnel's mouth"
					if near < 60.0: points.append(Vector3(q.x, geo.ground_at(q.x + corner.x, q.y + corner.z), q.y)); profiled.append(false)
			if f.kind == "road" and not Surface.cut_decks({geo = geo, origin = corner}, points, profiled).is_empty(): decks += 1
		if decks == 0: return "no deck over the mouth at %s" % place
	return true

## The level walls: earth held as high as it was, clear of every track.
func test_level_walls_stand_clear_of_tracks():
	var w: RailWorld = _world()[0]; var spots := {}
	for id: String in w.graph.edges:
		for s in range(0, ceili(w.graph.edges[id].length) + 1, 2):
			var p: Vector3 = w.graph.position(id, minf(s, w.graph.edges[id].length)); var key := Vector2i(floori(p.x / 32), floori(p.z / 32))
			if not spots.has(key): spots[key] = []
			spots[key].append(Vector2(p.x, p.z))
	var walls := 0
	for end: Dictionary in _ends():
		for wall: Array in end.walls:
			walls += 1
			var a: Vector2 = end.at + end.r * float(wall[0]); var b: Vector2 = end.at + end.r * float(wall[1])
			for x in range(floori(minf(a.x, b.x) / 32) - 1, floori(maxf(a.x, b.x) / 32) + 2):
				for z in range(floori(minf(a.y, b.y) / 32) - 1, floori(maxf(a.y, b.y) / 32) + 2):
					for p: Vector2 in spots.get(Vector2i(x, z), []):
						if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 2.4: return "a wall %.1f m from a track at %s" % [p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)), p]
	return true if walls > 100 else "only %d level walls" % walls

## A wall closes the gap where a road ends at the face and stays open where one is drawn through it.
func test_walls_close_only_roads_that_end():
	var geo = _world()[1]
	const Lanes := preload("res://game/road_traffic_lanes.gd")
	const Roads := preload("res://game/geographic_road_surface.gd")
	if geo.road_profiles == null: geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
	if geo.road_reservations == null: geo.road_reservations = preload("res://game/geographic_road_reservations.gd").new(_world()[0], geo.station_sites)
	var ended := 0; var open := 0; var lane_closed := false
	for end: Dictionary in _ends():
		if end.walls.is_empty(): continue
		var key := Vector2i(floori(end.at.x / 512), floori(end.at.y / 512)); var corner := Vector2(key * 512)
		var features: Array = geo.tile(key).get("features", [])
		var c := Lanes.Context.new(); c.geo = geo; c.origin = Vector3(corner.x, 0, corner.y); c.tile_features = features
		var water = null; var level = null
		for f: Dictionary in features:
			if f.kind != "road" or str(f.tags.get("highway", "")) in preload("res://game/geographic_earthworks.gd").UNDERPASS_SKIP or str(f.tags.get("bridge", "no")) != "no": continue
			for line: Array in c._lines(f.geometry):
				var crossed := -1; var along := 0.0
				for i in range(1, line.size()):
					var a := Vector2(line[i - 1][0], line[i - 1][1]) + corner; var b := Vector2(line[i][0], line[i][1]) + corner
					for k in end.walls.size():
						var x = Geometry2D.segment_intersects_segment(a, b, end.at + end.r * float(end.walls[k][0]), end.at + end.r * float(end.walls[k][1]))
						if x != null: crossed = k
					var y = Geometry2D.segment_intersects_segment(a, b, end.at - end.r * 40.0, end.at + end.r * 40.0)
					if y != null and crossed < 0: along = (y - end.at).dot(end.r)
				if crossed < 0 and along == 0.0: continue
				if water == null: water = Lanes.RoadWater.new(features); level = Lanes.Level.new(geo, key, features)
				var drawn := false
				for piece: Dictionary in Lanes._pieces(c, f, line, {}, water, level):
					var before := false; var at_wall := false
					for i in piece.points.size():
						var v: Vector2 = Vector2(piece.points[i].x, piece.points[i].z) + corner - end.at
						if i > 0:
							var a: Vector2 = Vector2(piece.points[i - 1].x, piece.points[i - 1].z) + corner; var b: Vector2 = v + end.at
							for wall: Array in end.walls:
								if Geometry2D.segment_intersects_segment(a, b, end.at + end.r * float(wall[0]), end.at + end.r * float(wall[1])) != null: at_wall = true
							if Geometry2D.segment_intersects_segment(a, b, end.at - end.r * 40.0, end.at + end.r * 40.0) != null: drawn = true
						# (its last few metres may reach into the pitching; from one side to the other it may not)
						if absf(v.dot(end.r)) < 45.0 and v.dot(end.u) < -3.0 and v.dot(end.u) > -12.0: before = true
						if at_wall and before and v.dot(end.u) > 7.0 and v.dot(end.u) < 12.0 and absf(v.dot(end.r)) < 45.0: return "%s is drawn through a wall at %s" % [f.id, end.at]
				if crossed >= 0:
					ended += 1
					if end.at.distance_to(Vector2(42525, -94177)) < 40.0: lane_closed = true
				elif drawn and absf(along) > 4.0: open += 1
	if not lane_closed: return "the lane's gap at 42525, -94177 is open"
	return true if ended >= 30 and open > 10 else "%d roads end at a wall, %d run through beside one" % [ended, open]

## A car crosses on the deck before Eraniel's tunnel and on the one over Kuzhithurai's.
func test_a_car_crosses_the_tunnel_mouths_on_the_deck():
	var geo = _world()[1]
	const Lanes := preload("res://game/road_traffic_lanes.gd")
	const Sim := preload("res://game/road_traffic_sim.gd")
	const Tunnels := preload("res://game/geographic_tunnels.gd")
	if geo.road_profiles == null: geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
	for spot: Vector2 in [Vector2(108780, 191172), Vector2(105776, 185704)]:
		var key := Vector2i(floori(spot.x / 512), floori(spot.y / 512))
		var sim := Sim.new(7); sim.warmed = true; sim.amount = 0.0; sim.camera = spot; sim.forward = Vector2(1, 0)
		sim._anchor(); var anchor := Vector2(sim.anchor_x, sim.anchor_z)
		sim.add_tile(key, Lanes.build(geo, key))
		var lane: Sim.Lane = null; var at := 0.0; var best := 5.0
		for l: Sim.Lane in sim.lanes:
			var s := 0.0
			while s < l.length:
				var p := Sim.lane_point(l, s); var d := (Vector2(p.x, p.z) + anchor).distance_to(spot)
				if d < best: best = d; lane = l; at = s
				s += 1.0
		if lane == null: return "no lane over the mouth at %s" % spot
		var car := sim.place(lane, maxf(0.0, at - 40.0), 0, 8.0); var rail: float = geo.nearest_rail(spot.x, spot.y).height
		var deck: float = maxf(geo.height_at(spot.x, spot.y), rail - .15 + 6.5) + .07; var nearest := INF; var over := NAN; var t := 0.0
		while t < 25.0 and car in sim.cars:
			sim.step(.1); t += .1
			if car.lane == null: break
			var p: Vector3 = sim._path_point(car, car.s); var d := (Vector2(p.x, p.z) + anchor).distance_to(spot)
			if d < nearest: nearest = d; over = p.y
			if d < 12.0 and p.y < deck - 1.5: return "the car is %.1f m under the deck at %s" % [deck - p.y, p]
		sim.dispose()
		if nearest > 5.0: return "the car did not reach the mouth at %s (%.0f m)" % [spot, nearest]
		print("CAR over the mouth at %s: %.2f m above the rail, deck %.2f" % [spot, over - rail, deck - rail])
		# Nothing of the tunnel lies over the road: the roof behind the mouth keeps under the land.
		var portal: ArrayMesh = Tunnels._portal(Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 26.0, maxf(9.5, deck - rail + .5), Tunnels.HALF_WIDTH, geo.height_at(spot.x, spot.y) - rail)
		if portal.surface_get_arrays(2)[Mesh.ARRAY_VERTEX][0].y > over - rail: return "the roof at %.2f covers the road at %.2f" % [portal.surface_get_arrays(2)[Mesh.ARRAY_VERTEX][0].y, over - rail]
		if absf(over - deck) > .6: return "the car at %.2f, the deck at %.2f" % [over, deck]
	return true

class Land extends RefCounted:
	var origin := Vector3(512, 0, -1024)
	func _ground(x: float, z: float) -> float: return sin(x * .07) * 1.5 - z * .06

func test_the_earth_behind_a_wall_ends_in_the_drawn_land():
	const Backfill := preload("res://game/backfill.gd")
	var land := Land.new(); var line := []
	for i in 4: line.append({at = Vector2(512 + 100 + i * 5.0, -1024 + 200), back = Vector2(0, 1), from = .3, to = 4.0, level = -10.0})
	var grid: Array = Backfill.points(land, line)
	for i in grid.size():
		for j in 6:
			var p: Vector3 = grid[i][j]; var over: float = p.y - Backfill.drawn(land, Vector2(p.x, p.z)); var rim: bool = i in [0, grid.size() - 1] or j == 5
			if rim and absf(over + Backfill.SUNK) > .001: return "its rim stands %.2f m over the land" % over
			if over < -Backfill.SUNK - .001: return "it lies %.2f m under the land" % -over
			if not rim and j < 3 and p.y < -10.001: return "it is lower than the wall holds"
	# (over the triangles of the land's grid, not over the exact height)
	return true if absf(Backfill.drawn(land, Vector2(16, 24)) - land._ground(16, 24)) < .001 else "the drawn land misses its own corner"
