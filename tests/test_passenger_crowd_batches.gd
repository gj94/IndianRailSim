extends RefCounted
## The batches people on their feet are drawn in (game/passenger_crowd.gd): written only where somebody moved, and those
## inside a car cast in a batch of their own, the only one its lamps look at.
const Crowd := preload("res://game/passenger_crowd.gd")

func _drawn(crowd, people: Array) -> void:
	for b in crowd.batches:
		for level in b.levels: level.count = level.seated
	for person in people: crowd._draw(person)

func _casters(crowd, index: int) -> int:
	var n := 0
	for b in crowd.batches:
		if b.levels.size() > index: n += b.levels[index].count
	return n

func test_inside_and_outside_cast_apart_and_nobody_is_left_behind() -> Variant:
	var crowd = Crowd.new(); crowd.setup(null)
	var car := Node3D.new(); (Engine.get_main_loop() as SceneTree).root.add_child(car); car.global_position = Vector3(100, 0, 0)
	var at := func(x: float) -> Dictionary: return {pose = Transform3D(Basis(), Vector3(100 + x, 1, 0)), id = 7, walk = 0.0, step = 0.0, cycles = 0.0, attends = false, seated = false, car = car, distance = 9.0}
	var out: Variant = true
	# (One of the new people is a head and an outfit, each in a batch of its own.)
	var parts: Array = Crowd.Figures.parts(Crowd.PEOPLE[Crowd.STYLE[posmod(7, Crowd.STYLE.size())]], 7, false)
	# (Loose hair, "last", casts nothing: the hair under it does.)
	parts = parts.filter(func(key: Variant) -> bool: return crowd.batches[crowd._batch_of[key]].last > 4)
	_drawn(crowd, [at.call(0.0), at.call(3.0)])
	if _casters(crowd, 4) != parts.size() or _casters(crowd, 3) != parts.size(): out = "one is inside and one outside: %d and %d cast" % [_casters(crowd, 4), _casters(crowd, 3)]
	for b in crowd.batches:
		if b.levels.size() < 5: continue
		if b.levels[3].node.layers & 2: out = "the coach lamps still look at the people outside"
		if not b.levels[4].node.layers & 2: out = "the coach lamps do not see the people inside"
	# One walks on, the other stands: both are where they should be, and the one who stands was not written.
	var style: Dictionary = crowd.batches[crowd._batch_of[parts[-1]]]
	var inside: Dictionary = style.levels[4]; var outside: Dictionary = style.levels[3]
	# (Without a window the renderer keeps no places: what the crowd noted as sent tells.)
	var before: Array = inside.sent[0]
	_drawn(crowd, [at.call(0.0), at.call(3.5)])
	if out is bool and not is_same(inside.sent[0], before): out = "somebody who stood still was written again"
	if out is bool and absf((outside.sent[0][0] * (style.asset_pose as Transform3D).affine_inverse()).origin.x - 103.5) > .001: out = "somebody who walked was left behind"
	car.free(); crowd.free()
	return out
