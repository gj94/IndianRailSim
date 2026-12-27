extends RefCounted
## What the people-and-animals kinds share (docs/disruptions/lineside.md): a place out on
## the line, over all its tracks; which trains come to it and how far they still have; making an
## AI train slow down for it or stand short of it; and scene(), which tells the screens
## what is to be seen and heard. A driver at the controls is only told: nothing here
## touches his train.
const Places := preload("res://disruptions/places.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const CROSSINGS := "res://data/terrain/level_crossings.json"
const TUNNELS := "res://data/terrain/tunnels.json"
const REACH := 4000.0        # trains are looked for this far back from a place
const BESIDE := 25.0         # tracks this near each other are one line of railway
const CELL := 1024.0
const EASY := .35            # m/s2: an AI driver told in good time slows down so
const FIRM := .6             # and so for something he sees himself

# --- the map's level crossings ---------------------------------------------------

## [{id, number, at, road, reach, y, highway}] by cells of CELL metres, from the file the crossings
## are drawn from, in its order (their numbers are those on the drawn boards).
static var _cells := {}
static var _read := false
static var _tunnels: Array = []

## Reads the maps (30 ms, once). The kinds call it when they are made, which is behind the
## loading screen, so that drawing a place costs nothing of the kind in the game.
static func read() -> void:
	if _read: return
	_read = true
	if FileAccess.file_exists(CROSSINGS):
		var data = JSON.parse_string(FileAccess.get_file_as_string(CROSSINGS))
		var number := 0
		for row: Dictionary in (data.get("crossings", []) if data is Dictionary else []):
			number += 1
			var far := float(row.get("span", 0.0))
			for rail: Array in row.get("rails", []): far = maxf(far, absf(rail[0]))
			var made := {id = str(row.id), number = int(row.get("number", number)), at = Vector2(row.point[0], row.point[2]), y = float(row.point[1]),
				road = Vector2(row.road[0], row.road[1]).normalized(), reach = 8.0 + far, highway = str(row.get("highway", ""))}
			_cells.get_or_add(Vector2i((made.at / CELL).floor()), []).append(made)
	if FileAccess.file_exists(TUNNELS):
		var data = JSON.parse_string(FileAccess.get_file_as_string(TUNNELS))
		if data is Dictionary: _tunnels = data.get("tunnels", [])

## The level crossings on one piece of track: those rows with `s`, metres along it. None on a
## railway that is not the mapped one.
static func crossings_on(w: RailWorld, edge: String) -> Array:
	read()
	var found := []
	if not w.scenery.get("geographic", false): return found
	var box := _plan(w.graph.edges[edge]).grow(50.0)
	var from := Vector2i((box.position / CELL).floor())
	var to := Vector2i((box.end / CELL).floor())
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for row: Dictionary in _cells.get(Vector2i(x, z), []):
				var s := _cut(w, edge, row.at, row.road, row.reach, row.y)
				if s >= 0.0: found.append(row.merged({s = s}))
	return found

## Whether this place is on a bridge or in a tunnel, as far as the map says.
static func on_structure(w: RailWorld, edge: String, s: float, metres: float = 0.0) -> String:
	var e: Dictionary = w.graph.edges[edge]
	if not w.scenery.get("geographic", false) or not e.has("chainage_start"): return ""
	read()
	var at: float = lerpf(e.chainage_start, e.chainage_end, s / maxf(1.0, e.length))
	for tunnel: Dictionary in _tunnels:
		if at > float(tunnel.start) - metres and at < float(tunnel.end) + metres: return "in a tunnel"
	for bridge: Dictionary in load("res://sim/layouts/kerala_coast.gd").merged().get("bridges", []):
		if float(bridge.end) - float(bridge.start) >= 30.0 and at > float(bridge.start) - metres and at < float(bridge.end) + metres: return "on a bridge"
	return ""

# --- a place over all its tracks --------------------------------------------------

static func _plan(e: Dictionary) -> Rect2:
	return Rect2(e.bounds.position.x, e.bounds.position.z, e.bounds.size.x, e.bounds.size.z)

## Metres along `edge` at which it crosses the line through `at` along `way`, within `reach` of `at`
## and at about its height; -1: it does not.
static func _cut(w: RailWorld, edge: String, at: Vector2, way: Vector2, reach: float, y: float) -> float:
	var e: Dictionary = w.graph.edges[edge]
	if not _plan(e).grow(reach).has_point(at): return -1.0
	var normal := Vector2(-way.y, way.x)
	var points: PackedVector3Array = e.points
	for i in points.size() - 1:
		var a := (Vector2(points[i].x, points[i].z) - at).dot(normal)
		var b := (Vector2(points[i + 1].x, points[i + 1].z) - at).dot(normal)
		if (a < 0.0) == (b < 0.0): continue
		var part := a / (a - b)
		var meets := points[i].lerp(points[i + 1], part)
		if Vector2(meets.x, meets.z).distance_to(at) > reach or absf(meets.y - y) > 3.0: continue
		return lerpf(e.cum[i], e.cum[i + 1], part)
	return -1.0

## Every track of the railway at a place on one of them: {edge: metres along it}.
static func tracks_beside(w: RailWorld, edge: String, s: float) -> Dictionary:
	var p := w.graph.position(edge, s)
	var along := w.graph.tangent(edge, s, 1)
	var found := tracks_across(w, Vector2(p.x, p.z), Vector2(-along.z, along.x).normalized(), BESIDE, p.y)
	found[edge] = s
	return found

## The pieces of track whose box is in the same cells of the map, in the order of the graph: of five thousand, a few dozen.
static func _edges_near(w: RailWorld, at: Vector2, reach: float) -> Array:
	var kept: Dictionary = w.graph.get_meta("edge_cells", {})
	if kept.get("count", -1) != w.graph.edges.size():
		kept = {count = w.graph.edges.size(), ids = w.graph.edges.keys(), cells = {}}
		for i in kept.ids.size():
			var box := _plan(w.graph.edges[kept.ids[i]])
			var low := Vector2i((box.position / CELL).floor()); var high := Vector2i((box.end / CELL).floor())
			for x in range(low.x, high.x + 1):
				for z in range(low.y, high.y + 1): kept.cells.get_or_add(Vector2i(x, z), []).append(i)
		w.graph.set_meta("edge_cells", kept)
	var from := Vector2i(((at - Vector2(reach, reach)) / CELL).floor()); var to := Vector2i(((at + Vector2(reach, reach)) / CELL).floor())
	var found := {}
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for i: int in kept.cells.get(Vector2i(x, z), []): found[i] = true
	var order := found.keys(); order.sort()
	return order.map(func(i): return kept.ids[i])

static func tracks_across(w: RailWorld, at: Vector2, way: Vector2, reach: float, y: float) -> Dictionary:
	var found := {}
	for id: String in _edges_near(w, at, reach):
		var box: AABB = w.graph.edges[id].bounds # (the far ones out first)
		if box.position.x > at.x + reach or box.end.x < at.x - reach or box.position.z > at.y + reach or box.end.z < at.y - reach: continue
		var s := _cut(w, id, at, way, reach, y)
		if s >= 0.0: found[id] = s
	return found

# --- trains on their way to it ------------------------------------------------------

## All track that leads to the place within `reach`: {"edge|direction": metres from where a train comes onto
## it}. Looked at once, at the start: afterwards, whether a train may be on its way there is one look in a table.
static func leading(w: RailWorld, tracks: Dictionary, reach: float = REACH) -> Dictionary:
	var near := {}
	var open := []
	for edge: String in tracks:
		for dir in [1, -1]:
			if w.graph.allows(edge, dir): open.append([edge, dir, absf(tracks[edge] - w.graph.entry_s(edge, dir))])
	while not open.is_empty():
		var at: Array = open.pop_front()
		var key := "%s|%d" % [at[0], at[1]]
		if near.get(key, INF) <= at[2]: continue
		near[key] = at[2]
		if at[2] > reach: continue
		for before: Dictionary in Places.exits(w, at[0], -at[1]):
			if w.graph.allows(before.edge, -before.dir): open.append([before.edge, -before.dir, at[2] + w.graph.edges[before.edge].length])
	return near

## Metres the front of a train has to go to the place as the points lie, or INF.
static func metres_to(w: RailWorld, t: Train, tracks: Dictionary, near: Dictionary) -> float:
	var edge: String = t.path[0].edge
	var dir: int = t.path[0].dir
	var from: float = t.head_s
	var gone := 0.0
	for _i in 80:
		if not near.has("%s|%d" % [edge, dir]): return INF
		if tracks.has(edge) and (tracks[edge] - from) * dir >= 0.0: return gone + (tracks[edge] - from) * dir
		gone += absf(w.graph.exit_s(edge, dir) - from)
		var on := w.graph.next(edge, dir)
		if on.is_empty(): return INF
		edge = on.edge; dir = on.dir; from = w.graph.entry_s(edge, dir)
	return INF

## The trains that come to a run's place or are just past it, by id: [[train, metres still to go (below 0:
## past it), what the run remembers of it]]. The run's data gets `trains`: id -> {at: the train's
## odometer there, state: "" at first, ...}. One that takes another road is forgotten.
static func comers(run, keep: float) -> Array:
	var w: RailWorld = run.world()
	var tracks: Dictionary = run.place.tracks
	if not run.data.has("near"):
		run.data.near = leading(w, tracks)
		run.data.trains = {}
	var known: Dictionary = run.data.trains
	var rows := []
	for t: Train in w.active_trains():
		var metres := INF
		if run.data.near.has("%s|%d" % [t.path[0].edge, t.path[0].dir]): metres = metres_to(w, t, tracks, run.data.near)
		if metres <= REACH:
			if known.has(t.id) and known[t.id].at < t.odometer - 1.0: known.erase(t.id) # come back
			if not known.has(t.id): known[t.id] = {state = "", at = 0.0}
			known[t.id].at = t.odometer + metres
		elif not known.has(t.id): continue
		elif t.odometer < known[t.id].at - 5.0 or t.odometer > known[t.id].at + keep:
			let_go(run, t.id)
			known.erase(t.id)
			continue
		rows.append([t, known[t.id].at - t.odometer, known[t.id]])
	for id: String in known.keys():
		if not w.trains.has(id) or w.trains[id].lifecycle != "active":
			let_go(run, id)
			known.erase(id)
	rows.sort_custom(func(a, b): return a[0].id < b[0].id)
	return rows

## An AI train is to run at `kmh` at most from `metres` ahead: it slows down in time, and is left alone while
## that is still far off. (The train's own limit follows a braking curve, second by second.)
static func slow(run, t: Train, metres: float, kmh: float, brake: float = EASY) -> void:
	if not t.automatic:
		let_go(run, t.id)
		return
	var there := kmh / 3.6
	var now := sqrt(there * there + 2.0 * brake * maxf(0.0, metres - t.speed))
	if metres > 0.0 and now > t.speed + 2.0:
		run.lift("train_speed", t.id)
		return
	run.limit_train(t.id, now * 3.6)

## An AI train is to stand `metres` on: brought down to a crawl and held there. True once it stands.
static func stop(run, t: Train, metres: float, why: String, brake: float = EASY) -> bool:
	if t.automatic:
		slow(run, t, metres, 4.0, brake)
		if metres <= 3.0 and t.speed < 3.0: run.stand(t.id, why)
	else: let_go(run, t.id)
	return t.speed < .05

static func let_go(run, id: String) -> void:
	run.lift("train_speed", id)
	run.lift("standing", id)

## Metres it needs to stop from its speed without strain.
static func to_stop(t: Train) -> float: return t.speed * t.speed / (2.0 * FIRM) + t.speed * 3.0

# --- the trains' own --------------------------------------------------------------------

## Coaches with passengers, from the front of the formation: [{name: "coach 7 (sleeper)", car: its place in
## it (Stock.formation), from_front, from_rear: metres from the ends of the train as it runs}].
static func coaches(t: Train) -> Array:
	const Directory := preload("res://game/coach_directory.gd")
	var kind := t.stock_kind.trim_prefix("ported:")
	var cars := Stock.formation(kind, t.rake_profile) if kind in Stock.CHOICES else []
	var found := []
	for i in cars.size():
		var model: String = cars[i].model
		if model in Stock.LOCOMOTIVES or model.ends_with("_eog") or model.ends_with("_pantry"): continue
		# Driven from the other cab, the last car leads.
		found.append({name = _small(Directory.name(model, i)) + " (" + _small(Directory.description(model).get_slice(" · ", 1)) + ")", car = i,
			from_front = clampf(cars[i].center if t.cab_end == 1 else t.length - cars[i].center, 0.0, t.length)})
	if found.is_empty():
		var count := maxi(1, roundi(t.length / 22.0))
		for i in count: found.append({name = "coach %d" % (i + 1), car = i, from_front = (i + .5) * t.length / count})
	for row in found: row.from_rear = t.length - row.from_front
	return found

## For the middle of a sentence: "Sleeper" -> "sleeper", but "AC three tier" as it is.
static func _small(words: String) -> String:
	return words if words.length() > 1 and words[1] == words[1].to_upper() else words.left(1).to_lower() + words.substr(1)

static func hour(w: RailWorld) -> float: return fposmod(w.clock_seconds(), 86400.0) / 3600.0
static func dark(w: RailWorld) -> bool: return hour(w) < 6.0 or hour(w) > 18.5

## Metres in words a driver uses: "1.4 km", "300 m".
static func far(metres: float) -> String:
	return "%.1f km" % (metres / 1000.0) if metres >= 950.0 else "%d m" % (maxi(1, roundi(metres / 50.0)) * 50)

# --- for the screens ------------------------------------------------------------------------

## The driver of `id` has sounded his horn now (game/main.gd KEY_H): animals on the line ahead of him
## move off sooner, and it is remembered that he did.
static func whistled(w: RailWorld, id: String) -> void:
	if w.disruptions == null: return
	for run in w.disruptions.active_runs():
		if run.data.has("trains") and run.data.trains.has(id): run.data.trains[id].whistled = run.now()

## What is to be seen and heard now at the places of these kinds, for the pictures and the sounds; plain
## rows, nothing to be changed by the reader. docs/disruptions/lineside.md says what each means.
static func scene(w: RailWorld) -> Array:
	var rows := []
	if w.disruptions == null: return rows
	for run in w.disruptions.active_runs():
		if run.kind().has_method("scene"): rows.append_array(run.kind().scene(run))
	return rows

## What the driver of `id` has to do next because of these kinds: [{metres (below 0: at it), kmh: to run
## at most there (0: stand short of it), text}], the nearest first.
static func orders(w: RailWorld, id: String) -> Array:
	var rows := []
	if w.disruptions == null: return rows
	for run in w.disruptions.active_runs():
		if not run.kind().has_method("order"): continue
		var row: Dictionary = run.kind().order(run, id)
		if not row.is_empty(): rows.append(row)
	rows.sort_custom(func(a, b): return a.metres < b.metres)
	return rows
