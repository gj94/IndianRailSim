extends Control
## Where things are wrong, over the dispatcher's map (game/dispatch_plan_map.gd, the map in plan
## and the straightened diagram alike): the track, signals and points a disruption touches in
## amber, and a ring with the number it has in the desk's list. A child of the map that is drawn
## after it and takes no mouse; with nothing wrong it draws nothing.
const Look := preload("res://game/menu_theme.gd")
var map
var rows: Array = [] # Facts.desk()

func _init(on = null) -> void:
	map = on
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _ready() -> void:
	# The map draws itself anew ten times a second while it is open, and this with it.
	map.draw.connect(func(): if not rows.is_empty(): queue_redraw.call_deferred())

func show_rows(value: Array) -> void:
	if value.is_empty() and rows.is_empty(): return
	rows = value
	queue_redraw()

func _known(edge: String) -> bool:
	return map._medges.has(edge) if map.geographic else map._edges.has(edge)

func _at(edge: String, f: float) -> Vector2:
	return map._edge_p(edge, clampf(f, 0.0, 1.0))

func _signal_at(sid: String) -> Vector2:
	var sig: Dictionary = map.world.signals[sid]
	return _at(sig.edge, sig.s / map.world.graph.edges[sig.edge].length)

func _draw() -> void:
	if map == null or map.world == null or rows.is_empty(): return
	var seen := Rect2(Vector2.ZERO, size)
	var taken: Array = []
	for i in rows.size():
		var row: Dictionary = rows[i]
		var tint := Look.GOLD if not row.coming else Look.MUTED
		var middle := Vector2.INF
		for edge: String in row.edges:
			if not _known(edge): continue
			var points := PackedVector2Array()
			for n in 7: points.append(_at(edge, n / 6.0))
			var box := Rect2(points[0], Vector2.ZERO)
			for p in points: box = box.expand(p)
			if not seen.grow(20.0).intersects(box.grow(1.0)): continue
			if points[0].distance_to(points[-1]) > 1.0: draw_polyline(points, Color(tint, .55), 6.0, true)
			if middle == Vector2.INF or seen.has_point(points[3]): middle = points[3]
		for sid: String in row.signals:
			if not _known(map.world.signals[sid].edge): continue
			middle = _signal_at(sid)
			draw_arc(middle, 7.0, 0, TAU, 24, tint, 2.0, true)
		var t: Train = map.world.trains.get(row.train)
		if t != null and t.lifecycle == "active" and not t.path.is_empty() and _known(t.path[0].edge):
			middle = _at(t.path[0].edge, t.head_s / map.world.graph.edges[t.path[0].edge].length)
		if middle == Vector2.INF or not seen.has_point(middle): continue
		# Beside the track, and beside one another when two are at one place.
		var tag := middle + Vector2(0, -22)
		while taken.any(func(p): return p.distance_to(tag) < 24.0): tag += Vector2(26, 0)
		taken.append(tag)
		draw_line(middle, tag, tint, 1.5, true)
		draw_circle(tag, 11.0, tint)
		var text := str(i + 1)
		var wide := Look.font(600).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.SMALL).x
		draw_string(Look.font(600), tag + Vector2(-wide * .5, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.SMALL, Look.INK)

## The map moved to a row's place.
static func centre(on, row: Dictionary) -> void:
	on.follow_train = false
	if not row.signals.is_empty(): on.focus_signal(row.signals[0]); return
	if on.world.trains.has(row.train) and on.world.trains[row.train].lifecycle == "active": on.focus_train(row.train); return
	if row.edges.is_empty(): return
	var edge: String = row.edges[row.edges.size() / 2]
	on.span = clampf(on.world.graph.edges[edge].length * 6.0, 3000.0, 12000.0)
	if on.geographic:
		if not on._medges.has(edge): return
		on._fitted = false; on._sync(); on.centre = on._edge_world(edge, .5)
	else:
		if not on._edges.has(edge): return
		on.center_s = on._s(edge, on.world.graph.edges[edge].length * .5)
	on.queue_redraw(); on.view_changed.emit()
