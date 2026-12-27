extends RefCounted
## Runs the water on one windscreen on the GPU (game/shaders/glass_water.glsl) and hands back its
## height map (docs/windshield-rain.md, "One height map"). Presentation only.
## Give it the glass (as game/cab_glass.gd finds it) and the wipers, set the weather each frame, call
## step(). Metres and seconds outside; the shader works in millimetres.
const SHADER := preload("res://game/shaders/glass_water.glsl")
## A step is a sixtieth of a second; below 60 frames a second it is as long as the frame, to LONGEST.
const DT := 1.0 / 60.0
const LONGEST := 1.0 / 30.0
## A step is worked out in parts, handed out evenly over the frames there are: at 120 frames a second
## half a step each, not a whole one every other frame. No frame gets more than one step, however late
## it is: a slow frame does not make the next one slower (docs/windshield-rain.md, "An even load").
## Each part: [stage, over what, a]; "wipe": only while a blade moves.
const PARTS := [
	[["wipe", 0, "cells"], ["wipe", 1, "drops"], ["", 2, "drops"], ["heads"], ["", 3, "drops"], ["", 4, "drops"], ["", 5, "drops"], ["", 6, "rain"]],
	[["", 7, "cells"], ["", 8, "cells"]],
	[["", 7, "cells"], ["", 8, "cells", 1], ["", 9, "blocks"]],
	[["", 10, "drops"], ["", 14, "bursts"], ["", 11, "cells"]]]
## (Direct3D 12 loses the device on a buffer_clear that does not start and end on 16 bytes: small
## resets are written instead.)
static var NOUGHT := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
const STAGES := ["wipe_film", "wipe_drops", "move", "bin", "find", "join", "rain", "flow", "settle", "gather", "splat", "resolve", "tally_drops", "tally_film", "burst"]
const HITS := 8192
## Bursts looked at for the picture, the latest first: more than are ever seen at once.
const LATEST := 1024
const LINES := ["landed", "splashed", "ran_off", "dried", "film", "drops", "wiped", "count", "running", "up", "down", "left"]
const QUALITY := {"low": {cell = 2.2, drops = 16384}, "high": {cell = 1.5, drops = 40960}, "epic": {cell = 1.1, drops = 65536}}
## The whole cab front: how high above the rail the air parts on it, and half its width (metres).
const PARTS_AT := 1.7
const HALF_FRONT := 1.6

var rain := 0.0
var speed := 0.0
var headwind := 0.0
var crosswind := 0.0
var gust := 0.0
## How much of the heavy drops' splashing is seen: 0 none, 1 as meant, 2 the most.
var splash := 1.0
## The train's acceleration, m/s2 (braking negative).
var acceleration := 0.0
var texture := Texture2DRD.new()
## The last account read back, mm3 (see LINES), and how many it has read.
var account := {}
var accounts := 0
var size := Vector2.ZERO
var cell := 1.5
var capacity := 0
var grid := Vector2i.ZERO
var rake := 0.0
var seed_value := 1
## The roof's water thrown down the glass as the train brakes, 0..1 (game/train_wetness.gd).
var roof_pour := 0.0
## True: the GPU's time for the water is measured (the --glass-gpu A/B), last in `gpu_ms`.
static var timing := false
static var gpu_ms := 0.0
## What handing it to the GPU takes on the render thread, ms (while timing).
static var cpu_ms := 0.0
## What making the programs, and the buffers of one glass, took on the render thread, ms.
static var made_ms := Vector2.ZERO
## The parts done in the last frame, for the trace.
static var parts_done := 0
## While timing: each stage on its own, ms by stage (slower as a whole; tools/time_glass_water.gd).
static var by_stage := false
static var stage_ms := {}

var _rd: RenderingDevice
var _glass: Dictionary
var _wipers: Array
var _bins := Vector2i.ZERO
var _rids: Array[RID] = []
## One program for each stage of the shader.
static var _pipelines: Array[RID] = []
static var _shaders: Array[RID] = []
static var _asked := false
var _sets: Array[RID] = []
var _ready := false
var _params: RID
var _buffers := {}
var _steps := 0
var _clock := 0.0
## Seconds of rain that have fallen (what the shader's clock shows), and this step's length.
var _time := 0.0
var _dt := DT
## The part to do next, what is owed of them, and the usual frame's length.
var _part := 0
var _parts_owed := 0.0
var _frame := DT
var _hurried := 0
var _more_rain := 1.0
var _seen := PackedFloat32Array()
var _owed := 0.0
var _pouring := 0.0
var _released := false
var _last := PackedFloat32Array()

## Whether this PC can run it: a renderer with compute (not headless, not Compatibility).
static func supported() -> bool:
	return RenderingServer.get_rendering_device() != null

func setup(glass: Dictionary, wipers: Array, quality: String = "high") -> void:
	_glass = glass; _wipers = wipers.slice(0, 2)
	size = glass.size * 1000.0
	cell = QUALITY[quality].cell
	capacity = QUALITY[quality].drops
	grid = Vector2i(ceili(size.x / cell), ceili(size.y / cell))
	_bins = Vector2i(ceili(size.x / 5.0), ceili(size.y / 5.0))
	rake = deg_to_rad(float(glass.rake_deg))
	for w: Dictionary in _wipers: _last.append(float(w.park))
	prepare()
	RenderingServer.call_on_render_thread(_create.bind(self))

## The programs, the same for every glass and kept for good: asked for when a cab is made, wet or dry,
## so that the first rain of a journey does not wait for them.
static func prepare() -> void:
	if _asked or not supported(): return
	_asked = true
	RenderingServer.call_on_render_thread(func():
		var began := Time.get_ticks_usec()
		var rd := RenderingServer.get_rendering_device()
		for stage: String in STAGES:
			var shader := rd.shader_create_from_spirv(SHADER.get_spirv(stage))
			if not shader.is_valid():
				push_error("The water's shader did not compile (%s): no water" % stage)
				_pipelines.clear()
				return
			_shaders.append(shader)
			_pipelines.append(rd.compute_pipeline_create(shader))
		made_ms.x = (Time.get_ticks_usec() - began) * 0.001)

## Lets the programs go (the journey is over; the next one makes its own while it loads).
static func forget() -> void:
	if not _asked: return
	_asked = false
	RenderingServer.call_on_render_thread(func():
		var rd := RenderingServer.get_rendering_device()
		for shader in _shaders: rd.free_rid(shader) # (the program and the sets made with it go too)
		_shaders.clear(); _pipelines.clear())

## (`_held`: this object. A Callable alone does not keep what it calls on, see game/render_telemetry.gd.)
func _create(_held: RefCounted) -> void:
	if _released or _pipelines.size() < STAGES.size(): return
	var began := Time.get_ticks_usec()
	_rd = RenderingServer.get_rendering_device()
	var f := RDTextureFormat.new()
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.width = grid.x; f.height = grid.y
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	var picture := _rd.texture_create(f, RDTextureView.new())
	var cells := grid.x * grid.y
	var mask: PackedByteArray = _glass.mask.duplicate()
	while mask.size() % 4 != 0: mask.append(0)
	_params = _rd.uniform_buffer_create(16 * 12)
	var uniforms: Array[RDUniform] = [_uniform(0, RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, _params)]
	var sizes := {drops = capacity * 48, film = cells * 4, change = cells * 4, heads = _bins.x * _bins.y * 4, links = capacity * 4,
		gains = capacity * 4, free = (capacity + 1) * 4, caps = cells * 4, account = LINES.size() * 8}
	var at := 1
	for k: String in sizes:
		_buffers[k] = _rd.storage_buffer_create(sizes[k])
		_rd.buffer_clear(_buffers[k], 0, sizes[k])
		_buffers[k + "_size"] = sizes[k]
		uniforms.append(_uniform(at, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _buffers[k]))
		at += 1
	var m := _rd.storage_buffer_create(mask.size(), mask)
	uniforms.append(_uniform(10, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, m))
	uniforms.append(_uniform(11, RenderingDevice.UNIFORM_TYPE_IMAGE, picture))
	# (By its size in the shader: a counter and 8192 hits of 32 bytes.)
	_buffers.hits = _rd.storage_buffer_create(32 + HITS * 32)
	_rd.buffer_clear(_buffers.hits, 0, 32 + HITS * 32)
	uniforms.append(_uniform(12, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _buffers.hits))
	_buffers.churn = _rd.storage_buffer_create(cells * 4)
	_rd.buffer_clear(_buffers.churn, 0, cells * 4)
	uniforms.append(_uniform(13, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _buffers.churn))
	for shader in _shaders: _sets.append(_rd.uniform_set_create(uniforms, shader, 0))
	for r: RID in [picture, m, _params]: _rids.append(r)
	_ready = true
	for k: String in sizes: _rids.append(_buffers[k])
	_rids.append(_buffers.hits)
	_rids.append(_buffers.churn)
	texture.texture_rd_rid = picture
	made_ms.y = (Time.get_ticks_usec() - began) * 0.001

func _uniform(binding: int, type: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.binding = binding; u.uniform_type = type; u.add_id(rid)
	return u

func release() -> void:
	if _released: return
	_released = true
	texture.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free.bind(self))

## A dry glass now (tests and the lab; nothing in the game dries a screen at once).
func dry() -> void:
	RenderingServer.call_on_render_thread(_wipe_clean.bind(self))

func _wipe_clean(_held: RefCounted) -> void:
	if not _ready: return
	for k in ["drops", "film", "change", "heads", "gains", "caps", "account"]: _rd.buffer_clear(_buffers[k], 0, _buffers[k + "_size"])
	_rd.buffer_clear(_buffers.hits, 0, 32 + HITS * 32)

func _free(_held: RefCounted) -> void:
	_ready = false
	# (The sets go with the buffers they were made from.)
	for r in _rids: _rd.free_rid(r)
	_rids.clear()

## The blades are here now, without having swept there (the glass was not looked at meanwhile).
func place_blades(angles: PackedFloat32Array) -> void:
	for w in _wipers.size(): _last[w] = angles[w]
	_seen = angles.duplicate()

## A glass not looked at for a while: the next `steps` steps come one a frame, the longest there are,
## with `more` times the rain, to have it as wet as this weather makes it.
func catch_up(steps: int, more: float) -> void:
	_hurried = steps
	_more_rain = more

## Depth of rain landing on the glass, metres a second: what falls on its slope and what the train
## drives into (the water hanging in the air is the rainfall over its fall speed).
func landing() -> float:
	if rain <= 0.0: return 0.0
	var fall := 3.0 + 5.0 * rain
	var fallen := 2.8e-5 * pow(rain, 1.6)
	return fallen * (sin(rake) + 0.08) + fallen / fall * maxf(speed + headwind, 0.0) * cos(rake)

## The share of raindrops three times the usual volume and more: only in heavy rain.
func great_drops() -> float:
	return 0.06 * smoothstep(0.5, 1.0, rain)

func mean_drop() -> float:
	return 0.35 + 2.6 * pow(clampf(rain, 0.0, 1.0), 1.3)

## Runs the water on by a frame of `delta`; `angles` are the blades' angles now.
func step(delta: float, angles: PackedFloat32Array) -> void:
	if delta <= 0.0: return
	_clock = minf(_clock + delta, LONGEST)
	_frame = lerpf(_frame, minf(delta, LONGEST), 0.1)
	var each := minf(_frame / DT, 1.0) * PARTS.size()
	_parts_owed = minf(_parts_owed + (each if _hurried == 0 else float(PARTS.size())), PARTS.size())
	if _seen.size() != angles.size(): _seen = angles.duplicate()
	var work := []
	while _parts_owed >= 1.0:
		var data := PackedByteArray()
		if _part == 0:
			if _clock <= -0.5 * DT:
				# (Ahead of the clock by more than a frame's unevenness: it waits, and what is owed does
				# not pile up meanwhile. The next steps are a little longer for it.)
				_parts_owed = 0.0
				break
			# A step's picture is seen when its last part is done: the blades are taken where they will be then.
			var ahead := ceilf(maxf(PARTS.size() - _parts_owed, 0.0) / each) * _frame
			var to := PackedFloat32Array()
			for w in _wipers.size(): to.append(angles[w] + clampf((angles[w] - _seen[w]) / delta, -12.0, 12.0) * ahead)
			_dt = clampf(_clock, DT, LONGEST) if _hurried == 0 else LONGEST
			_clock -= _dt
			data = _pack(_last, to)
			_last = to
			if _hurried > 0:
				_hurried -= 1; _clock = 0.0
				if _hurried == 0: _more_rain = 1.0
		work.append([_part, data, _falling, _wiping])
		_part = (_part + 1) % PARTS.size()
		_parts_owed -= 1.0
	_seen = angles.duplicate()
	parts_done = work.size()
	if not work.is_empty(): RenderingServer.call_on_render_thread(_run.bind(work, self))

## So many whole steps of a sixtieth at once (tools and tests; the game goes by step()).
func run_steps(count: int, angles: PackedFloat32Array) -> void:
	var work := []
	for k in count:
		_dt = DT
		var to := PackedFloat32Array()
		for w in _wipers.size(): to.append(lerpf(_last[w], angles[w], 1.0 / (count - k)))
		var data := _pack(_last, to)
		_last = to
		for part in PARTS.size(): work.append([part, data if part == 0 else PackedByteArray(), _falling, _wiping])
	RenderingServer.call_on_render_thread(_run.bind(work, self))

## This step's raindrops, and whether a blade moves in it.
var _falling := 0
var _wiping := false
func _pack(from: PackedFloat32Array, to: PackedFloat32Array) -> PackedByteArray:
	_steps += 1
	_time += _dt
	var through := maxf(speed + headwind, 0.0)
	# Raindrops for the rectangle round the glass (those that miss it are not counted).
	_owed += landing() * _more_rain * size.x * size.y * 1e3 * _dt / (mean_drop() * 0.92 * (1.0 + 2.0 * great_drops()))
	var falling := mini(int(_owed), 16384)
	_owed = minf(_owed - falling, 16384.0)
	# (42 heavy drops a second for each metre of the top edge at the hardest.)
	_pouring += 42.0 * roof_pour * size.x * 0.001 * _dt if roof_pour > 0.02 else 0.0
	var pours := int(_pouring)
	_pouring -= pours
	falling += pours
	_falling = falling
	_wiping = false
	var dry := 0.00004 + 0.0000035 * through if rain > 0.02 else 0.00035 + 0.00003 * through
	var f := PackedFloat32Array([size.x, size.y, cell, _dt])
	var i := PackedInt32Array([grid.x, grid.y, capacity, _steps + seed_value * 1000003, _bins.x, _bins.y, _wipers.size(), falling])
	var frame: Transform3D = _glass.frame
	var foot := frame.origin.y
	var g := PackedFloat32Array([mean_drop(), 0.10 + 0.3 * clampf(through / 30.0, 0.0, 1.0), dry, great_drops(),
		through, crosswind, rake, (PARTS_AT - foot) / maxf(cos(rake), 0.3) * 1000.0,
		-frame.origin.x * 1000.0, HALF_FRONT * 1000.0, gust, _time])
	var swing := PackedFloat32Array()
	for w in 2:
		if w < _wipers.size():
			var v: Dictionary = _wipers[w]
			g.append_array([v.pivot.x * 1000.0, v.pivot.y * 1000.0, v.r0 * 1000.0, v.r1 * 1000.0])
			var turn := to[w] - from[w]
			if absf(turn) >= 1e-5: _wiping = true
			swing.append_array([from[w], to[w], blade_past_pivot(v) * 1000.0, 0.0 if absf(turn) < 1e-5 else signf(turn)])
		else:
			g.append_array([0, 0, 0, 0]); swing.append_array([0, 0, 0, 0])
	g.append_array(swing)
	# Braking throws the water forward: down a glass that leans back.
	g.append_array([acceleration * sin(rake), 10.0, _glass.grid.x, _glass.grid.y])
	g.append_array([splash, float(pours), roof_pour, 0.0])
	return f.to_byte_array() + i.to_byte_array() + g.to_byte_array()

func _run(work: Array, _held: RefCounted) -> void:
	if not _ready or _pipelines.is_empty(): return
	var began := Time.get_ticks_usec()
	if timing: _rd.capture_timestamp("glass water begins")
	var many := {cells = grid.x * grid.y, drops = capacity, blocks = ((grid.x + 2) / 3) * ((grid.y + 2) / 3), bursts = LATEST * 64}
	var list := []
	for item: Array in work:
		if item[0] == 0:
			# (The parts before it, with their own numbers, first.)
			_pass(list); list = []
			_rd.buffer_update(_params, 0, item[1].size(), item[1])
			many.rain = item[2]
		for stage: Array in PARTS[item[0]]:
			if stage[0] == "heads":
				_pass(list); list = []
				_rd.buffer_clear(_buffers.heads, 0, _buffers.heads_size)
			elif stage[0] != "wipe" or item[3]:
				if stage[1] == 2:
					_pass(list); list = []
					_rd.buffer_update(_buffers.free, 0, 4, NOUGHT)
				list.append([stage[1], many[stage[2]], stage[3] if stage.size() > 3 else 0])
	_pass(list)
	if timing:
		_rd.capture_timestamp("glass water ends")
		cpu_ms = (Time.get_ticks_usec() - began) * 0.001

## One compute list; each entry [mode, how many, a] waits for the one before.
func _pass(list: Array) -> void:
	if list.is_empty(): return
	if by_stage and list.size() > 1:
		for e in list: _pass([e])
		return
	if by_stage: _rd.capture_timestamp("glass stage %s" % STAGES[list[0][0]])
	var l := _rd.compute_list_begin()
	for e: Array in list:
		_rd.compute_list_bind_compute_pipeline(l, _pipelines[e[0]])
		_rd.compute_list_bind_uniform_set(l, _sets[e[0]], 0)
		var many: int = e[1]
		var at := 0
		while at < many:
			# (No more than 65,535 groups to a dispatch.)
			var now := mini(many - at, 65535 * 64)
			var push := PackedInt32Array([e[0], e[2] if e.size() > 2 else 0, at, 0]).to_byte_array()
			_rd.compute_list_set_push_constant(l, push, push.size())
			_rd.compute_list_dispatch(l, ceili(now / 64.0), 1, 1)
			at += now
		_rd.compute_list_add_barrier(l)
	_rd.compute_list_end()
	if by_stage: _rd.capture_timestamp("glass stage ends")

## Counts the water there is and reads the account back (tests and the readout; not every frame).
func read_account() -> void:
	RenderingServer.call_on_render_thread(_count.bind(self))

func _count(_held: RefCounted) -> void:
	if not _ready: return
	for line in [4, 5, 7, 8, 9, 10]: _rd.buffer_update(_buffers.account, line * 8, 8, NOUGHT)
	_pass([[12, capacity], [13, grid.x * grid.y]])
	_rd.buffer_get_data_async(_buffers.account, _got.bind(self))

## Reads the last finished frame's time on the GPU for the water into `gpu_ms` (0: no step in it).
static func read_timing() -> void:
	RenderingServer.call_on_render_thread(func():
		var rd := RenderingServer.get_rendering_device()
		var from := -1
		var ms := 0.0
		for i in rd.get_captured_timestamps_count():
			var called := rd.get_captured_timestamp_name(i)
			if called == "glass water begins": from = rd.get_captured_timestamp_gpu_time(i)
			elif called.begins_with("glass stage ") and called != "glass stage ends" and i + 1 < rd.get_captured_timestamps_count():
				stage_ms[called.substr(12)] = stage_ms.get(called.substr(12), 0.0) + (rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) * 1e-6
			elif called == "glass water ends" and from >= 0: ms += (rd.get_captured_timestamp_gpu_time(i) - from) * 1e-6; from = -1
		gpu_ms = ms)

func _got(data: PackedByteArray, _held: RefCounted) -> void:
	# (Made whole, then handed over: this may be the render thread.)
	var counted := {}
	var words := data.to_int32_array()
	for k in LINES.size():
		var units := float(words[k * 2] & 0xffffffff) + float(words[k * 2 + 1] & 0xffffffff) * 4294967296.0
		counted[LINES[k]] = units if k in [7, 8, 9, 10] else units * 1e-5
	counted.balance = counted.landed - counted.splashed - counted.ran_off - counted.dried - counted.film - counted.drops
	_take.call_deferred(counted)

func _take(counted: Dictionary) -> void:
	account = counted
	accounts += 1

## How far the line of a wiper's blade passes from its pivot (m, signed as phi): 0 for a blade that
## points at it. From the blade's two ends as game/cab_wipers.gd gives them.
static func blade_past_pivot(w: Dictionary) -> float:
	var near := Vector2.from_angle(float(w.get("phi", 0.0))) * float(w.r0)
	var tip := Vector2(float(w.r1), 0.0)
	return (tip - near).normalized().cross(near)
