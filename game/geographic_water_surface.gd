extends RefCounted
## Open water's surfaces for game/shaders/geographic_water.gdshader (9 Dec 2026, the WATER
## work of the weather-on-the-ground night; docs/wet-weather.md "Rivers, backwaters and the
## sea"). Mapped water polygons (ponds, backwaters, canals, rivers, the sea) and the ribbons
## of mapped streams, every vertex carrying what the shader needs to make the water answer
## the rain over time:
##   COLOR.rg  the way the water flows (unit x, z as .5 + .5 v; .5, .5: still), from the
##             nearest mapped waterway line (OSM ways run downstream)
##   COLOR.b   polygons' flood margin: the rendered ground's height over the water datum
##             (-.5 .. 3.5 m as 0..1); ribbons: across the ribbon (0 one bank .. 1 the other)
##   COLOR.a   the kind (KIND_* / 15)
##   UV2       a flood margin's offset from the shore (metres, x and z): the shader pulls the
##             margin back onto the shore (no area) until the water rises, then lets it out,
##             each vertex at the level or under the ground it was draped on, whichever is
##             lower, so the waterline creeps up the real bank. 0 for the water itself.
## Presentation only. Dry, the margins have no area and the water is where it always was.
const Ribbon := preload("res://game/geographic_ground_ribbon.gd")
const Bridges := preload("res://game/rail_bridge_works.gd")
const Shores := preload("res://game/geographic_shore_context.gd")
const Stations := preload("res://game/coastal_station_sites.gd")
const KIND_POND := 0
const KIND_BACKWATER := 1
const KIND_CANAL := 2
const KIND_RIVER := 3
const KIND_STREAM := 4       # a stream, drain or ditch's ribbon
const KIND_RIVER_LINE := 5   # a river drawn from its line only
const KIND_CANAL_LINE := 6
const KIND_SEA := 7
## How far each flood margin reaches over the land (metres): far enough that the bank is
## above the highest spate there, near enough to stay on the bank.
const MARGIN := {0: 5.0, 1: 12.0, 2: 9.0, 3: 22.0, 7: 14.0}
const RIBBON_MARGIN := {4: 2.2, 5: 6.0, 6: 3.0}
const LIFT := .06
const SINK := .05            # a margin vertex rests this far under the ground it was draped on

static func kind_of(feature: Dictionary) -> int:
	var tags: Dictionary = feature.get("tags", {})
	var water := str(tags.get("water", ""))
	if water == "sea": return KIND_SEA
	if water == "river" or water == "stream": return KIND_RIVER
	# (Some backwaters are tagged canal: Paravur Lake. A canal is narrow.)
	if water == "canal" or str(tags.get("waterway", "")) == "canal": return KIND_BACKWATER if _area(feature) > 60000.0 else KIND_CANAL
	if water in ["lake", "lagoon", "reservoir"] or water.begins_with("lake"): return KIND_BACKWATER
	if water == "" and str(tags.get("landuse", "")) == "":
		# An untagged natural=water: a backwater when it is big (Vembanad's arms are drawn so).
		return KIND_BACKWATER if _area(feature) > 20000.0 else KIND_POND
	return KIND_POND

static func line_kind(feature: Dictionary) -> int:
	var waterway := str(feature.get("tags", {}).get("waterway", ""))
	if waterway == "river": return KIND_RIVER_LINE
	if waterway == "canal": return KIND_CANAL_LINE
	return KIND_STREAM

static func _area(feature: Dictionary) -> float:
	var total := 0.0
	for tri in feature.get("triangles", []):
		total += absf((tri[1][0] - tri[0][0]) * (tri[2][1] - tri[0][1]) - (tri[2][0] - tri[0][0]) * (tri[1][1] - tri[0][1])) * .5
	return total

static func _colour(flow: Vector2, b: float, kind: int) -> Color:
	return Color(flow.x * .5 + .5, flow.y * .5 + .5, clampf(b, 0.0, 1.0), kind / 15.0)

## One triangle, faces up, with its attributes per corner.
static func _tri(c, p: Array, colours: Array, offsets: Array, kind := "water", cap := 9.0) -> void:
	var st: SurfaceTool = c.batch.surface(kind)
	var order := [0, 1, 2]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(Vector3.UP) > 0: order = [0, 2, 1]
	for i in order:
		st.set_normal(Vector3.UP)
		st.set_color(colours[i])
		# UV.x: the most this water may rise (metres; game/shaders/geographic_water.gdshaderinc).
		st.set_uv(Vector2(cap, 0.0))
		st.set_uv2(offsets[i])
		st.add_vertex(p[i])

## A mapped water polygon (the chunk's `_water`): the water at its datum and, near the
## railway on detailed tiles, the flood margin round its shore.
static func polygon(c, feature: Dictionary) -> void:
	var datum: float = feature.get("water_height", 0.0)
	var y := datum + LIFT
	var kind := kind_of(feature)
	var flows := _flow_lines(c)
	var flowing := kind == KIND_RIVER or kind == KIND_CANAL
	var cap := rise_cap(c, feature, datum)
	for tri in feature.get("triangles", []):
		var p := [Vector3(tri[0][0], y, tri[0][1]), Vector3(tri[1][0], y, tri[1][1]), Vector3(tri[2][0], y, tri[2][1])]
		var colours := []
		for v: Vector3 in p:
			colours.append(_colour(_flow_at(flows, Vector2(v.x, v.z)) if flowing else Vector2.ZERO, 0.0, kind))
		_tri(c, p, colours, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], "water", cap)
	# Margins only where the ground is drawn finely enough to meet them (the detailed tiles).
	if c.get("library") == null or not MARGIN.has(kind): return
	if kind == KIND_POND and _area(feature) < 300.0: return
	var reach: float = MARGIN[kind]
	var water := {geometry = feature.geometry, height = datum}
	for segment in Shores.segments([water]):
		var a: Vector2 = segment.a; var b: Vector2 = segment.b
		if a.distance_squared_to(b) < .01: continue
		var out: Vector2 = (b - a).normalized().orthogonal()
		if c._inside((a + b) * .5 + out * .1, feature.geometry): out = -out
		# Never over a station or up against the railway's formation (a flood stands at its toe;
		# the margin draped on the ground under an embankment could show through a cutting's
		# side or a platform's edge).
		var mid: Vector2 = (a + b) * .5 + out * reach * .5 + Vector2(c.origin.x, c.origin.z)
		if Stations.contains(c.geo.station_sites, mid.x, mid.y, 10.0): continue
		if float(c.geo.nearest_rail(mid.x, mid.y).distance) < 4.0: continue
		var flow := _flow_at(flows, (a + b) * .5) if flowing else Vector2.ZERO
		var ring := PackedVector2Array([a, b, b + out * reach, a + out * reach])
		for t: PackedVector3Array in Ribbon.project(c, ring, -SINK):
			var colours := []; var offsets := []
			for v: Vector3 in t:
				var d := maxf(0.0, (Vector2(v.x, v.z) - a).dot(out))
				# (at least 2/255: the shader tells a margin vertex from the water by it)
				colours.append(_colour(flow, maxf(2.0 / 255.0, (v.y + SINK - datum + .5) / 4.0), kind))
				offsets.append(out * d)
			# (Their own material: it discards where the ground stands above the water.)
			_tri(c, [t[0], t[1], t[2]], colours, offsets, "water_margin", cap)

## The most a water may rise in a flood without standing on the railway: where the line runs
## low beside it (not on a bridge) within 60 m, the level stays 0.9 m under the rail top, under
## the formation's shoulder. 9 where no line is near. Sampled along the shore.
static func rise_cap(c, feature: Dictionary, datum: float) -> float:
	var cap := 9.0
	var water := {geometry = feature.geometry, height = datum}
	var n := 0
	for segment in Shores.segments([water]):
		n += 1
		if n % 3 != 0: continue
		var m: Vector2 = (segment.a + segment.b) * .5 + Vector2(c.origin.x, c.origin.z)
		var rail: Dictionary = c.geo.nearest_rail(m.x, m.y)
		if float(rail.distance) > 60.0 or bool(rail.bridge): continue
		cap = minf(cap, maxf(0.0, float(rail.height) - .9 - datum))
	return cap

## A piece of a mapped stream, drain, canal or river line's ribbon
## (game/geographic_stream_surface.gd), on the segment a -> b (downstream).
static func ribbon(c, piece: PackedVector2Array, a: Vector2, b: Vector2, width: float, kind: int) -> void:
	var along := (b - a).normalized()
	var margin: float = RIBBON_MARGIN.get(kind, 2.0)
	for t: PackedVector3Array in Ribbon.project(c, piece, .04):
		_ribbon_tri(c, t, a, along, along.orthogonal(), width, width + margin, kind, false)

## The flood margins either side of the segment a -> b: no area until the stream rises.
static func margins(c, a: Vector2, b: Vector2, width: float, kind: int) -> void:
	var along := (b - a).normalized()
	var side := along.orthogonal()
	var margin: float = RIBBON_MARGIN.get(kind, 2.0)
	var total := width + margin
	for sign_value in [-1.0, 1.0]:
		var inner: Vector2 = side * width * sign_value
		var outer: Vector2 = side * total * sign_value
		var ring := PackedVector2Array([a + inner, b + inner, b + outer, a + outer])
		for t: PackedVector3Array in Ribbon.project(c, ring, .04):
			_ribbon_tri(c, t, a, along, side, width, total, kind, true)

static func _ribbon_tri(c, t: PackedVector3Array, a: Vector2, along: Vector2, side: Vector2, width: float, total: float, kind: int, margin: bool) -> void:
	# (the margin too: drawn in to the water's edge, its outer corners stood there as high as the bank)
	for i in 3: t[i].y = minf(t[i].y, Bridges.flood(t[i].x + c.origin.x, t[i].z + c.origin.z) - c.origin.y)
	var colours := []; var offsets := []
	for v: Vector3 in t:
		var across: float = (Vector2(v.x, v.z) - a).dot(side)
		colours.append(_colour(along, across / total * .5 + .5, kind))
		offsets.append(side * signf(across) * maxf(0.0, absf(across) - width) if margin else Vector2.ZERO)
	_tri(c, [t[0], t[1], t[2]], colours, offsets)

## The tile's waterway lines (downstream), indexed in 64 m cells, made once per tile.
static func _flow_lines(c) -> Dictionary:
	var cached: Dictionary = c.get_meta("water_flow_lines", {})
	if cached.get("origin") == c.origin: return cached.cells
	var cells := {}
	for feature in c.tile_features:
		if feature.kind != "stream": continue
		var waterway := str(feature.tags.get("waterway", ""))
		if waterway not in ["river", "stream", "canal", "drain", "ditch"]: continue
		for line in c._lines(feature.geometry):
			for i in range(1, line.size()):
				var p := Vector2(line[i - 1][0], line[i - 1][1]); var q := Vector2(line[i][0], line[i][1])
				if p.distance_squared_to(q) < .0001: continue
				var weight := 4.0 if waterway == "river" else (2.0 if waterway == "canal" else 1.0)
				var item := [p, q, weight]
				var lo := Vector2i(floori(minf(p.x, q.x) / 64.0), floori(minf(p.y, q.y) / 64.0))
				var hi := Vector2i(floori(maxf(p.x, q.x) / 64.0), floori(maxf(p.y, q.y) / 64.0))
				for x in range(lo.x, hi.x + 1):
					for z in range(lo.y, hi.y + 1):
						var key := Vector2i(x, z)
						if not cells.has(key): cells[key] = []
						cells[key].append(item)
	c.set_meta("water_flow_lines", {origin = c.origin, cells = cells})
	return cells

## The way the water flows at a place: the nearest waterway line within about 130 m, rivers
## preferred over streams beside them. Zero when none is near.
static func _flow_at(cells: Dictionary, p: Vector2) -> Vector2:
	var best := INF; var dir := Vector2.ZERO
	var home := Vector2i(floori(p.x / 64.0), floori(p.y / 64.0))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for item in cells.get(home + Vector2i(dx, dz), []):
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, item[0], item[1])
				var d: float = p.distance_to(q) / float(item[2])
				if d < best: best = d; dir = (item[1] - item[0]).normalized()
	return dir if best < 130.0 else Vector2.ZERO

## A culvert's outfall (game/trackside_details.gd): a narrow channel of running water from the
## mouth at `a` out to `b` (tile-local plan), flowing away from the line, with its margins.
static func outfall(c, a: Vector2, b: Vector2) -> void:
	if a.distance_squared_to(b) < 1.0: return
	var width := .3
	var side := (b - a).normalized().orthogonal() * width
	ribbon(c, PackedVector2Array([a - side, b - side, b + side, a + side]), a, b, width, KIND_STREAM)
	margins(c, a, b, width, KIND_STREAM)
