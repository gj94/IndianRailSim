extends RefCounted
## The strip behind an outer platform's back edge (docs/platform-width.md). The game's outer platforms are
## 3.4 m wide where most real ones are 4.5 to 7 m. The data's width stays: tracks, copings, roofs, columns,
## lamps and the waiting crowd do not move. Behind the back edge the same floor runs on for .8 to 3.5 m, where
## there is room for it, and the fence stands at its far side.
## How deep, every 3 m of every platform, is worked out beforehand by tools/bake_platform_backs.gd (from the
## surveyed outlines, or a guess, and from everything that stands behind) into platform_back_table.gd.
const Table := preload("res://game/platform_back_table.gd")
## The rows of the railway into Chennai (docs/chennai/stations.md), whose stations are there with its switch alone.
const Chennai := preload("res://game/platform_back_table_chennai.gd")
## false: every platform ends at its old back edge.
const ON := true
## The strips' name in the scenery's clearance: a house keeps its place (and its garden) unless the strip really
## runs into it, where the platform itself asks for more room.
const OWNER := "platform_back"
static func leaves(clearance, ring: PackedVector2Array, margin: float) -> bool:
	if not clearance.clear_polygon(ring, margin, [OWNER]): return false
	if clearance.clear_polygon(ring, .1): return true
	# (The engine's point-in-polygon errs now and then so far from the origin, when its ray meets a corner of a small
	# ring: asked again from another corner. What really lies in the house's way is found from either.)
	var turned := ring.slice(2); turned.append_array(ring.slice(0, 2))
	return clearance.clear_polygon(turned, .1)
const STEP := 3.0
const EDGE := 2.02
const FOOT := .62          # how dark the floor is at the wall
static var _off := OS.get_environment("TRAIN_GAME_NO_PLATFORM_BACKS") == "1"

static func on() -> bool: return ON and not _off

## The strip of a face: {from (s of the first value), deep: [metres every 3 m], posts: [[s, metres out from the
## track] of masts that stand in it]}, or {}.
static func strip(station: Dictionary, road: String, side: float) -> Dictionary:
	if not on(): return {}
	var code := String(station.get("code", ""))
	return Table.STRIPS.get(code, Chennai.STRIPS.get(code, {})).get("%s%s" % [road, "+" if side > 0 else "-"], {})

## Metres of floor behind the back edge at s, straight between the values.
static func deep(row: Dictionary, s: float) -> float:
	if row.is_empty(): return 0.0
	var at := (s - float(row.from)) / STEP; var list: Array = row.deep
	if at <= 0.0 or at >= list.size() - 1: return 0.0
	var i := int(at)
	return lerpf(list[i], list[i + 1], at - i)

## The least of it between a and b.
static func least(row: Dictionary, a: float, b: float) -> float:
	if row.is_empty(): return 0.0
	var out := minf(deep(row, a), deep(row, b))
	var list: Array = row.deep
	for i in range(maxi(0, ceili((a - float(row.from)) / STEP)), floori((b - float(row.from)) / STEP) + 1):
		out = minf(out, float(list[i]) if i < list.size() else 0.0)
	return out

## The pieces of it that have any depth: [s0, s1, depth0, depth1].
static func pieces(row: Dictionary) -> Array:
	var out := []
	if row.is_empty(): return out
	for i in row.deep.size() - 1:
		if row.deep[i] > 0.0 or row.deep[i + 1] > 0.0: out.append([float(row.from) + i * STEP, float(row.from) + (i + 1) * STEP, float(row.deep[i]), float(row.deep[i + 1])])
	return out

## The floor, in the platform's own finish and counted on from it, so that its joints run through; and the wall
## it stands on. (A hair under the old floor and a little way under its edge, as station_apron.gd does it.)
static func draw(batch, geo, world, station: Dictionary, face: Dictionary, origin: Vector3) -> void:
	var row := strip(station, face.edge, face.platform_side)
	if row.is_empty(): return
	const Civil := preload("res://game/station_platform_civil.gd")
	const Dressing := preload("res://game/station_dressing.gd")
	var graph = world.graph
	var style: Dictionary = Dressing.main_floor(station) if Dressing.on() else Civil.floor_style(station)
	var sheds: Array = Civil.shed_runs(graph, station, face)
	var eaves: float = Civil.eaves_code(station, face); var phase: float = Civil.column_phase(sheds)
	var edge: float = EDGE + float(face.platform_width)
	for piece: Array in pieces(row):
		var p := []; var q := []; var uv := []; var shade := []; var away := Vector3.ZERO
		for k in 2:
			var s: float = piece[k]
			var c: Vector3 = graph.position_relative(face.edge, s, origin)
			var out: Vector3 = graph.tangent(face.edge, s, 1).cross(Vector3.UP) * float(face.platform_side)
			away += out
			p.append(c + out * (edge - .05) + Vector3.UP * 1.257)
			q.append(c + out * (edge + float(piece[2 + k])) + Vector3.UP * 1.257)
			uv.append([Vector2(edge - .05, s), Vector2(edge + float(piece[2 + k]), s)])
			var under: float = Civil.shade_at(sheds, s)
			shade.append([under, under * lerpf(1.0, .3, clampf(float(piece[2 + k]) / 2.0, 0.0, 1.0))])
		# (The last .7 m before the wall darken to its foot: dirt that no broom reaches.)
		var rows := []
		for t: float in [0.0, 1.0, 2.0]:
			var row_ := []
			for k in 2:
				var part: float = t * .5 if t != 1.0 else maxf(0.0, float(piece[2 + k]) - .7) / maxf(float(piece[2 + k]), .01)
				row_.append([p[k].lerp(q[k], part), uv[k][0].lerp(uv[k][1], part), lerpf(shade[k][0], shade[k][1], part)])
			rows.append(row_)
		var tint: Color = Civil.lin(style.tint)
		var st = batch.surface("platform")
		for t in 2:
			var c := [rows[t][0], rows[t][1], rows[t + 1][1], rows[t + 1][0]]; var dirt := [1.0, 1.0, FOOT, FOOT] if t == 1 else [1.0, 1.0, 1.0, 1.0]
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				if (c[tri[1]][0] - c[tri[0]][0]).cross(c[tri[2]][0] - c[tri[0]][0]).y > 0.0: tri = [tri[0], tri[2], tri[1]]
				for i: int in tri:
					st.set_normal(Vector3.UP); st.set_color(Color(tint.r * dirt[i], tint.g * dirt[i], tint.b * dirt[i], eaves)); st.set_uv(c[i][1])
					st.set_uv2(Vector2(float(style.id) + phase * .4, c[i][2])); st.add_vertex(c[i][0])
		st.set_uv2(Vector2.ZERO)   # (as floor_quad leaves it)
		var low := []
		for k in 2:
			var ground: float = geo.ground_at(q[k].x + origin.x, q[k].z + origin.z) - .2
			low.append(Vector3(q[k].x, minf(q[k].y - 1.44, ground), q[k].z))
		batch.quad("concrete", low[0], low[1], q[1], q[0], away.normalized())
