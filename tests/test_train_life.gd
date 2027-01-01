extends RefCounted
## The people seen on trains from outside (game/train_life.gd, docs/train-life.md): who may
## stand where on which stock, that it is the same on every run, and that it thins out at
## night and in rain.
const Life := preload("res://game/train_life.gd")
const Props := preload("res://game/train_life_props.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

func _catalog() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))

func test_every_model_of_every_family_has_a_class():
	var known := ["open", "ac", "sealed", "unit", "pantry", "van", "loco"]
	for choice: String in Stock.CHOICES:
		for profile in Stock.profiles(choice):
			for car in Stock.formation(choice, profile):
				if Life.coach_class(car.model) not in known: return "no class for " + str(car.model)
	for pair in [["icf_sl", "open"], ["lhb_gs", "open"], ["icf_2s", "open"], ["ab2_gs", "open"], ["ir_antyodaya_gs", "open"],
			["icf_3a", "ac"], ["lhb_1a", "ac"], ["icf_cc", "ac"], ["ir_humsafar_3a", "ac"], ["vb_mc", "sealed"], ["vb_dtc", "sealed"],
			["ir_tejas_cc", "sealed"], ["ir_vistadome", "sealed"], ["ir_ddeck", "sealed"], ["ir_memu_dmc", "unit"], ["ir_pantry", "pantry"],
			["ir_eog", "van"], ["ab2_slrd", "van"], ["wap7", "loco"], ["ir_wdp4d", "loco"], ["wag12b_a", "loco"]]:
		if Life.coach_class(pair[0]) != pair[1]: return "%s is %s, expected %s" % [pair[0], Life.coach_class(pair[0]), pair[1]]
	return true

func test_nobody_at_the_doors_of_sealed_stock_locomotives_and_vans():
	var catalog := _catalog()
	for model: String in catalog:
		if Life.coach_class(model) not in ["sealed", "loco", "van", "pantry"]: continue
		for index in 24:
			for side in [0, -1, 1]:
				for arriving in [false, true]:
					var plan: Dictionary = Life.plan_car("V007", index, model, catalog[model].passengers, -1.0, 0, side, arriving)
					if not plan.standers.is_empty() or not plan.steps.is_empty() or not plan.doors.is_empty() or plan.side != 0:
						return "%s has people or an open door at car %d" % [model, index]
	return true

func test_the_same_people_on_every_run_and_others_on_another_train():
	var catalog := _catalog()
	var seats: Array = catalog["icf_sl"].passengers
	var differs := false
	for index in 12:
		var a: Dictionary = Life.plan_car("K1", index, "icf_sl", seats)
		var b: Dictionary = Life.plan_car("K1", index, "icf_sl", seats)
		if str(a) != str(b): return "the plan of K1 car %d changes between calls" % index
		if str(a) != str(Life.plan_car("L045", index, "icf_sl", seats)): differs = true
	if not differs: return "two trains have the same people at every door"
	if str(Life.window_seats("K1", 3, seats)) != str(Life.window_seats("K1", 3, seats)): return "window seats change between calls"
	return true

func test_open_coaches_have_people_at_their_doors_and_ac_coaches_few():
	var catalog := _catalog()
	var open_doors := 0
	var ac_doors := 0
	var steps := 0
	for index in 200:
		open_doors += Life.plan_car("T%d" % (index / 20), index, "icf_sl", catalog["icf_sl"].passengers).doors.size()
		ac_doors += Life.plan_car("T%d" % (index / 20), index, "icf_3a", catalog["icf_3a"].passengers).doors.size()
		steps += Life.plan_car("T%d" % (index / 20), index, "lhb_gs", catalog["lhb_gs"].passengers).steps.size()
	# Two doors a side: about .78 and .10 of them.
	if open_doors < 260 or open_doors > 360: return "sleeper doors open on 200 coaches: %d, expected about 310" % open_doors
	if ac_doors < 15 or ac_doors > 75: return "AC doors open on 200 coaches: %d, expected about 40" % ac_doors
	if steps < 60 or steps > 190: return "people on the steps of 200 general coaches: %d" % steps
	return true

func test_door_people_stand_inside_their_own_open_door():
	var catalog := _catalog()
	for model: String in ["icf_sl", "icf_gs", "lhb_sl", "lhb_gs", "ab2_gs", "ir_antyodaya_gs", "ir_memu_dmc", "ir_demu_dpc", "icf_3a"]:
		var doors: Array = Life.doors_of(model)
		if doors.is_empty(): return "no doors for " + model
		var seats: Array = catalog[model].passengers
		for index in 30:
			for arriving in [false, true]:
				var plan: Dictionary = Life.plan_car("L081", index, model, seats, -1.0, 0, 0, arriving)
				for who: Dictionary in plan.standers + plan.steps:
					var at: Vector3 = who.pose.origin
					if signf(at.x) != plan.side: return "%s car %d: somebody on the side whose doors are shut" % [model, index]
					var skin := 0.0
					var near := INF
					for d: Dictionary in doors:
						if signf(d.x) != plan.side: continue
						if absf(d.z - at.z) < near:
							near = absf(d.z - at.z); skin = absf(d.x)
					if near > .75: return "%s car %d: somebody %.2f m along from the nearest door" % [model, index, near]
					if absf(at.x) > skin: return "%s car %d: somebody outside the body side" % [model, index]
					if not plan.doors.any(func(z): return absf(z - at.z) < .75): return "%s car %d: somebody at a door that is not open" % [model, index]
				if arriving and not plan.steps.is_empty(): return "%s: somebody on the steps at a platform" % model
	return true

func test_a_platform_side_is_the_side_asked_for_and_fuller():
	var catalog := _catalog()
	var running := 0
	var arriving := 0
	for index in 100:
		for side in [-1, 1]:
			var plan: Dictionary = Life.plan_car("S033", index, "icf_3a", catalog["icf_3a"].passengers, -1.0, 0, side, true)
			if plan.side != 0 and plan.side != side: return "asked for side %d, got %d" % [side, plan.side]
			arriving += plan.standers.size()
			running += Life.plan_car("S033", index, "icf_3a", catalog["icf_3a"].passengers, -1.0, 0, side, false).standers.size()
	if arriving < running * 2: return "AC coaches drawing into a platform: %d at the doors, %d on the run" % [arriving, running]
	return true

func test_fewer_people_at_night_and_in_rain():
	if Life.share("door", 0.0, 0.0) != 1.0 or Life.share("window", 0.0, 0.0) != 1.0: return "not everybody shows on a dry day"
	for place in ["door", "window"]:
		var last := 2.0
		for step in 11:
			var now: float = Life.share(place, step * .1, 0.0)
			if now > last: return "%s: more people as the night falls" % place
			last = now
		last = 2.0
		for step in 11:
			var now: float = Life.share(place, 0.0, step * .1)
			if now > last: return "%s: more people as the rain grows" % place
			last = now
		if Life.share(place, 1.0, 0.0) > .7: return "%s: as many at night as by day" % place
		if Life.share(place, 0.0, .8) > .7: return "%s: as many in heavy rain as in the dry" % place
		if Life.share(place, 1.0, 1.0) <= 0.0: return "%s: nobody at all on a wet night" % place
	if Life.share("door", 0.0, .8) >= Life.share("window", 0.0, .8): return "rain should empty the doors more than the windows"
	# The small hours: a train asleep.
	if Life.late_hours(13 * 3600.0) != 0.0 or Life.late_hours(20 * 3600.0) != 0.0 or Life.late_hours(7 * 3600.0) != 0.0: return "the day counted as the small hours"
	if Life.late_hours(2 * 3600.0) != 1.0 or Life.late_hours(86400.0 + 3 * 3600.0) != 1.0 or Life.late_hours(23.75 * 3600.0) != 1.0: return "02:00 not counted as the small hours"
	if Life.share("door", 1.0, 0.0, 1.0) >= Life.share("door", 1.0, 0.0, 0.0) * .5: return "as many at the doors at 02:00 as at 20:00"
	if Life.share("window", 1.0, 0.0, 1.0) >= Life.share("window", 1.0, 0.0, 0.0): return "as many at the windows at 02:00 as at 20:00"
	if not Life.sleeps("icf_sl") or not Life.sleeps("lhb_3a") or Life.sleeps("icf_gs") or Life.sleeps("ir_memu_dmc") or Life.sleeps("vb_mc"): return "which coaches put their lights out"
	return true

func test_faces_only_at_window_seats():
	var catalog := _catalog()
	for model: String in ["icf_sl", "icf_gs", "lhb_3a", "vb_mc", "ir_tejas_cc"]:
		var seats: Array = catalog[model].passengers
		var lo := INF; var hi := -INF
		for s in seats:
			lo = minf(lo, s.position[0]); hi = maxf(hi, s.position[0])
		var found: Array = Life.window_seats("K1", 4, seats)
		if found.is_empty(): return "no window seats in " + model
		if found.size() > seats.size() * .7: return "%s: %d of %d seats called window seats" % [model, found.size(), seats.size()]
		for f: Dictionary in found:
			var x: float = seats[f.seat].position[0]
			if x > lo + .16 and x < hi - .16: return "%s: seat %d is not by a window" % [model, f.seat]
			if f.rank < 0.0 or f.rank >= 1.0: return "rank out of range"
	return true

func test_the_guard_has_the_rear_door_to_himself():
	var catalog := _catalog()
	var seats: Array = catalog["icf_gs"].passengers
	for index in [5, 20, 22]:
		for end in [-1, 1]:
			for side in [0, -1, 1]:
				var plan: Dictionary = Life.plan_car("K1", index, "icf_gs", seats, -1.0, end, side, side != 0)
				if plan.guard.is_empty(): return "no guard on the last coach"
				var at: Vector3 = plan.guard.pose.origin
				if signf(at.z) != end: return "the guard is not at the tail end"
				if signf(at.x) != plan.side: return "the guard is not on the open side"
				if not plan.doors.any(func(z): return absf(z - at.z) < .05): return "the guard's door is not open"
				for who: Dictionary in plan.standers + plan.steps:
					if absf(who.pose.origin.z - at.z) < 1.0: return "a passenger shares the guard's door"
	if not Life.plan_car("K1", 7, "icf_gs", seats).guard.is_empty(): return "a guard on a coach that is not the last"
	for model: String in ["vb_dtc", "ir_memu_dmc", "wap7", "ir_eog"]:
		if not Life.plan_car("V001", 7, model, catalog[model].passengers, -1.0, 1).guard.is_empty(): return "a guard at a door of " + model
	return true

func test_the_guard_shows_a_flag_by_day_and_a_lamp_at_night_while_moving_off():
	if Props.guard_shows(0.0, 0.0) != 0: return "a flag on a standing train"
	if Props.guard_shows(3.0, 0.0) != 1: return "no flag as the train starts by day"
	if Props.guard_shows(3.0, 1.0) != 2: return "no lamp as the train starts at night"
	if Props.guard_shows(30.0, 0.0) != 0: return "a flag at line speed"
	if Props.guard_shows(30.0, 0.0, true) != 1: return "no flag running through a station"
	if Props.guard_shows(0.0, 0.0, false, true) != 1: return "no right away at the platform"
	return true

func test_crew_sit_either_side_of_the_cab_facing_the_way_it_goes():
	var crew: Array = Life.crew_seats("K1", Vector3(-.78, 3.05, -7.98), -1.0)
	if crew.size() != 2: return "expected a driver and an assistant"
	if not is_equal_approx(crew[0].pose.origin.x, -.78) or not is_equal_approx(crew[1].pose.origin.x, .78): return "the crew are not either side of the cab"
	for m: Dictionary in crew:
		if (m.pose.basis * Vector3(0, 0, -1)).z > -.99: return "the crew do not face the front"
		if m.pose.origin.y > 2.2 or m.pose.origin.y < 1.6: return "the seat is not under the eye"
	var back: Array = Life.crew_seats("K1", Vector3(.78, 3.05, 7.98), 1.0)
	if (back[0].pose.basis * Vector3(0, 0, -1)).z < .99: return "the crew of the rear cab do not face its way"
	if Life.crew_seats("X", Vector3(0, 3, -8), -1.0).size() != 1: return "a central seat has one driver"
	if str(crew) != str(Life.crew_seats("K1", Vector3(-.78, 3.05, -7.98), -1.0)): return "the crew change between calls"
	return true

## A stand-in for game/passenger_portals.gd: what hold_doors and release_doors may touch.
class FakePortal:
	var meshes: Array[MeshInstance3D] = []
	var model_key := ""
	var leaves := []
	var positions := []
	var last := Vector2(INF, INF)

func test_holding_doors_open_leaves_the_portals_own_record_alone():
	var portal := FakePortal.new()
	var mesh := MeshInstance3D.new()
	portal.meshes.append(mesh)
	var hinge := Node3D.new()
	hinge.position = Vector3(1.59, 1.3, 9.5)
	portal.positions = [{point = [1.59, 9.12]}, {point = [-1.6, 9.12]}]
	portal.leaves = [
		{node = hinge, side = 1, index = 0, kind = "swing", end = 1, toward = -1, travel = .8, rest = hinge.transform, amount = 0.0, clones = []}]
	var rest := hinge.transform
	Life.hold_doors(portal, 1, [9.12])
	var failure := ""
	if hinge.transform.is_equal_approx(rest): failure = "the leaf did not swing"
	elif portal.leaves[0].amount != 0.0 or portal.last != Vector2(INF, INF): failure = "the portal's own record was changed"
	elif Vector4(mesh.get_instance_shader_parameter("passenger_openings")) != Vector4(1, 1, 9.12, 9.12): failure = "the doorway was not cut"
	if failure.is_empty():
		Life.release_doors(portal, 1)
		if not hinge.transform.is_equal_approx(rest): failure = "the leaf did not shut"
		elif Vector4(mesh.get_instance_shader_parameter("passenger_openings")).y != 0.0: failure = "the doorway stayed cut"
	if failure.is_empty():
		# A leaf the simulation has opened itself is not ours to move.
		portal.leaves[0].amount = .5
		Life.hold_doors(portal, 1, [9.12])
		if not hinge.transform.is_equal_approx(rest): failure = "a leaf the simulation is moving was moved"
	mesh.free()
	hinge.free()
	return true if failure.is_empty() else failure

func test_only_the_meshes_at_a_doorway_are_told_when_the_car_is_given():
	var car := Node3D.new()
	var portal := FakePortal.new()
	portal.model_key = "test_model_for_door_meshes"
	portal.positions = [{point = [1.59, 9.12]}, {point = [-1.6, 9.12]}, {point = [1.59, -9.12]}, {point = [-1.6, -9.12]}]
	# A body side that runs the length of the coach, a seat in the middle, a step at one door.
	var sizes := [[Vector3(.1, 3, 22), Vector3(1.55, 2, 0)], [Vector3(.5, .5, .5), Vector3(0, 1.5, 2)], [Vector3(.4, .1, .8), Vector3(1.6, .9, 9.12)], [Vector3(.1, 3, 22), Vector3(-1.55, 2, 0)]]
	for pair: Array in sizes:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = pair[0]
		mesh.mesh = box
		mesh.position = pair[1]
		car.add_child(mesh)
		portal.meshes.append(mesh)
	var failure := ""
	var found: PackedInt32Array = Life.door_meshes(portal, 1, car)
	if Array(found) != [0, 2]: failure = "meshes at the right-hand doors: %s, expected the body side and the step" % str(found)
	if failure.is_empty():
		Life.hold_doors(portal, 1, [9.12], car)
		if Vector4(portal.meshes[0].get_instance_shader_parameter("passenger_openings")).y != 1.0: failure = "the body side was not cut"
		elif portal.meshes[1].get_instance_shader_parameter("passenger_openings") != null: failure = "a mesh nowhere near a door was told"
		elif portal.meshes[3].get_instance_shader_parameter("passenger_openings") != null: failure = "the other side was told"
	if failure.is_empty():
		Life.release_doors(portal, 1, car)
		if Vector4(portal.meshes[0].get_instance_shader_parameter("passenger_openings")).y != 0.0: failure = "the body side stayed cut"
	car.free()
	return true if failure.is_empty() else failure

func test_staff_wear_their_uniform():
	for salt in 40:
		var crew: float = Life.uniform_seed([0, 6], [0, 1, 2], salt * 977)
		if int(fposmod(crew * 13.37 + .11, 1.0) * 11.999) not in [0, 6]: return "a loco pilot not in a blue shirt"
		if int(fposmod(crew * 71.13 + .37, 1.0) * 7.999) not in [0, 1, 2]: return "a loco pilot not in dark trousers"
	if Life.uniform_seed([0, 6], [0, 1, 2], 5) == Life.uniform_seed([0, 6], [0, 1, 2], 2000): return "every loco pilot is the same man"
	var guard: Dictionary = Life.plan_car("K1", 22, "icf_gs", _catalog()["icf_gs"].passengers, -1.0, 1).guard
	if int(fposmod(float(guard.seed) * 13.37 + .11, 1.0) * 11.999) not in [0, 1, 7, 10]: return "the guard is not in a white shirt"
	return true

func test_diesels_smoke_from_their_roofs_and_harder_under_power():
	var catalog := _catalog()
	for model: String in Props.EXHAUSTS:
		if not catalog.has(model): return "an exhaust for a model that is not imported: " + model
		var at: Vector3 = Props.EXHAUSTS[model][0]
		var bounds: Array = catalog[model].bounds
		if at.y > float(bounds[1][1]) + .05 or at.y < float(bounds[1][1]) - .6: return "%s: the stack is not at roof height" % model
		if absf(at.x) > 1.0 or absf(at.z) > float(bounds[1][2]) - .5: return "%s: the stack is off the roof" % model
		if not Props.SMOKES.has(Props.EXHAUSTS[model][1]): return "no smoke for " + model
	for model: String in Stock.DIESELS:
		if not Props.EXHAUSTS.has(model): return "a diesel without an exhaust: " + model
	for model: String in ["wap7", "ir_wap4", "icf_sl", "vb_dtc", "ir_memu_dmc"]:
		if Props.EXHAUSTS.has(model): return "an exhaust on " + model
	if Props.smoke_level("alco", 1.0, 10.0) <= Props.smoke_level("alco", .3, 10.0): return "no more smoke at full power"
	if Props.smoke_level("alco", 0.0, 10.0) >= Props.smoke_level("alco", .3, 10.0): return "as much smoke coasting as under power"
	if Props.smoke_level("emd", 0.0, 0.0) <= 0.0: return "an idling engine makes no smoke at all"
	if Props.smoke_level("genset", 0.0, 0.0) != Props.smoke_level("genset", 1.0, 30.0): return "the generator car follows the locomotive's throttle"
	return true

func test_the_crew_of_a_hood_unit_sit_inside_its_cab():
	var eye: Array = _catalog()["ir_wdm3a"].eyes[0].position      # beside the side window
	for m: Dictionary in Life.crew_seats("L012", Vector3(eye[0], eye[1], eye[2]), -1.0):
		if absf(m.pose.origin.x) > 1.03: return "a seat %.2f m from the centre line" % absf(m.pose.origin.x)
	return true

func test_a_coach_shows_few_figures_at_its_windows_and_women_stay_women():
	var by_kind := {"man_mundu": [1, 2, 3, 4], "woman_sari": [5, 6, 7], "man_trousers": [8, 9], "woman_churidar": [10], "elder_mundu": [11], "man_phone": [12]}
	var kept: Array = Life.fewest_kinds(by_kind, 3)
	if kept.size() != 3 or by_kind.size() != 3: return "more than three figures left"
	var total := 0
	for kind: String in by_kind: total += by_kind[kind].size()
	if total != 12: return "somebody was lost"
	if 10 not in by_kind["woman_sari"]: return "a woman joined the men"
	if 11 not in by_kind["man_mundu"] or 12 not in by_kind["man_mundu"]: return "a man did not join the commonest men"
	return true

func test_luggage_only_with_people_waiting_to_get_down_and_the_first_keeps_off_the_leaf():
	var catalog := _catalog()
	var seats: Array = catalog["icf_sl"].passengers
	var bags := 0
	for index in 60:
		if not Life.plan_car("M131", index, "icf_sl", seats).bags.is_empty(): return "luggage at a door on the run"
		var plan: Dictionary = Life.plan_car("M131", index, "icf_sl", seats, -1.0, 0, -1, true)
		bags += plan.bags.size()
		for b: Dictionary in plan.bags:
			var at: Vector3 = b.pose.origin
			if signf(at.x) != plan.side or absf(at.x) > 1.3: return "a bag outside the vestibule"
			if not plan.standers.any(func(who): return who.pose.origin.distance_to(at) < .6): return "a bag with nobody beside it"
			if b.bag.size != Life.Luggage.UPRIGHT_BOX and b.bag.size != Life.Luggage.FLAT_BOX: return "a bag of no known size"
	if bags < 15: return "hardly any luggage at 60 coaches drawing in: %d" % bags
	if not Life.plan_car("V004", 3, "vb_mc", catalog["vb_mc"].passengers, -1.0, 0, -1, true).bags.is_empty(): return "luggage at a sealed door"
	# The one in the doorway stands off the jamb the open leaf is at.
	for index in 30:
		for leaf in [-1, 1]:
			var plan: Dictionary = Life.plan_car("M131", index, "icf_sl", seats, -1.0, 0, 1, false, {912: leaf, -912: leaf})
			for z: float in plan.doors:
				var first: Dictionary = plan.standers.filter(func(who): return absf(who.pose.origin.z - z) < .5 and absf(who.pose.origin.x) > 1.0)[0]
				if plan.steps.any(func(who): return absf(who.pose.origin.z - z) < .6): continue
				if signf(first.pose.origin.z - z) == leaf: return "the man in the doorway stands in the open leaf"
	return true

func test_people_behind_the_shut_doors_stand_on_the_other_side_inside_the_body():
	var catalog := _catalog()
	var found := 0
	for index in 80:
		for model: String in ["icf_sl", "lhb_gs", "icf_3a"]:
			var plan: Dictionary = Life.plan_car("S064", index, model, catalog[model].passengers)
			var open_side: int = plan.side if plan.side != 0 else Life.running_side("S064", index)
			for who: Dictionary in plan.inside:
				found += 1
				var at: Vector3 = who.pose.origin
				if signf(at.x) == open_side: return "%s: somebody behind a door of the open side" % model
				if not Life.doors_of(model).any(func(d): return signf(d.x) == signf(at.x) and absf(d.z - at.z) < .2 and absf(at.x) < absf(d.x) - .3): return "%s: not behind a door, or in it" % model
				if (who.pose.basis * Vector3(0, 0, -1)).x * at.x <= 0.0: return "%s: he does not look out" % model
	if found < 20: return "hardly anybody behind a shut door on 240 coaches: %d" % found
	for model: String in ["vb_mc", "ir_tejas_cc", "ir_memu_dmc", "wap7"]:
		if not Life.plan_car("S064", 3, model, catalog[model].passengers).inside.is_empty(): return "somebody behind a door of " + model
	return true

## The manager itself, on a real ICF express on a straight track: it peoples the coaches near
## the camera, holds their doors open, seats the crew, stands the guard at the rear with his
## flag, and lets everything go again when the camera is far away.
func test_the_manager_peoples_a_train_near_the_camera_and_lets_it_go_far_away():
	# (The night is everybody's: test_day_night.gd before this one leaves it dark, and the guard shows his lamp.)
	var night_before: float = Life.NightLights._night
	Life.NightLights._night = 0.0
	var world := RailWorld.new()
	world.graph.add_node("a", Vector3.ZERO)
	world.graph.add_node("b", Vector3(3000, 0, 0))
	world.graph.add_edge("main", "a", "b")
	var holder := Node3D.new()
	Engine.get_main_loop().root.add_child(holder)
	var train := Train.new("TL1", 100.0)
	Stock.configure(train, "icf")
	world.place_train(train, "main", 1500.0, 1)
	train.speed = 10.0
	var view = preload("res://game/ported_train_view.gd").new()
	view.build(train, world.graph, holder, null)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	var manager = Life.Manager.new()
	holder.add_child(manager)
	manager.add(view)
	var failure := ""
	# ---- beside the fourth vehicle
	camera.global_position = (view.cars[3] as Node3D).global_position + Vector3(0, 2.5, -8)
	for i in 320: manager._process(.05)
	var entry: Dictionary = manager.views[0]
	if entry.built < 8: failure = "only %d vehicles peopled near the camera" % entry.built
	elif not manager.jobs.is_empty(): failure = "batches still waiting after 16 seconds"
	elif entry.rigs[0] == null or entry.rigs[0].node.get_node_or_null("Crew") == null: failure = "no crew in the locomotive"
	elif entry.rigs[0].node.get_node("Crew").get_child_count() == 0: failure = "the crew were never made"
	elif entry.rigs[entry.rigs.size() - 1] != null: failure = "the last coach, half a kilometre away, was peopled"
	var held := 0
	var faces := 0
	var finer := 0
	if failure.is_empty():
		for c in entry.rigs.size():
			var rig = entry.rigs[c]
			if rig == null: continue
			if not is_instance_valid(rig.node) or rig.node.get_parent() != view.cars[c]: failure = "a coach's people are not on the coach"
			for set_: Dictionary in rig.windows:
				faces += (set_.ranks as Array).size()
				if (set_.mms as Array).size() > 1: finer += 1
			if not rig.held: continue
			held += 1
			var portal = view.passenger_portals[c]
			var reach: PackedInt32Array = Life.door_meshes(portal, rig.group.side, view.cars[c])
			if reach.is_empty(): failure = "no meshes at the doors of vehicle %d" % c
			elif Vector4(portal.meshes[reach[0]].get_instance_shader_parameter("passenger_openings")) != Vector4(rig.group.side, 1.0, rig.group.doors[0], rig.group.doors[-1]): failure = "the doorway of vehicle %d is not cut" % c
			elif portal.last != Vector2(INF, INF): failure = "the portal's own record was changed"
	if failure.is_empty() and held < 3: failure = "doors held open on %d vehicles only" % held
	if failure.is_empty() and faces < 40: failure = "%d faces at the windows only" % faces
	if failure.is_empty() and finer < 1: failure = "no mid figures at the windows of the coach beside the camera"
	# ---- at the tail: the guard and his flag
	if failure.is_empty():
		camera.global_position = (view.cars[-1] as Node3D).global_position + Vector3(0, 2.5, -8)
		for i in 260: manager._process(.05)
		# (His people are made on the pool: with every core busy they can be later than that.)
		for i in 3000:
			var tail = entry.rigs[entry.rigs.size() - 1]
			if manager.jobs.is_empty() and tail != null and tail.group != null and tail.group.guard != null and (tail.group.guard.flag as Node3D).visible: break
			OS.delay_msec(10)
			manager._process(.05)
		var last = entry.rigs[entry.rigs.size() - 1]
		if last == null or last.group == null or last.group.guard == null: failure = "no guard on the last coach"
		elif not last.held: failure = "the guard's door is shut"
		elif not (last.group.guard.flag as Node3D).visible: failure = "the guard shows no flag as the train moves off"
		elif entry.rigs[1] != null: failure = "the first coach was not let go"
	# ---- far away: everything let go, the doors shut
	if failure.is_empty():
		var was_held := []
		for c in entry.rigs.size():
			if entry.rigs[c] != null and entry.rigs[c].held: was_held.append([c, entry.rigs[c].group.side])
		camera.global_position += Vector3(0, 0, -6000)
		for i in 60: manager._process(.05)
		if entry.built != 0: failure = "%d vehicles still peopled 6 km away" % entry.built
		for pair: Array in was_held:
			var portal = view.passenger_portals[pair[0]]
			var reach: PackedInt32Array = Life.door_meshes(portal, pair[1], view.cars[pair[0]])
			if Vector4(portal.meshes[reach[0]].get_instance_shader_parameter("passenger_openings")).y != 0.0: failure = "a door left open on a train out of sight"
	Life.NightLights._night = night_before
	holder.queue_free()
	return true if failure.is_empty() else failure

func test_two_talking_at_a_door_face_each_other_and_share_a_turn():
	var catalog := _catalog()
	var seats: Array = catalog["icf_sl"].passengers
	var pairs := 0
	for index in 120:
		for arriving in [false, true]:
			var plan: Dictionary = Life.plan_car("L045", index, "icf_sl", seats, -1.0, 0, 0, arriving)
			var talkers: Array = plan.standers.filter(func(who): return int(who.get("talks", 0)) != 0)
			if talkers.size() % 2 != 0: return "somebody talks to nobody"
			for n in range(0, talkers.size(), 2):
				var a: Dictionary = talkers[n]
				var b: Dictionary = talkers[n + 1]
				pairs += 1
				if int(a.talks) + int(b.talks) != 3: return "the two of a pair are not its first and second"
				if a.phase != b.phase: return "the two do not share their turns"
				var between: Vector3 = b.pose.origin - a.pose.origin
				if between.length() > 1.3: return "two talking %.1f m apart" % between.length()
				if (a.pose.basis * Vector3(0, 0, -1)).dot(between.normalized()) < .5: return "the first does not turn to the second"
				if (b.pose.basis * Vector3(0, 0, -1)).dot(-between.normalized()) < .9: return "the second does not face the first"
				if a.pose.basis.y.y < .999: return "the one leaning out to look ahead is talking"
	if pairs < 20: return "hardly anybody talking at 240 coaches: %d pairs" % pairs
	return true

## Somebody at a door is drawn from wherever the coach is first seen: no gap between two levels of detail, before
## and after the finer figures are made. (The engine shows a hidden node only a margin inside its range.)
func test_no_gap_between_the_figures_levels() -> Variant:
	for each in 6:
		var style:=each%3
		var parent:=Node3D.new()
		var set_: Dictionary=Life.batch(parent,"pax_elder_mundu" if each<3 else "head_w01",[{pose=Transform3D.IDENTITY,seed=.3,rank=.1}],90.0,style)
		for round in 2:
			for step in range(1,880):
				var d:=step*.1;var drawn:=0
				for node: GeometryInstance3D in set_.nodes:
					var near_enough: bool=node.visibility_range_begin==0.0 or d>node.visibility_range_begin+node.visibility_range_begin_margin-.001
					var end_margin: float=node.visibility_range_end_margin if node.visibility_range_end<90.0 else 0.0
					if near_enough and d<node.visibility_range_end-end_margin+.001:drawn+=1
				if drawn==0:
					parent.free()
					return "%s, style %d: nobody drawn at %.1f m" % [set_.kind,style,d]
			Life.finer(set_)
		parent.free()
	return true

func test_off_switch_is_read_once():
	# The switch is a static read at load: the variable exists and is a bool either way.
	if typeof(Life.enabled) != TYPE_BOOL: return "no off switch"
	return true

## The new people at a door have their hand round the rail that is there, whatever their size, and their feet on the floor inside.
func test_a_hand_at_the_door_is_on_the_rail():
	var catalog := _catalog(); var ways := {}
	for model: String in ["icf_sl", "lhb_gs", "ab2_gs", "ir_antyodaya_gs", "icf_3a"]:
		var rails: Vector2 = Life.RAILS[model.get_slice("_", 0)]
		for index in 60:
			for ahead in [-1.0, 1.0]:
				var plan: Dictionary = Life.plan_car("S091", index, model, catalog[model].passengers, ahead, 0, 0, index % 3 == 0)
				for who: Dictionary in plan.standers + plan.steps:
					if str(who.way) == "": continue
					ways[who.way] = true
					var hand: Vector3 = (who.pose as Transform3D) * Life.Figures.People.Motion.rail_point("w" if who.kind.begins_with("woman") else ("c" if who.kind == "school_boy" else "m"), who.way, who.seed)
					var door: Dictionary = {}
					for d: Dictionary in Life.doors_of(model):
						if signf(d.x) == plan.side and (door.is_empty() or absf(d.z - hand.z) < absf(door.z - hand.z)): door = d
					var off := Vector2(absf(hand.x) - absf(door.x) - rails.y, absf(hand.z - door.z) - rails.x)
					if off.length() > .01: return "%s car %d %s: the hand is %s from the rail" % [model, index, who.way, off]
					if hand.y < Life.door_floor(model) + .3 or hand.y > Life.door_floor(model) + 1.6: return "%s: a hand %.2f m over the floor" % [who.way, hand.y - Life.door_floor(model)]
					if int(who.get("talks", 0)) != 0: return "somebody talks with a hand on the rail"
	for way in ["door_rail_L", "door_rail_R", "door_lean_L", "door_lean_R", "door_step_L", "door_step_R"]:
		if not ways.has(way): return "nobody stands as " + way
	return true

func test_a_vehicle_needs_few_batches_of_new_people():
	if not Life.Figures.People.on: return true
	var people := []
	for n in 40: people.append({pose = Transform3D.IDENTITY, kind = ["man_mundu", "woman_sari", "woman_churidar", "woman_bag", "man_trousers"][n % 5], seed = fposmod(n * .618, 1.0), rank = .5})
	var pieces: Dictionary = Life.by_piece(people, true, 2, 2); var fits := 0; var heads := 0; var there := 0
	for name: String in pieces:
		fits += int(name.begins_with("fit_")); heads += int(name.begins_with("head_") and not "_cut" in name)
		if not name.begins_with("head_"): there += pieces[name].size()
	if fits > 3 or heads > 3: return "%d outfits and %d heads" % [fits, heads]     # (two, and one more for a sex that is not there yet)
	return true if there == 40 else "%d of 40 people have clothes" % there

## Loose hair and what is in somebody's hands cost a batch only for whoever is close.
func test_small_pieces_are_for_near_by_only():
	var People := Life.Figures.People
	if not People.any(): return true
	var kinds := ["thing_1_m"]
	for name: String in People.all_pieces(): if name.ends_with("_cut"): kinds.append(name); break
	for kind: String in kinds:
		for style in 3:
			var parent := Node3D.new(); var set_: Dictionary = Life.batch(parent, kind, [{pose = Transform3D.IDENTITY, seed = .3, rank = .1}], Life.WINDOW_RANGE, style)
			Life.finer(set_)
			var far: bool = set_.nodes.size() != 1 or set_.nodes[0].visibility_range_end > 15.0
			parent.free()
			if far: return "%s, style %d is drawn from far off" % [kind, style]
	return true

## Without the figures' shader somebody is white and stands as they were modelled.
func test_everybody_on_a_train_is_drawn_with_the_shader_of_people():
	for kind: String in ["pax_man_trousers", "head_w01", "fit_churidar01", "fit_churidar01_sit"]:
		for style in 3:
			var parent := Node3D.new()
			var set_: Dictionary = Life.batch(parent, kind, [{pose = Transform3D.IDENTITY, seed = .3, rank = .1}], 240.0, style)
			Life.finer(set_)
			for node: MultiMeshInstance3D in set_.nodes:
				var material: Material = node.material_override if node.material_override != null else node.multimesh.mesh.surface_get_material(0)
				if not material is ShaderMaterial or (material as ShaderMaterial).shader == null: parent.free(); return "%s, style %d is drawn without the people's shader" % [kind, style]
			parent.free()
	return true
