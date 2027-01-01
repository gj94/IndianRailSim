extends RefCounted
## What stands, hangs and lies on a platform (docs/station-life.md): rows of seats, stalls hung with
## packets, barrows and sacks for the parcel van, bins, water, plants, notices, name plates on the
## columns, boards. The models are made by tools/blender/station_kit.py and packed into one resource;
## this file says where they stand and draws them.
##
## A station's things are worked out from its size, its code and its platform alone: the same station
## always looks the same, no two alike. They come thick round the office and under the shed and thin out
## towards the ends. Everything that stands on the floor is put where the walker's own map of the platform
## (game/platform_navigation.gd) is still free, never in front of a gate, a door or a stair, and always
## leaves a lane; its footprint then goes onto that map, so the waiting crowd that moves, the sellers,
## the passengers and the player all go round it.
##
## prepare() on the main thread before the station builders start; the builders only read.
## TRAIN_GAME_NO_STATION_KIT=1 leaves it all out (for comparisons).
const Words := preload("res://game/label_words.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const PACK := "res://assets/models/stations/station_kit.res"
const PICTURE := "res://assets/textures/station_kit.png"
const EDGE := 2.02
const FLOOR := 1.26
## Room kept free along the platform beside everything, wide enough for one to pass.
const LANE := .62
## Nothing stands nearer the coping than this.
const FRONT := 1.30
## Small things are drawn as they are to NEAR_SMALL, big ones to NEAR_BIG, then their plain form.
const NEAR_SMALL := 20.0
const NEAR_BIG := 34.0
const FAR_SMALL := 75.0
const FAR_BIG := 170.0
const HANDFUL := 12
## What is seen from more than a few steps away is joined into one mesh a stretch of this many metres: a thousand nodes
## of their own at a big station were a thousand draw calls (29 Dec 2026).
const STRETCH := 60.0
## Light enough to be drawn as they are all the way, always in the joined mesh.
const FLAT := ["wall_clean", "wall_line", "wall_save", "wall_green", "wall_mural", "nameplate", "flex_hang"]
## Costly ones change to their plain form nearer.
const NEAR_OF := {"barrow_water": 10.0, "fruit_cart": 15.0, "stall_refresh": 22.0}
## Kept wholly behind the yellow tactile line.
const WHEELED := ["mail_bags", "barrow", "barrow_cartons", "barrow_sacks", "barrow_water", "fruit_cart", "bike_packed"]
const BARROWS := ["barrow_sacks", "barrow_cartons", "barrow_water", "barrow"]
## The diamond plate with the station's name, only where a photograph shows it (docs/station-life.md): on the shed's
## columns, on the lamp posts, or both.
const PLATES := {"HAD": "column", "CGY": "column", "MVLK": "column", "DG": "column", "TEN": "column", "KPY": "both",
	"MMDA": "post", "KZC": "post", "MLTR": "post", "PTB": "post", "PKQ": "post", "CLT": "post"}
const LOOKS := 6
## Stations near a fishing harbour, where fish goes by train (from the map; a guess).
const FISH := ["CLT", "PGI", "TA", "TIR", "GUV", "ERS", "ALLP", "AMPA", "HAD", "KYJ", "KPY", "QLN", "PVU", "VAK", "KCVL", "TVC", "NYY", "ERL", "NCJ", "CAPE", "TEN", "TN"]

static var off := OS.get_environment("TRAIN_GAME_NO_STATION_KIT") == "1"
static var _pack: Resource
static var _materials: Array = []      # [tamil][open][look]
static var _joined: ShaderMaterial
static var _tinted := {}              # "kind look tamil": the far form's [colours, uv], tinted and worded
static var _plans := {}
static var _people := {}              # the same keys: who sits and stands among the things (platform_settled.gd)
static var _lock := Mutex.new()

static func on() -> bool:
	return not off and _pack != null

## Main thread, before the station builders: the models and every material there is.
static func prepare() -> void:
	if off: return
	var pack: Resource = load(PACK)
	var picture: Texture2D = load(PICTURE)
	var shader: Shader = load("res://game/shaders/station_kit.gdshader")
	var paint := PackedVector4Array()
	for c: Color in pack.get_meta("paint"): paint.append(Vector4(c.r, c.g, c.b, 1))
	paint.resize(128)
	var made := []
	for tamil in 2:
		var skies := []
		for open in 2:
			var row := []
			for look in LOOKS:
				var m := ShaderMaterial.new()
				m.shader = shader
				m.set_shader_parameter("picture", picture); m.set_shader_parameter("paint", paint)
				m.set_shader_parameter("look", look); m.set_shader_parameter("tamil", float(tamil)); m.set_shader_parameter("open_sky", float(open))
				row.append(m)
			skies.append(row)
		made.append(skies)
	var joined := ShaderMaterial.new()
	joined.shader = load("res://game/shaders/station_kit_far.gdshader")
	joined.set_shader_parameter("picture", picture); joined.set_shader_parameter("far_small", FAR_SMALL); joined.set_shader_parameter("far_big", FAR_BIG)
	_lock.lock(); _materials = made; _joined = joined; _pack = pack; _lock.unlock()

## The models alone, for tests and for a walker's map asked for before the scenery is there.
static func _models() -> Resource:
	if _pack != null: return _pack
	_lock.lock()
	if _pack == null: _pack = load(PACK)
	_lock.unlock()
	return _pack

static func blocks(kind: String) -> Array:
	return _models().get_meta("blocks").get(kind, [])

# --- where things stand ---------------------------------------------------------------------------

## One face's plan while it is made.
class Face:
	var sizes: Dictionary      # the kit's footprints
	var station: Dictionary
	var face: Dictionary
	var nav
	var r := RandomNumberGenerator.new()
	var side := 1.0
	var width := 0.0
	var start := 0.0
	var end := 0.0
	var middle := 0.0
	var office := 0.0
	var rear := 0.0            # the back of what stands against the back
	var tier := ""
	var main := false
	var walled := false
	var out: Array = []
	var taken: Array[Rect2] = []   # what this plan has put down
	var shut: Array[Rect2] = []    # kept free: gates, doors, the way at the ends
	var roofs: Array = []          # [from, to] of each shed
	var apron: Array = []          # the floor behind the back edge, up to the building (station_apron.gd)
	var strip := {}                # the floor behind the back edge elsewhere (platform_back.gd)
	var tactile := 0.0             # where the yellow tactile line ends, metres from the track's middle

	## How much farther back there is floor between a and b along the platform.
	func deep(a: float, b: float) -> float:
		var more: float = preload("res://game/platform_back.gd").least(strip, a, b)
		if more > 0.0: return more
		var least := INF; var at := a
		for piece: Dictionary in apron:
			if piece.to <= a or piece.from >= b: continue
			if piece.from > at + .05: return 0.0
			at = piece.to; least = minf(least, minf(piece.far0, piece.far1) - float(piece.near))
		return maxf(least, 0.0) if at >= b and least > .3 and least < INF else 0.0

	func under(s: float) -> bool:
		for run: Array in roofs:
			if s > run[0] and s < run[1]: return true
		return false

	## The footprint of a kind standing at (s, lateral), turned.
	func rect(kind: String, s: float, lateral: float, turn: float) -> Rect2:
		var got := Rect2(); var first := true
		for b: Array in sizes[kind]:
			for corner: Vector2 in [Vector2(b[0], b[1]), Vector2(b[2], b[1]), Vector2(b[0], b[3]), Vector2(b[2], b[3])]:
				var q := corner.rotated(-turn)
				var p := Vector2(s + q.x * side, lateral + q.y)
				if first: got = Rect2(p, Vector2.ZERO); first = false
				else: got = got.expand(p)
		return got

	func room(q: Rect2, gap: float) -> bool:
		if q.position.x < start + 5.0 or q.end.x > end - 5.0: return false
		if q.position.y < EDGE + FRONT or q.end.y > EDGE + width + deep(q.position.x, q.end.x): return false
		if q.end.y + .9 > nav.floor_end(q.position.x, q.end.x): return false
		var wide := q.grow(gap)
		for o: Rect2 in shut:
			if wide.intersects(o): return false
		for o: Rect2 in taken:
			if wide.intersects(o): return false
		for o: Rect2 in nav.obstacles:   # (grown by the walker's own radius already)
			if q.grow(maxf(gap - .2, 0.0)).intersects(o): return false
		return lane(q)

	## A way past it is left: at every step along it a clear width somewhere across the platform.
	func lane(q: Rect2) -> bool:
		var s := q.position.x - .4
		while s <= q.end.x + .4:
			var bars: Array[Vector2] = [Vector2(q.position.y - .2, q.end.y + .2)]
			for o: Rect2 in nav.obstacles:
				if s > o.position.x and s < o.end.x: bars.append(Vector2(o.position.y, o.end.y))
			for o: Rect2 in taken:
				if s > o.position.x - .2 and s < o.end.x + .2: bars.append(Vector2(o.position.y - .2, o.end.y + .2))
			bars.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
			var at := EDGE + .2; var best := 0.0
			for b: Vector2 in bars:
				best = maxf(best, b.x - at); at = maxf(at, b.y)
			best = maxf(best, minf(EDGE + width + deep(s, s), nav.floor_end(s, s)) - .2 - at)
			if best < LANE - .4: return false
			s += .4
		return true

	func add(kind: String, s: float, lateral: float, turn: float, y: float, look: int, solid: bool) -> void:
		var item := {kind = kind, s = s, lateral = lateral, turn = turn, y = y, look = look, open = not under(s)}
		if solid:
			item.rect = rect(kind, s, lateral, turn)
			taken.append(item.rect)
		out.append(item)

	## Puts one down against the back within `reach` of `at`, as near to it as there is room.
	func put(kind: String, at: float, reach: float, look := -1, gap := .12, turn := 0.0, roofed := 0) -> bool:
		if look < 0: look = r.randi_range(0, LOOKS - 1)
		var step := .9
		var n := int(reach / step)
		var sign := 1.0 if r.randf() < .5 else -1.0
		for k in n * 2 + 1:
			var s: float = at + sign * (1.0 if k % 2 == 1 else -1.0) * ceilf(k * .5) * step
			if roofed == 1 and not under(s): continue
			if roofed == -1 and under(s): continue
			var q := rect(kind, s, 0.0, turn)
			var lateral := rear + deep(q.position.x, q.end.x) - q.end.y
			if kind in WHEELED and lateral + q.position.y < tactile: continue
			if room(rect(kind, s, lateral, turn), gap):
				add(kind, s, lateral, turn, 0.0, look, true)
				return true
		return false

## Everything on one drawn face (station_platform_bands.gd), worked out once. `nav` is the walker's map of
## that face without these things. {kind, s, lateral, turn, y, look, open, rect?}
static func plan(w, station: Dictionary, face: Dictionary, nav) -> Array:
	var key := "%d/%s/%s/%d" % [w.graph.get_instance_id(), station.code, face.edge, int(face.platform_side)]
	_lock.lock()
	var known: bool = _plans.has(key)
	var got: Array = _plans.get(key, [])
	_lock.unlock()
	if known: return got
	var people := []
	got = _plan(w, station, face, nav, people)
	_lock.lock(); _plans[key] = got; _people[key] = people; _lock.unlock()
	return got

## Is this face planned already?
static func known(w, station: Dictionary, face: Dictionary) -> bool:
	_lock.lock()
	var got: bool = _plans.has("%d/%s/%s/%d" % [w.graph.get_instance_id(), station.code, face.edge, int(face.platform_side)])
	_lock.unlock()
	return got

## Who sits on them, on the floor beside them, or stands at the counter and the tap (platform_settled.gd).
static func people(w, station: Dictionary, face: Dictionary, nav) -> Array:
	if off: return []
	plan(w, station, face, nav)
	_lock.lock()
	var got: Array = _people.get("%d/%s/%s/%d" % [w.graph.get_instance_id(), station.code, face.edge, int(face.platform_side)], [])
	_lock.unlock()
	return got

## The footprints of a face's things for the walker's map, not grown.
static func footprints(w, station: Dictionary, face: Dictionary, nav) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if off: return out
	for item: Dictionary in plan(w, station, face, nav):
		if item.has("rect"): out.append(item.rect)
	for one: Dictionary in people(w, station, face, nav):
		if one.has("rect"): out.append(one.rect)
	return out

static func _plan(w, station: Dictionary, face: Dictionary, nav, people: Array) -> Array:
	var Civil := preload("res://game/station_platform_civil.gd")
	var Furniture := preload("res://game/station_furniture.gd")
	var tier: String = Civil.shed_tier(station)
	if tier == "" or not station.has("operating_roads") or not Bands.usable(face) or nav.edge.is_empty(): return []
	var graph = w.graph
	var f := Face.new()
	f.sizes = _models().get_meta("blocks").duplicate(); f.station = station; f.face = face; f.nav = nav; f.tier = tier
	f.side = face.platform_side; f.width = face.platform_width; f.start = nav.start; f.end = nav.end
	f.r.seed = hash("%s/%s/%d/kit" % [station.code, face.edge, int(face.platform_side)])
	f.middle = Furniture.middle_of(graph.edges[face.edge])
	var building: Vector3 = preload("res://game/platform_life_plan.gd")._building(w, station)
	f.office = clampf(Bands.closest_s(graph, face.edge, building), f.start + 16.0, f.end - 16.0)
	var first: Dictionary = Civil._main_face(station, Bands.faces(station))
	f.main = not first.is_empty() and String(first.edge) == String(face.edge) and is_equal_approx(float(first.platform_side), f.side)
	f.walled = Bands.fenced(face) and not preload("res://game/station_dressing.gd").picket_fenced(station)
	f.rear = EDGE + f.width - (.04 if face.get("island", false) else .24)
	for piece: Dictionary in preload("res://game/station_apron.gd").pieces(w, station):
		if piece.edge == face.edge and is_equal_approx(float(piece.side), f.side): f.apron.append(piece)
	f.strip = preload("res://game/platform_back.gd").strip(station, face.edge, f.side)
	f.apron.sort_custom(func(a: Dictionary, b: Dictionary): return a.from < b.from)
	var line := EDGE + Civil.COPING
	for band: Dictionary in preload("res://game/station_dressing.gd").bands(station, f.width - Civil.COPING):
		line += float(band.width)
		if int(band.style.id) == 7: f.tactile = line + .03
	for run: Array in Civil.shed_runs(graph, station, face): f.roofs.append([float(run[0]) - 6.0, float(run[-1]) + 6.0])
	# Gates and doors: the ways to the front, the entrance through the building.
	for way: Dictionary in preload("res://game/station_walk_front.gd").ways(w, station):
		if way.edge == face.edge and is_equal_approx(float(way.side), f.side): f.shut.append(Rect2(way.s - 1.9, EDGE, 3.8, f.width))
	var door: Dictionary = preload("res://game/station_platform_boundary.gd").building_entrance(w, station)
	if not door.is_empty() and door.edge == face.edge and is_equal_approx(float(door.side), f.side): f.shut.append(Rect2(door.s - 2.6, EDGE, 5.2, f.width))
	f.shut.append(Rect2(f.office - 2.2, EDGE, 4.4, f.width))
	# Where somebody arrives who starts here on foot: by the station's own point on the map, and by the middle of
	# each platform (railway_times.gd station_spot(), trackside_start.gd platform_spot()): room to look round.
	if station.has("origin"):
		var own := Bands.closest_s(graph, face.edge, station.origin)
		f.shut.append(Rect2(own - 5.6, EDGE, 11.2, f.width))
	f.shut.append(Rect2(f.middle - 2.0, EDGE, 4.0, f.width))
	# Before the foot of a stair, and beside it, nothing.
	for landing: Dictionary in Civil.bridge_plan(graph, station).get("landings", {}).values():
		if landing.edge != face.edge and not (face.get("island", false) and landing.edge == face.get("partner", "")): continue
		var s0: float = landing.s if landing.edge == face.edge else Bands.closest_s(graph, face.edge, graph.position(landing.edge, landing.s))
		var from: float = s0 - float(landing.dir) * 5.0; var to: float = s0 + float(landing.dir) * 13.5
		f.shut.append(Rect2(minf(from, to), EDGE, absf(to - from), f.width))
	_open_benches(f, Furniture, graph)
	var quiet: bool = preload("res://game/station_calls.gd").quiet(graph, station)
	_seats(f)
	_office_front(f, quiet)
	_trade(f, quiet)
	_parcels(f, quiet)
	_bustle(f, quiet)
	_open_end(f)
	_behind(f, quiet, graph)
	_columns(f, Civil, w)
	_walls(f, w)
	people.append_array(preload("res://game/platform_settled.gd").plan(f, quiet))
	return f.out

## The benches, bins, water point and stall that the station's furniture has places for (station_furniture.gd
## footprints(): on the walker's map already), drawn from the kit. People of the waiting crowd sit on the benches,
## so they are of the two kinds without a back.
static func _open_benches(f: Face, Furniture, graph) -> void:
	var usual := "bench_granite" if f.tier == "major" else ("bench_orange" if posmod(hash(String(f.station.code) + "seat"), 5) > 0 else "bench_granite")
	var look := posmod(hash(String(f.station.code)), LOOKS)
	for q: Rect2 in Furniture.footprints(graph, f.station, f.face, true):
		var c := q.get_center()
		if q.size.x > 2.5: f.add("stall_refresh", c.x, c.y, 0.0, 0.0, f.r.randi_range(0, LOOKS - 1), false)
		elif q.size.x > 1.7: f.add(usual, c.x, c.y, 0.0, 0.0, look if f.r.randf() < .8 else f.r.randi_range(0, LOOKS - 1), false)
		elif q.size.x > 1.2: f.add("basin", c.x, c.y, 0.0, 0.0, 0, false)
		else: f.add("bins" if f.r.randf() < .6 else "bin_round", c.x, c.y, 0.0, 0.0, f.r.randi_range(0, LOOKS - 1), false)

## Seats under the shed: rows of steel chairs mostly, set in twos and threes, other kinds between them.
static func _seats(f: Face) -> void:
	var kinds: Array = {"major": ["chairs", "chairs", "chairs", "bench_granite"], "town": ["chairs", "chairs", "bench_steel", "bench_orange"], "small": ["bench_orange", "bench_orange", "chairs", "bench_steel"], "halt": ["bench_orange", "bench_granite", "bench_orange"]}[f.tier]
	var usual: String = kinds[posmod(hash(String(f.station.code)), kinds.size())]
	for run: Array in f.roofs:
		var s: float = run[0] + f.r.randf_range(1.5, 5.0)
		while s < run[1] - 2.0:
			var near := 1.0 if f.main and absf(s - f.office) < 45.0 else (.72 if f.tier in ["major", "town"] else .5)
			if f.r.randf() < near:
				var kind: String = usual if f.r.randf() < .72 else kinds[f.r.randi_range(0, kinds.size() - 1)]
				var look := f.r.randi_range(0, LOOKS - 1)
				for k in f.r.randi_range(1, 3 if kind == "chairs" else 2):
					if f.put(kind, s, 1.2, look, .10): s += 2.45
					else: break
			s += f.r.randf_range(3.5, 9.0) * (1.0 if f.tier != "major" else 1.25)

## What stands by the station master's office on the first platform.
static func _office_front(f: Face, quiet: bool) -> void:
	if not f.main: return
	var o := f.office; var r := f.r
	var way := 1.0 if r.randf() < .5 else -1.0
	match f.tier:
		"major", "town":
			f.put("notice_stand", o + way * 5.5, 9.0)
			f.put("fire_rack", o - way * 5.0, 9.0)
			f.put("water_cooler", o + way * 15.0, 14.0)
			if f.tier == "major" or r.randf() < .5: f.put("weigh_machine", o - way * 11.0, 12.0)
			f.put("bins", o + way * 9.0, 8.0)
			for k in 3: f.put("pots", o + way * (3.4 + k * 6.0) * (1 if k % 2 == 0 else -1), 4.0)
			f.put("wheelchair_ramp_sign", o - way * 8.0, 8.0)
		"small":
			f.put("fire_rack", o - way * 4.5, 8.0)
			if r.randf() < .6: f.put("notice_stand", o + way * 5.0, 8.0)
			f.put("water_cooler" if r.randf() < .45 else "basin", o + way * 13.0, 12.0)
			for k in r.randi_range(1, 3): f.put("pots", o + way * (3.6 + k * 4.5) * (1 if k % 2 == 0 else -1), 4.0)
			f.put("bins", o - way * 9.0, 8.0)
		"halt":
			f.put("hand_pump" if r.randf() < .55 and f.width > 3.0 else "basin", o + way * 12.0, 16.0)
			f.put("bin_round", o - way * 6.0, 9.0)
			if r.randf() < .5: f.put("pots", o + way * 4.5, 6.0)
	if not quiet and f.tier != "halt" and r.randf() < .35: f.put("milk_cans", o + way * 24.0, 12.0)

## Stalls: at the big stations several on every platform, at a town a couple, at a small station a tea table.
static func _trade(f: Face, quiet: bool) -> void:
	var r := f.r; var o := f.office if f.main else f.middle
	if quiet:
		return
	match f.tier:
		"major":
			f.put("stall_refresh", o + r.randf_range(20, 34), 26.0, -1, .3, 0.0, 1)
			if f.main or r.randf() < .5: f.put("stall_books", o - r.randf_range(18, 30), 24.0, -1, .3, 0.0, 1)
			if f.main or r.randf() < .6: f.put("fruit_cart", o + r.randf_range(-60, -40), 24.0, -1, .3)
			if r.randf() < .7: f.put("stall_refresh", o - r.randf_range(70, 95), 24.0, -1, .3, 0.0, 1)
			if r.randf() < .6: f.put("tea_boiler", o + r.randf_range(55, 80), 20.0, -1, .3)
		"town":
			if f.main or r.randf() < .45: f.put("stall_refresh", o + (1 if r.randf() < .5 else -1) * r.randf_range(14, 26), 24.0, -1, .3, 0.0, 1)
			if f.main and r.randf() < .6: f.put("stall_books", o - r.randf_range(14, 26), 22.0, -1, .3)
			if r.randf() < .4: f.put("fruit_cart", o + r.randf_range(26, 44), 20.0, -1, .3)
		"small":
			if f.main:
				if r.randf() < .55: f.put("tea_boiler", o + r.randf_range(12, 22), 20.0, -1, .3)
				elif r.randf() < .5: f.put("stall_refresh", o + r.randf_range(12, 24), 20.0, -1, .3)
	if f.tier != "small" or f.main:
		for k in {"major": 5, "town": 3, "small": 1}.get(f.tier, 0): f.put("bin_round", o + r.randf_range(-110, 110), 10.0)

## The parcel van's corner: near one end of the office, where the brake van stops.
static func _parcels(f: Face, quiet: bool) -> void:
	if quiet or f.tier == "halt": return
	var r := f.r
	var end := 1.0 if posmod(hash(String(f.station.code) + "van"), 2) == 0 else -1.0
	var spot := (f.office if f.main else f.middle) + end * r.randf_range(34, 58)
	var fish: bool = String(f.station.code) in FISH
	# A load is seen once: each barrow stands on one platform of the station only, the rest lies on the floor.
	var faces: Array = Bands.faces(f.station).filter(func(q: Dictionary): return Bands.usable(q))
	var mine := 0
	for i in faces.size():
		if faces[i].edge == f.face.edge and int(faces[i].platform_side) == int(f.side): mine = i
	var turn := posmod(hash(String(f.station.code) + "loads"), 97)
	var loads := ["sacks", "bike_packed", "pallet_tarp"]
	if fish: loads.append("fish_boxes")
	# (On the first platform something of all of it, on the others half, not the same half next to each other.)
	if not f.main:
		var all := loads; loads = []
		for i in all.size():
			if (i + mine + turn) % 2 == 0: loads.append(all[i])
	for i in loads.size() - 1: loads.append(loads.pop_at(r.randi_range(0, loads.size() - 1 - i)))
	for i in BARROWS.size():
		if BARROWS[i] == "barrow_water" and f.tier != "major": continue
		if (i + turn) % maxi(1, faces.size()) == mine: loads.push_front(BARROWS[i])
	var count: int = {"major": r.randi_range(4, 7) if f.main else r.randi_range(2, 4), "town": r.randi_range(2, 4) if f.main else r.randi_range(0, 2), "small": (1 if r.randf() < .55 else 0) if f.main else 0}.get(f.tier, 0)
	for k in mini(count, loads.size()):
		var kind: String = loads[k]
		f.put(kind, spot, 34.0, -1, r.randf_range(.15, .7))
		if kind == "bike_packed" and r.randf() < .5: f.put("bike_packed", spot, 34.0, -1, .12)
	if f.tier == "major":
		f.put("line_boxes", f.start + r.randf_range(24, 40) if end < 0 else f.end - r.randf_range(24, 40), 16.0)

## What people and the station's own hands have put down for a while: families' luggage near the booking hall and
## the bridge, the mail, the linen for the air-conditioned coaches, a stall's empties and spare chairs, the
## cleaners' trolley, the wheelchair. Thick in the middle, next to nothing at the ends.
static func _bustle(f: Face, quiet: bool) -> void:
	var r := f.r
	if quiet or f.tier == "halt": return
	var heart := f.office if f.main else f.middle
	var faces: Array = Bands.faces(f.station).filter(func(q: Dictionary): return Bands.usable(q))
	var mine := 0
	for i in faces.size():
		if faces[i].edge == f.face.edge and int(faces[i].platform_side) == int(f.side): mine = i
	var turn := posmod(hash(String(f.station.code) + "hands"), 89)
	# (Of these a station has one or two, each on another platform.)
	if f.tier in ["major", "town"]:
		var own := ["clean_cart", "mail_bags", "linen_bags", "clean_cart"] if f.tier == "major" else ["clean_cart", "mail_bags"]
		for i in own.size():
			if (i * 2 + turn) % faces.size() == mine: f.put(own[i], heart + (1.0 if r.randf() < .5 else -1.0) * r.randf_range(12, 62), 26.0, -1, .3)
		if f.main:
			f.put("wheelchair", heart + (1.0 if r.randf() < .5 else -1.0) * r.randf_range(6, 11), 8.0)
			if f.tier == "major": f.put("mail_bags", heart + (1.0 if r.randf() < .5 else -1.0) * r.randf_range(26, 48), 22.0, -1, .3)
	for item: Dictionary in f.out.duplicate():
		if item.kind in ["stall_refresh", "tea_boiler"] and item.has("rect"):
			var way := 1.0 if r.randf() < .5 else -1.0
			if r.randf() < .75: f.put("crates", float(item.s) + way * 2.3, 1.8, -1, .06)
			if r.randf() < .5: f.put("stools_stack", float(item.s) - way * 2.2, 1.8, -1, .06)
	for k in {"major": r.randi_range(4, 6) if f.main else r.randi_range(1, 3), "town": r.randi_range(1, 3) if f.main else r.randi_range(0, 1), "small": 1 if f.main and r.randf() < .4 else 0}.get(f.tier, 0):
		f.put("luggage_heap", heart + (1.0 if r.randf() < .5 else -1.0) * (4.0 + r.randf() * r.randf() * 75.0), 10.0, -1, .2, 0.0, 1)

## Beyond the shed: hoardings, a bit of garden, something being mended.
static func _open_end(f: Face) -> void:
	var r := f.r
	if f.face.get("island", false): return
	var beds: int = {"major": 1, "town": 2, "small": 3, "halt": 2}[f.tier]
	if f.main or f.tier in ["small", "halt"]:
		for k in beds:
			var kind := "garden_bed" if r.randf() < .6 else "planter"
			var at: float = f.office + (1.0 if k % 2 == 0 else -1.0) * r.randf_range(24, 80)
			if f.put(kind, at, 14.0, -1, .15, 0.0, -1) and kind == "planter": f.put("planter", at + 3.0, 4.0, -1, .5, 0.0, -1)
	if Bands.fenced(f.face):
		for k in {"major": 4, "town": 3, "small": 1 if r.randf() < .6 else 0, "halt": 0}[f.tier]:
			f.put("hoarding", f.middle + (1.0 if r.randf() < .5 else -1.0) * r.randf_range(50, 190), 24.0, -1, .3, 0.0, -1)
	if r.randf() < (.35 if f.main else .2):
		var at: float = f.end - r.randf_range(18, 50) if r.randf() < .5 else f.start + r.randf_range(18, 50)
		if f.put("works_heap", at, 14.0, -1, .25, 0.0, -1): f.put("cones", at + 3.0, 5.0, -1, .3)

## The open floor behind the back edge (platform_back.gd): a tree in a ring to sit on, benches with their backs to the
## wall, a tap, flowerpots, a load that waits. At towns and big stations only, thinner towards the ends; never beside
## one another in the same order. Halts stay bare, small stations but for a bench.
static func _behind(f: Face, quiet: bool, graph) -> void:
	if f.strip.is_empty() or f.tier == "halt": return
	var r := f.r; var heart := f.office if f.main else f.middle
	var bench := "bench_granite" if f.tier == "major" else "bench_orange"
	var last := ""; var tree := -INF; var taps := 0
	var s: float = f.start + r.randf_range(14, 30)
	while s < f.end - 14.0:
		var far := clampf(absf(s - heart) / 230.0, 0.0, 1.0)
		if f.deep(s - 1.4, s + 1.4) >= .8 and r.randf() < (.92 if f.tier == "major" else (.72 if f.tier == "town" else .22)) * lerpf(1.0, .7, far):
			var picks := [bench, bench, "pots", "planter", "tree_ring", "tree_ring", "tree_ring"] if f.tier != "small" else [bench]
			if not quiet and f.tier != "small" and far < .5: picks.append_array(["sacks", "pallet_tarp"])
			if taps < 2 and f.tier != "small": picks.append("basin")
			var what: String = picks[r.randi_range(0, picks.size() - 1)]
			if what == last and what != bench: what = bench
			if what == "tree_ring" and (s - tree < 30.0 or not _tree_fits(f, graph, s)): what = bench
			if f.put(what, s, 1.8, -1, .5, 0.0, -1):
				last = what
				var at: float = f.out[-1].s
				if what == "tree_ring": tree = at
				elif what == "basin": taps += 1
				elif what == bench and r.randf() < .6: f.put(bench, at + 2.6, .9, int(f.out[-1].look), .3, 0.0, -1)
				elif what == "pots" and r.randf() < .6: f.put("pots", at + 2.2, .9, -1, .2, 0.0, -1)
		s += r.randf_range(7, 16) * (1.0 if f.tier == "major" else 1.35)

## A crown 5 m wide: clear of the wires (its edge 3.6 m and more from the track's middle), of the shed's roof, and only
## where the line runs straight past, so that it stands in the way of no signal.
const CROWN := 2.55
static func _tree_fits(f: Face, graph, s: float) -> bool:
	var deep := f.deep(s - 3.5, s + 3.5)
	if deep < 1.6 or f.rear + deep - 1.32 - CROWN < 3.6: return false
	if s < f.start + 45.0 or s > f.end - 45.0: return false
	for post: Array in f.strip.get("posts", []):
		if absf(float(post[0]) - s) < 4.5: return false
	for run: Array in f.roofs:
		if s > float(run[0]) - 5.0 and s < float(run[1]) + 5.0: return false
	var length: float = graph.edges[f.face.edge].length
	var a: Vector3 = graph.tangent(f.face.edge, maxf(s - 90.0, 0.0), 1); var b: Vector3 = graph.tangent(f.face.edge, minf(s + 90.0, length), 1)
	return a.normalized().dot(b.normalized()) > .9994

## On the columns: name plates (where they are known), battens between them, switch boxes and conduit, downpipes; between them hung boards.
static func _columns(f: Face, Civil, w) -> void:
	var graph = w.graph
	if f.face.get("island", false) and not f.face.get("primary", true): return
	var island: bool = f.face.get("island", false)
	var centre: float = EDGE + (f.width if island else f.width * .5)
	var r := f.r
	var plates: String = PLATES.get(String(f.station.code), "")
	if plates in ["post", "both"]:
		var span: Vector2 = preload("res://sim/berth_clearance.gd").platform_span(w, f.face.edge)
		var posts: Array = preload("res://game/station_lighting.gd").post_positions(span, f.middle, 48.0 if f.station.get("through_halt", false) else 180.0)
		for i in range(1, posts.size(), 3):
			if Civil.near_bridge(graph, f.station, f.face.edge, posts[i], -16, 28): continue
			f.add("nameplate", posts[i], EDGE + f.width * .5 - .10, 0.0, 2.35, 0, false)
	for run: Array in Civil.shed_runs(graph, f.station, f.face):
		for s: float in run:
			if Civil.near_bridge(graph, f.station, f.face.edge, s, -10, 22): continue
			var k := posmod(roundi(s), 72) / 12      # (the shed's own fire boards stand on 1, notices on 3)
			if k % 2 == 0 and plates in ["column", "both"]:
				f.add("nameplate", s, centre - .13, 0.0, 2.62, 0, false)
				if island: f.add("nameplate", s, centre + .13, PI, 2.62, 0, false)
			# Rows of battens under the shed, two to a bay at the big stations.
			if f.tier in ["major", "town"] or k % 2 == 0:
				if Civil.shade_at([run], s + 6.0) > .6:
					for off: float in ([-1.15, 1.15] if island else [-.55]): f.add("tube_light", s + 6.0, centre + off, 0.0, 5.0, 0, false)
			if k == 2 or k == 4: f.add("column_gear", s, centre, 0.0 if r.randf() < .5 else PI, 0.0, 0, false)
			if k == 5 and f.tier != "major" and f.width > 3.2:
				# (Down the back of the column; on an island its own half, the far one is the other face's.)
				var foot := Rect2(s - .1, centre - .48 if island else centre + .1, .2, .38)
				if (f.shut + f.taken).all(func(o: Rect2): return not o.intersects(foot)):
					f.add("downpipe", s, centre, 0.0 if island else PI, 0.0, 0, false)
					f.out[-1].rect = foot; f.taken.append(foot)
			if f.tier in ["major", "town"] and r.randf() < (.34 if f.main else .2) and Civil.shade_at([run], s + 3.2) > .6:
				f.add("flex_hang", s + 3.2, centre, PI * .5, 4.44, r.randi_range(0, LOOKS - 1), false)

## Words and pictures painted on the wall behind the platform, where nothing stands before it.
static func _walls(f: Face, w) -> void:
	if not f.walled: return
	var r := f.r
	var at: float = EDGE + f.width + .02 - preload("res://game/station_boundary_mesh.gd").THICK
	var Sites := preload("res://game/coastal_station_sites.gd")
	var s := f.start + r.randf_range(10, 22)
	while s < f.end - 10.0:
		var kind: String = ["wall_clean", "wall_line", "wall_save", "wall_green", "wall_mural"][r.randi_range(0, 4)]
		var half := 3.3 if kind == "wall_mural" else 1.4
		# (Where the floor behind is deeper the wall stands farther back, and must run straight here.)
		var Back := preload("res://game/platform_back.gd")
		var back: float = Back.deep(f.strip, s)
		var here := Rect2(s - half, at + back - .3, half * 2.0, .3)
		var clear := absf(Back.deep(f.strip, s - half) - back) < .02 and absf(Back.deep(f.strip, s + half) - back) < .02
		for o: Rect2 in f.taken: clear = clear and not here.intersects(o)
		for o: Rect2 in f.shut: clear = clear and not here.intersects(o)
		if clear: f.add(kind, s, at + back, 0.0, .02, 0, false); f.out[-1].wall = true
		s += r.randf_range(16, 44) + half

# --- drawing --------------------------------------------------------------------------------------

## All the things of a station, on its builder's thread.
static func draw(root: Node3D, w, station: Dictionary, origin: Vector3, geo = null, trees = null) -> int:
	if not on(): return 0
	var Nav := preload("res://game/platform_navigation.gd")
	var graph = w.graph
	var made := 0
	# In handfuls: the streamer brings a chunk in child by child within its frame budget (geographic_world.gd
	# _activate()), so a thousand pieces under one node would all arrive in one frame.
	var kit: Node3D = null
	var stretches := {}
	for face: Dictionary in Bands.faces(station):
		if not Bands.usable(face): continue
		var nav = Nav.new(w, face.edge, int(face.platform_side))
		if nav.edge.is_empty(): continue
		for item: Dictionary in plan(w, station, face, nav):
			var along: Vector3 = graph.tangent(face.edge, item.s, 1)
			along = Vector3(along.x, 0, along.z).normalized()
			var away: Vector3 = along.cross(Vector3.UP) * float(face.platform_side)
			var at: Vector3 = graph.position_relative(face.edge, item.s, origin) + away * float(item.lateral) + Vector3.UP * (FLOOR + .008 + float(item.y))
			if item.get("wall", false) and geo != null and preload("res://game/coastal_station_sites.gd").contains(geo.station_sites, at.x + origin.x, at.z + origin.z, 3.4): continue
			var basis := Basis(along * float(face.platform_side), Vector3.UP, away) * Basis(Vector3.UP, float(item.turn))
			var pose := Transform3D(basis, at)
			if item.kind == "tree_ring" and trees != null: trees.append(at + Vector3.UP * .36)   # (the scenery's own tree comes up through it)
			var key := Vector2i(floori(at.x / STRETCH), floori(at.z / STRETCH))
			if not stretches.has(key): stretches[key] = []
			stretches[key].append([item, pose])
			if item.kind != "nameplate" and flat(item.kind): continue
			if kit == null or kit.get_child_count() >= HANDFUL: kit = Node3D.new(); kit.name = "StationKit%d" % made; root.add_child(kit)
			made += _stand(kit, item, pose, station, made)
	# What hangs and is painted on the building's wall (station_walls.gd).
	for item: Dictionary in preload("res://game/station_walls.gd").plan(w, station):
		if not _pack.get_meta("afar").has(item.kind): continue
		var pose := Transform3D(item.at.basis, item.at.origin - origin)
		var key := Vector2i(floori(pose.origin.x / STRETCH), floori(pose.origin.z / STRETCH))
		if not stretches.has(key): stretches[key] = []
		stretches[key].append([item, pose])
	for key: Vector2i in stretches:
		_join(root, stretches[key], _tamil(station), "KitFar%d_%d" % [key.x, key.y])
		made += 1
	return made

static func _far_of(kind: String) -> float:
	return FAR_BIG if (_pack.get_meta("box")[kind] as AABB).size.length() > 2.2 else FAR_SMALL

## Drawn in the joined mesh from right before it on: flat and light things, and everything on the building's wall.
static func flat(kind: String) -> bool:
	return kind in FLAT or kind == "tube_light" or kind.substr(0, 2) in ["w_", "p_", "h_"]

static func _near_of(kind: String) -> float:
	if flat(kind): return 0.0
	return NEAR_OF.get(kind, NEAR_BIG if (_pack.get_meta("box")[kind] as AABB).size.length() > 2.2 else NEAR_SMALL)

## The far form's colours and picture places for one look, as station_kit.gdshaderinc would make them for a near one.
static func _tint(kind: String, look: int, tamil: int) -> Array:
	var key := "%s %d %d" % [kind, look, tamil]
	_lock.lock()
	var done: Array = _tinted.get(key, [])
	_lock.unlock()
	if not done.is_empty(): return done
	var raw: Array = _pack.get_meta("afar")[kind]; var paint: PackedColorArray = _pack.get_meta("paint")
	# (Copies: a packed array taken out of an Array is the same one, and the next look would start from this one's.)
	var colours := (raw[2] as PackedColorArray).duplicate(); var uv := (raw[3] as PackedVector2Array).duplicate(); var normals: PackedVector3Array = raw[1]
	for i in colours.size():
		var c := colours[i]; var slot := roundi(c.a * 255.0)
		if slot == 250: uv[i].y += tamil * .125
		elif slot == 251: uv[i] += Vector2((look % 4) * .25, (look / 4) * .0625)
		elif slot > 0:
			var p := paint[slot * 4 + look % 4]
			c = Color(minf(1.0, c.r * sqrt(p.r * 1.5)), minf(1.0, c.g * sqrt(p.g * 1.5)), minf(1.0, c.b * sqrt(p.b * 1.5)))
		c.a = normals[i].z * .5 + .5
		colours[i] = c
	done = [colours, uv]
	_lock.lock(); _tinted[key] = done; _lock.unlock()
	return done

## One mesh of all the things of a stretch, for everything but the few steps round the eye.
static func _join(root: Node3D, things: Array, tamil: int, label: String) -> void:
	var from: Vector3 = (things[0][1] as Transform3D).origin
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray()
	var u := PackedVector2Array(); var u2 := PackedVector2Array(); var about := PackedVector4Array(); var index := PackedInt32Array()
	var far := 0.0
	for thing: Array in things:
		var item: Dictionary = thing[0]; var pose: Transform3D = thing[1]
		var raw: Array = _pack.get_meta("afar")[item.kind]; var tinted := _tint(item.kind, int(item.look), tamil)
		var middle: Vector3 = (_pack.get_meta("box")[item.kind] as AABB).get_center()
		var place := Transform3D(pose.basis, pose.origin - from)
		var reach := _far_of(item.kind); far = maxf(far, reach)
		var had := v.size()
		v.append_array(place * (raw[0] as PackedVector3Array)); n.append_array(Transform3D(pose.basis, Vector3.ZERO) * (raw[1] as PackedVector3Array))
		c.append_array(tinted[0]); u.append_array(tinted[1]); u2.append_array(raw[4])
		var code := _near_of(item.kind) + (128.0 if item.open else 0.0) + (256.0 if reach == FAR_BIG else 0.0) + clampf(middle.y / 16.0, 0.0, .99)
		var at: Vector3 = place * middle
		var one := PackedVector4Array(); one.resize(raw[0].size()); one.fill(Vector4(at.x, at.y, at.z, code)); about.append_array(one)
		var i := index.size(); var more: PackedInt32Array = raw[5]
		index.append_array(more)
		if had > 0:
			for k in range(i, index.size()): index[k] += had
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_TEX_UV] = u; arrays[Mesh.ARRAY_TEX_UV2] = u2
	arrays[Mesh.ARRAY_CUSTOM0] = about.to_byte_array().to_float32_array(); arrays[Mesh.ARRAY_INDEX] = index
	preload("res://game/upload_pacer.gd").acquire(v.size() * 56 + index.size() * 4)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var node := MeshInstance3D.new(); node.name = label; node.mesh = mesh; node.material_override = _joined
	node.position = from
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = far + mesh.get_aabb().size.length() * .5
	root.add_child(node)

static func _tamil(station: Dictionary) -> int:
	return 1 if preload("res://game/station_board_names.gd").tamil(station) else 0   # (as its name board)

static func _stand(root: Node3D, item: Dictionary, at: Transform3D, station: Dictionary, number: int) -> int:
	if item.kind not in FLAT:
		var node := MeshInstance3D.new()
		node.name = "Kit%d" % number
		node.mesh = _pack.get_meta("meshes")[item.kind][0]
		node.material_override = _materials[_tamil(station)][1 if item.open else 0][int(item.look)]
		node.transform = at
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED   # (it stays out of the bounced light: gi_participation.gd)
		# A small thing throws a shadow only where the sun reaches it. (Not a plainer shadow_mesh: the engine draws the
		# depth pass with it too, and the full form then fails against it, 28 Dec 2026.)
		var big := _far_of(item.kind) == FAR_BIG
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big or item.open else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = _near_of(item.kind)
		root.add_child(node)
	if item.kind == "nameplate":
		# Three scripts as in the photographs: in Kerala Malayalam over the ring and Hindi on the bar, in Tamil Nadu
		# Hindi over the ring and Tamil on the bar; English below.
		var Names := preload("res://game/station_board_names.gd")
		var tamil := _tamil(station) == 1
		var rows := [Names.hindi(station) if tamil else Names.local(station), Names.local(station) if tamil else Names.hindi(station), String(station.get("board_name", station.name)).to_upper()]
		for i in 3:
			var words: String = rows[i]
			if words.is_empty(): continue
			var label := Label3D.new(); label.name = "KitName%d_%d" % [number, i]
			var high: float = [.062, .070, .046][i]; var wide: float = [.27, .56, .30][i]
			# The nameboard's own font and size: its letters for every station are drawn before play (font_warmup.gd).
			Words.put(label,&"font",preload("res://game/station_nameboard.gd").font()); Words.put(label,&"font_size",96)
			Words.put(label,&"pixel_size",minf(high / 68.0, wide / maxf(1.0, preload("res://game/station_nameboard.gd").measure(words, 96).x)))
			Words.put(label,&"modulate",Color(.95, .95, .93) if i == 1 else Color(.10, .13, .33)); Words.put(label,&"outline_size",0); Words.put(label,&"shaded",true)
			label.transform = at * Transform3D(Basis(Vector3.UP, PI), Vector3(0, [.215, 0.0, -.205][i], -.026))
			label.visibility_range_end = 22.0
			root.add_child(label)
	return 1
