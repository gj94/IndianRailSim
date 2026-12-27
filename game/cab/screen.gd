extends SubViewport
## Base of every screen in a cab (docs/cabs/system.md). A class's screen extends this and gives two
## functions: what is to be seen, as rounded as it is shown, and how it is drawn. It is drawn again
## only when what is to be seen has changed, and looked at `every` seconds.
##
##   extends "res://game/cab/screen.gd"
##   func shown(v) -> Array: return [roundi(v.speed_kmh), v.emergency > .5]
##   func paint(on: Control, now: Array) -> void: on.draw_rect(Rect2(Vector2.ZERO, on.size), Color.BLACK)
##
## `v` is game/cab/values.gd. `on` is as large as the screen in pixels, origin top left; the picture
## is the quad's uv 0..1. Fonts and colours are the screen's own business.
const SHADER := preload("res://game/cab/screen.gdshader")

var every := .2
var bright := 1.0         # by day
var dim := .35            # at night
var painted := 0          # times drawn, for tests and the figures
var material: ShaderMaterial
var _canvas: Control
var _now: Array = []
var _wait := 0.0
var _light := -1.0

func shown(_v) -> Array: return []
func paint(_on: Control, _now_shown: Array) -> void: pass

func setup(row: Dictionary) -> void:
	size = row.get("pixels", Vector2i(512, 384))
	every = row.get("every", .2)
	bright = row.get("bright", 1.0); dim = row.get("dim", .35)
	disable_3d = true
	gui_disable_input = true
	msaa_2d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_canvas = Control.new()
	_canvas.size = Vector2(size)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(func(): if not _now.is_empty(): paint(_canvas, _now))
	add_child(_canvas)
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("picture", get_texture())
	material.set_shader_parameter("picture_size", Vector2(size))

## Each frame. `at_once`: the desk has just been put in, no waiting.
func follow(v, delta: float, at_once: bool = false) -> void:
	_wait -= delta
	if _wait > 0.0 and not at_once: return
	_wait = every
	var light := lerpf(bright, dim, v.night)
	if absf(light - _light) > .015:
		_light = light
		material.set_shader_parameter("light", light)
	var now := shown(v)
	if now == _now: return
	_now = now
	painted += 1
	_canvas.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE
