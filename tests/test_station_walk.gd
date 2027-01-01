extends RefCounted
## The station's walkable surface (game/station_walk.gd): what it is made of, and what a walker
## can and cannot do on it. The whole map is walked by tools/check_station_walk.gd.
const Walk := preload("res://game/station_walk.gd")
const Recorder := preload("res://game/station_walk_recorder.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Links := preload("res://game/station_walk_links.gd")
static var _world
static var _geo
static var _nets := {}

static func world():
	if _world == null: _world = preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	return _world

static func net(code: String):
	if not _nets.has(code):
		var w = world()
		if _geo == null:
			_geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
			_geo.install_railway(w)
			_geo.station_sites = preload("res://game/station_building_places.gd").build(w, _geo)
		preload("res://game/station_calls.gd").know(w)
		_nets[code] = Walk.build(w, w.stations.filter(func(s): return s.code == code)[0], _geo)
	return _nets[code]

## Walks from `at` straight to `to` in steps of a frame; where it ends.
static func go(n, at: Vector3, to: Vector3) -> Vector3:
	for i in 4000:
		var left := Vector2(to.x - at.x, to.z - at.z)
		if left.length() < .05: break
		var next: Vector3 = n.move(at, left.limit_length(.047))
		if next == at: break
		at = next
	return at

func test_up_the_stair_over_the_line_and_down_the_other():
	for code in ["TCR", "ERS", "ALLP"]:
		var n = net(code)
		if n.ways().is_empty(): return code + " has no footbridge"
		for way: Array in n.ways():
			var at: Vector3 = n.stand(way[0].x, way[0].z, way[0].y)
			if not at.is_finite(): return "%s: nobody can stand at the stair's foot %s" % [code, way[0]]
			var highest := 0.0
			for k in range(1, way.size()):
				at = go(n, at, way[k])
				highest = maxf(highest, at.y - way[0].y)
				if Vector2(at.x - way[k].x, at.z - way[k].z).length() > .1 or absf(at.y - way[k].y) > .15: return "%s: stopped at %s on the way to %s" % [code, at, way[k]]
			if highest < 6.8: return "%s: the bridge is only %.1f m up" % [code, highest]
	return true

func test_an_island_is_walked_from_coping_to_coping():
	var n = net("TCR")
	for nav in n.navs:
		var face: Dictionary = preload("res://game/station_platform_bands.gd").face(n.station, nav.edge, nav.side)
		if not face.island: continue
		var s: float = nav.start + 20.0
		var at: Vector3 = n.from_face(nav, Vector2(s, 2.4))
		var other = n.navs.filter(func(o): return o.edge == face.partner)[0]
		var right: Vector3 = nav.graph.tangent(nav.edge, s, 1).cross(Vector3.UP) * nav.side
		var end := go(n, at, at + right * (nav.width + other.width))
		var under: Dictionary = n.under(end)
		if under.get("nav") != other: return "%s: came only to %s" % [nav.edge, under.get("place", "")]
		if under.place.y > 2.45: return "%s: stopped %.2f m from the other edge" % [nav.edge, under.place.y - 2.02]
		return true
	return "no island at Thrissur"

func test_nobody_steps_off_an_edge():
	var n = net("TCR")
	# From many places, a long way in every direction: always on something, never at the rails.
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for nav in n.navs:
		for k in 12:
			var at: Vector3 = n.from_face(nav, Vector2(lerpf(nav.start + 1, nav.end - 1, rng.randf()), 2.6))
			if not n.stand(at.x, at.z, at.y).is_finite(): continue
			var end := go(n, at, at + Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40)))
			if n.under(end).is_empty(): return "%s: in the air at %s" % [nav.edge, end]
			if n.track_gap(end) > 90.0: return "no track near?"
			if n.track_gap(end) < 1.9: return "%s: %.2f m from a track at %s" % [nav.edge, n.track_gap(end), end]
	return true

func test_the_deck_and_the_stairs_have_sides():
	var n = net("ERS")
	var f: Vector3 = n.stair_line.f; var r: Vector3 = n.stair_line.r
	var stair: Dictionary = n.stair_line.stairs[0]
	var head: Vector3 = stair.at + Vector3.UP * float(stair.deck)
	# Off the deck on the far side, past its end, and off the stair's flanks.
	var back := go(n, head, head - f * 5)
	if (back - head).dot(-f) > 1.35: return "through the deck's side: %.2f m" % (back - head).dot(-f)
	var out := go(n, head, head - r * 5)
	if (out - head).dot(-r) > 1.05: return "past the deck's end: %.2f m" % (out - head).dot(-r)
	var half := go(n, head, head + f * 7)
	if half.y > head.y - 2.5: return "not on the stair: %s" % half
	for side in [-1.0, 1.0]:
		var end := go(n, half, half + r * side * 4)
		if absf((end - half).dot(r)) > float(stair.half): return "off the stair's side"
	return true

func test_one_walks_round_the_stair_not_through_it():
	var n = net("ERS")
	var f: Vector3 = n.stair_line.f; var r: Vector3 = n.stair_line.r
	for stair: Dictionary in n.stair_line.stairs:
		var beside: Vector3 = stair.at + f * 12.0 + Vector3.UP * 1.26 - r * (float(stair.half) + .6)
		var at: Vector3 = n.stand(beside.x, beside.z, beside.y)
		if not at.is_finite(): continue
		var end := go(n, at, at + r * 4)
		if (end - at).dot(r) > .55: return "into the side of the stair: %.2f m" % (end - at).dot(r)
	return true

func test_a_foot_never_moves_up_or_down_more_than_a_step():
	var n = net("ERS")
	for way: Array in n.ways():
		var at: Vector3 = n.stand(way[0].x, way[0].z, way[0].y)
		for k in range(1, way.size()):
			for i in 3000:
				var left := Vector2(way[k].x - at.x, way[k].z - at.z)
				if left.length() < .05: break
				var next: Vector3 = n.move(at, left.limit_length(.02))
				if absf(next.y - at.y) > .03: return "a jerk of %.3f m at %s" % [next.y - at.y, at]
				if next == at: break
				at = next
	return true

func test_what_is_drawn_is_what_is_recorded():
	var record := Recorder.new()
	record.box("concrete", Vector3(10, 1, 5), Vector3(4, 2, 1))
	if record.floors.size() != 2 or record.walls.size() != 4: return "a box is a top and four sides"
	if absf(record.floors[0][0].y - 2.0) > .001: return "its top"
	record.quad("x", Vector3(0, 0, 0), Vector3(12, 6, 0), Vector3(12, 6.5, 0), Vector3(0, .5, 0), Vector3.BACK)
	# A stringer: in pieces, each no higher than its own stretch.
	for w: Array in record.walls.slice(4):
		if w[3] - w[2] > 1.4: return "a sloping rail stands as high as its head all along"
	return true

func test_what_a_halt_has_agrees_with_what_is_drawn():
	for station in world().stations:
		if not station.get("through_halt", false) or station.platform_tracks.size() < 2: continue
		if Links.kind(station) == "bridge" and Civil.bridge_plan(world().graph, station).is_empty(): return "%s: no room for its bridge" % station.code
		if Links.kind(station) != "bridge" and not Civil.bridge_plan(world().graph, station).is_empty(): return "%s: a bridge nobody drew" % station.code
	for code in Links.halts():
		if Links.halts()[code][0] not in ["bridge", "crossing"] or Links.halts()[code][1] not in ["map", "guess"]: return code
	return true

## A halt without a footbridge: over the tracks on foot and back, and never under a train.
func test_the_foot_crossing_is_walked_and_minds_the_trains():
	var n = net("AMY")
	if n.links.size() != 2: return "AMY has no foot crossing: %d tracks" % n.links.size()
	var way: Array = n.ways()[-1]
	var at: Vector3 = n.stand(way[0].x, way[0].z, way[0].y)
	if not at.is_finite(): return "nobody can stand by the crossing"
	for k in range(1, way.size()): at = go(n, at, way[k])
	if Vector2(at.x - way[-1].x, at.z - way[-1].z).length() > .2: return "stopped at %s, not %s" % [at, way[-1]]
	# A train coming on the far track: nobody sets out; one in the way steps off.
	var link: Dictionary = n.links[1]
	var p := Vector2(link.p.x + n.origin.x, link.p.z + n.origin.z); var f := Vector2(link.f.x, link.f.z)
	var coming := {head = p - f * 100.0, heading = f, length = 300.0, speed = 20.0, moving = true}
	n.look_out([coming])
	var blocked := true
	at = n.stand(way[0].x, way[0].z, way[0].y)
	for k in range(1, way.size()): at = go(n, at, way[k])
	for l: Dictionary in n.links: blocked = blocked and not n._on_track(l, at)
	var crossed: bool = (at - n.links[0].p).dot(n.links[0].out) < 0
	coming.head = p - f * 30.0
	n.look_out([coming])
	var off: Vector3 = n.off_track(link.p + link.out * .3)
	n.look_out([])
	if not blocked or crossed: return "walked in front of a train: " + str(at)
	if off.dot(link.out) < .9: return "does not step off the track: " + str(off)
	return true

func test_a_train_is_due_when_it_comes_not_when_it_has_gone():
	var X := preload("res://game/station_walk_crossing.gd")
	var t := {head = Vector2(-200, 0), heading = Vector2(1, 0), length = 100.0, speed = 20.0, moving = true}
	if absf(X.due(Vector2.ZERO, [t]) - 10.0) > .1: return "200 m off at 20 m/s: %f" % X.due(Vector2.ZERO, [t])
	t.head = Vector2(50, 0)
	if X.due(Vector2.ZERO, [t]) != 0.0: return "standing across it"
	t.head = Vector2(120, 0)
	if X.due(Vector2.ZERO, [t]) != INF: return "gone"
	t = {head = Vector2(-15, 0), heading = Vector2(1, 0), length = 100.0, speed = 0.0, moving = false}
	if X.due(Vector2.ZERO, [t]) < X.HOLD or X.due(Vector2.ZERO, [t]) > X.WARN: return "a train standing by it warns and holds nobody"
	return true

func test_out_of_the_gate_to_the_station_front_and_back():
	for code in ["TCR", "ALLP", "AMY"]:
		var n = net(code)
		if not n.gate.is_finite(): return code + " has no way to its front"
		var at: Vector3 = n.stand(n.gate.x, n.gate.z, n.gate.y)
		if not at.is_finite(): return code + ": nobody can stand in the gate"
		var start := at
		var inward: Vector3 = n.gate - n.entrance; inward.y = 0
		# Down the way, straight out from the platform.
		var way: Dictionary = preload("res://game/station_walk_front.gd").ways(world(), n.station)[0]
		var end: Vector3 = way.plan.building + way.plan.basis * Vector3(way.x, 0, float(way.front) - .5) - n.origin
		at = go(n, at, end)
		if Vector2(at.x - end.x, at.z - end.z).length() > .3: return "%s: stopped at %s on the way out" % [code, at]
		var inside: Vector3 = way.plan.building + way.plan.basis * Vector3(signf(way.x) * (minf(absf(way.x), float(way.plan.half)) - 1.5), 0, float(way.front) - 1.0) - n.origin
		at = go(n, at, inside)
		if Vector2(at.x - inside.x, at.z - inside.z).length() > .3: return "%s: stopped at %s on the way to the forecourt" % [code, at]
		at = go(n, at, end)
		at = go(n, at, start)
		if Vector2(at.x - start.x, at.z - start.z).length() > .3: return code + ": cannot come back in"
	return true

## Past the sharp corner of a long thin floor, a step's tread, there is nothing to stand on: at Thiruvananthapuram one stood
## in the air 2 m beside the entrance steps. And from the steps one gets down again and back along the front.
func test_no_step_runs_on_past_its_end():
	var n = net("TVC")
	var way: Dictionary = preload("res://game/station_walk_front.gd").ways(world(), n.station)[0]
	var at := func(x: float, z: float) -> Vector3: return way.plan.building + way.plan.basis * Vector3(x, 0, z) - n.origin
	var ground: float = at.call(9.0, float(way.front) - 2.0).y
	var steps := 0
	for k in 800:
		var z: float = float(way.front) - 1.6 + k * .002
		var on: Vector3 = at.call(2.0, z); var past: Vector3 = at.call(8.5, z)
		if n._floor(on.x, on.z, ground + .4, ground + 1.2) >= 0: steps += 1
		if n._floor(past.x, past.z, ground + .25, ground + 1.2) >= 0: return "a floor %.2f m over the paving, 1.5 m beside the steps" % (n._height - ground)
	if steps < 50: return "no steps at the entrance"
	var up := go(n, at.call(2.0, float(way.front) - 3.0), n.entrance)
	var down := go(n, up, at.call(2.0, float(way.front) - 3.0))
	return true if down.distance_to(at.call(2.0, float(way.front) - 3.0)) < .5 else "from the entrance one gets to %s only" % down

func test_an_old_place_where_something_now_stands_moves_beside_it():
	var nav = net("TCR").navs[0]
	for i in nav.obstacles.size():
		var rect: Rect2 = nav.obstacles[i]
		if nav.stairs.has(i) or rect.size.x > 4: continue
		var p: Vector2 = nav.nearest_allowed(rect.get_center())
		if not nav.allowed(p) or p.distance_to(rect.get_center()) > 6.0: return "nowhere beside %s" % rect
		return true
	return "nothing stands on the platform"

## What a board needs to be read: words in the state's language and in English, a glyph for every
## letter, smaller than the board and in front of it, not in it.
static var _whole
static var _whole_geo
static func whole_map():
	if _whole == null:
		var K := preload("res://sim/layouts/kerala_coast.gd")
		K.todays_railway(false)
		_whole = K.build(true)
		_whole_geo = preload("res://game/geographic_data.gd").new(_whole.scenery.route)
		_whole_geo.install_railway(_whole)
		_whole_geo.station_sites = preload("res://game/station_building_places.gd").build(_whole, _whole_geo)
		K.todays_railway()
	preload("res://game/station_calls.gd").know(_whole)
	return _whole

class Boards extends RefCounted:
	var boxes := []
	func box(_kind: String, p: Vector3, size: Vector3, _color := Color.WHITE, basis := Basis.IDENTITY) -> void: boxes.append([p, size, basis])
	func quad(_k, _a, _b, _c, _d, _n, _color := Color.WHITE, _uv := []) -> void: pass
	func beam(_k, _a, _b, _w, _color := Color.WHITE) -> void: pass

static func _unread(boards: Boards, root: Node3D, tamil: bool) -> String:
	var server := TextServerManager.get_primary_interface()
	for label: Label3D in root.find_children("*", "Label3D", true, false):
		var letters := Vector2i.ZERO
		for i in label.text.length():
			var code := label.text.unicode_at(i)
			if code >= (0x0B80 if tamil else 0x0D00) and code <= (0x0BFF if tamil else 0x0D7F): letters.x += 1
			if code >= 65 and code <= 90: letters.y += 1
		if letters.x < 4 or letters.y < 4: return "a board says '%s'" % label.text
		for line in label.text.split("\n"):
			var shaped := TextLine.new(); shaped.add_string(line, label.font, label.font_size)
			for glyph: Dictionary in server.shaped_text_get_glyphs(shaped.get_rid()):
				if glyph.index == 0 or not (glyph.font_rid as RID).is_valid(): return "no glyph for a letter of '%s'" % line
		var size := Vector2.ZERO
		for line in label.text.split("\n"):
			var one := label.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size) * label.pixel_size
			size = Vector2(maxf(size.x, one.x), size.y + one.y)
		var on := false
		for b: Array in boards.boxes:
			var at: Vector3 = (b[2] as Basis).orthonormalized().inverse() * (label.position - b[0])
			var before: float = (label.position - b[0]).dot(label.basis.z) - b[1].z * .5
			if b[1].x < 1.2 or b[1].y < .3 or b[1].z > .1 or absf(at.x) > .1 or absf(at.y) > .1 or absf(at.z) > .1: continue
			if before < .009: return "'%s' is only %.0f mm before its board's face" % [label.text, before * 1000]
			if size.x > b[1].x or size.y > b[1].y: return "'%s' is %s on a board of %s" % [label.text, size, b[1]]
			on = true
		if not on: return "'%s' hangs without a board" % label.text
	return ""

func test_every_board_of_the_ways_can_be_read():
	# (The whole map: the crossings with Tamil boards lie on its lines of 22 December.)
	var w = whole_map()
	var crossings := 0; var gates := 0
	var Crossing := preload("res://game/station_walk_crossing.gd"); var Front := preload("res://game/station_walk_front.gd")
	for station in w.stations:
		var origin := Vector3(floorf(station.origin.x / 256) * 256, 0, floorf(station.origin.z / 256) * 256)
		var tamil: bool = preload("res://game/station_board_names.gd").tamil(station)
		for part in 2:
			var boards := Boards.new(); var root := Node3D.new()
			if part == 0: Crossing.draw(boards, root, _whole_geo, w, station, origin)
			else: Front.draw(boards, root, _whole_geo, w, station, origin)
			var count := root.get_child_count()
			var wrong := _unread(boards, root, tamil)
			root.free()
			if wrong != "": return "%s: %s" % [station.code, wrong]
			if part == 0: crossings += count
			else: gates += count
			if part == 0 and Links.halts().get(station.code, [""])[0] == "crossing" and count < 2: return "%s: %d boards at its crossing" % [station.code, count]
	for code in ["TCR", "MDU"]:   # the boards at the footbridge's stairs
		var station: Dictionary = w.stations.filter(func(s): return s.code == code)[0]
		var boards := Boards.new(); var root := Node3D.new()
		preload("res://game/station_dressing.gd").fob_board(boards, root, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 8.2, 42, 1.06, station)
		var wrong := _unread(boards, root, code == "MDU")
		root.free()
		if wrong != "": return "%s stair: %s" % [code, wrong]
	return true if crossings >= 40 and gates > 300 else "%d boards at crossings, %d at gates" % [crossings, gates]

## The room boards over a building's doors: Malayalam and English, in Tamil Nadu English alone.
func test_no_malayalam_on_a_building_in_tamil_nadu():
	var w = whole_map(); var here := 0; var there := 0
	var Walls = preload("res://game/station_walls.gd"); var Kit = preload("res://game/station_life_kit.gd"); var was: bool = Walls.off
	for station in w.stations:
		if station.platform_tracks.is_empty(): continue
		var tamil: bool = preload("res://game/station_board_names.gd").tamil(station)
		# (The plates of station_walls.gd carry both languages; the state picks one.)
		if (Kit._tamil(station) == 1) != tamil: return "%s: the walls and the name board are not in the same language" % station.code
		Walls.off = true
		var root := Node3D.new()
		preload("res://game/station_dressing.gd").building_wall(Recorder.new(), root, w, station, Vector3.ZERO)
		Walls.off = was
		var wrong := ""
		for label in root.find_children("*", "Label3D", true, false):
			var malayalam := false
			for i in label.text.length(): malayalam = malayalam or (label.text.unicode_at(i) >= 0x0D00 and label.text.unicode_at(i) <= 0x0D7F)
			if malayalam == tamil: wrong = "%s: %s" % [station.code, label.text]
			if tamil: there += 1
			else: here += 1
		root.free()
		if wrong != "": return wrong
	return true if here > 50 and there > 50 else "%d boards in Kerala, %d in Tamil Nadu" % [here, there]

## No overhead mast comes up through a footbridge's floor, wherever along the platforms it stands.
func test_no_mast_stands_in_a_footbridge():
	var w = whole_map(); var bridges := 0; var masts := 0
	var ohe = preload("res://game/geographic_ohe_layout.gd").new(w)
	for station in w.stations:
		if not Civil.has_bridge(station): continue
		var origin := Vector3(station.origin.x, 0, station.origin.z)
		var shape: Dictionary = Civil.bridge_shape(w.graph, station, origin)
		if shape.is_empty(): continue
		bridges += 1
		var span: float = (shape.end - shape.start).dot(shape.r)
		for road: String in station.platform_tracks:
			for plan: Dictionary in ohe.plans(road, 0.0, w.graph.edges[road].length, origin):
				# A gantry's boom, 8.5 to 9.5 m over the track: not through the head of a stair.
				if plan.get("portal", false):
					for stair: Dictionary in shape.stairs:
						var a: Vector3 = plan.posts[0] - stair.at; var b: Vector3 = plan.posts[-1] - stair.at
						var u: float = a.dot(shape.r); var v: float = b.dot(shape.r)
						if signf(u) == signf(v) and minf(absf(u), absf(v)) > float(stair.half): continue
						var along: float = lerpf(a.dot(shape.f), b.dot(shape.f), clampf(-u / (v - u), 0.0, 1.0))
						if along > -1.9 and along < 5.2: return "%s: a gantry %.1f m down the stair of %s" % [station.code, along, stair.edge]
				for post: Vector3 in plan.posts:
					masts += 1
					var q: Vector3 = post - shape.start
					if absf(q.dot(shape.f)) < 1.9 and q.dot(shape.r) > -.2 and q.dot(shape.r) < span + .2: return "%s: a mast in the bridge's deck" % station.code
					for stair: Dictionary in shape.stairs:
						var d: Vector3 = post - stair.at
						if d.dot(shape.f) > -2.0 and d.dot(shape.f) < 15.0 and absf(d.dot(shape.r)) < float(stair.half) + .35: return "%s: a mast in the stair of %s" % [station.code, stair.edge]
	return true if bridges > 150 and masts > 3000 else "only %d bridges, %d masts" % [bridges, masts]

## The footbridge's lamps hang over its floor and stairs, and only shine for who is near.
func test_the_footbridge_is_lit_to_walk_by():
	var w = world(); var n = net("TCR")
	var station: Dictionary = n.station
	var lamps: Array[Vector3] = Civil.bridge_lamps(w.graph, station)
	if lamps.size() < 8: return "%d lamps" % lamps.size()
	for at in lamps:
		var p: Vector3 = at - n.origin
		var floor_under: Vector3 = n.stand(p.x, p.z, p.y - 2.4, false)
		if not floor_under.is_finite() or absf(p.y - floor_under.y - 2.4) > .35: return "a lamp not over the way, at %s: %s" % [p, floor_under]
	if Civil.under_lamps(w.graph, station).size() != Civil.bridge_shape(w.graph, station, Vector3.ZERO).stairs.size(): return "a platform under the bridge has no lamp"
	var root := Node3D.new(); var pool := preload("res://game/station_lighting.gd").new(w, root)
	var lit := func(eye: Vector3) -> int:
		pool.update(eye, Vector3.ZERO, 1.0, Callable(), true)
		return pool.lights.filter(func(l): return l.visible and is_equal_approx(l.spot_range, 7.0)).size()
	var near: int = lit.call(lamps[0]); var far: int = lit.call(lamps[0] + Vector3(0, 0, 120))
	root.free()
	return true if near >= 8 and far == 0 else "%d lit for who is on it, %d from 120 m" % [near, far]

## From the cab: no bridge or stair that is new since R136 hides a signal for 20 m or more within
## its last 300 m, and those that did in R136 hide it no longer than then (5 m for the looks'
## steps of 2 m). The whole map: tools/check_station_walk_sight.gd -- --all.
const HIDDEN_IN_R136 := {"PTB-S2": 24, "SRR-S6": 70, "SRR-N6": 30, "SRR-N8": 68, "WRA-S4": 24, "WRA-S3": 20, "SDN-S3": 40, "PGTN-S2": 20, "CNV-S3": 24}
func test_no_new_bridge_hides_a_signal_near_it():
	var w = whole_map(); var sight = preload("res://game/station_walk_sight.gd").new(w); var count := 0
	for station in w.stations:
		var code := String(station.get("code", ""))
		if not (Links.halts().has(code) or code in ["KDU", "MQU", "VAK", "PTB", "SRR", "WRA", "SDN", "PGTN", "CNV"]) or not Civil.has_bridge(station): continue
		var origin := Vector3(station.origin.x, 0, station.origin.z)
		var plan: Dictionary = Civil.bridge_plan(w.graph, station)
		if plan.is_empty(): continue
		count += 1
		sight.bridge(station, origin)
		var found: Dictionary = sight.hidden(origin, plan.p - origin)
		for sid: String in found:
			var near: float = found[sid].near
			if near >= 20.0 and near > float(HIDDEN_IN_R136.get(sid, -5)) + 5.0: return "%s: %s is hidden for %d m within its last 300 m" % [code, sid, near]
		if code == "KDU" and found.get("KDU-S3", {}).get("run", 0.0) > 40.0: return "KDU-S3 is hidden for %d m" % found["KDU-S3"].run
	return true if count >= 9 else "only %d bridges" % count

## A halt's foot crossing has a lamp at each side, on the way but not in it.
func test_the_foot_crossing_has_lamps():
	var w = world(); var n = net("NYI")
	var lamps: Array = preload("res://game/station_walk_crossing.gd").lamps(w, n.station, n.origin)
	if lamps.size() != 2: return "%d lamps" % lamps.size()
	var root := Node3D.new(); var pool := preload("res://game/station_lighting.gd").new(w, root)
	pool.update(lamps[0][0] + n.origin, Vector3.ZERO, 1.0, Callable(), true)
	var sites: Array = pool.groups.filter(func(g): return g.code == "NYI")[0].sites
	for way: Dictionary in preload("res://game/station_walk_front.gd").ways(w, n.station):
		for at: Vector3 in preload("res://game/station_walk_front.gd").lamps(way):
			if not sites.any(func(site): return site.kind == "way" and site.position.distance_to(at) < .1): return "the way out is dark at %s" % at
	root.free()
	for lamp: Array in lamps:
		if not sites.any(func(site): return site.kind == "post" and site.position.distance_to(lamp[0] + n.origin + Vector3.UP * pool.POST_HEIGHT) < .1): return "no light at %s" % lamp[0]
		for link: Dictionary in n.links:
			if absf((lamp[0] - link.p).dot(link.out)) < 3.5: return "a lamp too near a track"
		var by: Vector3 = lamp[0] - n.links[0].out * signf((lamp[0] - n.links[0].p).dot(n.links[0].out)) * 1.2
		if not n.stand(by.x, by.z, by.y, false).is_finite(): return "no way past the lamp at %s" % by
		if n.stand(lamp[0].x, lamp[0].z, lamp[0].y, false).is_finite(): return "the lamp stands in the way"
	return true

## The rooms of a station building are closed: nobody gets in from its veranda or its porch.
func test_nobody_walks_into_the_closed_rooms():
	for code in ["AMY", "MYY"]:
		var n = net(code)
		var walls := 0
		for way: Dictionary in preload("res://game/station_walk_front.gd").ways(world(), n.station):
			var plan: Dictionary = way.plan
			for a in 48:
				var out: Vector3 = plan.basis * Vector3(cos(TAU * a / 48), 0, sin(TAU * a / 48))
				var middle: Vector3 = plan.building - n.origin; middle.y = float(way.top) + .03
				var inside: Vector3 = n.stand(middle.x, middle.z, middle.y)
				if not inside.is_finite(): continue
				# (From within as from without: a wall is a wall both ways.)
				var at := go(n, inside, inside + out * 40.0)
				walls += 1
				if n.under(at).get("kind", "") != "building": return "%s: out of the closed rooms to %s" % [code, at]
				var local: Vector3 = plan.basis.inverse() * (at - middle)
				if absf(local.x) > plan.footprint.x * .5 or absf(local.z) > plan.footprint.y * .5: return "%s: through a wall to %s" % [code, local]
		if walls == 0: return code + ": no room to try"
	return true

## The surface is worked out on a thread of its own. A label made there and freed again stops the game: the main thread lays its
## words out meanwhile, from its message queue (31 December 2026; R137 has it).
func test_no_labels_are_made_and_freed_on_the_thread():
	for file: String in ["station_walk.gd", "station_walk_recorder.gd"]:
		for line: String in FileAccess.get_file_as_string("res://game/" + file).split("\n"):
			var code: String = line.get_slice("#", 0)
			for word: String in ["Node3D.new", "Label3D.new", ".free("]:
				if word in code: return "%s makes or frees nodes: %s" % [file, line.strip_edges()]
	# And what is drawn without a root is what is drawn with one, but for the lettering.
	var Building = preload("res://game/kerala_station_building.gd"); var Recorder = preload("res://game/station_walk_recorder.gd"); var lettered := 0
	for station in world().stations:
		net(station.code)
		for plan: Dictionary in preload("res://game/station_precinct_plan.gd").plans(world(), station):
			if not Building.replaces(plan.id): continue
			var seen := []; var root := Node3D.new()
			for to in [root, null]:
				var record = Recorder.new()
				Building.draw_building(Building.Drawer.new(record, Transform3D(plan.basis, Vector3.ZERO)), to, station, Building.style(station, plan.id), plan.footprint, 1.0, hash(plan.id))
				seen.append([record.floors, record.walls])
			lettered += root.get_child_count(); root.free()
			if seen[0] != seen[1]: return "%s: the walker's building is another without its lettering" % plan.id
		if lettered > 40: break
	return true if lettered > 40 else "no building had a name on it"
