extends RefCounted
## The run's rain on the dispatcher's map and Explore by time (docs/weather.md "Choosing the
## weather"): the weather field's rain over the part of the railway in view, as the same
## soft shaded areas as the weather screen's overview, with its storms marked, moving with
## the railway clock.
##
## The picture is made on a worker (`WeatherOverview.paint()`: the rain and its cloud veil over the
## view, about 224 cells across, smoothed) and handed over finished; the main thread only checks the worker, uploads a
## small picture when one is ready and draws one texture and a few marks with the map. A new
## grid is asked for when the clock has moved RECLOCK railway seconds or the view has moved
## or zoomed; never more than one is on the way.
const Overview := preload("res://game/weather_overview.gd")
const Look := preload("res://game/menu_theme.gd")
## Railway seconds between pictures (cells drift 2-10 m/s: 60-300 m a step).
const RECLOCK := 30.0
## Cells across the view's longer side.
const CELLS := 224
## Storms marked from this lightning likelihood.
const STORM_MARK := .35

## The seed Explore by time shows the weather with, drawn once a session, so the journey
## started from it can meet the same showers (game/weather_driver.gd may take it).
static var journey_seed := -1

var field: Object                   # the field drawn (main thread's reference)
var _task := -1
## The overview's worker (a thread of its own waiting on a semaphore; handing jobs to the busy
## shared pool cost the main thread up to 1.6 ms now and then), given the run's field.
var _job = Overview.Job.new()
var _textures: Array = [null, null]
var _current := 0
var _arrived_ms := -100000
var _prev_area := Rect2()
## A new picture fades in over the last one in this long (the desk redraws ten times a second).
const FADE_MS := 600.0
var area := Rect2()                 # the ground the picture covers
var clock := -INF                   # the railway clock it was made for
var storms := PackedVector3Array()  # x, z, storm 0..1
var _image: Image
var _marked := PackedVector2Array()
## Timings: the last grid on the worker, the last pick-up and draw on the main thread.
var work_ms := 0.0
var pickup_ms := 0.0
var draw_ms := 0.0
var pictures := 0
## All the main thread has spent here (update, pick-up, draw), for measuring a frame's share.
var spent_ms := 0.0

func _init() -> void:
	_job.maker = Overview
## The field a journey started now would have with the weather in the settings (Explore by
## time), or null with a fixed level.
static func settings_field() -> Object:
	var options = preload("res://game/graphics_options.gd").new()
	options.restore(false)
	var Weather := preload("res://game/weather.gd")
	var choice := Weather.canonical(str(options.values.weather))
	if not Weather.is_field(choice): return null
	if journey_seed < 0: journey_seed = preload("res://game/weather_field.gd").random_seed()
	return preload("res://game/weather_field.gd").make(choice, journey_seed)

## Called a few times a second with the map's field, the ground in view and the clock: picks
## up a finished picture, and asks for the next one when this one is out of date. True when
## a new picture arrived (the map redraws).
func update(which: Object, seen: Rect2, now: float) -> bool:
	var began := Time.get_ticks_usec()
	var arrived := _update(which, seen, now)
	spent_ms += (Time.get_ticks_usec() - began) * .001
	return arrived

func _update(which: Object, seen: Rect2, now: float) -> bool:
	var arrived := false
	if _task >= 0:
		if not _job.done(): return false
		_pickup()
		arrived = true
	if which == null:
		field = null
		return arrived
	if which != field or absf(now - clock) >= RECLOCK or not _job_area_holds(seen):
		_ask(which, seen, now)
	return arrived

## The picture on the way (or shown) still covers the view, finely enough.
func _job_area_holds(seen: Rect2) -> bool:
	return area.encloses(seen) and seen.size.x >= area.size.x * .45

func _ask(which: Object, seen: Rect2, now: float) -> void:
	field = which
	# A margin round the view, so a small pan needs no new picture.
	var wanted := seen.grow(maxf(seen.size.x, seen.size.y) * .15)
	var cells := Overview.grid_size(wanted) * CELLS / Overview.LONG_CELLS
	_job.given_field = which
	_job.area = wanted
	_job.cells = Vector2i(maxi(2, cells.x), maxi(2, cells.y))
	_job.clock = now
	clock = now
	area = wanted
	_task = 1
	_job.post()

func _pickup() -> void:
	var began := Time.get_ticks_usec()
	_job.take()
	_task = -1
	var picture: Image = _job.image
	if picture != null:
		var next := 1 - _current
		var texture: ImageTexture = _textures[next]
		if texture == null or texture.get_width() != picture.get_width() or texture.get_height() != picture.get_height():
			_textures[next] = ImageTexture.create_from_image(picture)
		else:
			texture.update(picture)
		_current = next
		_prev_area = _shown_area
		_shown_area = _job.area
		_image = picture
		storms = _job.storms
		work_ms = _job.ms
		pictures += 1
		_arrived_ms = Time.get_ticks_msec()
	pickup_ms = (Time.get_ticks_usec() - began) * .001

var _shown_area := Rect2()

## Waits for the picture on the way (tests, captures, leaving).
func settle() -> void:
	if _task >= 0: _pickup()

func shown() -> bool:
	return field != null and _textures[_current] != null
## Draws the rain on `canvas` with the map's transform (metres to the canvas) and its storms.
func draw(canvas: CanvasItem, view: Transform2D) -> void:
	if not shown(): return
	var began := Time.get_ticks_usec()
	canvas.draw_set_transform_matrix(view)
	var f := clampf((Time.get_ticks_msec() - _arrived_ms) / FADE_MS, 0.0, 1.0)
	var before: Texture2D = _textures[1 - _current]
	if f < 1.0 and before != null: canvas.draw_texture_rect(before, _prev_area, false, Color(1, 1, 1, 1.0 - f))
	canvas.draw_texture_rect(_textures[_current], _shown_area, false, Color(1, 1, 1, f if before != null else 1.0))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	var icon := Overview.storm_icon()
	_marked.clear()
	for storm in storms:
		var p: Vector2 = view * Vector2(storm.x, storm.y)
		if Overview.crowded(_marked, p): continue
		_marked.append(p)
		canvas.draw_texture_rect(icon, Rect2(p - Vector2(11, 11), Vector2(22, 22)), false, Color(1, 1, 1, lerpf(.55, 1.0, storm.z)))
	draw_ms = (Time.get_ticks_usec() - began) * .001
	spent_ms += draw_ms

## Stops the worker: the owner calls it before letting this go (the dispatcher's map does on
## its own deletion). The thread runs the job, never this object.
func release() -> void:
	if _task >= 0:
		_job.take()
		_task = -1
	_job.stop()
