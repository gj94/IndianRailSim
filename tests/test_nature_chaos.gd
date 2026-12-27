extends RefCounted
## Flood, rocks, tree and sounds of chaos mode (docs/chaos-nature.md): what lies about is clear of the other track always and of
## its own once `done`; a picture is a function of its row; the water tells the people beside it; the sounds are all there,
## fit their row, and do not burst out after a skip.
const View := preload("res://game/chaos_view.gd")
const Sounds := preload("res://game/chaos/sounds.gd")
const PLACES := [["HAD_CHPD_U2", 300.0], ["HAD_CHPD_D2", 300.0], ["KUL_FK_D5", 120.0], ["EZP_TUVR_M2", 455.0]]
const GAUGE := 1.95             # half a train's width and a little (tests/test_chaos_view.gd)
static var _world: RailWorld

static func world() -> RailWorld:
	if _world == null: _world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	return _world

static func _row(what: String, stage: String, place: Array, side: int, more: Dictionary = {}) -> Dictionary:
	var row := {number = 1, what = what, stage = stage, clock = 36300.0, since = 36000.0, until = 36900.0, edge = place[0], s = place[1], dir = 1, metres = 12.0, side = side, seed = 7, near = INF, on = false, flags = [], boards = []}
	row.merge(more, true); return row

static func _view(row: Dictionary) -> Node3D:
	var view: Node3D = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.setup(world(), world().graph.position(row.edge, row.s)); view.rows_for_test = [row]; view.prepare()
	_finish(view)
	return view

static func _finish(view: Node3D) -> void:
	for i in 600:
		view._wait = 0.0; view._process(.25)
		if view._steps.is_empty() and i > 3: break

static func _edges() -> Array: return PLACES.filter(func(p): return world().graph.edges.has(p[0]))

## The side away from the other track, as the simulation gives it.
static func _outer(place: Array) -> int:
	var g := world().graph
	var right: Vector3 = g.tangent(place[0], place[1], 1).cross(Vector3.UP).normalized()
	return 1 if _others(place).clear_point(g.position(place[0], place[1]) + right * 5.0, 2.2) else -1

## The railway without this track.
static func _others(place: Array):
	var edges := {}
	for e: String in world().graph.edges:
		if e != place[0]: edges[e] = world().graph.edges[e]
	return load("res://game/scenery_clearance.gd").new({edges = edges})

## The banner stands on the shut track only: 2.2 m from the middle of every other, or not at all (near points).
static func test_the_banner_is_clear_of_every_other_track() -> Variant:
	var kit = load("res://game/chaos/kit.gd").new(world()); var stood := 0
	for place in _edges() + [["NBPA_NCJ_D0", 300.0], ["NBPA_NCJ_D0", 900.0], ["VDP_KQN_U1", 320.0], ["KUL_FK_D5", 20.0]].filter(func(p): return world().graph.edges.has(p[0])):
		for end in [-1.0, 1.0]:
			var at: Dictionary = preload("res://game/chaos/way.gd").banner_at(kit, _row("tree", "shut", place, 1), end)
			if at.is_empty() or at.s < 6.0 or at.s > world().graph.edges[at.edge].length - 6.0: continue   # (there the line itself goes on)
			stood += 1
			var p: Vector3 = world().graph.position(at.edge, at.s); var right: Vector3 = kit.forward(at.edge, at.s).cross(Vector3.UP)
			for x in [-1.27, 1.27]:
				if not _others([at.edge]).clear_point(p + right * x, 2.2): return "%s %.0f: a post of the banner is within 2.2 m of another track" % [at.edge, at.s]
	return true if stood >= 4 else "no banner stands"

static func test_the_tree_is_clear_of_the_other_track_and_at_last_of_its_own() -> Variant:
	var all = preload("res://game/scenery_clearance.gd").of(world().graph)
	for place in _edges():
		var others = _others(place)
		for seed in [5, 7]:
			var row := _row("tree", "shut", place, _outer(place), {done = 0.0, seed = seed})
			var view := _view(row); var part: Node3D = view.parts[1].node
			var rail: float = part.anchor.y + .5
			for done in [0.0, .3, .57, .8, 1.0]:
				row.done = done; row.stage = "after" if done == 1.0 else "shut"
				part._done = -1.0; part.show_row(row)
				for piece: Dictionary in part.pieces:
					var lying: Transform3D = part.transform * piece.node.transform
					var points: PackedVector3Array = piece.get_or_add("points", _corners(piece.node.mesh))
					for v: Vector3 in points:
						var p: Vector3 = lying * v + view.origin
						if p.y < rail - .15: continue
						if not others.clear_point(p, GAUGE): view.free(); return "%s reaches the other track at %s, done %.2f" % [part.kind, place, done]
						if done == 1.0 and not all.clear_point(p, GAUGE): view.free(); return "%s: %s is left in the gauge at %s" % [part.kind, piece.node.name, place]
			view.free()
	return true

static func _corners(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mesh.get_surface_count():
		var v: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size(), 7): out.append(v[i])
	return out

## Whoever comes, what he wears and holds was made behind the loading screen.
static func test_nobody_is_dressed_in_play() -> Variant:
	var Kit = load("res://game/chaos/kit.gd"); var place: Array = _edges()[0]
	for what in ["tree", "rockfall", "flood"]:
		Kit._gears.clear()
		for node: Node in load("res://game/chaos/%s.gd" % what).warm(Kit.new(world())): node.free()      # (the frame does it only with a screen)
		for seed in [3, 7, 11, 18, 40]:
			var row := _row(what, "water" if what == "flood" else "shut", place, _outer(place), {done = .1, water = -.05, metres = 14.0, seed = seed})
			var view: Node3D = View.new(); (Engine.get_main_loop() as SceneTree).root.add_child(view)
			view.setup(world(), world().graph.position(row.edge, row.s)); view.rows_for_test = []; view.prepare()
			var before: Array = Kit._gears.keys(); view.rows_for_test = [row]; _finish(view)
			var more: Array = Kit._gears.keys().filter(func(k): return k not in before); view.free()
			if not more.is_empty(): return "%s, seed %d: made in play: %s" % [what, seed, more]
	return true

static func test_something_of_the_tree_lies_on_the_track_before() -> Variant:
	var place: Array = _edges()[0]
	var row := _row("tree", "shut", place, _outer(place), {done = 0.0}); var view := _view(row); var part: Node3D = view.parts[1].node
	var over: int = part.pieces.filter(func(p): return Vector2(p.from.origin.x, p.from.origin.z).length() < 1.6).size()
	view.free()
	return true if over >= 2 else "only %d pieces over the track" % over

static func test_rocks_are_clear_of_the_other_track_and_at_last_of_their_own() -> Variant:
	for place in _edges():
		var row := _row("rockfall", "shut", place, _outer(place), {done = 0.0, metres = 26.0}); var view := _view(row); var part: Node3D = view.parts[1].node
		var bad := ""
		if part.places.size() < 30: bad = "only %d rocks" % part.places.size()
		for p in part.places:
			if p[0] - p[2] < -1.9: bad = "a rock lies %.2f m over to the other track" % p[0]
			if p[2] > .15 and p[1] - p[2] < 1.7: bad = "a rock is left %.2f m from the middle" % p[1]
		view.free()
		if bad != "": return "%s: %s" % [place, bad]
	return true

## Come upon at 0.8, the tree lies as if one had watched it being taken away.
static func test_a_picture_is_a_function_of_its_row() -> Variant:
	var place: Array = _edges()[0]; var found := []
	for way in [[0.8], [0.0, .1, .4, .8]]:
		var row := _row("tree", "shut", place, _outer(place), {done = way[0]}); var view := _view(row); var part: Node3D = view.parts[1].node
		for d in way: row.done = d; part.show_row(row)
		for i in 400: part._process(.1)
		found.append(part.pieces.map(func(p): return p.node.transform)); view.free()
	for i in found[0].size():
		if not found[0][i].origin.is_equal_approx(found[1][i].origin): return "piece %d lies elsewhere for one who stayed" % i
	return true

static func test_no_man_works_with_a_train_there() -> Variant:
	var place: Array = _edges()[0]
	for what in ["tree", "rockfall"]:
		var row := _row(what, "shut", place, _outer(place), {done = .7, on = true, near = 10.0, metres = 14.0}); var view := _view(row); var part: Node3D = view.parts[1].node
		var ok: bool = part.men.all(func(m): return m.man.clear); var some: int = part.men.size(); view.free()
		if not ok or some < 3: return "%s: %d men, all clear: %s" % [what, some, ok]
	return true

## The first train passes when all is cleared: they are still there, standing clear, one showing green; then they go.
static func test_the_gang_stays_for_the_first_train() -> Variant:
	var place: Array = _edges()[0]
	for what in ["tree", "rockfall"]:
		for late in [false, true]:
			var row := _row(what, "after" if late else "shut", place, _outer(place), {done = 1.0, metres = 14.0, since = 35700.0 if late else 36000.0}); var view := _view(row); var part: Node3D = view.parts[1].node
			var bad := ""
			if not late and part._green != null and part._green.nodes[0].visible: bad = "green while it is shut"
			row.stage = "after"; row.since = 35700.0; row.near = 60.0; part.show_row(row)
			if part.men.size() < 3 or not part.men.all(func(m): return m.man.clear): bad = "%d men ten minutes after, or not clear" % part.men.size()
			if part._green == null or not part._green.nodes[0].visible: bad = "nobody shows green"
			row.near = INF; row.on = true; part.show_row(row)
			if part.men.is_empty(): bad = "they go under the train"
			row.on = false; row.clock += 50.0; part.show_row(row)
			if not part.men.is_empty() or part._green.nodes[0].visible: bad = "they stay when it has gone"
			view.free()
			if bad != "": return "%s%s: %s" % [what, " come upon late" if late else "", bad]
	return true

static func test_the_flood_makes_no_water_when_dry() -> Variant:
	var place: Array = _edges()[0]
	var row := _row("flood", "water", place, _outer(place), {water = -.02, metres = 140.0, dir = 0}); var view := _view(row); var part: Node3D = view.parts[1].node
	var wet: bool = part._surface.visible
	row.stage = "after"; row.water = -.30; part.show_row(row)
	for i in 600: part._process(.1)
	part.show_row(row)
	var dry: bool = not part._surface.visible; view.free()
	if not wet: return "no water at its height"
	return true if dry else "water stands when it has fallen"

# ------------------------------------------------------------------ sounds

static func test_every_sound_has_its_files_and_a_level() -> Variant:
	var bank: Dictionary = Sounds.bank()
	for kind: String in Sounds.KIND:
		var files: Array = bank.get("groups", {}).get(kind, [])
		if files.is_empty(): return "no file for " + kind
		for f in files:
			if not ResourceLoader.exists(Sounds.ROOT + f + ".wav"): return "missing " + f
	for group: String in bank.groups:
		if not Sounds.KIND.has(group): return "nothing plays " + group
	return true

static func test_the_sounds_fit_their_row() -> Variant:
	var place: Array = _edges()[0]
	for one in [["works", "slow", {near = 300.0}, "bar", false], ["works", "slow", {}, "bar", true], ["works", "shut", {near = 300.0}, "bar", true], ["tree", "shut", {done = .2}, "saw-cut", true], ["tree", "after", {}, "saw-cut", false], ["cattle", "on", {}, "cowbell", true], ["points", "by_hand", {}, "rod-tap", true], ["points", "stuck", {}, "rod-tap", false], ["signal", "failed", {}, "spanner", false], ["signal", "mending", {}, "spanner", true]]:
		var heard: Dictionary = Sounds.wanted(_row(one[0], one[1], place, 1, one[2]), 0.0, 0.0)
		if heard.shots.has(one[3]) != one[4]: return "%s %s: %s is %s" % [one[0], one[1], one[3], "there" if not one[4] else "missing"]
	var dry: Array = Sounds.wanted(_row("flood", "falling", place, 1, {water = -.3}), 0.0, 0.0).loops
	if not dry.is_empty(): return "water runs when there is none"
	var turned: Array = Sounds.wanted(_row("points", "winding", place, 1), 0.0, 0.0).loops
	return true if turned.size() == 2 else "the crank is silent"

static func _ears(row: Dictionary) -> Node:
	var view: Node3D = View.new(); view.setup(world(), Vector3.ZERO); (Engine.get_main_loop() as SceneTree).root.add_child(view)
	var s: Node = Sounds.new(); s.manual = true; s.setup(view); view.add_child(s)
	s.ear = world().graph.position(row.edge, row.s) + Vector3(0, 3, 0)
	return s

static func test_a_skip_is_not_followed_by_a_burst() -> Variant:
	var row := _row("tree", "shut", _edges()[0], 1, {done = .1}); var s := _ears(row)
	for i in 30: row.clock += .25; row.done += .0001; s.show_rows([row]); s._frame(.25)
	var before: int = s.heard.size()
	row.clock += 900.0; row.done = .8; s.show_rows([row]); s._frame(.25); s._frame(.25)
	var burst: int = s.heard.size() - before; s.get_parent().free()
	return true if burst <= 2 else "%d sounds at once after a skip" % burst

static func test_detonators_go_off_once_under_the_first_train() -> Variant:
	var place: Array = _edges()[0]
	var row := _row("works", "slow", place, 1, {metres = 100.0}); row.flags = [{edge = place[0], s = place[1] - 200.0, dir = 1, shows = "green"}]
	var s := _ears(row); s.ear = world().graph.position(place[0], place[1] - 200.0)
	for train in 2:
		row.near = 420.0
		for i in 200: row.clock += .25; row.near -= 2.0; s.show_rows([row]); s._frame(.25)
		row.near = INF; row.clock += .25; s.show_rows([row]); s._frame(.25)
	var bangs: Array = s.heard.filter(func(h): return h[0] == "detonator"); s.get_parent().free()
	if bangs.size() != 3: return "%d bangs for two trains, three expected under the first" % bangs.size()
	return true if absf(bangs[1][2] - bangs[0][2] - 1.25) < .3 else "not ten metres apart at 8 m/s"

## The package takes a plain data file only when export_presets.cfg names it: without the list of sounds chaos is silent there.
func test_the_package_carries_the_list_of_sounds():
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	var file: String = (preload("res://game/chaos/sounds.gd").ROOT + "bank.json").trim_prefix("res://")
	return true if FileAccess.file_exists("res://" + file) and file in preset else "export_presets.cfg leaves out " + file
