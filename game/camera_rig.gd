extends Camera3D
## One camera with overview, pilot, passenger and head-out viewpoints.
## OVERVIEW — orbit around a pivot (right-drag orbit, left-drag pan, wheel zoom),
##            optionally following the train.
## CAB      — driver's seat in the leading cab (right-drag to look around).

enum Mode { OVERVIEW, CAB, PASSENGER, HEAD_OUT, WALKING }
var walking_transform: Callable

var head_out_transform: Callable
var head_out_side := -1
var _blend_duration := BLEND_TIME
var _close_driving_blend := false
var _blend_reference := Transform3D()
## Between two viewpoints aboard the train that are not the quick cab lean-out (a seat and its
## window, a seat and the cab, walking): the blend's start rides with the train too, moved each
## frame as the viewpoint blended to moves. (9 December 2026, the user: switching "from head out
## to inside or vice versa, the camera lags the train before catching up if the train is moving":
## the start stayed where it was on the ground for the 1.1 s of the blend.)
var _carried_blend := false
var _carried_target := Transform3D()
var _carried_valid := false
const ABOARD := [Mode.CAB, Mode.PASSENGER, Mode.HEAD_OUT, Mode.WALKING]

const BLEND_TIME := 1.1
const Budget := preload("res://game/railway_render_budget.gd")
var ground_height: Callable

var mode := Mode.OVERVIEW
var pivot := Vector3.ZERO
var yaw := -0.65
var pitch := -0.40
var distance := 205.0
var cab_fov := 70.0
var eye_offset := 0.0          # metres the inside camera is raised (gamepad camera shift)
var cab_yaw_limit := 2.6
var follow := true
var follow_preset := "follow_close"
var free_flight := false
var free_fov := 65.0
## Metres a second at full stick in the free camera. The controller's triggers change it
## (the user, 6 Dec 2026: speed up and slow down instead of zoom); kept between uses.
var free_speed := 8.0

var cab_transform: Callable     # () -> Transform3D
var passenger_transform: Callable
var follow_point: Callable      # () -> Vector3
var follow_heading: Callable    # () -> float: the followed train's yaw; the chase camera turns with it on a curve
var _follow_heading_last := 0.0

var _blend := 1.0
var _from := Transform3D()
var _from_fov := 60.0
var _look := Vector2.ZERO       # cab head-turn (yaw, pitch)
var _dragging := 0              # mouse button being dragged, 0 = none
var drag_moved := 0.0           # pixels moved during the current left-button press
var _follow_anchor := Vector3.ZERO
var _follow_anchor_valid := false
## The free camera tied to a train (the user, 5 Dec 2026: move away from the head-out
## view to any distance and angle, and keep that place as the train runs). The free
## camera's eye and heading are carried along by the train's own movement each frame,
## turning with it through curves, so the offset the player chose stays what it was.
## `tether_transform` gives the leading vehicle's transform.
var tethered := false
## The tied camera held where the player left it: the pad drives the train again (the
## user, 9 Dec 2026). The right stick still turns the view.
var tether_held := false
var tether_transform: Callable
## Which vehicle `tether_transform` gave: when it changes, that frame's movement is not
## carried (two vehicles' transforms are not one movement).
var tether_key := 0
var _tether_key_last := 0
var _tether_last := Transform3D()
var _tether_valid := false


func _ready() -> void:
	far = Budget.VIEW_DISTANCE
	near = 0.1
	if follow_point.is_valid():
		pivot = follow_point.call()
	global_transform = _target()


func set_mode(m: Mode) -> void:
	free_flight = false
	tether_held = false
	if m == mode:
		return
	_from = global_transform
	_from_fov = fov
	_blend = 0.0
	# Moving between close driving viewpoints should feel immediate.
	_close_driving_blend = mode in [Mode.CAB, Mode.HEAD_OUT] and m in [Mode.CAB, Mode.HEAD_OUT]
	_carried_blend = not _close_driving_blend and mode in ABOARD and m in ABOARD
	_carried_valid = false
	_blend_duration = .18 if _close_driving_blend else (.45 if _carried_blend else BLEND_TIME)
	if _close_driving_blend and head_out_transform.is_valid(): _blend_reference = head_out_transform.call(head_out_side)
	mode = m
	_follow_anchor_valid = false
	_look = Vector2.ZERO
	if m == Mode.OVERVIEW:
		follow = true
	# Where the new viewpoint is now, so the start rides with it from the first frame.
	if _carried_blend:
		_carried_target = _target(); _carried_valid = true


func toggle_mode() -> void:
	set_mode(Mode.CAB if mode == Mode.OVERVIEW else Mode.OVERVIEW)


func shift_origin(delta: Vector3) -> void:
	global_position -= delta
	pivot -= delta
	_from.origin -= delta
	_blend_reference.origin -= delta
	_carried_target.origin -= delta
	_follow_anchor -= delta
	_tether_last.origin -= delta


func enter_free(eye: Vector3, forward: Vector3) -> void:
	set_mode(Mode.OVERVIEW)
	tethered=false;_tether_valid=false
	follow=false;free_flight=true;pivot=eye;free_fov=65
	var angles:=Basis.looking_at(forward,Vector3.UP).get_euler()
	yaw=angles.y;pitch=angles.x
	_blend=1;global_transform=_target();fov=free_fov

## The free camera from where the view is now, tied to the train.
func enter_tethered() -> void:
	var here := global_transform if is_inside_tree() else transform
	var eye := here.origin
	var forward := -here.basis.z
	var field := clampf(fov, 18.0, 85.0)
	enter_free(eye, forward)
	free_fov = field; fov = field
	tethered = true

## The free camera tied to the train again, where it is.
func tie() -> void:
	tethered = true; tether_held = false; _tether_valid = false

## The tied camera let go of its train, where it is: an ordinary free camera.
func release_tether() -> void:
	tethered = false; tether_held = false; _tether_valid = false

## The rigid movement that takes what stood beside a vehicle at `before` to where it
## stands beside it at `after`: its travel, and its turn about the vertical only (a
## gradient or cant must not tilt the horizon).
static func carry(before: Transform3D, after: Transform3D) -> Transform3D:
	var turn := wrapf(heading(after.basis) - heading(before.basis), -PI, PI)
	var basis := Basis(Vector3.UP, turn)
	return Transform3D(basis, after.origin - basis * before.origin)

static func heading(basis: Basis) -> float:
	return atan2(-basis.z.x, -basis.z.z)

func jump_to(p: Vector3) -> void:
	set_mode(Mode.OVERVIEW)
	follow = false
	_from = global_transform
	_blend = 0.0
	pivot = p


func set_head_out(side: int) -> void:
	if mode == Mode.HEAD_OUT and side != head_out_side:
		_from = global_transform
		_from_fov = fov
		_blend = 0.0
		_blend_duration = .18
		_close_driving_blend = true
		_blend_reference = head_out_transform.call(side) if head_out_transform.is_valid() else Transform3D()
		_look = Vector2.ZERO
	head_out_side = -1 if side < 0 else 1
	set_mode(Mode.HEAD_OUT)


func _bound_eye(eye: Vector3) -> Vector3:
	var ground: float=ground_height.call(eye.x,eye.z) if ground_height.is_valid() else 0.0
	return Budget.bound_eye(eye,ground)

func _target() -> Transform3D:
	if mode == Mode.OVERVIEW and free_flight:
		pivot=_bound_eye(pivot)
		return Transform3D(Basis.from_euler(Vector3(pitch,yaw,0)),pivot)
	if mode == Mode.WALKING and walking_transform.is_valid():
		var t: Transform3D=walking_transform.call()
		t.basis=t.basis*Basis.from_euler(Vector3(_look.y,_look.x,0))
		return t
	if mode == Mode.HEAD_OUT and head_out_transform.is_valid():
		var t: Transform3D = head_out_transform.call(head_out_side)
		t.origin += t.basis.y * eye_offset
		t.basis = t.basis * Basis.from_euler(Vector3(_look.y, _look.x, 0))
		return t
	if mode == Mode.PASSENGER and passenger_transform.is_valid():
		var t: Transform3D = passenger_transform.call()
		t.origin += t.basis.y * eye_offset
		t.basis = t.basis * Basis.from_euler(Vector3(_look.y, _look.x, 0))
		return t
	if mode == Mode.CAB and cab_transform.is_valid():
		var t: Transform3D = cab_transform.call()
		t.origin += t.basis.y * eye_offset
		t.basis = t.basis * Basis.from_euler(Vector3(_look.y, _look.x, 0))
		return t
	distance=clampf(distance,3.0,Budget.ORBIT_DISTANCE)
	var offset := Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3(0, 0, distance)
	var pos := _bound_eye(pivot + offset)
	# Frame the railway in the open area above and left of the route desk.
	var right := Basis(Vector3.UP, yaw).x
	var target := pivot + right * distance * 0.12 - Vector3.UP * distance * 0.10
	# Close inspection frames the rail/wheels instead of looking below ground.
	target += Vector3.UP * .75 * (1.0 - smoothstep(12.0, 45.0, distance))
	return Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)


## One step of the camera that follows a train: carried with it, and turned with it on a curve.
func follow_step(delta: float) -> void:
	var anchor: Vector3 = follow_point.call()
	if _follow_anchor_valid:
		pivot += anchor - _follow_anchor
	pivot = pivot.lerp(anchor, 1.0 - exp(-4.0 * delta))
	if follow_heading.is_valid():
		var way: float = follow_heading.call()
		var turned := wrapf(way - _follow_heading_last, -PI, PI)
		if _follow_anchor_valid and absf(turned) < .2: yaw += turned # (more than that is another train)
		_follow_heading_last = way
	_follow_anchor = anchor
	_follow_anchor_valid = true


func _process(delta: float) -> void:
	if mode == Mode.WALKING and walking_transform.is_valid():
		pivot=(walking_transform.call() as Transform3D).origin
	if mode == Mode.HEAD_OUT and head_out_transform.is_valid():
		pivot = (head_out_transform.call(head_out_side) as Transform3D).origin
	if mode == Mode.PASSENGER and passenger_transform.is_valid():
		pivot = (passenger_transform.call() as Transform3D).origin
	if mode == Mode.CAB and cab_transform.is_valid():
		pivot = (cab_transform.call() as Transform3D).origin
	if mode == Mode.OVERVIEW and follow and follow_point.is_valid(): follow_step(delta)
	else:
		_follow_anchor_valid = false
	if mode == Mode.OVERVIEW and free_flight and tethered and tether_transform.is_valid():
		var now: Transform3D = tether_transform.call()
		if _tether_valid and tether_key == _tether_key_last:
			var moved := carry(_tether_last, now)
			pivot = moved * pivot
			yaw += moved.basis.get_euler().y
		_tether_last = now
		_tether_key_last = tether_key
		_tether_valid = true
	else:
		_tether_valid = false
	var target := _target()
	var target_fov := cab_fov if mode != Mode.OVERVIEW else (free_fov if free_flight else 55.0)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / _blend_duration)
		var t := smoothstep(0.0, 1.0, _blend)
		var start := _from
		# Carry the blend start with the cab; a moving train must not leave its
		# camera behind during the quick lean-out transition, including curves.
		if _close_driving_blend and head_out_transform.is_valid():
			var anchor: Transform3D = head_out_transform.call(head_out_side)
			start = anchor * _blend_reference.affine_inverse() * _from
		elif _carried_blend:
			# The start goes where the train has taken the viewpoint since the last frame.
			if _carried_valid: _from = target * _carried_target.affine_inverse() * _from
			_carried_target = target; _carried_valid = true
			start = _from
		global_transform = start.interpolate_with(target, t)
		fov = lerpf(_from_fov, target_fov, t)
	else:
		global_transform = target
		fov = target_fov
	# Old saves and blends must obey the same ceiling as live input.
	if mode == Mode.OVERVIEW: global_position=_bound_eye(global_position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = mb.button_index
			if mb.button_index == MOUSE_BUTTON_LEFT:
				drag_moved = 0.0
		elif not mb.pressed and mb.button_index == _dragging:
			_dragging = 0
		# Releasing look keeps the chosen direction. Recenter deliberately.
		if mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE and mode != Mode.OVERVIEW:
			_look = Vector2.ZERO
		if mode != Mode.OVERVIEW and mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				cab_fov = maxf(24.0, cab_fov - 4.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cab_fov = minf(82.0, cab_fov + 4.0)
		if mode == Mode.OVERVIEW and mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				if free_flight:free_fov=maxf(18,free_fov-4)
				else:distance = maxf(3.0, distance * 0.88)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if free_flight:free_fov=minf(85,free_fov+4)
				else:distance = minf(Budget.ORBIT_DISTANCE, distance / 0.88)
	elif event is InputEventMouseMotion and _dragging != 0:
		var rel := (event as InputEventMouseMotion).relative
		if _dragging == MOUSE_BUTTON_RIGHT:
			if mode == Mode.OVERVIEW:
				yaw -= rel.x * 0.005
				pitch = clampf(pitch - rel.y * 0.004, -1.45 if free_flight else -1.5, 1.45 if free_flight else -.05)
			else:
				_look.x = wrapf(_look.x-rel.x*.005,-PI,PI) if mode==Mode.WALKING else clampf(_look.x-rel.x*.005,-cab_yaw_limit,cab_yaw_limit)
				_look.y = clampf(_look.y - rel.y * 0.004, -0.95, 0.85)
		elif mode == Mode.OVERVIEW:   # left or middle drag pans
			drag_moved += rel.length()
			if _dragging == MOUSE_BUTTON_MIDDLE or drag_moved > 6.0:
				follow = false
				var right := global_transform.basis.x
				var fwd := Vector3(-global_transform.basis.z.x, 0, -global_transform.basis.z.z).normalized()
				# The tied free camera moves faster the further it is from where it began, and
				# Shift drags it up and down.
				var step := (.012 if free_flight else distance*.0016) * (3.0 if free_flight and tethered else 1.0)
				if free_flight and (event as InputEventMouseMotion).shift_pressed: pivot += Vector3.UP * rel.y * -step
				else: pivot -= (right * rel.x - fwd * rel.y) * step
		else:
			drag_moved += rel.length()
