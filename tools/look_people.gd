extends "res://tools/look.gd"
## tools/look.gd with views that stand on a platform among the waiting crowd
## (game/platform_crowd_view.gd), for judging the people where they are seen:
##   <godot> --path . --resolution 1600x900 --script res://tools/look_people.gd -- --at=ERS --views=pf2,pf10,pf40 [--time=22:00] [--gpu] [--who=3|open] [--rain=1]
## --rain=1     it rains: whoever stands in the open has an umbrella up or a towel over the head
##              (game/weather_umbrellas.gd; no rain is drawn, this is for the people)
## pf<metres>   eye height on the platform of the place's road, that far along it from one
##              of the waiting groups (--who=<n> picks the group; default the middle one)
## Every other view and option is look.gd's.
const Plan := preload("res://game/platform_crowd_plan.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Umbrellas := preload("res://game/weather_umbrellas.gd")
var umbrellas: Node3D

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
		var detail: Dictionary = Bands.face(station, road)
		var item: Dictionary = items[clampi(int(str(args.get("who", str(items.size() / 2)))), 0, items.size() - 1)]
		if str(args.get("who", "")).begins_with("bags"):
			# A group with luggage (agent bags): --who=bags, bags2, ... the n-th such group.
			var with_bags: Array = items.filter(func(i): return not i.bags.is_empty())
			if not with_bags.is_empty(): item = with_bags[clampi(int(str(args.who).trim_prefix("bags").to_int()), 0, with_bags.size() - 1)]
		if str(args.get("who", "")) == "open":
			# Somebody with no roof over them (most people wait under the sheds): the one with most company.
			var open_air: Array = items.filter(func(i): return not Umbrellas.covered(g, station, road, i.s, 2.02 + detail.platform_width * .5 + i.across))
			if open_air.is_empty(): printerr("LOOK nobody waits in the open on ", road)
			else:
				var best := 0; var most := -1
				for k in open_air.size():
					var company := 0
					for other in open_air:
						if absf(other.s - open_air[k].s) < 12.0: company += 1
					if company > most: most = company; best = k
				item = open_air[best]
		var forward: Vector3 = g.tangent(road, item.s, 1)
		var out: Vector3 = forward.cross(Vector3.UP) * detail.platform_side
		var person: Vector3 = g.position(road, item.s) + out * (2.02 + detail.platform_width * .5 + item.across) + Vector3.UP * 1.27
		var away: float = view.trim_prefix("pf").to_float()
		# Stand a little towards the platform's middle, looking along it at the group.
		var eye: Vector3 = person - forward * away + out * clampf(-item.across * .6, -1.2, 1.2) + Vector3.UP * 1.55
		lamp_car.visible = false
		cam.aim(eye - wv.coordinate_origin, person + Vector3.UP * 1.1 - wv.coordinate_origin)
		if args.has("rain"):
			preload("res://game/platform_crowd_view.gd").force_rain = 1.0   # (who can has gone in under a roof)
			if umbrellas == null:
				umbrellas = Umbrellas.new()
				umbrellas.wv = wv
				root.add_child(umbrellas)
				Umbrellas.hurry = true
				# Every frame from here on, as the game does: the scene's origin moves while the place settles.
				process_frame.connect(func(): umbrellas.update(.2, 1.0))
			for i in 60:
				umbrellas.update(.2, 1.0)
				if i % 10 == 0: OS.delay_msec(30)   # (the crowd's plan is worked out on a worker)
			var open_air := 0
			for entry: Array in umbrellas._people:
				if not entry[0].covered: open_air += 1
			print("LOOK rain: %d people near, %d in the open, %d umbrellas, %d towels" % [umbrellas._people.size(), open_air, umbrellas.umbrella_mm.visible_instance_count, umbrellas.towel_mm.visible_instance_count])
		print("LOOK people on %s %s, %d waiting there, group at s=%.0f" % [station.code, road, plan[road].size(), item.s])
		return true
	printerr("LOOK no waiting crowd at ", place.tag)
	return false
