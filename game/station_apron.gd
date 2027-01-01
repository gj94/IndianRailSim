extends RefCounted
## The platform's floor carried on to the station building's wall (docs/station-life.md). The buildings stand a
## little behind the platform's back edge, from a hand's width to 2 m and at Thiruvananthapuram 4.6 m, and that
## slot was an open trench with weeds in it. On a real platform the floor runs up to the wall. Drawn only: the
## walker's map ends at the platform's own back edge as before.
const Bands := preload("res://game/station_platform_bands.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Dressing := preload("res://game/station_dressing.gd")
const EDGE := 2.02
## A wider gap than this is a yard, not a slot.
const MOST := 5.5
const STEP := 4.0

## The pieces of floor between a face and the building behind it: [{edge, side, from, to (along the road),
## near, far0, far1 (metres out from its track's middle: the platform's edge, the wall at both ends)}].
static func pieces(world, station: Dictionary) -> Array:
	var out := []
	if station.get("platform_tracks", []).is_empty(): return out
	var graph = world.graph
	for plan: Dictionary in preload("res://game/station_building_places.gd").plans(world, station):
		if plan.get("cabin", false): continue
		var best := {}; var least := INF
		for face: Dictionary in Bands.faces(station):
			if not Bands.fenced(face) or not Bands.usable(face): continue
			var middle: Vector3 = plan.building + plan.basis * Vector3(0, 0, plan.footprint.y * .5)
			var gap := _behind(graph, face, middle)
			if gap.y > -.3 and gap.y < MOST and gap.y < least: least = gap.y; best = face
		if best.is_empty(): continue
		var span: Vector2 = preload("res://sim/berth_clearance.gd").platform_span(world, best.edge)
		var half: float = plan.footprint.x * .5 - .05
		var count := maxi(1, ceili(half * 2.0 / STEP))
		var rows := []
		for i in count + 1:
			rows.append(_behind(graph, best, plan.building + plan.basis * Vector3(lerpf(-half, half, float(i) / count), 0, plan.footprint.y * .5)))
		if rows[0].x > rows[-1].x: rows.reverse()
		var edge: float = EDGE + float(best.platform_width)
		for i in count:
			var a: Vector2 = rows[i]; var b: Vector2 = rows[i + 1]
			if a.x < span.x or b.x > span.y or b.x - a.x < .5 or maxf(a.y, b.y) < .02 or maxf(a.y, b.y) > MOST: continue
			out.append({edge = best.edge, side = float(best.platform_side), face = best, from = a.x, to = b.x, near = edge, far0 = edge + maxf(a.y, 0.0) + .03, far1 = edge + maxf(b.y, 0.0) + .03,
				first = i == 0 or a.x - STEP < span.x, last = i == count - 1 or b.x + STEP > span.y})
	return out

## (Where along its road a point lies, how far behind the platform's back edge it is.)
static func _behind(graph, face: Dictionary, p: Vector3) -> Vector2:
	var s := Bands.closest_s(graph, face.edge, p)
	var away: Vector3 = graph.tangent(face.edge, s, 1).cross(Vector3.UP) * float(face.platform_side)
	return Vector2(s, (p - graph.position(face.edge, s)).dot(away) - EDGE - float(face.platform_width))

static func draw(batch, world, station: Dictionary, origin: Vector3) -> void:
	if OS.get_environment("TRAIN_GAME_NO_STATION_KIT") == "1": return
	var graph = world.graph
	for piece: Dictionary in pieces(world, station):
		var style: Dictionary = Dressing.main_floor(station) if Dressing.on() else Civil.floor_style(station)
		var sheds: Array = Civil.shed_runs(graph, station, piece.face)
		var a: Vector3 = graph.position_relative(piece.edge, piece.from, origin); var b: Vector3 = graph.position_relative(piece.edge, piece.to, origin)
		var ra: Vector3 = graph.tangent(piece.edge, piece.from, 1).cross(Vector3.UP) * piece.side; var rb: Vector3 = graph.tangent(piece.edge, piece.to, 1).cross(Vector3.UP) * piece.side
		# (A hair under the platform's own floor, so that where the two meet the platform's edge wins.)
		var up := Vector3.UP * 1.257
		var p0 := a + ra * float(piece.near - .02) + up; var p1 := b + rb * float(piece.near - .02) + up
		var q1 := b + rb * float(piece.far1) + up; var q0 := a + ra * float(piece.far0) + up
		var s0: float = piece.from; var s1: float = piece.to
		Civil.floor_quad(batch, p0, p1, q1, q0, style, [Vector2(piece.near, s0), Vector2(piece.near, s1), Vector2(piece.far1, s1), Vector2(piece.far0, s0)],
			[Civil.shade_at(sheds, s0), Civil.shade_at(sheds, s1), Civil.shade_at(sheds, s1), Civil.shade_at(sheds, s0)], Civil.eaves_code(station, piece.face), Civil.column_phase(sheds))
		var down := Vector3.UP * -1.6; var along := (b - a).normalized()
		if piece.first: batch.quad("concrete", q0 + down, p0 + down, p0, q0, -along)
		if piece.last: batch.quad("concrete", p1 + down, q1 + down, q1, p1, along)
