extends RefCounted
## Amrit Bharat 2.0 (the user's gj94/Amrit-Bharat models): push-pull WAP-5s
## with 22 non-AC LHB coaches.
const Stock := preload("res://sim/stock/ported_stock.gd")
const Fleet := preload("res://sim/layouts/ported_fleet.gd")
const Boards := preload("res://sim/track_speed_boards.gd")

func _catalog() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))

func test_formation_is_wap5_slrd_8gs_12sl_slrd_wap5_facing_outward():
	var cars := Stock.formation("ab2")
	if cars.size() != 24: return "expected 2 locomotives + 22 coaches, got %d" % cars.size()
	var models := cars.map(func(c): return c.model)
	var expected := ["ab2_wap5", "ab2_slrd"]
	for i in 4: expected.append("ab2_gs")
	for i in 12: expected.append("ab2_sl")
	for i in 4: expected.append("ab2_gs")
	expected.append_array(["ab2_slrd", "ab2_wap5"])
	if models != expected: return "wrong formation %s" % [models]
	if cars[0].reverse or not cars[23].reverse: return "both streamlined cabs must face outward"
	# The SLRD luggage/guard end is next to its locomotive.
	if not cars[1].reverse or cars[22].reverse: return "SLRD vestibules must face the coaches"
	return true

func test_couplings_meet_with_the_asymmetric_wap5():
	var cars := Stock.formation("ab2")
	for i in range(1, cars.size()):
		var a: Dictionary = cars[i - 1]
		var b: Dictionary = cars[i]
		var a_tail: float = a.center + a.pitch - Stock.lead(Stock.geometry(a.model), a.reverse)
		var b_head: float = b.center - Stock.lead(Stock.geometry(b.model), b.reverse)
		if absf(a_tail - b_head) > .0001: return "gap at coupling %d" % i
	if absf(cars[0].center - 9.42) > .0001: return "leading WAP-5 origin is 9.42 m behind its coupler"
	if absf(Stock.length_of("ab2") - (2 * 18.501 + 22 * 24.0)) > .001: return "length %f" % Stock.length_of("ab2")
	if Stock.sound_axles("ab2").size() != 96: return "96 axles expected"
	return true

func test_push_pull_physics_and_platform_fit():
	var world := Fleet.build("ab2")
	var train: Train = world.trains.T1
	if train.length >= 600: return "must fit the 600 m platforms"
	if not train.can_change_ends: return "push-pull drives from either WAP-5"
	if absf(train.max_speed * 3.6 - 130) > .01: return "Amrit Bharat runs at 130 km/h"
	if absf(train.mass - (2 * 78000 + 22 * 48000)) > 1: return "mass"
	if absf(train.max_accel * train.mass - 2 * 258000) > 1: return "two WAP-5 tractive-effort ceiling"
	return true

func test_seats_capacity_and_doors_match_the_converted_coaches():
	var catalog := _catalog()
	var doors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))
	for model in ["ab2_sl", "ab2_gs", "ab2_slrd"]:
		var seats: int = catalog[model].passengers.size()
		if seats != int(preload("res://sim/passenger_service.gd").CAPACITY[model]): return model + " capacity differs from its seats"
		if doors[model].doors.size() != 4: return model + " needs four side doors"
	if catalog.ab2_sl.passengers.size() != 80: return "sleeper has 80 berths"
	if not catalog.ab2_wap5.passengers.is_empty(): return "locomotive has no passenger seats"
	if catalog.ab2_wap5.eyes.size() != 2: return "both WAP-5 cabs need a driver's eye"
	return true

func test_pantographs_have_solved_wire_and_housed_poses():
	var pantos: Array = _catalog().ab2_wap5.pantographs
	if pantos.size() != 2 or pantos[0].rear == pantos[1].rear: return "front and rear pantograph"
	for mechanism in pantos:
		if mechanism.nodes.size() != 3 or mechanism.rotations.size() != 2: return "three pivots, two poses"
		for pose in mechanism.rotations:
			if pose.size() != 3: return "rotation per pivot"
		# The head stays level: the three joint rotations cancel.
		for pose in mechanism.rotations:
			if absf(float(pose[0]) + float(pose[1]) + float(pose[2])) > .0001: return "head must stay level"
	return true

func test_rake_is_lighter_to_draw_than_the_lhb_express():
	# "Without a performance penalty": the whole Amrit Bharat rake must not
	# draw more triangles or mesh groups than the WAP-7 + 22 LHB express.
	var catalog := _catalog()
	var totals := {}
	for choice in ["ab2", "lhb"]:
		var triangles := 0
		var groups := 0
		for car in Stock.formation(choice):
			triangles += int(catalog[car.model].triangles)
			groups += int(catalog[car.model].mesh_groups)
		totals[choice] = [triangles, groups]
	if totals.ab2[0] > totals.lhb[0] or totals.ab2[1] > totals.lhb[1]: return "heavier than the LHB rake: %s" % [totals]
	return true

func test_speed_boards_keep_their_600_m_release():
	var world := preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	if Boards.clearance_length(world) != 600.0: return "board release moved to %f" % Boards.clearance_length(world)
	return true
