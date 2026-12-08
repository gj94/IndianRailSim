extends CanvasLayer
## Head out in heavy rain, now and then a drop lands on the "lens" (your eye's view): a soft,
## out-of-focus blob that bends the view, slides a little and clears within a few seconds.
## Subtle by design: one every few seconds at speed in a downpour, none in light rain.
## Drawn under the HUD with game/shaders/lens_drops.gdshader. Presentation only.
const SHADER := preload("res://game/shaders/lens_drops.gdshader")
const PortedView := preload("res://game/ported_train_view.gd")
const MAX := 6
const ENABLED := false

var game
## Also in the cab when it has no windscreen in front of the eye (the WDM-3A/3D driver sits at
## the open corner of the cab, beside the short hood): game/windshield_rain.gd sets it.
var exposed := false
var _rect: ColorRect
var _material: ShaderMaterial
var _drops: Array = []   # {pos: Vector2 (screen uv), r (fraction of screen height), age, life, vel}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	layer = -4
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect.material = _material
	_rect.visible = false
	add_child(_rect)
	_rng.randomize()

func update(delta: float, rain: float, speed: float) -> void:
	var head_out: bool = game != null and game.cam != null and (game.cam.mode == 3 or (exposed and game.cam.mode == 1))
	# Off (the user, 7 December 2026, of a grey disc over the headlit track: "I want it to look
	# realistic"): the view is a person's eyes, not a camera's lens, and rain in your face does
	# not hang in front of the scene as a soft ball.
	if not ENABLED or not head_out:
		_drops.clear()
		_rect.visible = false
		return
	# Facing the way the train goes, more rain reaches the eye.
	var facing := 1.0
	var tv = game.get("tv")
	if tv is PortedView and game.cam != null and not tv.cars.is_empty():
		var fwd: Vector3 = -(game.cam as Node3D).global_basis.z
		var lead: Node3D = tv.cars[0]
		facing = clampf(fwd.dot(-lead.global_basis.z) * signf(float(tv._direction(0))) + 0.4, 0.15, 1.4)
	var rate := maxf(rain - 0.45, 0.0) * (0.25 + speed / 35.0) * facing
	if _drops.size() < MAX and _rng.randf() < rate * delta:
		_drops.append({pos = Vector2(_rng.randf_range(0.08, 0.92), _rng.randf_range(0.1, 0.8)),
			r = _rng.randf_range(0.035, 0.085), age = 0.0, life = _rng.randf_range(1.6, 4.0),
			vel = Vector2(_rng.randf_range(-0.01, 0.01), _rng.randf_range(0.004, 0.03))})
	var packed := PackedVector4Array()
	var kept := []
	for d: Dictionary in _drops:
		d.age += delta
		if d.age >= d.life: continue
		d.pos += d.vel * delta * (1.0 + speed / 20.0)
		var fade: float = minf(d.age / 0.08, 1.0) * (1.0 - smoothstep(d.life * 0.55, d.life, d.age))
		packed.append(Vector4(d.pos.x, d.pos.y, d.r * (1.0 - 0.3 * d.age / d.life), fade))
		kept.append(d)
	_drops = kept
	_rect.visible = not packed.is_empty()
	if packed.is_empty(): return
	while packed.size() < MAX: packed.append(Vector4.ZERO)
	_material.set_shader_parameter("drops", packed)
	_material.set_shader_parameter("count", kept.size())
