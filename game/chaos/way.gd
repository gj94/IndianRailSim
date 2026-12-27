extends RefCounted
## The track about one place, for what nature leaves on it (docs/chaos-nature.md): the line followed metre by
## metre both ways from an event, the roads beside it, and the ground. Asks the railway and changes nothing.
const RAIL_TOP := .5            # the rail's top over the track's points (game/track_view.gd)
const NEIGHBOUR := 16.0         # other roads are looked for this far to each side

## The line through (edge, s) from `from` to `to` metres (from < 0 < to), a row every `step`: [{p, f, r, a, edge, s}].
## p on the track's points (rail top .5 over it), f along the edge's own direction there, r to its right
## (the contract's side 1), a the metres from the place. Straight on at points; ends where the track does.
static func rows(g: TrackGraph, edge: String, s: float, from: float, to: float, step: float) -> Array:
	var back := []
	_walk(g, edge, s, -1, -from, step, back)
	back.reverse()
	var out := back
	out.append(_row(g, edge, s, 1, 0.0))
	_walk(g, edge, s, 1, to, step, out)
	return out

static func _row(g: TrackGraph, edge: String, s: float, face: int, a: float) -> Dictionary:
	var f := g.tangent(edge, s, face)
	f.y = 0.0; f = f.normalized()
	return {p = g.position(edge, s), f = f, r = f.cross(Vector3.UP), a = a, edge = edge, s = s}

static func _walk(g: TrackGraph, edge: String, s: float, dir: int, metres: float, step: float, out: Array) -> void:
	var way := dir                    # how the walk runs along the edge it is on
	var gone := 0.0
	var next := step
	for k in 40:
		var room := absf(g.exit_s(edge, way) - s)
		while next <= gone + room and next <= metres + .001:
			out.append(_row(g, edge, s + way * (next - gone), way * dir, next * dir))
			next += step
		if next > metres + .001: return
		gone += room
		var on := _on(g, edge, way)
		if on.is_empty(): return
		edge = on.edge; way = on.dir; s = g.entry_s(edge, way)

## The edge that goes on most nearly straight, whichever way trains may run and however the points lie.
static func _on(g: TrackGraph, edge: String, way: int) -> Dictionary:
	var node: String = g.edges[edge].b if way > 0 else g.edges[edge].a
	var f := g.tangent(edge, g.exit_s(edge, way), way)
	var best := {}; var most := .9
	for id: String in g.nodes[node].edges:
		if id == edge: continue
		var dir := 1 if g.edges[id].a == node else -1
		var straight := f.dot(g.tangent(id, g.entry_s(id, dir), dir))
		if straight > most: most = straight; best = {edge = id, dir = dir}
	return best

## The other roads beside these rows, as they run across them: for each row the offsets (metres, right +) of all roads,
## its own 0 among them, in order; the same number in every row (one that ends is carried on beside).
static func beside(g: TrackGraph, line: Array) -> Array:
	var own := {}
	for row: Dictionary in line: own[row.edge] = true
	var lines := []                    # each other road's points near, flat
	var box := AABB(line[0].p, Vector3.ZERO)
	for row: Dictionary in line: box = box.expand(row.p)
	box = box.grow(NEIGHBOUR + 2.0)
	for id: String in _near(g, line):
		if own.has(id): continue
		var pts: PackedVector3Array = g.edges[id].points
		for i in range(1, pts.size()):
			if AABB(pts[i - 1], Vector3.ZERO).expand(pts[i]).grow(.1).intersects(box): lines.append([Vector2(pts[i - 1].x, pts[i - 1].z), Vector2(pts[i].x, pts[i].z), pts[i - 1].y, id])
	var found := []; var most := 0
	for row: Dictionary in line:
		var here := [0.0]
		var a := Vector2(row.p.x, row.p.z) - Vector2(row.r.x, row.r.z) * NEIGHBOUR
		var b := Vector2(row.p.x, row.p.z) + Vector2(row.r.x, row.r.z) * NEIGHBOUR
		for piece: Array in lines:
			var hit = Geometry2D.segment_intersects_segment(a, b, piece[0], piece[1])
			if hit == null or absf(piece[2] - row.p.y) > 1.5: continue
			var o: float = ((hit as Vector2) - a).length() - NEIGHBOUR
			if not here.any(func(x): return absf(x - o) < 1.5): here.append(o)
		here.sort()
		most = maxi(most, here.size()); found.append(here)
	# The same count throughout: a road missing in a row goes on where the nearest full row has it.
	var full := []
	for here: Array in found:
		if here.size() == most: full = here; break
	for k in found.size():
		if found[k].size() == most: full = found[k]
		else: found[k] = full.duplicate()
	return found

static func _near(g: TrackGraph, line: Array) -> Array:
	var bins: Dictionary = preload("res://game/track_view.gd")._neighbour_bins(g)
	var ids := {}
	for row: Dictionary in line:
		var e: Dictionary = g.edges[row.edge]
		if not e.has("chainage_start") or e.length <= 0.0: continue
		var c := floori(lerpf(e.chainage_start, e.chainage_end, row.s / e.length) / 100.0)
		for k in [c - 1, c, c + 1]:
			if ids.has(k): continue
			ids[k] = bins.get(k, [])
	var out := {}
	for k in ids:
		for id in ids[k]: out[id] = true
	return out.keys()

## Metres along these rows of a place on the railway, or INF when it is not on them. (`line` from rows().)
static func along(g: TrackGraph, line: Array, edge: String, s: float) -> float:
	var best := INF
	for i in range(1, line.size()):
		var a: Dictionary = line[i - 1]; var b: Dictionary = line[i]
		if a.edge == edge and b.edge == edge:
			if (s - a.s) * (s - b.s) <= 0.0: return lerpf(a.a, b.a, inverse_lerp(a.s, b.s, s)) if a.s != b.s else a.a
		elif a.edge == edge and absf(s - a.s) <= b.a - a.a: best = a.a + absf(s - a.s)
		elif b.edge == edge and absf(s - b.s) <= b.a - a.a: best = b.a - absf(s - b.s)
	return best

## The row at `a` metres, between two of them.
static func at(line: Array, a: float) -> Dictionary:
	var step: float = line[1].a - line[0].a
	var i := clampi(floori((a - line[0].a) / step), 0, line.size() - 2)
	var t: float = clampf((a - line[i].a) / step, 0.0, 1.0)
	var f: Vector3 = (line[i].f as Vector3).lerp(line[i + 1].f, t).normalized()
	return {p = (line[i].p as Vector3).lerp(line[i + 1].p, t), f = f, r = f.cross(Vector3.UP), a = a, edge = line[i].edge, s = line[i].s}

## The red banner flag stretched over the track before what lies on it, one at each end: seen by a driver long before
## a rock or a green crown is. (The cloth is track work's own; its script draws it once behind the loading screen.)
static func banners(part: Node3D, kit, row: Dictionary) -> Node3D:
	var both := Node3D.new(); both.name = "Banners"; part.add_child(both); both.visible = false
	for end in [-1.0, 1.0]:
		var at := banner_at(kit, row, end)
		if at.is_empty(): continue
		kit.thing(both, load("res://game/chaos/works.gd")._banner_mesh(), kit.on_track(at.edge, at.s, 0.0, part.get_meta("anchor")), 1500.0)
	return both

## Where the banner of this end stands: 22 m from the place, or a little nearer or further where another track comes close;
## {} where it does everywhere. (2.25 m out on both sides nothing else within 2.2 m: its posts are 1.25 m out.)
static func banner_at(kit, row: Dictionary, end: float) -> Dictionary:
	for metres in [22.0, 17.0, 27.0, 13.0, 33.0, 40.0]:
		var at: Dictionary = kit.along(row.edge, row.s, end * (float(row.metres) * .5 + metres))
		var p: Vector3 = kit.track(at.edge, at.s, Vector3.ZERO); var right: Vector3 = kit.forward(at.edge, at.s).cross(Vector3.UP) * 2.25
		if kit.clearance.clear_point(p + right, 2.2) and kit.clearance.clear_point(p - right, 2.2): return at
	return {}

static func banners_stand(row: Dictionary) -> bool:
	return str(row.stage) == "shut" and not bool(row.on) and float(row.near) > 60.0

## By night: a flood lamp on its mast and the generator beside it, `u` metres along from the middle, looking at the work; a
## red lamp on each banner. Made with the rest and hidden by day. {all, red}
static func lights(part: Node3D, kit, row: Dictionary, u: float, taken: Array) -> Dictionary:
	var Works = load("res://game/chaos/works.gd"); var anchor: Vector3 = part.get_meta("anchor")
	var all := Node3D.new(); all.name = "Lamps"; all.visible = false; part.add_child(all)
	var red := Node3D.new(); all.add_child(red)
	var side: int = int(row.side) if int(row.side) != 0 else 1
	for end in [-1.0, 1.0]:
		var at := banner_at(kit, row, end)
		if at.is_empty(): continue
		for x in [-1.25, 1.25]: kit.glow(red, kit.on_track(at.edge, at.s, x, anchor).origin + Vector3.UP * 1.36, Color(1.0, .07, .03), 9.0)
	var spots := []
	for more in [0.0, 2.6]:
		var at: Dictionary = kit.along(row.edge, row.s, u + signf(u) * more)
		var place: Dictionary = kit.clear_place(at.edge, at.s, side * int(at.way), 4.6, 16.0, kit.CLEAR_PEOPLE, taken)
		if place.is_empty(): return {all = all, red = red}
		taken.append([kit.track(place.edge, place.s, Vector3.ZERO) + kit.forward(place.edge, place.s).cross(Vector3.UP) * place.side * place.metres, .9])
		spots.append(kit.beside(place.edge, place.s, place.side, place.metres, anchor))
	kit.thing(all, Works._mast_mesh(), spots[0], 900.0)
	var head: Vector3 = spots[0].origin + Vector3.UP * 3.45
	var aim: Vector3 = kit.on_track(row.edge, row.s, side * 1.5, anchor).origin + Vector3.UP * .5
	var light := SpotLight3D.new(); light.position = head; light.basis = Basis.looking_at(aim - head, Vector3.UP)
	light.light_color = Color(.88, .94, 1.0); light.light_energy = 26.0; light.light_volumetric_fog_energy = .12; light.spot_range = 38.0; light.spot_angle = 48.0
	light.spot_attenuation = .9; light.shadow_enabled = false; light.light_specular = .3
	light.distance_fade_enabled = true; light.distance_fade_begin = 420.0; light.distance_fade_length = 120.0
	all.add_child(light)
	for x in [-.24, .24]:
		var lens: MeshInstance3D = kit.thing(all, Works._lens_mesh(), Transform3D(light.basis, head + light.basis * Vector3(x, 0, -.09)), 900.0, kit.lit(Works.LAMP_COLOUR, 22.0))
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.glow(all, head, Works.GLOW_COLOUR, 16.0)
	kit.thing(all, Works._generator_mesh(), spots[1], 900.0)
	return {all = all, red = red}

## The first train to pass comes when the work is over: it waited for that at the station before. So the gang stays where it
## stands clear until that train has gone by, a quarter of an hour at most, and one of them shows it green.
const STAYS := 900.0
const BEHIND := 45.0            # seconds after the train: it is out of sight of them
static func too_late(row: Dictionary) -> bool: return str(row.stage) == "after" and float(row.clock) - float(row.since) > STAYS

## `passed`: the clock when a train was last on the place since it was free, -1: none yet. Once they have gone they are gone.
static func have_gone(row: Dictionary, passed: float) -> bool:
	if str(row.stage) != "after" or bool(row.on): return false
	return (passed >= 0.0 and float(row.clock) - passed > BEHIND) or (too_late(row) and float(row.near) > 700.0)

## He who shows green, some metres before the place on the side of the men, turned to the train that comes; hidden until then.
static func flagman(part: Node3D, kit, row: Dictionary, taken: Array):
	var dir: int = int(row.dir) if int(row.dir) != 0 else 1
	var side: int = int(row.side) if int(row.side) != 0 else 1
	var at: Dictionary = kit.along(row.edge, row.s, -dir * (float(row.metres) * .5 + 8.0))
	var place: Dictionary = kit.clear_place(at.edge, at.s, side * int(at.way), 3.05, 18.0, kit.CLEAR_PEOPLE, taken)
	if place.is_empty(): return null
	var home: Transform3D = kit.beside(place.edge, place.s, place.side, place.metres, part.get_meta("anchor"))
	var to: Vector3 = -kit.forward(at.edge, at.s) * dir * int(at.way)
	home.basis = Basis.looking_at((to - home.basis.z * .3).normalized(), Vector3.UP)
	taken.append([kit.track(place.edge, place.s, Vector3.ZERO) + kit.forward(place.edge, place.s).cross(Vector3.UP) * place.side * place.metres, .8])
	var man = kit.man(part, {pose = "flagman", at = home, seed = fposmod(int(row.seed) * .173 + .37, 1.0), person = kit.PERSONS[0]})
	man.show_flag("green", true); man.set_visible(false)
	return man

static func show_lights(lamps: Dictionary, kit, row: Dictionary, there: bool) -> void:
	if lamps.is_empty(): return
	lamps.all.visible = kit.dark() and there
	lamps.red.visible = banners_stand(row)

## For warm(): everybody who may turn up, with what he holds. (What a person wears and carries is a mesh of its own, made
## when it is first asked for: that is not to be in play.)
static func men(kit, poses: Array, who: Array = []) -> Array:
	var out := []
	for pose: String in poses:
		for name: String in (kit.PERSONS if who.is_empty() else who):
			var holder := Node3D.new(); out.append(holder); kit.man(holder, {pose = pose, person = name, at = Transform3D.IDENTITY})
	var lookout := Node3D.new(); out.append(lookout); kit.man(lookout, {pose = "flagman", person = kit.PERSONS[0], at = Transform3D.IDENTITY})
	return out
