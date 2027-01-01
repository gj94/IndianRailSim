extends RefCounted
## The working cab of the WDM-3A and WDM-3D (game/cab/wdm3.gd, wdm3d.gd): needles and handles where they belong,
## the seat inside the cab with the line in its window, and the wiper that hangs from above.
const Works := preload("res://game/cab/works.gd")
const Desk := preload("res://game/cab/desk.gd")
const Classes := preload("res://game/cab/classes.gd")
const CabGlass := preload("res://game/cab_glass.gd")
const CabWipers := preload("res://game/cab_wipers.gd")
const Shared := preload("res://tests/test_cab_works.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")
const LONG := 100.0
const KEYS := ["ir_wdm3a", "ir_wdm3d"]

var _top: Node3D

func _game(key: String) -> Array:
	_top = Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(_top)
	var world: RailWorld = PortedFleet.build("icf_" + key.trim_prefix("ir_"))
	var train: Train = world.trains.values()[0]
	train.automatic = false
	var view = View.new()
	view.build(train, world.graph, _top, null)
	view.set_cab_view(true)
	var game := Shared.Game.new()
	game.tv = view; game.train = train; game.world = world
	var works := Works.new()
	works.game = game
	_top.add_child(works)
	works.set_process(false)
	return [game, works]

func _end() -> void:
	if _top != null: _top.free()
	_top = null

func _part(desk: Desk, part: String) -> Node3D: return desk.model.find_child(part, true, false)
func _angle(desk: Desk, part: String) -> float:
	for p in desk.parts:
		if p.node == _part(desk, part): return p.turned
	return NAN
func _near(a: float, b: float, by: float = .06) -> bool: return absf(a - b) < by
## Where a point of a part is in the vehicle, metres.
func _at(works: Works, part: String, point: Vector3) -> Vector3:
	return works.desk.global_transform.affine_inverse() * _part(works.desk, part).global_transform * point

func test_the_descriptions_fit_the_models():
	for key: String in KEYS:
		var desk := Desk.new()
		desk.setup(key, Classes.desk(key))
		var found := desk.problems()
		desk.free()
		if not found.is_empty(): return "%s: %s" % [key, found]
	return true

## [km/h, handle, emergency] -> speedometer, throttle, A9, degrees.
func test_zero_middle_and_full():
	for key: String in KEYS:
		var made := _game(key)
		var train: Train = made[0].train; var works: Works = made[1]
		for row: Array in [[0.0, 0.0, false, 120.0, 0.0, 0.0], [80.0, .5, false, 0.0, 16.0, 0.0], [160.0, 1.0, false, -120.0, 32.0, 0.0], [20.0, .01, false, 90.0, 4.0, 0.0],
				[60.0, -1.0, false, 30.0, 0.0, -40.0], [15.0, 1.0, true, 97.5, 0.0, -52.0]]:
			train.speed = row[0] / 3.6; train.controller = row[1]; train.emergency = row[2]
			for i in 12: works._process(LONG)      # (one notch at a time)
			var got := [_angle(works.desk, "Needle_speed"), _angle(works.desk, "Handle_throttle"), _angle(works.desk, "Handle_a9")]
			for i in 3:
				if not _near(got[i], row[3 + i]): _end(); return "%s at %s: %s" % [key, row, got]
		_end()
	return true

## Not only the angles: which way things go, as the driver sees them.
func test_which_way_things_go():
	var wrong := PackedStringArray()
	for key: String in KEYS:
		var made := _game(key)
		var game: Shared.Game = made[0]; var train: Train = game.train; var works: Works = made[1]
		works._process(LONG)
		var tip := Vector3(0, .05, 0); var lever := Vector3(.07, .04, 0)
		var grip := Vector3(0, 0, .39); var top := Vector3(0, -.07, .15)      # the ends of the two levers: they stand up along their own z
		var throttle := _at(works, "Handle_throttle", grip); var a9 := _at(works, "Handle_a9", top)
		var hub := _at(works, "Needle_speed", Vector3.ZERO); var zero := _at(works, "Needle_speed", tip)
		for part: String in ["Needle_speed", "Needle_load"]:      # built upright: the description turns them from there
			var box: AABB = (_part(works.desk, part) as MeshInstance3D).mesh.get_aabb()
			if box.size.x > .02 or box.end.y < .05: wrong.append("%s: %s is not built upright" % [key, part])
		if not (zero.x < hub.x - .02 and zero.y < hub.y - .02): wrong.append(key + ": speed 0 stands at the lower left")
		if _at(works, "Needle_load", tip).x > _at(works, "Needle_load", Vector3.ZERO).x: wrong.append(key + ": no load stands left")
		train.speed = 5.0; train.controller = 1.0
		for i in 12: works._process(LONG)
		if not _at(works, "Handle_throttle", grip).z > throttle.z + .10: wrong.append(key + ": power is drawn towards the driver")
		if not _at(works, "Needle_load", tip).x > _at(works, "Needle_load", Vector3.ZERO).x: wrong.append(key + ": full pull stands right")
		if not _at(works, "Handle_reverser", lever).z < _at(works, "Handle_reverser", Vector3.ZERO).z - .02: wrong.append(key + ": reverser forward is away")
		train.controller = -1.0
		works._process(LONG)
		if not _at(works, "Handle_a9", top).z < a9.z - .06: wrong.append(key + ": A9 applied is away")
		game.tv.headlight_mode = 1; works._process(LONG); var dim := _angle(works.desk, "Switch_headlamp")
		game.tv.headlight_mode = 2; works._process(LONG); var full := _angle(works.desk, "Switch_headlamp")
		if not (_near(dim, -90.0) and _near(full, -180.0)): wrong.append("%s: head lamp switch %s %s" % [key, dim, full])
		_end()
	return true if wrong.is_empty() else ", ".join(wrong)

func test_the_window_of_the_speedometer_shows_the_speed():
	for key: String in KEYS:
		var made := _game(key)
		var works: Works = made[1]
		made[0].train.speed = 20.0
		works._process(LONG)
		var now: Array = works.desk.screens[0]._now
		_end()
		if now != [72]: return "%s: %s" % [key, now]
	return true

## Nothing of cab, desk or seat stands outside the vehicle's own sides, ends and roof.
func test_the_room_stays_inside_the_shell():
	for key: String in KEYS:
		var low := Vector3(-1.45, 1.90, -6.13) if key == "ir_wdm3a" else Vector3(-1.475, 1.90, -6.38)
		var high := Vector3(1.45, 4.07, -3.83) if key == "ir_wdm3a" else Vector3(1.475, 4.23, -4.18)
		var model: Node3D = (load(Classes.desk(key).model) as PackedScene).instantiate()
		var wrong := ""
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var box := CabGlass.to_root(model, mesh) * mesh.mesh.get_aabb()
			if not AABB(low, high - low).encloses(box): wrong = "%s %s: %s" % [key, mesh.name, box]
		model.free()
		if wrong != "": return wrong
	return true

## Both ends of the train, both windows: the seat is behind glass, one wiper hangs over it, rests at the outer
## edge, stays on the glass and wipes nearly all its width.
func test_the_seat_has_a_window_and_the_wiper_hangs_over_it():
	for key: String in KEYS:
		var made := _game(key)
		var view = made[0].tv
		var eye := Classes.eye(key, view.specs[0].eyes, false)
		for side: float in [1.0, -1.0]:
			var at := Vector3(eye.x * side, eye.y, eye.z)
			var glass := CabGlass.analyse(view.models[0], key, at, -1.0)
			if glass.is_empty(): _end(); return "%s: no window before x %.2f" % [key, at.x]
			if glass.panes.size() != 1 or glass.size.x < .30 or glass.size.y < .65: _end(); return "%s: window %s, %d panes" % [key, glass.size, glass.panes.size()]
			var wipers := CabWipers.find(glass)
			if wipers.size() != 1 or wipers[0].parts.is_empty(): _end(); return "%s: %d wipers, or the model's own not found" % [key, wipers.size()]
			var w: Dictionary = wipers[0]
			var rest := 0.0; var end := 0.0
			for k in 11:
				var turned := CabWipers.angle(w, k / 10.0)
				for f: float in [0.0, .5, 1.0]:
					var p: Vector2 = w.pivot + Vector2.from_angle(turned) * lerpf(w.r0, w.r1, f)
					if CabGlass.glass_at(glass, p.x, p.y).y < .5: _end(); return "%s: the blade leaves the glass at %d%%" % [key, k * 10]
					if f == .5 and k == 0: rest = (glass.frame * Vector3(p.x, p.y, 0)).x
					if f == .5 and k == 10: end = (glass.frame * Vector3(p.x, p.y, 0)).x
			if absf(rest) < absf(end) + .22: _end(); return "%s: rests at x %.2f, wipes to %.2f" % [key, rest, end]
			# It is put on and taken off again, and its arm holds the blade wherever it goes.
			var holder := Node3D.new(); view.models[0].add_child(holder)
			var arm: Node3D = CabWipers.attach(view.models[0], glass, wipers, holder)[0]
			for sweep: float in [0.0, .5, 1.0]:
				var turned := CabWipers.angle(w, sweep)
				CabWipers.conform(arm, w, glass, turned)
				var rod: Node3D = arm.get_meta("hung_arms")[0]
				var foot := rod.transform * Vector3(1, 0, 0)
				if (Vector2(foot.x, foot.y) - Vector2.from_angle(turned) * (w.r0 + w.r1) * .5).length() > .002: _end(); return key + ": the arm lets go of the blade"
			CabWipers.release(holder)
			holder.free()
		_end()
	return true
