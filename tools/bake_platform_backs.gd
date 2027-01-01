extends SceneTree
## Works out how deep the floor behind every outer platform's back edge can be (docs/platform-width.md) and
## writes game/platform_back_table.gd and the list in docs/platform-width.md:
##   <godot> --headless --path . --script res://tools/bake_platform_backs.gd
## With `-- --chennai` the stations of the railway into Chennai instead, into platform_back_table_chennai.gd and the list in
## docs/chennai/stations.md; for them the roads, waters, houses and outlines are the game's own (geo.tile), of every line.
## A station's width, in this order: tools/platform_widths.json (put there by hand: "CODE": metres, or
## "CODE/platform number": metres), the surveyed outline in the map tiles, a guess by the station's size.
## What limits it, place by place: other tracks, station buildings and ways out, mapped roads, houses and
## water, high or deep ground, footbridges, and posts of every kind (a mast may stand in the floor, .5 m
## clear of the fence; a signal, box or board may not).
const Bands := preload("res://game/station_platform_bands.gd")
const Back := preload("res://game/platform_back.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Front := preload("res://game/station_walk_front.gd")
const Boundary := preload("res://game/station_platform_boundary.gd")
const SIZE := 512.0
const STEP := Back.STEP
const EDGE := Back.EDGE
const MOST := 3.5          # metres of strip
const LEAST := .8          # less is not worth a wall
const SHORT := 15.0        # nor is a shorter piece
const LEAN := 1.0          # the fence leaves its line by no more than this in 3 m
const GUESS := {"major": 6.0, "town": 5.4, "small": 4.9, "halt": 4.5, "": 4.5}
const HALF_ROAD := {"trunk": 5.0, "primary": 4.5, "secondary": 4.0, "tertiary": 3.5, "service": 2.0, "track": 1.5, "footway": .8, "path": .8, "steps": 1.0, "cycleway": 1.0}
var tiles := {}
var world; var geo; var graph
var clearance              # (what the houses are asked against, without strips)
var posts := {}            # 32 m cell -> [[x, z, mast?]]
var lines := {}            # 32 m cell -> [[a, b, edge]]
var ours := "--chennai" in OS.get_cmdline_user_args()

func _tile(k: Vector2i) -> Dictionary:
	if tiles.has(k): return tiles[k]
	var out := {ways = [], outlines = []}
	var path := "res://data/routes/kerala_coast/tiles/%d_%d.json" % [k.x, k.y]
	if ours or FileAccess.file_exists(path):
		var data: Dictionary = geo.tile(k) if ours else JSON.parse_string(FileAccess.get_file_as_string(path))
		for f: Dictionary in data.get("features", []):
			if not f.kind in ["building", "road", "water", "stream", "platform"]: continue
			if ours and f.kind == "road" and geo.road_profiles.station_walkways.has(str(f.id)): continue   # (a path on the platform itself: not drawn)
			var rings: Array = []
			match f.geometry.type:
				"LineString": rings = [f.geometry.coordinates]
				"MultiLineString": rings = f.geometry.coordinates
				"Polygon": rings = [f.geometry.coordinates[0]]
				"MultiPolygon": rings = f.geometry.coordinates.map(func(p): return p[0])
			for ring: Array in rings:
				var pts := PackedVector2Array()
				for p: Array in ring: pts.append(Vector2(p[0], p[1]) + Vector2(k) * SIZE)
				if f.kind == "platform": out.outlines.append(pts); continue
				var clear := 1.0 if f.kind == "building" else 1.5
				if f.kind == "road": clear = float(HALF_ROAD.get(str(f.tags.get("highway", "")), 2.5)) + (.3 if str(f.tags.get("highway", "")) in ["footway", "path", "steps"] else .8)
				for i in pts.size() - 1: out.ways.append([pts[i], pts[i + 1], clear, f.kind])
	# The real houses of the open data (game/open_trackside.gd), where the game puts one there.
	var Open = load("res://game/open_trackside.gd"); var there: Dictionary = Open.read(k)
	for b: Dictionary in there.get("buildings", []):
		var ring: PackedVector2Array = Open.outline(b)
		for i in 4: ring[i] += Vector2(k) * SIZE
		if not clearance.clear_polygon(ring, 2.4): continue
		for i in 4: out.ways.append([ring[i], ring[(i + 1) % 4], 1.3, "house"])
	tiles[k] = out
	return out

func _around(p: Vector2) -> Array:
	var out := []
	for x in range(floori((p.x - 12) / SIZE), floori((p.x + 12) / SIZE) + 1):
		for z in range(floori((p.y - 12) / SIZE), floori((p.y + 12) / SIZE) + 1): out.append(_tile(Vector2i(x, z)))
	return out

func _cells(p: Vector2, reach: float) -> Array:
	var out := []
	for x in range(floori((p.x - reach) / 32), floori((p.x + reach) / 32) + 1):
		for z in range(floori((p.y - reach) / 32), floori((p.y + reach) / 32) + 1): out.append(Vector2i(x, z))
	return out

func _post(p: Vector3, mast: bool) -> void:
	var k := Vector2i(floori(p.x / 32), floori(p.z / 32))
	if not posts.has(k): posts[k] = []
	posts[k].append([p.x, p.z, mast])

static func _reach(p: Vector2, a: Vector2, b: Vector2) -> float: return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

func _initialize() -> void:
	var Kerala = load("res://sim/layouts/kerala_coast.gd"); Kerala.todays_railway(false); Kerala.chennai_line = ours
	world = Kerala.build(true); graph = world.graph
	geo = load("res://game/geographic_data.gd").new(world.scenery.route); geo.install_railway(world)
	geo.station_sites = load("res://game/coastal_station_sites.gd").build(world, geo)
	load("res://game/open_trackside.gd").prepare()
	clearance = load("res://game/vegetation_clearance.gd").build(world)
	for board: Dictionary in load("res://game/track_speed_board_view.gd").new(world, clearance).jobs: _post(board.point, false)
	for job: Dictionary in load("res://game/lineside_furniture_view.gd").new(world, geo, clearance).jobs:
		if job.item in ["km_post", "location_box", "gradient_post"]: _post(job.point, false)
	var Signals = load("res://game/signal_post_place.gd")
	var places: Dictionary = Signals.placements(graph, Signals.index(graph), world.signals)
	for sid: String in world.signals:
		var sig: Dictionary = world.signals[sid]
		var place: Dictionary = places.get(sid, {})
		if not place.get("post", false): continue   # on a bracket or a neighbour's post
		var fr: Dictionary = Signals.frame(graph, sig)
		_post(fr.p + fr.l * float(place.head.x), false)
	var wires = load("res://game/geographic_ohe_layout.gd").new(world)
	for id: String in graph.edges:
		var e: Dictionary = graph.edges[id]
		for i in range(1, e.points.size()):
			var a := Vector2(e.points[i - 1].x, e.points[i - 1].z); var b := Vector2(e.points[i].x, e.points[i].z)
			var seen := {}
			for k: Vector2i in _cells(a, 8) + _cells(b, 8) + _cells((a + b) * .5, 8):
				if seen.has(k): continue
				seen[k] = true
				if not lines.has(k): lines[k] = []
				lines[k].append([a, b, id])
	var hand: Dictionary = {}
	if FileAccess.file_exists("res://tools/platform_widths.json"): hand = JSON.parse_string(FileAccess.get_file_as_string("res://tools/platform_widths.json"))
	var table := {}; var list := []; var metres := 0.0; var whole := 0.0; var stopped := {}
	var Slots = load("res://tools/maps/chennai_crossings.gd"); var slots: Dictionary = Slots.slots() if ours else {}
	for st: Dictionary in world.stations:
		if ours and (st.platform_tracks.is_empty() or not slots.has(Slots.slot_of(graph.edges[st.platform_tracks[0]].chainage_start))): continue
		for face: Dictionary in Bands.faces(st):
			if not Bands.fenced(face) or not Bands.usable(face) or face.get("guarded", false): continue
			var span: Vector2 = load("res://sim/berth_clearance.gd").platform_span(world, face.edge)
			for plan: Dictionary in wires.plans(face.edge, maxf(0, span.x - 5), minf(graph.edges[face.edge].length, span.y + 5), Vector3.ZERO):
				for p: Vector3 in plan.posts: _post(p, true)
			var number: int = st.platform_tracks.find(face.edge) + 1
			var tier: String = Civil.shed_tier(st)
			var width := 0.0; var source := "guess"
			var surveyed := _surveyed(face, span)
			if hand.has("%s/%d" % [st.code, number]): width = hand["%s/%d" % [st.code, number]]; source = "by hand"
			elif hand.has(st.code): width = hand[st.code]; source = "by hand"
			elif surveyed > 0.0: width = surveyed; source = "survey"
			else: width = GUESS.get(tier, 4.5) + (absf(sin(float(hash(str(st.code) + "/back") % 9973))) - .5) * .9
			var made := _row(st, face, span, clampf(width - float(face.platform_width), 0.0, MOST), stopped)
			whole += span.y - span.x
			var got := 0.0
			for d: float in made.get("deep", []): got += STEP if d > 0 else 0.0
			metres += got
			list.append([st.code, st.name, number, width, source, roundi(100.0 * got / (span.y - span.x))])
			if made.is_empty(): continue
			if not table.has(st.code): table[st.code] = {}
			table[st.code]["%s%s" % [face.edge, "+" if face.platform_side > 0 else "-"]] = made
	_write(table, list)
	print("BACKS %d faces at %d stations, %.1f of %.1f km deeper; stopped by %s" % [table.values().reduce(func(a, b): return a + b.size(), 0), table.size(), metres / 1000, whole / 1000, stopped])
	quit()

## The width of the one-faced surveyed outline beside this platform, or 0.
func _surveyed(face: Dictionary, span: Vector2) -> float:
	var best := 0.0; var far := INF; var seen := {}
	for t in [.2, .35, .5, .65, .8]:
		var c: Vector3 = graph.position(face.edge, lerpf(span.x, span.y, t))
		for tile: Dictionary in _around(Vector2(c.x, c.z)):
			for ring: PackedVector2Array in tile.outlines:
				if seen.has(ring): continue
				seen[ring] = true
				var area := 0.0; var round := 0.0; var lateral := 0.0; var near := 0
				for i in ring.size():
					var a := ring[i]; var b := ring[(i + 1) % ring.size()]
					area += a.x * b.y - b.x * a.y; round += a.distance_to(b)
				for i in ring.size():
					var p := Vector3(ring[i].x, 0, ring[i].y)
					var s := Bands.closest_s(graph, face.edge, p)
					var q: Vector3 = graph.position(face.edge, s); q.y = 0
					var out: float = (p - q).dot(graph.tangent(face.edge, s, 1).cross(Vector3.UP)) * float(face.platform_side)
					if absf(out) < 25: lateral += out; near += 1
				var wide := absf(area) / maxf(1.0, round * .5 - 6.0) * .5
				if near < ring.size() or round * .5 < 150 or wide > 7.6 or wide < 3.0: continue
				lateral /= near
				if lateral < 2.0 or lateral > 9.0: continue
				if absf(lateral - 2.02 - wide * .5) < far: far = absf(lateral - 2.02 - wide * .5); best = wide
	return best

func _row(st: Dictionary, face: Dictionary, span: Vector2, wanted: float, stopped: Dictionary) -> Dictionary:
	if wanted < LEAST: return {}
	var side := float(face.platform_side); var rear: float = EDGE + float(face.platform_width)
	var from := float(ceili(span.x + 4)); var count := floori((floorf(span.y - 4) - from) / STEP) + 1
	if count < 6: return {}
	var plans: Array = load("res://game/station_building_places.gd").plans(world, st)
	var ways: Array = Front.ways(world, st).filter(func(w): return w.edge == face.edge and is_equal_approx(float(w.side), side))
	var gate := INF
	var entrance: Dictionary = Boundary.building_entrance(world, st, geo)
	if not entrance.is_empty() and entrance.edge == face.edge and is_equal_approx(float(entrance.side), side): gate = entrance.s
	var free := []; free.resize(count)
	for i in count:
		var s := from + i * STEP
		var most := wanted; var by := ""
		for ds: float in [-1.5, 0.0, 1.5]:
			var at := clampf(s + ds, span.x, span.y)
			var c: Vector3 = graph.position(face.edge, at)
			var out: Vector3 = graph.tangent(face.edge, at, 1).cross(Vector3.UP) * side
			var o := Vector2(out.x, out.z).normalized()
			var p := Vector2(c.x, c.z) + o * rear
			var near_ways := []
			for tile: Dictionary in _around(p):
				for w: Array in tile.ways:
					if _reach(p, w[0], w[1]) < w[2] + most + .5: near_ways.append(w)
			var d := 0.0
			while d <= most + .01:
				var q := p + o * d
				var why := ""
				for w: Array in near_ways:
					if _reach(q, w[0], w[1]) < w[2]: why = w[3]; break
				if why.is_empty():
					for l: Array in lines.get(Vector2i(floori(q.x / 32), floori(q.y / 32)), []):
						if l[2] != face.edge and _reach(q, l[0], l[1]) < 3.6: why = "track"; break
				if why.is_empty():
					var ground: float = geo.ground_at(q.x, q.y) - c.y
					if ground > .9: why = "high ground"
					elif ground < -2.6: why = "deep ground"
				if why.is_empty():
					for plan: Dictionary in plans:
						var local: Vector3 = plan.basis.inverse() * (Vector3(q.x, plan.building.y, q.y) - plan.building)
						if absf(local.x) < plan.footprint.x * .5 + 3.0 and absf(local.z) < plan.footprint.y * .5 + 1.0: why = "station"; break
				if why.is_empty() and load("res://game/coastal_station_sites.gd").contains(geo.station_sites, q.x, q.y, 3): why = "station"
				if not why.is_empty(): most = maxf(0.0, d - .25); by = why; break
				d += .25
			if d == 0.0: most = 0.0
		if absf(s - gate) < 6.0 or ways.any(func(w): return absf(float(w.s) - s) < 6.0): most = 0.0; by = "way out"
		if Civil.near_bridge(graph, st, face.edge, s, -9.0, 18.0): most = 0.0; by = "footbridge"
		free[i] = most
		if most < LEAST and not by.is_empty(): stopped[by] = stopped.get(by, 0) + STEP
	free[0] = 0.0; free[count - 1] = 0.0
	# Posts behind the edge: (s, metres behind it, mast?).
	var found := []; var seen := {}
	for i in count:
		var c: Vector3 = graph.position(face.edge, from + i * STEP)
		for k: Vector2i in _cells(Vector2(c.x, c.z), 10):
			for post: Array in posts.get(k, []):
				if seen.has(post): continue
				var at := Vector3(post[0], c.y, post[1])
				if Vector2(at.x - c.x, at.z - c.z).length() > 10: continue
				var s := Bands.closest_s(graph, face.edge, at)
				var away: float = (at - graph.position(face.edge, s)).dot(graph.tangent(face.edge, s, 1).cross(Vector3.UP)) * side - rear
				if away < (-float(face.platform_width) if post[2] else -.4) or away > MOST + 1.0: continue
				seen[post] = true; found.append([s, away, post[2]])
	var deep := _smooth(free)
	for round in 12:
		var changed := false
		for post: Array in found:
			if post[1] < -.4: continue   # (one in the old floor: only for the walker's map)
			var i := floori((post[0] - from) / STEP)
			for j in [i, i + 1]:
				if j < 0 or j >= count or free[j] <= 0.0: continue
				var here: float = lerpf(deep[clampi(i, 0, count - 1)], deep[clampi(i + 1, 0, count - 1)], clampf((post[0] - from) / STEP - i, 0, 1))
				if here <= post[1] - .5 or (post[2] and here >= post[1] + .5 and minf(deep[clampi(i, 0, count - 1)], deep[clampi(i + 1, 0, count - 1)]) >= LEAST): continue
				free[j] = maxf(0.0, minf(free[j], post[1] - .6)) if post[1] - .6 >= LEAST else 0.0
				changed = true
		deep = _smooth(free)
		if not changed: break
	if deep.max() <= 0.0: return {}
	var masts := []
	var row := {from = from, deep = deep}
	for post: Array in found:
		if post[2] and post[1] < Back.deep(row, post[0]): masts.append([snappedf(post[0], .01), snappedf(rear + post[1], .01)])
	masts.sort_custom(func(a, b): return a[0] < b[0])
	row.posts = masts
	return row

## No sharp corners, no slivers, no short pieces; tenths of a metre.
static func _smooth(free: Array) -> Array:
	var n := free.size(); var d := free.duplicate()
	for i in n: if d[i] < LEAST: d[i] = 0.0
	for i in range(1, n): d[i] = minf(d[i], d[i - 1] + LEAN)
	for i in range(n - 2, -1, -1): d[i] = minf(d[i], d[i + 1] + LEAN)
	# A run that never gets to LEAST, or is short, goes.
	var i := 0
	while i < n:
		if d[i] <= 0.0: i += 1; continue
		var j := i; var top := 0.0
		while j < n and d[j] > 0.0: top = maxf(top, d[j]); j += 1
		if top < LEAST or (j - i) * STEP < SHORT:
			for k in range(i, j): d[k] = 0.0
		i = j
	for k in n: d[k] = snappedf(floorf(d[k] * 10.0 + .001) / 10.0, .1)
	return d

func _write(table: Dictionary, list: Array) -> void:
	var f := FileAccess.open("res://game/platform_back_table_chennai.gd" if ours else "res://game/platform_back_table.gd", FileAccess.WRITE)
	f.store_line("extends RefCounted\n## Made by tools/bake_platform_backs.gd%s; do not edit (docs/platform-width.md).\n## code -> road and side -> {from: s of the first value, deep: metres every 3 m, posts: masts in it [s, metres out]}" % (" -- --chennai" if ours else ""))
	f.store_line("const STRIPS := {")
	for code: String in table:
		f.store_line("\t\"%s\": {" % code)
		for name: String in table[code]:
			var row: Dictionary = table[code][name]
			f.store_line("\t\t\"%s\": {\"from\": %s, \"deep\": [%s], \"posts\": %s}," % [name, row.from, ",".join(row.deep.map(func(v): return str(v))), str(row.posts)])
		f.store_line("\t},")
	f.store_line("}"); f.close()
	var page := "res://docs/chennai/stations.md" if ours else "res://docs/platform-width.md"
	var doc := FileAccess.get_file_as_string(page)
	var mark := "<!-- list -->"
	var text := (doc.substr(0, doc.find(mark)) if doc.contains(mark) else doc) + mark + "\n\n| Station | Platform | Width m | From | Deeper over |\n|---|---|---|---|---|\n"
	for source in ["by hand", "survey", "guess"]:
		for r: Array in list:
			if r[4] == source: text += "| %s %s | %d | %.1f | %s | %d %% |\n" % [r[0], r[1], r[2], r[3], r[4], r[5]]
	f = FileAccess.open(page, FileAccess.WRITE); f.store_string(text); f.close()
