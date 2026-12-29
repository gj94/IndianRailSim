extends Node
## Windows that mirror the inside at night (presentation only; docs/window-mirrors.md).
##
## A flat pane mirrors the coach turned over in it: a second coach that stands outside the window. Its light copy
## (tools/bake_window_mirrors.gd, assets/models/ported/mirror/) stands so in a small world of its own, with the people of the
## coach (game/night_mirror_people.gd), and is drawn from where the eye is into a picture half as fine as the screen. The panes
## add that picture to the land behind them. So everything stands where it should for wherever the head is.
## How strong it looks needs no rule of its own: the pane throws back a share of the inside's light (more at a flat angle),
## and that is much beside a dark land and nothing beside a lit platform or the day.
const CabGlass := preload("res://game/cab_glass.gd")
const View := preload("res://game/ported_train_view.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Rain := preload("res://game/weather_rain.gd")
const FOLDER := "res://assets/models/ported/mirror/"
const PANE := preload("res://game/shaders/night_mirror.gdshader")
const COPY := preload("res://game/shaders/night_mirror_copy.gdshader")
const DRESSED := preload("res://game/shaders/night_mirror_dressed.gdshader")
const CAB := preload("res://game/shaders/night_mirror_cab.gdshader")
## The alpha with which the light is drawn: MARKED where temporal anti-aliasing should take it as it is (game/weather_rain_taa.gd).
const MARKED := 1.5
const UNMARKED := .001
## After the rain on the glass (20 to 23): the mirror is the inner face of the pane, the drops lie on the outer.
const TURN := 30
## The second pane of a double window: a little of the light is lost on the way through the first and back.
const SECOND := .72
## Of a dark tinted outer pane only its first face throws light back.
const SECOND_TINTED := .5
## Coaches with sealed double windows whose model has one sheet: the second pane stands this far outside the first (the model's own
## where it has two; sources in docs/window-mirrors.md).
const DOUBLE := ["icf_1a", "icf_2a", "icf_3a", "icf_cc", "vb_", "ir_ddeck"]
const DOUBLE_GAP := .018
## The ceiling lamps of a coach under which the copies were painted (game/ported_train_view.gd: base .95, night 1.15).
const PAINTED_UNDER := .95 * 1.15
## Metres from the eye along the coach within which the image is drawn from the fine copy.
var fine := 3.6
## The picture's height: half the screen's, but no less than this.
const LEAST := 540

var game
## Not drawn (the measuring runs' with and without).
var hidden := false
static var off := OS.get_environment("TRAIN_GAME_WINDOW_MIRRORS") == "0" or OS.get_cmdline_user_args().has("--no-window-mirrors")
var picture: SubViewport  # the turned coach's own small world, in the metres of the vehicle
var _camera: Camera3D
var _panes: Node3D        # the panes, a child of the vehicle
var _images: Node3D       # what they mirror, in the picture's world
var _key := ""
var _model: Node3D
var _over := []           # the panes' materials
var _copies := []         # the copies' materials
var _sides := []          # [{plane, sign, windows, image, pieces: [[fine, coarse, box]]}]
var _seen_from := []
var ready_ms := 0.0       # what making it ready took behind the loading screen
var _boxes := []          # the panes' boxes
var _people

## What the bake found of a vehicle: `sides` (its clear panes), `copy` and `far` (its lit inside in lengths, fine and coarse).
static var _asked := {}
static func known(key: String) -> bool:
	return ResourceLoader.exists(FOLDER + key + ".res")
## Null while it is read: on a thread, so getting up into a coach waits for nothing.
static func of(key: String) -> Resource:
	if _asked.get(key) is Resource: return _asked[key]
	var path := FOLDER + key + ".res"
	if not _asked.has(key): _asked[key] = true; ResourceLoader.load_threaded_request(path)
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED: return null
	_asked[key] = ResourceLoader.load_threaded_get(path)
	return _asked[key]

func _init() -> void:
	name = "NightMirror"

func _exit_tree() -> void:
	Rain.marks_wanted = false

## `coach`: the car whose windows are looked through, -1 none. `wet` 0..1: the rain on its glass.
func update(coach: int, wet: float) -> void:
	if off or hidden or coach < 0: _clear(); return
	var tv = game.tv
	var model: Node3D = tv.models[coach]; var key := str(tv.formation[coach].model)
	var id := "%s|%d" % [key, model.get_instance_id()]
	if id != _key:
		if not known(key): _clear(); return
		var copy := of(key)
		if copy == null: return
		_clear()
		_key = id; _model = model
		_build(copy, tv.formation[coach].get("dress", "") == "orange")
	var level := lamp_level(tv)
	if not _look(level > .02 and dark()): return
	for m: ShaderMaterial in _copies: m.set_shader_parameter("light", level)
	_lay(wet, level > .05)
	_draw_if_changed(Vector2(level, 0), _people.update.bind(game.passenger_crowd, model, _sides, tv._interior_fixtures) if _people != null and game.get("passenger_crowd") != null else Callable())

## The driving cab the player is in: car `lead`, looking `forward` (+1/-1 along its z). Its windscreen and side windows mirror the
## cab: `cab_<vehicle>.res`, painted twice, by the desk's own lamps and dials and by the ceiling lamp.
func update_cab(lead: int, forward: float, wet: float) -> void:
	if off or hidden: _clear(); return
	var tv = game.tv
	var model: Node3D = tv.models[lead]; var key := "cab_" + str(tv.formation[lead].model); var back := forward > 0.0
	var id := "%s|%d|%s" % [key, model.get_instance_id(), back]
	if id != _key:
		if not known(key): _clear(); return
		var copy := of(key)
		if copy == null: return
		_clear(); _key = id; _model = model
		_build_cab(copy, back)
	var levels := cab_levels(tv, back)
	if not _look(levels.x + levels.y > .02 and dark()): return
	for m: ShaderMaterial in _copies:
		m.set_shader_parameter("light", levels.x); m.set_shader_parameter("light_2", levels.y)
	_lay(wet, false) # (never marked: the driver needs a smooth line ahead more than a sharp dial in the glass)
	_draw_if_changed(levels, Callable())

## By full day what the lamps put into the glass is less than a hundredth of the land behind it: nothing is drawn then. (It begins
## with the first dusk, long before it can be seen, in a tunnel, and under rain cloud, when the coach's lamps come up.)
static func dark() -> bool:
	return maxf(maxf(NightLights._night, WeatherState.shelter), smoothstep(.05, .5, WeatherState.darkness)) > .02

## Is a pane in view, and the inside lit? Then the picture is drawn, from where the eye is; else not at all.
func _look(lit: bool) -> bool:
	var cam := get_viewport().get_camera_3d()
	var shows := false
	if cam != null and lit and _panes != null:
		_camera.fov = wider(cam.fov); _camera.keep_aspect = cam.keep_aspect; _camera.near = cam.near; _camera.h_offset = cam.h_offset; _camera.v_offset = cam.v_offset
		_camera.global_transform = _panes.global_transform.affine_inverse() * cam.global_transform
		var planes := _camera.get_frustum()
		for box: AABB in _boxes: shows = shows or box_in_view(box, planes)
	_panes.visible = lit
	if not shows: picture.render_target_update_mode = SubViewport.UPDATE_DISABLED; _drawn = []
	if not shows: Rain.marks_wanted = false; return false
	var screen: Vector2i = (get_viewport() as Viewport).get_visible_rect().size if not get_viewport() is Window else (get_viewport() as Window).size
	# (Finer for a cab: thin frames and dials, few triangles.)
	var high := clampi(roundi(screen.y * WIDER * (.75 if _key.begins_with("cab_") else .5)), mini(LEAST, screen.y), roundi(1620 * WIDER))
	var size := Vector2i(roundi(high * float(screen.x) / maxf(screen.y, 1)), high)
	if picture.size != size: picture.size = size; _drawn = []
	return true

## The picture is drawn again when the head has moved in the vehicle, the lamps have changed, or every `EACH` frames for the small
## movements of the people: someone who sits and looks out has the same picture for long.
## A head that only turns sees the same image in the glass, further to the side. So the picture is drawn a little wider than the
## view, the panes look it up by the way it was drawn, and a new one is due every `EACH` frames or before its edge would show.
const EACH := 3
const WIDER := 1.25
var _drawn := []
var _since := 0
var always := false       # (for the measuring runs)
func _draw_if_changed(lamps: Vector2, people: Callable) -> void:
	_since += 1
	var at := _camera.global_transform
	var kept: bool = not _drawn.is_empty() and not always and absf(_drawn[1] - _camera.fov) < .01 and (_drawn[2] as Vector2).distance_to(lamps) < .004 and at.origin.distance_squared_to(_drawn[0].origin) < .001 * .001 and is_zero_approx(_camera.h_offset) and is_zero_approx(_camera.v_offset)
	var now := not kept or (not still(_drawn[0], at) and (_since >= EACH or not covers(_drawn[0].basis, at.basis, _camera.fov)))
	# (What is in view and where the people are is asked only when a picture is due: half a millisecond a frame in a full train.)
	if now: _choose()
	if people.is_valid() and (now or _since >= EACH):
		_choose()
		var some: bool = _people.shown > 0; people.call(); _since = 0
		now = now or some or _people.shown > 0
	picture.render_target_update_mode = SubViewport.UPDATE_ONCE if now else SubViewport.UPDATE_DISABLED
	if now: _drawn = [at, _camera.fov, lamps]; _since = 0
	var turned: Basis = _drawn[0].basis.orthonormalized().inverse() * at.basis.orthonormalized() if not _drawn.is_empty() else Basis()
	for m: ShaderMaterial in _over: m.set_shader_parameter("turned", turned)

static func wider(fov: float) -> float: return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * .5) * WIDER))

## Does a picture drawn that way still reach over the whole view? A corner of a 16:9 view gets out first: turned by a, it moves by
## a (1 + up² + up x across) in units of the distance. (`fov` is the picture's.)
static func covers(drawn: Basis, now: Basis, fov: float) -> bool:
	var up := tan(deg_to_rad(fov) * .5) / WIDER
	var most := .9 * (WIDER - 1.0) * up / (1.0 + up * up * (1.0 + 16.0 / 9.0))
	return drawn.x.distance_squared_to(now.x) < most * most and drawn.y.distance_squared_to(now.y) < most * most and drawn.z.distance_squared_to(now.z) < most * most

## The eye has moved less than would shift the picture by a tenth of one of its points.
static func still(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_squared_to(b.origin) < .001 * .001 and a.basis.x.distance_squared_to(b.basis.x) < .0001 * .0001 and a.basis.z.distance_squared_to(b.basis.z) < .0001 * .0001

## What changes on the panes.
func _lay(wet: float, may_mark: bool) -> void:
	# (Standing still nothing runs past to smear the image, and by day it is too faint for that to be seen: the land keeps its anti-aliasing.
	# On the way only what is bright in the glass is marked, in the shader.)
	var marks: bool = may_mark and absf(game.tv.train.speed) > .5 and maxf(NightLights._night, WeatherState.shelter) > .25 and preload("res://game/windshield_view.gd").taa_marks
	Rain.marks_wanted = marks
	for m: ShaderMaterial in _over:
		m.set_shader_parameter("pane_normal", (_panes.global_basis * (m.get_meta("normal") as Vector3)).normalized())
		m.set_shader_parameter("haze", wet); m.set_shader_parameter("mark", MARKED if marks else UNMARKED)
		var share := day_share(NightLights._night, WeatherState.shelter)
		m.set_shader_parameter("first", wet_share(wet, false) * share); m.set_shader_parameter("second", float(m.get_meta("second")) * wet_share(wet, true) * share)

## Under rain cloud by day the lamps are on, but even that daylight is many times theirs; the game shows the coach brighter against
## it than it is, so the image is held back to a faint one. Whole with the dusk and in a tunnel.
static func day_share(night: float, shelter: float) -> float:
	return lerpf(.35, 1.0, smoothstep(0.0, .3, maxf(night, shelter)))

## What rain on the outside takes of the image: the outer face of a sheet of glass throws nothing clear back through drops. Of the
## second pane of a double window, whose outer face is wet, little is left.
static func wet_share(wet: float, second: bool) -> float:
	return 1.0 - wet * (.7 if second else .3)

## Which lengths of the turned coach can be seen through the panes in view, and how fine: the rest is not drawn.
func _choose() -> void:
	var at := _camera.global_transform
	if not _seen_from.is_empty() and at.is_equal_approx(_seen_from[0]) and _seen_from[1] == _camera.fov: return
	_seen_from = [at, _camera.fov]
	var planes := _camera.get_frustum()
	for side: Dictionary in _sides:
		side.eye = at.origin; side.open = []
		for w: Rect2 in side.windows:
			if in_view(w, side.sign * side.plane, planes): side.open.append(w)
		for piece: Array in side.pieces:
			var box: AABB = piece[2]
			var shows: bool = not side.open.is_empty() and box_through(at.origin, box, side.sign * side.plane, side.open)
			var near := maxf(maxf(box.position.z - at.origin.z, at.origin.z - box.end.z), 0.0) < fine
			if piece[0].visible != (shows and near): piece[0].visible = shows and near
			if piece[1].visible != (shows and not near): piece[1].visible = shows and not near

## Is any of a window (z, y; it stands at x) inside these planes (their normals point out)?
static func in_view(w: Rect2, x: float, planes: Array) -> bool:
	for p: Plane in planes:
		var out := true
		for c: Vector2 in [w.position, w.end, Vector2(w.position.x, w.end.y), Vector2(w.end.x, w.position.y)]:
			if p.distance_to(Vector3(x, c.y, c.x)) < 0.0: out = false; break
		if out: return false
	return true

static func box_in_view(box: AABB, planes: Array) -> bool:
	for p: Plane in planes:
		if p.distance_to(box.get_support(-p.normal)) > 0.0: return false
	return true

## Is something of a ball (in the turned coach, beyond the pane at x) seen from the eye through one of these windows?
static func through(eye: Vector3, ball: Vector3, radius: float, x: float, windows: Array) -> bool:
	var share := (x - eye.x) / (ball.x - eye.x) if absf(ball.x - eye.x) > .001 else 1.0
	if share <= 0.0: return false
	share = minf(share, 1.0)
	var q := eye.lerp(ball, share); var grown := radius * share + .05
	for w: Rect2 in windows:
		if w.grow(grown).has_point(Vector2(q.z, q.y)): return true
	return false

static func box_through(eye: Vector3, box: AABB, x: float, windows: Array) -> bool:
	var lo := Vector2(INF, INF); var hi := -lo
	for i in 8:
		var p := box.get_endpoint(i)
		var away := absf(p.x - eye.x); var share := clampf(absf(x - eye.x) / maxf(away, .001), 0.0, 1.0)
		var q := eye.lerp(p, share); lo = lo.min(Vector2(q.z, q.y)); hi = hi.max(Vector2(q.z, q.y))
	var shadow := Rect2(lo, hi - lo)
	for w: Rect2 in windows:
		if w.intersects(shadow, true): return true
	return false

## The coach's lamps now against the lamps the copies were painted under.
static func lamp_level(tv) -> float:
	var lamps: Array = tv._interior_fixtures
	return float(lamps[1].light_energy) / PAINTED_UNDER if lamps.size() > 1 else 0.0

## A cab's (desk and dials, ceiling lamp) now, against what its copy was painted under. The dials are lit in a tunnel by day too.
static func cab_levels(tv, back: bool) -> Vector2:
	var lamps: Array = tv._interior_fixtures
	if lamps.is_empty(): return Vector2.ZERO
	var lamp: OmniLight3D = lamps[3 if back and lamps.size() > 3 else 0]
	return Vector2(maxf(NightLights._night, .3 * WeatherState.shelter), minf(float(lamp.light_energy) / maxf(float(lamp.get_meta("base_energy", .95)), .01), 1.2))

func _clear() -> void:
	if _key.is_empty(): return
	if is_instance_valid(_panes): _panes.queue_free()
	if is_instance_valid(_images): _images.queue_free()
	_panes = null; _images = null; _people = null; _key = ""; _model = null; _over = []; _copies = []; _sides = []; _seen_from = []; _boxes = []; _drawn = []
	Rain.marks_wanted = false
	picture.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _ready() -> void:
	if off or DisplayServer.get_name() == "headless": return
	# The engine makes a surface's programs when it enters a world, seen or not: so now, behind the loading screen, and not when
	# the player first sits down in a coach.
	var began := Time.get_ticks_usec()
	_picture()
	var here := Node3D.new(); here.visible = false; add_child(here)
	var there := Node3D.new(); there.visible = false; picture.add_child(there)
	for shader: Shader in [COPY, CAB, PANE]:
		var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
		var format := 0
		if shader == PANE: arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
		else:
			arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.BLACK, Color.BLACK, Color.BLACK]); arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
			format = Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
			if shader == CAB:
				var bytes := PackedByteArray(); bytes.resize(12); arrays[Mesh.ARRAY_CUSTOM0] = bytes
				format |= Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		var m := ShaderMaterial.new(); m.shader = shader
		if shader == PANE: m.render_priority = TURN
		_node(here if shader == PANE else there, mesh, m)
	ready_ms = (Time.get_ticks_usec() - began) * .001

func _begin() -> void:
	_picture()
	_panes = Node3D.new(); _panes.name = "NightMirrorPanes"
	_images = Node3D.new(); _images.name = "Images"

func _picture() -> void:
	if picture == null:
		picture = SubViewport.new(); picture.name = "Picture"; picture.own_world_3d = true; picture.use_hdr_2d = true
		picture.size = Vector2i(960, 540); picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
		picture.positional_shadow_atlas_size = 0; picture.gui_disable_input = true
		add_child(picture)
		_camera = Camera3D.new(); _camera.far = 60.0
		var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color.BLACK
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.8, .85, 1.0); env.ambient_light_energy = .03
		_camera.environment = env
		picture.add_child(_camera); _camera.current = true

func _build(copy: Resource, orange := false) -> void:
	_begin()
	_people = preload("res://game/night_mirror_people.gd").new()
	var material := ShaderMaterial.new(); material.shader = DRESSED if orange else COPY; _copies.append(material)
	for side: Dictionary in copy.get_meta("sides"):
		_pane(side.mesh, Vector3(side.sign, 0, 0), side.gap, side.second)
		var plane: float = side.sign * float(side.plane)
		var image := Node3D.new(); image.name = "Image"; image.transform = turned_over(Vector3(side.sign, 0, 0), side.plane)
		_images.add_child(image, true)
		var pieces := []; var fine: Array = copy.get_meta("copy"); var coarse: Array = copy.get_meta("far")
		for i in fine.size():
			var box: AABB = (fine[i] as ArrayMesh).custom_aabb; box.position.x = 2.0 * plane - box.end.x
			pieces.append([_node(image, fine[i], material), _node(image, coarse[i], material), box])
		_sides.append({plane = side.plane, sign = side.sign, windows = side.windows, image = image, pieces = pieces, open = [], eye = Vector3.ZERO})
	_model.add_child(_panes); picture.add_child(_images)
	_people.setup(_images, _sides, copy.get_meta("shade", []))

func _build_cab(copy: Resource, back: bool) -> void:
	_begin()
	if back: _panes.rotation.y = PI
	for side: Dictionary in copy.get_meta("sides"):
		var way: Vector3 = side.normal
		_pane(side.mesh, way, 0.0, 0.0)
		var material := ShaderMaterial.new(); material.shader = CAB; _copies.append(material)
		var right := way.cross(Vector3.UP).normalized(); var up := right.cross(way)
		var lo := Vector2(INF, INF); var hi := -lo; var box: AABB = (side.mesh as Mesh).get_aabb()
		for i in 8:
			var p := box.get_endpoint(i); p += way * (float(side.out) - way.dot(p))
			lo = lo.min(Vector2(p.dot(right), p.dot(up))); hi = hi.max(Vector2(p.dot(right), p.dot(up)))
		for row: Array in [["pane_normal", way], ["pane_out", side.out], ["pane_right", right], ["pane_box", Vector4(lo.x, lo.y, hi.x, hi.y)]]: material.set_shader_parameter(row[0], row[1])
		var image := Node3D.new(); image.name = "Image"; image.transform = turned_over(way, side.out); _images.add_child(image, true)
		for piece: Mesh in copy.get_meta("copy"): _node(image, piece, material)
	_model.add_child(_panes); picture.add_child(_images)

func _pane(mesh: Mesh, way: Vector3, gap: float, second: float) -> void:
	var m := ShaderMaterial.new(); m.shader = PANE; m.render_priority = TURN
	m.set_shader_parameter("picture", picture.get_texture()); m.set_shader_parameter("gap", gap); m.set_shader_parameter("wider", WIDER)
	m.set_meta("normal", way); m.set_meta("second", second); _over.append(m)
	_node(_panes, mesh, m).position = -way * .002
	_boxes.append(mesh.get_aabb())

## What a mirror with this normal (one unit long) at this distance from the origin makes of a place.
static func turned_over(n: Vector3, out: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT - 2.0 * n.x * n, Vector3.UP - 2.0 * n.y * n, Vector3.BACK - 2.0 * n.z * n), 2.0 * out * n)

func _node(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new(); node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.material_override = material
	node.lod_bias = 100.0
	parent.add_child(node)
	return node

# ---- For the bake ----
static var _doors := {}

## Glass in a coach's side that is not a clear window.
const NOT_CLEAR := ["frost", "privacy", "rack", "shelf", "frit", "lamp", "lens", "display", "screen", "inspection", "tail", "partition", "headlight"]

## The clear panes in a coach's sides, from the model itself (it reads the meshes: for tools/bake_window_mirrors.gd only).
## {sides: [{sign, plane, gap, stops, mesh}]}: `plane` how far the inner pane stands from the middle of the coach, `gap` from it to
## a second one outside it (0: none in the model); `stops` points along the glass; UV of the mesh = (z, y).
static func find_panes(model: Node3D, key: String, spec: Dictionary) -> Dictionary:
	if _doors.is_empty(): _doors = JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/passenger_paths.json"))
	var found := {-1: [], 1: []}
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var label := str(mesh.name).to_upper()
		if mesh.mesh == null or label.begins_with("SHADOW_") or label.begins_with("LEAF_") or "DOOR" in label: continue
		var xf := CabGlass.to_root(model, mesh)
		for s in mesh.mesh.get_surface_count():
			var m := mesh.get_active_material(s)
			if not View.seen_through(m, key, spec): continue
			var what := m.resource_name.to_lower()
			if what.is_empty() or NOT_CLEAR.any(func(w: String) -> bool: return w in what): continue
			# (The driving cab's side windows are the cab's.)
			if "glasscab" in what: continue
			var arrays := mesh.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx := PackedInt32Array() if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			var count := idx.size() if not idx.is_empty() else vs.size()
			for t in range(0, count, 3):
				var a := xf * vs[idx[t] if not idx.is_empty() else t]
				var b := xf * vs[idx[t + 1] if not idx.is_empty() else t + 1]
				var c := xf * vs[idx[t + 2] if not idx.is_empty() else t + 2]
				var n := (b - a).cross(c - a)
				if n.length_squared() < 1e-12: continue
				var o := (a + b + c) / 3.0
				if absf(n.normalized().x) < .9 or absf(o.x) < 1.3 or _in_doorway(key, o): continue
				if not spec.eyes.is_empty() and o.z < float(spec.eyes[0].position[2]) + .9: continue
				# Wound to face the inside.
				if n.x * o.x > 0.0: var keep := b; b = c; c = keep
				found[signi(int(signf(o.x)))].append([absf(o.x), a, b, c, n.length() * .5, "tint" in what])
	var sides := []
	for sign: int in found:
		var tris: Array = found[sign]
		if tris.is_empty(): continue
		tris.sort_custom(func(p, q) -> bool: return p[0] < q[0])
		# The innermost sheet of each window; what lies outside another within 6 cm is its second face or its second pane.
		var covered := {}; var inner := []; var gap := 0.0; var gap_area := 0.0; var plane := 0.0; var area := 0.0; var dark := 0.0; var single_dark := false
		for t: Array in tris:
			var lo := Vector2(minf(t[1].z, minf(t[2].z, t[3].z)), minf(t[1].y, minf(t[2].y, t[3].y)))
			var hi := Vector2(maxf(t[1].z, maxf(t[2].z, t[3].z)), maxf(t[1].y, maxf(t[2].y, t[3].y)))
			var centre := Vector2i(roundi((t[1].z + t[2].z + t[3].z) / 3.0 / .05), roundi((t[1].y + t[2].y + t[3].y) / 3.0 / .05))
			var under: float = covered.get(centre, INF)
			if t[0] - under > .0025:
				if t[0] - under > .009 and t[0] - under < .08: gap += (t[0] - under) * t[4]; gap_area += t[4]; dark += t[4] * float(t[5])
				continue
			inner.append(t); single_dark = single_dark or t[5]; plane += t[0] * t[4]; area += t[4]
			for z in range(roundi(lo.x / .05), roundi(hi.x / .05) + 1):
				for y in range(roundi(lo.y / .05), roundi(hi.y / .05) + 1):
					# (By the triangle itself, a little wide: the box of a long one covers what is not glass.)
					var p := Vector2(z, y) * .05
					if _near(p, t): covered[Vector2i(z, y)] = minf(covered.get(Vector2i(z, y), INF), t[0])
		plane /= area
		var verts := PackedVector3Array(); var uvs := PackedVector2Array(); var stops := PackedVector3Array(); var stretch := {}
		for t: Array in inner:
			for k in [1, 2, 3]: verts.append(t[k]); uvs.append(Vector2(t[k].z, t[k].y))
		for cell: Vector2i in covered:
			var bin := floori(cell.x * .05 / .7)
			var s: Array = stretch.get(bin, [0.0, 0, INF, -INF])
			s[0] += cell.x * .05; s[1] += 1; s[2] = minf(s[2], cell.y * .05); s[3] = maxf(s[3], cell.y * .05); stretch[bin] = s
		for bin: int in stretch:
			var s: Array = stretch[bin]
			if s[1] < 4: continue
			stops.append(Vector3(sign * (plane - .03), lerpf(s[2], s[3], .3 if posmod(bin, 2) == 0 else .7), s[0] / s[1]))
		var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_TEX_UV] = uvs
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var between := gap / gap_area if gap_area > area * .3 else 0.0
		var tinted := dark > gap_area * .5
		if between == 0.0 and DOUBLE.any(func(k: String) -> bool: return key.begins_with(k)): between = DOUBLE_GAP; tinted = single_dark
		sides.append({second = SECOND_TINTED if tinted else SECOND, windows = _windows(inner), sign = sign, plane = plane, gap = between, area = area, stops = stops, mesh = made})
	return {} if sides.is_empty() else {sides = sides}

## The driving cab's glass about this eye (front cab): [{normal, out, area, mesh, stops}], one for each flat sheet: the windscreen's
## and the side windows'. `normal` points out of the cab, `out` is the sheet's distance along it from the vehicle's middle.
static func find_cab_panes(model: Node3D, key: String, spec: Dictionary, eye: Vector3) -> Array:
	var ahead := []; var beside := []
	var screen := CabGlass.analyse(model, key, eye, -1.0, false)
	if not screen.is_empty():
		var t: PackedVector3Array = screen.frame * (screen.local_triangles as PackedVector3Array)
		for i in range(0, t.size(), 3): ahead.append([t[i], t[i + 1], t[i + 2]])
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var label := str(mesh.name).to_upper()
		if mesh.mesh == null or label.begins_with("SHADOW_") or "DOOR" in label: continue
		var xf := CabGlass.to_root(model, mesh)
		for s in mesh.mesh.get_surface_count():
			var m := mesh.get_active_material(s)
			if not (View.seen_through(m, key, spec) or CabGlass.is_window_material(m)): continue
			var what := m.resource_name.to_lower()
			if what.is_empty() or NOT_CLEAR.any(func(w: String) -> bool: return w in what): continue
			var arrays := mesh.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx := PackedInt32Array() if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			for t in range(0, idx.size() if not idx.is_empty() else vs.size(), 3):
				var c := [vs[idx[t]], vs[idx[t + 1]], vs[idx[t + 2]]] if not idx.is_empty() else [vs[t], vs[t + 1], vs[t + 2]]
				var o: Vector3 = (c[0] + c[1] + c[2]) / 3.0; var n: Vector3 = (c[1] - c[0]).cross(c[2] - c[0])
				if n.length_squared() < 1e-12 or absf(n.normalized().x) < .85 or absf(o.x) < 1.1: continue
				if o.z < eye.z - 1.6 or o.z > eye.z + 1.3 or absf(o.y - eye.y) > .9: continue
				beside.append(c)
	var panes := _sheets(ahead, eye)
	panes.append_array(_sheets(beside.filter(func(c: Array) -> bool: return c[0].x < 0.0), eye, true))
	panes.append_array(_sheets(beside.filter(func(c: Array) -> bool: return c[0].x > 0.0), eye, true))
	return panes

## Triangles sorted into flat sheets. A bent screen is taken as one sheet. `inner`: only the sheet nearest to the eye.
static func _sheets(tris: Array, eye: Vector3, inner := false) -> Array:
	var groups := []        # [normal * area, middle * area, area, [triangles]]
	for c: Array in tris:
		var n: Vector3 = (c[1] - c[0]).cross(c[2] - c[0]) * .5; var o: Vector3 = (c[0] + c[1] + c[2]) / 3.0; var area := n.length()
		if area < 1e-7: continue
		if n.dot(o - eye) < 0.0: n = -n
		var home := []
		for g: Array in groups:
			var way: Vector3 = g[0].normalized()
			if way.dot(n / area) > .9986 and absf(way.dot(o - g[1] / g[2])) < .012: home = g; break
		if home.is_empty(): home = [Vector3.ZERO, Vector3.ZERO, 0.0, []]; groups.append(home)
		home[0] += n; home[1] += o * area; home[2] += area; home[3].append(c)
	groups.sort_custom(func(a, b) -> bool: return a[2] > b[2])
	if groups.is_empty(): return []
	if inner:
		groups = groups.filter(func(g: Array) -> bool: return g[2] > .05)
		groups.sort_custom(func(a, b) -> bool: return absf(a[1].x / a[2]) < absf(b[1].x / b[2]))
		if groups.is_empty(): return []
		# (A bent side is one sheet, as a bent screen is.)
		var whole := 0.0; var most := 0.0
		for g: Array in groups: whole += g[2]; most = maxf(most, g[2])
		if most < whole * .4:
			for g: Array in groups.slice(1):
				for i in 4: groups[0][i] += g[i]
		groups = [groups[0]]
	else:
		var whole := 0.0
		for g: Array in groups: whole += g[2]
		if groups.size() > 1 and groups[0][2] + groups[1][2] < whole * .85:
			for g: Array in groups.slice(1):
				for i in 4: groups[0][i] += g[i]
			groups = [groups[0]]
		else: groups = groups.filter(func(g: Array) -> bool: return g[2] > whole * .2)
	var made := []
	for g: Array in groups:
		var way: Vector3 = g[0].normalized(); var middle: Vector3 = g[1] / g[2]
		var verts := PackedVector3Array(); var box := AABB(g[3][0][0], Vector3.ZERO)
		for c: Array in g[3]:
			var turned: bool = (c[1] - c[0]).cross(c[2] - c[0]).dot(way) > 0.0
			for p: Vector3 in ([c[0], c[2], c[1]] if turned else c): verts.append(p); box = box.expand(p)
		var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = verts
		var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var stops := PackedVector3Array(); var across := way.cross(Vector3.UP).normalized(); var reach := box.size.length() * .5
		for share in ([-.6, -.2, .2, .6] if reach > .7 else [-.35, .35]):
			var p: Vector3 = middle + across * reach * share
			stops.append(p - way * .04)
		made.append({normal = way, out = way.dot(middle), area = g[2], mesh = mesh, stops = stops})
	return made

## The windows those triangles make together: their boxes (z, y).
static func _windows(tris: Array) -> Array[Rect2]:
	var made: Array[Rect2] = []
	for t: Array in tris:
		var box := Rect2(t[1].z, t[1].y, 0, 0).expand(Vector2(t[2].z, t[2].y)).expand(Vector2(t[3].z, t[3].y))
		var i := 0
		while i < made.size():
			if made[i].grow(.01).intersects(box, true): box = box.merge(made[i]); made.remove_at(i); i = 0
			else: i += 1
		made.append(box)
	return made

static func _near(p: Vector2, t: Array) -> bool:
	var a := Vector2(t[1].z, t[1].y); var b := Vector2(t[2].z, t[2].y); var c := Vector2(t[3].z, t[3].y)
	if Geometry2D.point_is_inside_triangle(p, a, b, c): return true
	for e: Array in [[a, b], [b, c], [c, a]]:
		if Geometry2D.get_closest_point_to_segment(p, e[0], e[1]).distance_to(p) < .036: return true
	return false

## In a doorway the glass is the door's: it goes with the leaf.
static func _in_doorway(key: String, p: Vector3) -> bool:
	for d: Dictionary in _doors.get(key, {}).get("doors", []):
		if signf(d.point[0]) == signf(p.x) and absf(d.point[1] - p.z) < .75: return true
	return false
