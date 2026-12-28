extends RefCounted
## The bridges that carry the railway, as Indian Railways builds them (docs/real-bridges.md, docs/rail-bridges.md).
## Each running line has a bridge of its own: a concrete trough that holds the ballast, on steel plate girders,
## prestressed concrete girders, a box girder or a solid slab, or between Warren trusses; on masonry piers with
## cutwaters, round columns, portals, cylinders, hammerheads or wall piers; and at its ends an abutment with a
## bed block. Types: data/terrain/bridge_types.json, and MORE below for the lines that file does not know.
## Where each pier stands, how deep the girders may be and which way the piers are turned: rail_bridge_works.gd.
const Deck := preload("res://game/geographic_bridge_deck.gd")
const Dress := preload("res://game/crossing_dressing_bridges.gd")
const Mass := preload("res://game/rail_bridge_mass.gd")
const Works := preload("res://game/rail_bridge_works.gd")
## The track point is the ballast's bed: 2.1 m to each side, 0.24 m deep.
const RAIL_TO_DECK := .05   # truss: track point to the top of its floor
const BALLAST_DEPTH := .02  # track point to the trough's floor
const TROUGH := .30         # the trough's slab
const WALL_IN := 2.15       # the ballast's retaining wall, inside and outside
const HALF := 2.42
const WALL_TOP := .27
# (two tracks nearer than Works.limit() lie on one deck, their ballast goes across; others have their own)
const WALK := 3.32          # the railing's line; the footway lies between it and the ballast wall
const BEARING := .22        # between the girders and the pier's bed block
const LEAST := .8           # m of girder at least, however low the bridge
const SHORT := 15.0         # m: a shorter bridge is one solid slab

## What the lines without researched types have (a guess after their age and gauge; docs/rail-bridges.md).
const OLD := {deck = "plate_girder", span_m = 18.3, pier = "masonry", paint = "grey"}
const NEW := {deck = "psc_girder", span_m = 20.0, pier = "wall"}
const MORE := [
	[1200000.0, 1400000.0, {default = OLD}],                                    # Nilambur branch, 1927
	[1600000.0, 1800000.0, {default = {deck = "psc_girder", span_m = 18.3, pier = "twin_column"}}], # Guruvayur branch, 1994
	[2000000.0, 2200000.0, {default = OLD}],                                    # Shoranur's chord
	[4400000.0, 4480000.0, {U = {deck = "psc_girder", span_m = 18.3, pier = "wall"}, D = {deck = "psc_box", span_m = 24.4, pier = "hammerhead"}, default = {deck = "psc_girder", span_m = 18.3, pier = "wall"}}], # Nagercoil-Tirunelveli, 1981, doubled in the 2020s
	[4480000.0, 5800000.0, {U = OLD, D = NEW, default = OLD}],                  # Tirunelveli-Madurai-Dindigul, 1875, doubled since
	[5800000.0, 8000000.0, {U = OLD, D = NEW, default = OLD}],                  # the stubs at Dindigul, Madurai and Tirunelveli
	[8000000.0, 8400000.0, {default = OLD}],                                    # Palakkad-Pollachi-Dindigul, 1898-1932
	[8400000.0, 8800000.0, {default = {deck = "psc_girder", span_m = 18.3, pier = "hammerhead"}}], # Podanur-Pollachi, rebuilt 2017
]
const SLAB := {deck = "slab", span_m = 12.0, pier = "wall"}
## Small openings of the old lines: segmental arches of dressed stone, four or five metres each.
const ARCH := {deck = "arch", span_m = 5.0, pier = "arch"}
const ARCH_RISE := 1.15     # m from the springing to the crown, at most
const ARCH_PIER := .55      # half the thickness of a pier between two arches

## The type of this road's bridge.
static func spec(span: Dictionary, eid: String, layout = null) -> Dictionary:
	var length := float(span.get("end", 100.0)) - float(span.get("start", 0.0))
	var tracks: Dictionary = span.get("style", {}).get("tracks", {})
	if tracks.is_empty():
		tracks = {U = OLD, D = NEW, default = OLD}
		for row: Array in MORE:
			if float(span.start) >= row[0] and float(span.start) < row[1]: tracks = row[2]
	var type: Dictionary = tracks.get(lane(eid, layout), tracks.get("default", OLD))
	if length < SHORT and not span.has("style"): return ARCH if type.pier == "masonry" and Works.row(span).has("arch") else SLAB
	return type

## D (down), U (up) or M (single line) from a running-line edge id such as
## SRR_VTK_D2, TUVR_VAY_M0 or KRKD_SRR_U3_C1; a station ladder (FK_XLD0, FK_XRU1) by its
## line letter; a platform road by its station's own record of the line it serves (Feroke
## and Piravom Road stand on their bridges); "" otherwise.
static func lane(eid: String, layout = null) -> String:
	var parts := eid.split("_")
	for i in range(parts.size() - 1, -1, -1):
		var p: String = parts[i]
		if p.length() >= 2 and p[0] in ["D", "U", "M"] and p.substr(1).is_valid_int():return p[0]
		if p.length() >= 4 and p[0] == "X" and p[1] in ["L", "R"] and p[2] in ["D", "U"] and p.substr(3).is_valid_int():return p[2]
	if layout != null:
		var code := eid.get_slice("_", 0)
		for st in layout.stations:
			if st.code == code:
				var line: String = str(st.get("platform_details", {}).get(eid, {}).get("lane", ""))
				return line if line in ["D", "U", "M"] else ""
	return ""

## The girders' depth: what such spans really have, or less where the water or a road below leaves no room (fitted()).
static func depth(s: Dictionary) -> float:
	if s.has("fit_depth"):return float(s.fit_depth)
	var span: float = float(s.get("span_m", 24.4))
	match s.deck:
		"plate_girder":return clampf(span / 11.3, 1.2, 2.8)
		"through_truss":return .9
		"psc_box":return clampf(span / 12.0, 1.6, 2.8)
		"slab":return clampf(span / 14.0, .5, .9)
		"arch":return .5
		_:return clampf(span / 11.6, 1.4, 2.7)

## Height below the rail top of the underside of the superstructure.
static func underside(s: Dictionary) -> float:
	if s.deck == "through_truss":return RAIL_TO_DECK + depth(s)
	return BALLAST_DEPTH + TROUGH + depth(s)

static func paint(s: Dictionary) -> Color:
	return {blue = Mass.BLUE, oxide = Mass.OXIDE, dull = Mass.DULL}.get(s.get("paint", "grey"), Mass.GREY)

static func stone(s: Dictionary) -> Color:
	return Mass.STONE if s.get("pier", "") in ["masonry", "cylinder_pair"] else Mass.CONCRETE

## The type with its real span and the depth there is room for.
static func fitted(s: Dictionary, _graph: TrackGraph, _geo, _eid: String, interval: Dictionary) -> Dictionary:
	if s.is_empty():return s
	var out := s.duplicate(); var span: Dictionary = interval.span
	var length := float(span.end) - float(span.start)
	var row: Dictionary = Works.row(span)
	# The girders of the lines nobody researched: each bridge in a paint of its own.
	if not span.has("style") or str(span.style.get("source", "")).begins_with("section:"): out.paint = ["grey", "oxide", "dull", "grey"][absi(roundi(float(span.start) / 7.0)) % 4] if s.get("paint", "grey") == "grey" else s.paint
	out.span_m = float(row.get("longest", length / maxf(1.0, roundf(length / float(s.get("span_m", 24.4))))))
	if s.deck == "through_truss":return out
	var room: float = float(row.get("room", 99.0))
	var water = Works.water(span)
	if row.is_empty() and water != null: room = float(span.get("rail", INF)) - float(water) - .4
	if s.deck == "arch": return out
	out.fit_depth = clampf(room - BALLAST_DEPTH - TROUGH, LEAST if s.deck != "slab" else .45, depth(out))
	return out

## Edge metres per chainage metre.
static func _scale(graph: TrackGraph, eid: String) -> float:
	var e: Dictionary = graph.edges[eid]
	return absf(e.length / (e.chainage_end - e.chainage_start))

## Point on the road at s, offset sideways and vertically (local coordinates).
static func at(graph: TrackGraph, eid: String, s: float, origin: Vector3, lateral: float, up: float) -> Vector3:
	return graph.position_relative(eid, s, origin) + Deck.side(graph, eid, s) * lateral + Vector3.UP * up

## The piers' places on this road between two of its metres (they stand on the bridge's own chainages, the same for
## every road, moved a little where the piers are turned to the river).
static func joints(graph: TrackGraph, eid: String, span: Dictionary, s: Dictionary, lo: float, hi: float) -> Array[float]:
	var e: Dictionary = graph.edges[eid]; var scale: float = e.length / (e.chainage_end - e.chainage_start)
	var row: Dictionary = Works.row(span); var places: Array = row.get("joints", [])
	if row.is_empty():
		var length := float(span.end) - float(span.start); var n := roundi(length / float(s.span_m))
		for k in range(1, n): places.append(float(span.start) + length * k / n)
	var out: Array[float] = []
	for c: float in places:
		var at_s: float = (c - e.chainage_start) * scale
		if row.has("turn"): at_s += Works.offset(row, graph.position(eid, clampf(at_s, 0.0, e.length))) * tan(float(row.turn)) * signf(scale)
		if at_s > lo + .3 and at_s < hi - .3: out.append(at_s)
	out.sort()
	return out

## The other roads on this bridge, for how near each comes.
static func beside(graph: TrackGraph, layout, eid: String, span: Dictionary) -> Array:
	var found := {}
	for key in range(floori(float(span.start) / 250.0), floori(float(span.end) / 250.0) + 1):
		for road: String in layout.bins.get(key, []):
			var e: Dictionary = graph.edges[road]
			if road != eid and e.chainage_start < span.end and e.chainage_end > span.start: found[road] = true
	return found.keys()

## A place of the deck: {p, r, s, left, right, gap: [m, m]}: how far it reaches to each side (HALF, or halfway to
## the next road), and how far off the next road is there.
static func frame(graph: TrackGraph, eid: String, s: float, origin: Vector3, others: Array, row: Dictionary = {}) -> Dictionary:
	var e: Dictionary = graph.edges[eid]; var p := graph.position_relative(eid, s, origin); var r := Deck.side(graph, eid, s)
	var out := {p = p, r = r, s = s, left = HALF, right = HALF, gap = [99.0, 99.0], join = [Works.limit(row, eid, 0), Works.limit(row, eid, 1)]}
	var c := lerpf(e.chainage_start, e.chainage_end, s / e.length)
	for road: String in others:
		var o: Dictionary = graph.edges[road]
		if c < o.chainage_start or c > o.chainage_end: continue
		# (where one road ends and this one goes on from there, there is no neighbour)
		if absf(c - o.chainage_end) < .02 and absf(c - e.chainage_start) < .02 or absf(c - o.chainage_start) < .02 and absf(c - e.chainage_end) < .02: continue
		var d := (graph.position_relative(road, (c - o.chainage_start) / (o.chainage_end - o.chainage_start) * o.length, origin) - p).dot(r.normalized())
		if absf(d) < .04:
			if road < eid: out.left = 0.0; out.right = 0.0
			continue
		var k := 1 if d > 0.0 else 0
		out.gap[k] = minf(out.gap[k], absf(d))
	for k in 2:
		var name := "left" if k == 0 else "right"
		if float(out[name]) > 0.0 and out.gap[k] < out.join[k]: out[name] = out.gap[k] * .5
	return out

static func draw(batch, graph: TrackGraph, geo, layout, eid: String, interval: Dictionary, origin: Vector3) -> void:
	var span: Dictionary = interval.span
	var s := fitted(spec(span, eid, layout), graph, geo, eid, interval); s.afloat = Works.afloat(eid)
	var edge: Dictionary = graph.edges[eid]
	var others := beside(graph, layout, eid, span); var row: Dictionary = Works.row(span)
	var piers := joints(graph, eid, span, s, interval.start, interval.end)
	var real := Dress.ends(graph, eid, span)
	var cuts: Array[float] = [interval.start]; cuts.append_array(piers); cuts.append(interval.end)
	# The trough: its frames at every joint and no more than six metres apart.
	var frames := []
	for k in range(1, cuts.size()):
		var n := maxi(1, ceili((cuts[k] - cuts[k - 1]) / 6.0))
		for i in n + (1 if k == cuts.size() - 1 else 0): frames.append(frame(graph, eid, lerpf(cuts[k - 1], cuts[k], float(i) / n), origin, others, row))
	if frames.all(func(f: Dictionary) -> bool: return f.left + f.right < .3): return
	if s.deck == "through_truss": _through_truss(batch, graph, eid, interval, origin, s, piers)
	else:
		Mass.sweep(batch, frames, frames.map(func(f: Dictionary) -> PackedVector2Array: return trough(f.left, f.right, [f.gap[0] >= f.join[0], f.gap[1] >= f.join[1]])), Mass.CONCRETE, absf(interval.start - real.x) < .1, absf(interval.end - real.y) < .1)
		for k in range(1, cuts.size()):
			# (girders are straight from pier to pier; a chunk's border may cut one)
			var gap := .03 if s.deck != "arch" else 0.0
			var a := cuts[k - 1] + (gap if k > 1 else 0.0); var b := cuts[k] - (gap if k < cuts.size() - 1 else 0.0)
			if b - a < .4: continue
			var fa := frame(graph, eid, a, origin, others, row); var fb := frame(graph, eid, b, origin, others, row)
			match s.deck:
				"plate_girder": _plate_girders(batch, fa, fb, s, k > 1 or absf(a - real.x) < .1, k < cuts.size() - 1 or absf(b - real.y) < .1)
				"psc_box": _box_girder(batch, fa, fb, s)
				"slab": _slab(batch, fa, fb, s)
				"arch": _arch(batch, geo, fa, fb, s, k > 1, k < cuts.size() - 1, span, origin)
				_: _girders(batch, fa, fb, s)
		_footways(batch, graph, layout, eid, frames, origin, s)
	for j in piers: _pier(batch, geo, frame(graph, eid, j, origin, others, row), span, origin, s)
	for end: Array in [[real.x, interval.start, 1.0], [real.y, interval.end, -1.0]]:
		if absf(end[0] - end[1]) < .1: _seat(batch, geo, frame(graph, eid, end[0], origin, others, row), end[2], span, origin, s, absf(end[0] - real.x) < .1)
	if Dress.enabled():
		var step: float = float(s.span_m) * _scale(graph, eid)
		if s.deck != "through_truss":
			Dress.railings(batch, graph, layout, eid, interval, origin, WALK, BALLAST_DEPTH + .06, piers if s.deck not in ["slab", "arch"] else [], Mass.KIND, step)
			if s.deck == "plate_girder": Dress.ladders(batch, graph, eid, interval, origin, piers, -BALLAST_DEPTH - TROUGH, depth(s), Mass.KIND)
			if s.deck not in ["slab", "arch"]: Dress.cable_pipes(batch, graph, layout, eid, interval, origin, WALK, 0.0)
		Dress.guard_rails(batch, graph, eid, interval, origin)

## The ballast's trough, reaching `left` and `right`: without its wall on the side where the next road's trough begins.
static func trough(left: float, right: float, walls: Array = [true, true]) -> PackedVector2Array:
	var a := -BALLAST_DEPTH; var b := a - TROUGH; var out := PackedVector2Array()
	for side: Array in [[left, -1.0, walls[0]], [right, 1.0, walls[1]]]:
		var x: float = side[0]; var half := []
		if side[2] and x > HALF - .05: half = [Vector2(HALF, b), Vector2(HALF, WALL_TOP), Vector2(WALL_IN, WALL_TOP), Vector2(WALL_IN, a)]
		else: half = [Vector2(x, b), Vector2(x, a), Vector2(x, a), Vector2(x, a)]
		if side[1] < 0.0: half.reverse()
		for q: Vector2 in half: out.append(Vector2(q.x * side[1], q.y))
	# (left side from its inner corner out and down, then the right side's foot, out and up and in)
	return out

static func _mid(f: Dictionary, g: Dictionary, t: float) -> Dictionary:
	return {p = (f.p as Vector3).lerp(g.p, t), r = (f.r as Vector3).lerp(g.r, t).normalized()}

## Whether a girder `x` from the middle stands under this road's own deck.
static func _under(f: Dictionary, g: Dictionary, x: float) -> bool:
	return x < minf(f.right, g.right) + .02 and -x < minf(f.left, g.left) + .02

## Two riveted plate girders 1.9 m apart, their stiffeners, cross frames and lateral bracing.
static func _plate_girders(batch, f: Dictionary, g: Dictionary, s: Dictionary, first: bool, last: bool) -> void:
	var colour := paint(s); var d := depth(s); var top := -BALLAST_DEPTH - TROUGH; var foot := top - d
	var length: float = f.p.distance_to(g.p)
	var n := maxi(2, roundi(length / 1.45)); var has := [_under(f, g, -.95), _under(f, g, .95)]
	for k in 2:
		if not has[k]: continue
		var x := -.95 if k == 0 else .95
		Mass.sweep(batch, [f, g], [PackedVector2Array([Vector2(x - .25, foot), Vector2(x + .25, foot), Vector2(x + .25, foot + .075), Vector2(x + .03, foot + .075), Vector2(x + .03, top - .07), Vector2(x + .23, top - .07), Vector2(x + .23, top), Vector2(x - .23, top), Vector2(x - .23, top - .07), Vector2(x - .03, top - .07), Vector2(x - .03, foot + .075), Vector2(x - .25, foot + .075)])], colour)
		var out := signf(x)
		for i in n + 1:
			var at_end := i == 0 or i == n
			var h := _mid(f, g, clampf(float(i) / n, .12 / length, 1.0 - .12 / length))
			Mass.fin(batch, h, x + out * .03, x + out * (.24 if at_end else .17), foot + .075, top - .07, colour)
			if i % 2 == 0: Mass.fin(batch, h, x - out * .17, x - out * .03, foot + .075, top - .07, colour)
			if at_end and (first if i == 0 else last):
				# The bearing stiffeners stand in pairs over the bearing.
				Mass.fin(batch, _mid(f, g, clampf(float(i) / n, .5 / length, 1.0 - .5 / length)), x + out * .03, x + out * .24, foot + .075, top - .07, colour)
	if not (has[0] and has[1]): return
	var frames := maxi(1, roundi(length / 4.4))
	for i in frames + 1:
		var h := _mid(f, g, clampf(float(i) / frames, .3 / length, 1.0 - .3 / length))
		var a: Vector3 = h.p + h.r * -.9; var b: Vector3 = h.p + h.r * .9
		Mass.bar(batch, a + Vector3.UP * (top - .16), b + Vector3.UP * (foot + .16), .09, .09, colour)
		Mass.bar(batch, b + Vector3.UP * (top - .16), a + Vector3.UP * (foot + .16), .09, .09, colour)
		Mass.bar(batch, a + Vector3.UP * (foot + .13), b + Vector3.UP * (foot + .13), .1, .1, colour)
		if i == 0: continue
		var c := _mid(f, g, (i - 1.0) / frames)
		Mass.bar(batch, c.p + c.r * (-.9 if i % 2 == 0 else .9) + Vector3.UP * (foot + .1), h.p + h.r * (.9 if i % 2 == 0 else -.9) + Vector3.UP * (foot + .1), .1, .06, colour)

## Three prestressed girders with thick bottom bulbs, solid at their ends, joined by cross beams.
static func _girders(batch, f: Dictionary, g: Dictionary, s: Dictionary) -> void:
	var d := depth(s); var top := -BALLAST_DEPTH - TROUGH; var foot := top - d
	var length: float = f.p.distance_to(g.p); var solid := minf(1.5, length * .2)
	for x: float in [-1.6, 0.0, 1.6]:
		if not _under(f, g, x): continue
		var web := PackedVector2Array([Vector2(x - .36, foot), Vector2(x + .36, foot), Vector2(x + .36, foot + .26), Vector2(x + .13, foot + .48), Vector2(x + .13, top - .2), Vector2(x + .5, top - .06), Vector2(x + .5, top), Vector2(x - .5, top), Vector2(x - .5, top - .06), Vector2(x - .13, top - .2), Vector2(x - .13, foot + .48), Vector2(x - .36, foot + .26)])
		var end := PackedVector2Array([Vector2(x - .36, foot), Vector2(x + .36, foot), Vector2(x + .36, foot + .26), Vector2(x + .36, foot + .48), Vector2(x + .36, top - .2), Vector2(x + .5, top - .06), Vector2(x + .5, top), Vector2(x - .5, top), Vector2(x - .5, top - .06), Vector2(x - .36, top - .2), Vector2(x - .36, foot + .48), Vector2(x - .36, foot + .26)])
		var a := solid / length
		Mass.sweep(batch, [f, _mid(f, g, a), _mid(f, g, a + .5 / length), _mid(f, g, 1.0 - a - .5 / length), _mid(f, g, 1.0 - a), g], [end, end, web, web, end, end], Mass.CONCRETE)
	var left := maxf(-1.6, -minf(f.left, g.left)); var right := minf(1.6, minf(f.right, g.right))
	if right - left < .8: return
	for t: float in [.35 / length, .333, .667, 1.0 - .35 / length]:
		var h := _mid(f, g, t); var y := (top + foot + .3) * .5
		Mass.bar(batch, h.p + h.r * left + Vector3.UP * y, h.p + h.r * right + Vector3.UP * y, .3, top - foot - .3, Mass.CONCRETE)

## A box girder: the trough's slab leans out over a deep box with sloping sides.
static func _box_girder(batch, f: Dictionary, g: Dictionary, s: Dictionary) -> void:
	var d := depth(s); var top := -BALLAST_DEPTH - TROUGH; var foot := top - d
	var sections := []
	for h: Dictionary in [f, g]:
		var l: float = h.left; var r: float = h.right
		sections.append(PackedVector2Array([Vector2(-minf(1.3, l), foot), Vector2(minf(1.3, r), foot), Vector2(minf(1.55, r), top - .24), Vector2(minf(2.36, r), top), Vector2(-minf(2.36, l), top), Vector2(-minf(1.55, l), top - .24)]))
	Mass.sweep(batch, [f, g], sections, Mass.NEW_CONCRETE)

## One solid slab.
static func _slab(batch, f: Dictionary, g: Dictionary, s: Dictionary) -> void:
	var top := -BALLAST_DEPTH - TROUGH; var foot := top - depth(s); var sections := []
	for h: Dictionary in [f, g]:
		var l: float = h.left if h.gap[0] < h.join[0] else minf(2.3, h.left); var r: float = h.right if h.gap[1] < h.join[1] else minf(2.3, h.right)
		sections.append(PackedVector2Array([Vector2(-l, foot), Vector2(r, foot), Vector2(r, top), Vector2(-l, top)]))
	Mass.sweep(batch, [f, g], sections, Mass.CONCRETE)

## One arch between two joints: the barrel, its ring of dressed stones standing out a little, the wall over it.
static func _arch(batch, geo, f: Dictionary, g: Dictionary, s: Dictionary, from_pier: bool, to_pier: bool, span: Dictionary, origin: Vector3) -> void:
	var length: float = f.p.distance_to(g.p); var a := ARCH_PIER if from_pier else 0.0; var b := length - (ARCH_PIER if to_pier else 0.0)
	var h := (b - a) * .5; var rise := minf(ARCH_RISE, h * .7); var crown := -underside(s); var radius := (h * h + rise * rise) / (2.0 * rise)
	var u: Vector3 = (g.p - f.p) / length; var ring := .5; var line := []; var back := []; var n := 12; var roof: float = -BALLAST_DEPTH - TROUGH
	for i in n + 1:
		var t := (float(i) / n * 2.0 - 1.0) * asin(clampf(h / radius, 0.0, 1.0))
		line.append([(a + b) * .5 + sin(t) * radius, crown - radius + cos(t) * radius, t])
		back.append([(a + b) * .5 + sin(t) * (radius + ring), minf(crown - radius + cos(t) * (radius + ring), roof), t])
	var bed := _bed(geo, _mid(f, g, .5).p, origin, span, s); var foot: float = bed[1]
	var on := func(q: Array, x: float) -> Vector3:
		var m := _mid(f, g, q[0] / length); return m.p + m.r * x + Vector3.UP * q[1]
	var left: float = minf(f.left, g.left); var right: float = minf(f.right, g.right); var inner := func(t: float) -> Vector3: return -(u * sin(t) + Vector3.UP * cos(t))
	for i in n:
		var p: Array = line[i]; var q: Array = line[i + 1]; var down: Vector3 = inner.call((p[2] + q[2]) * .5)
		Mass.face(batch, [on.call(p, -left), on.call(q, -left), on.call(q, right), on.call(p, right)], down, Mass.STONE, f.p.y + crown, foot, bed[2], [inner.call(p[2]), inner.call(q[2]), inner.call(q[2]), inner.call(p[2])])
		for side: float in [-1.0, 1.0]:
			var x: float = -left if side < 0.0 else right
			if absf(x) < HALF - .05: continue
			var out: Vector3 = f.r.normalized() * side; var proud := x + .06 * side
			# The stones of the ring, every other one a shade lighter.
			Mass.face(batch, [on.call(p, proud), on.call(q, proud), on.call(back[i + 1], proud), on.call(back[i], proud)], out, RING if i % 2 == 0 else RING_DARK, f.p.y + roof, foot, bed[2])
			Mass.face(batch, [on.call(p, x), on.call(q, x), on.call(q, proud), on.call(p, proud)], down, RING, f.p.y + crown, foot, bed[2])
			Mass.face(batch, [on.call(p, x), on.call(q, x), on.call([q[0], roof], x), on.call([p[0], roof], x)], out, Mass.STONE, f.p.y + roof, foot, bed[2])
	# Over the piers the wall goes down to the springing.
	for end: Array in [[from_pier, 0.0, a], [to_pier, b, length]]:
		if not end[0]: continue
		for side: float in [-1.0, 1.0]:
			var x: float = -left if side < 0.0 else right
			if absf(x) < HALF - .05: continue
			Mass.face(batch, [on.call([end[1], line[0][1]], x), on.call([end[2], line[0][1]], x), on.call([end[2], roof], x), on.call([end[1], roof], x)], f.r.normalized() * side, Mass.STONE, f.p.y + roof, foot, bed[2])
const RING := Color(1.12, 1.08, 1.0, 0.0)
const RING_DARK := Color(.98, .92, .84, 0.0)

## The footways outside the ballast's walls, on brackets, where no other road is near.
static func _footways(batch, graph: TrackGraph, layout, eid: String, frames: Array, origin: Vector3, s: Dictionary) -> void:
	for sign_value: float in [-1.0, 1.0]:
		for k in range(1, frames.size()):
			var f: Dictionary = frames[k - 1]; var g: Dictionary = frames[k]
			var side := 1 if sign_value > 0.0 else 0
			if minf(f.right if side == 1 else f.left, g.right if side == 1 else g.left) < HALF - .05 or minf(f.gap[side], g.gap[side]) < f.join[side]: continue
			if not Deck.railing_clear(layout, f.p + f.r * WALK * sign_value, g.p + g.r * WALK * sign_value, origin, graph): continue
			var a := HALF * sign_value; var b := (WALK + .12) * sign_value
			Mass.sweep(batch, [f, g], [PackedVector2Array([Vector2(a, -.06), Vector2(b, -.06), Vector2(b, .06), Vector2(a, .06)])], Mass.CONCRETE)
			var n := maxi(1, roundi(f.p.distance_to(g.p) / 2.0))
			for i in n:
				var h := _mid(f, g, (i + .5) / n)
				Mass.bar(batch, h.p + h.r * a + Vector3.UP * -.30, h.p + h.r * (b - .08 * sign_value) + Vector3.UP * -.12, .12, .16, Mass.CONCRETE if s.deck != "plate_girder" else Mass.DARK)

## The ground under a place, and what a foot there stands in.
static func _bed(geo, p: Vector3, origin: Vector3, span: Dictionary, s: Dictionary = {}) -> Array:
	if s.get("afloat") != null: return [float(s.afloat) - 2.0 - origin.y, float(s.afloat) - origin.y, true]
	var ground: float = float(geo.ground_at(p.x + origin.x, p.z + origin.z)) - origin.y
	var water = Works.water(span)
	if water != null and float(water) - origin.y > ground: return [ground, float(water) - origin.y, true]
	return [ground, ground, false]

## A pier under the joint at `f`: the bed block with the girders' bearings, and the shaft.
static func _pier(batch, geo, f: Dictionary, span: Dictionary, origin: Vector3, s: Dictionary) -> void:
	if f.left + f.right < 1.2: return
	var right: Vector3 = f.r.normalized(); var row: Dictionary = Works.row(span)
	var turn := float(row.get("turn", 0.0))
	var basis := Basis(right, Vector3.UP, right.cross(Vector3.UP).normalized()).rotated(Vector3.UP, turn)
	var bed := _bed(geo, f.p, origin, span, s); var foot: float = bed[1]; var wet: bool = bed[2]
	var top: float = f.p.y - underside(s) - (BEARING if s.deck != "slab" else 0.0)
	var bottom: float = minf(bed[0] - 1.2, top - 1.0)
	# Out to the next road's own pier on a side where one stands close; else a little beyond the deck, with a nose.
	var reach := []; var free := []
	for k in 2:
		var near: bool = f.gap[k] < 7.6
		reach.append(f.gap[k] * .5 if near else (2.75 if s.deck != "through_truss" else 3.5)); free.append(not near)
	var middle := (float(reach[1]) - float(reach[0])) * .5; var across := (float(reach[0]) + float(reach[1])) * .5
	var at: Vector3 = f.p + basis.x * middle; at.y = 0.0
	if s.deck == "arch":
		# From the springing down, with a cutwater to each free side.
		var spring: float = f.p.y - underside(s) - minf(ARCH_RISE, (float(s.span_m) * .5 - ARCH_PIER) * .7)
		var wide_l: float = minf(reach[0], HALF); var wide_r: float = minf(reach[1], HALF); var mid: Vector3 = f.p + basis.x * (wide_r - wide_l) * .5; mid.y = 0.0
		var ring := Mass.plan((wide_l + wide_r) * .5, ARCH_PIER, .5 if free[0] else 0.0, .5 if free[1] else 0.0)
		Mass.loft(batch, mid, basis, [[ring, minf(bed[0] - 1.0, spring - .5)], [ring, spring]], Mass.STONE, foot, wet)
		return
	if s.deck != "slab": _bearings(batch, f, s, top, [-.5, .5])
	var tall := top - foot; var colour := stone(s)
	if wet:
		preload("res://game/weather_water_piers.gd").add(Vector2(at.x + origin.x, at.z + origin.z), Vector2(basis.z.x, basis.z.z).normalized(), across * 2.0, 2.2)
	match s.pier:
		"masonry":
			# Squared stone, a pointed cutwater at each free end, sides leaning in one in sixteen, a course standing out
			# under the bed block; in water its foot on a wider base.
			var thick := clampf(1.0 + tall * .02, 1.0, 1.35); var lean := (top - .55 - bottom) / 16.0
			var nl := thick * .95 if free[0] else 0.0; var nr := thick * .95 if free[1] else 0.0
			var ends := lean * .5
			Mass.loft(batch, at, basis, [[Mass.plan(across - .25 + ends, thick + lean, nl, nr), bottom], [Mass.plan(across - .25, thick, nl, nr), top - .95]], colour, foot, wet, false, false)
			Mass.loft(batch, at, basis, [[Mass.plan(across - .12, thick + .13, nl, nr), top - .95], [Mass.plan(across - .12, thick + .13, nl, nr), top - .6]], colour, foot, wet, false, true, true)
			Mass.block(batch, Vector3(at.x, top - .3, at.z), Vector3(across * 2.0 - .1, .6, thick * 2.0 + .1), basis, Mass.CONCRETE)
			if wet or tall > 5.0: Mass.loft(batch, at, basis, [[Mass.plan(across + .25 + ends, thick + lean + .35, nl, nr), bottom], [Mass.plan(across + .25 + ends, thick + lean + .35, nl, nr), foot + (.25 if wet else .35)]], colour, foot, wet)
		"twin_column", "cylinder_pair":
			var old: bool = s.pier == "cylinder_pair"; var radius := .95 if old else .75
			var x := minf(1.75, across - radius)
			_cap(batch, at, basis, top, 1.25, across, 1.05, free)
			for k: float in [-x, x]:
				Mass.loft(batch, at + basis.x * k, basis, [[Mass.ring(radius), bottom], [Mass.ring(radius), top - 1.25]], colour, foot, wet, true, false)
				if old and tall > 2.5: Mass.loft(batch, at + basis.x * k, basis, [[Mass.ring(radius + .1), top - 1.65], [Mass.ring(radius + .1), top - 1.25]], Mass.CONCRETE, foot, wet, true, false, true)
			if tall > 4.2: Mass.block(batch, Vector3(at.x, foot + (tall - 1.0) * .52, at.z), Vector3(x * 2.0 - radius, .75, .8), basis, colour, foot, wet)
			if not old: Mass.loft(batch, at, basis, [[Mass.plan(across + .1, 1.7, .5 if free[0] else 0.0, .5 if free[1] else 0.0), bottom], [Mass.plan(across + .1, 1.7, .5 if free[0] else 0.0, .5 if free[1] else 0.0), foot + (.2 if wet else -.15)]], Mass.CONCRETE, foot, wet)
		"portal":
			_cap(batch, at, basis, top, 1.15, across, .95, free)
			var x := minf(1.75, across - .65)
			for k: float in [-x, x]: Mass.block(batch, Vector3(at.x, (bottom + top - 1.1) * .5, at.z) + basis.x * k, Vector3(1.2, top - 1.1 - bottom, 1.3), basis, colour, foot, wet, false)
			if tall > 4.2: Mass.block(batch, Vector3(at.x, foot + (tall - 1.0) * .52, at.z), Vector3(x * 2.0 - 1.1, .8, .8), basis, colour, foot, wet)
			if wet: Mass.loft(batch, at, basis, [[Mass.plan(across + .1, 1.7, .6 if free[0] else 0.0, .6 if free[1] else 0.0, true), bottom], [Mass.plan(across + .1, 1.7, .6 if free[0] else 0.0, .6 if free[1] else 0.0, true), foot + .15]], Mass.CONCRETE, foot, wet)
		"hammerhead":
			# One broad shaft with round ends; the cap leans out from it, 1.6 m deep.
			var h := minf(1.6, tall * .5); var half := minf(1.35, across - .5)
			Mass.loft(batch, at, basis, [[Mass.plan(half, .9, .9, .9, true), bottom], [Mass.plan(half, .9, .9, .9, true), top - h + .05]], Mass.CONCRETE, foot, wet, false, false)
			Mass.loft(batch, at, basis, [[Mass.plan(half + .5, .98, 0, 0), top - h], [Mass.plan(across, 1.05, 0, 0), top - .7], [Mass.plan(across, 1.05, 0, 0), top]], Mass.CONCRETE, NO, false, false, true, true)
			if wet or tall > 5.0: Mass.loft(batch, at, basis, [[Mass.plan(half + .9, 1.9, .7, .7), bottom], [Mass.plan(half + .9, 1.9, .7, .7), foot + (.2 if wet else -.1)]], Mass.CONCRETE, foot, wet)
		_:
			# A wall with round ends, as thick as a man is tall, under a solid cap.
			var nl := .85 if free[0] else 0.0; var nr := .85 if free[1] else 0.0
			var h := minf(1.2, tall * .5) if s.deck != "slab" else .45
			Mass.loft(batch, at, basis, [[Mass.plan(across - .55, .85, nl, nr, true), bottom], [Mass.plan(across - .55, .85, nl, nr, true), top - h + .02]], Mass.CONCRETE, foot, wet, false, false)
			_cap(batch, at, basis, top, h, across, 1.05, free)
			if wet: Mass.loft(batch, at, basis, [[Mass.plan(across - .2, 1.7, nl, nr), bottom], [Mass.plan(across - .2, 1.7, nl, nr), foot + .15]], Mass.CONCRETE, foot, wet)
const NO := Mass.NO_FOOT

## A solid cap beam, its free ends cut away below.
static func _cap(batch, at: Vector3, basis: Basis, top: float, deep: float, across: float, along: float, free: Array) -> void:
	var cut := minf(.6, across * .3); var l := cut if free[0] else 0.0; var r := cut if free[1] else 0.0
	var low := PackedVector2Array([Vector2(across - r, -along), Vector2(across - r, along), Vector2(-across + l, along), Vector2(-across + l, -along)])
	var full := Mass.plan(across, along, 0, 0)
	Mass.loft(batch, at, basis, [[low, top - deep], [full, top - deep * .5], [full, top]], Mass.CONCRETE, NO, false, false, true, true)

## The steel shoes under the girders' ends, `along` metres from the joint.
static func _bearings(batch, f: Dictionary, s: Dictionary, top: float, along: Array) -> void:
	var xs: Array = {plate_girder = [-.95, .95], psc_box = [-1.0, 1.0], through_truss = [-2.85, 2.85]}.get(s.deck, [-1.6, 0.0, 1.6])
	var right: Vector3 = f.r.normalized(); var basis := Basis(right, Vector3.UP, right.cross(Vector3.UP).normalized())
	for x: float in xs:
		if not _under(f, f, x): continue
		for a: float in along: Mass.block(batch, Vector3(f.p.x, top + BEARING * .5, f.p.z) + right * x + basis.z * a, Vector3(.5, BEARING, .42), basis, Mass.DARK, NO, false, false)

## The abutment's body under the end of the deck: a bed block on a stem, in front of the wall that holds the bank.
## `into`: 1 where the bridge runs towards rising metres from here. basis.z points to falling metres.
static func _seat(batch, geo, f: Dictionary, into: float, span: Dictionary, origin: Vector3, s: Dictionary, start: bool) -> void:
	if f.left + f.right < 1.0: return
	var clear: float = Works.row(span).get("seat", [1.3, 1.3])[0 if start else 1]
	if s.deck == "arch" or clear < .3 or s.deck == "slab" and Works.row(span).has("box"): return
	var right: Vector3 = f.r.normalized(); var forward := Vector3.UP.cross(right).normalized() * into
	if forward.dot(Vector3.UP.cross(right)) * into < 0.0: forward = -forward
	var basis := Basis(right, Vector3.UP, right.cross(Vector3.UP).normalized())
	var left: float = minf(f.gap[0] * .5, 2.9); var far: float = minf(f.gap[1] * .5, 2.9)
	var top: float = f.p.y - underside(s) - (BEARING if s.deck != "slab" else 0.0)
	var at: Vector3 = f.p + right * (far - left) * .5 + forward * (clear * .5 - .15)
	var bed := _bed(geo, f.p + forward * (clear + 1.0), origin, span, s)
	var bottom: float = minf(bed[0] - 1.0, top - .8)
	Mass.block(batch, Vector3(at.x, (bottom + top - .45) * .5, at.z), Vector3(left + far - .1, top - .45 - bottom, clear + .3), basis, stone(s), bed[1], bed[2], false)
	Mass.block(batch, Vector3(at.x, top - .22, at.z) + forward * .05, Vector3(left + far, .45, clear + .4), basis, Mass.CONCRETE)
	if s.deck != "slab": _bearings(batch, f, s, top, [basis.z.dot(forward) * minf(.55, clear * .5)])

## Through Warren truss: riveted chords, inclined end posts, verticals and diagonals eight metres high, struts and
## sway frames over the train, cross girders and stringers under it.
static func _through_truss(batch, graph: TrackGraph, eid: String, interval: Dictionary, origin: Vector3, s: Dictionary, piers: Array[float]) -> void:
	var kind := paint(s); var half := 2.85; var bottom := -RAIL_TO_DECK - .45; var height := 8.0
	var cuts: Array[float] = [interval.start]; cuts.append_array(piers); cuts.append(interval.end)
	for c in range(1, cuts.size()):
		var lo: float = cuts[c - 1] + .05; var hi: float = cuts[c] - .05
		if hi - lo < 6.0:continue
		var panels := maxi(3, roundi((hi - lo) / 5.6)); var step := (hi - lo) / panels
		var f := {p = at(graph, eid, lo, origin, 0, 0), r = Deck.side(graph, eid, lo)}; var g := {p = at(graph, eid, hi, origin, 0, 0), r = Deck.side(graph, eid, hi)}
		var on := func(x: float, t: float, y: float) -> Vector3:
			var h := _mid(f, g, t); return h.p + h.r * x + Vector3.UP * y
		# The floor: plated between the trusses, over two stringers.
		Mass.sweep(batch, [f, g], [PackedVector2Array([Vector2(-2.6, -.12), Vector2(2.6, -.12), Vector2(2.6, -.04), Vector2(-2.6, -.04)])], Mass.DARK)
		for x: float in [-.9, .9]: Mass.bar(batch, on.call(x, 0.0, -.45), on.call(x, 1.0, -.45), .3, .6, Mass.DARK)
		var e := step / (hi - lo)
		for x: float in [-half, half]:
			Mass.bar(batch, on.call(x, 0.0, bottom), on.call(x, 1.0, bottom), .5, .62, kind, true)
			Mass.bar(batch, on.call(x, e, bottom + height), on.call(x, 1.0 - e, bottom + height), .55, .55, kind, true)
			Mass.bar(batch, on.call(x, 0.0, bottom), on.call(x, e, bottom + height), .5, .5, kind)
			Mass.bar(batch, on.call(x, 1.0, bottom), on.call(x, 1.0 - e, bottom + height), .5, .5, kind)
			for p in range(1, panels):
				Mass.bar(batch, on.call(x, p * e, bottom), on.call(x, p * e, bottom + height), .3, .34, kind)
				# Gusset plates where the members meet.
				for y: float in [bottom + .15, bottom + height - .15]: Mass.block(batch, on.call(x, p * e, y), Vector3(.56, .9, 1.2), Basis(f.r, Vector3.UP, f.r.cross(Vector3.UP).normalized()), kind)
				if p < panels - 1:
					var up := p % 2 == 1
					Mass.bar(batch, on.call(x, (p if up else p + 1) * e, bottom + height), on.call(x, (p + 1 if up else p) * e, bottom), .34, .38, kind)
		for p in range(1, panels):
			Mass.bar(batch, on.call(-half, p * e, bottom + height), on.call(half, p * e, bottom + height), .3, .5, kind)
			Mass.bar(batch, on.call(-half, p * e, bottom - .1), on.call(half, p * e, bottom - .1), .32, .85, Mass.DARK)
			if p < panels - 1: Mass.bar(batch, on.call(-half if p % 2 == 0 else half, p * e, bottom + height), on.call(half if p % 2 == 0 else -half, (p + 1) * e, bottom + height), .16, .16, kind)
		# The portal at each end: a deep frame across the inclined posts.
		for t: float in [e, 1.0 - e]:
			Mass.bar(batch, on.call(-half, t, bottom + height - .55), on.call(half, t, bottom + height - .55), .3, .9, kind)
			for x: float in [-half, half]: Mass.bar(batch, on.call(x, t, bottom + height - 1.9), on.call(x * .55, t, bottom + height - .9), .18, .18, kind)
