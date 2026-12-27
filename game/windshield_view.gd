extends Node3D
## Water on one cab's windscreen, and its wipers (presentation only; docs/windshield-rain.md).
##
## Lives under the cab's model. Since 26 December 2026 the water is one height map worked out on the
## GPU (game/glass_water.gd) and drawn by one overlay (game/shaders/glass_water.gdshader): `water`.
## What follows is the water before it, `drops`, kept for where there is no compute (headless, the
## Compatibility renderer) and for comparing (--glass-water=old).
## Three layers, drawn over the glass from inside:
##  - the drops: game/glass_drops.gd simulates them 30 times a second on a worker thread; a
##    MultiMesh of small quads lying on the glass draws each one as a lens
##    (game/shaders/glass_drop.gdshader), moved on between steps by its velocity;
##  - the film: a pair of float viewports (game/shaders/windshield_state.gdshader) keeps the mist
##    of micro-droplets, the wiper smear and the running sheet over the glass, at a few mm a texel;
##  - the overlay: the windscreen's own triangles drawn again with
##    game/shaders/windshield_film.gdshader, which refracts and blurs the view through that film
##    and blooms and streaks the lights behind it.
## The wipers (game/cab_wipers.gd) turn whenever this exists; the water is worked out only while
## you sit in this cab (`cab_visible`).
const PoolJob := preload("res://game/pool_job.gd")
const CabGlass := preload("res://game/cab_glass.gd")
const CabWipers := preload("res://game/cab_wipers.gd")
const Drops := preload("res://game/glass_drops.gd")
const Water := preload("res://game/glass_water.gd")
const WATER_SHADER := preload("res://game/shaders/glass_water.gdshader")
const WATER_MARK := preload("res://game/shaders/glass_water_mark.gdshader")
const Wipers := preload("res://game/wipers.gd")
const DROP_SHADER := preload("res://game/shaders/glass_drop.gdshader")
const FILM_SHADER := preload("res://game/shaders/windshield_film.gdshader")
const STATE_SHADER := preload("res://game/shaders/windshield_state.gdshader")
const TRAIL_SHADER := preload("res://game/shaders/windshield_trail.gdshader")
const FILM_MARK := preload("res://game/shaders/windshield_film_mark.gdshader")
const DROP_MARK := preload("res://game/shaders/glass_drop_mark.gdshader")
## Marks the water for temporal anti-aliasing (game/weather_rain_taa.gd), so TAA does not
## smear it with the scene moving behind; --glass-taa=off turns that off for comparisons.
static var taa_marks := not OS.get_cmdline_user_args().has("--glass-taa=off")
const SIM_DT := 1.0 / 30.0
## Drops, film texels per metre and streak taps by quality ("low", "high", "epic"). The drop
## count is for a windscreen of up to AREA_REF square metres; a bigger one (the Vande Bharat's,
## about 5 m2) gets more in proportion, up to MAX_SCALE times, so a downpour beads it as densely.
const AREA_REF := 2.2
const MAX_SCALE := 2.4
const QUALITY := {
	"low": {drops = 700, texels = 160.0, taps = 4},
	"high": {drops = 1800, texels = 220.0, taps = 7},
	"epic": {drops = 2600, texels = 280.0, taps = 10}}

var model: Node3D
var glass: Dictionary
var wipers: Array = []
var quality := "high"
## True while the player sits in this cab: the water is simulated and drawn.
var cab_visible := false
## Nothing on the glass and nothing coming (no rain, wipers off and parked, no drops left): only
## the wipers are kept; the water is not built, stepped or drawn (game/windshield_rain.gd).
var idle := false
var _was_idle := false

## Inputs, set each frame by the owner.
var rain := 0.0
## The roof's water thrown down the glass as the train brakes, 0..1 (game/train_wetness.gd).
var roof_pour := 0.0
var speed := 0.0
var headwind := 0.0
var crosswind := 0.0
var wiper_sweep := 0.0
var night := 0.0
## Light from outside and the cab scattered in the drops (the train's headlight at night), 0..1.
var spill := 0.0

var drops: Drops
var water: Water
## Which water a view made from now on uses.
static var old_water := OS.get_cmdline_user_args().has("--glass-water=old")
var gust := 0.0
## Lamps out there the water catches (game/glass_lights.gd).
var lights := []
var _water_mat: ShaderMaterial
var _acceleration := 0.0
var _last_speed := 0.0
var _dry_for := 0.0
var _hidden_at := -1
var _snap := true
var _arms: Array = []
var _wiper_root: Node3D
var _overlay: MeshInstance3D
var _film: ShaderMaterial
var _drop_mi: MultiMeshInstance3D
var _drop_mm: MultiMesh
var _drop_mat: ShaderMaterial
var _drop_mark: ShaderMaterial
var _film_mark: ShaderMaterial
var _states: Array[SubViewport] = []
var _state_mats: Array[ShaderMaterial] = []
var _trail_mm: MultiMesh
var _parity := 0
var _task := -1
var _clock := 0.0
var _since_step := 0.0
var _time := 0.0
var _mist_shift := 0.0
var _sheet_run := 0.0
## Work for the next step, filled on the main thread (inputs) and by the worker (outputs).
var _buffer := PackedFloat32Array()
var _buffer_count := 0
var _trail_buffer := PackedFloat32Array()
var _trail_count := 0
var _warm := 0.0
var _reset_film := true
var _reset_dry := false
var _angles := PackedFloat32Array()
var _frame_angles := PackedFloat32Array()
var _step_angles := PackedFloat32Array()
var _shown_step_angles := PackedFloat32Array()
var _capacity := 0
var _state_size := Vector2i(512, 192)

## Builds the windscreen of the cab whose driver sits at `eye` (model space) looking along
## z * forward_sign. False when the cab has no windscreen to wet.
func setup(cab_model: Node3D, key: String, eye: Vector3, forward_sign: float, level: String = "high") -> bool:
	var found: Dictionary = CabGlass.analyse(cab_model, key, eye, forward_sign, true)
	if found.is_empty(): return false
	return setup_with(cab_model, found, CabWipers.find(found), level)

## The same with the glass and its wipers given (the windscreen lab, E:/ClaudeWS/windscreen-lab,
## runs this file on glass exported from the game's cabs and on wiper layouts of its own).
func setup_with(cab_model: Node3D, cab_glass: Dictionary, cab_wipers: Array, level: String = "high") -> bool:
	model = cab_model
	quality = level if QUALITY.has(level) else "high"
	glass = cab_glass
	if glass.is_empty(): return false
	name = "Windshield"
	wipers = cab_wipers
	_wiper_root = Node3D.new()
	_wiper_root.name = "Wipers"
	add_child(_wiper_root)
	_arms = CabWipers.attach(model, glass, wipers, _wiper_root)
	_angles.resize(wipers.size()); _frame_angles.resize(wipers.size())
	_step_angles.resize(wipers.size()); _shown_step_angles.resize(wipers.size())
	for i in wipers.size():
		_angles[i] = float(wipers[i].park)
	_frame_angles = _angles.duplicate(); _step_angles = _angles.duplicate(); _shown_step_angles = _angles.duplicate()
	_turn_arms()
	if not old_water: Water.prepare()
	return true

## Takes the wipers off and gives the body back its own (call before freeing).
func release() -> void:
	_finish_task()
	if water != null: water.release()
	if _wiper_root != null: CabWipers.release(_wiper_root)

func _exit_tree() -> void:
	_finish_task()

## (Freed with its train without being released: the GPU's memory goes too.)
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and water != null: water.release()

func _finish_task() -> void:
	if _task >= 0:
		PoolJob.wait_for_task_completion(_task)
		_task = -1

func built() -> bool: return drops != null or water != null

## Whether there is still water on the glass (or the last count said so).
func wet() -> bool:
	if water != null: return _dry_for < 1.0
	return drops != null and drops.n > 0

func drop_count() -> int:
	if water != null: return int(water.account.get("count", 0))
	return drops.n if drops != null else 0

func _build_water() -> void:
	if Water.supported() and not old_water: _build_height_map()
	else: _build_drops()

func _build_height_map() -> void:
	water = Water.new()
	water.setup(glass, wipers, quality)
	var size: Vector2 = glass.size
	var pivots := PackedVector2Array(); var reach := PackedVector2Array()
	for w in wipers.slice(0, 2):
		pivots.append(w.pivot * 1000.0); reach.append(Vector2(w.r0, w.r1) * 1000.0)
	pivots.resize(2); reach.resize(2)
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = WATER_SHADER
	_water_mat.render_priority = 20
	for row in [["water", water.texture], ["glass_mm", size * 1000.0], ["cell", water.cell], ["wiper_count", mini(wipers.size(), 2)], ["wiper_pivot", pivots], ["wiper_reach", reach]]:
		_water_mat.set_shader_parameter(row[0], row[1])
	if taa_marks:
		var mark := ShaderMaterial.new()
		mark.shader = WATER_MARK
		mark.render_priority = 22
		mark.set_shader_parameter("water", water.texture)
		_water_mat.next_pass = mark
	_overlay = _sheet(_water_mat)
	_snap = true

## The windscreen's own triangles again, in the glass frame, a hair inside the glass.
func _sheet(material: Material) -> MeshInstance3D:
	var size: Vector2 = glass.size
	var local: PackedVector3Array = glass.local_triangles
	var verts := PackedVector3Array(); verts.resize(local.size())
	var uvs := PackedVector2Array(); uvs.resize(local.size())
	for i in local.size():
		verts[i] = Vector3(local[i].x, local[i].y, local[i].z - 0.003)
		uvs[i] = Vector2(local[i].x / size.x, local[i].y / size.y)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sheet := MeshInstance3D.new()
	sheet.name = "WaterFilm"
	sheet.mesh = mesh
	sheet.material_override = material
	sheet.transform = glass.frame
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheet)
	return sheet

## A glass looked at for the first time, or again after a while: this many steps at most to have it wet as
## the weather makes it (a third of a second), with this much more rain (less where blades have been).
const CATCH_UP := 24
const WARM := 6.0
func _update_height_map(delta: float) -> void:
	if delta <= 0.0: return
	_acceleration = lerpf(_acceleration, clampf((speed - _last_speed) / delta, -3.0, 3.0), 1.0 - exp(-delta * 4.0))
	_last_speed = speed
	# Dry once a count finds next to nothing left (a few cubic millimetres) and nothing falls.
	if rain > 0.0 or roof_pour > 0.02: _dry_for = 0.0
	elif Engine.get_process_frames() % 60 == 0:
		water.read_account()
		if water.account.has("film") and water.account.film + water.account.drops < 20.0: _dry_for += 1.0
	if _snap:
		_snap = false
		water.place_blades(_angles)
	for k in ["rain", "roof_pour", "speed", "headwind", "crosswind", "gust"]: water.set(k, get(k))
	water.acceleration = _acceleration
	if _warm > 0.0 and rain > 0.0: water.catch_up(int(CATCH_UP * _warm / WARM), 2.0 if wiper_sweep > 0.0 else 6.0)
	_warm = 0.0
	water.step(delta, _angles)
	_water_mat.set_shader_parameter("night", night)
	_water_mat.set_shader_parameter("spill", spill)
	var at := PackedVector4Array(); var colours := PackedVector3Array()
	for l: Dictionary in lights.slice(0, 12):
		at.append(Vector4(l.at.x, l.at.y, l.at.z, l.power)); colours.append(Vector3(l.colour.r, l.colour.g, l.colour.b))
	_water_mat.set_shader_parameter("light_count", at.size())
	at.resize(12); colours.resize(12)
	_water_mat.set_shader_parameter("light_at", at)
	_water_mat.set_shader_parameter("light_colour", colours)

func _build_drops() -> void:
	var cfg: Dictionary = QUALITY[quality]
	var size: Vector2 = glass.size
	_capacity = drop_capacity(glass, int(cfg.drops))
	drops = Drops.new(size.x, size.y, _capacity, 11)
	drops.mask = glass.mask
	drops.mask_size = glass.grid
	drops.mask_cell = CabGlass.CELL
	drops.rake = deg_to_rad(float(glass.rake_deg))
	drops.set_wipers(wipers.map(func(w): return {pivot = w.pivot, r0 = w.r0, r1 = w.r1, phi = w.get("phi", 0.0)}))
	_buffer.resize((_capacity + Drops.STRIKES) * 20)
	_film = ShaderMaterial.new()
	_film.shader = FILM_SHADER
	_film.render_priority = 20
	_film.set_shader_parameter("glass_size", size)
	_film.set_shader_parameter("streak_taps", int(cfg.taps))
	if taa_marks:
		_film_mark = ShaderMaterial.new()
		_film_mark.shader = FILM_MARK
		_film_mark.render_priority = 22
		_film_mark.set_shader_parameter("glass_size", size)
		_film.next_pass = _film_mark
	_overlay = _sheet(_film)
	# Drops.
	_drop_mm = MultiMesh.new()
	_drop_mm.transform_format = MultiMesh.TRANSFORM_3D
	_drop_mm.use_colors = true
	_drop_mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_drop_mm.mesh = quad
	_drop_mm.instance_count = _capacity + Drops.STRIKES
	_drop_mm.visible_instance_count = 0
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = DROP_SHADER
	_drop_mat.render_priority = 21
	if taa_marks:
		_drop_mark = ShaderMaterial.new()
		_drop_mark.shader = DROP_MARK
		_drop_mark.render_priority = 23
		_drop_mat.next_pass = _drop_mark
	_drop_mi = MultiMeshInstance3D.new()
	_drop_mi.name = "Drops"
	_drop_mi.multimesh = _drop_mm
	_drop_mi.material_override = _drop_mat
	_drop_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := AABB(Vector3.ZERO, Vector3(size.x, size.y, 0.0)).grow(0.1)
	_drop_mi.custom_aabb = glass.frame * box
	add_child(_drop_mi)
	# Film state: two float viewports taking turns.
	_state_size = Vector2i(clampi(int(size.x * cfg.texels), 64, 1024), clampi(int(size.y * cfg.texels), 32, 512))
	_trail_mm = MultiMesh.new()
	_trail_mm.transform_format = MultiMesh.TRANSFORM_2D
	_trail_mm.use_colors = true
	var dot := QuadMesh.new()
	dot.size = Vector2(1, 1)
	_trail_mm.mesh = dot
	_trail_mm.instance_count = 512
	_trail_mm.visible_instance_count = 0
	_trail_buffer.resize(512 * 12)
	var trail_mat := ShaderMaterial.new()
	trail_mat.shader = TRAIL_SHADER
	for k in 2:
		var vp := SubViewport.new()
		vp.name = "FilmState%d" % k
		vp.size = _state_size
		vp.disable_3d = true
		vp.transparent_bg = true
		vp.use_hdr_2d = true
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.size = Vector2(_state_size)
		var mat := ShaderMaterial.new()
		mat.shader = STATE_SHADER
		mat.set_shader_parameter("glass_size", size)
		rect.material = mat
		vp.add_child(rect)
		var trails := MultiMeshInstance2D.new()
		trails.multimesh = _trail_mm
		trails.material = trail_mat
		vp.add_child(trails)
		add_child(vp)
		_states.append(vp)
		_state_mats.append(mat)
	_state_mats[0].set_shader_parameter("prev", _states[1].get_texture())
	_state_mats[1].set_shader_parameter("prev", _states[0].get_texture())
	var wiper_pivots := PackedVector2Array()
	var reach := PackedVector2Array()
	var phi := PackedFloat32Array()
	for w in wipers:
		wiper_pivots.append(w.pivot); reach.append(Vector2(w.r0, w.r1)); phi.append(w.get("phi", 0.0))
	while wiper_pivots.size() < 2:
		wiper_pivots.append(Vector2(-10, -10)); reach.append(Vector2.ZERO); phi.append(0.0)
	var drop_mats := [_drop_mat] + ([_drop_mark] if _drop_mark != null else [])
	for m in [_film, _state_mats[0], _state_mats[1]] + drop_mats:
		m.set_shader_parameter("wiper_count", mini(wipers.size(), 2))
		m.set_shader_parameter("wiper_pivot", wiper_pivots)
	for m in [_state_mats[0], _state_mats[1]] + drop_mats:
		m.set_shader_parameter("wiper_reach", reach)
		m.set_shader_parameter("wiper_phi", phi)

## Shows or hides the water; on showing, the glass starts as it would be after a while in
## this weather (the drops are run on for a few seconds on the worker first).
func set_cab_visible(on: bool) -> void:
	if on == cab_visible: return
	cab_visible = on
	if on and not built() and not idle: _build_water()
	if water != null:
		# Looked away for a moment the glass is as it was; for longer, as this weather makes it.
		_overlay.visible = on
		if not on: _hidden_at = Time.get_ticks_msec()
		else:
			_snap = true
			if _hidden_at < 0 or Time.get_ticks_msec() - _hidden_at > 5000: _warm = WARM
		return
	if on:
		_warm = 6.0
		_reset_film = true
	if _overlay != null:
		_overlay.visible = on
		_drop_mi.visible = on
		for vp in _states: vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _turn_arms() -> void:
	for i in _arms.size():
		var w: Dictionary = wipers[i]
		(_arms[i] as Node3D).rotation.z = _angles[i] - (0.0 if w.plain else float(w.model_angle))
		if w.plain: CabWipers.conform(_arms[i], w, glass, _angles[i])

## Drops for this glass at a quality's base count: more on a big windscreen (AREA_REF).
static func drop_capacity(g: Dictionary, base: int) -> int:
	var area := 0.0
	for pane: Dictionary in g.get("panes", []):
		area += (float(pane.x1) - float(pane.x0)) * (float(pane.y1) - float(pane.y0))
	return int(base * clampf(area / AREA_REF, 1.0, MAX_SCALE))

## Water riding on each blade, 0..1, for the film's ridge: the bank the drops simulation has
## on it (game/glass_drops.gd ride_load). None while the blade stands.
func wiper_loads() -> PackedFloat32Array:
	var loads := PackedFloat32Array([0.0, 0.0])
	if drops == null: return loads
	for i in mini(wipers.size(), 2):
		if absf(_angles[i] - _frame_angles[i]) < 1e-5: continue
		loads[i] = drops.ride_load(i)
	return loads

func update(delta: float) -> void:
	_time += delta
	_frame_angles = _angles.duplicate()
	for i in wipers.size():
		_angles[i] = CabWipers.angle(wipers[i], wiper_sweep)
	_turn_arms()
	if cab_visible and not built() and not idle:
		_build_water()
		_warm = 6.0; _reset_film = true
	if water != null:
		if not cab_visible: return
		_overlay.visible = not idle
		if idle: _snap = true
		else: _update_height_map(delta)
		return
	if not cab_visible or drops == null: return
	if idle:
		_collect()
		_overlay.visible = false
		_drop_mi.visible = false
		_was_idle = true
		return
	if _was_idle:
		# Rain again on a glass that had dried: as a view made new for it.
		_was_idle = false
		_warm = 6.0; _reset_film = true
	var wet: bool = rain > 0.0 or drops.n > 0 or _warm > 0.0
	_overlay.visible = true
	_drop_mi.visible = drops.n > 0 or rain > 0.0
	_clock += delta
	_since_step += delta
	_collect()
	if _task < 0 and _clock >= SIM_DT and wet:
		_clock = minf(_clock - SIM_DT, SIM_DT * 2.0)
		drops.rain = rain
		drops.roof_pour = roof_pour
		drops.speed = speed
		drops.headwind = headwind
		drops.crosswind = crosswind
		for i in wipers.size():
			drops.wiper_from[i] = _step_angles[i]
			drops.wiper_to[i] = _angles[i]
		_step_angles = _angles.duplicate()
		_task = PoolJob.add_task(_work, false, "windshield drops")
	_film_step(delta)
	_shade()

## On the worker: run the drops on, then lay out what the MultiMesh draws.
func _work() -> void:
	if _warm > 0.0:
		var keep_from: PackedFloat32Array = drops.wiper_from.duplicate()
		var keep_to: PackedFloat32Array = drops.wiper_to.duplicate()
		# Warm up with the wipers parked: a glass as it is between wipes.
		for i in drops.wiper_from.size(): drops.wiper_from[i] = drops.wiper_to[i]
		var steps := int(_warm / SIM_DT)
		for k in steps: drops.step(SIM_DT)
		drops.wiper_from = keep_from; drops.wiper_to = keep_to
		_warm = 0.0
	drops.step(SIM_DT)
	if rain <= 0.02: drops.dry(SIM_DT)
	_trail_count = fill_trails(drops.trails_out, glass.size, _state_size, _trail_buffer)
	_buffer_count = fill_buffer(drops, glass, _buffer)

## The step done on the worker, if it is: hand its drops to the GPU.
func _collect() -> void:
	if _task < 0 or not PoolJob.is_task_completed(_task): return
	PoolJob.wait_for_task_completion(_task)
	_task = -1
	_drop_mm.buffer = _buffer
	_drop_mm.visible_instance_count = _buffer_count
	_since_step = 0.0
	_shown_step_angles = drops.wiper_to.duplicate()
	# Trails into the film, as dots in its texture.
	_trail_mm.buffer = _trail_buffer
	_trail_mm.visible_instance_count = _trail_count

## A dry glass now (the lab's R key; nothing in the game dries a screen at once).
func dry_glass() -> void:
	if water != null:
		water.dry()
		_warm = 0.0
		return
	if drops == null: return
	_finish_task()
	drops.n = 0
	_drop_mm.visible_instance_count = 0
	_warm = 0.0
	_reset_film = true
	_reset_dry = true

## Trail dots for the film's 2D MultiMesh: transform (8: x.x, y.x, 0, o.x, x.y, y.y, 0, o.y)
## and colour (4), in texels of the film texture.
static func fill_trails(trails: PackedFloat32Array, size: Vector2, texels: Vector2i, out: PackedFloat32Array) -> int:
	var count := mini(trails.size() / 4, out.size() / 12)
	for k in count:
		var x := trails[k * 4] / size.x * texels.x
		var y := (1.0 - trails[k * 4 + 1] / size.y) * texels.y
		var r := maxf(trails[k * 4 + 2] / size.x * texels.x * 2.0, 1.2)
		var b := k * 12
		out[b] = r; out[b + 1] = 0.0; out[b + 2] = 0.0; out[b + 3] = x
		out[b + 4] = 0.0; out[b + 5] = r; out[b + 6] = 0.0; out[b + 7] = y
		out[b + 8] = 1.0; out[b + 9] = 1.0; out[b + 10] = 1.0; out[b + 11] = trails[k * 4 + 3]
	return count

## MultiMesh layout for the drops: transform (12), colour = glass x, y, vx, vy (4), custom =
## radius (mm), stretch, seed, alpha (4): alpha 1 a bead, 1..2 a bead still splashed out from
## its landing, 3..4 a raindrop's strike on wet glass (3 + how much of it is left). The strikes
## follow the drops. Water riding ahead of a blade has instead colour z =
## 10 + 2 x blade + 1 if it turns the + way, w = its angle ahead of the rubber, and is drawn
## out along the blade (game/shaders/glass_drop_place.gdshaderinc). Returns how many.
static func fill_buffer(d, g: Dictionary, out: PackedFloat32Array) -> int:
	var frame: Transform3D = g.frame
	var right := frame.basis.x
	var up := frame.basis.y
	var normal := frame.basis.z
	var count := mini(d.n, out.size() / 20)
	for i in count:
		var x: float = d.px[i]
		var y: float = d.py[i]
		var r: float = d.pr[i]
		var vx: float = d.vx[i]
		var vy: float = d.vy[i]
		var sp := sqrt(vx * vx + vy * vy)
		var dir := Vector2(1, 0)
		var stretch := 1.0
		var long := 1.0
		var s: float = d.seed[i]
		var squash := 0.86 + 0.14 * s
		var blade: int = d.ride[i]
		if blade >= 0 and blade < 2:
			var pivot: Vector2 = d.wipers[blade].pivot
			var along := Vector2(x, y) - pivot
			var dist := along.length()
			dir = along / maxf(dist, 0.001)
			long = 1.6
			squash = 0.72
			vx = 10.0 + 2.0 * blade + (1.0 if d.ride_dir[i] > 0.0 else 0.0)
			vy = Drops.ride_gap(r, dist)
		elif sp > 0.01:
			dir = Vector2(vx, vy) / sp
			# A running drop draws a line of water out behind it.
			stretch = 1.0 + minf(sp * 3.0, 1.2)
		# Rain just landed on it: splashed out flat, four or five times as wide (a big raindrop
		# makes a blotch a centimetre or two across), drawing back into a bead.
		var splash: float = d.splash(i) if blade < 0 else 0.0
		var shown := r * Drops.VISUAL * (1.0 + 3.6 * splash * sqrt(splash))
		var ax := (right * dir.x + up * dir.y) * (shown * stretch * long)
		var ay := (right * -dir.y + up * dir.x) * (shown * squash)
		var az := normal * shown
		var depth := CabGlass.glass_at(g, x, y).x
		var o := frame * Vector3(x, y, depth + 0.002)
		var b := i * 20
		out[b] = ax.x; out[b + 1] = ay.x; out[b + 2] = az.x; out[b + 3] = o.x
		out[b + 4] = ax.y; out[b + 5] = ay.y; out[b + 6] = az.y; out[b + 7] = o.y
		out[b + 8] = ax.z; out[b + 9] = ay.z; out[b + 10] = az.z; out[b + 11] = o.z
		out[b + 12] = x; out[b + 13] = y; out[b + 14] = vx; out[b + 15] = vy
		out[b + 16] = r * 1000.0; out[b + 17] = stretch; out[b + 18] = s; out[b + 19] = 1.0 + splash
	# Strikes: a blotch that spreads to five times the raindrop's width and fades.
	for k in Drops.STRIKES:
		var age: float = (d.time - d.strike_at[k]) / Drops.SPLASH
		if age >= 1.0 or count >= out.size() / 20: continue
		var x: float = d.strike_x[k]
		var y: float = d.strike_y[k]
		var shown: float = d.strike_r[k] * Drops.VISUAL * (1.6 + 3.4 * sqrt(age))
		var turn: float = d.strike_seed[k] * TAU
		var dir := Vector2(cos(turn), sin(turn))
		var ax := (right * dir.x + up * dir.y) * shown
		var ay := (right * -dir.y + up * dir.x) * shown
		var az := normal * shown
		var o := frame * Vector3(x, y, CabGlass.glass_at(g, x, y).x + 0.002)
		var b := count * 20
		out[b] = ax.x; out[b + 1] = ay.x; out[b + 2] = az.x; out[b + 3] = o.x
		out[b + 4] = ax.y; out[b + 5] = ay.y; out[b + 6] = az.y; out[b + 7] = o.y
		out[b + 8] = ax.z; out[b + 9] = ay.z; out[b + 10] = az.z; out[b + 11] = o.z
		out[b + 12] = x; out[b + 13] = y; out[b + 14] = 0.0; out[b + 15] = 0.0
		out[b + 16] = d.strike_r[k] * 1000.0; out[b + 17] = 1.0; out[b + 18] = d.strike_seed[k]; out[b + 19] = 3.0 + (1.0 - age * age)
		count += 1
	return count

## The film's step this frame, in whichever viewport's turn it is.
func _film_step(delta: float) -> void:
	_parity = 1 - _parity
	var vp := _states[_parity]
	var m := _state_mats[_parity]
	# Everything follows the water reaching the glass (drops.wetting(): the rain on its slope
	# and what the train drives into), so moderate rain at speed wets it as a downpour does at
	# a stand.
	var wetting: float = drops.wetting()
	var air: Vector3 = drops.air_at(glass.size.x * 0.5, glass.size.y * 0.6)
	# The sheet runs down faster the more water there is in it.
	var flow := Vector2(0, -(0.12 + 0.25 * minf(wetting, 1.5)) * cos(drops.rake))
	if air.z > 6.0: flow = Vector2(air.x, air.y) / air.z * clampf((air.z - 6.0) * 0.05, 0.0, 1.2) + flow * 0.3
	# The micro-droplets streak and run with the air on the move.
	var airy := clampf((air.z - 8.0) / 22.0, 0.0, 1.0)
	var along := Vector2(air.x, air.y) / air.z if air.z > 0.5 else Vector2(0, 1)
	_mist_shift += delta * 0.35 * airy
	for mat in [_film, _film_mark]:
		if mat == null: continue
		mat.set_shader_parameter("mist_flow", along)
		mat.set_shader_parameter("mist_stretch", 1.0 + 3.0 * airy)
		mat.set_shader_parameter("mist_shift", _mist_shift)
	# (Beads come back over wiped or run-over glass in about a second in a downpour, half a
	# minute in a drizzle.)
	var mist_rate := wetting * 2.0
	# (Water runs in lines from steady rain up; a downpour, or less at speed, is all lines.)
	var sheet_rate := minf(pow(maxf(wetting - 0.1, 0.0), 1.2) * 0.8, 1.8)
	# How far the sheet has run (its rivulets are drawn that far along: a distance, so a change
	# of speed does not jump them).
	_sheet_run += delta * maxf(flow.length(), 0.05)
	var dry := 0.012 if rain < 0.02 else 0.0
	m.set_shader_parameter("dt", minf(delta, 0.1))
	m.set_shader_parameter("time", _time)
	m.set_shader_parameter("mist_rate", mist_rate)
	m.set_shader_parameter("sheet_rate", sheet_rate)
	m.set_shader_parameter("dry_rate", dry)
	m.set_shader_parameter("smear_decay", 0.035 + rain * 0.04)
	m.set_shader_parameter("sheet_flow", flow)
	m.set_shader_parameter("wiper_from", _frame_angles)
	m.set_shader_parameter("wiper_to", _angles)
	m.set_shader_parameter("wiper_load", wiper_loads())
	if _reset_film:
		# Steady state for this weather: mist where the wipers have not been lately.
		var steady := clampf(mist_rate * 17.0, 0.0, 0.85)
		m.set_shader_parameter("reset", Vector4.ZERO if _reset_dry else Vector4(steady, 0.0, clampf(sheet_rate * 1.5, 0.0, 0.7), 0.0))
		_reset_film = false
		_reset_dry = false
	else:
		m.set_shader_parameter("reset", Vector4(-1, -1, -1, -1))
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_film.set_shader_parameter("state_tex", vp.get_texture())
	if _film_mark != null: _film_mark.set_shader_parameter("state_tex", vp.get_texture())
	_film.set_shader_parameter("sheet_flow", flow)
	_film.set_shader_parameter("sheet_run", _sheet_run)

func _shade() -> void:
	var basis := model.global_basis
	_drop_mat.set_shader_parameter("glass_right_w", basis * (glass.frame as Transform3D).basis.x)
	_drop_mat.set_shader_parameter("glass_up_w", basis * (glass.frame as Transform3D).basis.y)
	_drop_mat.set_shader_parameter("since_step", minf(_since_step, 0.1))
	if _drop_mark != null:
		_drop_mark.set_shader_parameter("glass_right_w", basis * (glass.frame as Transform3D).basis.x)
		_drop_mark.set_shader_parameter("glass_up_w", basis * (glass.frame as Transform3D).basis.y)
		_drop_mark.set_shader_parameter("since_step", minf(_since_step, 0.1))
	for m in [_drop_mat, _drop_mark]:
		if m == null: continue
		m.set_shader_parameter("wiper_from", _shown_step_angles)
		m.set_shader_parameter("wiper_now", _angles)
	_drop_mat.set_shader_parameter("night", night)
	_drop_mat.set_shader_parameter("spill", spill)
	_film.set_shader_parameter("time", _time)
	_film.set_shader_parameter("night", night)
	_film.set_shader_parameter("rain", rain)
	_film.set_shader_parameter("spill", spill)
