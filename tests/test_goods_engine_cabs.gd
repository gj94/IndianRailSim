extends RefCounted
## The working cabs of the WAG-9 and the WAG-12B on the trains of the timetable: before coaches and alone, at
## both ends of an engine that runs alone. (Their desks themselves: test_cab_wag9.gd, test_cab_wag12b.gd.)
const Shared := preload("res://tests/test_cab_works.gd")
const Works := preload("res://game/cab/works.gd")
const Classes := preload("res://game/cab/classes.gd")
const PortedFleet := preload("res://sim/layouts/ported_fleet.gd")
const View := preload("res://game/ported_train_view.gd")

const FIRST := {icf_wag9 = "wag9", lhb_wag9 = "wag9", wag9 = "wag9", wag12 = "wag12b_a"}
const LAST := {wag9 = "wag9", wag12 = "wag12b_b"}

func _needles(desk) -> Array: return desk.parts.map(func(p): return p.turned)

## "" when the working desk of `key` stands in the cab in use and moves with the train.
func _wrong(works, train: Train, key: String) -> String:
	train.speed = 0.0; train.controller = 0.0
	works._process(100.0)
	if works.desk == null: return "no working desk"
	if works.where().get("key", "") != key: return "the desk of %s, not %s" % [works.where().get("key", "none"), key]
	if works.desk.parts.is_empty(): return "nothing on the desk moves"
	var rest := _needles(works.desk)
	train.speed = 15.0; train.controller = .5
	works._process(100.0)
	return "" if _needles(works.desk) != rest else "no needle or handle moves"

func test_every_goods_engine_of_the_timetable_has_its_working_cab():
	for kind: String in FIRST:
		var top := Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(top)
		var world: RailWorld = PortedFleet.build(kind)
		var train: Train = world.trains.values()[0]
		train.automatic = false
		var view = View.new()
		view.build(train, world.graph, top, null)
		view.set_cab_view(true)
		var game := Shared.Game.new(); game.tv = view; game.train = train; game.world = world
		var works := Works.new(); works.game = game
		top.add_child(works); works.set_process(false)
		var wrong := "" if Classes.used([train]).has(FIRST[kind]) else "its desk is not made ready ahead"
		if wrong.is_empty(): wrong = _wrong(works, train, FIRST[kind])
		if wrong.is_empty() and LAST.has(kind):
			train.speed = 0.0; train.cab_end = 2
			view.set_cab_view(true)
			wrong = _wrong(works, train, LAST[kind])
			if not wrong.is_empty(): wrong = "other end: " + wrong
		top.free()
		if not wrong.is_empty(): return kind + ": " + wrong
	return true
