extends RefCounted
## The floor behind the outer platforms' back edge (game/platform_back.gd, docs/platform-width.md): the baked table
## still fits the railway, gates stay open, and nobody can leave it but by a gate.
const Back := preload("res://game/platform_back.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Front := preload("res://game/station_walk_front.gd")
static var _world

func _w() -> RailWorld:
	if _world == null:
		var K := preload("res://sim/layouts/kerala_coast.gd")
		K.todays_railway(false)
		_world = K.build(true)
		K.todays_railway(true)
	# (What is an island on the railway into Chennai is asked of its switch too: it stays as the variable says. Each time, not only
	# when the railway is built: the runner puts the switch out before every test.)
	preload("res://sim/layouts/kerala_coast.gd").chennai_line = OS.get_environment("TRAIN_GAME_CHENNAI_LINE") != "0"
	return _world

## [station, face, strip] of every face that has one.
func _strips() -> Array:
	var out := []
	for st: Dictionary in _w().stations:
		for face: Dictionary in Bands.faces(st):
			var row := Back.strip(st, face.edge, face.platform_side)
			if not row.is_empty(): out.append([st, face, row])
	return out

func test_every_strip_has_its_platform() -> Variant:
	if not Back.on(): return true
	var held := 0
	for table: Dictionary in [Back.Table.STRIPS, Back.Chennai.STRIPS]:
		# (The railway into Chennai is there with its switch alone.)
		if table == Back.Chennai.STRIPS and not _w().stations.any(func(st): return table.has(st.code)): continue
		for code: String in table: held += table[code].size()
	var found := _strips()
	if found.size() != held: return "%d strips in the table, %d platforms for them: run tools/bake_platform_backs.gd" % [held, found.size()]
	for r: Array in found:
		var span: Vector2 = preload("res://sim/berth_clearance.gd").platform_span(_w(), r[1].edge)
		var name := "%s %s" % [r[0].code, r[1].edge]
		# The fence's pieces begin where the strip's values lie (station_platform_boundary.gd).
		if not is_equal_approx(float(r[2].from), ceili(span.x + 4)): return name + ": the platform has moved; run tools/bake_platform_backs.gd"
		if float(r[2].from) + (r[2].deep.size() - 1) * Back.STEP > span.y - 3.9: return name + ": longer than its platform"
		if r[1].get("island", false): return name + ": an island"
		if r[2].deep[0] != 0.0 or r[2].deep[-1] != 0.0: return name + ": does not come back to the platform at its ends"
		for i in range(1, r[2].deep.size()):
			if absf(r[2].deep[i] - r[2].deep[i - 1]) > 1.05 or r[2].deep[i] > 3.5: return name + ": a corner or too deep at %d" % i
	return found.size() > 200

func test_no_strip_comes_near_a_track() -> Variant:
	var cells := {}
	for id: String in _w().graph.edges:
		var pts: PackedVector3Array = _w().graph.edges[id].points
		for i in range(1, pts.size()):
			var a := Vector2(pts[i - 1].x, pts[i - 1].z); var b := Vector2(pts[i].x, pts[i].z)
			for k: Vector2i in {Vector2i((a / 16).floor()): 0, Vector2i((b / 16).floor()): 0, Vector2i(((a + b) / 32).floor()): 0}:
				if not cells.has(k): cells[k] = []
				cells[k].append([a, b])
	for r: Array in _strips():
		for i in r[2].deep.size():
			if r[2].deep[i] <= 0.0: continue
			var p := _at(r[1], float(r[2].from) + i * Back.STEP, 2.02 + float(r[1].platform_width) + float(r[2].deep[i]))
			for x in range(-1, 2):
				for z in range(-1, 2):
					for l: Array in cells.get(Vector2i((p / 16).floor()) + Vector2i(x, z), []):
						if p.distance_to(Geometry2D.get_closest_point_to_segment(p, l[0], l[1])) < 3.2: return "%s %s: a track at %.0f" % [r[0].code, r[1].edge, float(r[2].from) + i * Back.STEP]
	return true

func _at(face: Dictionary, s: float, out: float) -> Vector2:
	var g: TrackGraph = _w().graph
	var p: Vector3 = g.position(face.edge, s) + g.tangent(face.edge, s, 1).cross(Vector3.UP) * float(face.platform_side) * out
	return Vector2(p.x, p.z)

func test_the_gates_are_where_they_were() -> Variant:
	for r: Array in _strips():
		for way: Dictionary in Front.ways(_w(), r[0]):
			if way.edge == r[1].edge and is_equal_approx(float(way.side), float(r[1].platform_side)) and Back.deep(r[2], way.s) + Back.deep(r[2], way.s - 3) + Back.deep(r[2], way.s + 3) > 0.0:
				return "%s: the fence stands off at the way out" % r[0].code
	return true

func test_the_masts_in_it_are_on_the_walkers_map() -> Variant:
	var w := _w(); var K := preload("res://sim/layouts/kerala_coast.gd")
	K.todays_railway(false)   # (the line's supports are laid out for the map that is switched on)
	var wires = preload("res://game/geographic_ohe_layout.gd").new(w)
	K.todays_railway(true)
	var all := _strips(); var seen := 0
	for i in range(0, all.size(), 4):
		var r: Array = all[i]; var g := w.graph; var rear := 2.02 + float(r[1].platform_width)
		var nav = Nav.new(w, r[1].edge, int(r[1].platform_side))
		for plan: Dictionary in wires.plans(r[1].edge, r[2].from, float(r[2].from) + r[2].deep.size() * Back.STEP, Vector3.ZERO):
			for post: Vector3 in plan.posts:
				var s := Bands.closest_s(g, r[1].edge, post)
				var out: float = (post - g.position(r[1].edge, s)).dot(g.tangent(r[1].edge, s, 1).cross(Vector3.UP)) * float(r[1].platform_side)
				var deep := Back.deep(r[2], s)
				if deep <= 0.0 or out < 2.02 or out > rear + deep + .4: continue
				seen += 1
				if out > rear + deep - .4: return "%s %s: a mast in the fence at %.0f" % [r[0].code, r[1].edge, s]
				if nav.allowed(Vector2(s, out)): return "%s %s: one walks through a mast at %.0f, %.2f m behind the edge" % [r[0].code, r[1].edge, s, out - rear]
	return seen > 50

func test_nobody_leaves_it_and_every_part_can_be_reached() -> Variant:
	var w := _w()
	for r: Array in _strips():
		var nav = Nav.new(w, r[1].edge, int(r[1].platform_side)); var name := "%s %s" % [r[0].code, r[1].edge]
		var rear := 2.02 + float(nav.width)
		for i in r[2].deep.size() - 1:
			for t: float in [0.0, .5]:
				var s: float = float(r[2].from) + (i + t) * Back.STEP; var deep := Back.deep(r[2], s)
				if nav.allowed(Vector2(s, rear + deep - .1)): return name + ": one stands in the fence at %.0f" % s
		var walk := _walk(nav)
		if walk.y - walk.x > 3.0: return name + ": one gets %.0f m along it and %.0f m without the strip" % [walk.x, walk.y]
		if walk.z > .12: return name + ": %.0f %% of the strip's free floor cannot be reached" % (walk.z * 100)
	return true

## (Metres one gets along the platform from its start; the same without the strip and with nothing of the kit; the part of
## the free floor behind the old edge that is not reached.)
static func _walk(nav) -> Vector3:
	var step := .25; var deepest: float = nav.strip.deep.max()
	var nx := int((nav.end - nav.start - .5) / step); var ny := int((nav.width + deepest - .4) / step) + 1; var old := int((nav.width - .4) / step) + 1
	var open := PackedByteArray(); open.resize(nx * ny); open.fill(1)
	for x in nx:
		var most: float = nav.width - .2 + nav.behind(nav.start + .25 + x * step)
		for y in range(old, ny):
			if .2 + y * step > most: open[x * ny + y] = 0
	for o: Rect2 in nav.obstacles:
		for x in range(maxi(0, ceili((o.position.x - nav.start - .25) / step)), mini(nx - 1, floori((o.end.x - nav.start - .25) / step)) + 1):
			for y in range(maxi(0, ceili((o.position.y - 2.22) / step)), mini(ny - 1, floori((o.end.y - 2.22) / step)) + 1): open[x * ny + y] = 0
	var free := 0
	for x in nx:
		for y in range(old, ny): free += open[x * ny + y]
	var narrow := open.duplicate()
	for x in nx:
		for y in range(old, ny): narrow[x * ny + y] = 0
	var before := _fill(narrow, nx, ny).x
	var got := _fill(open, nx, ny)
	var left := 0
	for x in nx:
		for y in range(old, ny): left += open[x * ny + y]
	return Vector3(got.x * step, before * step, float(left) / maxi(1, free))

static func _fill(open: PackedByteArray, nx: int, ny: int) -> Vector2:
	var stack := PackedInt32Array(); var best := 0
	for y in ny:
		if open[y] == 1: stack.append(y); open[y] = 0
	while not stack.is_empty():
		var at := stack[-1]; stack.remove_at(stack.size() - 1)
		var x := at / ny; var y := at % ny
		best = maxi(best, x)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var qx := x + d.x; var qy := y + d.y
			if qx < 0 or qy < 0 or qx >= nx or qy >= ny or open[qx * ny + qy] == 0: continue
			open[qx * ny + qy] = 0; stack.append(qx * ny + qy)
	return Vector2(best, 0)
