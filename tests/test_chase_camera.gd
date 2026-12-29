extends RefCounted
## The chase camera stands beside the train whichever way the line runs, and turns with it on a curve
## (29 Dec 2026: with an angle of the compass it stood inside the next coach where the line ran that way).
const Camera := preload("res://game/camera_rig.gd")
const Pad := preload("res://game/controller_camera.gd")

class View:
	var train := {length = 400.0}
	var bend := 0.0                      # the way the train points, radians
	func _point(back: float) -> Vector3: return Vector3(-sin(bend), 0, -cos(bend)) * (200.0 - back)
class Traffic:
	var followed_service := ""
class Game:
	var tv := View.new()
	var train_views := {}
	var traffic_presentation := Traffic.new()

func _beside(camera, bend: float) -> float: # metres from the middle line of the train
	var eye: Vector3 = camera._target().origin
	return absf(eye.dot(Vector3(cos(bend), 0, -sin(bend))))

func test_it_stands_clear_of_the_train_on_every_heading_and_turns_with_it():
	var g := Game.new(); var camera := Camera.new(); var result = true
	camera.mode = 0; camera.follow = true
	camera.follow_point = func(): return Vector3.ZERO
	camera.follow_heading = Pad.heading.bind(g)
	for step in 36:
		g.tv.bend = step * TAU / 36.0
		camera._follow_anchor_valid = false; camera.pivot = Vector3.ZERO
		camera.distance = 16; camera.pitch = -.23; camera.yaw = Pad.heading(g) + .65
		if _beside(camera, g.tv.bend) < 6.0: result = "%.1f m from the middle of the train at %d degrees" % [_beside(camera, g.tv.bend), step * 10]; break
		# A curve of 60 degrees, half a degree a frame.
		for i in 120: g.tv.bend += deg_to_rad(.5); camera.follow_step(.016)
		if _beside(camera, g.tv.bend) < 6.0: result = "%.1f m from the train after a curve from %d degrees" % [_beside(camera, g.tv.bend), step * 10]; break
	camera.free(); return result
