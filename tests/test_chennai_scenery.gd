extends RefCounted
## The scenery of the railway into Chennai (docs/chennai/scenery.md): there with its switch, not read without it, and what
## the files hold: ground at the rails, no hole in the tiles, yards kept clear, the country as the table says.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Tables := preload("res://game/scenery_tables.gd")
const Regions := preload("res://game/scenery_regions.gd")
const Open := preload("res://game/open_trackside.gd")
const Horizon := preload("res://game/geographic_horizon.gd")
const LINES := "res://data/routes/kerala_coast/lines/"
const ROOT := "res://data/routes/kerala_chennai/"

static func _read(path: String): return JSON.parse_string(FileAccess.get_file_as_string(path))

static func _ours() -> Array:
	var out := ["villupuram"]
	for id in out:
		for more in _read(LINES + id + ".json").get("companions", []):
			if not more in out: out.append(more)
	return out

static func _on(on: bool) -> void:
	Kerala.todays_railway(false); Kerala.chennai_line = on

func test_nothing_is_read_with_the_switch_off():
	_on(false)
	for path: String in [Tables.SHIFTS, Tables.SURFACES, Tables.WORKS, preload("res://game/level_crossing_view.gd").PATH]:
		if not Tables.more(path).is_empty(): return "rows beside %s with the switch off" % path
	var sites: String = preload("res://game/level_crossing_view.gd").sites_path()
	if Tables.gates(sites).size() != _read(sites).crossings.size(): return "more gates than the shared file has"
	Open._ready = false; Open.prepare()
	var strange: Array = Open._packs.filter(func(p): return str(p).begins_with(Open.CHENNAI))
	Open._ready = false
	if not strange.is_empty(): return "house packs of the railway into Chennai with the switch off"
	Regions._ensure()
	if not Regions._country.is_empty(): return "its country is read with the switch off"
	return true

func test_the_ground_lies_at_the_rails():
	_on(true)
	var geo = preload("res://game/geographic_data.gd").new(Kerala.merged().route)
	if not ROOT in geo.scenery_roots: return "the root is not among %s" % [geo.scenery_roots]
	var far := 0; var all := 0; var worst := 0.0
	for id: String in _ours():
		var line: Dictionary = _read(LINES + id + ".json")
		for i in range(0, line.alignment.size(), 40):
			var p: Array = line.alignment[i]
			var off := absf(geo.height_at(float(p[0]), float(p[2])) - float(p[1])); all += 1; worst = maxf(worst, off)
			if off > 4.0: far += 1
	print("  %d places, %d more than 4 m from the rail, worst %.1f m" % [all, far, worst])
	return true if far < all * .02 and worst < 9.0 else "%d of %d places lie over 4 m from the rail, worst %.1f m" % [far, all, worst]

func test_every_track_has_its_tiles():
	var have := {}
	for key: Array in _read(ROOT + "index.json").scenery_tiles: have[Vector2i(key[0], key[1])] = true
	var bare := {}
	for id: String in _ours():
		for p: Array in _read(LINES + id + ".json").alignment:
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var key := Vector2i(floori(float(p[0]) / 512.0) + dx, floori(float(p[2]) / 512.0) + dz)
					if not have.has(key): bare[key] = true
	return true if bare.is_empty() else "%d tiles by the track are missing: %s" % [bare.size(), bare.keys().slice(0, 6)]

func test_the_country_is_the_table():
	_on(true); Regions._ensure()
	var table: Dictionary = _read("res://data/terrain/chennai_country.json")
	for id: String in ["villupuram", "chennai"]:
		var line: Dictionary = _read(LINES + id + ".json")
		for row: Array in table.lines[id]:
			if absf(Regions._on_country(id, float(row[0]) * 1000.0, 1) - float(row[1])) > .001: return "%s km %s is not as dry as the table" % [id, row[0]]
		# (the middle of the main line: past every junction)
		var n: int = line.alignment.size() / 2; var at: Dictionary = Regions.sample(float(line.alignment[n][0]), float(line.alignment[n][2]))
		var said := Regions._on_country(id, float(line.chainage[n]), 1)
		if absf(float(at.east) - said) > .1: return "%s: %.2f dry at its middle, the table says %.2f" % [id, at.east, said]
	# Beach is in Tamil Nadu, 60 m from its northern end none of that in Andhra.
	var chennai: Array = _read(LINES + "chennai.json").alignment
	if Regions.tamil_nadu(float(chennai[-1][0]) - 500.0, float(chennai[-1][2])) < .99: return "Chennai is not in Tamil Nadu"
	return true

## Every yard of the line is clear: no mapped building, water or road on its tracks (but on a bridge), no house or tree of the packs,
## and the ground as the game draws it lies at the rails.
func test_the_yards_are_clear():
	var rooms := {"building": 4.0, "water": 6.0, "stream": 6.0, "road": 3.0}
	var yards := []
	for id: String in ["villupuram", "chennai"]: yards += _read(LINES + id + ".json").get("yards", [])
	if yards.size() < 6: return "only %d yards in the line files" % yards.size()
	_on(true); Open._ready = false; Open.prepare()
	# (The depots' tracks are in the built railway's route, not in the map's.)
	var world = Kerala.build(true); var geo = preload("res://game/geographic_data.gd").new(world.scenery.route); geo.install_railway(world)
	var said := _yards(yards, rooms, geo)
	_on(false); Open._ready = false
	return true if said == "" else said

func _yards(yards: Array, rooms: Dictionary, geo) -> String:
	var packs := {}; var looked := 0; var worst := 0.0
	for yard: Dictionary in yards:
		var rows := yard.get("edges", []) as Array
		if rows.is_empty(): return "%s has no tracks" % yard.name
		for row: Dictionary in rows:
			for i in range(1, row.points.size()):
				var p: Array = row.points[i]; var at := Vector2(p[0], p[2]); var key := Vector2i(floori(at.x / 512.0), floori(at.y / 512.0)); looked += 1
				if not FileAccess.file_exists(ROOT + "tiles/%d_%d.json" % [key.x, key.y]): return "no tile at a yard: %s" % key
				for f: Dictionary in _tile(key):
					if not rooms.has(f.kind) or f.tags.get("bridge", "no") != "no" or f.tags.get("tunnel", "no") != "no": continue
					for ring: PackedVector2Array in _outlines(f, key):
						var d := _far(ring, at, f.kind in ["building", "water"])
						if d < float(rooms[f.kind]): return "%s: %s %s lies %.1f m from a track at %s" % [yard.name, f.kind, f.id, d, at]
				if not packs.has(key): packs[key] = Open.read(key)
				var own := at - Vector2(key) * 512.0
				for h: Dictionary in packs[key].get("buildings", []) + packs[key].get("border", []):
					var q := (own - Vector2(h.x, h.y)).rotated(-float(h.a)); var off := Vector2(maxf(absf(q.x) - h.w * .5, 0.0), maxf(absf(q.y) - h.d * .5, 0.0)).length()
					if off < 3.0: return "%s: a house stands %.1f m from a track at %s" % [yard.name, off, at]
				var trees: PackedFloat32Array = packs[key].get("trees", PackedFloat32Array())
				for k in range(0, trees.size(), Open.TREE):
					if absf(trees[k] - own.x) < 3.0 and absf(trees[k + 1] - own.y) < 3.0: return "%s: a tree stands on a track at %s" % [yard.name, at]
				var off_level := absf(geo.ground_at(at.x, at.y) - float(p[1])); worst = maxf(worst, off_level)
				if off_level > 1.0: return "%s: the ground lies %.1f m off the rails at %s" % [yard.name, off_level, at]
	print("  %d yards, %d places on their tracks, ground at most %.2f m from the rail" % [yards.size(), looked, worst])
	return ""

static var _tiles := {}
static func _tile(key: Vector2i) -> Array:
	if not _tiles.has(key): _tiles[key] = _read(ROOT + "tiles/%d_%d.json" % [key.x, key.y]).features
	return _tiles[key]

static func _outlines(f: Dictionary, key: Vector2i) -> Array:
	var g: Dictionary = f.geometry
	var rows: Array = [g.coordinates] if g.type == "LineString" else (g.coordinates if g.type == "MultiLineString" else ([g.coordinates[0]] if g.type == "Polygon" else g.coordinates.map(func(p): return p[0])))
	return rows.map(func(row): return PackedVector2Array(row.map(func(p): return Vector2(p[0], p[1]) + Vector2(key) * 512.0)))

static func _far(ring: PackedVector2Array, p: Vector2, closed: bool) -> float:
	if closed and Geometry2D.is_point_in_polygon(p, ring): return 0.0
	var best := INF
	for i in range(1, ring.size()): best = minf(best, Geometry2D.get_closest_point_to_segment(p, ring[i - 1], ring[i]).distance_to(p))
	return best

func test_the_hills_stand_beyond_the_line():
	var index: Dictionary = _read("res://data/terrain/horizon/index.json")
	if not index.with_lines.has("chennai_line"): return "no distant tiles for the railway into Chennai"
	var held := {}
	for key: Array in index.with_lines.chennai_line: held[Vector2i(key[0], key[1])] = true
	for key: Array in index.tiles:
		if held.has(Vector2i(key[0], key[1])): return "tile %s is in both lists" % [key]
	for key: Vector2i in held:
		if not FileAccess.file_exists("res://data/terrain/horizon/%d_%d.bin" % [key.x, key.y]): return "no file for %s" % key
	return true

## Every gate stands across a track of this railway, has a number of its own and is not one the shared file has.
func test_the_gates_stand_on_this_railway():
	_on(true)
	const Gates := preload("res://game/level_crossing_view.gd")
	var own: Array = Tables.more(Gates.PATH).get("crossings", []); var shared: Array = _read(Gates.PATH).crossings
	if own.size() < 150: return "only %d gates" % own.size()
	var numbers := {}; var spots := {}
	var taken := own.map(func(row): return row.id) # (a shared gate whose track is laid anew: this file's row holds)
	shared = shared.filter(func(row): return not row.id in taken)
	for row: Dictionary in shared: numbers[int(row.number)] = true
	for row: Dictionary in own:
		if numbers.has(int(row.number)): return "two gates have the number %d" % row.number
		numbers[int(row.number)] = true
		for other: Dictionary in shared:
			if Vector2(other.point[0], other.point[2]).distance_to(Vector2(row.point[0], row.point[2])) < 15.0: return "%s stands where %s of the shared file does" % [row.id, other.id]
	var world = Kerala.build(true); var bins := {}
	for id: String in world.graph.edges:
		for p: Vector3 in world.graph.edges[id].points: bins.get_or_add(Vector2i(floori(p.x / 256.0), floori(p.z / 256.0)), []).append(p)
	for row: Dictionary in own:
		if row.rails.is_empty(): return "%s has no rails" % row.id
		var at := Vector3(row.point[0], row.point[1], row.point[2]); var near := INF; var rise := 0.0
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for p: Vector3 in bins.get(Vector2i(floori(at.x / 256.0) + dx, floori(at.z / 256.0) + dz), []):
					var d := Vector2(p.x - at.x, p.z - at.z).length()
					if d < near: near = d; rise = absf(p.y - at.y)
		if near > 130.0 or rise > 2.5: return "%s: the nearest track is %.0f m off and %.1f m higher or lower" % [row.id, near, rise]
	if Gates.jobs(world).size() < shared.size() + own.size() - 5: return "the game lays %d gates of %d and %d" % [Gates.jobs(world).size(), shared.size(), own.size()]
	return true

## The roads are drawn where the file puts them; a tile that takes the place of a shared one never takes that one's lines.
func test_the_roads_have_their_course_and_height():
	_on(true)
	const Shifts := preload("res://game/road_shifts.gd")
	var course: Dictionary = Tables.more(Tables.SHIFTS)
	if course.is_empty(): return "no road-shifts-chennai.json"
	for key: Array in _read(ROOT + "index.json").replaces:
		for kind: String in ["tiles", "corners"]:
			if not course[kind].has("%d_%d" % [key[0], key[1]]): return "tile %s has no row in %s: the shared one would be used" % [key, kind]
	var world = Kerala.build(true); var geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world); preload("res://game/coastal_station_sites.gd").build(world, geo)
	var names: Array = course.tiles.keys(); var lines := 0
	for n in range(0, names.size(), 40):
		var key := Vector2i(names[n].get_slice("_", 0).to_int(), names[n].get_slice("_", 1).to_int()); var drawn := {}
		for f: Dictionary in geo.tile(key).features:
			if f.kind == "road":
				for line: Array in ([f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates): drawn[[f.id, line.size(), roundi(line[0][0]), roundi(line[-1][1])]] = true
		var moved: Dictionary = Shifts.unpack(course.tiles[names[n]])
		for id in moved:
			if str(id).count("|") < 2 or moved[id].size() < 2: continue   # (a piece beyond a ramp, a street that is gone)
			lines += 1
			if not drawn.has([str(id).get_slice("|", 0), moved[id].size(), roundi(moved[id][0][0]), roundi(moved[id][-1][1])]): return "%s in %s is not drawn in its new place" % [id, names[n]]
	var rows: Array = Tables.more(Tables.SURFACES).segments; var heard := 0
	for i in range(0, rows.size(), 500):
		var r: Array = rows[i]
		if geo.road_profiles.sample(r[0], Vector2(r[1], r[2])).has("height"): heard += 1
	if heard < rows.size() / 500: return "the game knows the height of %d roads of %d asked" % [heard, rows.size() / 500]
	print("  %d lines, %d heights looked at" % [lines, heard])
	return true

func test_the_city_has_its_houses():
	var key := Vector2i(831, -676)
	_on(false); Open._ready = false; Open.prepare()
	if Open.covers(key): return "houses of Chennai with the switch off"
	_on(true); Open._ready = false; Open.prepare()
	var houses: int = Open.read(key).get("buildings", []).size() if Open.covers(key) else 0
	_on(false); Open._ready = false
	return true if houses > 300 else "%d houses in a tile by Mambalam" % houses

## A gate of the shared file whose track this railway has laid anew stands at the height of the new rails, with its bank, and
## no earth lies over a track beside its line's middle. (Beyond Tamaraipadi line A's gate hung 4.8 m over the rails and its
## road's bank lay 2.2 m deep on them.)
func test_no_gate_or_bank_stays_at_the_height_of_a_track_that_is_gone():
	const Gates := preload("res://game/level_crossing_view.gd")
	const Build := preload("res://tools/maps/build_level_crossings.gd")
	_on(true)
	var w: RailWorld = Kerala.build(true); var tracks = preload("res://game/level_crossing_boards.gd").new(w.graph)
	var ids := {}; var over := 0
	for row: Dictionary in Tables.gates(Gates.sites_path()):
		if ids.has(row.id): return "%s stands twice" % row.id
		ids[row.id] = true
		var y: float = Build.rail_height(tracks, row)
		if not is_nan(y) and absf(y - float(row.point[1])) > Build.HEIGHT_OFF: return "%s lies at %.2f m, its rails at %.2f m" % [row.id, row.point[1], y]
	for row: Dictionary in Tables.more(Gates.PATH).crossings:
		if _read(Gates.PATH).crossings.any(func(old): return old.id == row.id): over += 1
	if over == 0: return "no gate was taken over: this test looks at nothing"
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w); Tables.add(geo)
	var ridge: String = preload("res://tests/test_ground_under_tracks.gd").new()._ridge(w, geo)
	return true if ridge == "" else ridge

## A river's pieces beside the railway: lowered to one another, once only, the piers with them; as mapped with the switch off.
func test_rivers_lie_level_beside_the_railway():
	const Levels := preload("res://game/water_levels.gd")
	const Works := preload("res://game/rail_bridge_works.gd")
	_on(true)
	var table: Dictionary = Tables.more(Levels.RIVERS)
	if table.get("rivers", {}).is_empty() or table.get("bridges", {}).is_empty(): return "no river levels"
	var known := 0; var pieces := 0; var steps := 0
	Levels._read = false; Levels._rivers = {}
	for name: String in ["512_-193", "512_-194", "513_-193", "512_-192"]:
		if not FileAccess.file_exists(ROOT + "tiles/" + name + ".json"): continue
		for f: Dictionary in _read(ROOT + "tiles/" + name + ".json").features:
			if f.kind != "water" or not table.rivers.has(f.id): continue
			pieces += 1
			var was := float(f.water_height)
			Levels.tile([f])
			if f.water_height > was + .001: return "%s was raised in %s" % [f.id, name]
			if f.water_height < was - .001: known += 1
			var now := float(f.water_height)
			Levels.tile([f])
			if f.water_height != now: return "%s was lowered twice" % f.id
			if absf(now - 63.9) > .5: steps += 1
	if known == 0: return "none of %d pieces of the Kaveri was known" % pieces
	if steps > 0: return "%d pieces of the Kaveri still stand apart" % steps
	Works.use(null)
	for start: String in table.bridges:
		var water = Works.water({start = float(start)})
		if water == null or absf(float(water) - float(table.bridges[start])) > .001: return "bridge %s stands in water at %s, not %s" % [start, water, table.bridges[start]]
	_on(false); Levels._read = false; Levels._rivers = {}; Levels.levels(); Works.use(null)
	if not Levels._rivers.is_empty(): return "the river levels are read with the switch off"
	return true
