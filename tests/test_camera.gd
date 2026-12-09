extends RefCounted
const Camera := preload("res://game/camera_rig.gd")
func test_mouse_look_stays_on_release_and_recenters_explicitly():
	var camera := Camera.new()
	camera.mode = Camera.Mode.CAB
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_RIGHT
	button.pressed = true
	camera._unhandled_input(button)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(60,-30)
	camera._unhandled_input(move)
	var look: Vector2 = camera._look
	button.pressed = false
	camera._unhandled_input(button)
	var held: bool = camera._look==look and look.length()>.1
	button.button_index = MOUSE_BUTTON_MIDDLE
	button.pressed = true
	camera._unhandled_input(button)
	var centered: bool = camera._look==Vector2.ZERO
	camera.free()
	return true if held and centered else "Mouse look must stay on release and center only on deliberate middle-click"

## The free camera tied to a train keeps its place beside it (camera_rig.gd `carry`).
func test_a_camera_tied_to_the_train_keeps_its_offset_through_travel_and_a_curve():
	var before := Transform3D(Basis(Vector3.UP, 0.0), Vector3(100, 5, -40))
	var after := Transform3D(Basis(Vector3.UP, deg_to_rad(30.0)), Vector3(160, 6, -95))
	var eye := before * Vector3(-12, 4, 30)        # behind and to the left of the vehicle
	var moved: Transform3D = Camera.carry(before, after)
	var carried := moved * eye
	if not carried.is_equal_approx(after * Vector3(-12, 4, 30)): return "the camera left its place beside the train: %s" % carried
	if not is_equal_approx(moved.basis.get_euler().y, deg_to_rad(30.0)): return "the camera did not turn with the train"
	# A gradient or cant must not tilt the camera: only the heading is followed.
	var canted := Transform3D(Basis(Vector3.UP, deg_to_rad(30.0)) * Basis(Vector3.RIGHT, .05) * Basis(Vector3.BACK, .08), after.origin)
	var level: Transform3D = Camera.carry(before, canted)
	if absf(level.basis.get_euler().x) > 1e-5 or absf(level.basis.get_euler().z) > 1e-5: return "cant or gradient tilted the camera"
	return true

func test_the_tied_camera_starts_where_the_view_is_and_rides_with_its_train():
	var camera := Camera.new()
	var frame := [Transform3D(Basis(), Vector3(0, 1, 0))]
	camera.tether_transform = func(): return frame[0]
	camera.transform = Transform3D(Basis(Vector3.UP, .4), Vector3(8, 6, 20))
	camera.fov = 60
	camera.enter_tethered()
	if not (camera.free_flight and camera.tethered and not camera.follow): return "not a tied free camera"
	if not camera.pivot.is_equal_approx(Vector3(8, 6, 20)): return "it did not start where the view was"
	camera._process(.016)
	frame[0] = Transform3D(Basis(), Vector3(0, 1, -50))   # the train runs 50 m on
	camera._process(.016)
	if not camera.pivot.is_equal_approx(Vector3(8, 6, -30)): return "it did not ride with the train: %s" % camera.pivot
	camera.shift_origin(Vector3(0, 0, -1000)); frame[0].origin -= Vector3(0, 0, -1000)   # the map's origin moves
	camera._process(.016)
	if not camera.pivot.is_equal_approx(Vector3(8, 6, 970)): return "a shift of the map's origin threw it off: %s" % camera.pivot
	camera.enter_free(Vector3.ZERO, Vector3.FORWARD)
	var freed: bool = not camera.tethered
	camera.free()
	return true if freed else "an ordinary free camera stayed tied"

## L3 at a head-out view frees the camera, still tied to the train; L3 again holds it
## where it is and the pad drives the train; A lets it go as a free camera where it is
## (game/controller_camera.gd `detach`, `release`). It is no stop on the D-pad cycle.
class TiedGame:
	var cam
	var hud := TiedHud.new()
	var train := TiedTrain.new()
	func _attached_camera() -> void: cam.enter_tethered()
	func _available_train() -> bool: return true
	func _train_frame() -> Transform3D: return Transform3D()
class TiedHud:
	func toast(_t: String) -> void: pass
class TiedTrain:
	var automatic := false

func test_left_stick_press_detaches_holds_and_a_frees_the_camera():
	var Pad = load("res://game/controller_camera.gd")
	var Motion = load("res://game/controller_camera_motion.gd")
	if "attached" in Pad.FOLLOW: return "the tied camera is still a stop on the D-pad cycle"
	var g := TiedGame.new()
	g.cam = Camera.new()
	g.cam.mode = 3
	g.cam.transform = Transform3D(Basis(Vector3.UP, .4), Vector3(8, 6, 20))
	var result = true
	Pad.detach(g)
	if Pad.current(g) != "attached" or not Motion.is_free(g.cam): result = "L3 at head out does not tie a moving camera to the train"
	g.cam.pivot = Vector3(30, 9, 4); g.cam.yaw = 1.1
	Pad.detach(g)
	if result is bool and not (g.cam.tether_held and g.cam.tethered and not Motion.is_free(g.cam)): result = "L3 again does not hand the pad back to the train"
	if result is bool and not (g.cam.mode == 0 and g.cam.pivot.is_equal_approx(Vector3(30, 9, 4)) and is_equal_approx(g.cam.yaw, 1.1)): result = "L3 again moved the camera"
	Pad.detach(g)
	if result is bool and not Pad.moving_tied(g): result = "a third L3 does not move the camera again"
	Pad.release(g)
	if result is bool and not (g.cam.free_flight and not g.cam.tethered and g.train.automatic and g.cam.pivot.is_equal_approx(Vector3(30, 9, 4))): result = "A does not leave a free camera where it was"
	Pad.detach(g)
	if result is bool and not (Pad.moving_tied(g) and g.cam.pivot.is_equal_approx(Vector3(30, 9, 4))): result = "L3 in the free camera does not tie it to the train again where it is"
	g.cam.free()
	var source := FileAccess.get_file_as_string("res://game/controller_camera.gd")
	if result is bool and not source.contains("elif event.pressed:detach(g)"): result = "the left stick press does not reach the gesture"
	return result

## The vehicle the tied camera rides with can change (the nearest one, game/main.gd
## `_train_frame`): the frame it changes on carries nothing, not the gap between the two.
func test_a_change_of_the_vehicle_the_tied_camera_rides_with_moves_nothing():
	var camera := Camera.new()
	var frame := [Transform3D(Basis(), Vector3(0, 1, 0))]
	camera.tether_transform = func(): return frame[0]
	camera.transform = Transform3D(Basis(), Vector3(4, 3, 100))
	camera.enter_tethered()
	camera._process(.016)
	frame[0] = Transform3D(Basis(Vector3.UP, .3), Vector3(2, 1.5, 88)); camera.tether_key = 5   # another vehicle, 12 m on and turned
	camera._process(.016)
	var still: bool = camera.pivot.is_equal_approx(Vector3(4, 3, 100))
	frame[0].origin += Vector3(0, 0, -10)
	camera._process(.016)
	var rode: bool = camera.pivot.is_equal_approx(Vector3(4, 3, 90))
	camera.free()
	if not still: return "the change of vehicle threw the camera"
	return true if rode else "it did not ride with the new vehicle"
