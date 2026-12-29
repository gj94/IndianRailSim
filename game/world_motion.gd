extends Node
## The still things of the world, moving (agent motion, 13 Dec 2026, docs/world-motion.md).
##
## All the movement is on the GPU. Vertex shaders (game/shaders/world_motion.gdshaderinc):
## wind fronts travelling over paddy and verge, palms nodding and their fronds bobbing,
## banana leaves lifting, cloth on lines and poles, the slipstream of the player's train in
## the growth beside the track. Small shaders of their own: kitchen smoke and steam
## (world_motion_smoke), dawn mist (world_motion_mist), oil lamps, candles and strings of
## bulbs (world_motion_lamps), dry leaves in the train's wake (world_motion_wake, GPU
## particles). Windows that come on a few at a time and flicker (wm_window_on / _light).
##
## This script
##   - opts materials in (`opt_in`, `cloth`, `flag`), once, when they are made;
##   - places a tile's lamps, smoke and mist (`tile`, on the tile's builder thread: three
##     MultiMeshes at most, pure functions of the tile, tested);
##   - as a node (one, added by game/geographic_world.gd): once a frame tells the three
##     materials that grow beside the track where the nearest train is, and the wake where
##     to lift leaves (while a train moves; nothing when it stands), and once a second sets
##     the hour's smoke, lamps, mist and steam (a parameter only when it changes).
## TRAIN_GAME_NO_WORLD_MOTION=1 (read once, here) opts nothing in, places nothing and adds no
## node: the picture is then the one before this work. TRAIN_GAME_LIFE_STATS=1 prints this
## node's main-thread time (average and worst) every 20 s and when it leaves the tree.
const CLOTH_SHADER_PATH := "res://game/shaders/world_motion_cloth.gdshader"
const RANGE := 700.0        # a train farther from the eye than this throws no slipstream
const WAKE_SECONDS := 1.4   # how long the air behind the last coach keeps moving
const P_ON := &"world_motion"
const P_TRAIN := &"world_motion_train"   # vec4[3]: head and a third; two thirds and wake end; way, speed, rail level
const P_WAKE := &"wake_line"             # vec3[3]: the stretch the leaves lift from, the train's velocity

## Off for this run (read once at start).
static var off: bool = OS.get_environment("TRAIN_GAME_NO_WORLD_MOTION") == "1"
static var _lock := Mutex.new()
static var _slip: Array[WeakRef] = []          # materials that take the slipstream (the library's, held weakly: a journey's end frees them)
static var _slip_ids := {}
static var _slip_count := 0

## The live materials that take the slipstream (dead ones are dropped from the list).
static func slip_materials() -> Array[ShaderMaterial]:
	var live: Array[ShaderMaterial] = []
	_lock.lock()
	var kept: Array[WeakRef] = []
	_slip_ids.clear()
	for ref in _slip:
		var material := ref.get_ref() as ShaderMaterial
		if material == null: continue
		live.append(material); kept.append(ref); _slip_ids[material.get_instance_id()] = true
	_slip = kept
	_slip_count = kept.size()
	_lock.unlock()
	return live

## Takes a material off the slipstream's list (tests).
static func slip_forget(material: ShaderMaterial) -> void:
	_lock.lock()
	_slip = _slip.filter(func(ref: WeakRef) -> bool: return ref.get_ref() != material)
	_slip_ids.erase(material.get_instance_id())
	_slip_count = _slip.size()
	_lock.unlock()
static var _all: Array[WeakRef] = []           # every material opted in, for the floating origin
static var _ids := {}
static var _origin := Vector3.ZERO
## The tiles' lamps (0), smoke (1) and mist (2) are drawn only in their hours: the node sets
## `_want` once a second and shows or hides the tiles' MultiMeshes when an hour begins or
## ends (by day no lamp and no mist is drawn at all; the mist's shader reads the scene's
## depth, which the renderer then copies each frame, so it must not be in the picture by day).
static var _want: Array[bool] = [true, true, true]
static var _timed_ids := PackedInt64Array()
static var _timed_kinds := PackedByteArray()
static var _timed_count := 0
## A tile's builder registers its MultiMesh (the node is not yet in the tree).
static func _timed(node: Node3D, kind: int) -> void:
	node.visible = _want[kind]
	_lock.lock()
	_timed_ids.append(node.get_instance_id())
	_timed_kinds.append(kind)
	_timed_count = _timed_ids.size()
	_lock.unlock()
static var _tile_stats: bool = OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"
const P_ORIGIN := &"world_motion_origin"

static func enabled() -> bool:
	return not off

## How lit a room or a porch lamp is as the night comes on (0..1): each at its own moment
## (`pick` 0..1), the shader's wm_window_on(). Off: `night` itself, every light together.
static func window_on(night: float, pick: float) -> float:
	if off: return night
	return smoothstep(pick * .72, pick * .72 + .10, night)

## A material whose shader includes world_motion.gdshaderinc starts to move. `slipstream`:
## it also grows beside the track and is thrown about by the player's train. Safe from any
## thread; call it where the material is made.
static func opt_in(material: ShaderMaterial, slipstream: bool = false) -> ShaderMaterial:
	if off or material == null: return material
	material.set_shader_parameter(P_ON, 1.0)
	_lock.lock()
	material.set_shader_parameter(P_ORIGIN, _origin)
	var id := material.get_instance_id()
	if not _ids.has(id):
		_ids[id] = true
		_all.append(weakref(material))
	if slipstream and not _slip_ids.has(id):
		_slip_ids[id] = true
		_slip.append(weakref(material))
		_slip_count = _slip.size()
	_lock.unlock()
	return material

## The floating origin moved (game/geographic_world.gd rebase, main thread): the patterns
## that belong to the land (wind fronts, each tree's own pace, the mist's banks) stay put.
static func rebase(origin: Vector3) -> void:
	if off: return
	_lock.lock()
	_origin = origin
	var alive: Array[WeakRef] = []
	_ids.clear()
	for ref in _all:
		var material := ref.get_ref() as ShaderMaterial
		if material == null: continue
		material.set_shader_parameter(P_ORIGIN, origin)
		alive.append(ref)
		_ids[material.get_instance_id()] = true
	_all = alive
	_lock.unlock()

## A cloth material (game/shaders/world_motion_cloth.gdshader; its header says how the mesh
## marks the held edge). `flag`: it flies from a pole; otherwise it hangs from a line.
## `length` metres from the held edge to the free edge. One material can serve any number
## of pieces: give each its colour in the vertex colour and its seed in UV2.y.
static func cloth(flag: bool = false, length: float = 1.0, colour: Color = Color.WHITE, texture: Texture2D = null) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(CLOTH_SHADER_PATH)
	material.set_shader_parameter(&"flag", flag)
	material.set_shader_parameter(&"cloth_length", length)
	material.set_shader_parameter(&"albedo", colour)
	if texture != null: material.set_shader_parameter(&"albedo_texture", texture)
	return opt_in(material)

## A flag on a pole that streams downwind from its hoist (hangs limp in a lull). `pin`: a
## point on the hoist (the pole side), `free_dir`: unit vector from hoist to fly as the mesh
## is modelled, both in the mesh's own space; `length` hoist to fly, metres (world).
static func flag(length: float, pin: Vector3, free_dir: Vector3, colour: Color = Color.WHITE, texture: Texture2D = null) -> ShaderMaterial:
	var material := cloth(true, length, colour, texture)
	material.set_shader_parameter(&"streams", true)
	material.set_shader_parameter(&"use_uv2", false)
	material.set_shader_parameter(&"pin", pin)
	material.set_shader_parameter(&"free_dir", free_dir.normalized())
	return material

## A coconut palm's shadow caster moves as the palm does (game/trackside_assets.gd prepare,
## main thread): `parts` is the kind's shadow level. Only a position-only shadow mesh (one
## surface, no material) is dressed; where the shadow is cast by the palm's own model level
## it moves already. The crowns are scenery_library.gd's PALM_CROWNS (a test keeps them equal).
const PALM_CROWNS := {"Coconut_Tall_A": Vector3(.99, 11.74, 0.0), "Coconut_Leaning_B": Vector3(3.05, 8.70, 0.0), "Coconut_Juvenile_C": Vector3(.11, 2.28, 0.0)}
static func dress_shadow(kind: String, parts: Array) -> void:
	if off or not kind.contains("KL_LS_Coconut"): return
	var crown: Vector3 = PALM_CROWNS.Coconut_Tall_A
	for model: String in PALM_CROWNS:
		if kind.contains(model): crown = PALM_CROWNS[model]
	for part in parts:
		var mesh: Mesh = part.mesh
		if mesh == null or mesh.get_surface_count() != 1 or mesh.surface_get_material(0) != null: continue
		var material := ShaderMaterial.new()
		material.shader = load("res://game/shaders/world_motion_shadow.gdshader")
		material.set_shader_parameter(&"frond_crown", crown)
		mesh.surface_set_material(0, opt_in(material))

## The track gang's lookout's red flag (game/work_sites.gd _flag: a .42 x .32 m quad whose
## hoist is its left edge). One material for every lookout; main thread.
static var _lookout_flag: ShaderMaterial
static func lookout_flag() -> ShaderMaterial:
	if _lookout_flag == null:
		_lookout_flag = flag(.42, Vector3(-.21, 0, 0), Vector3.RIGHT, Color("c81e1e"))
		_lookout_flag.set_shader_parameter(&"roughness", .8)
		opt_in(_lookout_flag, true) # the lookout stands in the cess: his flag stands out in the passing train's wind
	return _lookout_flag

## A town shop's tarpaulin awning (game/kerala_towns.gd): tied along the slab (a0-a1), its
## outer edge (b0-b1) free to lift and flap. `tarp_material()` goes into the world's material
## table as "world_motion_tarp" (game/geographic_world.gd, main thread); `tarp()` draws one
## into a tile's mesh builder as a small grid, both faces, and says whether it did (false:
## the feature is off or the awning is tin, and the caller draws its plain quads).
const TARP := "world_motion_tarp"
static func tarp_material() -> ShaderMaterial:
	if off: return null
	var material := cloth(true, .86, Color(.8, .8, .8))
	material.set_shader_parameter(&"flutter", .55)
	material.set_shader_parameter(&"roughness", .7)
	material.set_shader_parameter(&"uv_marks_outward", true) # the drapes on compound walls share this surface
	return material

## The world's material table (game/geographic_world.gd _make_materials, main thread).
static func add_materials(materials: Dictionary) -> void:
	var material := tarp_material()
	if material != null: materials[TARP] = material
	# The paddy fields' shader shows the wind's fronts crossing the crop.
	if materials.get("paddy") is ShaderMaterial: opt_in(materials.paddy)

static func tarp(batch, materials, a0: Vector3, a1: Vector3, b1: Vector3, b0: Vector3, up: Vector3, colour: Color, seed: float) -> bool:
	# (`materials`: the tile's material table; a tile without one, as in a test, keeps its plain quads.)
	if off or colour.a > 0.0 or not materials is Dictionary or materials.get(TARP) == null: return false
	const ACROSS := 4
	const DOWN := 3
	for i in ACROSS:
		for j in DOWN:
			var u0 := float(i) / ACROSS; var u1 := float(i + 1) / ACROSS
			var v0 := float(j) / DOWN; var v1 := float(j + 1) / DOWN
			var p00 := a0.lerp(a1, u0).lerp(b0.lerp(b1, u0), v0); var p10 := a0.lerp(a1, u1).lerp(b0.lerp(b1, u1), v0)
			var p01 := a0.lerp(a1, u0).lerp(b0.lerp(b1, u0), v1); var p11 := a0.lerp(a1, u1).lerp(b0.lerp(b1, u1), v1)
			# UV2: x how free (0 along the slab), y the piece's seed, a little different across its width so it ripples.
			var s0 := fposmod(seed + u0 * .11, 1.0); var s1 := fposmod(seed + u1 * .11, 1.0)
			var c00 := Vector2(v0, s0); var c10 := Vector2(v0, s1); var c01 := Vector2(v1, s0); var c11 := Vector2(v1, s1)
			for face in [[p00, p10, p11, c00, c10, c11], [p00, p11, p01, c00, c11, c01]]:
				batch.triangle(TARP, face[0], face[1], face[2], up, colour, _FREE_UV, [face[3], face[4], face[5]])
				batch.triangle(TARP, face[0], face[2], face[1], -up, colour, _FREE_UV, [face[3], face[5], face[4]])
	return true

const _FREE_UV := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]       # flutters both ways (a tarp)
const _OUTWARD_UV := [Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT] # lifts off only (a drape on a wall)
const DRAPE_SHARE := .22
const DRAPES_MAX := 10    # a tile
const DRAPE_COLOURS := [Color(.62, .12, .20), Color(.14, .36, .58), Color(.78, .66, .20), Color(.80, .79, .74), Color(.16, .46, .36), Color(.70, .34, .50), Color(.82, .50, .16)]
## Whether the compound wall run from `a` to `b` (absolute x, z) has washing spread on it to
## dry, and where: {} or {from, to (0..1 along the run), colour, border, seed}. Pure.
static func drape_on(a: Vector2, b: Vector2) -> Dictionary:
	var length := a.distance_to(b)
	if length < 3.2: return {}
	var roll := _hash(a.x + b.x, a.y + b.y, 7001)
	if roll >= DRAPE_SHARE: return {}
	var width := lerpf(1.5, 2.6, _hash(a.x, b.y, 7007))
	var start := lerpf(.4, length - width - .4, _hash(b.x, a.y, 7013)) if length > width + .8 else .2
	var pick := int(_hash(a.x, a.y, 7019) * DRAPE_COLOURS.size()) % DRAPE_COLOURS.size()
	var main: Color = DRAPE_COLOURS[pick]
	# Washed out a little, as cotton in the sun; a sari's or a mundu's border in gold or a darker band.
	main = main * .82 + Color(.04, .04, .04)
	var border := Color(.80, .62, .20) if pick in [0, 3, 5] else main.darkened(.35)
	return {from = start / length, to = minf((start + width) / length, 1.0), colour = main, border = border, seed = _hash(b.x, b.y, 7027)}

## A sari, a sheet or a mundu spread over a compound wall to dry (game/kerala_roadside.gd,
## where it draws the wall from `a` to `b` (tile-local x, z), `height` tall and `thick`
## through): it lies over the top and hangs down both faces, and its hems lift in the wind.
## On a builder thread; draws into the tile's mesh builder on the tarp's cloth surface.
static func drape(c, a: Vector2, b: Vector2, height: float, thick: float) -> void:
	if off or c == null or not c.get("materials") is Dictionary or c.materials.get(TARP) == null: return
	var tile_root = c.get("root")
	if tile_root != null and int(tile_root.get_meta("world_motion_drapes", 0)) >= DRAPES_MAX: return
	var origin := Vector2(c.origin.x, c.origin.z)
	var plan := drape_on(a + origin, b + origin)
	if plan.is_empty(): return
	var from: Vector2 = a.lerp(b, plan.from); var to: Vector2 = a.lerp(b, plan.to)
	var along := (to - from).normalized()
	var out := Vector2(-along.y, along.x)
	var colour: Color = plan.colour; var border: Color = plan.border
	colour.a = 0; border.a = 0
	var hang := lerpf(.42, .62, float(plan.seed))
	const STEPS := 5
	# The wall's top is level over each 2.4 m of its run, at its highest ground (village_walls.gd):
	# the cloth lies at the highest of the tops it crosses.
	var top := -INF
	for i in STEPS + 1:
		var q := from.lerp(to, float(i) / STEPS)
		top = maxf(top, float(c._ground(q.x, q.y)))
	# Over the wall's coping and the posts between its panels (village_walls.gd: the coping
	# stands 7 cm over the wall and 4 cm out, a post 14 cm over and 5.5 cm out).
	top += height + .152
	for i in STEPS:
		var p0 := from.lerp(to, float(i) / STEPS); var p1 := from.lerp(to, float(i + 1) / STEPS)
		var y0: float = top; var y1: float = top
		var s0 := fposmod(float(plan.seed) + i * .07, 1.0); var s1 := fposmod(float(plan.seed) + (i + 1) * .07, 1.0)
		var half := thick * .5 + .07
		# Over the top: held, it does not move.
		var t00 := Vector3(p0.x - out.x * half, y0, p0.y - out.y * half); var t01 := Vector3(p0.x + out.x * half, y0, p0.y + out.y * half)
		var t10 := Vector3(p1.x - out.x * half, y1, p1.y - out.y * half); var t11 := Vector3(p1.x + out.x * half, y1, p1.y + out.y * half)
		var held0 := Vector2(0, s0); var held1 := Vector2(0, s1)
		batch_quad(c.batch, t00, t10, t11, t01, Vector3.UP, colour, [held0, held1, held1, held0])
		# Down each face, in two bands: the cloth, then its border at the hem.
		for side: float in [-1.0, 1.0]:
			var n := Vector3(out.x, 0, out.y) * side
			var e0 := t01 if side > 0.0 else t00; var e1 := t11 if side > 0.0 else t10
			var drop := hang * (1.0 if side > 0.0 else .8)
			var m0 := e0 - Vector3.UP * drop * .82; var m1 := e1 - Vector3.UP * drop * .82
			var h0 := e0 - Vector3.UP * drop; var h1 := e1 - Vector3.UP * drop
			batch_quad(c.batch, e0, e1, m1, m0, n, colour, [held0, held1, Vector2(.82, s1), Vector2(.82, s0)])
			batch_quad(c.batch, m0, m1, h1, h0, n, border, [Vector2(.82, s0), Vector2(.82, s1), Vector2(1, s1), Vector2(1, s0)])
	if tile_root != null:
		tile_root.set_meta("world_motion_drapes", int(tile_root.get_meta("world_motion_drapes", 0)) + 1)
		if _tile_stats and not tile_root.has_meta("world_motion_drape_at"): tile_root.set_meta("world_motion_drape_at", "xz:%.0f,%.0f" % [from.x + origin.x, from.y + origin.y])

## One quad of a drape: both windings, the one outward normal, UV marked "lifts off only".
static func batch_quad(batch, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, colour: Color, free: Array) -> void:
	batch.triangle(TARP, p0, p1, p2, normal, colour, _OUTWARD_UV, [free[0], free[1], free[2]])
	batch.triangle(TARP, p0, p2, p3, normal, colour, _OUTWARD_UV, [free[0], free[2], free[3]])
	batch.triangle(TARP, p0, p2, p1, normal, colour, _OUTWARD_UV, [free[0], free[2], free[1]])
	batch.triangle(TARP, p0, p3, p2, normal, colour, _OUTWARD_UV, [free[0], free[3], free[2]])

## Village props (game/village_scenery.gd prepare, main thread, before the builders): the
## washing on the two yard lines swings (their models' lines: x from, x to, height, dip, as
## tools/blender/scenery_village.py builds them), and the festoons' pennants get a cloth
## material of their own.
const WASHING_LINES := {"village_yard_wash": Vector4(-2.7, 2.75, 2.03, .24), "village_yard_line": Vector4(-3.27, 3.3, 2.14, .30),
	"village_petty_shop": Vector4(-.74, .74, 1.93, 0.0)}   # the snack strips hung under the shop's flap
const WASHING_LINES_Z := {"village_petty_shop": Vector2(-1.55, .08)}
## A seller's umbrella that rocks on its pole: the pole's x and z, the height its canopy
## starts, its radius (tools/blender/scenery_village.py village_lottery).
const UMBRELLAS := {"village_lottery": Vector4(0.0, 0.0, 1.9, 1.4)}
const BUNTING := "world_motion_bunting"
static func dress_village(library) -> void:
	if off or library == null: return
	for kind: String in WASHING_LINES.keys() + UMBRELLAS.keys():
		if not library.catalog.has(kind): continue
		for part in library.asset(kind):
			var mesh: Mesh = part.mesh
			for surface in mesh.get_surface_count():
				var source := mesh.surface_get_material(surface) as ShaderMaterial
				if source == null or source.shader == null or not source.shader.resource_path.ends_with("scenery_architecture.gdshader"): continue
				var moving: ShaderMaterial = source.duplicate()
				if WASHING_LINES.has(kind): moving.set_shader_parameter(&"cloth_line", WASHING_LINES[kind])
				if WASHING_LINES_Z.has(kind): moving.set_shader_parameter(&"cloth_line_z", WASHING_LINES_Z[kind])
				if UMBRELLAS.has(kind): moving.set_shader_parameter(&"cloth_rock", UMBRELLAS[kind])
				mesh.surface_set_material(surface, opt_in(moving))
	if not library.finishes.has(BUNTING):
		var pennants := cloth(true, .34)
		pennants.set_shader_parameter(&"roughness", .8)
		library.finishes[BUNTING] = pennants
	smoke_prepare()
	lamps_prepare()
	mist_prepare()

# --- dawn mist ----------------------------------------------------------------------------
const MIST_CELL := 48.0          # an absolute lattice over the map
const MIST_SIZE := 84.0          # one sheet's width: neighbours overlap into one layer
const MIST_REACH := 420.0        # metres from the line
static var _mist_mesh: ArrayMesh
static var _mist_material: ShaderMaterial

static func mist_prepare() -> void:
	if off or _mist_mesh != null: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_uv(corner); st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(corner.x - .5, 0, corner.y - .5))
	var mesh := st.commit()
	var material := ShaderMaterial.new()
	material.shader = load("res://game/shaders/world_motion_mist.gdshader")
	opt_in(material)
	mesh.surface_set_material(0, material)
	_mist_material = material
	_mist_mesh = mesh

## Whether mist lies on a kind of land (the tile's cover class: 2 farmland, 4 water; 0 open
## ground counts where it is flat and open, `open` 0..1).
static func mist_lies(land_class: int, open: float) -> bool:
	return land_class == 2 or land_class == 4 or (land_class == 0 and open > .6)

## The mist sheets of one 512 m tile at `origin`, on the absolute lattice: `land` a Callable
## (local x, z) -> [class, open], `ground` a Callable (absolute x, z) -> height, `rail` as for
## the smoke. Each: {at (local), seed, thick}.
static func mist_sources(origin: Vector3, land: Callable, ground: Callable, rail: Callable) -> Array:
	var out := []
	# One cell more than the tile each way: a lattice point is shifted up to 9 m, and belongs
	# to the tile it then lies in (so every point has exactly one tile).
	var x0 := int(floor(origin.x / MIST_CELL)) - 1; var z0 := int(floor(origin.z / MIST_CELL)) - 1
	for iz in range(z0, z0 + int(512.0 / MIST_CELL) + 4):
		for ix in range(x0, x0 + int(512.0 / MIST_CELL) + 4):
			var ax := ix * MIST_CELL + (_hash(ix, iz, 6101) - .5) * 18.0
			var az := iz * MIST_CELL + (_hash(ix, iz, 6103) - .5) * 18.0
			var lx := ax - origin.x; var lz := az - origin.z
			if lx < 0.0 or lz < 0.0 or lx >= 512.0 or lz >= 512.0: continue
			var cover: Array = land.call(lx, lz)
			if not mist_lies(int(cover[0]), float(cover[1])): continue
			# A bank of mist, not a lone disc: most of the places a cell away lie in it too.
			# (Five of the eight places round it, or it is the edge of a small patch.)
			var around := 0
			for step in [Vector2(MIST_CELL, 0), Vector2(-MIST_CELL, 0), Vector2(0, MIST_CELL), Vector2(0, -MIST_CELL), Vector2(MIST_CELL, MIST_CELL), Vector2(-MIST_CELL, MIST_CELL), Vector2(MIST_CELL, -MIST_CELL), Vector2(-MIST_CELL, -MIST_CELL)]:
				var near: Array = land.call(clampf(lx + step.x, 0.0, 511.0), clampf(lz + step.y, 0.0, 511.0))
				if mist_lies(int(near[0]), float(near[1])): around += 1
			if around < 5: continue
			if rail.is_valid() and float(rail.call(ax, az)) > MIST_REACH: continue
			var y := float(ground.call(ax, az))
			if not is_finite(y): continue
			out.append({at = Vector3(lx, y + .8, lz), cell = Vector2i(ix, iz), seed = _hash(ix, iz, 6107), thick = lerpf(.55, 1.0, _hash(ix, iz, 6113)) * (.25 + .09375 * around)})
	# No lone sheet (a white disc on the land): each keeps at least one neighbour on the lattice.
	var cells := {}
	for sheet in out: cells[sheet.cell] = true
	return out.filter(func(sheet: Dictionary) -> bool:
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if cells.has(sheet.cell + step): return true
		return false)

const HAZE := true               # the evening's smoke haze over clusters of houses
const HAZE_HOMES := 3            # houses in and round a 48 m cell for the haze to lie there
const HAZE_REACH := 300.0
## Where the evening's smoke lies: lattice cells with houses close together (`homes`: local
## x, z and floor height of each), as sheets about 6 m up. Each: {at, seed, thick, cell}.
static func haze_sources(origin: Vector3, homes: Array, rail: Callable) -> Array:
	var count := {}
	var height := {}
	for home: Vector3 in homes:
		var cell := Vector2i(roundi((home.x + origin.x) / MIST_CELL), roundi((home.z + origin.z) / MIST_CELL))
		count[cell] = int(count.get(cell, 0)) + 1
		height[cell] = maxf(float(height.get(cell, -INF)), home.y)
	var out := []
	for cell: Vector2i in count:
		var around: int = count[cell]
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]: around += int(count.get(cell + step, 0))
		if around < HAZE_HOMES: continue
		var ax := cell.x * MIST_CELL; var az := cell.y * MIST_CELL
		var lx := ax - origin.x; var lz := az - origin.z
		if lx < 0.0 or lz < 0.0 or lx >= 512.0 or lz >= 512.0: continue
		if rail.is_valid() and float(rail.call(ax, az)) > HAZE_REACH: continue
		out.append({at = Vector3(lx, float(height[cell]) + lerpf(5.5, 7.5, _hash(cell.x, cell.y, 6211)), lz), cell = cell, seed = _hash(cell.x, cell.y, 6203), thick = clampf(.35 + .12 * around, .5, 1.0)})
	return out

static func mist(c) -> void:
	if off or _mist_mesh == null or c == null or c.root == null: return
	var origin: Vector3 = c.origin
	var land := func(x: float, z: float) -> Array:
		var kind: int = c._class_at(x, z)
		return [kind, c.open_flat(c._relief_at(x, z)) if kind == 0 else 0.0]
	# The land's height; over mapped water its surface (the bed lies below it). Only water
	# cells look through the tile's water polygons.
	var ground := func(x: float, z: float) -> float:
		var height: float = c.geo.ground_at(x, z)
		var local := Vector2(x - origin.x, z - origin.z)
		if c._class_at(local.x, local.y) == 4:
			for water in c.water_levels:
				if c._inside(local - water.get("offset", Vector2.ZERO), water.geometry): return maxf(height, float(water.height))
		return height
	var rail := func(x: float, z: float) -> float: return c.geo.nearest_rail(x, z).distance
	var sources := mist_sources(origin, land, ground, rail) if preload("res://game/ground_mist.gd").OFF else [] # (these sheets keep the evening's smoke)
	var misty := sources.size()
	if HAZE:
		var homes := []
		for residence in c.rendered_buildings:
			if residence.detail.is_empty() or residence.detail.get("landmark", false): continue
			homes.append(Vector3(residence.centre.x, float(residence.get("floor_y", 0.0)), residence.centre.y))
		sources.append_array(haze_sources(origin, homes, rail))
	if sources.is_empty(): return
	var centre := Vector3.ZERO
	for source in sources: centre += source.at
	centre /= sources.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _mist_mesh
	mm.instance_count = sources.size()
	for i in sources.size():
		var source: Dictionary = sources[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(source.seed) * TAU).scaled(Vector3.ONE * MIST_SIZE), source.at - centre))
		mm.set_instance_custom_data(i, Color(source.seed, source.thick, 0.0 if i < misty else 1.0, 0))
	var node := MultiMeshInstance3D.new()
	node.name = "WorldMotionMist"
	node.position = centre
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = 1100.0
	node.set_meta("world_motion_mist", sources.size())
	_timed(node, 2)
	c.root.add_child(node)

## The evening's smoke haze (and a thinner one as the morning fires burn): still air only
## (the shader thins it in wind), none in rain.
static func haze_hour(hour: float, rain: float) -> float:
	var h := fposmod(hour, 24.0)
	var evening := smoothstep(16.8, 17.8, h) * (1.0 - smoothstep(19.0, 20.0, h))
	var morning := .6 * smoothstep(5.6, 6.3, h) * (1.0 - smoothstep(7.2, 8.2, h))
	return maxf(evening, morning) * (1.0 - smoothstep(.05, .35, rain))

## How much mist lies at an hour: from before sunrise, thickest about six, burnt off by
## eight; none in rain.
static func mist_hour(hour: float, rain: float) -> float:
	var h := fposmod(hour, 24.0)
	return smoothstep(4.6, 5.6, h) * (1.0 - smoothstep(6.9, 8.1, h)) * (1.0 - smoothstep(.05, .35, rain))

## Everything this work adds to one detailed tile (game/village_scenery.gd add, on a builder
## thread): the small lights, the smoke, the mist. Three MultiMeshes at most.
static func tile(c, plan: Array) -> void:
	if off or c == null or c.get("root") == null or c.get("rendered_buildings") == null: return # (a test's stand-in tile draws nothing)
	var began := Time.get_ticks_usec()
	lamps(c, plan)
	smoke(c, plan)
	mist(c)
	if _tile_stats and c.root != null:
		var counts := [0, 0, 0]
		for node in c.root.get_children():
			for i in 3:
				if node.has_meta(["world_motion_lamps", "world_motion_smoke", "world_motion_mist"][i]): counts[i] = int(node.get_meta(["world_motion_lamps", "world_motion_smoke", "world_motion_mist"][i]))
		# One place of each moving thing in the tile, to look at (tools/look.gd --at=xz:x,z).
		var places := {}
		for item in plan:
			var kind: String = item.get("kind", "")
			if kind in ["village_yard_wash", "village_yard_line", "village_shrine", "village_kurishupalli", "village_petty_shop", "village_yard_fuel", "village_lottery", "festoon"] and not places.has(kind):
				var at = item.get("at", item.get("a"))
				if at is Vector3: places[kind] = "xz:%.0f,%.0f" % [at.x + c.origin.x, at.z + c.origin.z]
				elif at is Vector2: places[kind] = "xz:%.0f,%.0f" % [at.x + c.origin.x, at.y + c.origin.z]
		if c.root.has_meta("world_motion_drape_at"): places["drape"] = c.root.get_meta("world_motion_drape_at")
		if c.root.has_meta("world_motion_bulbs_at"): places["bulbs"] = c.root.get_meta("world_motion_bulbs_at")
		for residence in c.rendered_buildings:
			if str(residence.detail.get("kind", "")) == "kerala_temple" and not places.has("temple"): places["temple"] = "xz:%.0f,%.0f" % [residence.centre.x + c.origin.x, residence.centre.y + c.origin.z]
		print("LIFESTATS world_motion tile at %.0f, %.0f: %d lamps, %d smoke and steam places, %d mist sheets, %d drapes, %.2f ms on its builder; %s" % [c.origin.x, c.origin.z, counts[0], counts[1], counts[2], int(c.root.get_meta("world_motion_drapes", 0)), (Time.get_ticks_usec() - began) / 1000.0, places])

# --- lamps: oil flames, candles, strings of bulbs -----------------------------------------
const LAMPS_MAX := 480           # lights a tile
const LAMPS_REACH := 320.0       # metres from the line
const SHRINE_LIT := .75          # of wayside shrines, tended this evening
const SHOP_STRING := .40         # of petty shops, a string of bulbs on the board
const CHAPEL_STRING := .35
static var _lamp_mesh: ArrayMesh
static var _lamp_material: ShaderMaterial

static func lamps_prepare() -> void:
	if off or _lamp_mesh != null: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_uv(corner); st.set_normal(Vector3.UP); st.add_vertex(Vector3(corner.x - .5, .5 - corner.y, 0))
	var mesh := st.commit()
	mesh.custom_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3)) # the shader keeps a far light a pixel and a half wide
	var material := ShaderMaterial.new()
	material.shader = load("res://game/shaders/world_motion_lamps.gdshader")
	material.render_priority = 2
	opt_in(material)
	mesh.surface_set_material(0, material)
	_lamp_material = material
	_lamp_mesh = mesh

## The small lights of one tile, a pure function of its plan and buildings (absolute map
## metres decide which are lit). Each: {at (local), kind (0 oil flame, 1 candle, 2 bulb),
## seed, size (m), place, colour}.
static func lamp_sources(plan: Array, buildings: Array, origin: Vector3, rail: Callable) -> Array:
	var out := []
	for item in plan:
		if out.size() >= LAMPS_MAX: break
		var kind: String = item.get("kind", "")
		if kind == "village_yard_fuel" or kind == "village_dump":
			# A heap that smoulders (the same dice as its smoke) shows its embers after dark, some of them.
			var where: Vector3 = item.at
			if _hash(where.x + origin.x, where.z + origin.z, 4111) < (HEAP_SHARE if kind == "village_yard_fuel" else DUMP_SHARE) * .5:
				var low := where + (Basis(Vector3.UP, float(item.get("angle", 0.0))) * Vector3(-.2, .22, -1.1) if kind == "village_yard_fuel" else Vector3(0, .2, 0))
				for k in 3: out.append({at = low + Vector3(cos(k * 2.1) * .22, .03 * k, sin(k * 2.1) * .22), kind = 0, seed = _hash(where.x + origin.x + k, where.z + origin.z, 5119), size = .06, place = 0.0, colour = 0.0})
			continue
		if kind != "village_shrine" and kind != "village_kurishupalli" and kind != "village_petty_shop": continue
		var at: Vector3 = item.at
		var ax := at.x + origin.x; var az := at.z + origin.z
		var basis := Basis(Vector3.UP, float(item.get("angle", 0.0)))
		var roll := _hash(ax, az, 5101)
		var seed := _hash(ax, az, 5107)
		match kind:
			"village_shrine":
				if roll >= SHRINE_LIT: continue
				# The brass lamp before the door and the stone lamp post's three tiers.
				out.append({at = at + basis * Vector3(0, 1.03, -.75), kind = 0, seed = seed, size = .075, place = 0.0, colour = 0.0})
				for tier in 3:
					for k in 4:
						var a := k * TAU / 4.0 + tier * .6
						out.append({at = at + basis * Vector3(.85 + cos(a) * .19, 1.28 + tier * .4, -.75 + sin(a) * .19), kind = 0, seed = fposmod(seed + tier * .31 + k * .17, 1.0), size = .045, place = 0.0, colour = 0.0})
			"village_kurishupalli":
				for i in 5:
					if _hash(ax + i, az, 5113) < .25: continue   # a candle burnt out
					out.append({at = at + basis * Vector3(-.25 + i * .12, 1.03 + .02 * (i % 2), -1.85), kind = 1, seed = fposmod(seed + i * .23, 1.0), size = .03, place = 0.0, colour = 0.0})
				if roll < CHAPEL_STRING:
					for i in 13: out.append({at = at + basis * Vector3(-1.32 + i * .22, 3.06, -1.06), kind = 2, seed = seed, size = .03, place = i / 13.0, colour = (i % 5) / 5.0 + .1})
			"village_petty_shop":
				if roll < SHOP_STRING:
					for i in 14: out.append({at = at + basis * Vector3(-1.3 + i * .2, 2.93, -.93), kind = 2, seed = seed, size = .028, place = i / 14.0, colour = (i % 5) / 5.0 + .1})
	for residence in buildings:
		if out.size() >= LAMPS_MAX: break
		var detail: Dictionary = residence.get("detail", {})
		if str(detail.get("kind", "")) != "kerala_temple": continue
		var position: Vector3 = detail.get("position", Vector3.ZERO)
		position.y = float(residence.get("floor_y", 0.0))
		if rail.is_valid() and float(rail.call(position.x + origin.x, position.z + origin.z)) > LAMPS_REACH: continue
		# The lamp tower (deepasthambam) beside the flagstaff: six brass tiers of wicks
		# (tools/blender/scenery_life.py), placed as the library places the model.
		var pose := Transform3D(Basis(Vector3.UP, float(detail.get("angle", 0.0))).scaled_local(detail.get("scale", Vector3.ONE)), position)
		var seed := _hash(position.x + origin.x, position.z + origin.z, 5201)
		for tier in 6:
			var r := .64 - tier * .08
			for k in 8:
				var a := k * TAU / 8.0 + tier * .39
				out.append({at = pose * Vector3(3.4 + cos(a) * r, 1.02 + tier * .5, -4.3 + sin(a) * r), kind = 0, seed = fposmod(seed + tier * .13 + k * .29, 1.0), size = .05, place = 0.0, colour = 0.0})
	if out.size() > LAMPS_MAX: out.resize(LAMPS_MAX)
	return out

static func lamps(c, plan: Array) -> void:
	if off or _lamp_mesh == null or c == null or c.root == null: return
	var origin: Vector3 = c.origin
	var rail := func(x: float, z: float) -> float: return c.geo.nearest_rail(x, z).distance
	var sources := lamp_sources(plan, c.rendered_buildings, origin, rail)
	if _tile_stats:
		for source in sources:
			if int(source.kind) == 2:
				c.root.set_meta("world_motion_bulbs_at", "xz:%.0f,%.0f" % [source.at.x + origin.x, source.at.z + origin.z])
				break
	if sources.is_empty(): return
	var centre := Vector3.ZERO
	for source in sources: centre += source.at
	centre /= sources.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _lamp_mesh
	mm.instance_count = sources.size()
	for i in sources.size():
		var source: Dictionary = sources[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(source.size)), source.at - centre))
		mm.set_instance_custom_data(i, Color(source.seed, source.kind, source.place, source.colour))
	var node := MultiMeshInstance3D.new()
	node.name = "WorldMotionLamps"
	node.position = centre
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = 900.0
	node.set_meta("world_motion_lamps", sources.size())
	_timed(node, 0)
	c.root.add_child(node)

## When the lamps are lit (the evening's worship and before dawn) and the strings of bulbs
## are on (from dusk until the shops shut).
static func lamp_hours(hour: float, rain: float) -> Vector2:
	var h := fposmod(hour, 24.0)
	var flames := maxf(smoothstep(17.3, 18.0, h) * (1.0 - smoothstep(21.5, 22.5, h)), smoothstep(4.4, 5.0, h) * (1.0 - smoothstep(6.6, 7.2, h)))
	var bulbs := maxf(smoothstep(17.6, 18.3, h), 0.0) * (1.0 - smoothstep(22.6, 23.4, h))
	return Vector2(flames * (1.0 - .7 * smoothstep(.3, .8, rain)), bulbs)

# --- smoke -------------------------------------------------------------------------------
const SMOKE_PUFFS := 16
const SMOKE_RANGE := 260.0
const SMOKE_REACH := 230.0       # sources farther from the line than this are not drawn
const SMOKE_MAX := 48            # sources a tile
const KITCHEN_SHARE := .30       # of houses, a kitchen fire that shows
const HEAP_SHARE := .45          # of fuel yards, a husk heap smouldering
const DUMP_SHARE := .35          # of rubbish heaps
const TEA_SHARE := .5            # of petty shops, tea on the boil
const STEAM_MAX := 90            # places a tile where a wet road or roof steams in the sun
const STEAM_REACH := 170.0       # metres from the line
const STEAM_STEP := 26.0         # metres along a road between them
static var _smoke_mesh: ArrayMesh
static var _smoke_material: ShaderMaterial

## Main thread, before the builders: the plume mesh (a column of puffs the shader moves) and
## its material.
static func smoke_prepare() -> void:
	if off or _smoke_mesh != null: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in SMOKE_PUFFS:
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(corner); st.set_uv2(Vector2(float(k) / SMOKE_PUFFS, 0)); st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(corner.x - .5, corner.y, 0) * .01)
	var mesh := st.commit()
	# Room for the plume's rise and its drift downwind (the shader places the puffs).
	mesh.custom_aabb = AABB(Vector3(-36, -1, -36), Vector3(72, 14, 72))
	var material := ShaderMaterial.new()
	material.shader = load("res://game/shaders/world_motion_smoke.gdshader")
	material.render_priority = 1
	opt_in(material)
	mesh.surface_set_material(0, material)
	_smoke_material = material
	_smoke_mesh = mesh

static func _hash(x: float, z: float, salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(x * 4.0), roundi(z * 4.0), salt)), 100000)) / 100000.0

## Where smoke rises in one tile: a pure function of the tile's plan and houses, in absolute
## map metres (so a rebuilt tile gives the same smoke). `plan`: the village plan's items
## ({kind, at, angle}); `buildings`: the tile's rendered buildings ({centre, floor_y, ring,
## detail}); `origin`: the tile's origin (absolute = local + origin); `rail`: a Callable
## (absolute x, z) -> metres to the nearest running line. Each source: {at (local), kind
## (0 kitchen, 1 heap), seed, thick, size}.
## `roads` (optional): the tile's road centre lines (PackedVector2Array each, local) and
## `ground` a Callable (absolute x, z) -> height: where steam lifts off wet tarmac after rain
## (kind 2); roofs near the line steam too.
static func smoke_sources(plan: Array, buildings: Array, origin: Vector3, rail: Callable, roads: Array = [], ground: Callable = Callable()) -> Array:
	var out := []
	var steam := []
	for line: PackedVector2Array in roads:
		var carried := 0.0
		for i in range(1, line.size()):
			var a := line[i - 1]; var b := line[i]
			var length := a.distance_to(b)
			if length < .5: continue
			var at := STEAM_STEP - carried
			while at <= length and steam.size() < STEAM_MAX:
				var p := a.lerp(b, at / length)
				at += STEAM_STEP
				if p.x < 0.0 or p.y < 0.0 or p.x >= 512.0 or p.y >= 512.0: continue
				var ax := p.x + origin.x; var az := p.y + origin.z
				if _hash(ax, az, 4301) > .65: continue
				if rail.is_valid() and float(rail.call(ax, az)) > STEAM_REACH: continue
				var y := float(ground.call(ax, az)) if ground.is_valid() else 0.0
				if not is_finite(y): continue
				steam.append({at = Vector3(p.x, y + .25, p.y), kind = 2, seed = _hash(ax, az, 4307), thick = lerpf(.5, 1.0, _hash(ax, az, 4311)), size = lerpf(1.0, 1.5, _hash(ax, az, 4313))})
			carried = fposmod(carried + length, STEAM_STEP)
	for item in plan:
		var kind: String = item.get("kind", "")
		if kind == "village_petty_shop":
			# Tea on the boil at about half the petty shops: a small plume over the counter, by day.
			var shop: Vector3 = item.at
			if _hash(shop.x + origin.x, shop.z + origin.z, 4141) < TEA_SHARE:
				out.append({at = shop + Basis(Vector3.UP, float(item.get("angle", 0.0))) * Vector3(.85, 1.45, -.75), kind = 1, seed = _hash(shop.x + origin.x, shop.z + origin.z, 4147), thick = .7, size = .3})
			continue
		if kind != "village_yard_fuel" and kind != "village_dump": continue
		var at: Vector3 = item.at
		var roll := _hash(at.x + origin.x, at.z + origin.z, 4111)
		if roll >= (HEAP_SHARE if kind == "village_yard_fuel" else DUMP_SHARE): continue
		# The husk heap in front of the wood stack (tools/blender/scenery_village.py); the dump's middle.
		var where := at + (Basis(Vector3.UP, float(item.get("angle", 0.0))) * Vector3(-.2, .35, -1.1) if kind == "village_yard_fuel" else Vector3(0, .3, 0))
		out.append({at = where, kind = 1, seed = _hash(at.x + origin.x, at.z + origin.z, 4127), thick = lerpf(.6, 1.0, roll * 2.0), size = lerpf(.5, .75, _hash(at.x + origin.x, at.z + origin.z, 4133))})
	for residence in buildings:
		if out.size() >= SMOKE_MAX: break
		var detail: Dictionary = residence.get("detail", {})
		if detail.is_empty() or detail.get("landmark", false): continue
		var centre: Vector2 = residence.centre
		var ax := centre.x + origin.x; var az := centre.y + origin.z
		if _hash(ax, az, 4201) >= KITCHEN_SHARE: continue
		var ring: PackedVector2Array = residence.get("ring", PackedVector2Array())
		var reach := 0.0
		for v in ring: reach = maxf(reach, (v - centre).length())
		if reach < 2.5 or reach > 11.0: continue   # a house, not a shed or a hall
		if rail.is_valid() and float(rail.call(ax, az)) > SMOKE_REACH: continue
		# The kitchen is at the back: away from the front, a third of the way out.
		var front: Vector2 = detail.get("front", Vector2.ZERO)
		if front.is_zero_approx() and detail.has("angle"):
			var a: float = detail.angle
			front = Vector2(-sin(a), -cos(a))
		var back := -front.normalized() * reach * .3 if not front.is_zero_approx() else Vector2.ZERO
		var p := centre + back
		out.append({at = Vector3(p.x, float(residence.get("floor_y", 0.0)) + 3.5, p.y), kind = 0, seed = _hash(ax, az, 4211), thick = lerpf(.55, 1.0, _hash(ax, az, 4219)), size = lerpf(.8, 1.15, _hash(ax, az, 4229))})
	# Roofs near the line steam after rain, too (only where roads were given: a real tile).
	if not roads.is_empty():
		for residence in buildings:
			if steam.size() >= STEAM_MAX: break
			var detail: Dictionary = residence.get("detail", {})
			if detail.is_empty(): continue
			var centre: Vector2 = residence.centre
			var ax := centre.x + origin.x; var az := centre.y + origin.z
			if _hash(ax, az, 4321) > .7: continue
			if rail.is_valid() and float(rail.call(ax, az)) > STEAM_REACH * .75: continue
			steam.append({at = Vector3(centre.x, float(residence.get("floor_y", 0.0)) + 3.9, centre.y), kind = 2, seed = _hash(ax, az, 4327), thick = lerpf(.5, .9, _hash(ax, az, 4331)), size = lerpf(.9, 1.3, _hash(ax, az, 4337))})
	out.append_array(steam)
	return out

## One tile's smoke (game/village_scenery.gd _draw, on a builder thread): one MultiMesh.
static func smoke(c, plan: Array) -> void:
	if off or _smoke_mesh == null or c == null or c.root == null: return
	var origin: Vector3 = c.origin
	var rail := func(x: float, z: float) -> float: return c.geo.nearest_rail(x, z).distance
	# The tile's paved roads' centre lines, for the steam off wet tarmac.
	var roads := []
	for feature in c.tile_features:
		if feature.kind != "road" or feature.tags.get("bridge", "no") != "no": continue
		if not str(feature.tags.get("highway", "")) in STEAM_ROADS: continue
		for line in c._lines(feature.geometry):
			var points := PackedVector2Array()
			for v in line: points.append(Vector2(v[0], v[1]))
			if points.size() > 1: roads.append(points)
	var ground := func(x: float, z: float) -> float: return c.geo.ground_at(x, z)
	var sources := smoke_sources(plan, c.rendered_buildings, origin, rail, roads, ground)
	if sources.is_empty(): return
	var centre := Vector3.ZERO
	for source in sources: centre += source.at
	centre /= sources.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _smoke_mesh
	mm.instance_count = sources.size()
	for i in sources.size():
		var source: Dictionary = sources[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(source.size)), source.at - centre))
		mm.set_instance_custom_data(i, Color(source.seed, source.kind, source.thick, 0))
	var node := MultiMeshInstance3D.new()
	node.name = "WorldMotionSmoke"
	node.position = centre
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = SMOKE_RANGE + 200.0
	node.set_meta("world_motion_smoke", sources.size())
	_timed(node, 1)
	c.root.add_child(node)

const STEAM_ROADS := ["motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "service", "living_street"]
## Steam off wet tarmac and tiles when the sun comes out after rain: the ground still wet, the
## rain over, by day, the cloud breaking.
static func steam_now(hour: float, rain: float, wetness: float, cover: float) -> float:
	var h := fposmod(hour, 24.0)
	var day := smoothstep(7.5, 9.0, h) * (1.0 - smoothstep(16.5, 18.0, h))
	return smoothstep(.25, .7, wetness) * (1.0 - smoothstep(.02, .15, rain)) * day * (1.0 - .75 * smoothstep(.5, 1.0, cover))

## How much cooking smoke the hour makes (breakfast, a little at midday, the evening meal)
## and how much the heaps smoulder (by day); both go out in rain.
static func smoke_hours(hour: float, rain: float) -> Vector2:
	var h := fposmod(hour, 24.0)
	var dry := 1.0 - smoothstep(.08, .45, rain)
	var kitchen := maxf(smoothstep(5.2, 6.2, h) * (1.0 - smoothstep(8.6, 9.6, h)), smoothstep(16.6, 17.6, h) * (1.0 - smoothstep(20.0, 21.0, h)))
	kitchen = maxf(kitchen, .4 * smoothstep(11.2, 11.8, h) * (1.0 - smoothstep(12.8, 13.4, h)))
	var heap := smoothstep(6.3, 7.5, h) * (1.0 - smoothstep(18.0, 19.2, h))
	return Vector2(kitchen, heap) * dry

## The world view calls this once (geographic_world.gd build): the node that feeds the
## slipstream. Nothing is added when the feature is off.
static func attach(parent: Node, world_view = null) -> Node:
	if off or parent == null: return null
	var node: Node = (load("res://game/world_motion.gd") as GDScript).new()
	node.name = "WorldMotion"
	node.set("_world_view", world_view)
	if world_view != null and world_view.get("coordinate_origin") is Vector3: rebase(world_view.coordinate_origin)
	parent.add_child(node)
	return node

# --- the slipstream feed ---------------------------------------------------------------
var _world_view = null           # game/geographic_world.gd: its day_night gives the hour
var _hours := Vector2(-1, -1)
var _lit := Vector2(-1, -1)
var _mist := -1.0
var _haze := -1.0
var _steam := -1.0
var _pass_clock := 0.0
var _timed_seen := -1
var _game: Node = null          # the node that holds train_views (game/main.gd), if any
var _looked := false
var _view = null                # the train view nearest the eye
var _train = null               # its Train (sim/train.gd: speed, m/s), if it has one
var _head: Node3D = null        # its head and tail cars, the two between them,
var _tail: Node3D = null
var _mid1: Node3D = null
var _mid2: Node3D = null
var _first: Node3D = null       # and the stretch of it beside the eye (the wake's leaves)
var _last_car: Node3D = null
var _odd := false
var _scan := 0.0
var _last := Vector3.ZERO
var _have_last := false
var _velocity := Vector3.ZERO
var _materials: Array[RID] = []
var _known := -1
var _sent_zero := false
var _stats := OS.get_environment("TRAIN_GAME_LIFE_STATS") == "1"
var _sum_us := 0
var _worst_us := 0
var _frames := 0
var _stat_clock := 0.0
var _did := ""                  # what this frame did beyond the ordinary (for the stats line)
var _worst_did := ""
## What was last sent, for tests and the debug line: [a, b, v].
var sent := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]

# --- leaves in the train's wake ----------------------------------------------------------
const WAKE_AMOUNT := 260
var _wake: GPUParticles3D
var _wake_material: ShaderMaterial

func _ready() -> void:
	if DisplayServer.get_name() == "headless": return
	_wake = GPUParticles3D.new()
	_wake.name = "Wake"
	_wake.amount = WAKE_AMOUNT
	_wake.lifetime = 2.6
	_wake.explosiveness = 0.0
	_wake.fixed_fps = 0
	_wake.interpolate = false
	_wake.local_coords = false
	_wake_material = ShaderMaterial.new()
	_wake_material.shader = load("res://game/shaders/world_motion_wake.gdshader")
	_wake.process_material = _wake_material
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var draw := ShaderMaterial.new()
	draw.shader = load("res://game/shaders/world_motion_wake_draw.gdshader")
	quad.material = draw
	_wake.draw_pass_1 = quad
	_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wake.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_wake.visibility_aabb = AABB(Vector3(-90, -6, -90), Vector3(180, 16, 180))
	_wake.top_level = true
	_wake.emitting = false
	_wake.visible = false
	add_child(_wake)

## Leaves lifted along the stretch `a` to `b` beside the track (world, at rail level) by a
## train moving at `velocity`; `strength` 0..1 how many. 0 stops it (those in the air land).
var _wake_stopped := -1.0
var _wake_strength := -1.0
var _wake_packed := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _train_packed := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var _near_car := 0
func wake(a: Vector3, b: Vector3, velocity: Vector3, strength: float) -> void:
	if _wake == null: return
	if strength <= .01 and not _wake.emitting and not _wake.visible: return
	var now := Time.get_ticks_msec() * .001
	if strength <= .01:
		if _wake.emitting:
			_wake.emitting = false
			_wake_stopped = now
			_wake_strength = -1.0
		elif _wake.visible and now - _wake_stopped > _wake.lifetime + .3:
			_wake.visible = false
		return
	if not _wake.emitting:
		if _stats: _did += "+ the wake's leaves starting "
		_wake.visible = true
		_wake.emitting = true
	_wake.global_position = (a + b) * .5
	var rid := _wake_material.get_rid()
	_wake_packed[0] = a; _wake_packed[1] = b; _wake_packed[2] = velocity
	RenderingServer.material_set_param(rid, P_WAKE, _wake_packed)
	if absf(strength - _wake_strength) > .02:
		# With the strength, now and then: the wind the leaves drift on.
		_wake_strength = strength
		RenderingServer.material_set_param(rid, &"strength", strength)
		RenderingServer.material_set_param(rid, &"wind", Vector3(WeatherState.wind.x, 0, WeatherState.wind.y))

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec() if _stats else 0
	if _stats: _did = ""
	_frame(delta)
	if _stats:
		var took := Time.get_ticks_usec() - began
		_sum_us += took; _frames += 1
		if took > _worst_us:
			_worst_us = took
			_worst_did = _did if not _did.is_empty() else "an ordinary frame" 
		_stat_clock += delta
		if _stat_clock >= 20.0:
			_stat_clock = 0.0
			_report()

func _exit_tree() -> void:
	if _stats: _report()

func _report() -> void:
	if _frames == 0: return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	print("LIFESTATS world_motion frames=%d avg_ms=%.4f worst_ms=%.4f (%s) materials=%d  slipstream %.1f m/s, head car at y %.2f, eye at y %.2f, wake %s strength %.2f beside car %d" % [_frames, _sum_us / float(_frames) / 1000.0, _worst_us / 1000.0, _worst_did.strip_edges(), _materials.size(),
		float(sent[2].z), float(sent[2].w), cam.global_position.y if cam != null else 0.0, "on" if _wake != null and _wake.emitting else "off", _wake_strength, _near_car])

## Look tools only (no weather node, no train): TRAIN_GAME_WORLD_MOTION_TEST="wind=8" blows
## a steady wind of that many m/s with gusts; "train=1" treats the camera as the head of a
## 200 m train running the way the camera moves. Both: "wind=8;train=1".
var _test := OS.get_environment("TRAIN_GAME_WORLD_MOTION_TEST")
var _test_phase := 0.0
var _test_eye := Vector3.ZERO
func _test_frame(delta: float) -> void:
	for part in _test.split(";"):
		var kv := part.split("=")
		if kv.size() != 2: continue
		if kv[0] == "wind":
			var mean := float(kv[1])
			var t := Time.get_ticks_msec() * .001
			var gust := clampf(.5 + .5 * sin(t * .9) * sin(t * .37 + 1.0), 0.0, 1.0)
			_test_phase = fmod(_test_phase + delta * (.82 + .12 * mean * (1.0 + 1.15 * gust)), TAU * 1000.0)
			var wind := Vector2(.88, -.47) * mean * (1.0 + .6 * gust)
			RenderingServer.global_shader_parameter_set(&"weather_wind", Vector4(wind.x, wind.y, gust, _test_phase))
		elif kv[0] == "train":
			var cam := get_viewport().get_camera_3d()
			if cam == null or delta <= 0.0: continue
			var eye := cam.global_position
			var step := (eye - _test_eye) / delta
			_test_eye = eye
			var speed := Vector2(step.x, step.z).length()
			if speed < 4.0 or speed > 120.0: continue
			var dir := Vector2(step.x, step.z) / speed
			var head := Vector2(eye.x, eye.z) + dir * 6.0
			var a := Vector4(head.x, head.y, head.x - dir.x * 70.0, head.y - dir.y * 70.0)
			var b := Vector4(head.x - dir.x * 140.0, head.y - dir.y * 140.0, head.x - dir.x * (200.0 + speed * WAKE_SECONDS), head.y - dir.y * (200.0 + speed * WAKE_SECONDS))
			var v := Vector4(dir.x, dir.y, speed, eye.y - 3.9)
			sent = [a, b, v]
			for m in slip_materials():
				m.set_shader_parameter(P_TRAIN, PackedVector4Array([a, b, v]))

func _frame(delta: float) -> void:
	if not _test.is_empty():
		_test_frame(delta)
		if _test.contains("train"): return
	if _known != _slip_count:
		_materials.clear()
		for m in slip_materials(): _materials.append(m.get_rid())
		_known = _slip_count
		_sent_zero = false
	_scan -= delta
	if _scan <= 0.0:
		_scan = 1.0
		if _stats: _did += "the once-a-second look for the nearest train and the hour "
		_choose()
		_slow()
	# A standing train (by the railway's own figure) with nothing left to settle: nothing to do.
	if _train != null and _sent_zero and (_wake == null or not _wake.visible) and float(_train.speed) < 3.0:
		_have_last = false
		_velocity = Vector3.ZERO
		return
	var speed := 0.0
	var a := Vector4.ZERO; var b := Vector4.ZERO; var v := Vector4.ZERO
	if _head != null and is_instance_valid(_head) and is_instance_valid(_tail):
		var h := _head.global_position
		if _have_last and delta > .0005:
			var step := (h - _last) / delta
			# A jump of the floating origin is not movement.
			if step.length() < 120.0: _velocity = _velocity.lerp(step, clampf(delta / .2, 0.0, 1.0))
		_last = h; _have_last = true
		speed = Vector2(_velocity.x, _velocity.z).length()
		# The train's place goes to the shaders every other frame (at 110 km/h half a metre of
		# lag in a slipstream seven metres wide); its speed is followed every frame.
		_odd = not _odd
		if _odd and speed >= 4.0 and not _sent_zero: return
		if speed >= 4.0:
			var dir := Vector2(_velocity.x, _velocity.z) / speed
			var t := _tail.global_position
			var p1 := _mid1.global_position if is_instance_valid(_mid1) else h.lerp(t, .33)
			var p2 := _mid2.global_position if is_instance_valid(_mid2) else h.lerp(t, .66)
			# The head car's nose is half a car ahead of its middle; the wake trails the tail.
			var nose := Vector2(h.x, h.z) + dir * 11.0
			var wake_end := Vector2(t.x, t.z) - dir * (11.0 + speed * WAKE_SECONDS)
			a = Vector4(nose.x, nose.y, p1.x, p1.z)
			b = Vector4(p2.x, p2.z, wake_end.x, wake_end.y)
			v = Vector4(dir.x, dir.y, speed, h.y)
			# The wake's leaves beside the few cars nearest the eye (a short chord, so it
			# stays in the cess on a curve), in dry weather only.
			if _wake != null and speed > 10.0 and is_instance_valid(_first) and is_instance_valid(_last_car):
				wake(_first.global_position, _last_car.global_position, _velocity, clampf((speed - 10.0) / 20.0, 0.0, .85) * (1.0 - smoothstep(.15, .5, WeatherState.wetness)))
	if speed <= 10.0: wake(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0)
	if _materials.is_empty(): return
	if speed < 4.0:
		if _sent_zero: return
		_sent_zero = true
	else:
		_sent_zero = false
	sent[0] = a; sent[1] = b; sent[2] = v
	_train_packed[0] = a; _train_packed[1] = b; _train_packed[2] = v
	for rid in _materials:
		RenderingServer.material_set_param(rid, P_TRAIN, _train_packed)

## Once a second: the hour's smoke, lamps, mist and steam.
const WeatherState := preload("res://game/weather_state.gd")
func _slow() -> void:
	if _smoke_material == null: return
	var hour := 7.0
	if _world_view != null and _world_view.get("day_night") != null and not _world_view.day_night.state.is_empty():
		hour = float(_world_view.day_night.state.get("hour", 7.0))
	var hours := smoke_hours(hour, WeatherState.rain)
	if hours.distance_to(_hours) >= .01:
		_hours = hours
		_smoke_material.set_shader_parameter(&"smoke_kitchen", hours.x)
		_smoke_material.set_shader_parameter(&"smoke_heap", hours.y)
	var steam := steam_now(hour, WeatherState.rain, WeatherState.wetness, WeatherState.cover)
	if absf(steam - _steam) >= .01:
		_steam = steam
		_smoke_material.set_shader_parameter(&"smoke_steam", steam)
	var lies := mist_hour(hour, WeatherState.rain) if preload("res://game/ground_mist.gd").OFF else 0.0 # (that mist lies there now, docs/ground-mist.md)
	if _mist_material != null and absf(lies - _mist) >= .01:
		_mist = lies
		_mist_material.set_shader_parameter(&"mist_on", lies)
	var hangs := haze_hour(hour, WeatherState.rain)
	if _mist_material != null and absf(hangs - _haze) >= .01:
		_haze = hangs
		_mist_material.set_shader_parameter(&"mist_evening", hangs)
	var lit := lamp_hours(hour, WeatherState.rain)
	if _lamp_material != null and lit.distance_to(_lit) >= .01:
		_lit = lit
		_lamp_material.set_shader_parameter(&"lamps_flames", lit.x)
		_lamp_material.set_shader_parameter(&"lamps_bulbs", lit.y)
	# The tiles' lamps, smoke and mist are in the picture only in their hours.
	var want_lamps := lit.x > 0.0 or lit.y > 0.0
	var want_smoke := hours.x > 0.0 or hours.y > 0.0 or steam > 0.0
	var want_mist := lies > 0.0 or hangs > 0.0
	_pass_clock += 1.0
	# At once when an hour begins or ends; for tiles that arrived since, every 2 s while they
	# stream in and every 10 s otherwise (a pass looks at every registered node).
	if want_lamps != _want[0] or want_smoke != _want[1] or want_mist != _want[2] or (_timed_count != _timed_seen and _pass_clock >= 2.0) or _pass_clock >= 10.0:
		_want[0] = want_lamps; _want[1] = want_smoke; _want[2] = want_mist
		_pass_clock = 0.0
		if _stats: _did += "+ a pass over %d tile nodes " % _timed_count
		_show_timed()

## Shows or hides every registered tile MultiMesh that is in the tree (one a tile and kind;
## freed ones drop out of the list).
func _show_timed() -> void:
	_lock.lock()
	var ids := PackedInt64Array(); var kinds := PackedByteArray()
	for i in _timed_ids.size():
		var node := instance_from_id(_timed_ids[i]) as Node3D
		if node == null: continue
		ids.append(_timed_ids[i]); kinds.append(_timed_kinds[i])
		if node.is_inside_tree() and node.visible != _want[_timed_kinds[i]]: node.visible = _want[_timed_kinds[i]]
	_timed_ids = ids; _timed_kinds = kinds
	_timed_count = ids.size(); _timed_seen = _timed_count
	_lock.unlock()

## The drawn train nearest the eye, a moving one first (the player's own when riding it).
func _choose() -> void:
	if not _looked:
		_looked = true
		var node := get_parent()
		while node != null:
			if node.get("train_views") is Dictionary:
				_game = node
				break
			node = node.get_parent()
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var best = null
	if _game != null and cam != null:
		var eye := cam.global_position
		var nearest := RANGE
		var views: Dictionary = _game.get("train_views")
		for id in views:
			var view = views[id]
			if view == null: continue
			var its_cars = view.get("cars")
			if not its_cars is Array or its_cars.is_empty(): continue
			var car = its_cars[0]
			if not is_instance_valid(car): continue
			var d: float = (car as Node3D).global_position.distance_to(eye)
			if d > RANGE: continue
			# A moving train before a standing one (from a platform beside your own stopped
			# train, the express running through on the next road is the one that blows).
			var train = view.get("train")
			if train != null and float(train.get("speed")) > 4.0: d -= RANGE
			if d < nearest:
				nearest = d; best = view
	# The car of that train nearest the eye, for the wake's leaves.
	if best != null and cam != null:
		var eye := cam.global_position
		var least := INF
		for i in best.cars.size():
			var car = best.cars[i]
			if not is_instance_valid(car): continue
			var d: float = (car as Node3D).global_position.distance_squared_to(eye)
			if d < least:
				least = d; _near_car = i
	_bind(best)

## Takes a train's view as the one that blows: its Train (for its speed) and the cars the
## frame needs (head, tail, the two between, the stretch beside the eye), held as typed nodes
## so the frame does no look-ups. Called once a second with the nearest train (and by tests).
func _bind(view) -> void:
	if view != _view:
		_have_last = false
		_velocity = Vector3.ZERO
	_view = view
	_head = null; _tail = null; _mid1 = null; _mid2 = null; _first = null; _last_car = null
	_train = view.get("train") if view != null else null
	if view == null: return
	var cars: Array = view.cars
	var n := cars.size()
	if n == 0: return
	for car in cars:
		if not is_instance_valid(car): return
	_head = cars[0] as Node3D; _tail = cars[n - 1] as Node3D
	_mid1 = cars[(n - 1) / 3] as Node3D; _mid2 = cars[(2 * (n - 1)) / 3] as Node3D
	_first = cars[clampi(_near_car - 1, 0, n - 1)] as Node3D; _last_car = cars[clampi(_near_car + 2, 0, n - 1)] as Node3D
