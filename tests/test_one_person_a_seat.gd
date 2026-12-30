extends RefCounted
## One person a seat (docs/people.md): whatever happens - another hour, a train emptied and filled again, people getting on and
## off, a camera anywhere - over all batches every occupied seat has one head and one outfit, an empty one none; whoever is on
## their feet or waits on a platform likewise; and no coach has the riding crowd (game/passenger_crowd.gd) and the faces at its
## windows (game/train_life.gd) at once.
const Crowd := preload("res://game/passenger_crowd.gd")
const View := preload("res://game/platform_crowd_view.gd")
const Life := preload("res://game/train_life.gd")
const Policy := preload("res://game/train_visibility.gd")
const Pax := preload("res://sim/passenger_service.gd")
const Figures := preload("res://game/passenger_figures.gd")

class Cam extends Camera3D:
	var mode := 0
	var _blend := 1.0
class Railway extends RefCounted:
	var coordinate_origin := Vector3.ZERO
class Game extends Node3D:
	var cam: Cam
	var tv
	var train
	var world
	var train_views := {}
	var geographic_drive := false
	var wv := Railway.new()
	var walker = null

## (Whoever is far off is one mesh, head and outfit in one: they have one of each, and nothing beside it.)
static func _add(has: Dictionary, name: String) -> void:
	for kind: String in (["head", "fit"] if name.begins_with("whole_") else [_kind(name)]): has[kind] = has.get(kind, 0) + 1
static func _kind(name: String) -> String: return "cut" if "_cut" in name else name.get_slice("_", 0)

## What the crowd has in its batches, against who is in the seats; "" if it is right.
static func _wrong(crowd, game, eye: Vector3) -> String:
	var names := {}; var seated := {}
	for name: String in crowd._batch_of:
		var b: Dictionary = crowd.batches[crowd._batch_of[name]]
		for l in b.levels.size():
			var level: Dictionary = b.levels[l]; names[level.mm] = name
			if level.mm.visible_instance_count != level.count: return "%s %d shows %d, holds %d" % [name, l, level.mm.visible_instance_count, level.count]
			if level.count > 0 and not crowd._in_use.has(level): return "%s %d is not looked after" % [name, l]
			for i in level.seated: seated[[level.mm, i]] = 0
	var on_seat := {}      # [car's place in the list, where] -> {head: n, fit: n}
	for d: Array in crowd._drawn_seated:
		if not seated.has([d[0], d[1]]): return "%s: place %d was written and is not shown" % [names[d[0]], d[1]]
		seated[[d[0], d[1]]] += 1
		var key := [d[3], ((d[2] as Transform3D).origin * 100.0).round()]
		if not on_seat.has(key): on_seat[key] = {}
		_add(on_seat[key], names[d[0]])
	for at: Array in seated:
		if seated[at] != 1: return "%s: place %d written %d times" % [names[at[0]], at[1], seated[at]]
	var due := 0; var sitting := {}
	for i in crowd._near_cars.size():
		var near: Array = crowd._near_cars[i]; var c: Dictionary = near[0].passengers.cars[near[2]]; var marks: Array = near[1].specs[near[2]].passengers
		for seat in c.seats.size():
			var m: Dictionary = marks[seat]; var mark := Transform3D(Basis.looking_at(Vector3(m.forward[0], 0, m.forward[2]).normalized()), Vector3(m.position[0], m.position[1], m.position[2]))
			var fit: Dictionary = Figures.People.Motion.seat(c.model, seat); var place: Transform3D = fit.place
			if c.seats[seat] >= 0:
				# (Beside a wall as far in as their elbows ask for.)
				var parts: Array = Figures.parts(Figures.rider(c.ids[seat]), c.ids[seat], true)
				if parts.size() > 1: place = Figures.People.sitting(c.ids[seat], parts, c.model, seat).place
			var key := [i, ((mark * place).origin * 100.0).round()]
			var has: Dictionary = on_seat.get(key, {}); on_seat.erase(key)
			if c.seats[seat] < 0:
				if not has.is_empty(): return "somebody (%s) in the empty seat %d" % [has, seat]
				continue
			if has.is_empty():
				var far: float = (near[3] * mark.origin).distance_to(eye)
				if not fit.has("none") and far < 30.0 and not Crowd.in_the_eye(near[3] * mark.origin, eye, Crowd.SEATED_HIGH) and crowd.seated_count < Crowd.MAX_SEATED and not (near[5] and near[1].passenger_on and near[1].passenger_coach == near[2]): return "nobody in the taken seat %d, %.1f m off" % [seat, far]
				continue
			due += 1; sitting[c.ids[seat]] = true
			if has.get("head", 0) != 1 or has.get("fit", 0) != 1 or has.get("cut", 0) > 1 or has.get("thing", 0) > 1: return "seat %d of car %d has %s" % [seat, near[2], has]
	if not on_seat.is_empty(): return "people where no seat is: %s" % on_seat
	var afoot := {}
	for name: String in crowd._batch_of:
		var b: Dictionary = crowd.batches[crowd._batch_of[name]]
		for l in mini(3, b.levels.size()):
			for i in range(b.levels[l].seated, b.levels[l].count):
				var sent: Array = b.levels[l].sent[i - b.levels[l].seated]
				if not afoot.has(sent): afoot[sent] = {}
				_add(afoot[sent], name)
	for one: Array in afoot:
		if afoot[one].get("head", 0) != 1 or afoot[one].get("fit", 0) != 1: return "somebody on their feet has %s" % afoot[one]
	for person: Dictionary in crowd._afoot:
		if sitting.has(person.id) and person.get("car") != null: return "%d sits and walks" % person.id
	return ""

func test_everybody_on_a_train_is_there_once_whatever_happens() -> Variant:
	if not Figures.People.any(): return true
	# The train of the service tests, at a real platform: people walk to it and away.
	var w: RailWorld = preload("res://sim/layouts/kerala_coast.gd").build_traffic(); const ROAD := "ERS_P3"
	for id: String in w.trains.keys(): w.trains.erase(id)
	var t: Train = load("res://tests/test_passenger_service.gd").new().fixture().trains.PAX; var s: float = w.graph.edges[ROAD].length * .5 + 96.0
	t.timetable.departure = w.clock_seconds()
	for stop: Dictionary in t.timetable.stops: stop.block = ROAD; stop.s = s
	w.place_train(t, ROAD, s, 1); Pax.update(w, t, .05)
	var place: Dictionary = Pax.platform_at(w, ROAD)
	var game := Game.new(); (Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.cam = Cam.new(); game.add_child(game.cam); game.cam.make_current()
	var view = preload("res://game/ported_train_view.gd").new(); view.build(t, w.graph, game, null)
	view.motion = preload("res://game/train_motion.gd").new(t, w.graph)
	game.world = w; game.train = t; game.tv = view; game.train_views = {PAX = view}
	var crowd = Crowd.new(); game.add_child(crowd); crowd.setup(game)
	var life = Life.Manager.new(); game.add_child(life); life.add(view); life._game_checked = true; life._game = game
	var rng := RandomNumberGenerator.new(); rng.seed = 30
	var wrong := ""; var tried := {}; var most := 0; var afoot := 0; var hidden := 0; var shown := 0
	for step in 240:
		var what: String = ["hour", "empty", "fill", "on and off", "on and off", "camera", "camera", "camera", "view", "roll"][rng.randi() % 10]
		tried[what] = true
		match what:
			"hour": w.clock_start += rng.randf_range(1.0, 12.0) * 3600.0
			"empty":
				for c: Dictionary in t.passengers.cars: c.seats.fill(-1)
				t.passengers.revision += 1
			"fill": t.passengers = {}; Pax.update(w, t, .05)
			"on and off":
				if t.passengers.phase == "riding" or t.passengers.events.is_empty(): Pax._begin(t, 1, 3, place)
				Pax.update(w, t, rng.randf_range(2.0, 45.0))
			"camera", "view":
				if what == "view": game.cam.mode = [Policy.CAB, Policy.PASSENGER, 0][rng.randi() % 3]
				var car: int = rng.randi() % view.cars.size(); view.passenger_on = game.cam.mode == Policy.PASSENGER
				if view.passenger_on:
					while view.specs[car].passengers.is_empty(): car = rng.randi() % view.cars.size()
					view.passenger_coach = car; view.passenger_seat = true; view.passenger_seat_index = rng.randi() % view.specs[car].passengers.size()
				game.cam.global_position = view.cars[car].global_transform * Vector3(rng.randf_range(-.8, .8) if game.cam.mode != 0 else rng.randf_range(2.5, 12.0), 2.4, rng.randf_range(-9, 9))
			"roll":
				for car: Node3D in view.cars: car.global_position += Vector3(rng.randf_range(.1, 3.0), 0, 0)
		if step % 3 == 0: crowd._chosen_at = -100000 # (a quarter of a second has gone)
		for frame in 2:
			crowd.update()
			wrong = _wrong(crowd, game, game.cam.global_position)
			if wrong != "": break
		most = maxi(most, crowd.seated_count); afoot = maxi(afoot, crowd.moving_count)
		for i in 40: life._process(.05)
		for rig in life.views[0].rigs:
			if rig == null or rig.window_node == null: continue
			var c: int = life.views[0].rigs.find(rig); var drawn: bool = crowd._near_cars.any(func(n): return n[2] == c)
			var off: float = (view.cars[c] as Node3D).global_position.distance_to(game.cam.global_position)
			if rig.window_node.visible: shown += 1
			if not drawn: continue
			hidden += 1
			# (The faces go a metre and a half later than the crowd comes, at 32 m: nobody is missing between.)
			if rig.window_node.visible and wrong == "" and not (off > Policy.EXTERIOR_INTERIOR_RANGE - 1.6 and off < Policy.EXTERIOR_INTERIOR_RANGE + .1): wrong = "car %d, %.1f m off, has its people and the faces at its windows" % [c, off]
		if wrong != "": wrong = "step %d, %s: %s" % [step, what, wrong]; break
	game.queue_free()
	if wrong != "": return wrong
	if tried.size() < 7 or most < 60 or afoot < 5 or hidden < 50 or shown < 20: return "too little was tried: %s, %d seated, %d on foot, windows %d hidden, %d shown" % [tried.keys(), most, afoot, hidden, shown]
	return true

func test_everybody_on_a_platform_is_there_once_whatever_happens() -> Variant:
	if not Figures.People.any(): return true
	var holder := Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(holder)
	var camera := Camera3D.new(); holder.add_child(camera); camera.make_current()
	var rng := RandomNumberGenerator.new(); rng.seed = 31; var wrong := ""; var gone := 0
	for still in [false, true]:
		var v = View.new(); v.still = still
		for i in 300: v.add(Transform3D(Basis(Vector3.UP, i), Vector3((i % 60) * 1.5, 0, i / 60 * 1.2)), i * 13 + 5, i % 5 == 0)
		if still:
			v.day.resize(v.people.size())
			for i in v.people.size(): v.day[i] = i % 2
		holder.add_child(v); v.set_process(false)
		for step in 150:
			if still and rng.randf() < .15: v._life.small_hours = not v._life.small_hours
			camera.global_position = Vector3(rng.randf_range(-60, 500), 1.6, rng.randf_range(-30, 30)) if step % 5 == 0 else camera.global_position + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
			v._process(.02)
			var has := {}
			for key: int in v._batches:
				var b = v._batches[key]; var name: String = v._numbers.find_key(key / 4)
				if b.mm.visible_instance_count != b.count: wrong = "%s shows %d, holds %d" % [name, b.mm.visible_instance_count, b.count]
				if key % 4 == 3: continue
				for i in b.count:
					var who: int = b.who[i] / 4
					if not has.has(who): has[who] = {}
					_add(has[who], name)
					var at: Vector3 = (v.people[who][2] * b.pose).origin
					if Vector3(b.buf[i * 16 + 3], b.buf[i * 16 + 7], b.buf[i * 16 + 11]).distance_to(at) > .01: wrong = "person %d is not in their place" % who
			for i in v.people.size():
				var here: Dictionary = has.get(i, {}); var there: bool = v._levels[i] != 3; gone += int(not there)
				if here.get("head", 0) != int(there) or here.get("fit", 0) != int(there): wrong = "person %d at level %d has %s" % [i, v._levels[i], here]
			if wrong != "": wrong = "%s crowd, step %d: %s" % ["seated" if still else "waiting", step, wrong]; break
		if wrong != "": break
	holder.queue_free(); load("res://game/platform_life.gd").small_hours = false
	if wrong != "": return wrong
	return true if gone > 100 else "nobody ever went"
