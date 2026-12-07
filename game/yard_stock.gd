extends RefCounted
## Stabled stock for the yards (game/yard_scenery.gd, docs/yard-scenery.md): each fleet
## model is drawn as a low hull (about 70 triangles) wearing the model's own picture,
## baked once from the side, from above and from both ends (tools/bake_yard_stock.gd,
## assets/textures/yard_stock/). No interiors, no scripts, no per-vehicle nodes: the
## yards draw every vehicle of a model in one MultiMesh. The fleet's models and
## materials are only read, by the bake.
##
## The hull is the model's cross-section, extruded along the body: the lower part
## (bogies, underframe) set in from the body side, the body side, the roof. Its sides
## take the side picture (the -x side the +x side's, turned end for end, as the
## coaches are alike that way), the roof the picture from above, the body ends the end
## pictures. Beyond the body ends flat cards carry the couplers, buffers and gangway
## bellows; above the roof a card along the middle carries pantographs and horns.
const ROOT := "res://assets/textures/yard_stock/"
const ATLAS := 1024.0
## Cross-sections (metres over rail top, half-widths): body side `half` from the body
## bottom `bottom` to the eave, the roof to `top`, the lower part at `inset`; a hood
## unit has a walkway (`walkway` wide at `deck`) and its hood at `half`. `body`: half
## the body's length (the rest of the length is couplers, buffers and bellows).
const PROFILES := {
	"lhb": {half = 1.62, inset = 1.25, bottom = 1.22, eave = 3.56, top = 4.05, body = 11.78},
	"icf": {half = 1.62, inset = 1.25, bottom = 1.03, eave = 3.40, top = 4.01, body = 10.68},
	"memu": {half = 1.62, inset = 1.2, bottom = 1.0, eave = 3.5, top = 3.95, body = 10.68},
	"wap7": {half = 1.55, inset = 1.3, bottom = 1.37, eave = 3.6, top = 3.92, body = 9.6},
	"wag9": {half = 1.52, inset = 1.3, bottom = 1.35, eave = 3.6, top = 3.92, body = 9.6},
	"wdm3d": {half = 1.05, inset = 1.3, bottom = 1.31, walkway = 1.47, deck = 1.6, eave = 3.9, top = 4.08, body = 8.68},
}
static var _catalog := {}
static var _meshes := {}
static var _materials := {}
static var _mutex := Mutex.new()

static func catalog() -> Dictionary:
	_mutex.lock()
	if _catalog.is_empty() and FileAccess.file_exists(ROOT + "catalog.json"):
		_catalog = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "catalog.json"))
	var found := _catalog
	_mutex.unlock()
	return found

static func family(model: String) -> String:
	if model.begins_with("lhb_"):return "lhb"
	if model.begins_with("icf_"):return "icf"
	if model == "ir_memu_dmc":return "memu"
	if model == "ir_wdm3d":return "wdm3d"
	return model

static func available(model: String) -> bool:
	return catalog().has(model) and PROFILES.has(family(model)) and ResourceLoader.exists(ROOT + model + ".png")

## Coupled length of a vehicle (the simulation's own figure).
static func pitch(model: String) -> float:
	return float(preload("res://sim/stock/ported_stock.gd").geometry(model).pitch)

## The vehicle's material: its atlas on the stock shader. One per model, shared.
static func material(model: String) -> ShaderMaterial:
	_mutex.lock()
	var found: ShaderMaterial = _materials.get(model)
	_mutex.unlock()
	if found != null:return found
	var made := ShaderMaterial.new()
	made.shader = preload("res://game/shaders/yard_stock.gdshader")
	made.set_shader_parameter("atlas", load(ROOT + model + ".png"))
	made.set_shader_parameter("flood", maxf(_flood, 0.0))
	_mutex.lock()
	if not _materials.has(model):_materials[model] = made
	found = _materials[model]
	_mutex.unlock()
	return found

## Night: how much of the floodlights the stock shows (0 by day); main thread.
static var _flood := -1.0
static func set_flood(level: float) -> void:
	if is_equal_approx(level, _flood):return
	_flood = level
	_mutex.lock()
	var made := _materials.values()
	_mutex.unlock()
	for m: ShaderMaterial in made:m.set_shader_parameter("flood", level)

## The hull mesh of a model, origin at the rail top under the body centre, +z along
## the model's own length (as the fleet models). Made once, shared.
static func mesh(model: String) -> ArrayMesh:
	_mutex.lock()
	var found: ArrayMesh = _meshes.get(model)
	_mutex.unlock()
	if found != null:return found
	var made := _hull(catalog()[model], PROFILES[family(model)])
	made.surface_set_material(0, material(model))
	_mutex.lock()
	if not _meshes.has(model):_meshes[model] = made
	found = _meshes[model]
	_mutex.unlock()
	return found

## Cross-section points on the +x side, from the bottom up to the roof's middle.
static func section(p: Dictionary) -> Array:
	var pts := [Vector2(p.inset, .06), Vector2(p.inset, p.bottom)]
	if p.has("walkway"):
		pts += [Vector2(p.walkway, p.bottom), Vector2(p.walkway, p.deck), Vector2(p.half, p.deck)]
	else:
		pts.append(Vector2(p.half, p.bottom))
	pts += [Vector2(p.half, p.eave), Vector2(p.half - .14, p.eave + .2), Vector2(p.half * .55, p.top - .05), Vector2(0, p.top)]
	return pts

static func _hull(e: Dictionary, p: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zlo: float = e.z[0]; var zhi: float = e.z[1]
	var mid := (zlo + zhi) * .5
	var body: float = minf(float(p.body), (zhi - zlo) * .5)
	var b0 := mid - body; var b1 := mid + body
	var pts := section(p)
	for side: float in [1.0, -1.0]:
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]; var b: Vector2 = pts[i]
			var d := b - a
			var n := Vector2(d.y, -d.x).normalized()
			var roof := n.y > .6
			for piece in ([[b0, b1]] if roof else [[b0, mid], [mid, b1]]):
				var corners := [Vector3(a.x * side, a.y, piece[0]), Vector3(b.x * side, b.y, piece[0]), Vector3(b.x * side, b.y, piece[1]), Vector3(a.x * side, a.y, piece[1])]
				var normal := Vector3(n.x * side, n.y, 0)
				_quad(st, e, corners, normal, "roof" if roof else "side", side, 1.0)
	# Couplers, buffers and bellows beyond the body ends: flat side cards whose back
	# faces stay see-through (vertex colour 0), and the end pictures on the body ends.
	var half: float = p.get("walkway", p.half)
	for side: float in [1.0, -1.0]:
		for piece in [[zlo, b0], [b1, zhi]]:
			var x: float = half * side
			var corners := [Vector3(x, 0, piece[0]), Vector3(x, e.height, piece[0]), Vector3(x, e.height, piece[1]), Vector3(x, 0, piece[1])]
			_quad(st, e, corners, Vector3(side, 0, 0), "side", side, 0.0)
	var xlo: float = e.x[0]; var xhi: float = e.x[1]
	_quad(st, e, [Vector3(xlo, 0, b0), Vector3(xlo, e.height, b0), Vector3(xhi, e.height, b0), Vector3(xhi, 0, b0)], Vector3.FORWARD, "front", 1.0, 0.0)
	_quad(st, e, [Vector3(xlo, 0, b1), Vector3(xlo, e.height, b1), Vector3(xhi, e.height, b1), Vector3(xhi, 0, b1)], Vector3.BACK, "back", 1.0, 0.0)
	# Pantographs, horns and roof gear above the roof line: a card along the middle.
	if e.height > p.top + .12:
		for side: float in [1.0, -1.0]:
			for piece in [[zlo, mid], [mid, zhi]]:
				var x := .01 * side
				var corners := [Vector3(x, p.top - .25, piece[0]), Vector3(x, e.height, piece[0]), Vector3(x, e.height, piece[1]), Vector3(x, p.top - .25, piece[1])]
				_quad(st, e, corners, Vector3(side, 0, 0), "side", side, 0.0)
	st.index()
	return st.commit()

## Adds one quad (corners in order around it), facing `normal`, with atlas coordinates
## from the picture `view`. `solid` (vertex colour): 1 its back face is the dark inside,
## 0 its back face is cut out like its front.
static func _quad(st: SurfaceTool, e: Dictionary, corners: Array, normal: Vector3, view: String, side: float, solid: float) -> void:
	var uv := []
	var mid: float = (float(e.z[0]) + float(e.z[1])) * .5
	# A side quad lies in one half of the length: that half's picture, by its centre.
	var centre := 0.0
	for c: Vector3 in corners:centre += c.z * .25
	if side < 0:centre = float(e.z[0]) + float(e.z[1]) - centre
	var back_half := centre > mid
	for c: Vector3 in corners:
		uv.append(_uv(e, c, view, side, back_half))
	var order := [0, 1, 2, 0, 2, 3]
	var a: Vector3 = corners[0]; var b: Vector3 = corners[1]; var c: Vector3 = corners[2]
	if (b - a).cross(c - a).dot(normal) > 0:order = [0, 2, 1, 0, 3, 2]
	for k: int in order:
		st.set_normal(normal)
		st.set_color(Color(solid, solid, solid))
		st.set_uv(uv[k])
		st.add_vertex(corners[k])

static func _uv(e: Dictionary, c: Vector3, view: String, side: float, back_half: bool) -> Vector2:
	var s: float = e.scale
	var mid: float = (float(e.z[0]) + float(e.z[1])) * .5
	var r: Array
	var col := 0.0; var row := 0.0
	match view:
		"roof":
			r = e.roof
			col = (c.z - float(e.z[0])) / float(e.length) * float(r[2])
			row = (float(e.x[1]) - c.x) / float(e.width) * float(r[3])
		"front":
			r = e.front
			col = (float(e.x[1]) - c.x) / float(e.width) * float(r[2])
			row = (float(e.height) - c.y) / float(e.height) * float(r[3])
		"back":
			r = e.back
			col = (c.x - float(e.x[0])) / float(e.width) * float(r[2])
			row = (float(e.height) - c.y) / float(e.height) * float(r[3])
		_:
			# The +x side as seen from +x (screen right is -z); the -x side takes it turned end for end.
			var z: float = c.z if side > 0 else float(e.z[0]) + float(e.z[1]) - c.z
			if back_half:
				r = e.side_back; col = (float(e.z[1]) - z) * s
			else:
				r = e.side_front; col = (mid - z) * s
			row = (float(e.height) - c.y) * s
	col = clampf(col, .5, float(r[2]) - .5); row = clampf(row, .5, float(r[3]) - .5)
	return Vector2((float(r[0]) + col) / ATLAS, (float(r[1]) + row) / ATLAS)
