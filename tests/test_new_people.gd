extends RefCounted
## The new people (game/passenger_people.gd): who is drawn with which head and outfit. Works without the pieces' files.
const People := preload("res://game/passenger_people.gd")
const Figures := preload("res://game/passenger_figures.gd")
const HEADS := ["head_a", "head_b", "head_c", "head_d"]

## A role of its own with three outfits, one of them with a seated cut.
func _with(sits: Dictionary, check: Callable):
	var was_on: bool = People.on; People.on = true
	People._casts["_test"] = [["fit_x", "fit_y", "fit_z"], {fit_x = HEADS, fit_y = HEADS, fit_z = HEADS}, sits]
	var result = check.call()
	People._casts.erase("_test"); People.on = was_on
	return result

func test_a_person_is_the_same_every_time():
	return _with({fit_x = true}, func():
		for id in 200:
			if People.cast("_test", id, false) != People.cast("_test", id, false): return "person %d changed" % id
			var sat: Array = People.cast("_test", id, true)
			if sat != People.cast("_test", id, true): return "seated person %d changed" % id
			if sat[0] != People.cast("_test", id, false)[0] + "_sit": return "person %d has another face when seated" % id
		return true)

func test_nobody_sits_in_an_outfit_cut_for_standing():
	var some = _with({fit_y = true}, func():
		for id in 300:
			var pieces: Array = People.cast("_test", id, true)
			if pieces.size() != 2 or pieces[1] != "fit_y_sit": return "person %d sits in %s" % [id, pieces]
		return true)
	if some is String: return some
	# With no seated cut at all the old figure is drawn.
	return _with({}, func(): return true if People.cast("_test", 5, true).is_empty() else "a standing cut on a seat")

func test_people_side_by_side_differ():
	return _with({}, func():
		var alike := 0; var seen := {}
		for id in 600:
			var pieces: Array = People.cast("_test", id, false); seen[pieces] = true
			if pieces == People.cast("_test", id + 1, false): alike += 1
		if seen.size() != 12: return "only %d of 12 people drawn" % seen.size()
		return true if alike == 0 else "%d of 600 are the double of the next" % alike)

func test_the_old_people_can_be_had_back():
	var was_on: bool = People.on; People.on = false
	var pieces: Array = Figures.parts("woman_sari", 77, false)
	People.on = was_on
	return true if pieces == [Figures.kind("woman_sari", false)] else "drawn with %s" % [pieces]

func test_every_role_of_the_crowds_has_a_rule():
	for person: String in Figures.PEOPLE:
		if not People.ROLES.has(person): return "nobody new may be a " + person
	return true

## The journey may need the people before their thread has read them all: then it waits, and that must come to an end. (A load() of a
## shader on the thread waited for the main thread, which was waiting for the thread: loading never ended.)
func test_waiting_for_the_people_while_they_are_read_comes_to_an_end() -> Variant:
	const Reader := preload("res://game/passenger_people.gd"); const Own := preload("res://game/own_thread.gd")
	if not Reader.on: return true
	Reader.finish(); Reader._pieces.clear(); Reader.Things._meshes.clear()
	Reader.begin()
	var from := Time.get_ticks_msec()
	while not Own.is_task_completed(Reader._reading):
		if Time.get_ticks_msec() - from > 20000: return "the thread waits for the main thread, which waits for it"
		RenderingServer.force_sync(); OS.delay_usec(200)
	Reader.finish()
	return true if Reader._pieces.size() >= Reader.all_pieces().size() else "only %d of %d were read" % [Reader._pieces.size(), Reader.all_pieces().size()]

## One clock for all of them: one in each material had the renderer renew every one in every frame (1.9 ms in the cab, 29 December 2026).
func test_the_clock_is_one_value_for_everybody():
	const People := preload("res://game/passenger_people.gd")
	if not People.any(): return true
	if not ProjectSettings.has_setting("shader_globals/passenger_clock"): return "the shaders' passenger_clock is not in project.godot"
	for name: String in People.all_pieces():
		var one: Dictionary = People.piece(name)
		for use in ["material", "fading", "shadow"]:
			if not one.has(use): continue
			for u: Dictionary in (one[use] as ShaderMaterial).shader.get_shader_uniform_list():
				if u.name == "simulation_time": return "%s has a clock of its own (%s)" % [name, use]
	for u: Dictionary in preload("res://game/passenger_figures.gd").SHADER.get_shader_uniform_list():
		if u.name == "simulation_time": return "the old figures have clocks of their own"
	return true

## Far off a head stands for others of its kind, never for another sex or hair, and all of them are read before the journey.
func test_a_far_head_stands_for_its_own_kind():
	const People := preload("res://game/passenger_people.gd")
	if not People.any(): return true
	var ready := People.all_pieces(); var used := {}
	for name: String in ready:
		var other := People.far(name)
		if not other in ready: return "%s is not read before the journey" % other
		if not name.begins_with("head_") or "_cut" in name:
			if other != name: return "%s became %s" % [name, other]
			continue
		if other.ends_with("_sit") != name.ends_with("_sit"): return "%s became %s" % [name, other]
		for own in ["sex", "hair"]:
			if People.info(name).get(own) != People.info(other).get(own): return "%s stands for %s" % [other, name]
		used[other] = true
	return true if used.size() <= 26 else "%d heads far off: too many batches" % used.size()
