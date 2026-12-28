extends SceneTree
## Rows for game/bridge_end_banks.gd: every bridge end where the bank stops in an upright face. A side is
## not lowered where another track or a road stands on it: a level wall holds it there, but for the roads that run through.
##   <godot> --headless --path . --script res://tools/build_bridge_end_banks.gd [-- --only=xz:x,z;x,z]
const Ends := preload("res://game/bridge_end_banks.gd")
const Roads := preload("res://game/geographic_road_surface.gd")
const Lanes := preload("res://game/road_traffic_lanes.gd")
const Earthworks := preload("res://game/geographic_earthworks.gd")
const LEAST := 1.5
const LONG := 40.0      # m from the outermost track to which a level wall may run
const WIDE := 90.0      # m beyond the wall's near end to which a bank may be lowered (a station's is 40 m wide)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES", "1")
	Ends.use([])
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			for t in a.get_slice("=", 1).split(";"): only.append(Vector2(t.get_slice(",", 0).to_float(), t.get_slice(",", 1).to_float()))
	var world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	var geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world)
	geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
	geo.road_reservations = preload("res://game/geographic_road_reservations.gd").new(world, geo.station_sites)

	var layout = preload("res://game/geographic_ohe_layout.gd").new(world)
	var tracks := {}
	for id: String in world.graph.edges:
		var e: Dictionary = world.graph.edges[id]
		for s in range(0, ceili(e.length) + 1, 3):
			var p: Vector3 = world.graph.position(id, minf(s, e.length)); var key := Vector2i(floori(p.x / 32), floori(p.z / 32))
			if not tracks.has(key): tracks[key] = PackedVector3Array()
			tracks[key].append(p)
	var rows := []; var left := []; var ends := 0; var sides := 0; var kept := {track = 0, road = 0, open = 0}; var water := 0; var lengths := 0.0; var widest := 0.0
	var held := {track = 0, road = 0, open = 0}; var level := 0.0; var gaps := 0.0; var closed := 0.0
	for id: String in world.graph.edges:
		var e: Dictionary = world.graph.edges[id]
		for key in range(floori(minf(e.chainage_start, e.chainage_end) / 500), floori(maxf(e.chainage_start, e.chainage_end) / 500) + 1):
			for span: Dictionary in geo.bridge_bins.get(key, []):
				if floori(span.start / 500) != key and key != floori(minf(e.chainage_start, e.chainage_end) / 500): continue
				for way: int in [-1, 1]:
					var chain: float = span.start if way < 0 else span.end
					var s: float = (chain - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length
					if s < 1.0 or s > e.length - 1.0: continue
					var section: Dictionary = layout.section(id, chain, Vector3.ZERO)
					if section.is_empty() or not preload("res://game/flyover_works.gd").at(chain).is_empty(): continue
					ends += 1
					var p: Vector3 = world.graph.position(id, s); var at := Vector2(p.x, p.z)
					if not only.is_empty() and not only.any(func(o: Vector2) -> bool: return o.distance_to(at) < 60.0): continue
					var t: Vector3 = world.graph.tangent(id, s, 1) * signf(e.chainage_end - e.chainage_start) * way
					var u := Vector2(t.x, t.z).normalized(); var r := Vector2(-u.y, u.x)
					var far := [0.0, 0.0]
					for q: Vector3 in section.points:
						var b := (Vector2(q.x, q.z) - at).dot(r); far[0] = maxf(far[0], -b); far[1] = maxf(far[1], b)
					var row := {at = [snappedf(at.x, .01), snappedf(at.y, .01)], u = [snappedf(u.x, .0001), snappedf(u.y, .0001)], chain = snappedf(chain, .01), top = snappedf(p.y - .15, .01), edge = id, sides = [null, null], walls = []}
					for k in 2:
						var sign := -1.0 if k == 0 else 1.0; var from: float = far[k] + 4.0
						var length := 0.0; var floor_y := INF; var step := 0.0
						for m in range(1, 40):
							var out := m * .5 + .5
							var front := at - u * 1.5 + r * sign * (from + out); var land := at + u * 2.5 + r * sign * (from + out)
							var y: float = geo.ground_at(front.x, front.y); var had: float = geo.ground_at(land.x, land.y)
							if had - y < LEAST and m > 2: break
							if had - y >= LEAST: floor_y = minf(floor_y, y); step = maxf(step, had - y)
							if minf(had, maxf(p.y - .15 - out / Ends.SIDE, geo.height_at(land.x, land.y))) - y < .4: break
							length = out
						if length < 1.5 or not is_finite(floor_y): continue
						row.sides[k] = [snappedf(from, .01), snappedf(floor_y, .01), length, snappedf(step, .01), 0.0]
						var why := _fit(geo, tracks, row, k)
						if why != "":
							row.sides[k] = null
							var walls := _level(geo, tracks, at, u, r, from, sign)
							for wall: Array in walls: level += wall[1] - wall[0]
							if walls.is_empty(): kept[why] += 1; left.append([snappedf(chain, .01), step, why])
							else: row.walls.append_array(walls); held[why] += 1; gaps += _gap; closed += _closed
							continue
						var line := []; var parts := maxi(2, ceili(length / 2.5))
						for m in parts + 1:
							var out := length * m / parts
							var front := at - u * 1.5 + r * sign * (from + out); var land := at + u * .4 + r * sign * (from + out)
							var foot: float = minf(geo.ground_at(front.x, front.y), p.y - 1.0)
							line.append([snappedf(clampf(maxf(p.y - .15 - out / Ends.SIDE, minf(geo.height_at(land.x, land.y), geo.ground_at(land.x + u.x * 2.0, land.y + u.y * 2.0))), foot + .3, p.y - .15), .01), snappedf(foot, .01)])
						row.sides[k].append(line)
						sides += 1; lengths += length; widest = maxf(widest, row.sides[k][4])
					if row.sides[0] != null or row.sides[1] != null or not row.walls.is_empty():
						rows.append(row)
						if span.get("water_height") != null: water += 1
	# Where a stream runs over a tunnel's mouth (geographic_data.gd leaves the bridge guessed from it out).
	var hills := []
	for span: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/routes/kerala_coast/structures.json")).bridges:
		if span.mapped_bridge or geo.bridges.any(func(b: Dictionary) -> bool: return b.start == span.start): continue
		var c: float = (span.start + span.end) * .5
		for id: String in world.graph.edges:
			var e: Dictionary = world.graph.edges[id]
			if "_DEPOT_" in id or c < minf(e.chainage_start, e.chainage_end) or c > maxf(e.chainage_start, e.chainage_end): continue
			var s: float = (c - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length
			var p: Vector3 = world.graph.position(id, s); var t: Vector3 = world.graph.tangent(id, s, 1); var u := Vector2(t.x, t.z).normalized()
			hills.append([snappedf(p.x, .01), snappedf(p.z, .01), snappedf((span.end - span.start) * .5 + 14.0, .1), snappedf(u.x, .0001), snappedf(u.y, .0001)]); break
	print("HILLS ", hills)
	var file := FileAccess.open(Ends.FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify({ends = rows, left = left, hills = hills}) + "\n"); file.close()
	print("LEVEL walls instead: %s, %.0f m, %.0f m of gaps for roads and tracks, %.0f m closed where a road ends" % [held, level, gaps, closed])
	print("ENDS %d of %d ends, %d sides, %d by water, walls %.0f m in all; sides left: %s; fine cells %d, widest %.0f m" % [rows.size(), ends, sides, water, lengths, kept, (func(): Ends.use(rows); return Ends.cells().size()).call(), widest])
	quit()

## The stretches of the upright face a level wall can hold without lowering anything: none where a road (its half width
## and 1.2 m), a track or a house stands within the wall or the three metres behind it. A road that is not drawn
## through the face (too steep: it ends there) does not count: the wall closes its gap.
var _gap := 0.0
var _closed := 0.0
var _drawn := {}  # tile and way -> the pieces of the road that are drawn, absolute
## Where along r a road holds the wall's strip open: where a drawn piece of it lies in the strip. A piece that breaks
## off within the strip, for the ground is too steep there, does not (one that ends at its own last node does).
func _open(geo, key: Vector2i, f: Dictionary, at: Vector2, u: Vector2, r: Vector2, half: float) -> Array:
	var name := [key, f.id]
	if not _drawn.has(name):
		var features: Array = _tile(geo, key).get("features", []); var pieces := []
		var c := Lanes.Context.new(); c.geo = geo; c.origin = Vector3(key.x * 512, 0, key.y * 512); c.tile_features = features
		if not _helpers.has(key): _helpers[key] = [Lanes.RoadWater.new(features), Lanes.Level.new(geo, key, features)]
		var corner := Vector2(key * 512)
		for line: Array in c._lines(f.geometry):
			for piece: Dictionary in Lanes._pieces(c, f, line, {}, _helpers[key][0], _helpers[key][1]):
				var points: Array = piece.points.map(func(q: Vector3) -> Vector2: return Vector2(q.x, q.z) + corner)
				var nodes := [Vector2(line[0][0], line[0][1]) + corner, Vector2(line[-1][0], line[-1][1]) + corner]
				pieces.append([points, nodes.any(func(n: Vector2) -> bool: return n.distance_to(points[0]) < .5), nodes.any(func(n: Vector2) -> bool: return n.distance_to(points[-1]) < .5)])
		_drawn[name] = pieces
	var out := []
	for piece: Array in _drawn[name]:
		var fine := []
		for i in range(1, piece[0].size()):
			var a: Vector2 = piece[0][i - 1]; var b: Vector2 = piece[0][i]; var parts := maxi(1, ceili(a.distance_to(b)))
			for m in parts: fine.append(a.lerp(b, float(m) / parts))
		fine.append(piece[0][-1])
		var stay := []; var first := 0
		for i in fine.size() + 1:
			var v: Vector2 = fine[i] - at if i < fine.size() else Vector2.INF
			if i < fine.size() and v.dot(u) > -half and v.dot(u) < Ends.BEHIND + half and absf(v.dot(r)) < 60.0:
				if stay.is_empty(): first = i
				stay.append(v.dot(r)); continue
			if stay.is_empty(): continue
			if (first > 0 or piece[1]) and (i < fine.size() or piece[2]): out.append_array(stay)
			stay = []
	return out
var _helpers := {}
func _level(geo, tracks: Dictionary, at: Vector2, u: Vector2, r: Vector2, from: float, sign: float) -> Array:
	var taken := []  # [metres along r, half width]
	var ended := []
	for x in range(floori((at.x - 60) / 32), floori((at.x + 60) / 32) + 1):
		for z in range(floori((at.y - 60) / 32), floori((at.y + 60) / 32) + 1):
			for q: Vector3 in tracks.get(Vector2i(x, z), []):
				var v := Vector2(q.x, q.z) - at
				if v.dot(u) > -3.5 and v.dot(u) < Ends.BEHIND + 4.0: taken.append([v.dot(r), 4.0])
	for x in range(floori((at.x - 60) / 512), floori((at.x + 60) / 512) + 1):
		for z in range(floori((at.y - 60) / 512), floori((at.y + 60) / 512) + 1):
			var corner := Vector2(x, z) * 512.0 - at
			for f: Dictionary in _tile(geo, Vector2i(x, z)).get("features", []):
				var kind := str(f.get("tags", {}).get("highway", ""))
				if f.kind == "road" and (kind in Earthworks.UNDERPASS_SKIP or str(f.tags.get("bridge", "no")) != "no"): continue
				if f.kind != "road" and f.kind != "building": continue
				var half: float = float(Roads.WIDTHS.get(kind, 4.0)) * .5 + 1.2 if f.kind == "road" else 1.0
				var lines: Array = [f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates if f.geometry.type in ["MultiLineString", "Polygon"] else []
				var crosses := false
				for line: Array in lines:
					for i in range(1, line.size()):
						var a := Vector2(line[i - 1][0], line[i - 1][1]) + corner; var b := Vector2(line[i][0], line[i][1]) + corner
						if a.length() > a.distance_to(b) + 60.0: continue
						for m in ceili(a.distance_to(b)) + 1:
							var v := a.move_toward(b, m)
							if v.dot(u) > -half and v.dot(u) < Ends.BEHIND + half:
								if f.kind == "road": ended.append([v.dot(r), half]); crosses = true
								else: taken.append([v.dot(r), half])
				if crosses:
					for b: float in _open(geo, Vector2i(x, z), f, at, u, r, half): taken.append([b, half])
	var out := []; var line := []; var first := 0.0; var floor_y := INF; _gap = 0.0; _closed = 0.0; var parts := ceili((LONG - from) / .5); var missed := 0
	for m in parts + 1:
		var b := from + m * .5
		var front := at - u * 1.5 + r * sign * b; var land := at + u * 2.5 + r * sign * b
		var foot: float = geo.ground_at(front.x, front.y); var top: float = geo.ground_at(land.x, land.y)
		var free: bool = top - foot >= .8 and m < parts
		if free and taken.any(func(t: Array) -> bool: return absf(t[0] - sign * b) < t[1]): free = false; _gap += .5
		if free:
			if line.is_empty(): first = b
			if ended.any(func(t: Array) -> bool: return absf(t[0] - sign * b) < t[1]): _closed += .5
			line.append([top, foot]); floor_y = minf(floor_y, foot)
		elif not line.is_empty():
			if line.size() > 3 and line.any(func(h: Array) -> bool: return h[0] - h[1] >= LEAST):
				var last := first + (line.size() - 1) * .5; var heights := []; var pieces := maxi(1, ceili((last - first) / 2.5))
				for i in pieces + 1:
					var h: Array = line[mini(line.size() - 1, roundi((line.size() - 1) * float(i) / pieces))]
					heights.append([snappedf(h[0], .01), snappedf(h[1], .01)])
				if sign < 0.0: heights.reverse()
				out.append([snappedf(-last if sign < 0.0 else first, .01), snappedf(-first if sign < 0.0 else last, .01), snappedf(floor_y, .01), heights])
			line = []; floor_y = INF
	return out

## How far out the ground is really lowered, into the row; and what would lose its ground there.
func _fit(geo, tracks: Dictionary, row: Dictionary, k: int) -> String:
	var at := Vector2(row.at[0], row.at[1]); var u := Vector2(row.u[0], row.u[1]); var r := Vector2(-u.y, u.x) * (-1.0 if k == 0 else 1.0)
	var from: float = row.sides[k][0]
	var places := []
	for a: float in [1.0, 4.0, 10.0, 16.0, 22.0, 28.0]:
		var b := 0.0
		while b < WIDE: b += 2.0; places.append(at + u * a + r * (from + b))
	row.sides[k][4] = 1000.0
	var lost := _lost(geo, row, places); var wide: float = float(row.sides[k][2]) + 4.0
	for i in places.size():
		if lost[i] > 1.2: wide = maxf(wide, (places[i] - at).dot(r) - from + 2.0)
	if wide >= WIDE: return "open"
	wide += Ends.FADE
	row.sides[k][4] = snappedf(wide, .01)
	var box := Rect2(at, Vector2.ZERO)
	for a: float in [0.0, Ends.REACH]:
		for b: float in [from, from + wide]: box = box.expand(at + u * a + r * b)
	places = []
	for x in range(floori(box.position.x / 32), floori(box.end.x / 32) + 1):
		for z in range(floori(box.position.y / 32), floori(box.end.y / 32) + 1):
			for q: Vector3 in tracks.get(Vector2i(x, z), []): places.append(Vector2(q.x, q.z))
	if _lost(geo, row, places).any(func(v: float) -> bool: return v > .05): return "track"
	places = []
	for x in range(floori(box.position.x / 512), floori(box.end.x / 512) + 1):
		for z in range(floori(box.position.y / 512), floori(box.end.y / 512) + 1):
			var key := Vector2i(x, z)
			for f: Dictionary in _tile(geo, key).get("features", []):
				if f.kind != "road" or f.geometry.get("type", "") != "LineString" or str(f.get("tags", {}).get("highway", "")) in Earthworks.UNDERPASS_SKIP: continue
				var line: Array = f.geometry.coordinates
				for i in range(1, line.size()):
					var p := Vector2(line[i - 1][0], line[i - 1][1]) + Vector2(key * 512); var q := Vector2(line[i][0], line[i][1]) + Vector2(key * 512)
					if not box.grow(4.0).intersects(Rect2(p, Vector2.ZERO).expand(q), true): continue
					for m in ceili(p.distance_to(q) / 2.0) + 1: places.append(p.move_toward(q, m * 2.0))
	# (the road through the opening itself lies in its cutting, before the wall;
	# but none may run into the wall itself)
	for i in range(1, places.size()):
		var p: Vector2 = places[i - 1]; var q: Vector2 = places[i]
		if p.distance_to(q) < 2.1 and Geometry2D.segment_intersects_segment(p, q, at + r * (from - 1.0), at + r * (from + float(row.sides[k][2]) + 2.0)) != null: return "road"
	places = places.filter(func(p: Vector2) -> bool: return (p - at).dot(u) > 2.0)
	if _lost(geo, row, places).any(func(v: float) -> bool: return v > .3): return "road"
	return ""

var _tiles := {}
func _tile(geo, key: Vector2i) -> Dictionary:
	if not _tiles.has(key): _tiles[key] = geo.tile(key)
	return _tiles[key]

func _lost(geo, row: Dictionary, places: Array) -> Array:
	var had := places.map(func(p: Vector2) -> float: return geo.ground_at(p.x, p.y))
	Ends.use([row])
	var out := range(places.size()).map(func(i: int) -> float: return had[i] - Ends.ground(geo, places[i].x, places[i].y, had[i]))
	Ends.use([])
	return out
