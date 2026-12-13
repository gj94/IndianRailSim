extends "res://tools/look.gd"
## tools/look.gd with its film taken from a passenger's window instead of the cab: the eye
## 2.4 m over the rail and 1.3 m off the track's centre, looking out to one side and a
## little ahead, as a traveller in a window seat does. For judging the life beside the line
## (docs/line-life.md) from where it is mostly seen.
##
##   <godot> --path . --resolution 1600x900 --script res://tools/line_life_window.gd -- --at=<place> --views=cab --back=200 --film=200 --speed=60 [--window=left|right] [--ahead=<degrees from straight out, default 35>]
##
## Everything else is look.gd's (its header has the places and options).

func _film(place: Dictionary, view: String, out: String) -> void:
	var g: TrackGraph = world.graph
	var dir: int = int(place.get("dir", int(str(args.get("dir", "1")).to_int())))
	var back: float = float(args.get("back", "60"))
	var speed: float = float(args.get("speed", "25"))
	var side := -1.0 if str(args.get("window", "left")) == "left" else 1.0
	var turn := deg_to_rad(90.0 - float(args.get("ahead", "35")))
	var origin: Vector3 = wv.coordinate_origin
	for i in int(args.film):
		var at := _along(place.edge, place.s, dir, -back + speed * float(i + 1) / 60.0)
		var rail: Vector3 = g.position(at.edge, at.s)
		var ahead: Vector3 = g.tangent(at.edge, at.s, at.dir)
		var right := ahead.cross(Vector3.UP).normalized()
		var eye := rail + Vector3.UP * (RAIL_TOP + 2.4) + right * side * 1.3
		var look := ahead.rotated(Vector3.UP, -side * turn)
		cam.aim(eye - origin, eye + look * 30.0 - Vector3.UP * 4.0 - origin)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/window-%s-%03d.png" % [out, place.tag, i])
	print("LOOK window film %s: %d frames at %.0f m/s" % [place.tag, int(args.film), speed])
