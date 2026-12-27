extends Control
## The whole railway in plan, north up, with a weather preset's rain over it as soft
## shaded areas (light to heavy) and its storms marked: the overview beside the weather
## choice (game/weather_screen.gd, docs/weather.md "Choosing the weather").
##
## The lines and stations come from the route's own files (the surveyed alignment the
## dispatcher's map and the 3D world are built from), read once on a worker; the ground is
## the dispatcher's relief picture. The rain is `WeatherField.grid()` at about 2.7 km a
## cell, worked out on a worker and handed over as finished pixels: the main thread only
## uploads a 31 KB picture and draws a handful of polylines when one arrives.
##
## A fixed level (Clear .. Stormy, one weather everywhere) shades the whole map evenly.
const PoolJob := preload("res://game/pool_job.gd")
const Look := preload("res://game/menu_theme.gd")
const Relief := preload("res://game/relief_extent.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const PlanMap := preload("res://game/dispatch_plan_map.gd")
const Weather := preload("res://game/weather.gd")
const FIELD_PATH := "res://game/weather_field.gd"
## Cells along the view's longer side: about 1.4 km each at 1600x900, a shower of 5 km across a few cells.
const LONG_CELLS := 224
## Below this rain rate a cell is left clear.
const DRY := .04
## Railway time between two pictures while the overview plays.
const STEP := 120.0

# ---- the railway, read once for every overview ----
static var _lines: Array = []          # PackedVector2Array per line: world x (east), z (south), metres
static var _stations: Array = []       # [code, name, Vector2, major]
static var _bounds := Rect2()          # the railway with a margin round it
static var _geo_task := -1
## What the railway's worker made ([lines, stations, bounds]), adopted on the main thread once
## its task is waited for: the worker never assigns the statics `_draw` and `_process` read
## (thread audit, 10 December 2026).
static var _geo_made: Array = []
static var _relief_requested := false
static var _relief: Texture2D

## Start reading the railway's lines and the ground picture on workers. Cheap to call
## again; Home and the game call it at start so that the weather screen opens at once.
static func warm() -> void:
	if _geo_task < 0 and _lines.is_empty():
		_geo_made = []
		_geo_task = PoolJob.add_task(_read_railway.bind(_paths(), _geo_made), false, "Weather overview: railway")
	if not _relief_requested and ResourceLoader.exists(Relief.PICTURE):
		_relief_requested = true
		ResourceLoader.load_threaded_request(Relief.PICTURE)

## True once the railway has been read (picks up a finished worker; never waits on one).
static func railway_ready() -> bool:
	if _geo_task >= 0:
		# Nothing the worker writes is read before it has finished.
		if not PoolJob.is_task_completed(_geo_task): return false
		PoolJob.wait_for_task_completion(_geo_task)
		_geo_task = -1
		_adopt_railway()
	if _lines.is_empty(): warm()
	return not _lines.is_empty()

## Main thread, after the railway's task is waited for: takes what it made.
static func _adopt_railway() -> void:
	if _geo_made.size() < 3: return
	_bounds = _geo_made[2]
	_stations = _geo_made[1]
	_lines = _geo_made[0]
	_geo_made = []

## The same files the world is built from, with the lines switched on.
static func _paths() -> PackedStringArray:
	var paths := PackedStringArray([Kerala.ROOT + "route.json"])
	if Kerala.north_line: paths.append(Kerala.LINE_ROOT + "kozhikode.json")
	if Kerala.branch_lines:
		paths.append(Kerala.LINE_ROOT + "kottayam.json")
		for path: String in Kerala.extra_line_paths(): paths.append(path)
	return paths

## Worker: each line's alignment thinned to a point every few hundred metres, and the
## stations with their surveyed places.
static func _read_railway(paths: PackedStringArray, made: Array) -> void:
	var lines: Array = []
	var stations: Array = []
	var seen := {}
	var box := Rect2()
	var first := true
	var files: Array = []
	for path in paths:
		if not FileAccess.file_exists(path): continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary: continue
		files.append(parsed)
		for companion in parsed.get("companions", []):
			var extra: Variant = JSON.parse_string(FileAccess.get_file_as_string(Kerala.LINE_ROOT + str(companion) + ".json"))
			if extra is Dictionary: files.append(extra)
	for data: Dictionary in files:
		var alignments: Array = [data.get("alignment", [])]
		for split: Dictionary in data.get("splits", []): alignments.append(split.get("alignment", []))
		for alignment: Array in alignments:
			if alignment.size() < 2: continue
			var thin := PackedVector2Array()
			var step := maxi(1, alignment.size() / 600)
			for i in range(0, alignment.size(), step):
				thin.append(Vector2(float(alignment[i][0]), float(alignment[i][2])))
			var last: Array = alignment[alignment.size() - 1]
			thin.append(Vector2(float(last[0]), float(last[2])))
			for p in thin:
				if first: box = Rect2(p, Vector2.ZERO); first = false
				else: box = box.expand(p)
			lines.append(thin)
		var listed: Array = data.get("stations", []) + data.get("other_stations", [])
		var terminus: Variant = data.get("terminus", {})
		if terminus is Dictionary and terminus.has("point"): listed.append(terminus)
		for st in listed:
			if not st is Dictionary or not st.has("point") or not st.has("code"): continue
			var code := str(st.code)
			if seen.has(code): continue
			seen[code] = true
			stations.append([code, str(st.get("name", code)), Vector2(float(st.point[0]), float(st.point[1])), bool(st.get("major", false)) or code in PlanMap.KEY_STATIONS])
	made.append_array([lines, stations, box.grow(9000.0)])

static func _ground() -> Texture2D:
	if _relief != null or not _relief_requested: return _relief
	if ResourceLoader.load_threaded_get_status(Relief.PICTURE) == ResourceLoader.THREAD_LOAD_LOADED:
		_relief = ResourceLoader.load_threaded_get(Relief.PICTURE)
	return _relief

## The field's script, or null while the field agent's file is not there.
static var _field_script: Script
static var _field_ids := {}
static func field_script() -> Script:
	if _field_script == null and ResourceLoader.exists(FIELD_PATH):
		_field_script = load(FIELD_PATH)
		for preset: Dictionary in _field_script.presets(): _field_ids[str(preset.id)] = true
	return _field_script

## A field for a preset with a seed and the sliders' tuning (when the field takes one).
static func make_field(choice: String, seed_value: int, tuning: Dictionary = {}) -> Object:
	var script := field_script()
	if script == null: return null
	if not tuning.is_empty():
		for method: Dictionary in script.get_script_method_list():
			if method.name == "make" and method.args.size() >= 3: return script.make(choice, seed_value, tuning)
	return script.make(choice, seed_value)

## Is `choice` one of the fixed levels (one weather everywhere)?
static func is_level(choice: String) -> bool:
	if not choice in Weather.NAMES: return false
	# "changing" is the field's Active monsoon when there is a field.
	return field_script() == null or not _field_ids.has(choice)

## A fixed level's rain over the whole map at a railway clock.
static func level_rain(choice: String, clock: float) -> float:
	if choice == "changing": return float(Weather.shower_rain(clock))
	return float(Weather.PRESETS.get(choice, {}).get("rain", 0.0))

## The shade of rain at rate `r` (0 dry .. 1 a storm): a cool blue-teal that deepens and
## brightens with the rate, from nothing at 0 (no step at any rate, so the edge of a shower is
## soft), the heaviest cores the brightest and densest. Rain, not fog: the palette's accent
## (teal) over its blue-grey.
static func rain_colour(r: float) -> Color:
	if r <= 0.0: return Color(Look.MUTED, 0.0)
	var k := clampf(r, 0.0, 1.0)
	var cool := Look.MUTED.lerp(Look.ACCENT, .45)
	var c := cool.lerp(Look.ACCENT, smoothstep(.0, .6, k)).lerp(Look.ACCENT.lerp(Look.TEXT, .55), smoothstep(.6, 1.0, k))
	c.a = .86 * pow(k, .55) * smoothstep(0.0, .05, k)
	return c

## The cloud round and ahead of the rain, and the deck between cells: a faint grey veil, so
## the map shows where it is overcast and where the sky is open.
static func veil_colour(c: float) -> Color:
	return Color(Look.MUTED, .2 * clampf(c, 0.0, 1.0))

## Where a mature storm's deep cloud turns the day dark (the field's `gloom`): a deep, dark
## teal from the palette (its accent darkened, still a colour: pure ink read as a hole), dense, so the darkest storms stand out
## from ordinary heavy rain as dark cores inside the bright rain.
static func storm_dark(rain: Color, g: float) -> Color:
	if g <= 0.0: return rain
	var k := smoothstep(0.0, .8, g)
	var deep := Look.ACCENT.darkened(.58)
	var c := rain.lerp(deep, k)
	c.a = maxf(rain.a, .92 * k)
	return c

## Rain over its veil, as one colour.
static func over(rain: Color, veil: Color) -> Color:
	var a := rain.a + veil.a * (1.0 - rain.a)
	if a <= 0.0: return Color(veil, 0.0)
	var c := (Color(rain.r, rain.g, rain.b) * rain.a + Color(veil.r, veil.g, veil.b) * veil.a * (1.0 - rain.a)) / a
	return Color(c.r, c.g, c.b, a)

## Worker: one picture of a field over `area` at `clock`: the rain (`grid()`), the cloud veil
## (round each cell, along its shape, and the deck between cells), composed and smoothed
## (twice the grid, cubic, with mipmaps, so no cell shows at any zoom), and the storms.
## Returns [Image, PackedVector3Array storms (x, z, storm), PackedFloat32Array rain].
static func paint(field: Object, area: Rect2, cells: Vector2i, clock: float) -> Array:
	var rain: PackedFloat32Array = field.grid(area.position, area.end, cells.x, cells.y, clock)
	# The cloud veil and the storms' gloom are soft and wide: worked out at half the grid
	# (a quarter of the work, most of the picture's time with big sheets) and smoothed up.
	var vc := Vector2i(maxi(2, (cells.x + 1) / 2), maxi(2, (cells.y + 1) / 2))
	var step := area.size / Vector2(vc)
	var cloud := PackedFloat32Array()
	cloud.resize(vc.x * vc.y)
	var gloom := PackedFloat32Array()
	gloom.resize(vc.x * vc.y)
	# The deck between cells: the field's own cover, coarse (it varies over tens of km).
	const COARSE := 4
	var cw := vc.x / COARSE + 2
	var ch := vc.y / COARSE + 2
	var deck := PackedFloat32Array()
	deck.resize(cw * ch)
	for j in ch:
		for i in cw:
			deck[j * cw + i] = float(field.background_cover(area.position + Vector2(i * COARSE + .5, j * COARSE + .5) * step, clock))
	for j in vc.y:
		var fj := float(j) / COARSE
		var j0 := mini(int(fj), ch - 2)
		for i in vc.x:
			var fi := float(i) / COARSE
			var i0 := mini(int(fi), cw - 2)
			var top := lerpf(deck[j0 * cw + i0], deck[j0 * cw + i0 + 1], fi - i0)
			var bottom := lerpf(deck[(j0 + 1) * cw + i0], deck[(j0 + 1) * cw + i0 + 1], fi - i0)
			# Only a thick deck shows: an open sky with fair-weather cloud is left clear.
			cloud[j * vc.x + i] = .55 * smoothstep(.45, .95, lerpf(top, bottom, fj - j0))
	# The cloud of each cell: wider than its rain, along its shape; the gloom under its core.
	var storms := PackedVector3Array()
	for cell: Dictionary in field.cells_near(area.get_center(), clock, area.size.length() * .5):
		var c: float = cell.cloud
		var dark: float = cell.get("gloom", 0.0)
		# Marked where lightning is likely, or where the storm darkens the day.
		if (float(cell.storm) >= .35 or dark > .5) and area.has_point(cell.centre): storms.append(Vector3(cell.centre.x, cell.centre.y, maxf(float(cell.storm), dark)))
		if c <= 0.0: continue
		var length: float = cell.get("length", cell.radius)
		var width: float = cell.get("width", cell.radius)
		var heading: float = cell.get("heading", 0.0)
		var axis := Vector2(sin(heading), cos(heading))
		var across := axis.orthogonal()
		var reach := maxf(length, width) * 1.9
		var centre: Vector2 = cell.centre
		var c0 := clampi(int((centre.x - reach - area.position.x) / step.x), 0, vc.x - 1)
		var c1 := clampi(int((centre.x + reach - area.position.x) / step.x), 0, vc.x - 1)
		var r0 := clampi(int((centre.y - reach - area.position.y) / step.y), 0, vc.y - 1)
		var r1 := clampi(int((centre.y + reach - area.position.y) / step.y), 0, vc.y - 1)
		for j in range(r0, r1 + 1):
			for i in range(c0, c1 + 1):
				var rel := area.position + (Vector2(i, j) + Vector2(.5, .5)) * step - centre
				var a := rel.dot(axis) / length
				var b := rel.dot(across) / width
				var uu := a * a + b * b
				if uu >= 3.61: continue
				var u := sqrt(uu)
				var k := j * vc.x + i
				cloud[k] = maxf(cloud[k], c * (1.0 - smoothstep(.55, 1.9, u)))
				if dark > 0.0 and u < 1.05: gloom[k] = maxf(gloom[k], dark * (1.0 - smoothstep(.45, 1.05, u)))
	var bytes := PackedByteArray()
	bytes.resize(rain.size() * 4)
	var k := 0
	for j in cells.y:
		# The half grid's value at this cell, bilinear.
		var fj := clampf((j + .5) * .5 - .5, 0.0, vc.y - 1.001)
		var j0 := int(fj)
		var tj := fj - j0
		for i in cells.x:
			var fi := clampf((i + .5) * .5 - .5, 0.0, vc.x - 1.001)
			var i0 := int(fi)
			var ti := fi - i0
			var q := j0 * vc.x + i0
			var cl := lerpf(lerpf(cloud[q], cloud[q + 1], ti), lerpf(cloud[q + vc.x], cloud[q + vc.x + 1], ti), tj)
			var gl := lerpf(lerpf(gloom[q], gloom[q + 1], ti), lerpf(gloom[q + vc.x], gloom[q + vc.x + 1], ti), tj)
			var col := over(storm_dark(rain_colour(rain[k]), gl), veil_colour(cl))
			bytes[k * 4] = col.r8; bytes[k * 4 + 1] = col.g8; bytes[k * 4 + 2] = col.b8; bytes[k * 4 + 3] = col.a8
			k += 1
	var image := Image.create_from_data(cells.x, cells.y, false, Image.FORMAT_RGBA8, bytes)
	image.resize(cells.x * 2, cells.y * 2, Image.INTERPOLATE_CUBIC)
	image.generate_mipmaps()
	return [image, storms, rain]
## Plain words for the weather at a place (`sample()`): "dry", "showers", "heavy rain"...
static func words(s: Dictionary, clock: float) -> String:
	var rain: float = s.get("rain", 0.0)
	if float(s.get("gloom", 0.0)) > .5: return "severe storm"
	if float(s.get("storm", 0.0)) >= .35 and rain >= .3: return "thunderstorm"
	if rain >= .62: return "heavy rain"
	if rain >= .36: return "rain"
	if rain >= .05: return "light rain"
	if float(s.get("cloud", 0.0)) >= .2: return "showers near"
	var hour := fposmod(clock / 3600.0, 24.0)
	if float(s.get("cover", 0.0)) >= .7: return "overcast"
	return "clear" if hour < 6.0 or hour >= 19.0 else ("sunny" if float(s.get("cover", 0.0)) < .5 else "dry")

## The places the line under the overview speaks of (station codes, in order).
const PLACES := ["CLT", "PGT", "ERS", "KTYM", "TVC", "MDU"]
## A storm mark within MARK_GAP pixels of one already drawn is left out: a squall line of
## cells is one row of bolts, not a heap.
const MARK_GAP := 20.0
static func crowded(marked: PackedVector2Array, p: Vector2) -> bool:
	for q in marked:
		if q.distance_squared_to(p) < MARK_GAP * MARK_GAP: return true
	return false

var _marked := PackedVector2Array()

## The storm mark: a gold bolt with a dark edge, 24 px, made once (drawn as one texture per
## storm: a disc and a polygon each cost the main thread about 20 microseconds a storm).
static var _storm_icon: ImageTexture
static func storm_icon() -> Texture2D:
	if _storm_icon != null: return _storm_icon
	const N := 24
	var bolt := PackedVector2Array([Vector2(13.5, 4), Vector2(7.5, 13), Vector2(11, 13), Vector2(9.5, 20.5), Vector2(16.5, 10.5), Vector2(13, 10.5)])
	var image := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var p := Vector2(x + .5, y + .5)
			# The bolt with a thin dark edge, no disc: the storm's own colour (storm-dark) shows round it.
			var c := Color(Look.INK, 0.0)
			if Geometry2D.is_point_in_polygon(p, bolt): c = Look.GOLD
			else:
				for o in [Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2)]:
					if Geometry2D.is_point_in_polygon(p + o, bolt): c = Color(Look.INK, .85)
			image.set_pixel(x, y, c)
	_storm_icon = ImageTexture.create_from_image(image)
	return _storm_icon

## Columns and rows of the grid over `area`: LONG_CELLS along its longer side.
static func grid_size(area: Rect2) -> Vector2i:
	var long := maxf(area.size.x, area.size.y)
	if long <= 0.0: return Vector2i(1, 1)
	return Vector2i(maxi(2, roundi(LONG_CELLS * area.size.x / long)), maxi(2, roundi(LONG_CELLS * area.size.y / long)))

# ---- what is shown ----
var choice := "clear"
var field_seed := 1
## The sliders' tuning of the field shown ({} the preset as it is).
var tuning := {}
var clock := 0.0                    # railway seconds
## The player's place (map metres), or INF for none: marked "YOU".
var you := Vector2(INF, INF)
var you_label := "YOU"
## A journey's route (map metres) drawn over the rain, with its stops: the weather prompt.
var route := PackedVector2Array()
var route_stops := PackedVector2Array()

## The way along the railway's lines through `places` (a service's calls in order): each
## pair joined along the line they both lie on (within 3 km of it), straight where none does.
static func route_through(places: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in range(places.size() - 1):
		var a := places[k]
		var b := places[k + 1]
		var best := PackedVector2Array()
		var best_gap := 3000.0
		for line: PackedVector2Array in _lines:
			var ia := _closest(line, a)
			var ib := _closest(line, b)
			var gap := maxf(line[ia].distance_to(a), line[ib].distance_to(b))
			if gap < best_gap:
				best_gap = gap
				best = line.slice(mini(ia, ib), maxi(ia, ib) + 1)
				if ia > ib: best.reverse()
		if best.is_empty(): best = PackedVector2Array([a, b])
		out.append(a)
		out.append_array(best)
		out.append(b)
	return out

static func _closest(line: PackedVector2Array, p: Vector2) -> int:
	var best := 0
	var least := INF
	for i in line.size():
		var d := line[i].distance_squared_to(p)
		if d < least:
			least = d
			best = i
	return best
## Footer under the map ("drag" / "keys") left to the screen; the legend is drawn here.
var show_legend := true

# ---- the worker ----
var _task := -1
var _asked := ""                    # what the picture in hand (or on the way) shows
var _job := Job.new()

var _image: Image                   # the picture shown, smoothed (twice the grid)
var _rain := PackedFloat32Array()   # its rain grid, row by row (tests)
var _rain_cells := Vector2i.ONE
## Two textures: a new picture fades in over the last one (FADE seconds), so the rain moves
## smoothly as the overview plays and nothing jumps when a finer picture arrives.
const FADE := .35
var _textures: Array = [null, null]
var _current := 0
var _fade := 1.0
var _prev_area := Rect2()
## The line under the map: the weather at a few places, in plain words.
var places_text := ""
signal described(text: String)
var _storms := PackedVector3Array() # x, z, storm 0..1 of the picture shown
var _shown_clock := 0.0
var _shown_level := -1.0            # a fixed level's rain (no picture), or -1
var _shown_area := Rect2()          # the ground the picture shown covers
var _rails_ready := false
## Timings: the last grid on the worker, and the main thread's share (pick-up and draw).
var work_ms := 0.0
var pickup_ms := 0.0
var draw_ms := 0.0
var pictures := 0
var add_ms := 0.0

func _init() -> void:
	_job.maker = get_script()

func _ready() -> void:
	warm()
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(queue_redraw)
	resized.connect(func(): _asked = ""; _refresh())
	_layers()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _task >= 0: _job.take()
		_job.stop()

# ---- the worker: one thread of its own, waiting on a semaphore ----
# Handing a job to the shared pool (WorkerThreadPool.add_task) took 0.2-1.6 ms of the main
# thread now and then while the pool was busy, on the frame a preset was chosen; posting a
# semaphore to a thread that waits for it is cheaper. The thread runs a Job (not this
# control), so the control can be freed whenever: the job is stopped first.
class Job extends RefCounted:
	# Inputs, written by the main thread only while the worker is idle.
	var choice := ""
	var seed_value := 0
	var clock := 0.0
	var area := Rect2()
	var cells := Vector2i.ONE
	var tuning := {}
	var places: Array = []              # [name, Vector2]
	var given_field: Object             # a field to paint as it is (the dispatcher's map), else made from choice and seed
	# Outputs, read by the main thread only once done().
	var image: Image
	var rain := PackedFloat32Array()
	var storms := PackedVector3Array()
	var line := ""
	var ms := 0.0
	var maker: Script                   # this script, for its static helpers
	var _field: Object                  # kept while the choice and seed stay
	var _field_key := ""
	var _thread: Thread
	var _wake := Semaphore.new()
	var _lock := Mutex.new()
	var _finished := false
	var _stopping := false

	func post() -> void:
		if _thread == null:
			_thread = Thread.new()
			_thread.start(_loop)
		_wake.post()

	func _loop() -> void:
		while true:
			_wake.wait()
			if _stopping: return
			_work()
			_lock.lock()
			_finished = true
			_lock.unlock()

	func done() -> bool:
		_lock.lock()
		var finished := _finished
		_lock.unlock()
		return finished

	## Waits for the job (tests, captures, leaving), then takes it: ready for the next.
	func take() -> void:
		while not done(): OS.delay_usec(100)
		_lock.lock()
		_finished = false
		_lock.unlock()

	func stop() -> void:
		if _thread == null: return
		_stopping = true
		_wake.post()
		_thread.wait_to_finish()
		_thread = null

	## The field's grid over the area as pixels, and its storm cells.
	func _work() -> void:
		var began := Time.get_ticks_usec()
		if given_field != null:
			_field = given_field
			_field_key = ""
		else:
			if maker.field_script() == null: return
			var key := "%s:%d:%s" % [choice, seed_value, tuning]
			if _field == null or key != _field_key:
				_field = maker.make_field(choice, seed_value, tuning)
				_field_key = key
		var painted: Array = maker.paint(_field, area, cells, clock)
		image = painted[0]; storms = painted[1]; rain = painted[2]
		var said := PackedStringArray()
		for place: Array in places: said.append("%s %s" % [place[0], maker.words(_field.sample(place[1], clock), clock)])
		line = "   ·   ".join(said)
		ms = (Time.get_ticks_usec() - began) * .001
## Show `which` (a preset id or a fixed level) with `which_seed`, at railway `when`.
func show_choice(which: String, which_seed: int, when: float) -> void:
	choice = which
	field_seed = which_seed
	clock = when
	_refresh()

func set_clock(when: float) -> void:
	clock = when
	_refresh()

## The marks only (the travelling train, the route): no new picture.
func repaint_marks() -> void:
	if _marks != null: _marks.queue_redraw()

func _refresh() -> void:
	if is_level(choice) or field_script() == null:
		_shown_level = level_rain(choice, clock) if is_level(choice) else 0.0
		_shown_clock = clock
		_say("The same everywhere: %s" % str(Weather.LABELS[Weather.NAMES.find(choice)]).to_lower() if choice in Weather.NAMES else "")
		_storms = PackedVector3Array()
		_repaint()
		return
	_shown_level = -1.0
	_ask()

## Hand the worker the next picture to make, unless one is on the way (then it is asked
## for again when that one arrives).
func _ask() -> void:
	if not railway_ready(): return
	var key := "%s:%d:%d:%s" % [choice, field_seed, int(clock), tuning]
	if key == _asked or _task >= 0: return
	_asked = key
	_job.choice = choice
	_job.seed_value = field_seed
	_job.tuning = tuning.duplicate()
	_job.clock = clock
	_job.area = visible_area()
	_job.cells = grid_size(_job.area)
	if _job.places.is_empty(): _job.places = _place_list()
	var t0 := Time.get_ticks_usec()
	_task = 1
	_job.post()
	add_ms = (Time.get_ticks_usec() - t0) * .001

func _process(_delta: float) -> void:
	if _lines.is_empty():
		if railway_ready():
			_refresh()
			if _rails != null: _rails.queue_redraw()
		return
	if _fade < 1.0:
		_fade = minf(1.0, _fade + _delta / FADE)
		queue_redraw()
	if _task < 0 or not _job.done(): return
	_pickup()

## The places the line names: [short name, map place].
func _place_list() -> Array:
	var out := []
	for code in PLACES:
		for st: Array in _stations:
			if st[0] == code:
				out.append([str(st[1]).replace(" Junction", "").replace(" Jn", "").replace(" Central", "").replace("Thiruvananthapuram", "Trivandrum"), st[2]])
				break
	return out

func _say(text: String) -> void:
	if text == places_text: return
	places_text = text
	described.emit(text)

## Waits for the railway and the picture on the way and takes them (tests, captures).
func settle() -> void:
	if _geo_task >= 0:
		PoolJob.wait_for_task_completion(_geo_task)
		_geo_task = -1
		_adopt_railway()
	railway_ready()
	if _shown_level < 0.0: _ask()
	if _task >= 0: _pickup()

func _pickup() -> void:
	var began := Time.get_ticks_usec()
	_job.take()
	_task = -1
	var picture: Image = _job.image
	if picture != null:
		# Into the texture not shown now, which then fades in over the other.
		var next := 1 - _current
		var texture: ImageTexture = _textures[next]
		if texture == null or texture.get_width() != picture.get_width() or texture.get_height() != picture.get_height():
			_textures[next] = ImageTexture.create_from_image(picture)
		else:
			texture.update(picture)
		_fade = 0.0 if _textures[_current] != null and _shown_level < 0.0 else 1.0
		_current = next
		_image = picture
		_rain = _job.rain
		_rain_cells = _job.cells
		_storms = _job.storms
		_prev_area = _shown_area
		_shown_area = _job.area
		_shown_clock = _job.clock
		work_ms = _job.ms
		pictures += 1
		_say(_job.line)
	pickup_ms = (Time.get_ticks_usec() - began) * .001
	_repaint()
	# The choice or the clock moved on while this one was made.
	if _shown_level < 0.0: _ask()

## True while a picture is being made or one is still wanted.
func busy() -> bool:
	return _task >= 0 or (_shown_level < 0.0 and _asked != "%s:%d:%d" % [choice, field_seed, int(clock)])

# ---- where things are on the control ----

## The transform from map metres to the control: north up, the railway fitted.
func map_transform() -> Transform2D:
	var area := _bounds if _bounds.has_area() else Rect2(-60000, -200000, 270000, 400000)
	var room := size - Vector2(24, 24 + (34 if show_legend else 0))
	var scale := minf(room.x / area.size.x, room.y / area.size.y)
	if scale <= 0.0: scale = 1e-4
	var origin := Vector2(12, 12) + (room - area.size * scale) * .5 - area.position * scale
	return Transform2D(0.0, Vector2(scale, scale), 0.0, origin)

## The ground the whole control shows (the railway fitted, sea and plains round it).
func visible_area() -> Rect2:
	if size.x < 8.0 or size.y < 8.0: return _bounds
	var back := map_transform().affine_inverse()
	return Rect2(back * Vector2.ZERO, Vector2.ZERO).expand(back * size)

func to_control(place: Vector2) -> Vector2:
	return map_transform() * place

func to_map(point: Vector2) -> Vector2:
	return map_transform().affine_inverse() * point

## The grid cell (column, row) a place on the map falls in, for the picture now shown.
func cell_at(place: Vector2) -> Vector2i:
	var cells := _rain_cells
	var f := (place - _shown_area.position) / _shown_area.size
	return Vector2i(clampi(int(f.x * cells.x), 0, cells.x - 1), clampi(int(f.y * cells.y), 0, cells.y - 1))

## The picture's pixel colour at a place (tests: grid to picture).
func shade_at(place: Vector2) -> Color:
	if _image == null: return Color(0, 0, 0, 0)
	var f := (place - _shown_area.position) / _shown_area.size
	return _image.get_pixel(clampi(int(f.x * _image.get_width()), 0, _image.get_width() - 1), clampi(int(f.y * _image.get_height()), 0, _image.get_height() - 1))

## The rain grid's value at a place, for the picture now shown.
func rain_at(place: Vector2) -> float:
	if _rain.is_empty(): return 0.0
	var at := cell_at(place)
	return _rain[at.y * _rain_cells.x + at.x]

static func clock_text(seconds: float) -> String:
	var minutes := int(floor(fposmod(seconds, 86400.0) / 60.0))
	return "%02d:%02d" % [minutes / 60, minutes % 60]

# ---- drawing ----
# Three canvas items, so that a new picture redraws only what moves: this control draws
# the ground and the rain; `_rails` (over it) the lines, stations and legend, redrawn only
# when the control's size changes; `_marks` (over that) the storms, the player and the clock.

## A canvas item that draws by calling back its owner.
class Layer extends Control:
	var paint: Callable
	func _init(painter: Callable) -> void:
		paint = painter
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	func _draw() -> void:
		paint.call(self)

var _rails: Control
var _marks: Control
var _frame_box: StyleBoxFlat
var _stamp: StyleBoxFlat

func _layers() -> void:
	if _rails != null: return
	_frame_box = Look.box(Relief.SEA, 0, Look.LINE)
	_stamp = Look.box(Color(Look.INK, .82), 0, Color(1, 1, 1, .08))
	_rails = Layer.new(_draw_rails)
	add_child(_rails)
	_marks = Layer.new(_draw_marks)
	add_child(_marks)
	resized.connect(_rails.queue_redraw)

## A new picture (or a fixed level's shade): the rain and the marks, not the lines.
func _repaint() -> void:
	queue_redraw()
	if _rails != null and not _rails_ready: _rails.queue_redraw()
	if _marks != null: _marks.queue_redraw()

func _draw() -> void:
	var began := Time.get_ticks_usec()
	_layers()
	draw_style_box(_frame_box, Rect2(Vector2.ZERO, size))
	if _lines.is_empty(): return
	var area := visible_area()
	draw_set_transform_matrix(map_transform())
	# The ground, as on the dispatcher's map: sea, backwaters and shaded hills.
	var ground := _ground()
	if ground != null:
		draw_texture_rect_region(ground, area, Rect2((area.position - Relief.ORIGIN) / Relief.METRES_PER_PIXEL, area.size / Relief.METRES_PER_PIXEL), Color(1, 1, 1, .9))
	else:
		draw_rect(area, Relief.LAND)
	# The rain.
	if _shown_level >= 0.0:
		var flat := rain_colour(_shown_level)
		if flat.a > 0.0: draw_rect(area, flat)
	elif _textures[_current] != null:
		var before: Texture2D = _textures[1 - _current]
		if _fade < 1.0 and before != null: draw_texture_rect(before, _prev_area, false, Color(1, 1, 1, 1.0 - _fade))
		draw_texture_rect(_textures[_current], _shown_area, false, Color(1, 1, 1, _fade if before != null else 1.0))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_ms = (Time.get_ticks_usec() - began) * .001

func _draw_rails(canvas: Control) -> void:
	_rails_ready = not _lines.is_empty()
	if _lines.is_empty():
		canvas.draw_string(Look.font(500), Vector2(24, size.y * .5), "Drawing the map…", HORIZONTAL_ALIGNMENT_LEFT, -1, Look.BODY, Look.MUTED)
		return
	var view := map_transform()
	for line: PackedVector2Array in _lines:
		canvas.draw_polyline(view * line, Color(PlanMap.PAPER, .8), 4.0, true)
	for line: PackedVector2Array in _lines:
		canvas.draw_polyline(view * line, PlanMap.RAIL.lightened(.35), 2.0, true)
	# Stations: the principal ones, and the key ones named.
	var font := Look.font(500)
	for st: Array in _stations:
		if not st[3]: continue
		var p: Vector2 = view * (st[2] as Vector2)
		canvas.draw_circle(p, 4.0, PlanMap.PAPER)
		canvas.draw_circle(p, 2.6, Look.TEXT)
		if not str(st[0]) in PlanMap.KEY_STATIONS: continue
		var name := str(st[1]).replace(" Junction", "").replace(" Jn", "").replace(" Central", "")
		# Coast stations named to seaward, inland ones to landward.
		var east: bool = str(st[0]) in ["CBE", "PGT", "NIL", "KTYM", "SRR", "TEN", "VPT", "MDU", "DG", "POY", "PLNI"]
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION).x
		var at := p + (Vector2(8, 4) if east else Vector2(-8 - w, 4))
		canvas.draw_string(font, at + Vector2(1, 1), name, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION, Color(0, 0, 0, .7))
		canvas.draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION, Look.TEXT)
	if show_legend: _draw_legend(canvas)

func _bolt_at(canvas: Control, p: Vector2, c: Color, r: float) -> void:
	canvas.draw_texture_rect(storm_icon(), Rect2(p - Vector2(r, r) * 1.3, Vector2(r, r) * 2.6), false, Color(1, 1, 1, c.a))


func _draw_marks(canvas: Control) -> void:
	var began := Time.get_ticks_usec()
	if _lines.is_empty(): return
	var view := map_transform()
	# Storms: a ring and a bolt where a cell may throw lightning.
	_marked.clear()
	for storm in _storms:
		var p := view * Vector2(storm.x, storm.y)
		if crowded(_marked, p): continue
		_marked.append(p)
		_bolt_at(canvas, p, Color(Look.GOLD, lerpf(.55, 1.0, storm.z)), 9.0)
	# A journey's route and its stops.
	if route.size() >= 2:
		canvas.draw_polyline(view * route, Color(Look.INK, .7), 6.0, true)
		canvas.draw_polyline(view * route, Look.ACCENT, 3.0, true)
		for stop in route_stops:
			canvas.draw_circle(view * stop, 3.5, Look.INK)
			canvas.draw_circle(view * stop, 2.2, Look.ACCENT)
	# The player (or the train on its booked times).
	if you.is_finite():
		var p := view * you
		canvas.draw_circle(p, 6.5, Color(Look.ACCENT, .25))
		canvas.draw_arc(p, 6.5, 0, TAU, 24, Look.ACCENT, 2.0, true)
		canvas.draw_string(Look.font(600), p + Vector2(10, -6), you_label, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION, Look.ACCENT)
	# The clock of the picture, top left.
	canvas.draw_style_box(_stamp, Rect2(Vector2(12, 12), Vector2(86, 34)))
	canvas.draw_string(Look.figures(600), Vector2(24, 36), clock_text(_shown_clock), HORIZONTAL_ALIGNMENT_LEFT, -1, Look.LEAD, Look.TEXT)
	draw_ms += (Time.get_ticks_usec() - began) * .001

func _draw_legend(canvas: Control) -> void:
	var y := size.y - 22.0
	var x := 14.0
	var font := Look.font(500)
	canvas.draw_style_box(_stamp, Rect2(6, y - 16, 650, 26))
	for entry in [[.25, "Light"], [.5, "Medium"], [.75, "Heavy"], [1.0, "Downpour"]]:
		canvas.draw_rect(Rect2(x, y - 10, 26, 14), Relief.LAND)
		canvas.draw_rect(Rect2(x, y - 10, 26, 14), rain_colour(entry[0]))
		canvas.draw_string(font, Vector2(x + 32, y + 2), entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION, Look.MUTED)
		x += 44 + font.get_string_size(entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION).x
	canvas.draw_rect(Rect2(x, y - 10, 26, 14), Relief.LAND)
	canvas.draw_rect(Rect2(x, y - 10, 26, 14), storm_dark(rain_colour(1.0), 1.0))
	canvas.draw_string(font, Vector2(x + 32, y + 2), "Storm-dark", HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION, Look.MUTED)
	x += 44 + font.get_string_size("Storm-dark", HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION).x
	_bolt_at(canvas, Vector2(x + 9, y - 3), Look.GOLD, 8.0)
	canvas.draw_string(font, Vector2(x + 24, y + 2), "Storm, lightning likely", HORIZONTAL_ALIGNMENT_LEFT, -1, Look.CAPTION, Look.MUTED)