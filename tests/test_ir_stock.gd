extends RefCounted
## The gj94/Amrit-Bharat passenger stock (R72): 18 vehicles as fixed rakes,
## multiple units and other locomotives on the existing ICF and LHB rakes.
const Stock := preload("res://sim/stock/ported_stock.gd")
const Fleet := preload("res://sim/layouts/ported_fleet.gd")
const Pax := preload("res://sim/passenger_service.gd")
const NEW := ["tejas", "humsafar", "garibrath", "antyodaya", "ddeck", "memu3", "demu", "emu",
	"lhb_wap4", "lhb_wap5", "lhb_wdp4", "lhb_wdp4b", "lhb_wdp4d", "lhb_vista", "icf_wdm3a", "icf_wdm3d",
	"icf_wag9", "lhb_wag9", "wag9", "wag12"]

func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func test_every_family_is_offered_labelled_and_built_from_imported_models():
	var catalog := _json("res://assets/models/ported/manifest.json")
	var used := {}
	for choice in NEW:
		if choice not in Stock.CHOICES: return "not offered: " + choice
		if str(Stock.LABELS.get(choice, "")).is_empty(): return "no label: " + choice
		for profile in Stock.profiles(choice):
			for car in Stock.formation(choice, profile):
				if not catalog.has(car.model): return "%s uses a model that is not imported: %s" % [choice, car.model]
				if not FileAccess.file_exists("res://assets/models/ported/%s.glb" % car.model): return "missing model file " + car.model
				used[car.model] = true
	var pinned: Array = _json("res://tools/ir_stock_sources.json").models
	if pinned.size() != 18: return "expected the 18 pinned vehicles"
	for entry in pinned:
		if not used.has(entry.id): return "imported but in no train: " + entry.id
	return true

func test_couplings_meet_and_trains_fit_the_platforms():
	for choice in NEW:
		for profile in Stock.profiles(choice):
			var cars := Stock.formation(choice, profile)
			for i in range(1, cars.size()):
				var a: Dictionary = cars[i - 1]
				var b: Dictionary = cars[i]
				var tail: float = a.center + a.pitch - Stock.lead(Stock.geometry(a.model), a.reverse)
				var head: float = b.center - Stock.lead(Stock.geometry(b.model), b.reverse)
				if absf(tail - head) > .0001: return "%s: gap at coupling %d" % [choice, i]
			if Stock.length_of(choice, profile) >= 600.0: return "%s/%s is longer than a platform" % [choice, profile]
	return true

func test_another_locomotive_keeps_the_booked_performance_of_its_rake():
	for choice: String in Stock.LOCO_VARIANTS:
		var base := Stock.base(choice)
		for profile in Stock.profiles(base):
			var a := Train.new("A", 100.0)
			var b := Train.new("B", 100.0)
			Stock.configure(a, base, profile)
			Stock.configure(b, choice, profile)
			if not is_equal_approx(a.mass, b.mass) or not is_equal_approx(a.max_accel, b.max_accel) or not is_equal_approx(a.max_speed, b.max_speed):
				return "%s/%s is timed differently from %s" % [choice, profile, base]
			var cars := Stock.formation(choice, profile)
			if cars[0].model != Stock.LOCO_VARIANTS[choice][1]: return choice + ": wrong locomotive"
			if b.can_change_ends: return choice + " is hauled: it cannot change ends"
	return true

func test_vistadome_trails_with_its_vestibule_to_the_rake():
	var cars := Stock.formation("lhb_vista")
	if cars.back().model != "ir_vistadome": return "the observation car is last"
	if cars.back().reverse: return "its vestibule (model front) must face the rake"
	var link := preload("res://game/gangway_connection.gd")
	if link.neighbour(cars, cars.size() - 1, -1) != cars.size() - 2: return "no gangway into the observation car"
	if link.neighbour(cars, cars.size() - 1, 1) != -1: return "the observation end is closed"
	return true

func test_units_have_a_cab_at_each_end_and_reverse_in_the_platform():
	for choice: String in Stock.IR_UNITS:
		var cars := Stock.formation(choice)
		if cars.size() != int(Stock.IR_UNITS[choice][1]) or cars.size() % 2 != 0: return choice + ": two-car units"
		if cars.front().reverse or not cars.back().reverse: return choice + ": outer cabs must face outward"
		var train: Train = Fleet.build(choice).trains.T1
		if not train.can_change_ends: return choice + " must be able to change ends"
		if absf(train.max_speed * 3.6 - Stock.top_speed_kmh(choice)) > .01: return choice + ": speed"
	return true

func test_fixed_rakes_are_hauled_between_power_cars():
	for choice: String in Stock.IR_RAKES:
		var cars := Stock.formation(choice)
		if cars[0].model not in Stock.LOCOMOTIVES: return choice + ": locomotive leads"
		if cars[1].model != "ir_eog" or cars.back().model != "ir_eog": return choice + ": a power car at each end"
		if not cars.back().reverse: return choice + ": the rear power car faces outward"
		var train: Train = Fleet.build(choice).trains.T1
		if train.can_change_ends: return choice + " is hauled"
		if absf(train.max_speed * 3.6 - Stock.top_speed_kmh(choice)) > .01: return choice + ": speed"
		if train.max_accel <= .15 or train.max_accel > .6: return choice + ": acceleration %f" % train.max_accel
	return true

func test_passenger_models_have_seats_doors_routes_and_passages():
	preload("res://game/cab/floors.gd").add()   # the goods engines' floors (the game does it when it builds a train, ported_train_view.gd)
	var catalog := _json("res://assets/models/ported/manifest.json")
	var doors := _json("res://data/interiors/exterior_doors.json")
	var routes := _json("res://data/interiors/passenger_paths.json")
	var open := _json("res://data/interiors/walkways_open.json")
	var revision: String = _json("res://tools/ir_stock_sources.json").revision
	for entry in _json("res://tools/ir_stock_sources.json").models:
		var model: String = entry.id
		if not open.has(model) or open[model].source_revision != revision: return model + ": passage grid is not from the pinned revision"
		if doors[model].revision != revision: return model + ": doors are not from the pinned revision"
		var seats: Array = catalog[model].passengers
		if seats.is_empty():
			if Pax.CAPACITY.has(model): return model + " has no seats"
			continue
		if int(Pax.CAPACITY.get(model, 0)) != seats.size(): return model + ": capacity"
		if routes[model].unreachable != 0: return model + ": a seat cannot be reached from a door"
	# Locomotives have no gangway; the Vistadome and the unit cars have one.
	var known: Dictionary = preload("res://game/gangway_connection.gd").load_profiles()
	for model in Stock.LOCOMOTIVES:
		if not known[model].gangway_ends.is_empty(): return model + " has a gangway"
	for model in ["ir_vistadome", "ir_emu_dmc", "ir_memu_dmc", "ir_demu_dpc"]:
		if open[model].gangway_ends.size() != 1: return model + " has one gangway end"
	return true
