extends RefCounted
## The foot crossing of a halt without a footbridge (docs/walking.md; which halts:
## station_walk_links.gd): past the foot of both platforms' ramps at one end, a level way of
## precast slabs to and across the two tracks at rail level, the wheels' flangeways left open, a
## board at each side in the state's language and English. The ramps of that end come down to the
## slabs' height (station_platform_civil.gd ramp_line).
const Words := preload("res://game/label_words.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const TOP := .488            # the slabs over the track datum: 12 mm under the rail's top
const WIDE := 2.4            # along the track
const PAST := 3.4            # the way's middle past the further ramp's foot
const DANGER := 1.9          # nearer than this to a track's middle a train reaches one
const RAMP := 10.0           # station_platform_civil.RAMP_LENGTH
## Which end where the map shows people crossing nearer one (the sign of s on platform 1's road).
const MAPPED_END := {"KDTY": -1.0, "KFQ": -1.0, "KPTM": 1.0, "ETMD": -1.0, "MQO": 1.0}
static var _plans := {}
static var _lock := Mutex.new()

## {sides: [{edge, side, s (of the crossing), foot (s of the ramp's foot), dir, width}], end} or {}.
static func plan(world, station: Dictionary) -> Dictionary:
	if station.get("platform_tracks", []).size() < 2 or preload("res://game/station_walk_links.gd").kind(station) != "crossing": return {}
	var key := str(world.graph.get_instance_id()) + "/" + String(station.get("code", ""))
	_lock.lock()
	var known: bool = _plans.has(key)
	var found: Dictionary = _plans[key] if known else {}
	_lock.unlock()
	if known: return found
	found = _plan(world, station)
	_lock.lock(); _plans[key] = found; _lock.unlock()
	return found

static func _plan(world, station: Dictionary) -> Dictionary:
	var graph: TrackGraph = world.graph
	var faces: Array = Bands.faces(station).filter(func(f): return Bands.usable(f) and not f.island)
	if faces.size() != 2 or faces[0].edge == faces[1].edge: return {}
	var best := {}; var least := INF
	for end: float in [1.0, -1.0]:
		var sides := []
		var f: Vector3 = graph.tangent(faces[0].edge, preload("res://game/station_furniture.gd").middle_of(graph.edges[faces[0].edge]), 1) * end
		var line := Vector3.ZERO; var far := -INF
		for face: Dictionary in faces:
			var span: Vector2 = preload("res://game/station_furniture.gd")._span_of(graph.edges[face.edge])
			var dir := 1.0 if graph.tangent(face.edge, (span.x + span.y) * .5, 1).dot(f) > 0 else -1.0
			var foot: float = (span.y if dir > 0 else float(ceili(span.x))) + dir * RAMP
			var p: Vector3 = graph.position(face.edge, clampf(foot, 0, graph.edges[face.edge].length))
			sides.append({edge = face.edge, side = float(face.platform_side), foot = foot, dir = dir, width = float(face.platform_width)})
			if p.dot(f) > far: far = p.dot(f); line = p
		var cost := 0.0
		for side: Dictionary in sides:
			side.s = Bands.closest_s(graph, side.edge, line) + float(side.dir) * PAST
			if side.s < 3.0 or side.s > graph.edges[side.edge].length - 3.0: cost += 1000.0
			# A signal keeps its foot and its view of the line.
			for sig: Dictionary in world.signals.values():
				if sig.edge == side.edge and absf(float(sig.s) - float(side.s)) < 10.0: cost += 100.0
			var other = preload("res://game/track_room.gd").new(graph, [side.edge], 2, graph.position(side.edge, clampf(side.s, 0, graph.edges[side.edge].length)), 60.0)
			if other.nearest(graph.position(side.edge, clampf(side.s, 0, graph.edges[side.edge].length)), side.edge) < 3.9: cost += 100.0
		if MAPPED_END.get(String(station.code), end) != end: cost += 10.0
		if cost < least: least = cost; best = {sides = sides, end = end, cost = cost}
	return best if least < 1000.0 else {}

## Whether the ramp at this end of a face comes down to a foot crossing.
static func at_end(world, station: Dictionary, road: String, dir: float) -> bool:
	for side: Dictionary in plan(world, station).get("sides", []):
		if side.edge == road and is_equal_approx(float(side.dir), dir): return true
	return false

## The crossing in the frame of `origin`: {f (along platform 1's track), r (to platform 2),
## tracks: [{p (its middle, at datum), f, out (to its platform)}], ways: [[Vector3]] the four
## corners of each landing at slab height, strips: [[from, to]] of the floor between them}.
static func shape(world, station: Dictionary, origin: Vector3) -> Dictionary:
	var laid := plan(world, station)
	if laid.is_empty(): return {}
	var graph: TrackGraph = world.graph
	var tracks := []
	for side: Dictionary in laid.sides:
		var p := graph.position_relative(side.edge, side.s, origin)
		var f: Vector3 = graph.tangent(side.edge, side.s, 1) * float(side.dir)
		f = Vector3(f.x, 0, f.z).normalized()
		var out: Vector3 = graph.tangent(side.edge, side.s, 1).cross(Vector3.UP) * float(side.side)
		tracks.append({p = p, f = f, out = Vector3(out.x, 0, out.z).normalized(), edge = side.edge, s = side.s, foot = side.foot, dir = side.dir, side = side.side, reach = 2.17 + minf(float(side.width) - .15, WIDE)})
	return {tracks = tracks}

static func draw(batch, root: Node3D, geo, world, station: Dictionary, origin: Vector3) -> void:
	var it := shape(world, station, origin)
	if it.is_empty(): return
	const UNSHADOWED := "furniture_unshadowed"
	var Dressing := preload("res://game/station_dressing.gd")
	var graph: TrackGraph = world.graph
	var grey := Color(.86, .85, .82)
	var white := Dressing.lin(Color(.90, .89, .84)); var dark := Dressing.lin(Color(.22, .21, .19))
	for track: Dictionary in it.tracks:
		var p: Vector3 = track.p; var f: Vector3 = track.f; var out: Vector3 = track.out
		var basis := Basis(out, Vector3.UP, out.cross(Vector3.UP))
		# Across the track, as the trolley paths are laid (station_dressing.gd platform_end).
		for piece: Vector2 in [Vector2(-1.9, -.905), Vector2(-.77, .77), Vector2(.905, 2.17)]:
			batch.box("concrete", p + out * (piece.x + piece.y) * .5 + Vector3.UP * (TOP - .09), Vector3(piece.y - piece.x, .18, WIDE), grey, basis)
			for k in [-.8, 0.0, .8]: batch.box(UNSHADOWED, p + out * (piece.x + piece.y) * .5 + f * k + Vector3.UP * (TOP + .002), Vector3(piece.y - piece.x - .04, .004, .04), dark, basis)
			for k in [-1.12, 1.12]: batch.box(UNSHADOWED, p + out * (piece.x + piece.y) * .5 + f * k + Vector3.UP * (TOP + .003), Vector3(piece.y - piece.x - .02, .006, .10), white, basis)
		# The way beside it from the ramp's foot, its sides down to the ground.
		var length: float = absf(float(track.s) - float(track.foot)) + WIDE * .5
		var pieces := ceili(length / 2.0)
		for i in pieces:
			var a := _beside(graph, track, float(track.foot) + float(track.dir) * length * i / pieces, origin)
			var b := _beside(graph, track, float(track.foot) + float(track.dir) * length * (i + 1) / pieces, origin)
			batch.quad("concrete", a[0], b[0], b[1], a[1], Vector3.UP, grey)
			for edge: Array in [[a[0], b[0], -out], [a[1], b[1], out]]:
				_skirt(batch, geo, edge[0], edge[1], edge[2], origin)
			if i == pieces - 1: _skirt(batch, geo, b[0], b[1], f, origin)
			batch.box(UNSHADOWED, (b[0] + b[1]) * .5 - f * .02 + Vector3.UP * .002, Vector3(b[0].distance_to(b[1]) - .04, .004, .04), dark, basis)
		# The board at the back of the way, read by who comes down the ramp.
		if root == null: continue
		var post: Vector3 = p + out * (float(track.reach) + .35) + f * .9 + Vector3.UP * TOP
		var b := Basis(f.cross(Vector3.UP), Vector3.UP, -f)   # its face to who comes from the platform
		batch.box("furniture", post + Vector3.UP * 1.0, Vector3(.08, 2.6, .08), Dressing.lin(Color(.86, .86, .84)), b)
		var board: Vector3 = post + Vector3.UP * 2.0 - f * .06
		batch.box("furniture", board, Vector3(1.5, .84, .03), Dressing.lin(Color(.93, .76, .12)), b)
		batch.box("furniture", board + f * .012, Vector3(1.58, .92, .02), Dressing.lin(Color(.10, .10, .10)), b)
		var label := Label3D.new()
		Words.put(label,&"font",Dressing._font())
		Words.put(label,&"text",("ரயில் வருகிறதா என\nஇருபுறமும் பார்க்கவும்" if Dressing._tamil(station) else "ഇരുവശവും നോക്കി\nപാളം മുറിച്ചുകടക്കുക") + "\nLOOK BOTH WAYS\nBEFORE CROSSING")
		Words.put(label,&"font_size",40); Words.put(label,&"pixel_size",.0027); Words.put(label,&"line_spacing",-4)
		Words.put(label,&"modulate",Color(.05, .05, .05)); Words.put(label,&"outline_size",0)
		label.position = board - f * .03; label.basis = b
		label.visibility_range_end = 80; label.visibility_range_end_margin = 10
		Words.put(label,&"shaded",true)
		root.add_child(label)
	# The footing of each side's lamp, down to the ground.
	for lamp: Array in lamps(world, station, origin):
		var foot: Vector3 = lamp[0]
		var ground: float = minf(geo.ground_at(foot.x + origin.x, foot.z + origin.z) - .2, foot.y - .25)
		batch.box("concrete", Vector3(foot.x, (foot.y + ground) * .5, foot.z), Vector3(.46, foot.y - ground, .46), Color(.62, .61, .58), Basis(lamp[1].cross(Vector3.UP), Vector3.UP, -lamp[1]))
	var between := _between(it)
	if between.is_empty(): return
	batch.quad("concrete", between[0], between[1], between[2], between[3], Vector3.UP, grey)
	_skirt(batch, geo, between[0], between[1], (between[0] - between[3]).normalized(), origin)
	_skirt(batch, geo, between[2], between[3], (between[3] - between[0]).normalized(), origin)

## Where a lamp stands at each side: beside the way, a step before the board, so that it lights the
## board's face, the way and the track and hides none of the board from who comes down the ramp:
## [foot, along the track], in the frame of `origin`. A platform's own post (station_lighting.gd).
static func lamps(world, station: Dictionary, origin: Vector3) -> Array:
	var out := []
	for track: Dictionary in shape(world, station, origin).get("tracks", []):
		out.append([track.p + track.out * (float(track.reach) + .9) - track.f * 1.4 + Vector3.UP * TOP, track.f])
	return out

## Near and far edge of the way beside a track at s on its road, at slab height.
static func _beside(graph: TrackGraph, track: Dictionary, s: float, origin: Vector3) -> Array:
	var p := graph.position_relative(track.edge, s, origin) + Vector3.UP * TOP
	var r: Vector3 = graph.tangent(track.edge, s, 1).cross(Vector3.UP) * float(track.side)
	return [p + r * 2.17, p + r * float(track.reach)]

## The slab between the two tracks: corners in order round it, or [] where they lie too close.
static func _between(it: Dictionary) -> Array:
	var a: Dictionary = it.tracks[0]; var b: Dictionary = it.tracks[1]
	var up := Vector3.UP * TOP; var half := WIDE * .5
	var from: Vector3 = a.p - a.out * 1.9 + up; var to: Vector3 = b.p - b.out * 1.9 + up
	if (to - from).dot(-a.out) < .05: return []
	return [from - a.f * half, to - b.f * half, to + b.f * half, from + a.f * half]

static func _skirt(batch, geo, a: Vector3, b: Vector3, out: Vector3, origin: Vector3) -> void:
	var ga: float = minf(geo.ground_at(a.x + origin.x, a.z + origin.z) - .2, a.y - .25); var gb: float = minf(geo.ground_at(b.x + origin.x, b.z + origin.z) - .2, b.y - .25)
	batch.quad("concrete", Vector3(a.x, ga, a.z), Vector3(b.x, gb, b.z), b, a, out, Color(.62, .61, .58))

## The floors for walking: corners of one closed way from ramp to ramp (the flangeways, 13 cm
## wide, are stepped over). Each [a, b, c, d].
static func floors(world, station: Dictionary, origin: Vector3) -> Array:
	var it := shape(world, station, origin)
	var out := []
	if it.is_empty(): return out
	for track: Dictionary in it.tracks:
		var half: Vector3 = track.f * WIDE * .5; var up := Vector3.UP * TOP
		out.append([track.p - track.out * 1.95 - half + up, track.p + track.out * 2.2 - half + up, track.p + track.out * 2.2 + half + up, track.p - track.out * 1.95 + half + up])
		var length: float = absf(float(track.s) - float(track.foot)) + WIDE * .5
		var pieces := ceili(length / 2.0)
		for i in pieces:
			var a := _beside(world.graph, track, float(track.foot) + float(track.dir) * length * i / pieces, origin)
			var b := _beside(world.graph, track, float(track.foot) + float(track.dir) * length * (i + 1) / pieces, origin)
			out.append([a[0], b[0], b[1], a[1]])
	var between := _between(it)
	if not between.is_empty(): out.append(between)
	return out

const WARN := 25.0           # a train due in fewer seconds than this is told of
const HOLD := 12.0           # and in fewer than this nobody steps onto the track
const CLEAR := 3.0           # and in fewer than this who is on it steps off
## Seconds until the first of `trains` (level_crossing_view.gd trains_of()) is at `point` of a
## track: 0 while one stands or runs across it, INF when nothing comes. One standing close by
## counts as on its way, but holds nobody.
static func due(point: Vector2, trains: Array) -> float:
	var soonest := INF
	for t: Dictionary in trains:
		var to: Vector2 = point - (t.head as Vector2)
		var ahead: float = t.heading.dot(to)
		if absf(ahead) > 900.0: continue
		# (On a curve the line leaves the heading: more room the further off it is.)
		if absf(t.heading.x * to.y - t.heading.y * to.x) > 2.5 + ahead * ahead / 900.0: continue
		if ahead <= 0.0 and -ahead < float(t.length) + 4.0: return 0.0
		if ahead <= 0.0: continue
		if ahead < 20.0: soonest = minf(soonest, minf(2.0, ahead / maxf(float(t.speed), .5)) if t.moving else HOLD + 4.0)
		elif t.moving: soonest = minf(soonest, ahead / maxf(float(t.speed), 2.0))
	return soonest
