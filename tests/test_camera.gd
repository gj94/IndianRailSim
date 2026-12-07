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

## L3 at a head-out view frees the camera, still tied to the train; L3 again returns to
## that window (game/controller_camera.gd `detach`). It is no longer a stop on the D-pad cycle.
func test_left_stick_press_detaches_the_head_out_camera_and_returns():
	var source := FileAccess.get_file_as_string("res://game/controller_camera.gd")
	var Pad = load("res://game/controller_camera.gd")
	if "attached" in Pad.FOLLOW: return "the tied camera is still a stop on the D-pad cycle"
	var at := source.find("static func detach(g)")
	if at < 0: return "no detach gesture"
	var body := source.substr(at, source.find("static func ", at + 10) - at)
	if not (body.contains("g.cam.mode==3") and body.contains("g._attached_camera()")): return "L3 at head out does not tie the free camera to the train"
	if not body.contains("g._head_out_camera(int(from.side),false)"): return "L3 again does not return to the window it left"
	return true if source.contains("elif event.pressed:detach(g)") else "the left stick press does not reach the gesture"
