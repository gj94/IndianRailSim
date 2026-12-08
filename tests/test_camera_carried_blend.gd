extends RefCounted
## Switching between viewpoints aboard a moving train (a seat and its window): the camera's
## blend rides with the train and never falls behind it (game/camera_rig.gd).
const Rig := preload("res://game/camera_rig.gd")

var _x := 0.0
func _seat() -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(_x, 2.0, 0.0))
func _window(_side: int) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(_x, 2.0, 1.7))

func test_seat_to_head_out_keeps_up_with_a_moving_train():
	var tree: SceneTree = Engine.get_main_loop()
	var camera := Rig.new()
	tree.root.add_child(camera); camera.set_process(false)
	camera.passenger_transform = _seat
	camera.head_out_transform = _window
	camera.cab_transform = _seat
	_x = 0.0
	camera.set_mode(Rig.Mode.PASSENGER)
	for i in 120: camera._process(1.0 / 60.0)
	if camera.global_position.distance_to(_seat().origin) > .01: camera.free(); return "the camera is not at the seat: %s" % camera.global_position
	camera.set_head_out(1)
	var failure := ""
	var worst_behind := 0.0
	for i in 60:
		_x += 30.0 / 60.0 # 108 km/h
		camera._process(1.0 / 60.0)
		worst_behind = maxf(worst_behind, _x - camera.global_position.x)
		var across: float = camera.global_position.z
		if across < -.01 or across > 1.71: failure = "the camera left the line from the seat to the window: z %.2f" % across
	var at_end := camera.global_position.distance_to(_window(1).origin)
	camera.free()
	if not failure.is_empty(): return failure
	if worst_behind > .05: return "the camera fell %.2f m behind the train while leaning out" % worst_behind
	if at_end > .01: return "the camera is not at the window after a second: %.2f m off" % at_end
	return true
