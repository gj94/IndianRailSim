extends RefCounted
## What chaos mode shows (docs/chaos-view.md): nothing at all without chaos, and nobody and nothing
## in the way of a train. The places are read from the parts' own nodes, on the real map.
const View := preload("res://game/chaos_view.gd")
const PLACES := [["EZP_TUVR_M2", 455.0], ["KYJ_OCR_M1", 0.0], ["EZP_TUVR_M1", 300.0]]
static var _world: RailWorld

static func world() -> RailWorld:
	if _world == null: _world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	return _world

static func _row(what: String, stage: String, edge: String, s: float, side: int, more: Dictionary = {}) -> Dictionary:
	var row := {number = 1, what = what, stage = stage, clock = 36300.0, since = 36000.0, until = 36900.0, edge = edge, s = s, dir = 1, metres = 120.0, side = side, seed = 7, near = INF, on = false, flags = [], boards = []}
	for at in [-150.0, 130.0]: row.flags.append({edge = edge, s = clampf(s + at, 5.0, world().graph.edges[edge].length - 5.0), dir = 1, shows = "red"})
	for board in [["caution", -140.0], ["speed", -90.0], ["end", 100.0]]: row.boards.append({edge = edge, s = clampf(s + board[1], 5.0, world().graph.edges[edge].length - 5.0), dir = 1, board = board[0], kmh = 20})
	row.merge(more, true)
	return row

static func _view(rows: Array) -> Node3D:
	var view: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.setup(world(), world().graph.position(rows[0].edge, rows[0].s) if not rows.is_empty() else Vector3.ZERO)
	if not rows.is_empty(): view.rows_for_test = rows; view.prepare()
	return view

## Steps the view by hand until everything is made, then shows the rows again.
static func _finish(view: Node3D) -> void:
	for i in 400:
		view._wait = 0.0; view._process(.25)
		if view._steps.is_empty() and i > 3: break
	view._wait = 0.0; view._process(.25)

static func _edges() -> Array:
	var out := []
	for p in PLACES:
		if world().graph.edges.has(p[0]): out.append([p[0], p[1] if p[1] > 0.0 else world().graph.edges[p[0]].length * .5])
	return out

func test_without_chaos_nothing_is_made() -> Variant:
	var view := _view([])
	var ok: bool = view.kit == null and view.get_child_count() == 0 and not view.is_processing()
	view.free()
	return true if ok else "the view made something or runs without chaos"

func test_men_stand_clear_and_gear_is_outside_the_gauge() -> Variant:
	var clearance = preload("res://game/scenery_clearance.gd").of(world().graph)
	for place in _edges():
		for side in [1, -1]:
			var row := _row("works", "slow", place[0], place[1], side, {near = 300.0})
			var view := _view([row]); _finish(view)
			var part: Node3D = view.parts[1].node
			var anchor: Vector3 = part.get_meta("anchor")
			var bad := ""
			if part.men.size() < 8: bad = "only %d men at %s side %d" % [part.men.size(), place[0], side]
			var guard: Node3D = view.parts[1].guard
			if guard.lookouts.values().any(func(m): return m == null): bad = "a lookout has no place at %s side %d" % [place[0], side]
			for one in part.men + guard.lookouts.values().map(func(m): return {man = m, who = ["flagman"]}):
				if one.man == null: continue
				var man = one.man
				if one.who[0] != "flagman" and not man.clear: bad = "%s works on with a train 300 m off" % one.who[0]
				var at: Vector3 = man.home * Vector3(man.trip.x, man.trip.y, man.trip.z) + anchor
				if not clearance.clear_point(at, 2.7): bad = "%s stands clear only %s" % [one.who[0], at]
			for node in part.find_children("*", "MeshInstance3D", true, false) + guard.find_children("ChaosBoard*", "MeshInstance3D", true, false):
				if part.men.any(func(o): return node in o.man.nodes): continue
				if node.is_visible_in_tree() == false or (part._banner != null and part._banner.is_ancestor_of(node)): continue
				if str(node.name).begins_with("ChaosBoard"):
					# (Slender and slanting: its foot, and the plate's half width beside it.)
					if not clearance.clear_point(node.get_parent().global_position + view.origin, 2.5): bad = "a board stands in the gauge"
					continue
				var box: AABB = node.global_transform * node.mesh.get_aabb()
				var low: Vector3 = box.position + view.origin
				for corner in 4:
					var p: Vector3 = low + Vector3(box.size.x * (corner & 1), 0, box.size.z * (corner >> 1))
					# (A box about something laid along a curved or slanting track is larger than the thing.)
					if box.size.x > 3.5 or box.size.z > 3.5: continue
					if box.size.y > .35 and not clearance.clear_point(p, 1.95): bad = "%s of %s lies in the gauge at %s, %.2f m from %s %.0f side %d" % [node.name, node.get_parent().name, p, Vector2(p.x - world().graph.position(place[0], place[1]).x, p.z - world().graph.position(place[0], place[1]).z).length(), place[0], place[1], side]
			view.free()
			if bad != "": return bad
	return true

func test_the_gang_goes_back_to_work_and_leaves_afterwards() -> Variant:
	var place: Array = _edges()[0]
	var row := _row("works", "slow", place[0], place[1], 1, {near = 300.0})
	var view := _view([row]); _finish(view)
	var part: Node3D = view.parts[1].node
	row.near = INF; row.clock += 5.0; view._wait = 0.0; view._process(.25)
	var back: bool = part.men.all(func(o): return not o.man.clear)
	row.merge({stage = "after", since = row.clock + 1.0, until = -1.0, clock = row.clock + 200.0}, true); view._wait = 0.0; view._process(.25); view._wait = 0.0; view._process(.25)
	var gone: bool = part.men.is_empty()
	var heaps: int = part.find_children("*", "MeshInstance3D", true, false).filter(func(n): return not n.is_queued_for_deletion()).size()
	view.free()
	if not back: return "the men did not go back to work"
	if not gone: return "the men were still there 200 s after the end"
	return true if heaps >= 2 else "the heaps did not stay"

func test_lookouts_and_boards_come_with_any_kind() -> Variant:
	var place: Array = _edges()[0]
	var row := _row("something new", "shut", place[0], place[1], 1)
	var view := _view([row]); _finish(view)
	var guard: Node3D = view.parts[1].guard
	var men: int = guard.lookouts.values().filter(func(m): return m != null).size()
	var boards: int = guard.boards.values().filter(func(b): return b != null).size()
	var red: bool = guard.lookouts.values().all(func(m): return m != null and m.signs.y == 1.0)
	row.flags = []; row.boards = []; _finish(view)
	var left: int = guard.lookouts.size() + guard.boards.size()
	view.free()
	if men != 2 or boards != 3: return "%d lookouts and %d boards for a kind without a part" % [men, boards]
	if not red: return "the lookouts do not show red"
	return true if left == 0 else "lookouts or boards stay when the row has none"

func test_lookouts_of_a_flood_do_not_stand_in_deep_water() -> Variant:
	var place: Array = _edges()[0]
	var row := _row("flood", "water", place[0], place[1], 1, {water = .02, metres = 260.0, dir = 0})
	var view := _view([row]); _finish(view)
	var anchor: Vector3 = view.parts[1].anchor
	var bad := ""
	for man in view.parts[1].guard.lookouts.values():
		if man == null: bad = "a lookout has no place"; continue
		var at: Vector3 = man.home.origin
		if anchor.y + .52 - (at.y + anchor.y) > .36 and Vector2(at.x, at.z).length() < 130.0: bad = "a lookout stands in %.2f m of water" % (.52 - at.y)
	view.free()
	return true if bad == "" else bad

## A train at 36 m/s comes upon cattle that are said to be on the line: none is within its gauge when it is there.
func test_no_animal_is_in_a_train() -> Variant:
	var clearance = preload("res://game/scenery_clearance.gd").of(world().graph)
	var Figures = preload("res://game/chaos/kit.gd").Figures
	var was: bool = Figures.game_clock; var time: float = world().time
	Figures.game_clock = true
	var bad := ""
	var walked := 0
	for place in _edges():
		for dir in [0, 1]:
			var row := _row("cattle", "on", place[0], place[1], 1, {near = 1500.0, dir = dir, count = 7, leaves_at = -1.0, whistling = [], metres = 40.0, flags = [], boards = []})
			world().time = 1000.0
			var view := _view([row]); _finish(view)
			var part: Node3D = view.parts[1].node
			var anchor: Vector3 = part.get_meta("anchor")
			if part.herd.size() < 5: bad = "only %d animals at %s" % [part.herd.size(), place[0]]
			if not part.herd.any(func(one): return part.place_of(one).distance_to(one.off) > 3.0): bad = "none is on the line at %s" % place[0]
			while row.near > 0.0 and bad == "":
				world().time += .25; row.clock += .25; row.near -= 9.0
				view._wait = 0.0; view._process(.25)
				if row.near > 30.0: continue
				for one in part.herd:
					var at: Vector3 = part.place_of(one) + anchor
					if not clearance.clear_point(at, 2.2): bad = "an animal is %.1f m from its place with the train %.0f m off at %s" % [part.place_of(one).distance_to(one.off), row.near, place[0]]
				if part.man != null and not part.man.clear: bad = "the man is on the line with the train there"
			walked += part.herd.size()
			view.free()
			if bad != "": break
		if bad != "": break
	Figures.game_clock = was; world().time = time
	return true if bad == "" else bad

func test_the_maintainer_comes_climbs_and_leaves() -> Variant:
	var clearance = preload("res://game/scenery_clearance.gd").of(world().graph)
	var bad := ""
	var tried := 0
	var ids: Array = world().signals.keys(); ids.sort()
	for i in range(0, ids.size(), maxi(1, ids.size() / 14)):
		var sig: Dictionary = world().signals[ids[i]]
		if world().route_options(ids[i]).is_empty(): continue
		tried += 1
		var row := _row("signal", "failed", sig.edge, sig.s, -1 if int(sig.dir) > 0 else 1, {signal_id = ids[i], dir = sig.dir, metres = 6.0, flags = [], boards = []})
		var view := _view([row]); _finish(view)
		var part: Node3D = view.parts[1].node
		if part.foot != null: bad = "somebody is there before he comes at %s" % ids[i]
		row.merge({stage = "mending", since = row.clock - 100.0}, true); _finish(view)
		if part.foot == null or part.helper == null: bad = "nobody at %s" % ids[i]
		elif part.top != null and (part.top.clear or not part.top.nodes[0].visible or part.foot.nodes[0].visible): bad = "he is not on the ladder of %s" % ids[i]
		else:
			for one in [part.foot, part.helper]:
				if not clearance.clear_point(one.home.origin + part.get_meta("anchor"), 2.5): bad = "%s stands in the gauge at %s" % ["the helper" if one == part.helper else "the maintainer", ids[i]]
		if part.helper != null:
			if part.helper.signs.y != 1.0: bad = "no red is shown at %s" % ids[i]
			row.leave = true; view._wait = 0.0; view._process(.25)
			if part.helper.signs.y != 2.0 or part._staff.visible or not part._go.visible: bad = "red is shown to a train that has leave to pass %s" % ids[i]
			row.leave = false
		row.merge({stage = "after", since = row.clock, until = -1.0, clock = row.clock + 200.0}, true); _finish(view)
		if part.foot != null and (part.foot.nodes[0].visible or part._things.visible): bad = "he is still there 200 s after at %s" % ids[i]
		if part.helper != null and part.helper.signs.y != 0.0: bad = "red is still shown at %s" % ids[i]
		view.free()
		if bad != "": return bad
	return true if tried > 6 else "only %d signals tried" % tried

func test_the_men_at_stuck_points_keep_off_every_track() -> Variant:
	var clearance = preload("res://game/scenery_clearance.gd").of(world().graph)
	var ids: Array = world().graph.switches.keys(); ids.sort()
	var tried := 0
	for i in range(0, ids.size(), maxi(1, ids.size() / 14)):
		var sw: Dictionary = world().graph.switches[ids[i]]
		var way := 1 if world().graph.edges[sw.normal].a == ids[i] else -1
		var row := _row("points", "stuck", sw.normal, world().graph.entry_s(sw.normal, way) + way * 3.0, 1, {points = ids[i], dir = way, metres = 20.0, wound = 0.0, clamped = false, flags = [], boards = []})
		var view := _view([row]); _finish(view)
		var part: Node3D = view.parts[1].node
		var bad := ""
		if part._started: bad = "somebody is there before he comes at %s" % ids[i]
		row.merge({stage = "by_hand", since = row.clock - 200.0}, true); _finish(view)
		if part.seen.pointsman != "squat" or part.slots.pointsman.squat.clear: bad = "the pointsman is not at the machine of %s" % ids[i]
		row.merge({stage = "winding", since = row.clock}, true); _finish(view)
		if bad == "" and part.seen.pointsman != "crank": bad = "nobody turns the crank at %s" % ids[i]
		row.merge({stage = "by_hand", clamped = true, near = 600.0, clock = row.clock + 30.0}, true); view._wait = 0.0; view._process(.25)
		row.clock += 1.0; row.near = 590.0; view._wait = 0.0; view._process(.25)
		row.clock += 20.0; row.near = 400.0; view._wait = 0.0; view._process(.25)
		if bad == "":
			for who in part.slots:
				for man in part.slots[who].values():
					if not clearance.clear_point(man.home * Vector3(man.trip.x, man.trip.y, man.trip.z) + part.get_meta("anchor"), 2.8): bad = "the %s stands clear in a gauge at %s" % [who, ids[i]]
				if not part.slots[who][part.seen[who]].clear: bad = "the %s is not clear of the train at %s" % [who, ids[i]]
			if part.seen.pointsman != "flagman" or part.slots.pointsman.flagman.signs.y != 2.0: bad = "nobody shows green at %s (%s)" % [ids[i], part.seen.pointsman]
			if part._clamp.filter(func(c): return c.visible).size() != 1: bad = "no clamp at %s" % ids[i]
		row.merge({stage = "after", since = row.clock, until = -1.0, near = INF, clamped = false, clock = row.clock + 200.0}, true); view._wait = 0.0; view._process(.25)
		if bad == "" and part.seen.pointsman != "": bad = "he is still there 200 s after at %s" % ids[i]
		view.free(); tried += 1
		if bad != "": return bad
	return true if tried > 9 else "only %d points tried" % tried

## A row met late (a saved game, a skip) shows who is there at once, as if one had watched it come.
func test_a_row_met_late_shows_the_same() -> Variant:
	var place: Array = _edges()[0]
	var cases := [["works", "after", 60.0], ["works", "after", 400.0], ["cattle", "off", 200.0], ["cattle", "on", 200.0]]
	for case in cases:
		var more := {count = 5, leaves_at = -1.0, whistling = [], since = 36300.0 - case[2], until = -1.0 if case[1] == "after" else 36900.0, flags = [], boards = []}
		var view := _view([_row(case[0], case[1], place[0], place[1], 1, more)]); _finish(view)
		var part: Node3D = view.parts[1].node
		var bad := ""
		if case[0] == "cattle":
			for one in part.herd:
				var off: bool = part.place_of(one).distance_to(one.off) < .1
				if off != (case[1] == "off"): bad = "an animal met late is in the wrong place (%s)" % case[1]
		elif case[2] > 300.0 and not part.men.is_empty(): bad = "the gang met long after the end is there"
		view.free()
		if bad != "": return bad
	return true

## Seven places on the straight and seven in curves, each with another track close by.
static func _doubles() -> Array:
	var straight := []; var curved := []
	var clearance = preload("res://game/scenery_clearance.gd").of(world().graph)
	var g = world().graph; var names: Array = g.edges.keys(); names.sort()
	for edge: String in names:
		var length: float = g.edges[edge].length
		if length < 700.0: continue
		var s := length * .5
		var right: Vector3 = g.tangent(edge, s, 1).cross(Vector3.UP).normalized()
		if clearance.clear_point(g.position(edge, s) + right * 4.7, 1.2) and clearance.clear_point(g.position(edge, s) - right * 4.7, 1.2): continue
		var turned: float = g.tangent(edge, s - 60.0, 1).angle_to(g.tangent(edge, s + 60.0, 1))
		if turned < .004: straight.append([edge, s])
		elif turned > .06: curved.append([edge, s])
	var out := []
	for kind in [straight, curved]:
		for i in mini(7, kind.size()): out.append(kind[i * kind.size() / 7] if kind.size() > 7 else kind[i])
	return out

## Metres from a place to the nearest track; `own`: points of a track that is shut and does not count.
static func _to_track(p: Vector3, own: PackedVector2Array) -> float:
	var clearance = preload("res://game/scenery_clearance.gd").of(world().graph)
	var at := Vector2(p.x, p.z); var least := 6.0
	for index in clearance.candidates(Rect2(at - Vector2.ONE * 6.0, Vector2.ONE * 12.0)):
		var ends: Array = clearance.segment(index)
		var q := Geometry2D.get_closest_point_to_segment(at, ends[0], ends[1])
		if at.distance_to(q) >= least: continue
		var shut := false
		for i in range(1, own.size()):
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, own[i - 1], own[i])) < .5: shut = true; break
		if not shut: least = at.distance_to(q)
	return least

## Nothing of an event stands within 2.2 m of the middle of a track that is open: neither its own when trains
## pass slowly, nor the other one while it is shut.
func test_nothing_stands_in_the_way_of_an_open_track() -> Variant:
	var places := _doubles()
	if places.size() < 14: return "only %d places" % places.size()
	var least := {}
	for place in places:
		for stage in ["shut", "slow"]:
			for side in [1, -1]:
				var view := _view([_row("works", stage, place[0], place[1], side, {near = INF if stage == "shut" else 300.0, dir = side})]); _finish(view)
				var own := PackedVector2Array()
				if stage == "shut":
					for u in range(-200, 201, 10):
						var a: Dictionary = view.kit.along(place[0], place[1], u); var q: Vector3 = world().graph.position(a.edge, a.s)
						own.append(Vector2(q.x, q.z))
				_measure_all(view, own, "%s %.0f %s side %d" % [place[0], place[1], stage, side], least)
				view.free()
	var signals: Array = world().signals.keys().filter(func(id): return str(world().signals[id].get("kind", "main")) != "shunt")
	signals.sort()
	for i in 14:
		var sig: Dictionary = world().signals[signals[i * signals.size() / 14]]
		var row := _row("signal", "mending", sig.edge, sig.s, -1 if int(sig.dir) > 0 else 1, {signal_id = signals[i * signals.size() / 14], dir = sig.dir, metres = 6.0, flags = [], boards = [], near = 60.0})
		var view := _view([row]); _finish(view)
		_measure_all(view, PackedVector2Array(), "signal " + str(row.signal_id), least)
		view.free()
	if OS.get_environment("TRAIN_GAME_CHAOS_STATS") == "1": print("CHAOSSTATS nearest to an open track: ", least)
	for what in least:
		if least[what][0] < 2.2: return "%s stands %.2f m from the middle of an open track: %s" % [what, least[what][0], least[what][1]]
	return true if least.has("board") and least.has("man") and least.has("staff") and least.has("banner") else "not everything was there: %s" % [least.keys()]

static func _measure_all(view: Node3D, own: PackedVector2Array, where: String, least: Dictionary) -> void:
	var part: Node3D = view.parts[1].node; var guard: Node3D = view.parts[1].guard
	var men: Array = guard.lookouts.values().filter(func(m): return m != null)
	if part.get("men") != null: men += part.men.map(func(o): return o.man)
	else: men += [part.foot, part.helper].filter(func(m): return m != null)
	var bodies := []
	for man in men:
		bodies.append_array(man.nodes)
		var at: Vector3 = man.home.origin
		if man.clear: at = man.home * Vector3(man.trip.x, man.trip.y, man.trip.z)
		_note(least, "man", _to_track(at + part.get_meta("anchor"), own), where)
	for node: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false) + guard.find_children("*", "MeshInstance3D", true, false):
		if node in bodies or node.mesh == null or (not node.is_visible_in_tree() and str(where).contains("slow")) or (part.get("top") != null and node in part.top.nodes): continue
		var what := "gear"
		if guard.is_ancestor_of(node): what = "board"
		elif part.get("_banner") != null and part._banner.is_ancestor_of(node): what = "banner"
		elif part.get("_staff") == node or part.get("_go") == node: what = "staff"
		var box: AABB = node.mesh.get_aabb()
		# (What lies along the track is longer than it is wide, and its corners stand for it only when it is short.)
		if what == "gear" and (maxf(box.size.x, box.size.z) > 3.5 or box.size.y < .35): continue
		for corner in 4:
			var p: Vector3 = node.global_transform * (box.position + Vector3(box.size.x * (corner & 1), 0, box.size.z * (corner >> 1))) + view.origin
			_note(least, what, _to_track(p, own), where)

static func _note(least: Dictionary, what: String, metres: float, where: String) -> void:
	if not least.has(what) or metres < least[what][0]: least[what] = [metres, where]

## Everything an event needs is made by prepare() behind the loading screen: afterwards no event of any kind, stage
## or hour builds a mesh or a material.
func test_nothing_is_built_in_play() -> Variant:
	var kit_script: Script = load("res://game/chaos/kit.gd")
	var kept := []                 # [script, name of what it keeps]
	for name in ["_gears", "_things", "_paint", "_plates", "_people"]: kept.append([kit_script, name])
	for what in ["works", "signal", "points"]: kept.append([load(View.PARTS[what]), "_meshes"])
	for one in kept: one[0].get(one[1]).clear()
	var kit = kit_script.new(world())
	for path in [View.GUARD] + View.PARTS.values():
		if ResourceLoader.exists(path):
			for node: Node in load(path).warm(kit): node.free()
	var ready := {}
	for one in kept: ready[one] = one[0].get(one[1]).keys()
	var place: Array = _edges()[0]
	var signals: Array = world().signals.keys().filter(func(id): return not world().route_options(id).is_empty())
	signals.sort()
	var signal_id: String = signals[signals.size() / 2]
	var points: String = world().graph.switches.keys()[0]
	var bad := {}
	for one in [["works", "shut", {}], ["works", "slow", {near = 300.0}], ["cattle", "on", {count = 9}], ["signal", "mending", {signal_id = signal_id}], ["signal", "after", {signal_id = signal_id, clock = 36010.0}],
			["points", "by_hand", {points = points, wound = .5, clamped = true}], ["points", "after", {points = points, wound = 1.0, clamped = true}]]:
		var row := _row(one[0], one[1], place[0], place[1], 1, one[2])
		if one[0] == "signal": row.merge({edge = world().signals[signal_id].edge, s = world().signals[signal_id].s, dir = world().signals[signal_id].dir}, true)
		if one[0] == "points":
			var sw: Dictionary = world().graph.switches[points]
			row.edge = sw.normal; row.s = 3.0 if world().graph.edges[sw.normal].a == points else world().graph.edges[sw.normal].length - 3.0
		for kmh in [10, 15, 30]: row.boards.append({edge = place[0], s = float(place[1]) + kmh, dir = 1, board = "speed", kmh = kmh})
		var view := _view([row]); _finish(view)
		if view.parts.has(1) and view.parts[1].node != null and view.parts[1].node.has_method("_show_lamps"): view.parts[1].node._show_lamps(true); _finish(view)
		view.free()
		for store in kept:
			for key in store[0].get(store[1]).keys():
				if not ready[store].has(key): bad["%s %s: %s %s" % [one[0], one[1], store[0].resource_path.get_file(), key]] = true
	return true if bad.is_empty() else "built in play: " + "; ".join(bad.keys())

## What fades with distance needs its half-seen program as well: asked for behind the loading screen, or the picture
## stands still when the first one comes in (227 ms for the herdsman's lantern in the first package of R132).
func test_what_fades_in_play_was_asked_for_behind_the_loading_screen() -> Variant:
	var Fades: Script = load("res://game/fade_programs.gd")
	var was: bool = Fades.off
	Fades.tidy(true); Fades.off = false
	var before: Node3D = _view([]); before.kit = load("res://game/chaos/kit.gd").new(world()); before._warm_up()
	var asked: int = Fades._asked.size()
	var place: Array = _edges()[0]
	var bad := {}
	for one in [["works", "shut", {}], ["cattle", "on", {count = 5}]]:
		var row := _row(one[0], one[1], place[0], place[1], 1, one[2])
		row.boards.append({edge = place[0], s = float(place[1]) + 15.0, dir = 1, board = "speed", kmh = 15})
		var view := _view([row]); _finish(view)
		for node: GeometryInstance3D in view.find_children("*", "GeometryInstance3D", true, false):
			if not Fades.fades(node): continue
			var mesh: Mesh = node.mesh if node is MeshInstance3D else (node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh != null else null)
			if mesh != null and Fades._new_kind(node, mesh): bad["%s %s" % [one[0], view.get_path_to(node) if view.is_inside_tree() else node.name]] = true
		view.free()
	before.free(); Fades.tidy(true); Fades.off = was
	if asked == 0: return "nothing that fades was asked for"
	return true if bad.is_empty() else "never asked for half seen: " + "; ".join(bad.keys())
