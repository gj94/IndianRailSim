extends "res://game/dispatch_canvas.gd"
## The dispatcher's map in plan. North is up and the railway lies on its surveyed
## alignment, so every curve, the angle of each junction and the shape of the coast
## are the real ones. It is the same railway as the diagram, drawn from the same
## simulation: each track is placed at its chainage along the centre line and its
## offset beside it.
##
## One liberty is taken, and only while zoomed in: tracks five metres apart would
## be one pixel apart, so the offsets beside the centre line are drawn wider than
## life (never narrower). Zoom right in and they return to true scale; zoom out
## and the tracks merge into the single line a map of this scale would show.
##
## `geographic = false` gives the straightened diagram of the parent class back.
const Look := preload("res://game/menu_theme.gd")
const Frames := preload("res://sim/line_frames.gd")
const WATER := Color("#12344b")
## The ground under the railway: sea, shore and shaded hills from SRTM, one picture
## made by tools/maps/build_relief.py. Missing (a build without it), the map is as it was.
const Relief := preload("res://game/relief_extent.gd")
static var _relief: Texture2D
static var _relief_sought := false
const GRID := Color(1, 1, 1, .035)
var geographic := true
## The map turned so that the coast line runs across the view (Kozhikode at the left,
## Nagercoil at the right) instead of north being up: the whole railway then fills a
## wide desk. Everything else about the map is the same.
var turned := false
var _turn := 0.0                    # the angle the map is turned by on screen
var _line_angle := 0.0              # the bearing of the coast line, end to end
var _turned_extent := Vector2.ZERO  # the railway's extent along and across that bearing
var _turned_centre := Vector2.ZERO
var _bearing_for := Vector3(INF, INF, INF)   # the view (centre and distance across) the bearing was worked out for
var _bearing_now := 0.0
var centre := Vector2.ZERO          # world x (east) and z (south), metres, at the middle of the view
var _xz := PackedVector2Array()     # the centre line of every line, as surveyed
var _east := PackedFloat64Array()   # the same in full precision: a 5 m step 130 km from the
var _south := PackedFloat64Array()  # origin has no trustworthy direction in single precision
var _bends := PackedFloat32Array()  # how sharply the line turns at each point: 1 / radius, positive towards greater offsets
var _ch := PackedFloat64Array()     # the chainage of each of those points
var _line_start := 0                # first point of the second line; 0 when there is none
var _line_base := INF
var _axes: Array = []                # with further lines: [first, last, slot] of each axis's points
var _medges := {}                   # edge -> {start, end, lateral, la, lb}, in true chainage
var _boxes := {}                    # edge -> Rect2 around it, world
var _bounds := Rect2()
var _shapes := {}                   # edge -> {gen, points}: its line in world metres at this zoom
var _gen := ""
var _view := Transform2D()
var _mpp := 1.0                     # metres to a pixel
var _k := 0.0                       # metres drawn for each metre beside the centre line
var _seen := Rect2()                # the world rectangle on screen, with a margin
var _fitted := false
var _outline: Array = []            # each line thinned, for the locator
var _trunk: Array = []              # each line at a point every 100 m, for the whole-railway scales
var _bridges: Array = []
var _reach := {}                    # station index -> Vector2(least, greatest offset of its tracks)
var _edge_station := {}
var _mini_view := Transform2D()
# What is where, in squares of CELL metres, so a redraw only touches what is on screen.
const CELL := 2000.0
var _edge_cells := {}               # Vector2i -> [edge ids]
var _switch_cells := {}             # Vector2i -> [switch node ids]
var _end_cells := {}                # Vector2i -> [dead-end node ids]
var _signals_on := {}               # edge -> [signal ids]
var _signals_counted := -1
var _faces := {}                    # platform edge -> {gen, faces}
var _order: Array = []              # stations, most important first
var _order_focus := -2
## The rain on the map (game/weather_map_rain.gd, docs/weather.md): the field drawn, or, with
## `run_weather`, the journey's own (WeatherState.field). `show_rain` is kept for the session.
const MapRain := preload("res://game/weather_map_rain.gd")
static var show_rain := true
var weather_field: Object = null
var run_weather := false
var rain := MapRain.new()
var draw_ms := 0.0                  # what the last redraw cost the main thread
var draw_parts := {}                # and where it went, in milliseconds
var _lap := 0

func _mark(part: String) -> void:
	var now := Time.get_ticks_usec()
	draw_parts[part] = (now - _lap) * .001
	_lap = now
static var _tables := {}

func mappable() -> bool:
	return world != null and world.scenery.get("geographic", false) and world.scenery.get("route", {}).has("alignment")

func _index() -> void:
	super()
	# The ground picture is smoothed at every scale and never tiled.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	if not mappable():
		geographic = false
		return
	var route: Dictionary = world.scenery.route
	var key := "%s:%d" % [route.get("id", ""), route.alignment.size()]
	if not _tables.has(key):
		var count: int = route.alignment.size()
		var points := PackedVector2Array()
		var east := PackedFloat64Array()
		var south := PackedFloat64Array()
		points.resize(count)
		east.resize(count)
		south.resize(count)
		for i in count:
			var sample: Array = route.alignment[i]
			points[i] = Vector2(sample[0], sample[2])
			east[i] = sample[0]
			south[i] = sample[2]
		_tables = {key: {xz = points, east = east, south = south, ch = PackedFloat64Array(route.chainage)}}
	_xz = _tables[key].xz
	_east = _tables[key].east
	_south = _tables[key].south
	_ch = _tables[key].ch
	_line_start = int(route.get("line_start", 0)) if not _frames.is_empty() else 0
	_line_base = float(_frames[0].base) if not _frames.is_empty() else INF
	_bounds = Rect2(_xz[0], Vector2.ZERO)
	_outline.clear()
	_trunk.clear()
	var ranges := [[0, _ch.size() - 1]] if _line_start <= 0 else [[0, _line_start - 1], [_line_start, _ch.size() - 1]]
	_axes = []
	var starts: Array = route.get("axis_starts", []) if not _frames.is_empty() else []
	if not starts.is_empty():
		_axes.append([0, int(starts[0][1]) - 1, 0])
		for k in starts.size():
			_axes.append([int(starts[k][1]), (int(starts[k + 1][1]) if k + 1 < starts.size() else _ch.size()) - 1, int(starts[k][0])])
		ranges = _axes.map(func(a): return [a[0], a[1]])
	for span_of: Array in ranges:
		var thin := PackedVector2Array()
		for i in range(span_of[0], span_of[1] + 1, 240):
			thin.append(_xz[i])
			_bounds = _bounds.expand(_xz[i])
		thin.append(_xz[span_of[1]])
		_bounds = _bounds.expand(_xz[span_of[1]])
		_outline.append(thin)
		var fine := PackedVector2Array()
		for i in range(span_of[0], span_of[1] + 1, 20): fine.append(_xz[i])
		fine.append(_xz[span_of[1]])
		_trunk.append(fine)
	_bounds = _bounds.grow(1500.0)
	if not _tables[key].has("bends"):
		# Over 60 m either side, within each line: enough to see a curve, not a rail joint.
		var bends := PackedFloat32Array()
		bends.resize(_ch.size())
		for span_of: Array in ranges:
			for i in range(span_of[0], span_of[1] + 1):
				var a := maxi(span_of[0], i - 12)
				var b := mini(span_of[1], i + 12)
				if a == i or b == i: continue
				var before := atan2(_south[i] - _south[a], _east[i] - _east[a])
				var after := atan2(_south[b] - _south[i], _east[b] - _east[i])
				bends[i] = wrapf(after - before, -PI, PI) / maxf(1.0, (_ch[b] - _ch[a]) * .5)
		_tables[key].bends = bends
	_bends = _tables[key].bends
	var coast: PackedVector2Array = _outline[0]
	_line_angle = (coast[-1] - coast[0]).angle()
	var across := Rect2(coast[0].rotated(-_line_angle), Vector2.ZERO)
	for line: PackedVector2Array in _outline:
		for point in line: across = across.expand(point.rotated(-_line_angle))
	across = across.grow(1500.0)
	_turned_extent = across.size
	_turned_centre = across.get_center().rotated(_line_angle)
	for id in world.graph.edges:
		var e: Dictionary = world.graph.edges[id]
		var a: Dictionary = world.graph.nodes[e.a]
		var b: Dictionary = world.graph.nodes[e.b]
		var start: float = e.get("chainage_start", a.get("chainage", a.pos.x))
		var end: float = e.get("chainage_end", b.get("chainage", b.pos.x))
		var la: float = a.get("lateral", a.pos.z)
		var lb: float = b.get("lateral", b.pos.z)
		# A junction's point lies on both lines: its edge is measured on the other end's axis.
		# A track from one line's axis onto another's (a junction's lead, a chord's end).
		var between: bool = Frames.slot(float(a.get("chainage", start))) != Frames.slot(float(b.get("chainage", end))) or Frames.slot(start) != Frames.slot(end)
		if Frames.slot(start) != Frames.slot(end):
			# An edge with its ends on two axes (Ernakulam's yard lead, ERS_DEPOT_LY_LEAD0, runs
			# from the coast onto the re-laid Kottayam line's axis): measured on the lower
			# slot's axis, its far end its length beyond along that axis, at its own offset.
			var on_start := Frames.slot(start) < Frames.slot(end)
			var kept: float = start if on_start else end
			var laid_a: Vector3 = world.graph.position(id, 0.0)
			var laid_b: Vector3 = world.graph.position(id, e.length)
			var way := Vector2(laid_b.x - laid_a.x, laid_b.z - laid_a.z) * (1.0 if on_start else -1.0)
			var sense := 1.0 if way.dot(_tangent(kept)) >= 0.0 else -1.0
			if on_start: end = start + sense * e.length
			else: start = end + sense * e.length
			la = float(e.get("lateral", la)); lb = la
		if a.has("alias") and Frames.slot(float(a.get("chainage", start))) != Frames.slot(start): la = a.alias.lateral
		if b.has("alias") and Frames.slot(float(b.get("chainage", end))) != Frames.slot(end): lb = b.alias.lateral
		_medges[id] = {start = start, end = end, lateral = float(e.get("lateral", (la + lb) * .5)), la = la, lb = lb, across = between or e.has("depot") or e.get("oblique", false) or maxf(absf(la), absf(lb)) >= FAR_OUT}
		var first: Vector3 = world.graph.position(id, 0.0)
		var box := Rect2(Vector2(first.x, first.z), Vector2.ZERO)
		for f in [.25, .5, .75, 1.0]:
			var laid: Vector3 = world.graph.position(id, e.length * f)
			box = box.expand(Vector2(laid.x, laid.z))
		_boxes[id] = box.grow(20.0 + e.length * .05)
		_file(_edge_cells, _boxes[id], id)
	for id in world.graph.switches:
		var at: Vector3 = world.graph.nodes[id].pos
		_file(_switch_cells, Rect2(Vector2(at.x, at.z), Vector2.ZERO), id)
	for id in world.graph.nodes:
		if world.graph.nodes[id].edges.size() != 1: continue
		var at: Vector3 = world.graph.nodes[id].pos
		_file(_end_cells, Rect2(Vector2(at.x, at.z), Vector2.ZERO), id)
	for index in world.stations.size():
		var st: Dictionary = world.stations[index]
		var reach := Vector2.ZERO
		for id in st.get("platform_tracks", []):
			_edge_station[id] = index
			if _medges.has(id): reach = Vector2(minf(reach.x, _medges[id].lateral), maxf(reach.y, _medges[id].lateral))
		_reach[index] = reach
	_bridges.clear()
	var listed: Array = []
	var file := str(world.scenery.get("route_root", "")) + "structures.json"
	if FileAccess.file_exists(file):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
		if parsed is Dictionary: listed = parsed.get("bridges", [])
	for bridge: Dictionary in listed + world.scenery.get("extra_bridges", []):
		if float(bridge.get("end", 0)) - float(bridge.get("start", 0)) >= 30.0: _bridges.append(Vector2(bridge.start, bridge.end))

static func _file(cells: Dictionary, box: Rect2, id: String) -> void:
	var from := Vector2i((box.position / CELL).floor())
	var to := Vector2i((box.end / CELL).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			var key := Vector2i(x, y)
			if not cells.has(key): cells[key] = []
			cells[key].append(id)

## Everything filed in the squares the view touches, or `all` when the view is so
## wide that walking the squares would be no cheaper than walking everything.
func _near(cells: Dictionary, all: Array) -> Array:
	var from := Vector2i((_seen.position / CELL).floor())
	var to := Vector2i((_seen.end / CELL).floor())
	if (to.x - from.x + 1) * (to.y - from.y + 1) > 400: return all
	var found := {}
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for id in cells.get(Vector2i(x, y), []): found[id] = true
	return found.keys()

# ---- where things are ----

func _at(s: float) -> Vector3i:
	var lo := 0
	var hi := _ch.size() - 1
	if not _axes.is_empty():
		var k := Frames.slot(s)
		for axis: Array in _axes:
			if axis[2] == k:
				lo = axis[0]; hi = axis[1]
	elif _line_start > 0:
		if s >= _line_base - 20000.0: lo = _line_start
		else: hi = _line_start - 1
	return Vector3i(clampi(_ch.bsearch(clampf(s, _ch[lo], _ch[hi])) - 1, lo, hi - 1), lo, hi)

## Unit direction of the centre line at chainage `s`, towards greater chainage.
func _tangent(s: float) -> Vector2:
	var at := _at(s)
	# Beyond either end of the survey the line runs straight on, as the layout lays it.
	var a := at.x
	var b := at.x + 1
	if s >= _ch[at.y] and s <= _ch[at.z]:
		a = maxi(at.y, at.x - 1)
		b = mini(at.z, at.x + 2)
	return Vector2(_east[b] - _east[a], _south[b] - _south[a]).normalized()

## The way the line is heading as it looks at this zoom: over a few pixels either
## side, so a station on a local kink is named clear of the line as drawn.
func _trend(s: float) -> Vector2:
	var reach := maxf(40.0, 18.0 * _mpp)
	var run := _world(s + reach) - _world(s - reach)
	return run.normalized() if run.length() > 1.0 else _tangent(s)

## World position of chainage `s`, `offset` metres beside the centre line.
func _world(s: float, offset: float = 0.0) -> Vector2:
	var at := _at(s)
	var i := at.x
	var h: float = _ch[i + 1] - _ch[i]
	var t: float = (s - _ch[i]) / h if h > 0 else 0.0
	var p := Vector2(_east[i] + (_east[i + 1] - _east[i]) * t, _south[i] + (_south[i + 1] - _south[i]) * t)
	if offset != 0.0:
		var d := _tangent(s)
		p += Vector2(-d.y, d.x) * offset
	return p

func _lateral_px() -> float:
	if span > 18000.0: return 0.0
	# Sixteen pixels between neighbouring tracks while a station fills the view, easing
	# off as more of the line comes in, so a yard is never blown up to the size of a town.
	var wanted := lerpf(3.2, 1.2, smoothstep(3500.0, 9000.0, span))
	if span > 9000.0: wanted = lerpf(1.2, .45, smoothstep(9000.0, 18000.0, span))
	return maxf(wanted, 1.0 / _mpp)

## Metres drawn beside the centre line for a track `lateral` metres from it. Running
## lines and loops are spread evenly; a depot far out to one side is not thrown a
## kilometre from the station.
func _spread(lateral: float) -> float:
	if _k <= 0.0: return 0.0
	var away := absf(lateral)
	var near := minf(away, 32.0)
	return signf(lateral) * (near * _k + (away - near) * maxf(1.0, _k * .3))

## The same at a place on the line. On the inside of a curve the spreading is held
## within the curve: twelve roads spread sixteen pixels apart on Kollam's 350 m curve
## would otherwise cross its centre and come out the other side. Offsets no wider
## than life are never touched, so true scale stays true.
func _spread_at(s: float, lateral: float) -> float:
	var shown := _spread(lateral)
	if _k <= 1.0 or shown == 0.0: return shown
	var bend: float = _bends[_at(s).x]
	if bend * shown <= 0.0: return shown        # a straight, or the outside of the curve
	var radius := 1.0 / absf(bend)
	var free := maxf(radius * .45, absf(lateral))
	var most := maxf(radius * .8, free + 1.0)
	var away := absf(shown)
	if away <= free: return shown
	return signf(shown) * (free + (most - free) * tanh((away - free) / (most - free)))

## A track this far beside the centre line is a yard's or a depot's, not a running line's.
const FAR_OUT := 60.0

## The offset of an edge part-way along, as the track was laid.
func _edge_lateral(e: Dictionary, f: float) -> float:
	if absf(e.lateral - (e.la + e.lb) * .5) < .01: return lerpf(e.la, e.lb, smoothstep(0.0, 1.0, f))
	var ramp := 195.0 / maxf(1.0, absf(e.end - e.start))
	if f < .5: return lerpf(e.la, e.lateral, smoothstep(0.0, ramp, f))
	return lerpf(e.lateral, e.lb, smoothstep(1.0 - ramp, 1.0, f))

## A point of an edge, in world metres: where the track was laid, moved sideways by
## however much wider than life its offset is being drawn (`beside` metres further
## out again, for a platform face). At true scale this is the laid track exactly.
func _edge_world(edge: String, f: float, beside: float = 0.0) -> Vector2:
	var e: Dictionary = _medges[edge]
	var at: float = world.graph.edges[edge].length * f
	var laid: Vector3 = world.graph.position(edge, at)
	var offset := _edge_lateral(e, f)
	var extra := _spread_at(lerpf(e.start, e.end, f), offset + beside) - offset
	var inner := smoothstep(0.0, .12, f) * smoothstep(0.0, .12, 1.0 - f)
	if beside == 0.0 and _k > 1.0 and e.across:
		# Between two lines there is no one axis to spread it by: it runs from where one
		# node is drawn to where the other is. So does a depot's road or its lead, far out
		# beside the line and laid at its own angle to it: moved square to itself, a road
		# 250 m from where it was laid swung as it curved and folded back on itself.
		var joined: Dictionary = world.graph.edges[edge]
		return Vector2(laid.x, laid.z) + _node_shift(joined.a).lerp(_node_shift(joined.b), smoothstep(0.0, 1.0, f))
	if is_zero_approx(extra): return Vector2(laid.x, laid.z)
	# Sideways is square to the track itself along its length, and square to the centre
	# line at its ends, where it must meet whatever else shares the node.
	var along: Vector3 = world.graph.tangent(edge, at, 1 if e.end >= e.start else -1)
	var own := Vector2(-along.z, along.x).normalized()
	if inner < 1.0:
		var line := _tangent(lerpf(e.start, e.end, f))
		own = Vector2(-line.y, line.x).lerp(own, inner).normalized()
	return Vector2(laid.x, laid.z) + own * extra

## How far, and which way, a node is drawn from where it was laid: by its own chainage
## and offset on its own line, the same for every edge that ends there.
var _node_shifts := {}
var _node_shifts_gen := ""
func _node_shift(node: String) -> Vector2:
	if _node_shifts_gen != _gen:
		_node_shifts.clear(); _node_shifts_gen = _gen
	var found = _node_shifts.get(node)
	if found != null: return found
	var n: Dictionary = world.graph.nodes[node]
	var s: float = n.get("chainage", n.pos.x)
	var lateral: float = n.get("lateral", n.pos.z)
	var line := _tangent(s)
	var shift := Vector2(-line.y, line.x) * (_spread_at(s, lateral) - lateral)
	_node_shifts[node] = shift
	return shift

## Direction of travel on screen for something on `edge` facing `dir`.
func _heading(edge: String, f: float, dir: int) -> Vector2:
	var along: Vector3 = world.graph.tangent(edge, world.graph.edges[edge].length * f, dir)
	return Vector2(along.x, along.z).normalized()

func _sync() -> void:
	# Before the first layout the control has no width: assume a desk-sized one.
	_mpp = span / (size.x if size.x >= 64.0 else 1000.0)
	_k = _lateral_px() * _mpp
	_turn = -_bearing() if turned else 0.0
	_view = Transform2D(_turn, Vector2.ZERO).scaled(Vector2(1.0 / _mpp, 1.0 / _mpp))
	_view.origin = size * .5 - _view.basis_xform(centre)
	var back := _view.affine_inverse()
	_seen = Rect2(back * Vector2.ZERO, Vector2.ZERO)
	for corner in [Vector2(size.x, 0), size, Vector2(0, size.y)]: _seen = _seen.expand(back * corner)
	_seen = _seen.grow(190.0 * _mpp)
	_gen = "%.5f" % _mpp

## Which way the line runs where the view is, taken over the stretch the view shows:
## the bearing of the whole railway when all of it is in view, the station's own when
## one fills it. Turned by the end-to-end bearing alone, a station whose line lies
## 45 degrees off it sat diagonally across the desk (seen on the real screen at
## Thiruvananthapuram), which is not what "turned to run with the line" promises.
func _bearing() -> float:
	if span >= _fit_span() * .6 or _xz.is_empty(): return _line_angle
	var key := Vector3(centre.x, centre.y, span)
	if key == _bearing_for: return _bearing_now
	_bearing_for = key
	var at := _nearest(centre)
	var lo := 0
	var hi := _xz.size() - 1
	if not _axes.is_empty():
		for axis: Array in _axes:
			if at >= axis[0] and at <= axis[1]:
				lo = axis[0]; hi = axis[1]
	elif _line_start > 0:
		if at >= _line_start: lo = _line_start
		else: hi = _line_start - 1
	var reach := maxi(40, int(span * .5 / 5.0))
	var from := _xz[maxi(lo, at - reach)]
	var to := _xz[mini(hi, at + reach)]
	_bearing_now = (to - from).angle() if from.distance_to(to) > 1.0 else _line_angle
	return _bearing_now

## The point of the surveyed centre line nearest a place: every 64th point, then the ones around the best.
func _nearest(place: Vector2) -> int:
	var best := 0
	var least := INF
	for i in range(0, _xz.size(), 64):
		var apart := _xz[i].distance_squared_to(place)
		if apart < least:
			least = apart
			best = i
	for i in range(maxi(0, best - 64), mini(_xz.size(), best + 65)):
		var apart := _xz[i].distance_squared_to(place)
		if apart < least:
			least = apart
			best = i
	return best

## A direction on the ground as it points on screen.
func _shown(direction: Vector2) -> Vector2:
	return direction.rotated(_turn) if turned else direction

func _whole() -> Vector2:
	return _turned_extent if turned else _bounds.size

func _middle() -> Vector2:
	return _turned_centre if turned else _bounds.get_center()

func set_turned(value: bool) -> void:
	if value == turned: return
	turned = value
	if _fitted:
		span = _fit_span()
		centre = _middle()
	queue_redraw()
	view_changed.emit()

func _p(s: float, lateral: float = 0) -> Vector2:
	if not geographic: return super(s, lateral)
	return _view * _world(s, _spread_at(s, lateral))

func _edge_p(edge: String, f: float) -> Vector2:
	if not geographic or not _medges.has(edge): return super(edge, f)
	return _view * _edge_world(edge, f)

func _s(edge: String, position_m: float) -> float:
	if not geographic or not _medges.has(edge): return super(edge, position_m)
	return lerpf(_medges[edge].start, _medges[edge].end, position_m / world.graph.edges[edge].length)

func _visible_edge(id: String) -> bool:
	if not geographic: return super(id)
	return _boxes.has(id) and _seen.intersects(_boxes[id])

func _shape(id: String) -> PackedVector2Array:
	var held: Variant = _shapes.get(id)
	if held != null and held.gen == _gen: return held.points
	var e: Dictionary = _medges[id]
	var count := clampi(ceili(absf(e.end - e.start) / maxf(5.0, _mpp * 6.0)), 1, 400)
	if _k > 0.0 and (not is_equal_approx(e.la, e.lateral) or not is_equal_approx(e.lb, e.lateral)): count = maxi(count, 10)
	var points := PackedVector2Array()
	points.resize(count + 1)
	for i in count + 1: points[i] = _edge_world(id, float(i) / count)
	_shapes[id] = {gen = _gen, points = points}
	return points

func _part(id: String, from_s: float, to_s: float) -> PackedVector2Array:
	var length: float = world.graph.edges[id].length
	var lo := minf(from_s, to_s) / length
	var hi := maxf(from_s, to_s) / length
	if lo <= .0005 and hi >= .9995: return _view * _shape(id)
	var e: Dictionary = _medges[id]
	var count := clampi(ceili(absf(e.end - e.start) * (hi - lo) / maxf(5.0, _mpp * 6.0)), 1, 200)
	if _k > 0.0 and (not is_equal_approx(e.la, e.lateral) or not is_equal_approx(e.lb, e.lateral)): count = maxi(count, 6)
	var points := PackedVector2Array()
	for i in count + 1: points.append(_view * _edge_world(id, lerpf(lo, hi, float(i) / count)))
	return points

func _line_segment(id: String, from_s: float, to_s: float, width: float, color: Color) -> PackedVector2Array:
	if not geographic or not _medges.has(id): return super(id, from_s, to_s, width, color)
	var points := _part(id, from_s, to_s)
	if points.size() >= 2 and points[0].distance_to(points[-1]) > .01: draw_polyline(points, color, width, true)
	return points

# ---- moving about ----

func _fit_span() -> float:
	var whole := _whole()
	return maxf(whole.x, whole.y * size.x / maxf(1.0, size.y - 44.0)) * 1.05

func set_geographic(value: bool) -> void:
	value = value and mappable()
	if value == geographic: return
	geographic = value
	_hits.clear()
	var kept := span
	var whole := _fitted or kept > 250000.0
	if follow_train and world.trains.has(inspected_train): focus_train(inspected_train)
	elif whole: focus_station(-1)
	elif world.trains.has(inspected_train): focus_train(inspected_train)
	else: focus_station(maxi(focus_index, 0))
	if not whole:
		span = clampf(kept, 250.0, 60000.0)
		if geographic: _sync()
	queue_redraw()
	view_changed.emit()

func zoom_at(factor: float, anchor: Vector2 = Vector2(-1, -1)) -> void:
	if not geographic:
		super(factor, anchor)
		return
	if anchor.x < 0: anchor = size * .5
	var reach := anchor - size * .5
	if turned: _sync()
	var under := centre + (reach.rotated(-_turn) if turned else reach) * span / maxf(1.0, size.x)
	span = clampf(span / factor, 120.0, _fit_span() * 1.15)
	if turned:
		# The turn depends on where the view ends up, which depends on the turn: settle it.
		for i in 5: centre = under - reach.rotated(_bearing()) * span / maxf(1.0, size.x)
	else: centre = under - reach * span / maxf(1.0, size.x)
	_clamp_view()
	follow_train = false
	_fitted = false
	queue_redraw()
	view_changed.emit()

func pan_pixels(offset: Vector2) -> void:
	if not geographic:
		super(offset)
		return
	if turned: _sync()
	centre -= (offset.rotated(-_turn) if turned else offset) * span / maxf(1.0, size.x)
	follow_train = false
	_fitted = false
	_clamp_view()
	queue_redraw()
	view_changed.emit()

func _clamp_view() -> void:
	if not geographic:
		super()
		return
	centre = centre.clamp(_bounds.position, _bounds.end)

func focus_station(index: int) -> void:
	if not geographic:
		super(index)
		return
	focus_index = index
	follow_train = false
	_fitted = index < 0
	if index < 0:
		centre = _middle()
		span = _fit_span()
	elif index < world.stations.size():
		var st: Dictionary = world.stations[index]
		centre = _world(st.get("s", st.origin.x))
		span = 3000
	queue_redraw()
	view_changed.emit()

func focus_train(id: String) -> void:
	if not geographic:
		super(id)
		return
	if not world.trains.has(id): return
	inspected_train = id
	var t: Train = world.trains[id]
	span = maxf(2200, t.length * 4)
	_fitted = false
	_sync()
	centre = _train_world(t)
	_focus_key = "train:" + id
	queue_redraw()
	view_changed.emit()

func focus_signal(id: String) -> void:
	if not geographic:
		super(id)
		return
	if not world.signals.has(id): return
	var sig: Dictionary = world.signals[id]
	span = minf(span, 3000)
	_fitted = false
	_sync()
	if _medges.has(sig.edge): centre = _edge_world(sig.edge, sig.s / world.graph.edges[sig.edge].length)
	_focus_key = "signal:" + id
	queue_redraw()
	view_changed.emit()

func _train_world(t: Train) -> Vector2:
	var edge: String = t.path[0].edge
	if not _medges.has(edge): return centre
	return _edge_world(edge, t.head_s / world.graph.edges[edge].length)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: rain.release()
	if what == NOTIFICATION_RESIZED and geographic and _fitted and not _bounds.size.is_zero_approx():
		span = _fit_span()
		centre = _middle()
		queue_redraw()
		view_changed.emit()

func _process(delta: float) -> void:
	if not geographic:
		super(delta)
		return
	if not is_visible_in_tree(): return
	_timer += delta
	if _timer < .1: return
	_timer = 0
	if follow_train and world.trains.has(inspected_train):
		_sync()
		centre = _train_world(world.trains[inspected_train])
	if show_rain and world != null: rain.update(rain_field(), _seen, world.clock_seconds())
	queue_redraw()

## The weather field drawn on the map, or null for none.
func rain_field() -> Object:
	if weather_field != null: return weather_field
	return preload("res://game/weather_state.gd").field if run_weather else null

## A track picked on the map with a right click (Explore by time marks it as a start
## beside the track): the edge and the metres along it.
signal place_picked(edge: String, s: float)
## A place shown on the map: {edge, s}, or {} for none.
var marked_place := {}
## A small cross at the middle of the map, for picking with a controller.
var show_centre_mark := false

## The track drawn nearest `pos` (pixels on the map) within `reach` pixels: {edge, s},
## or {} when none is that near. Only on the map (not the straightened diagram).
func track_at(pos: Vector2, reach: float = 28.0) -> Dictionary:
	if not geographic or _medges.is_empty(): return {}
	_sync()
	var at: Vector2 = _view.affine_inverse() * pos
	var grow := reach * _mpp + 300.0
	var best := {}
	var gap := reach
	for id: String in _medges:
		if not _boxes.has(id) or not _boxes[id].grow(grow).has_point(at): continue
		var length: float = world.graph.edges[id].length
		var steps := clampi(int(length / maxf(_mpp * 4.0, 1.0)), 4, 600)
		var best_f := -1.0
		for i in steps + 1:
			var f := float(i) / steps
			var d := _edge_p(id, f).distance_to(pos)
			if d < gap: gap = d; best_f = f
		if best_f >= 0.0: best = {edge = id, s = best_f * length}
	return best

func _gui_input(event: InputEvent) -> void:
	if geographic and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed and _dragging and not _moved:
		var hit := track_at(event.position)
		if not hit.is_empty(): place_picked.emit(hit.edge, hit.s)
	if geographic and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _mini.has_point(event.position):
		grab_focus()
		centre = _mini_view.affine_inverse() * event.position
		follow_train = false
		_fitted = false
		_clamp_view()
		queue_redraw()
		view_changed.emit()
		accept_event()
		return
	super(event)

# ---- drawing ----

func _text(at: Vector2, value: String, color: Color = TEXT, font_size: int = 13) -> void:
	draw_string(Look.font(500), at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _width(value: String, font_size: int, weight: int = 500) -> float:
	return Look.font(weight).get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

static func _nice(value: float) -> float:
	var power := pow(10.0, floorf(log(maxf(value, .001)) / log(10.0)))
	var lead := value / power
	return power * (5.0 if lead >= 5.0 else (2.0 if lead >= 2.0 else 1.0))

func _draw() -> void:
	var began := Time.get_ticks_usec()
	if not geographic:
		super()
		draw_ms = (Time.get_ticks_usec() - began) * .001
		return
	_lap = began
	_sync()
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	if world == null or _medges.is_empty() or size.x < 64 or size.y < 160: return
	# One pixel of the ground picture is 128 m. At the scale of a station that is a
	# coarse mosaic, so it is let down towards plain ground as the view closes in: the
	# water is still hinted at, and the track is what is looked at.
	draw_rect(Rect2(Vector2.ZERO, size), Relief.LAND)
	_draw_relief(_view, _seen, lerpf(.42, 1.0, smoothstep(6.0, 36.0, _mpp)))
	_draw_border()
	_hits.clear()
	last_footprints.clear()
	var wide := _k > 0.0
	# A faint grid, so that distance and movement read as they do on a map.
	var grid := _nice(span / 5.0)
	var ground := _seen.grow(-190.0 * _mpp)
	for i in range(floori(ground.position.x / grid), floori(ground.end.x / grid) + 1):
		draw_line(_view * Vector2(i * grid, ground.position.y), _view * Vector2(i * grid, ground.end.y), GRID)
	for i in range(floori(ground.position.y / grid), floori(ground.end.y / grid) + 1):
		draw_line(_view * Vector2(ground.position.x, i * grid), _view * Vector2(ground.end.x, i * grid), GRID)
	_draw_water()
	if show_rain: rain.draw(self, _view)
	_mark("ground")
	var reserved := {}
	var preview := {}
	var locked := {}        # points held by a route set through them
	for sig in world.signals.values():
		for r in sig.route:
			reserved[r.edge] = sig
			if str(r.get("switch", "")) != "": locked[r.switch] = true
	if world.signals.has(selected):
		for option in world.route_options(selected):
			if option.destination == destination:
				for r in option.edges: preview[r.edge] = true
	var occupancy := world.occupancy()
	_mark("state")
	var lines := {}
	# Beyond 36 km across, every track of a line is the same pixels and no route is
	# shown, so the line is drawn once from its centre line and only the tracks with
	# something to say (occupied, or in a proposed route) are drawn on their own.
	var trunk := span > 36000.0
	var wanted: Array = []
	if not trunk: wanted = _near(_edge_cells, _medges.keys())
	else:
		for line: PackedVector2Array in (_trunk if span < 420000.0 else _outline): draw_polyline(_view * line, RAIL.lightened(.18), 2.6, true)
		wanted = preview.keys() + (occupancy.keys() if show_blocks else [])
	for id in wanted:
		if not _medges.has(id) or not _visible_edge(id): continue
		var points: PackedVector2Array = _view * _shape(id)
		if points.size() < 2 or points[0].distance_to(points[-1]) < .01: continue
		lines[id] = points
	_mark("shapes")
	for id in lines:
		if preview.has(id): draw_polyline(lines[id], Color("#445568"), 12 if wide else 9, true)
	if show_blocks:
		for id in lines:
			if occupancy.has(id): draw_polyline(lines[id], Color("#683b3e"), 8 if wide else 6, true)
	if wide and span < 8500:
		for id in lines:
			if "_P" in id: _draw_platform(id)
	# Routes set are worth showing where a route can be told from the next one;
	# at the scale of the whole railway the line is simply the line.
	var routes := not trunk
	if routes:
		for id in lines:
			if not reserved.has(id): draw_polyline(lines[id], RAIL, 2.0 if wide else 2.6, true)
		for id in lines:
			if reserved.has(id): draw_polyline(lines[id], MINT.darkened(.22), 4.5 if wide else 3.6, true)
	if wide and span < 5200:
		for id in lines:
			if platform_road(id): _road_label(id, id.get_slice("_P", 1).insert(0, "P"))
			elif world.depots.has(id) and span < 3200: _road_label(id, str(world.depots[id].name).get_slice(" · ", 1))
	var frame := Rect2(Vector2(8, 8), size - Vector2(16, 44))
	_mark("tracks")
	if span < 10000:
		for id in _near(_switch_cells, world.graph.switches.keys()):
			var node: Dictionary = world.graph.nodes[id]
			var p := _p(node.get("chainage", node.pos.x), node.get("lateral", node.pos.z))
			if not Rect2(Vector2.ZERO, size).has_point(p): continue
			# Held by a route, or with a train on one of its legs. (Asking the railway about
			# each set of points walks every route each time: 20 ms a redraw at a junction.)
			var held: bool = locked.has(id)
			if not held:
				for leg in node.edges:
					if occupancy.has(leg):
						held = true
						break
			draw_colored_polygon(PackedVector2Array([p + Vector2(-3.5, 0), p + Vector2(0, -3.5), p + Vector2(3.5, 0), p + Vector2(0, 3.5)]), AMBER if held else RAIL)
			if span < 1600: _text(p + Vector2(6, 14), id, RAIL, 10)
	_mark("points")
	if _signals_counted != world.signals.size():
		_signals_counted = world.signals.size()
		_signals_on.clear()
		for sid in world.signals:
			var on: String = world.signals[sid].edge
			if not _signals_on.has(on): _signals_on[on] = []
			_signals_on[on].append(sid)
	var lamps: Array = []
	if span <= 18000:
		for id in lines: lamps.append_array(_signals_on.get(id, []))
	for sid in [selected, destination]:
		if world.signals.has(sid) and not sid in lamps: lamps.append(sid)
	for sid in lamps:
		if span > 18000 and sid != selected and sid != destination: continue
		if span > 7000 and sid in world.automatic_signals and sid != selected: continue
		var sig: Dictionary = world.signals[sid]
		if not _medges.has(sig.edge) or not _visible_edge(sig.edge): continue
		var f: float = sig.s / world.graph.edges[sig.edge].length
		var p := _edge_p(sig.edge, f)
		var along := _shown(_heading(sig.edge, f, sig.dir))
		var left := Vector2(along.y, -along.x)      # signals stand to the left of the line they govern
		# Between its own track and the next: half the drawn spacing of five-metre track centres.
		var lamp := p + left * (clampf(_lateral_px() * 2.4, 5.0, 9.0) if wide else 10.0)
		if not frame.has_point(lamp): continue
		var color: Color = [RED, AMBER, MINT][world.aspect(sid)]
		var chosen: bool = sid == selected or sid == destination
		draw_circle(lamp, 4.6, PAPER)
		draw_circle(lamp, 3.4 if wide else 4.2, color)
		if span < 2200 or chosen:
			draw_line(lamp + along * 6.0 + left * 2.6, lamp + along * 9.5, color, 1.5, true)
			draw_line(lamp + along * 6.0 - left * 2.6, lamp + along * 9.5, color, 1.5, true)
		if chosen: draw_arc(lamp, 9, 0, TAU, 24, TEXT, 2, true)
		if span < 2200 or sid == selected:
			var caption: String = sid.get_slice("-", 1) if platform_road(sig.edge) else sid
			var at := lamp + left * 9.0
			_text(Vector2(at.x - (_width(caption, 11) if left.x < 0 else 0.0), at.y + 4), caption, color, 11)
		_hits.append({key = "signal:" + sid, kind = "signal", id = sid, rect = Rect2(lamp - Vector2(11, 11), Vector2(22, 22)), p = lamp})
	_mark("signals")
	if span <= 18000:
		for id in _near(_end_cells, world.graph.nodes.keys()):
			var node: Dictionary = world.graph.nodes[id]
			if node.edges.size() != 1: continue
			var s: float = node.get("chainage", node.pos.x)
			var p := _p(s, node.get("lateral", node.pos.z))
			if not frame.has_point(p): continue
			var across := _shown(_tangent(s)).orthogonal() * 7.0
			draw_line(p - across, p + across, TEXT, 3)
			var target: String = "BUFFER:" + id
			_hits.append({key = target, kind = "destination", id = target, rect = Rect2(p - Vector2(12, 12), Vector2(24, 24)), p = p})
	_mark("ends")
	var label_requests: Array = []
	for t: Train in world.active_trains():
		var intervals := Footprint.intervals(world.graph, t)
		last_footprints[t.id] = intervals
		var highlighted: bool = t.id == inspected_train
		var own: bool = t.id == player_train
		var train_color: Color = YOUR if own else AMBER
		var seen := false
		for interval in intervals:
			if not _medges.has(interval.edge) or not _visible_edge(interval.edge): continue
			seen = true
			_line_segment(interval.edge, interval.from_s, interval.to_s, 12 if highlighted else 9, TEXT if highlighted else train_color.darkened(.3))
			var points := _line_segment(interval.edge, interval.from_s, interval.to_s, 7, train_color)
			if points.is_empty(): continue
			var box := Rect2(points[0], Vector2.ZERO)
			for p in points: box = box.expand(p)
			_hits.append({key = "train:" + t.id, kind = "train", id = t.id, rect = box.grow(8), p = box.get_center()})
			if span < 3500:
				var lo := minf(interval.from_s, interval.to_s)
				var hi := maxf(interval.from_s, interval.to_s)
				var length: float = world.graph.edges[interval.edge].length
				for s in range(ceili(lo / 24) * 24, int(hi), 24):
					var p := _edge_p(interval.edge, float(s) / length)
					var across := _shown(_heading(interval.edge, float(s) / length, 1)).orthogonal() * 3.5
					draw_line(p - across, p + across, PAPER, 1.5)
		var edge: String = t.path[0].edge
		if not seen or not _medges.has(edge): continue
		var at_head: float = t.head_s / world.graph.edges[edge].length
		var head := _edge_p(edge, at_head)
		if not Rect2(Vector2.ZERO, size).has_point(head): continue
		var along := _shown(_heading(edge, at_head, t.path[0].dir))
		var across := along.orthogonal()
		var arrow := 1.0 if span <= 45000 or own or highlighted else .62
		draw_colored_polygon(PackedVector2Array([head + along * 8.0 * arrow, head + across * 5.5 * arrow - along * 2.0 * arrow, head - across * 5.5 * arrow - along * 2.0 * arrow]), TEXT if highlighted else train_color.lightened(.25))
		var caption: String = ("YOU · " if own else "") + t.id
		var detail: String = "%d m · %d km/h" % [roundi(t.length), roundi(t.speed * 3.6)] if span < 3000 else ""
		var width := maxf(_width(caption, 14, 600), _width(detail, 11)) + 18
		if span > 45000 and not own and not highlighted: continue
		label_requests.append({id = t.id, head = head, dir = 1 if along.y < 0 else -1, priority = 2 if own else (1 if highlighted else 0), size = Vector2(width, 47 if not detail.is_empty() else 26), caption = caption, detail = detail, color = train_color, highlighted = highlighted})
	_mark("trains")
	last_labels = preload("res://game/dispatch_labels.gd").arrange(label_requests, frame)
	hidden_labels = label_requests.size() - last_labels.size()
	# A train's tag is the live thing: a station's name gives way to it, not the other way round.
	_draw_stations(last_labels.map(func(entry): return entry.rect.grow(2)))
	for entry in last_labels:
		var rect: Rect2 = entry.rect
		draw_line(entry.head, entry.head.clamp(rect.position, rect.end), entry.color.darkened(.40), 1, true)
	for entry in last_labels:
		var rect: Rect2 = entry.rect
		var tag := _tag_style(entry.highlighted)
		tag.border_color = entry.color
		draw_style_box(tag, rect)
		draw_string(Look.font(600), rect.position + Vector2(9, 18), entry.caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, entry.color)
		if not entry.detail.is_empty(): _text(rect.position + Vector2(9, 37), entry.detail, entry.color, 11)
		_hits.append({key = "train:" + entry.id, kind = "train", role = "label", id = entry.id, rect = rect, p = rect.get_center()})
	_mark("names")
	_draw_furniture()
	_mark("furniture")
	if show_centre_mark and geographic:
		var middle := size * .5
		draw_line(middle - Vector2(9, 0), middle + Vector2(9, 0), Look.MUTED, 1.5, true)
		draw_line(middle - Vector2(0, 9), middle + Vector2(0, 9), Look.MUTED, 1.5, true)
	if not marked_place.is_empty() and geographic and world.graph.edges.has(marked_place.edge):
		var p := _edge_p(marked_place.edge, float(marked_place.s) / world.graph.edges[marked_place.edge].length)
		draw_circle(p, 9.0, Color(Look.GOLD, .25))
		draw_arc(p, 9.0, 0, TAU, 28, Look.GOLD, 2.5, true)
		_text(p + Vector2(13, 5), "START HERE", Look.GOLD, 13)
	if has_focus():
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), MINT, false, 2)
		var tagged := false
		for hit in _hits:
			if hit.key == _focus_key and hit.get("role", "") == "label":
				draw_rect(hit.rect.grow(3), MINT, false, 2)
				tagged = true
		if not tagged:
			for hit in _hits:
				if hit.key != _focus_key: continue
				# A train's footprint on a curve is a long diagonal: a box round it says nothing.
				if hit.kind == "train": draw_arc(hit.p, 13, 0, TAU, 28, MINT, 2, true)
				else: draw_rect(hit.rect.grow(3), MINT, false, 2)
				break
	draw_ms = (Time.get_ticks_usec() - began) * .001

## The picture of the ground, laid under everything. It is drawn once for the whole
## view; beyond its edges its edge pixels carry on, which are sea to the west and
## south and flat land to the east, so there is no frame to see at any scale.
func _draw_relief(to_screen: Transform2D, ground: Rect2, strength: float = 1.0) -> void:
	if not _relief_sought:
		_relief_sought = true
		if ResourceLoader.exists(Relief.PICTURE): _relief = load(Relief.PICTURE)
	if _relief == null: return
	draw_set_transform_matrix(to_screen)
	draw_texture_rect_region(_relief, ground, Rect2((ground.position - Relief.ORIGIN) / Relief.METRES_PER_PIXEL, ground.size / Relief.METRES_PER_PIXEL), Color(1, 1, 1, strength))
	draw_set_transform_matrix(Transform2D.IDENTITY)

## The border between Kerala and Tamil Nadu, from the coast near Parassala to the Nilgiris
## (data/terrain/tamil_nadu.json, OpenStreetMap), broken, with each state named on its side
## of it: drawn with a line into Tamil Nadu's plain built, and only at the wide scales.
const BORDER := "res://data/terrain/tamil_nadu.json"
const BORDER_LINES := ["dindigul", "pollachi"]
static var _border: Array = []      # the border as stretches of points, read once
static var _border_read := false
func _draw_border() -> void:
	if span < 45000: return
	if not world.scenery.get("lines", []).any(func(line): return str(line.get("id", "")) in BORDER_LINES): return
	if not _border_read:
		_border_read = true
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(BORDER)) if FileAccess.file_exists(BORDER) else null
		if data is Dictionary: _border = border_stretches(data.get("rings", []))
	var colour := Color(Look.TEXT, .26)
	for stretch: PackedVector2Array in _border:
		var on_screen := _view * stretch
		# Dashes of 7 pixels, one after the other along the whole stretch.
		var dashes := PackedVector2Array()
		var walked := 0.0
		for i in range(1, on_screen.size()):
			var a := on_screen[i - 1]; var b := on_screen[i]
			var length := a.distance_to(b)
			if not (_seen.has_point(stretch[i - 1]) or _seen.has_point(stretch[i])): walked += length; continue
			var t := 0.0
			while t < length:
				var left := 7.0 - fposmod(walked + t, 7.0)
				var to := minf(length, t + left)
				if int((walked + t) / 7.0) % 2 == 0: dashes.append(a.lerp(b, t / length)); dashes.append(a.lerp(b, to / length))
				t = to + .001
			walked += length
		if dashes.size() >= 2: draw_multiline(dashes, colour, 1.2, true)
	for name: Array in [["KERALA", Vector2(66000, 78000)], ["TAMIL NADU", Vector2(136000, 78000)], ["KERALA", Vector2(28000, -118000)], ["TAMIL NADU", Vector2(104000, -100000)]]:
		var p := _view * (name[1] as Vector2)
		if span > 90000 and Rect2(Vector2(40, 30), size - Vector2(80, 80)).has_point(p):
			draw_string(Look.font(600, 100, false, 2), p - Vector2(_width(name[0], 12, 600) * .5, 0), name[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Look.TEXT, .34))

## The parts of Tamil Nadu's outline that are its border with Kerala (the rest is its coast
## and its borders to the north), a point every 400 m.
static func border_stretches(rings: Array) -> Array:
	var out := []
	for ring: Array in rings:
		var stretch := PackedVector2Array()
		for point: Array in ring:
			var p := Vector2(float(point[0]), float(point[1]))
			if p.x < 135000.0 and p.y > -175000.0 and p.y < 187500.0:
				if stretch.is_empty() or stretch[-1].distance_to(p) >= 400.0: stretch.append(p)
			else:
				if stretch.size() > 1: out.append(stretch)
				stretch = PackedVector2Array()
		if stretch.size() > 1: out.append(stretch)
	return out

## Water where the line bridges it. The crossing is where it really is and as long
## as the bridge; the reach either side is a symbol, not the river's true course.
func _draw_water() -> void:
	if span > 90000: return
	var clear := Color(WATER.r, WATER.g, WATER.b, 0.0)
	for bridge: Vector2 in _bridges:
		var middle := _world((bridge.x + bridge.y) * .5)
		if not _seen.has_point(middle): continue
		var a := _view * _world(bridge.x)
		var b := _view * _world(bridge.y)
		var length := a.distance_to(b)
		var across := _shown(_tangent((bridge.x + bridge.y) * .5)).orthogonal()
		var near := absf(_spread(10.0)) / _mpp + 3.0
		var reach := near + clampf(length * 1.2, 8.0, 64.0)
		if length < 3.0:
			draw_line((a + b) * .5 - across * reach * .6, (a + b) * .5 + across * reach * .6, WATER.lightened(.12), 2.0, true)
			continue
		# The water under the bridge, fading out a little way up and down stream.
		draw_colored_polygon(PackedVector2Array([a - across * near, b - across * near, b + across * near, a + across * near]), WATER)
		for way in [-1.0, 1.0]:
			draw_polygon(PackedVector2Array([a + across * near * way, b + across * near * way, b + across * reach * way, a + across * reach * way]), PackedColorArray([WATER, WATER, clear, clear]))

func _draw_platform(id: String) -> void:
	if not _edge_station.has(id): return
	var st: Dictionary = world.stations[_edge_station[id]]
	var detail: Dictionary = st.get("platform_details", {}).get(id, {})
	if detail.get("platform_width", 1) <= 0: return
	var held: Variant = _faces.get(id)
	if held == null or held.gen != _gen:
		var length: float = world.graph.edges[id].length
		var ends := preload("res://sim/berth_clearance.gd").platform_span(world, id)
		var made: Array = []
		for side in detail.get("platform_sides", [detail.get("platform_side", -1)]):
			var face := PackedVector2Array()
			var count := clampi(ceili(absf(ends.y - ends.x) / maxf(8.0, _mpp * 8.0)), 1, 80)
			for i in count + 1: face.append(_edge_world(id, lerpf(ends.x, ends.y, float(i) / count) / length, float(side) * 2.5))
			made.append(face)
		held = {gen = _gen, faces = made}
		_faces[id] = held
	for face: PackedVector2Array in held.faces: draw_polyline(_view * face, Color("#2c475b"), clampf(_lateral_px() * 2.4, 3.0, 7.0), true)

## A road's name, written along it with the line broken behind the letters.
func _road_label(id: String, caption: String) -> void:
	if caption.is_empty(): return
	var here := _edge_p(id, .5)
	if not Rect2(Vector2(20, 20), size - Vector2(40, 70)).has_point(here): return
	var angle := _shown(_heading(id, .5, 1)).angle()
	if absf(angle) > PI * .5: angle += PI     # keep the letters upright
	var extent := Vector2(_width(caption, 10, 600) + 8, 12)
	draw_set_transform(here, angle)
	draw_rect(Rect2(-extent * .5, extent), PAPER)
	draw_string(Look.font(600), Vector2(-extent.x * .5 + 4, 4), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, RAIL.lightened(.25))
	draw_set_transform(Vector2.ZERO, 0.0)

func _draw_stations(avoid: Array = []) -> void:
	var wide := _k > 0.0
	if _order_focus != focus_index or _order.size() != world.stations.size():
		_order_focus = focus_index
		_order = range(world.stations.size())
		_order.sort_custom(func(a, b):
			var ka: int = (0 if a == focus_index else (1 if world.stations[a].code in KEY_STATIONS else (2 if world.stations[a].get("major", true) else 3)))
			var kb: int = (0 if b == focus_index else (1 if world.stations[b].code in KEY_STATIONS else (2 if world.stations[b].get("major", true) else 3)))
			return ka < kb if ka != kb else a < b)
	var taken: Array = avoid.duplicate()
	for index: int in _order:
		var st: Dictionary = world.stations[index]
		var s: float = st.get("s", st.origin.x)
		var here := _world(s)
		if not _seen.has_point(here): continue
		var key_station: bool = st.code in KEY_STATIONS
		var major: bool = st.get("major", true)
		if span > 22000 and not major and not key_station and index != focus_index:
			# The smaller stations are still there: a dot on the line, unnamed at this scale.
			if span <= 170000: draw_circle(_view * here, 1.9, RAIL.lightened(.35))
			continue
		var caption: String = st.name
		if span > 18000: caption = caption.replace(" Junction", " Jn")
		var font_size := 15 if (major or span < 18000) else 13
		var weight := 600 if major else 500
		# Coast stations are named to seaward, the inland line's to landward.
		var normal := _shown(_trend(s).orthogonal() * -1.0)   # the side of greater offset, on screen
		var seaward := _shown(Vector2(-1, 0)) * (-1.0 if Frames.on_line(_frames, s) else 1.0)
		var side_sign := 1.0 if normal.dot(seaward) >= 0 else -1.0
		var reach: Vector2 = _reach.get(index, Vector2.ZERO)
		var inventory := ""
		var extent := Vector2(_width(caption, font_size, weight), 20)
		if span < 18000:
			var faces := preload("res://sim/platform_faces.gd").entries(st).size()
			inventory = "%s · %d platform%s · %d tracks" % [st.get("display_code", st.code), faces, "" if faces == 1 else "s", st.get("platform_tracks", []).size()]
			if not st.get("passenger_open", true): inventory += " · closed"
			extent = Vector2(maxf(extent.x, _width(inventory, 11)), 36)
		var spot := _view * here
		var rim := Vector2.ZERO
		var out := Vector2.ZERO
		var rect := Rect2()
		var clear := false
		# On its own side of the line; at map scale on the other where that side is taken.
		for side: float in ([side_sign] if wide else [side_sign, -side_sign]):
			rim = _view * _world(s, _spread_at(s, (reach.y if side > 0 else reach.x) + side * 4.0))
			out = normal * side
			var anchor := rim + out * (16.0 if wide else 11.0)
			var corner := Vector2(anchor.x - extent.x if out.x < -.25 else (anchor.x if out.x > .25 else anchor.x - extent.x * .5), anchor.y - (extent.y * .5 if absf(out.x) > .25 else (extent.y if out.y < 0 else 0.0)))
			corner = corner.clamp(Vector2(8, 8), (size - extent - Vector2(8, 44)).max(Vector2(8, 8)))
			rect = Rect2(corner, extent)
			clear = not taken.any(func(other: Rect2): return other.intersects(rect.grow(3)))
			if clear: break
		# A principal station between others so close that both sides are taken (Pollachi, Guruvayur): any way it has room.
		if not clear and not wide and (key_station or index == focus_index):
			for way: Vector2 in [Vector2(0, -1), Vector2(0, 1), Vector2(.7, -.7), Vector2(-.7, -.7), Vector2(.7, .7), Vector2(-.7, .7)]:
				var anchor := spot + way * 13.0
				var corner := Vector2(anchor.x + (way.x * .714 - .5) * extent.x, anchor.y + (way.y * .5 - .5) * extent.y) if way.x != 0.0 else Vector2(anchor.x - extent.x * .5, anchor.y - (extent.y if way.y < 0.0 else 0.0))
				var other := Rect2(corner, extent)
				if not Rect2(Vector2(8, 8), size - Vector2(16, 52)).encloses(other) or taken.any(func(o: Rect2): return o.intersects(other.grow(3))): continue
				rect = other; out = Vector2.ZERO; clear = true
				break
		if not wide:
			# At map scale a station is a ring on the line, a larger one for the principal stations.
			if span > 100000 and not key_station and index != focus_index and not clear: continue
			draw_circle(spot, 4.6 if key_station else 3.4, PAPER)
			draw_arc(spot, 4.6 if key_station else 3.4, 0, TAU, 20, TEXT if key_station else RAIL.lightened(.3), 1.6, true)
		if not clear: continue
		taken.append(rect)
		if wide: draw_line(rim + out * 3.0, rim + out * 11.0, Color("#2f4a5d"), 1.0, true)
		var colour := AMBER if index == focus_index else (TEXT if (major or wide) else RAIL.lightened(.45))
		var x := rect.position.x + (extent.x - _width(caption, font_size, weight) if out.x < -.25 else 0.0)
		draw_string_outline(Look.font(weight), Vector2(x, rect.position.y + 15), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, PAPER)
		draw_string(Look.font(weight), Vector2(x, rect.position.y + 15), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
		if not inventory.is_empty():
			var ix := rect.position.x + (extent.x - _width(inventory, 11) if out.x < -.25 else 0.0)
			_text(Vector2(ix, rect.position.y + 31), inventory, RAIL.lightened(.15), 11)
		_hits.append({key = "station:" + str(index), kind = "station", id = str(index), rect = rect, p = rect.get_center()})

## Scale bar, north point, the legend, and the locator showing where on the railway this is.
func _draw_furniture() -> void:
	var length := _nice(120.0 * _mpp)
	var bar := length / _mpp
	var base := Vector2(14, size.y - 16)
	var measure := "%d km" % roundi(length / 1000.0) if length >= 1000.0 else "%d m" % roundi(length)
	var legend := ("Turned to run with the line" if turned else "North up") + "  ·  true alignment" + ("  ·  tracks spread to stay readable" if _k > 1.05 else ("" if _k > 0.0 else "  ·  zoom in for station tracks"))
	if hidden_labels > 0: legend += "  ·  +%d tags: zoom in" % hidden_labels
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, .86)
	plate.set_corner_radius_all(5)
	draw_style_box(plate, Rect2(Vector2(6, size.y - 31), Vector2(bar + 8 + _width(measure, 12) + 16 + _width(legend, 11) + 22, 25)))
	draw_line(base, base + Vector2(bar, 0), TEXT, 1.5)
	for x in [0.0, bar]: draw_line(base + Vector2(x, -5), base + Vector2(x, 0), TEXT, 1.5)
	_text(base + Vector2(bar + 8, 4), measure, TEXT, 12)
	_text(base + Vector2(bar + 8 + _width(measure, 12) + 16, 4), legend, RAIL.lightened(.15), 11)
	var north := Vector2(size.x - 30, 34)
	var needle := PackedVector2Array([Vector2(0, -13), Vector2(5.5, 4), Vector2(0, 0.5), Vector2(-5.5, 4)])
	for i in needle.size(): needle[i] = north + needle[i].rotated(_turn)
	draw_colored_polygon(needle, TEXT)
	draw_string(Look.font(600), north + Vector2(0, -24).rotated(_turn) + Vector2(-4.5, 4.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RAIL.lightened(.3))
	_mini = Rect2()
	if span > _fit_span() * .7: return
	var tall := clampf(size.y * .36, 110.0, 210.0)
	var broad := clampf(tall * _bounds.size.x / _bounds.size.y, 70.0, 170.0)
	_mini = Rect2(Vector2(size.x - broad - 12, size.y - tall - 40), Vector2(broad, tall))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#0d1823e8")
	panel.border_color = Color("#22384a")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	draw_style_box(panel, _mini)
	var scale_by := minf((broad - 14) / _bounds.size.x, (tall - 14) / _bounds.size.y)
	_mini_view = Transform2D(0.0, Vector2(scale_by, scale_by), 0.0, _mini.get_center() - _bounds.get_center() * scale_by)
	var inner := _mini.grow(-2)
	var back_mini := _mini_view.affine_inverse()
	_draw_relief(_mini_view, Rect2(back_mini * inner.position, inner.size / scale_by))
	for line: PackedVector2Array in _outline: draw_polyline(_mini_view * line, RAIL.lightened(.2), 1.4, true)
	for t: Train in world.active_trains():
		if t.id == player_train or not _medges.has(t.path[0].edge): continue
		draw_circle(_mini_view * _world(_s(t.path[0].edge, t.head_s)), 1.4, AMBER.darkened(.15))
	if world.trains.has(player_train) and _medges.has(world.trains[player_train].path[0].edge):
		var own: Train = world.trains[player_train]
		draw_circle(_mini_view * _world(_s(own.path[0].edge, own.head_s)), 3.2, YOUR)
	# The view's own outline on the locator, which stays north up.
	var back := _view.affine_inverse()
	var corners := PackedVector2Array()
	for corner in [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]: corners.append((_mini_view * (back * corner)).clamp(_mini.position + Vector2(2, 2), _mini.end - Vector2(2, 2)))
	if corners[0].distance_to(corners[2]) < 7.0 or Geometry2D.triangulate_polygon(corners).is_empty():
		var spot := (_mini_view * centre).clamp(_mini.position + Vector2(5, 5), _mini.end - Vector2(5, 5))
		corners = PackedVector2Array([spot + Vector2(-3, -3), spot + Vector2(3, -3), spot + Vector2(3, 3), spot + Vector2(-3, 3)])
	draw_colored_polygon(corners, Color(MINT.r, MINT.g, MINT.b, .16))
	corners.append(corners[0])
	draw_polyline(corners, MINT, 1.2, true)
