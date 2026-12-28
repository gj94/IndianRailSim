extends RefCounted
## The solid parts of the bridges that carry the railway (docs/rail-bridges.md): walls, piers, girders and slabs with
## a real thickness, all in one weathered material (game/shaders/bridge_structure.gdshader). Every face knows how far
## below its dripping edge it lies and how high over the ground or the water, for streaks, moss and the river's marks.
const KIND := "bridge_structure"
const STONE := Color(.90, .84, .76, 0.0)       # granite and laterite, squared and coursed
const CONCRETE := Color(.86, .84, .77, 1.0)
const NEW_CONCRETE := Color(1.05, 1.03, .97, 1.0)
const GREY := Color(.30, .34, .37, .5)          # Indian Railways' aluminium paint
const BLUE := Color(.035, .115, .29, .5)
const OXIDE := Color(.165, .062, .040, .5)      # red oxide, the undercoat of many an old span that never got its grey
const DULL := Color(.215, .225, .225, .5)       # grey paint of long ago
## The land itself, where a sheet of it closes the gap behind a wall. `at`: on the map.
static func earth(at: Vector2) -> Color: return Color(clampf(preload("res://game/scenery_regions.gd").dry_plain(at.x, at.y), 0.0, 1.0), 0, 0, .14)
const DARK := Color(.055, .052, .048, .5)       # bracing, walkway brackets, bearings
const NO_FOOT := -1000.0                        # a part that stands on nothing: no splash, no tide

## `foot`: the height its foot stands at; `wet`: that is the water's level.
static func face(batch, p: Array, n: Vector3, colour: Color, top: float, foot: float, wet: bool = false, normals: Array = []) -> void:
	var flat := absf(n.y) > .7
	var t := Vector3.RIGHT if flat else Vector3.UP.cross(n).normalized()
	var uv := []; var more := []
	for q: Vector3 in p:
		uv.append(Vector2(q.x, q.z) if flat else Vector2(q.dot(t), -q.y))
		more.append(Vector2(maxf(0.0, top - q.y), (q.y - foot if foot > NO_FOOT else 90.0) + (1000.0 if wet else 0.0)))
	for k in range(1, p.size() - 1): _tri(batch, [p[0], p[k], p[k + 1]], [n, n, n] if normals.is_empty() else [normals[0], normals[k], normals[k + 1]], colour, [uv[0], uv[k], uv[k + 1]], [more[0], more[k], more[k + 1]])

static func _tri(batch, p: Array, n: Array, colour: Color, uv: Array, more: Array) -> void:
	var cross: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
	if cross.length_squared() < .0000001: return
	var order := [0, 2, 1] if cross.dot(n[0]) > 0.0 else [0, 1, 2]
	if not batch.has_method("surface"):
		batch.triangle(KIND, p[0], p[1], p[2], n[0], colour, uv, more); return
	var st: SurfaceTool = batch.surface(KIND)
	for i: int in order:
		st.set_normal(n[i]); st.set_color(colour); st.set_uv(uv[i]); st.set_uv2(more[i]); st.add_vertex(p[i])

## A block: `at` its middle, `size` across, up and along in `basis`. `faces`: which to draw (x, y, z signs), all by default.
static func block(batch, at: Vector3, size: Vector3, basis: Basis, colour: Color, foot: float = NO_FOOT, wet: bool = false, floor_too: bool = true) -> void:
	var h := size * .5; var top := at.y + h.y
	for a in 3:
		for s: float in [-1.0, 1.0]:
			if a == 1 and s < 0.0 and not floor_too: continue
			var n := Vector3.ZERO; n[a] = s
			var u := Vector3.ZERO; u[(a + 1) % 3] = 1.0; var v := Vector3.ZERO; v[(a + 2) % 3] = 1.0
			var c := []
			for k: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]: c.append(at + basis * ((n + u * k[0] + v * k[1]) * h))
			face(batch, c, basis * n, colour, top, foot, wet)

## A bar from a to b, `wide` across and `deep` up.
static func bar(batch, a: Vector3, b: Vector3, wide: float, deep: float, colour: Color, ends: bool = false) -> void:
	var along := b - a
	if along.length_squared() < .0001: return
	along = along.normalized()
	var x := along.cross(Vector3.UP if absf(along.y) < .95 else Vector3.RIGHT).normalized(); var y := x.cross(along)
	var c := [x * wide * .5 + y * deep * .5, -x * wide * .5 + y * deep * .5, -x * wide * .5 - y * deep * .5, x * wide * .5 - y * deep * .5]
	var top := maxf(a.y, b.y) + deep * .5
	for k in 4:
		var q: Vector3 = c[k]; var r: Vector3 = c[(k + 1) % 4]
		face(batch, [a + q, b + q, b + r, a + r], (q + r).normalized(), colour, top, NO_FOOT)
	if ends:
		face(batch, c.map(func(v: Vector3) -> Vector3: return a + v), -along, colour, top, NO_FOOT)
		face(batch, c.map(func(v: Vector3) -> Vector3: return b + v), along, colour, top, NO_FOOT)

## A pier's plan: half its length across the track and half its thickness, with a nose at each end: 0 flat,
## else how far it stands out, pointed or (`round_nose`) round.
static func plan(across: float, along: float, left: float, right: float, round_nose: bool = false) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(across, -along)])
	if right > 0.0:
		if round_nose:
			for k in range(1, 6): out.append(Vector2(across + right * sin(PI * k / 6.0), -along * cos(PI * k / 6.0)))
		else: out.append(Vector2(across + right, 0.0))
	out.append(Vector2(across, along)); out.append(Vector2(-across, along))
	if left > 0.0:
		if round_nose:
			for k in range(1, 6): out.append(Vector2(-across - left * sin(PI * k / 6.0), along * cos(PI * k / 6.0)))
		else: out.append(Vector2(-across - left, 0.0))
	out.append(Vector2(-across, -along))
	return out

static func ring(radius: float, sides: int = 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in sides: out.append(Vector2(cos(TAU * k / sides), sin(TAU * k / sides)) * radius)
	return out

## A solid between level plans [[plan, y], ...] from the bottom up, all with as many corners. `smooth`: a round one.
static func loft(batch, at: Vector3, basis: Basis, rings: Array, colour: Color, foot: float, wet: bool = false, smooth: bool = false, lid: bool = true, below: bool = false) -> void:
	var top: float = rings[-1][1]
	for k in range(1, rings.size()):
		var a: PackedVector2Array = rings[k - 1][0]; var b: PackedVector2Array = rings[k][0]
		for i in a.size():
			var j := (i + 1) % a.size()
			var p := [_on(at, basis, a[i], rings[k - 1][1]), _on(at, basis, a[j], rings[k - 1][1]), _on(at, basis, b[j], rings[k][1]), _on(at, basis, b[i], rings[k][1])]
			var edge := a[j] - a[i]; var out := Vector2(edge.y, -edge.x).normalized()
			if out.dot(a[i] + a[j]) < 0.0: out = -out
			var normals := []
			if smooth:
				for q: Vector2 in [a[i], a[j], b[j], b[i]]: normals.append(basis * Vector3(q.x, 0, q.y).normalized())
			face(batch, p, (basis * Vector3(out.x, 0, out.y)).normalized(), colour, top, foot, wet, normals)
	if lid: face(batch, Array(rings[-1][0]).map(func(q: Vector2) -> Vector3: return _on(at, basis, q, top)), Vector3.UP, colour, top, foot, wet)
	if below: face(batch, Array(rings[0][0]).map(func(q: Vector2) -> Vector3: return _on(at, basis, q, rings[0][1])), Vector3.DOWN, colour, top, foot, wet)

static func _on(at: Vector3, basis: Basis, q: Vector2, y: float) -> Vector3:
	var p := at + basis * Vector3(q.x, 0, q.y)
	return Vector3(p.x, y, p.z)

## A section carried along the track. `frames`: [{p, r}] (point and right hand), `sections`: one closed section for all,
## or one a frame ([PackedVector2Array of (metres to the right, metres up)]); `caps`: its two ends closed.
static func sweep(batch, frames: Array, sections: Array, colour: Color, first: bool = true, last: bool = true, foot: float = NO_FOOT, wet: bool = false) -> void:
	var one: PackedVector2Array = sections[0]; var turn := 0.0
	for i in one.size(): turn += one[i].cross(one[(i + 1) % one.size()])
	var sign_value := 1.0 if turn > 0.0 else -1.0
	for k in range(1, frames.size()):
		var f: Dictionary = frames[k - 1]; var g: Dictionary = frames[k]
		var a: PackedVector2Array = sections[mini(k - 1, sections.size() - 1)]; var b: PackedVector2Array = sections[mini(k, sections.size() - 1)]
		var top := -INF
		for q: Vector2 in a: top = maxf(top, q.y)
		top += f.p.y
		for i in a.size():
			var j := (i + 1) % a.size()
			var edge := a[j] - a[i]
			if edge.length_squared() < .000001: edge = b[j] - b[i]
			if edge.length_squared() < .000001: continue
			var out := Vector2(edge.y, -edge.x).normalized() * sign_value
			face(batch, [_at(f, a[i]), _at(f, a[j]), _at(g, b[j]), _at(g, b[i])], ((f.r + g.r) * .5 * out.x + Vector3.UP * out.y).normalized(), colour, top, foot, wet)
	for end: Array in [[first, 0, -1.0], [last, -1, 1.0]]:
		if not end[0]: continue
		var f: Dictionary = frames[end[1]]; var section: PackedVector2Array = sections[end[1]] if sections.size() > 1 else sections[0]
		var n: Vector3 = Vector3.UP.cross(f.r).normalized() * end[2]
		var indices := Geometry2D.triangulate_polygon(section)
		for i in range(0, indices.size(), 3): face(batch, [_at(f, section[indices[i]]), _at(f, section[indices[i + 1]]), _at(f, section[indices[i + 2]])], n, colour, f.p.y, foot, wet)

static func _at(f: Dictionary, q: Vector2) -> Vector3: return f.p + f.r * q.x + Vector3.UP * q.y

## A thin plate standing across the track (a stiffener, a diaphragm's face), seen from both sides.
static func fin(batch, f: Dictionary, x0: float, x1: float, y0: float, y1: float, colour: Color) -> void:
	var n: Vector3 = Vector3.UP.cross(f.r).normalized()
	var c := [_at(f, Vector2(x0, y0)), _at(f, Vector2(x1, y0)), _at(f, Vector2(x1, y1)), _at(f, Vector2(x0, y1))]
	for s: float in [-1.0, 1.0]: face(batch, c.map(func(v: Vector3) -> Vector3: return v + n * s * .012), n * s, colour, f.p.y + y1, NO_FOOT)

## A wall from a to b (their heights are its top), its front towards `out`, with a coping. foot_a, foot_b: down to there.
static func wall(batch, a: Vector3, b: Vector3, foot_a: float, foot_b: float, out: Vector3, thick: float, colour: Color, ground: float, wet: bool = false, coping: bool = true, first: bool = true, last: bool = true, leaning: bool = true) -> void:
	var back := -out.normalized() * thick
	var fa := Vector3(a.x, foot_a, a.z); var fb := Vector3(b.x, foot_b, b.z)
	var top := maxf(a.y, b.y)
	# (it leans back a little, one in fifteen, as such walls do)
	var lean := out.normalized() * clampf(maxf(a.y - foot_a, b.y - foot_b) / 15.0, 0.0, .5) * (1.0 if leaning else 0.0)
	face(batch, [a, b, fb + lean, fa + lean], out.normalized(), colour, top, ground, wet)
	face(batch, [a + back, b + back, fb + back, fa + back], -out.normalized(), colour, top, ground, wet)
	var along := (b - a); along.y = 0.0; along = along.normalized()
	if first: face(batch, [a, a + back, fa + back, fa + lean], -along, colour, a.y, ground, wet)
	if last: face(batch, [b, b + back, fb + back, fb + lean], along, colour, b.y, ground, wet)
	if not coping: face(batch, [a, b, b + back, a + back], Vector3.UP, colour, top, ground, wet); return
	var over := out.normalized() * .09; var lid := Vector3.UP * .22; var cap := Color(CONCRETE.r, CONCRETE.g, CONCRETE.b, CONCRETE.a)
	face(batch, [a + over + lid, b + over + lid, b + back - over + lid, a + back - over + lid], Vector3.UP, cap, top + .22, NO_FOOT)
	face(batch, [a + over + lid, b + over + lid, b + over, a + over], out.normalized(), cap, top + .22, NO_FOOT)
	face(batch, [a + back - over + lid, b + back - over + lid, b + back - over, a + back - over], -out.normalized(), cap, top + .22, NO_FOOT)
	if first: face(batch, [a + over + lid, a + back - over + lid, a + back - over, a + over], -along, cap, top + .22, NO_FOOT)
	if last: face(batch, [b + over + lid, b + back - over + lid, b + back - over, b + over], along, cap, top + .22, NO_FOOT)
	face(batch, [a + over, b + over, b, a], Vector3.DOWN, cap, top + .22, NO_FOOT)

## Dressed stone laid on the ground: a sheet over [[Vector3, ...], ...] rows of places.
static func pitching(batch, rows: Array, colour: Color, wet_level: float = NO_FOOT) -> void:
	# (one slope, not facets: every corner has the mean of the faces round it)
	var bent := []
	for i in rows.size():
		var line := []
		for j in rows[i].size():
			var du: Vector3 = rows[i][mini(j + 1, rows[i].size() - 1)] - rows[i][maxi(j - 1, 0)]; var dv: Vector3 = rows[mini(i + 1, rows.size() - 1)][j] - rows[maxi(i - 1, 0)][j]
			var m := du.cross(dv).normalized()
			line.append(m if m.y >= 0.0 else -m)
		bent.append(line)
	for i in range(1, rows.size()):
		for j in range(1, rows[i].size()):
			var c := [rows[i - 1][j - 1], rows[i - 1][j], rows[i][j], rows[i][j - 1]]
			var n: Vector3 = (c[2] - c[0]).cross(c[1] - c[3]).normalized()
			if n.y < 0.0: n = -n
			face(batch, c, n, colour, c[0].y, wet_level if wet_level > NO_FOOT else c[2].y - .6, wet_level > NO_FOOT, [bent[i - 1][j - 1], bent[i - 1][j], bent[i][j], bent[i][j - 1]])
