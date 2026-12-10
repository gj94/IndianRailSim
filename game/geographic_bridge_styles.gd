extends RefCounted
## Researched bridge types (data/terrain/bridge_types.json, 3 Dec 2026).
## A styled span draws one single-track bridge for each running line, as the real
## crossings are built: steel deck plate girders with an open deck, steel through
## Warren trusses, or prestressed concrete deck girders or box girders, on masonry
## piers with cutwaters, twin round columns, portal frames, cylinder pairs,
## hammerheads or wall piers. Piers stand at every span joint on a chainage grid
## from the start of the bridge, so the two bridges of a double line line up.
## Spans without a style keep game/geographic_bridge_deck.gd's generic deck.
const Deck := preload("res://game/geographic_bridge_deck.gd")
const Dress := preload("res://game/crossing_dressing_bridges.gd")
## The track point is the ballast bed (sleepers sit on it, ballast reaches 0.24 m above),
## as for the generic slab, whose top is 0.02 m below it.
const RAIL_TO_DECK := .05   # open deck: track point to the girder top flange
const BALLAST_DEPTH := .02  # ballasted deck: track point to the slab top

## The style for this road of a styled span: {} for none.
static func spec(span: Dictionary, eid: String, layout = null) -> Dictionary:
	var style: Dictionary = span.get("style", {})
	if style.is_empty():return {}
	var tracks: Dictionary = style.get("tracks", {})
	return tracks.get(lane(eid, layout), tracks.get("default", {}))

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

static func depth(s: Dictionary) -> float:
	if s.has("fit_depth"):return float(s.fit_depth)
	var span: float = float(s.get("span_m", 24.4))
	match s.deck:
		"plate_girder":return clampf(span / 11.0, 1.2, 2.8)
		"through_truss":return .9
		"psc_box":return clampf(span / 13.0, 1.4, 2.6)
		_:return clampf(span / 13.0, 1.4, 2.4)

## Height below the rail top of the underside of the superstructure.
static func underside(s: Dictionary) -> float:
	if s.deck in ["plate_girder", "through_truss"]:return RAIL_TO_DECK + depth(s)
	return BALLAST_DEPTH + .28 + depth(s)

static func steel(s: Dictionary) -> String:
	return "bridge_steel_blue" if s.get("paint", "grey") == "blue" else "bridge_steel"

static func draw(batch, graph: TrackGraph, geo, layout, eid: String, interval: Dictionary, origin: Vector3) -> void:
	var s := fitted(spec(interval.span, eid, layout), graph, geo, eid, interval)
	var edge: Dictionary = graph.edges[eid]
	var scale: float = edge.length / (edge.chainage_end - edge.chainage_start)
	var span_m: float = float(s.get("span_m", 24.4))
	# Span joints on the bridge's own chainage grid, mapped onto this road.
	var start_c: float = interval.span.start
	var joints: Array[float] = []
	var c_lo: float = lerpf(edge.chainage_start, edge.chainage_end, interval.start / edge.length)
	var c_hi: float = lerpf(edge.chainage_start, edge.chainage_end, interval.end / edge.length)
	var lo_c := minf(c_lo, c_hi); var hi_c := maxf(c_lo, c_hi)
	var k := ceili((lo_c - start_c) / span_m + .0001)
	while start_c + k * span_m < hi_c - .5:
		var c: float = start_c + k * span_m
		if c > interval.span.start + 1.0 and c < interval.span.end - 1.0:joints.append((c - edge.chainage_start) * scale)
		k += 1
	match s.deck:
		"plate_girder":_plate_girder(batch, graph, layout, eid, interval, origin, s, joints)
		"through_truss":_through_truss(batch, graph, eid, interval, origin, s, joints)
		"psc_box":_concrete(batch, graph, layout, eid, interval, origin, s, true, joints)
		_:_concrete(batch, graph, layout, eid, interval, origin, s, false, joints)
	for j in joints:_pier(batch, graph, geo, eid, j, interval, origin, s)
	# Guard rails inside the running rails, and the cable pipes (game/crossing_dressing_bridges.gd).
	if Dress.enabled():
		Dress.guard_rails(batch, graph, eid, interval, origin)
		if s.deck == "plate_girder":Dress.cable_pipes(batch, graph, layout, eid, interval, origin, 3.1, -RAIL_TO_DECK)
		elif s.deck != "through_truss":Dress.cable_pipes(batch, graph, layout, eid, interval, origin, 3.15, -BALLAST_DEPTH - .28)

## The game's ground under a bridge is the 32 m survey (and water at the span's level),
## which often stands nearer the deck than the real river bed. Girders keep their
## researched depth where there is room, and are made shallower (to a minimum) where
## the ground or water would otherwise meet them; the piers follow.
static func fitted(s: Dictionary, graph: TrackGraph, geo, eid: String, interval: Dictionary) -> Dictionary:
	if s.is_empty() or s.deck == "through_truss":return s
	var room := INF
	var water = interval.span.get("water_height")
	var count := maxi(2, ceili((interval.end - interval.start) / 8.0))
	for i in count + 1:
		var p := graph.position(eid, lerpf(interval.start, interval.end, float(i) / count))
		var below: float = geo.height_at(p.x, p.z)
		if water != null:below = maxf(below, float(water))
		room = minf(room, p.y - below)
	var design := depth(s)
	var floor_depth := 1.0 if s.deck == "plate_girder" else 1.1
	var above := RAIL_TO_DECK if s.deck == "plate_girder" else BALLAST_DEPTH + .28
	var fit := clampf(room - above - .4, floor_depth, design)
	if fit >= design:return s
	var out := s.duplicate()
	out.fit_depth = fit
	return out

## Edge metres per chainage metre.
static func _scale(graph: TrackGraph, eid: String) -> float:
	var e: Dictionary = graph.edges[eid]
	return absf(e.length / (e.chainage_end - e.chainage_start))

## Point on the road at s, offset sideways and vertically (local coordinates).
static func at(graph: TrackGraph, eid: String, s: float, origin: Vector3, lateral: float, up: float) -> Vector3:
	return graph.position_relative(eid, s, origin) + Deck.side(graph, eid, s) * lateral + Vector3.UP * up

## Run a member along the road from lo to hi in about step-metre pieces.
static func run(batch, graph: TrackGraph, eid: String, lo: float, hi: float, origin: Vector3, kind: String, lateral: float, up: float, width: float, height: float, step: float = 4.0) -> void:
	var count := maxi(1, ceili((hi - lo) / step))
	for i in count:
		var sa := lerpf(lo, hi, float(i) / count); var sb := lerpf(lo, hi, float(i + 1) / count)
		batch.beam(kind, at(graph, eid, sa, origin, lateral, up), at(graph, eid, sb, origin, lateral, up), width, Color.WHITE, height)

static func _railings(batch, graph: TrackGraph, layout, eid: String, interval: Dictionary, origin: Vector3, half: float, base: float, kind: String) -> void:
	var count := maxi(1, ceili((interval.end - interval.start) / 6.0))
	for i in count:
		var sa := lerpf(interval.start, interval.end, float(i) / count); var sb := lerpf(interval.start, interval.end, float(i + 1) / count)
		for sign_value in [-1, 1]:
			var a := at(graph, eid, sa, origin, half * sign_value, base); var b := at(graph, eid, sb, origin, half * sign_value, base)
			if not Deck.railing_clear(layout, a, b, origin):continue
			batch.beam(kind, a + Vector3.UP * 1.05, b + Vector3.UP * 1.05, .06)
			batch.beam(kind, a + Vector3.UP * .55, b + Vector3.UP * .55, .045)
			var posts := maxi(1, ceili(a.distance_to(b) / 2.0))
			for j in posts:
				var post := a.lerp(b, float(j) / posts);batch.beam(kind, post, post + Vector3.UP * 1.05, .06)

## Open-deck steel plate girders: two deep riveted girders under the rails, web
## stiffeners, cross frames, a thin steel floor and a side walkway with railings.
static func _plate_girder(batch, graph: TrackGraph, layout, eid: String, interval: Dictionary, origin: Vector3, s: Dictionary, joints: Array[float] = []) -> void:
	var kind := steel(s)
	var d := depth(s)
	var top := -RAIL_TO_DECK
	var mid := top - d * .5
	for x in [-1.0, 1.0]:
		run(batch, graph, eid, interval.start, interval.end, origin, kind, x, mid, .14, d)             # web
		run(batch, graph, eid, interval.start, interval.end, origin, kind, x, top - .04, .55, .08)    # top flange
		run(batch, graph, eid, interval.start, interval.end, origin, kind, x, top - d + .04, .55, .08) # bottom flange
	# Floor plate and walkway brackets (sleepers and rails are the track's own).
	run(batch, graph, eid, interval.start, interval.end, origin, "bridge_steel_dark", 0.0, top - .03, 2.6, .06)
	run(batch, graph, eid, interval.start, interval.end, origin, "bridge_steel_dark", 2.6, top - .05, 1.1, .05)
	var n := maxi(1, ceili((interval.end - interval.start) / 1.6))
	for i in n + 1:
		var sv := lerpf(interval.start, interval.end, float(i) / n)
		for x in [-1.0, 1.0]:
			# Web stiffeners on both faces, the outer ones the most visible.
			for face in [-.1, .1]:
				var a := at(graph, eid, sv, origin, x + face, top - .08); var b := at(graph, eid, sv, origin, x + face, top - d + .08)
				batch.beam(kind, a, b, .05, Color.WHITE, .16)
		if i % 3 == 0:
			# Cross frame: an X between the girders and a bottom strut.
			batch.beam(kind, at(graph, eid, sv, origin, -1.0, top - .15), at(graph, eid, sv, origin, 1.0, top - d + .15), .07)
			batch.beam(kind, at(graph, eid, sv, origin, 1.0, top - .15), at(graph, eid, sv, origin, -1.0, top - d + .15), .07)
			batch.beam(kind, at(graph, eid, sv, origin, -1.0, top - d + .1), at(graph, eid, sv, origin, 1.0, top - d + .1), .08)
			# Walkway bracket.
			for side_value in [-1.0, 1.0]:batch.beam("bridge_steel_dark", at(graph, eid, sv, origin, 1.05 * side_value, top - .35), at(graph, eid, sv, origin, 3.1 * side_value, top - .1), .08)
	run(batch, graph, eid, interval.start, interval.end, origin, "bridge_steel_dark", -2.6, top - .05, 1.1, .05)
	if Dress.enabled():
		Dress.railings(batch, graph, layout, eid, interval, origin, 3.1, top - .05, joints, "bridge_steel_dark", float(s.get("span_m", 24.4)) * _scale(graph, eid))
		Dress.ladders(batch, graph, eid, interval, origin, joints, top, d, kind)
	else:_railings(batch, graph, layout, eid, interval, origin, 3.1, top - .05, "metal")

## Through Warren truss: bottom and top chords on each side, verticals and
## alternating diagonals, inclined end posts, top struts and a portal at each end.
static func _through_truss(batch, graph: TrackGraph, eid: String, interval: Dictionary, origin: Vector3, s: Dictionary, joints: Array[float]) -> void:
	var kind := steel(s)
	var half := 2.6
	var bottom := -RAIL_TO_DECK - .45
	var height := 6.2
	var cuts: Array[float] = [interval.start]
	cuts.append_array(joints)
	cuts.append(interval.end)
	run(batch, graph, eid, interval.start, interval.end, origin, "bridge_steel_dark", 0.0, -RAIL_TO_DECK - .05, 2.8, .1) # stringers and floor
	for c in range(1, cuts.size()):
		var lo: float = cuts[c - 1]; var hi: float = cuts[c]
		if hi - lo < 6.0:continue
		var panels := maxi(3, roundi((hi - lo) / 5.0))
		var step := (hi - lo) / panels
		for side_value in [-half, half]:
			run(batch, graph, eid, lo, hi, origin, kind, side_value, bottom, .45, .55, step)                       # bottom chord
			run(batch, graph, eid, lo + step, hi - step, origin, kind, side_value, bottom + height, .5, .5, step)  # top chord
			# Inclined end posts.
			batch.beam(kind, at(graph, eid, lo, origin, side_value, bottom), at(graph, eid, lo + step, origin, side_value, bottom + height), .45, Color.WHITE, .5)
			batch.beam(kind, at(graph, eid, hi, origin, side_value, bottom), at(graph, eid, hi - step, origin, side_value, bottom + height), .45, Color.WHITE, .5)
			for p in range(1, panels):
				var sp := lo + p * step
				batch.beam(kind, at(graph, eid, sp, origin, side_value, bottom), at(graph, eid, sp, origin, side_value, bottom + height), .28)
				if p < panels - 1:
					var a := sp if p % 2 == 1 else sp + step
					var b := sp + step if p % 2 == 1 else sp
					batch.beam(kind, at(graph, eid, a, origin, side_value, bottom + height), at(graph, eid, b, origin, side_value, bottom), .3)
		for p in range(1, panels):
			var sp := lo + p * step
			# Top strut and cross girder under the deck at every panel point.
			batch.beam(kind, at(graph, eid, sp, origin, -half, bottom + height - .1), at(graph, eid, sp, origin, half, bottom + height - .1), .3, Color.WHITE, .4)
			batch.beam("bridge_steel_dark", at(graph, eid, sp, origin, -half, bottom), at(graph, eid, sp, origin, half, bottom), .3, Color.WHITE, .7)
		# Portal bracing at both ends: a deep cross member at the first panel point.
		for sp in [lo + step, hi - step]:
			batch.beam(kind, at(graph, eid, sp, origin, -half, bottom + height - .7), at(graph, eid, sp, origin, half, bottom + height - .7), .35, Color.WHITE, 1.1)

## Prestressed concrete: a deck slab under the ballast with kerbs and pipe
## railings, on T-girders (three ribs) or on a box girder.
static func _concrete(batch, graph: TrackGraph, layout, eid: String, interval: Dictionary, origin: Vector3, s: Dictionary, box: bool, joints: Array[float] = []) -> void:
	var d := depth(s)
	var slab_top := -BALLAST_DEPTH
	run(batch, graph, eid, interval.start, interval.end, origin, "concrete", 0.0, slab_top - .14, 6.6, .28)
	# Ballast-retaining kerbs.
	for x in [-2.35, 2.35]:run(batch, graph, eid, interval.start, interval.end, origin, "concrete", x, slab_top + .2, .3, .45)
	var below := slab_top - .28
	if box:
		for x in [-1.25, 1.25]:run(batch, graph, eid, interval.start, interval.end, origin, "concrete", x, below - d * .5, .32, d)
		run(batch, graph, eid, interval.start, interval.end, origin, "concrete", 0.0, below - d + .11, 2.9, .22)
	else:
		for x in [-1.6, 0.0, 1.6]:run(batch, graph, eid, interval.start, interval.end, origin, "concrete", x, below - d * .5, .38, d)
	if Dress.enabled():Dress.railings(batch, graph, layout, eid, interval, origin, 3.15, slab_top, joints, "concrete", float(s.get("span_m", 24.4)) * _scale(graph, eid))
	else:_railings(batch, graph, layout, eid, interval, origin, 3.15, slab_top, "metal")

static func _pier(batch, graph: TrackGraph, geo, eid: String, s_at: float, interval: Dictionary, origin: Vector3, s: Dictionary) -> void:
	var p := graph.position_relative(eid, s_at, origin)
	var right := Deck.side(graph, eid, s_at).normalized()
	var along := right.cross(Vector3.UP).normalized()
	var basis := Basis(right, Vector3.UP, along)
	var top := p.y - underside(s)
	var bottom: float = minf(geo.height_at(p.x + origin.x, p.z + origin.z) - 1.5, p.y - 3.0)
	if interval.span.get("water_height") != null:bottom = minf(bottom, float(interval.span.water_height) - 2.0)
	if top - bottom < .5:return
	var across := 5.4 if s.deck in ["psc_girder", "psc_box"] else (6.4 if s.deck == "through_truss" else 3.8)
	var ring := PackedVector2Array()
	for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		var q: Vector3 = p + basis * (corner * Vector3(across * .5 + 1.2, 0, 1.6)) + origin;ring.append(Vector2(q.x, q.z))
	if not Deck.pier_clear(geo, ring, top, bottom):return
	# In water: the river's eddies and foam round it (game/weather_water_piers.gd).
	if interval.span.get("water_height") != null:
		preload("res://game/weather_water_piers.gd").add(Vector2(p.x + origin.x, p.z + origin.z), Vector2(along.x, along.z).normalized(), across, 2.0)
	var h := top - bottom
	var mid := (top + bottom) * .5
	var centre := Vector3(p.x, mid, p.z)
	match s.pier:
		"masonry":
			# Battered shaft in two lifts, pointed cutwaters at both ends, coping stone.
			batch.box("bridge_masonry", Vector3(p.x, bottom + h * .3, p.z), Vector3(across + .5, h * .6, 2.6), Color.WHITE, basis)
			batch.box("bridge_masonry", Vector3(p.x, bottom + h * .8, p.z), Vector3(across, h * .4, 2.2), Color.WHITE, basis)
			var nose := Basis(Vector3.UP, PI * .25)
			for sign_value in [-1, 1]:
				var end: Vector3 = p + right * (across * .5 + .1) * sign_value
				batch.box("bridge_masonry", Vector3(end.x, bottom + h * .45, end.z), Vector3(1.6, h * .9, 1.6), Color.WHITE, basis * nose)
			batch.box("concrete", Vector3(p.x, top - .2, p.z), Vector3(across + .3, .4, 2.5), Color.WHITE, basis)
		"twin_column":
			batch.box("concrete", Vector3(p.x, top - .6, p.z), Vector3(across + .6, 1.2, 1.8), Color.WHITE, basis) # cap beam
			for x in [-1.7, 1.7]:_column(batch, p + right * x, bottom + 1.0, top - 1.2, 1.25, basis)
			batch.box("concrete", Vector3(p.x, bottom + .5, p.z), Vector3(across + 1.4, 1.0, 3.2), Color.WHITE, basis) # pile cap
		"portal":
			for x in [-1.6, 1.6]:batch.box("concrete", (p + right * x) * Vector3(1, 0, 1) + Vector3.UP * mid, Vector3(.95, h, .95), Color.WHITE, basis)
			batch.box("concrete", Vector3(p.x, top - .45, p.z), Vector3(across, .9, 1.4), Color.WHITE, basis)
			batch.box("concrete", Vector3(p.x, bottom + h * .5, p.z), Vector3(3.2, .6, .7), Color.WHITE, basis)
		"cylinder_pair":
			for x in [-1.5, 1.5]:_column(batch, p + right * x, bottom, top - .5, 1.8, basis, "bridge_masonry")
			batch.box("concrete", Vector3(p.x, top - .25, p.z), Vector3(across, .5, 2.0), Color.WHITE, basis)
			batch.box("concrete", Vector3(p.x, bottom + h * .55, p.z), Vector3(3.0, .5, .6), Color.WHITE, basis)
		"hammerhead":
			batch.box("concrete", Vector3(p.x, (bottom + top - 1.4) * .5, p.z), Vector3(2.4, top - 1.4 - bottom, 1.7), Color.WHITE, basis)
			batch.box("concrete", Vector3(p.x, top - .7, p.z), Vector3(across, 1.4, 1.9), Color.WHITE, basis)
		_:
			batch.box("concrete", centre - Vector3.UP * .35, Vector3(across - .6, h - .7, 1.7), Color.WHITE, basis)
			batch.box("concrete", Vector3(p.x, top - .35, p.z), Vector3(across, .7, 2.4), Color.WHITE, basis)
	# The dark band the water leaves round the shafts (game/crossing_dressing_bridges.gd).
	var water = interval.span.get("water_height")
	if water != null and Dress.enabled() and float(water) > bottom + .3 and float(water) < top - 1.5:
		var w := float(water)
		match s.pier:
			"masonry":
				Dress.stain(batch, Vector3(p.x, 0, p.z), Vector2(across + .5, 2.6), basis, w)
				for sign_value in [-1, 1]:
					var end: Vector3 = p + right * (across * .5 + .1) * sign_value
					Dress.stain(batch, end, Vector2(1.6, 1.6), basis * Basis(Vector3.UP, PI * .25), w)
			"twin_column":
				if bottom + 1.0 < w:
					for x in [-1.7, 1.7]:Dress.stain(batch, p + right * x, Vector2(1.25 * .83, 1.25 * .83), basis, w, true)
				else:Dress.stain(batch, Vector3(p.x, 0, p.z), Vector2(across + 1.4, 3.2), basis, w)
			"portal":
				for x in [-1.6, 1.6]:Dress.stain(batch, p + right * x, Vector2(.95, .95), basis, w)
			"cylinder_pair":
				for x in [-1.5, 1.5]:Dress.stain(batch, p + right * x, Vector2(1.8 * .83, 1.8 * .83), basis, w, true)
			"hammerhead":Dress.stain(batch, Vector3(p.x, 0, p.z), Vector2(2.4, 1.7), basis, w)
			_:Dress.stain(batch, Vector3(p.x, 0, p.z), Vector2(across - .6, 1.7), basis, w)

## A round column (octagonal from two square boxes) between two heights.
static func _column(batch, at_point: Vector3, from_y: float, to_y: float, diameter: float, basis: Basis, kind: String = "concrete") -> void:
	if to_y - from_y < .2:return
	var c := Vector3(at_point.x, (from_y + to_y) * .5, at_point.z)
	var side := diameter * .83
	batch.box(kind, c, Vector3(side, to_y - from_y, side), Color.WHITE, basis)
	batch.box(kind, c, Vector3(side, to_y - from_y, side), Color.WHITE, basis * Basis(Vector3.UP, PI * .25))
