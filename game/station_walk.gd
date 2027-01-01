extends RefCounted
## The one walkable surface of a station for a person on foot (docs/walking.md): every platform
## face and island, the ramps at their ends, the footbridge with its stairs, the way to the
## station's front and its forecourt, and the foot crossing where there is no bridge.
##
## It is a set of floor triangles and of walls, in the frame the station is drawn in (`origin`,
## the same as geographic_railway_chunk.build_station), made from the same plans and mostly by
## the same functions that draw them (station_walk_recorder.gd). Standing is having floor under
## the feet all round; so nobody steps off an edge, whatever lies beyond it. On a platform the
## rules of platform_navigation.gd hold as well: seats, columns, the waiting crowd.
##
## Pure data after build(): no nodes, so it is made on a background thread and tested headless.
## Heights are the floor's; positions (x, floor, z) in `origin`'s frame.
const Civil := preload("res://game/station_platform_civil.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Crossing := preload("res://game/station_walk_crossing.gd")
const Front := preload("res://game/station_walk_front.gd")
const Recorder := preload("res://game/station_walk_recorder.gd")
const RADIUS := .20
const STEP := .25            # the highest step up or down a person takes
const SEAM := .06            # floors this close count as joined
const HEAD := 1.75           # walls that begin above this are walked under
const CELL := 2.0
const SLICE := .08           # a move is made in pieces no longer than this
## The points of the foot's circle that must have floor under them.
const RING := [Vector2(.2, 0), Vector2(.1414, .1414), Vector2(0, .2), Vector2(-.1414, .1414), Vector2(-.2, 0), Vector2(-.1414, -.1414), Vector2(0, -.2), Vector2(.1414, -.1414)]

var station := {}
var code := ""
var origin := Vector3.ZERO
var parts: Array = []        # {kind, sound, nav (a face's rules) or null, ...}
var navs: Array = []         # the platform faces' rules, one a face
var entrance := Vector3.INF  # in front of the station building, or INF where nothing is drawn there
var gate := Vector3.INF      # where the way to it leaves the platform
var dues: Array = []         # seconds to the next train on each of them
var fronts: Array = []       # [gate, entrance] of a second building
var links: Array = []        # tracks a person may cross on foot: station_walk_crossing.gd
var stair_line := {}         # the footbridge (station_platform_civil.bridge_shape)
# A triangle: its height a*x+b*z+c, then three edges nx*x+nz*z+d (metres inside).
var _tri := PackedFloat64Array()
var _corners := PackedFloat32Array()   # x, z of its three corners
var _uv := PackedFloat64Array()   # on a face: s and lateral, each a*x+b*z+c
var _part := PackedInt32Array()
var _cells := {}
var _wall := PackedFloat64Array() # ax, az, bx, bz, low, high
var _wall_cells := {}
var _height := 0.0           # of the floor the last _floor() found
var _graph: TrackGraph

# --- making it --------------------------------------------------------------------

## `geo`: the ground (game/geographic_data.gd), a copy of the calling thread's own.
static func build(world, where: Dictionary, geo) -> RefCounted:
	var net = load("res://game/station_walk.gd").new()
	net._build(world, where, geo)
	return net

func _build(world, where: Dictionary, geo) -> void:
	station = where; code = String(station.code); _graph = world.graph
	origin = Vector3(floorf(station.origin.x / 256) * 256, 0, floorf(station.origin.z / 256) * 256)
	for face: Dictionary in Bands.faces(station): _face(world, face, geo)
	_bridge(world)
	_crossing(world)
	_front(world, geo)

func _crossing(world) -> void:
	var it := Crossing.shape(world, station, origin)
	if it.is_empty(): return
	var index := parts.size()
	parts.append({kind = "crossing", sound = "stone", nav = null})
	for floor: Array in Crossing.floors(world, station, origin): _floor_quad(floor[0], floor[1], floor[2], floor[3], index)
	links = it.tracks
	for track: Dictionary in links:
		var post: Vector3 = track.p + track.out * (float(track.reach) + .35) + track.f * .9
		_wall_box(post, track.f * .05, track.out * .05, post.y, post.y + 3.0)
	for lamp: Array in Crossing.lamps(world, station, origin):
		_wall_box(lamp[0], lamp[1] * .08, lamp[1].cross(Vector3.UP) * .08, lamp[0].y, lamp[0].y + 6.0)

## The building, the way beside it and what lies before it: what draws them says where they are.
func _front(world, geo) -> void:
	for way: Dictionary in Front.ways(world, station):
		var ends: Array = Front.ends(geo, way)
		if not gate.is_finite(): gate = ends[0] - origin; entrance = ends[1] - origin
		else: fronts.append([ends[0] - origin, ends[1] - origin])
	var record := Recorder.new(); record.sound = "stone"
	Front.draw(record, null, geo, world, station, origin)
	add(record, "path")
	record = Recorder.new(); record.sound = "stone"
	for plan: Dictionary in preload("res://game/station_building_places.gd").plans(world, station):
		var Building := preload("res://game/kerala_station_building.gd")
		var p: Vector3 = plan.building - origin
		for foot: Vector3 in preload("res://game/station_precinct_plan.gd").apron_posts(plan):
			_wall_box(foot - origin, plan.basis.x * .1, plan.basis.z * .1, foot.y - origin.y, foot.y - origin.y + 6.0)
		if not Building.replaces(plan.id):
			record.box("", p + Vector3.UP * 3.0, Vector3(plan.footprint.x - 2.0, 6.0, plan.footprint.y - 2.0), Color.WHITE, plan.basis)
			continue
		var road: String = station.platform_tracks[0]
		var floor_y: float = world.graph.position(road, preload("res://sim/berth_clearance.gd").heart(world.graph.edges[road])).y + 1.26
		# No root, so no lettering. Never make labels here and free them: this runs on a thread, and the main thread lays a new
		# label's words out from its message queue. Freed meanwhile, the game stops (docs/walking.md, 31 December 2026).
		Building.draw_building(Building.Drawer.new(record, Transform3D(plan.basis, p)), null, station, Building.style(station, plan.id), plan.footprint, clampf(floor_y - plan.building.y, .45, 2.2), hash(plan.id))
	add(record, "building")
	record = Recorder.new(); record.sound = "stone"
	var View := preload("res://game/station_precinct_view.gd")
	if station.get("through_halt", false): View.halt_boundary(record, geo, station, origin)
	else: View.draw(record, geo, world, station, origin, record)
	add(record, "front")

func _face(world, face: Dictionary, geo) -> void:
	var graph: TrackGraph = world.graph
	var width: float = face.platform_width
	if width < .6: return
	var side: float = face.platform_side
	var nav = Nav.new(world, face.edge, int(side))
	if nav.edge.is_empty(): return
	var part := {kind = "platform", sound = "platform", nav = nav, rects = _by_s(nav)}
	navs.append(nav)
	var index := parts.size()
	parts.append(part)
	# The pieces build_station draws, one floor each.
	for s: int in range(ceili(nav.start), ceili(nav.end), 8):
		var s_b := minf(s + 8, nav.end)
		var a := graph.position_relative(face.edge, s, origin) + Vector3.UP * 1.26
		var b := graph.position_relative(face.edge, s_b, origin) + Vector3.UP * 1.26
		var ra := graph.tangent(face.edge, s, 1).cross(Vector3.UP) * side
		var rb := graph.tangent(face.edge, s_b, 1).cross(Vector3.UP) * side
		var far: float = Civil.EDGE + Civil.width_at(graph, face, s, s); var far_b: float = Civil.EDGE + Civil.width_at(graph, face, s_b, s_b)
		_floor_quad(a + ra * Civil.EDGE, b + rb * Civil.EDGE, b + rb * far_b, a + ra * far, index,
			[Vector2(s, Civil.EDGE), Vector2(s_b, Civil.EDGE), Vector2(s_b, far_b), Vector2(s, far)])
	# The strip behind the back edge (platform_back.gd draw()).
	const Back := preload("res://game/platform_back.gd")
	for piece: Array in Back.pieces(nav.strip):
		var row := []
		for k in 2:
			var c: Vector3 = graph.position_relative(face.edge, piece[k], origin) + Vector3.UP * 1.26
			var away := graph.tangent(face.edge, piece[k], 1).cross(Vector3.UP) * side
			row.append([c + away * (Civil.EDGE + width - .05), c + away * (Civil.EDGE + width + float(piece[2 + k]))])
		_floor_quad(row[0][0], row[1][0], row[1][1], row[0][1], index, [Vector2(piece[0], Civil.EDGE + width - .05), Vector2(piece[1], Civil.EDGE + width - .05),
			Vector2(piece[1], Civil.EDGE + width + float(piece[3])), Vector2(piece[0], Civil.EDGE + width + float(piece[2]))])
	var ramp := parts.size()
	parts.append({kind = "ramp", sound = "platform", nav = null, edge = face.edge, side = side, feet = []})
	for end in 2:
		var line := Civil.ramp_line(geo, graph, face.edge, float(ceili(nav.start)) if end == 0 else nav.end, -1.0 if end == 0 else 1.0, side, width, origin, Crossing.at_end(world, station, face.edge, -1.0 if end == 0 else 1.0))
		if line.is_empty(): continue
		# (Its foot can be walked to where it does not narrow to a strip for want of room.)
		if range(5).all(func(i): return line.near[i].distance_to(line.far[i]) > .7): parts[ramp].feet.append((line.near[4] + line.far[4]) * .5)
		for i in 4: _floor_quad(line.near[i], line.near[i + 1], line.far[i + 1], line.far[i], ramp)

## A face's obstacles by the ten metres they stand in; the footbridge's stairs are not among them
## (they are climbed, and have walls of their own).
static func _by_s(nav) -> Dictionary:
	var by := {}
	for i in nav.obstacles.size():
		if nav.stairs.has(i): continue
		var rect: Rect2 = nav.obstacles[i]
		for k in range(floori(rect.position.x / 10.0), floori(rect.end.x / 10.0) + 1):
			if not by.has(k): by[k] = []
			by[k].append(rect)
	return by

func _bridge(world) -> void:
	stair_line = Civil.bridge_shape(world.graph, station, origin)
	if stair_line.is_empty(): return
	var f: Vector3 = stair_line.f; var r: Vector3 = stair_line.r
	var deck := parts.size()
	parts.append({kind = "bridge", sound = "steel", nav = null})
	var up := Vector3.UP * Civil.DECK
	var half := Civil.DECK_HALF - .15
	var start: Vector3 = stair_line.start + r * .1 + up; var end: Vector3 = stair_line.end - r * .1 + up
	_floor_quad(start - f * half, end - f * half, end + f * half, start + f * half, deck)
	for stair: Dictionary in stair_line.stairs:
		var index := parts.size()
		parts.append({kind = "stair", sound = "steel", nav = null, edge = stair.edge, side = stair.side})
		var at: Vector3 = stair.at
		# The line through the middle of the treads: level with the deck half a tread before the
		# first one, with the platform half a tread before the last one ends.
		var top := 1.6 - Civil.STAIR_GOING * .5
		var foot: float = 1.6 + (float(stair.steps) - .5) * Civil.STAIR_GOING
		var w: Vector3 = r * float(stair.half)
		var high: Vector3 = Vector3.UP * float(stair.deck); var low := Vector3.UP * 1.26
		_floor_quad(at - w + f * (half - .02) + high, at + w + f * (half - .02) + high, at + w + f * (top + .001) + high, at - w + f * (top + .001) + high, index)
		_floor_quad(at - w + f * top + high, at + w + f * top + high, at + w + f * foot + low, at - w + f * foot + low, index)
		# Its sides for those beside it or under it, and the last of the way under, too low to walk.
		var slope: float = (float(stair.deck) - 1.26) / (foot - top)
		var last: float = 1.6 + float(stair.steps) * Civil.STAIR_GOING
		var stoop := foot - (HEAD + .35) / slope
		for signum: float in [-1.0, 1.0]:
			var o: Vector3 = at + r * signum * (float(stair.half) + .03)
			_wall_line(o + f * stoop, o + f * last, at.y + .9, at.y + 1.26 + HEAD)
			_wall_box(at + r * signum * (float(stair.half) - .18), f * .24, r * .24, at.y + 1.0, at.y + 7.8)
		_wall_line(at - w + f * stoop, at + w + f * stoop, at.y + .9, at.y + 1.26 + .5)

## What a recorder kept, as one part of the net.
func add(record, kind: String) -> void:
	var by := {}
	for i in record.floors.size():
		var sound: String = record.sounds[i]
		if not by.has(sound):
			by[sound] = parts.size()
			parts.append({kind = kind, sound = sound, nav = null})
		_triangle(record.floors[i][0], record.floors[i][1], record.floors[i][2], by[sound])
	for w: Array in record.walls: _wall_add(w[0], w[1], w[2], w[3])

func _floor_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, part: int, uv: Array = []) -> void:
	_triangle(a, b, c, part, [] if uv.is_empty() else [uv[0], uv[1], uv[2]])
	_triangle(a, c, d, part, [] if uv.is_empty() else [uv[0], uv[2], uv[3]])

func _triangle(a: Vector3, b: Vector3, c: Vector3, part: int, uv: Array = []) -> void:
	var n := (b - a).cross(c - a)
	if absf(n.y) < .0004: return
	if n.y < 0.0:
		var t := b; b = c; c = t; n = -n
		if not uv.is_empty(): uv = [uv[0], uv[2], uv[1]]
	var index := _part.size()
	_part.append(part)
	_corners.append_array([a.x, a.z, b.x, b.z, c.x, c.z])
	_tri.append_array([-n.x / n.y, -n.z / n.y, a.y + (n.x * a.x + n.z * a.z) / n.y])
	for pair: Array in [[a, b], [b, c], [c, a]]:
		var p: Vector3 = pair[0]; var q: Vector3 = pair[1]
		var inward := Vector2(q.z - p.z, p.x - q.x).normalized()
		_tri.append_array([inward.x, inward.y, -(inward.x * p.x + inward.y * p.z)])
	if uv.is_empty(): _uv.append_array([0, 0, 0, 0, 0, 0])
	else:
		var det := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		for k in 2:
			var d1: float = uv[1][k] - uv[0][k]; var d2: float = uv[2][k] - uv[0][k]
			var gx := (d1 * (c.z - a.z) - d2 * (b.z - a.z)) / det
			var gz := (d2 * (b.x - a.x) - d1 * (c.x - a.x)) / det
			_uv.append_array([gx, gz, float(uv[0][k]) - gx * a.x - gz * a.z])
	var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z))) - Vector2.ONE * SEAM
	var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z))) + Vector2.ONE * SEAM
	for x in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for z in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			# Not the cells a long thin triangle only passes by.
			var cx := (x + .5) * CELL; var cz := (z + .5) * CELL
			var o := index * 12
			var reach := CELL * .708 + SEAM
			if _tri[o + 3] * cx + _tri[o + 4] * cz + _tri[o + 5] < -reach or _tri[o + 6] * cx + _tri[o + 7] * cz + _tri[o + 8] < -reach or _tri[o + 9] * cx + _tri[o + 10] * cz + _tri[o + 11] < -reach: continue
			var key := Vector2i(x, z)
			if not _cells.has(key): _cells[key] = []
			_cells[key].append(index)

func _wall_line(a: Vector3, b: Vector3, low: float, high: float) -> void:
	_wall_add(Vector2(a.x, a.z), Vector2(b.x, b.z), low, high)

func _wall_box(c: Vector3, x: Vector3, z: Vector3, low: float, high: float) -> void:
	_wall_line(c - x - z, c + x - z, low, high); _wall_line(c + x - z, c + x + z, low, high)
	_wall_line(c + x + z, c - x + z, low, high); _wall_line(c - x + z, c - x - z, low, high)

func _wall_add(a: Vector2, b: Vector2, low: float, high: float) -> void:
	if high - low < .02: return
	var index := _wall.size() / 6
	_wall.append_array([a.x, a.y, b.x, b.y, low, high])
	var seen := {}
	var count := maxi(1, ceili(a.distance_to(b) / 1.0))
	for i in count + 1:
		var p := a.lerp(b, float(i) / count)
		for ox: float in [-.75, .75]:
			for oz: float in [-.75, .75]:
				var key := Vector2i(floori((p.x + ox) / CELL), floori((p.y + oz) / CELL))
				if seen.has(key): continue
				seen[key] = true
				if not _wall_cells.has(key): _wall_cells[key] = []
				_wall_cells[key].append(index)

# --- standing and walking -----------------------------------------------------------

## The highest floor at (x, z) no higher than `most` and no lower than `least`: its triangle, or
## -1. `_height` is then its height.
func _floor(x: float, z: float, least: float, most: float) -> int:
	var found := -1
	var best := least
	# (A floor truly underfoot goes before one whose edge is only within a seam of it.)
	var beside := -1
	var next := least
	for t: int in _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var o := t * 12
		var h := _tri[o] * x + _tri[o + 1] * z + _tri[o + 2]
		if h > most or h < best: continue
		var inside := minf(_tri[o + 3] * x + _tri[o + 4] * z + _tri[o + 5], minf(_tri[o + 6] * x + _tri[o + 7] * z + _tri[o + 8], _tri[o + 9] * x + _tri[o + 10] * z + _tri[o + 11]))
		if inside >= -.0005: best = h; found = t
		elif inside >= -SEAM and h >= next and _by(t, Vector2(x, z)): next = h; beside = t
	if found < 0: best = next; found = beside
	_height = best
	return found

## Within a seam of the triangle itself. (Within a seam of its three lines is not enough: past the sharp corner of a long
## thin one, a step's tread, that runs out into a spike. At Thiruvananthapuram's entrance one stood in the air on it, 2 m
## beside the steps, and could not get down.)
func _by(t: int, at: Vector2) -> bool:
	var o := t * 6
	var a := Vector2(_corners[o], _corners[o + 1]); var b := Vector2(_corners[o + 2], _corners[o + 3]); var c := Vector2(_corners[o + 4], _corners[o + 5])
	for pair: Array in [[a, b], [b, c], [c, a]]:
		if Geometry2D.get_closest_point_to_segment(at, pair[0], pair[1]).distance_to(at) <= SEAM + .001: return true
	return false

## (s along the road, metres out from the track) on a face's triangle.
func _face_place(t: int, x: float, z: float) -> Vector2:
	var o := t * 6
	return Vector2(_uv[o] * x + _uv[o + 1] * z + _uv[o + 2], _uv[o + 3] * x + _uv[o + 4] * z + _uv[o + 5])

## Can a person whose feet were at height `from` stand at (x, z)? The place with the floor's
## height, or Vector3.INF. `homes`: the waiting people are in the way (at their homes and, on
## top of that, where they are just now).
func stand(x: float, z: float, from: float, homes: bool = true) -> Vector3:
	var t := _floor(x, z, from - STEP, from + STEP)
	if t < 0: return Vector3.INF
	var y := _height
	var part: Dictionary = parts[_part[t]]
	if part.nav != null and not _face_clear(part, _face_place(t, x, z), homes): return Vector3.INF
	var short := 0
	for ring: Vector2 in RING:
		if _floor(x + ring.x, z + ring.y, y - STEP - .05, y + STEP + .05) < 0:
			short += 1
			if short > 1: return Vector3.INF
	if _walled(x, z, y): return Vector3.INF
	return Vector3(x, y, z)

func _face_clear(part: Dictionary, p: Vector2, homes: bool) -> bool:
	# The coping: a foot's breadth, as on the old one-face surface.
	if p.y < Civil.EDGE + RADIUS: return false
	for rect: Rect2 in part.rects.get(floori(p.x / 10.0), []):
		if rect.has_point(p): return false
	return not homes or not preload("res://game/platform_crowd_moves.gd").in_the_way(code, part.nav.edge, p)

func _walled(x: float, z: float, y: float) -> bool:
	for w: int in _wall_cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var o := w * 6
		if _wall[o + 5] < y + STEP + .02 or _wall[o + 4] > y + HEAD: continue
		var ax := _wall[o]; var az := _wall[o + 1]
		var dx := _wall[o + 2] - ax; var dz := _wall[o + 3] - az
		var u := clampf(((x - ax) * dx + (z - az) * dz) / maxf(dx * dx + dz * dz, 1e-9), 0.0, 1.0)
		var ex := x - ax - dx * u; var ez := z - az - dz * u
		if ex * ex + ez * ez < RADIUS * RADIUS: return true
	return false

## A walk of `by` (x, z) from `at`: along walls and edges where it cannot go straight.
func move(at: Vector3, by: Vector2) -> Vector3:
	var count := maxi(1, ceili(by.length() / SLICE))
	var step := by / count
	var p := at
	for i in count:
		var moved := false
		for turn: float in [0.0, .45, -.45, .9, -.9, 1.3, -1.3]:
			var d := step.rotated(turn) * cos(turn)
			var q := stand(p.x + d.x, p.z + d.y, p.y)
			if q.is_finite() and _may_cross(p, q): p = q; moved = true; break
		if moved: continue
		# Somebody has walked up to where one stands: one may walk away through their edge.
		if not stand(p.x, p.z, p.y).is_finite():
			var q := stand(p.x + step.x, p.z + step.y, p.y, false)
			if q.is_finite() and _may_cross(p, q): p = q; continue
		break
	return p

## Nobody steps onto a track a train is close to, nor sets out from the platform while one comes
## on the other; who is on a track may always leave it. `dues`: seconds, a track each (look_out()).
func _may_cross(from: Vector3, to: Vector3) -> bool:
	if dues.is_empty(): return true
	for i in links.size():
		if not _on_track(links[i], to) or _on_track(links[i], from): continue
		if dues[i] < Crossing.HOLD: return false
		if (from - links[i].p).dot(links[i].out) > 0 and dues[1 - i] < Crossing.HOLD: return false
	return true

func _on_track(link: Dictionary, at: Vector3) -> bool:
	var d: Vector3 = at - link.p
	return absf(d.dot(link.out)) < Crossing.DANGER and absf(d.dot(link.f)) < Crossing.WIDE

## The trains as they are now, for the foot crossing.
func look_out(trains: Array) -> void:
	dues.clear()
	for link: Dictionary in links: dues.append(Crossing.due(Vector2(link.p.x + origin.x, link.p.z + origin.z), trains))

func by_crossing(at: Vector3, reach: float) -> bool:
	return links.any(func(link): return Vector2(at.x - link.p.x, at.z - link.p.z).length() < reach)

## Which way off the track, where a train is nearly there; else zero.
func off_track(at: Vector3) -> Vector3:
	for i in dues.size():
		if dues[i] < Crossing.CLEAR and _on_track(links[i], at): return links[i].out * (1.0 if (at - links[i].p).dot(links[i].out) >= 0 else -1.0)
	return Vector3.ZERO

## The ways from platform to platform: of each, the places it leads by, in order.
func ways() -> Array:
	var out := []
	if not stair_line.is_empty():
		var f: Vector3 = stair_line.f
		for i in range(1, stair_line.stairs.size()):
			var way := []
			for stair: Dictionary in [stair_line.stairs[i - 1], stair_line.stairs[i]]:
				var foot: Vector3 = stair.at + f * (1.9 + float(stair.steps) * Civil.STAIR_GOING) + Vector3.UP * 1.26
				var head: Vector3 = stair.at + Vector3.UP * float(stair.deck)
				if way.is_empty(): way = [foot, head]
				else: way.append(head); way.append(foot)
			out.append(way)
	if links.size() == 2:
		var a: Dictionary = links[0]; var b: Dictionary = links[1]
		var up := Vector3.UP * Crossing.TOP
		var foot := func(t: Dictionary) -> Vector3: return t.p + t.out * (float(t.reach) - 1.0) - t.f * (absf(float(t.s) - float(t.foot)) - .3) + up
		out.append([foot.call(a), a.p + a.out * 2.6 + up, b.p + b.out * 2.6 + up, foot.call(b)])
	return out

# --- where a place is ---------------------------------------------------------------

## What is underfoot at `at`: {kind, sound, nav, place (s and lateral, on a face)} or {}.
func under(at: Vector3) -> Dictionary:
	var t := _floor(at.x, at.z, at.y - STEP, at.y + STEP)
	if t < 0: return {}
	var part: Dictionary = parts[_part[t]]
	var result := {kind = part.kind, sound = part.sound, nav = part.nav, edge = part.get("edge", ""), side = part.get("side", 0.0)}
	if part.nav != null: result.place = _face_place(t, at.x, at.z)
	return result

## The place on the net of a face's own position (platform_navigation.gd), or INF.
func from_face(nav, position: Vector2) -> Vector3:
	var p: Vector3 = nav.point(position, origin)
	var t := _floor(p.x, p.z, p.y - .5, p.y + .5)
	return Vector3(p.x, _height, p.z) if t >= 0 else Vector3.INF

## The nearest place on a platform that the rules of a face allow (what a saved game can say):
## {nav, place} or {}.
func nearest_face(at: Vector3) -> Dictionary:
	var best := {}
	var least := INF
	for nav in navs:
		var s := Bands.closest_s(nav.graph, nav.edge, at + origin)
		var here: Vector3 = nav.graph.position_relative(nav.edge, s, origin)
		var right: Vector3 = nav.graph.tangent(nav.edge, s, 1).cross(Vector3.UP) * nav.side
		var lateral := clampf((at - here).dot(right), Civil.EDGE + .25, Civil.EDGE + nav.width - .25 + nav.behind(s))
		s = clampf(s, nav.start + .3, nav.end - .3)
		var rough: Vector3 = nav.point(Vector2(s, lateral), origin)
		if Vector2(rough.x - at.x, rough.z - at.z).length() - 2.0 > least: continue
		for ring in 40:
			var found := false
			for k in maxi(1, ring * 4):
				var p := Vector2(s, lateral) + Vector2.from_angle(TAU * k / maxi(1, ring * 4)) * ring * .4
				if not nav.allowed(p): continue
				found = true
				var d: float = Vector2(nav.point(p, origin).x - at.x, nav.point(p, origin).z - at.z).length()
				if d < least: least = d; best = {nav = nav, place = p}
			if found: break
	return best

## Metres in plan to the nearest of the station's tracks.
func track_gap(at: Vector3) -> float:
	var least := INF
	for road: Dictionary in station.get("operating_roads", []):
		var edge: String = "%s_P%d" % [code, int(road.get("road", 0))]
		if not _graph.edges.has(edge): continue
		var p: Vector3 = _graph.position_relative(edge, Bands.closest_s(_graph, edge, at + origin), origin)
		least = minf(least, Vector2(p.x - at.x, p.z - at.z).length())
	return least
