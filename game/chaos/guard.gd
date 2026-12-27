extends Node3D
## What every event of chaos mode has in common to be seen (docs/chaos-view.md): the men who show
## something to trains (`flags` of its row) and the temporary boards (`boards`), whatever it is and
## whether or not there is a part for it. The frame (chaos_view.gd) makes one for each row.
const RAIL_TOP := .5
const WATER_TOP := .03          # metres over the rails' top: a flood comes no higher (docs/chaos-contract.md)
const WADES := .35              # metres of water a lookout stands in; where it is deeper he stands back

var view
var kit
var anchor := Vector3.ZERO
var lookouts := {}              # which of the row's flags -> kit.gd's man, null while he is not made
var boards := {}                # ... boards -> node
var _row := {}

static func warm(kit) -> Array:
	var out := []
	var lookout := Node3D.new(); out.append(lookout)
	kit.man(lookout, {pose = "flagman", person = kit.PERSONS[0], at = Transform3D.IDENTITY})
	# One board of each kind, and every figure a board can have.
	for row in [["caution", 0], ["speed", 1234567890], ["end", 0]]:
		var holder := Node3D.new(); out.append(holder)
		var edge: String = kit.world.graph.edges.keys()[0]
		kit.board(holder, {edge = edge, s = 0.0, dir = 1, board = row[0], kmh = row[1]}, kit.world.graph.position(edge, 0.0), {side = 1, metres = 3.0})
		holder.get_child(0).position = Vector3.ZERO
	return out

func setup(v, row: Dictionary) -> void:
	view = v; kit = v.kit; anchor = get_meta("anchor"); _row = row

func show_row(row: Dictionary) -> void:
	_row = row
	var here := {}
	for flag: Dictionary in row.get("flags", []):
		var key := "%s:%.0f:%d" % [flag.edge, flag.s, flag.dir]
		here[key] = true
		if not lookouts.has(key):
			lookouts[key] = null
			view.later(self, _make_lookout.bind(key, flag, lookouts.size()))
		elif lookouts[key] != null: lookouts[key].show_flag(flag.shows); lookouts[key].keep()
	for key in lookouts.keys():
		if here.has(key): continue
		if lookouts[key] != null: lookouts[key].free_nodes()
		lookouts.erase(key)
	here.clear()
	for board: Dictionary in row.get("boards", []):
		var key := "%s:%.0f:%d:%s:%d" % [board.edge, board.s, board.dir, board.board, int(board.get("kmh", 0))]
		here[key] = true
		if boards.has(key): continue
		boards[key] = null
		var place := {}
		view.later(self, func board_place(): place.merge(kit.board_place(board)))
		view.later(self, func board_():
			if boards.has(key): boards[key] = kit.board(self, board, anchor, place))
	for key in boards.keys():
		if here.has(key): continue
		if boards[key] != null: boards[key].queue_free()
		boards.erase(key)

func _make_lookout(key: String, flag: Dictionary, i: int) -> void:
	if not lookouts.has(key): return
	var taken: Array = view.taken(int(_row.number))
	# On the men's side of the line; else on the driver's left, where the boards are; else where there is room.
	var side: int = int(_row.side) if flag.edge == _row.edge else -int(flag.dir)
	var at := {}
	for out in [side, -side]:
		at = kit.clear_place(flag.edge, flag.s, out, 3.05, 30.0, kit.CLEAR_PEOPLE, taken + kit.masts(flag.edge, flag.s, 35.0))
		if not at.is_empty(): at = _out_of_deep_water(at, out)
		if not at.is_empty(): break
	if at.is_empty(): return
	# He faces the train that comes, a little turned to the track.
	var way: int = int(flag.dir) if at.edge == flag.edge else int(signf(kit.forward(at.edge, at.s).dot(kit.forward(flag.edge, flag.s)) * int(flag.dir)))
	var home: Transform3D = kit.on_track(at.edge, at.s, at.side * at.metres, anchor)
	var to: Vector3 = -kit.forward(at.edge, at.s) * way
	var inward: Vector3 = -kit.forward(at.edge, at.s).cross(Vector3.UP) * int(at.side)
	home.basis = Basis.looking_at((to + inward * .3).normalized(), Vector3.UP)
	taken.append([home.origin + anchor, .8])
	var man = kit.man(self, {pose = "flagman", at = home, seed = fposmod(float(int(_row.seed) % 97) * .31 + i * .43, 1.0), person = kit.PERSONS[0]})
	man.show_flag(flag.shows, true)
	lookouts[key] = man

## In a flood: the place itself if he can stand in the water there at its highest, or further out from the
## middle, up to where the water ends.
func _out_of_deep_water(at: Dictionary, side: int) -> Dictionary:
	if _row.what != "flood": return at
	var level: float = anchor.y + RAIL_TOP + WATER_TOP
	var middle: Vector3 = kit.world.graph.position(_row.edge, _row.s)
	var out := 1 if kit.forward(at.edge, at.s).dot(kit.world.graph.position(at.edge, at.s) - middle) >= 0.0 else -1
	for step in 40:
		var next: Dictionary = kit.along(at.edge, at.s, out * step * 4.0)
		var p: Vector3 = kit.world.graph.position(next.edge, next.s)
		var across: float = float(at.metres) * int(at.side) * int(next.way)
		var beyond := Vector2(p.x - middle.x, p.z - middle.z).length() > float(_row.metres) * .5 + 8.0
		if not beyond and level - (p.y + kit.ground(next.edge, next.s, across)) > WADES: continue
		if kit.is_clear(next.edge, next.s, 1 if across > 0 else -1, absf(across)): return {edge = next.edge, s = next.s, side = 1 if across > 0 else -1, metres = absf(across)}
	return {}
