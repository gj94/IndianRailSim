extends "res://tools/look_platform_life.gd"
## tools/look_platform_life.gd with views of a platform itself (docs/station-life-plan.md):
##   <godot> --path . --resolution 1600x900 --script res://tools/look_station.gd -- --at=KYJ --views=p-20_0.5_8,p40_0.3_-10 [options]
## p<s>[_<across>[_<yaw>[_<pitch>[_<height>]]]]   standing on the platform, s metres from its middle; across: 0 at the
##            coping, 1 at the back (default 0.55); looking along it, yaw degrees towards the back
##            (180 = looking the other way), pitch degrees up; height of the eye over the floor (default 1.6)
## --face=<n>   the n-th usable face of the station (default: the one the building stands behind)
## w<s>       the same place seen out of a coach window of the train at that platform, square to it
## Every view and option of the tools under it works as well.
const Bands := preload("res://game/station_platform_bands.gd")
const Civil := preload("res://game/station_platform_civil.gd")
var _aimed := {}

func _frame(place: Dictionary, view: String) -> bool:
	_aimed = {}
	if not (view.begins_with("p") or view.begins_with("w")) or not view.substr(1, 1) in "-0123456789": return super(place, view)
	_aimed = {place = place, view = view}
	return _stand()

func _stand() -> bool:
	var view: String = _aimed.view
	var part := view.substr(1).split("_")
	var num := func(i: int, other: float) -> float: return part[i].to_float() if part.size() > i else other
	for station: Dictionary in world.stations:
		if not station.platform_tracks.has(_aimed.place.edge): continue
		var usable: Array = Bands.faces(station).filter(func(f): return Bands.usable(f))
		if usable.is_empty(): break
		var face: Dictionary = Civil._main_face(station, usable)
		if args.has("face"): face = usable[clampi(int(args.face), 0, usable.size() - 1)]
		var g: TrackGraph = world.graph
		var middle: float = preload("res://game/station_furniture.gd").middle_of(g.edges[face.edge])
		var s: float = middle + num.call(0, 0.0)
		var f: Vector3 = g.tangent(face.edge, s, 1); f.y = 0; f = f.normalized()
		var out: Vector3 = f.cross(Vector3.UP) * float(face.platform_side)
		var across: float = num.call(1, .55)
		var eye: Vector3 = g.position(face.edge, s) + out * (2.02 + across * float(face.platform_width)) + Vector3.UP * (1.26 + num.call(4, 1.6))
		var yaw := deg_to_rad(num.call(2, 0.0))
		if view.begins_with("w"):
			eye = g.position(face.edge, s) + out * 1.1 + Vector3.UP * 3.0
			yaw = PI * .5
		var look: Vector3 = f * cos(yaw) + out * sin(yaw) + Vector3.UP * tan(deg_to_rad(num.call(3, -4.0)))
		var origin: Vector3 = wv.coordinate_origin
		lamp_car.visible = false
		cam.aim(eye - origin, eye + look * 20.0 - origin)
		if not _aimed.has("told"):
			print("STATION %s %s tier %s, %d faces, width %.1f, island %s" % [station.code, face.edge, Civil.shed_tier(station), usable.size(), face.platform_width, face.island])
			_aimed.told = true
		return true
	printerr("LOOK no platform at ", _aimed.place.tag)
	return false

func _settle(first: bool) -> void:
	await super(first)
	if _aimed.is_empty(): return
	_stand()
	for i in 60: await process_frame
