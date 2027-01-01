extends RefCounted
## The Chennai suburban EMU (docs/chennai/emu.md): made up and seated as published, as heavy, strong
## and quick as published, able to turn round, its tables complete, and the old EMU as it was.
const Stock := preload("res://sim/stock/ported_stock.gd")
const Pax := preload("res://sim/passenger_service.gd")
const Fleet := preload("res://sim/layouts/ported_fleet.gd")
const Fouling := preload("res://sim/track_fouling.gd")
const Body := preload("res://game/train_body_profiles.gd")
const SEATS := {"ir_chn_dmc": 76, "ir_chn_tc": 108, "ir_chn_tl": 108}
const DOORWAYS := {"ir_chn_dmc": 2, "ir_chn_tc": 4, "ir_chn_tl": 4}

func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func test_twelve_cars_with_motor_coaches_first_fourth_ninth_and_twelfth():
	var cars: Array = Stock.formation("emu_chn")
	if cars.size() != 12: return "%d cars" % cars.size()
	var motors := []; var ladies := 0; var seats := 0
	for i in cars.size():
		if cars[i].model == "ir_chn_dmc": motors.append(i + 1)
		if cars[i].model == "ir_chn_tl": ladies += 1
		seats += int(Pax.CAPACITY[cars[i].model])
	if motors != [1, 4, 9, 12]: return "motor coaches at %s" % [motors]
	if ladies != 2: return "%d coaches for ladies" % ladies
	if seats != 1168: return "%d seats" % seats
	if cars[0].reverse or cars[3].reverse or not cars[8].reverse or not cars[11].reverse: return "cabs face the wrong way"
	for i in range(1, cars.size()):
		var a: Dictionary = cars[i - 1]; var b: Dictionary = cars[i]
		var tail: float = a.center + a.pitch - Stock.lead(Stock.geometry(a.model), a.reverse)
		if absf(tail - (b.center - Stock.lead(Stock.geometry(b.model), b.reverse))) > .0001: return "gap at coupling %d" % i
	return absf(Stock.length_of("emu_chn") - 259.2) < .5

func test_as_heavy_strong_and_quick_as_published():
	var t: Train = Fleet.build("emu_chn").trains.T1
	if not t.can_change_ends: return "it cannot turn round"
	if absf(t.mass - 590000.0) > 1.0: return "mass %f" % t.mass
	if absf(t.max_power - 3360000.0) > 1.0: return "power %f" % t.max_power
	if absf(t.max_speed * 3.6 - 100.0) > .01: return "speed %f" % (t.max_speed * 3.6)
	# 0 - 40 km/h: 0.52 (IRIMEE) to 0.54 m/s2 (RDSO 0096) on the level.
	var v := 0.0; var s := 0.0
	while v < 40.0 / 3.6:
		v += minf(t.max_accel, t.max_power / maxf(v, 1.0) / t.mass) * .01
		s += .01
	var mean := 40.0 / 3.6 / s
	if mean < .52 or mean > .56: return "0 - 40 km/h at %.3f m/s2" % mean
	return absf(t.service_decel - .8) < .001

func test_every_seat_is_marked_and_reached_from_a_door():
	var catalog := _json("res://assets/models/ported/manifest.json")
	var doors := _json("res://data/interiors/exterior_doors.json")
	var paths := _json("res://data/interiors/passenger_paths.json")
	var open := _json("res://data/interiors/walkways_open.json")
	for key: String in SEATS:
		for table: Dictionary in [catalog, doors, paths, open]:
			if not table.has(key): return key + " is missing from a table"
		if catalog[key].passengers.size() != SEATS[key] or int(Pax.CAPACITY[key]) != SEATS[key]: return key + ": seats"
		if doors[key].doors.size() != 2 * DOORWAYS[key]: return key + ": %d doorways" % doors[key].doors.size()
		if int(paths[key].unreachable) != 0: return "%s: %d ways to a seat are shut" % [key, paths[key].unreachable]
		if not open[key].gangway_ends.is_empty(): return key + " has no gangway"
		for hash_of: Dictionary in [doors[key], paths[key]]:
			if hash_of.source_sha256 != open[key].source_sha256: return key + ": tables of two different models"
	return true

func test_rain_finds_the_doorways_open():
	for key: String in SEATS:
		var shape: Dictionary = Body.of(key)
		var wide := 0
		for b: Array in shape.holes:
			if b[3] - b[2] > 1.8: wide += 1
		if wide != DOORWAYS[key]: return "%s: %d open doorways" % [key, wide]
	return not Body.front_of("ir_chn_dmc").is_empty() and Body.front_of("ir_chn_tc").is_empty()

func test_far_models_are_there():
	for key: String in SEATS:
		if not ResourceLoader.exists("res://assets/models/ported/far/%s.res" % key): return key + " has no far form"
	return true

func test_its_width_is_known_and_kept_out_of_todays_rule():
	if absf(Stock.half_width("emu_chn") * 2.0 - 3.658) > .001: return "width"
	if Stock.half_width("lhb") != Fouling.HALF: return "the other trains are as wide as the rule says"
	return absf(Fouling.HALF - 1.645) < .0001

func test_the_old_emu_is_as_it_was():
	var t: Train = Fleet.build("emu").trains.T1
	for car: Dictionary in Stock.formation("emu"):
		if car.model != "ir_emu_dmc": return "another car in it"
	if int(Pax.CAPACITY.ir_emu_dmc) != 18: return "capacity"
	return absf(t.mass - 660000.0) < 1.0 and absf(t.max_power - 7200000.0) < 1.0 and absf(t.max_accel - .6) < .001 and absf(t.max_speed * 3.6 - 110.0) < .01
