extends "res://tools/look.gd"
## tools/look.gd with views that stand on a platform among the waiting crowd
## (game/platform_crowd_view.gd), for judging the people where they are seen:
##   <godot> --path . --resolution 1600x900 --script res://tools/look_people.gd -- --at=ERS --views=pf2,pf10,pf40 [--time=22:00] [--gpu] [--who=3]
## pf<metres>   eye height on the platform of the place's road, that far along it from one
##              of the waiting groups (--who=<n> picks the group; default the middle one)
## Every other view and option is look.gd's.
const Plan := preload("res://game/platform_crowd_plan.gd")
const Bands := preload("res://game/station_platform_bands.gd")

func _frame(place: Dictionary, view: String) -> bool:
	if not view.begins_with("pf"): return super(place, view)
	var g: TrackGraph = world.graph
	for station: Dictionary in world.stations:
		var plan: Dictionary = Plan.plan(g, station)
		var road: String = place.edge if plan.has(place.edge) else ""
		if road == "" and station.platform_tracks.has(place.edge) and not plan.is_empty(): road = plan.keys()[0]
		if road == "": continue
		var items: Array = plan[road].filter(func(i): return not i.get("seated", false))
		if items.is_empty(): continue
		var item: Dictionary = items[clampi(int(str(args.get("who", str(items.size() / 2)))), 0, items.size() - 1)]
		var detail: Dictionary = Bands.face(station, road)
		var forward: Vector3 = g.tangent(road, item.s, 1)
		var out: Vector3 = forward.cross(Vector3.UP) * detail.platform_side
		var person: Vector3 = g.position(road, item.s) + out * (2.02 + detail.platform_width * .5 + item.across) + Vector3.UP * 1.27
		var away: float = view.trim_prefix("pf").to_float()
		# Stand a little towards the platform's middle, looking along it at the group.
		var eye: Vector3 = person - forward * away + out * clampf(-item.across * .6, -1.2, 1.2) + Vector3.UP * 1.55
		lamp_car.visible = false
		cam.aim(eye - wv.coordinate_origin, person + Vector3.UP * 1.1 - wv.coordinate_origin)
		print("LOOK people on %s %s, %d waiting there, group at s=%.0f" % [station.code, road, plan[road].size(), item.s])
		return true
	printerr("LOOK no waiting crowd at ", place.tag)
	return false
