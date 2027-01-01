extends RefCounted
## Pure-simulation geometry for the user's imported fleet. Metres, kg, watts.
## Full-size v02 VB datums and detailed WAP-7 with the two coach families.

const CHOICES := ["lhb", "icf", "vb8", "vb16", "ab2",
	"tejas", "humsafar", "garibrath", "antyodaya", "ddeck", "memu3", "demu", "emu",
	"lhb_wap4", "lhb_wap5", "lhb_wdp4", "lhb_wdp4b", "lhb_wdp4d", "lhb_vista", "icf_wdm3a", "icf_wdm3d",
	"icf_wag9", "lhb_wag9", "wag9", "wag12", "vb8o", "vb16o", "emu_chn"]
## The Vande Bharat in its orange and grey dress (docs/vb-orange.md): the same cars, order and
## performance; every vehicle of its formation carries `dress` (game/orange_vande_bharat.gd).
const ORANGE := {"vb8o": "vb8", "vb16o": "vb16"}
## An engine alone, with nobody aboard. A service of this stock is a light engine run: it opens no
## doors, waits for no passengers, and is on no board and in no announcement (docs/light-engines.md).
const LIGHT_ENGINES := ["wag9", "wag12"]
## Locomotive models: cabs, machine or engine room, no passenger saloon.
const LOCOMOTIVES := ["wap7", "ab2_wap5", "ir_wap4", "ir_wap5", "ir_wdm3a", "ir_wdm3d", "ir_wdp4", "ir_wdp4b", "ir_wdp4d",
	"wag9", "wag12b_a", "wag12b_b"]
const DIESELS := ["ir_wdm3a", "ir_wdm3d", "ir_wdp4", "ir_wdp4b", "ir_wdp4d"]
## The gj94 passenger stock (R72): the same ICF or LHB rake behind another
## locomotive. Booked and driven with the performance of the base family.
const LOCO_VARIANTS := {
	"lhb_wap4": ["lhb", "ir_wap4"], "lhb_wap5": ["lhb", "ir_wap5"], "lhb_wdp4": ["lhb", "ir_wdp4"],
	"lhb_wdp4b": ["lhb", "ir_wdp4b"], "lhb_wdp4d": ["lhb", "ir_wdp4d"], "lhb_vista": ["lhb", "ir_wdp4d"],
	"icf_wdm3a": ["icf", "ir_wdm3a"], "icf_wdm3d": ["icf", "ir_wdm3d"],
	"icf_wag9": ["icf", "wag9"], "lhb_wag9": ["lhb", "wag9"]}
## Fixed rakes of that stock: [locomotive, [[coach, count], ...]]. A power car
## at each end; the rear one and multiple-unit cabs face outward.
const IR_RAKES := {
	"tejas": ["ir_wap5", [["eog",1], ["tejas_cc",12], ["eog",1]]],
	"humsafar": ["ir_wap4", [["eog",1], ["humsafar_3a",8], ["pantry",1], ["humsafar_3a",8], ["eog",1]]],
	"garibrath": ["ir_wap4", [["eog",1], ["garibrath_3a",16], ["eog",1]]],
	"antyodaya": ["ir_wdp4d", [["eog",1], ["antyodaya_gs",16], ["eog",1]]],
	"ddeck": ["ir_wdp4b", [["eog",1], ["ddeck",10], ["eog",1]]]}
## Multiple units are built from driving cars only (trailers are not modelled):
## two-car units, cabs outward, coupled cab to cab.
const IR_UNITS := {"memu3": ["ir_memu_dmc", 8], "demu": ["ir_demu_dpc", 6], "emu": ["ir_emu_dmc", 12]}
## The Chennai suburban EMU (docs/chennai/emu.md): two end units of a driving motor coach and two
## trailers, two middle units likewise, so the motor coaches stand 1st, 4th, 9th and 12th. [model, turned].
const CHENNAI_EMU := [["ir_chn_dmc", false], ["ir_chn_tl", true], ["ir_chn_tc", false], ["ir_chn_dmc", false], ["ir_chn_tc", true], ["ir_chn_tc", false],
	["ir_chn_tc", true], ["ir_chn_tc", false], ["ir_chn_dmc", true], ["ir_chn_tc", true], ["ir_chn_tl", false], ["ir_chn_dmc", true]]
## Half the width of a body, metres, where it is wider than the 1.645 m the list of close tracks is made
## for (sim/track_fouling.gd HALF): the suburban stock is 3.658 m wide (RDSO 0096). The
## interlocking reads it (sim/fouling.gd is_wide): where the second list of close tracks is on (with the line into
## Chennai), such a train and another keep apart by it (docs/chennai/emu.md, tests/test_wide_trains.gd).
const WIDE_HALF := {"ir_emu_dmc": 1.829, "ir_chn_dmc": 1.829, "ir_chn_tc": 1.829, "ir_chn_tl": 1.829}

static func half_width(choice: String) -> float:
	var most := 1.645
	for car in formation(choice): most = maxf(most, float(WIDE_HALF.get(car.model, 0.0)))
	return most
const IR_GEOMETRY := {
	"ir_wap4": {pitch = 18.754, bogie = 5.2, axle_offsets = [-1.735, 0.0, 2.16], radius = .546},
	"ir_wap5": {pitch = 18.122, bogie = 5.1, axle_offsets = [-1.4, 1.4], radius = .546},
	"ir_wdm3a": {pitch = 17.092, bogie = 5.258, axle_offsets = [-1.9, 0.208, 1.91], radius = .546},
	"ir_wdm3d": {pitch = 18.592, bogie = 5.725, axle_offsets = [-1.9, 0.0, 1.9], radius = .546},
	"ir_wdp4": {pitch = 21.204, bogie = 6.934, axle_offsets = [-1.686, 0.397, 2.531], radius = .546},
	"ir_wdp4b": {pitch = 21.204, bogie = 6.934, axle_offsets = [-1.686, 0.397, 2.531], radius = .546},
	"ir_wdp4d": {pitch = 22.962, bogie = 7.848, axle_offsets = [-1.686, 0.397, 2.531], radius = .546},
	"ir_emu_dmc": {pitch = 21.6, bogie = 7.315, axle_offsets = [-1.448, 1.448], radius = .476},
	"ir_chn_dmc": {pitch = 21.6, bogie = 7.315, axle_offsets = [-1.448, 1.448], radius = .476},
	"ir_chn_tc": {pitch = 21.6, bogie = 7.315, axle_offsets = [-1.448, 1.448], radius = .476},
	"ir_chn_tl": {pitch = 21.6, bogie = 7.315, axle_offsets = [-1.448, 1.448], radius = .476},
	"ir_memu_dmc": {pitch = 22.297, bogie = 7.45, axle_offsets = [-1.448, 1.448], radius = .476},
	"ir_demu_dpc": {pitch = 22.297, bogie = 7.45, axle_offsets = [-1.448, 1.448], radius = .476}}

## The coach family whose rules a choice follows: rake profiles, booking and
## driving performance. "lhb_wap4" is an LHB rake; "tejas" is its own.
static func base(choice: String) -> String:
	return LOCO_VARIANTS[choice][0] if LOCO_VARIANTS.has(choice) else choice

## Whether a train of this kind (with or without "ported:") is an engine alone.
static func light_engine(choice: String) -> bool:
	return choice.trim_prefix("ported:") in LIGHT_ENGINES

## Vehicles from gj94/Amrit-Bharat share one build: materials, pivots, sealed gangways.
static func gj94(model: String) -> bool:
	return model.begins_with("ab2_") or model.begins_with("ir_")

## Booked maximum speed of a family, km/h (Service Designer default).
static func top_speed_kmh(choice: String) -> float:
	if base(choice) == "icf":return 110.0
	if base(choice) == "lhb":return 140.0
	if choice == "tejas":return 160.0
	if choice in ["wag9", "emu_chn"]:return 100.0
	if choice == "wag12":return 120.0
	if IR_UNITS.has(choice):return 110.0
	return 130.0 if choice == "ab2" or IR_RAKES.has(choice) else 180.0
const LABELS := {
	"wap7": "WAP-7 · imported light engine",
	"wag9": "WAG-9 · light engine",
	"wag12": "WAG-12B · light engine",
	"icf": "WAP-7 + ICF · blue rake",
	"lhb": "WAP-7 + LHB · red / grey rake",
	"vb8": "Vande Bharat · detailed 8 cars · 192 m",
	"vb16": "Vande Bharat · detailed 16 cars · 384 m",
	"vb8o": "Vande Bharat · orange · 8 cars · 192 m",
	"vb16o": "Vande Bharat · orange · 16 cars · 384 m",
	"ab2": "Amrit Bharat 2.0 · WAP-5 push-pull · 22 coaches",
	"tejas": "Tejas Express · WAP-5 + 12 chair cars",
	"humsafar": "Humsafar Express · WAP-4 + 16 AC 3-tier + pantry",
	"garibrath": "Garib Rath · WAP-4 + 16 AC 3-tier",
	"antyodaya": "Antyodaya Express · WDP-4D + 16 general coaches",
	"ddeck": "Double Decker · WDP-4B + 10 chair cars",
	"memu3": "Three-phase MEMU · 8 cars",
	"demu": "DEMU · 6 cars",
	"emu": "Suburban EMU · 12 cars",
	"emu_chn": "Chennai suburban EMU · 12 cars",
	"lhb_wap4": "WAP-4 + LHB · red / grey rake",
	"lhb_wap5": "WAP-5 + LHB · red / grey rake",
	"lhb_wdp4": "WDP-4 + LHB · red / grey rake",
	"lhb_wdp4b": "WDP-4B + LHB · red / grey rake",
	"lhb_wdp4d": "WDP-4D + LHB · red / grey rake",
	"lhb_vista": "WDP-4D + LHB with Vistadome",
	"icf_wdm3a": "WDM-3A + ICF · blue rake",
	"icf_wdm3d": "WDM-3D + ICF · blue rake",
	"icf_wag9": "WAG-9 + ICF · blue rake",
	"lhb_wag9": "WAG-9 + LHB · red / grey rake",
}
const CLASSES := ["1a", "2a", "3a", "2s", "cc", "sl", "gs"]
const RAKE_LABELS := {"express": "22-coach express", "passenger": "20-coach seated passenger", "fixed": "Fixed Vande Bharat formation"}
# Representative fictional workings, not an exact real train's diagram.
# Utility/guard/power cars are not present in the source asset collection.
const RAKES := {
	"express": [["gs",2], ["sl",10], ["3a",6], ["2a",2], ["1a",1], ["gs",1]],
	"passenger": [["gs",5], ["2s",10], ["gs",5]],
}
# Amrit Bharat 2.0: WAP-5 + SLRD + 4 GS + 12 SL + 4 GS + SLRD + WAP-5
# (gj94/Amrit-Bharat README); the rear half and rear loco face outward.
const AB2_RAKE := [["slrd",1], ["gs",4], ["sl",12], ["gs",4], ["slrd",1]]

static func profiles(choice: String) -> Array:
	return ["express", "passenger"] if base(choice) in ["icf", "lhb"] else ["fixed"]

static func resolve_profile(choice: String, profile: String = "") -> String:
	return str(profiles(choice)[0]) if profile.is_empty() else profile


static func geometry(model: String) -> Dictionary:
	if model.begins_with("icf_"):
		return {pitch = 22.297, bogie = 7.3915, axle_offsets = [-1.448, 1.448], radius = .4575, front = .08, rear = .08}
	if model.begins_with("lhb_"):
		return {pitch = 24.0, bogie = 7.45, axle_offsets = [-1.28, 1.28], radius = .4575, front = .08, rear = .08}
	if model.begins_with("vb_"):
		return {pitch = 24.0, bogie = 7.45, axle_offsets = [-1.35, 1.35], radius = .476, front = 0.0, rear = 0.0}
	if model == "ab2_wap5":
		# Coupler faces 9.42 m ahead of / 9.081 m behind the bogie midpoint.
		return {pitch = 18.501, bogie = 5.1, axle_offsets = [-1.4, 1.4], radius = .546, front = 0.0, rear = 0.0, nose = 9.42}
	if model.begins_with("ab2_"):
		return {pitch = 24.0, bogie = 7.45, axle_offsets = [-1.28, 1.28], radius = .4575, front = 0.0, rear = 0.0}
	if model.begins_with("ir_"):
		# gj94 passenger stock: coupler faces at the ends, no buffer overhang.
		var spec: Dictionary = IR_GEOMETRY.get(model, {pitch = 24.0, bogie = 7.45, axle_offsets = [-1.28, 1.28], radius = .4575}).duplicate()
		spec.front = 0.0; spec.rear = 0.0
		return spec
	if model.begins_with("wag12"):
		return {pitch = 19.2, bogie = 5.1, axle_offsets = [-1.3, 1.3], radius = .625, front = .09, rear = 0.0}
	return {pitch = 20.4 if model == "wap7" else 20.562, bogie = 6.0, axle_offsets = [-1.85, 0.0, 1.85], radius = .546, front = .08 if model == "wap7" else .04, rear = .08 if model == "wap7" else .04}


static func formation(choice: String, profile: String = "") -> Array:
	assert(choice in CHOICES)
	profile = resolve_profile(choice, profile)
	assert(profile in profiles(choice), "Incompatible rake profile")
	var ids: Array = []
	var flips: Array = []
	match choice:
		"wap7", "wag9": ids = [choice]
		"wag12":
			ids = ["wag12b_a", "wag12b_b"]
			flips = [false, true]
		"icf", "lhb":
			ids = ["wap7"]
			for group in RAKES[profile]:
				for _i in int(group[1]): ids.append(choice + "_" + str(group[0]))
		"vb8", "vb8o":
			ids = ["vb_dtc", "vb_mc", "vb_tc_ec", "vb_mc2", "vb_mc2", "vb_tc_cc", "vb_mc", "vb_dtc"]
		"ab2":
			ids = ["ab2_wap5"]
			for group in AB2_RAKE:
				for _i in int(group[1]): ids.append("ab2_" + str(group[0]))
			ids.append("ab2_wap5")
			# Rear half faces outward; each SLRD keeps its luggage/guard end
			# towards its locomotive and its vestibule towards the coaches.
			for i in ids.size(): flips.append(i >= ids.size() / 2)
			flips[1] = true
			flips[ids.size() - 2] = false
		"emu_chn":
			for car in CHENNAI_EMU: ids.append(car[0]); flips.append(car[1])
		"vb16", "vb16o":
			ids = ["vb_dtc", "vb_mc", "vb_tc_cc", "vb_mc2", "vb_mc", "vb_tc_cc", "vb_mc2", "vb_ndtc_ec", "vb_ndtc_ec2", "vb_mc2", "vb_tc_cc", "vb_mc", "vb_mc2", "vb_tc_cc", "vb_mc", "vb_dtc"]
		_:
			if LOCO_VARIANTS.has(choice):
				ids = [LOCO_VARIANTS[choice][1]]
				for group in RAKES[profile]:
					for _i in int(group[1]): ids.append(base(choice) + "_" + str(group[0]))
				for i in ids.size(): flips.append(false)
				if choice == "lhb_vista":
					# The observation car takes the last coach's place, so the train
					# is as long as its booked rake. Its vestibule (model front)
					# joins the rake; the observation end trails.
					ids[-1] = "ir_vistadome"
			elif IR_RAKES.has(choice):
				ids = [IR_RAKES[choice][0]]
				for group in IR_RAKES[choice][1]:
					for _i in int(group[1]): ids.append("ir_" + str(group[0]))
				for i in ids.size(): flips.append(i == ids.size() - 1)
			elif IR_UNITS.has(choice):
				for i in int(IR_UNITS[choice][1]):
					ids.append(IR_UNITS[choice][0]); flips.append(i % 2 == 1)
	if flips.is_empty():
		for i in ids.size(): flips.append(choice.begins_with("vb") and i >= ids.size() / 2)
	var result := []
	var distance: float = geometry(ids[0]).front
	for i in ids.size():
		var spec := geometry(ids[i])
		result.append({model = ids[i], reverse = flips[i], center = distance + lead(spec, flips[i]), pitch = spec.pitch})
		if ORANGE.has(choice): result[-1].dress = "orange"
		distance += spec.pitch
	return result


## Distance from a car's leading coupling face to its origin (the bogie
## midpoint), in train order. Symmetric cars have their origin at mid-pitch.
static func lead(spec: Dictionary, reverse: bool) -> float:
	var nose: float = spec.get("nose", spec.pitch * .5)
	return spec.pitch - nose if reverse else nose


static func length_of(choice: String, profile: String = "") -> float:
	var items := formation(choice, profile)
	var last: Dictionary = items.back()
	var spec := geometry(last.model)
	return last.center + last.pitch - lead(spec, last.reverse) + (spec.front if last.reverse else spec.rear)


const DRAG_VB := .6
const DRAG_AB2 := .9  # streamlined WAP-5 noses at both ends, sealed gangways

static func drag_for(choice: String) -> float:
	return DRAG_VB if ORANGE.get(choice, choice) in ["vb8", "vb16"] else (DRAG_AB2 if choice == "ab2" else 1.0)

static func configure(train: Train, choice: String, profile: String = "") -> void:
	train.stock_kind = "ported:" + choice
	train.rake_profile = resolve_profile(choice, profile)
	train.length = length_of(choice, train.rake_profile)
	train.service_name = LABELS[choice]
	train.can_change_ends = base(choice) not in ["icf", "lhb"] and not IR_RAKES.has(choice)
	train.max_speed = (110.0 if choice == "icf" else (top_speed_kmh(choice) if light_engine(choice) else 180.0)) / 3.6
	train.mass = 108000.0
	train.max_power = 4500000.0
	train.max_accel = 1.0
	train.service_decel = .85
	train.drag_factor = 1.0
	match choice:
		"wag9":
			train.mass = 123000.0
			train.max_accel = .6
		"wag12":
			train.max_accel = .6
			train.mass = 180000.0
			train.max_power = 9000000.0
		"icf", "lhb":
			var count := formation(choice, train.rake_profile).size()-1
			train.mass = 123000.0 + count * (45000.0 if choice == "icf" else 54000.0)
			# WAP-7 adhesion/tractive-effort ceiling: a longer rake must accelerate slower.
			train.max_accel = minf(.6, 322600.0/train.mass)
			train.max_speed = (110.0 if choice == "icf" else 140.0)/3.6
		"ab2":
			# Two WAP-5s (78 t, ~4.4 MW, ~258 kN starting tractive effort each)
			# and 22 non-AC LHB coaches. Push-pull, 130 km/h.
			train.mass = 2 * 78000.0 + 22 * 48000.0
			train.max_power = 2 * 4400000.0
			train.max_accel = minf(.6, 2 * 258000.0 / train.mass)
			train.max_speed = 130.0 / 3.6
			train.drag_factor = DRAG_AB2
		"vb8", "vb16", "vb8o", "vb16o":
			var count := 8 if choice in ["vb8", "vb8o"] else 16
			train.mass = count * 48000.0
			train.max_power = count * 750000.0
			train.max_accel = .65
			# Streamlined, gangwayed unit with regenerative + disc brakes (R62).
			train.drag_factor = DRAG_VB
			train.service_decel = 1.0
		"emu_chn":
			# RDSO 0096: motor coach 53.9 t, trailers 36.8 and 37.9 t, 514 t for the train; 1,168
			# seated passengers. Four motor coaches of 4 x 210 kW (one hour); 0.54 m/s2 to 40 km/h.
			train.mass = 590000.0
			train.max_power = 16 * 210000.0
			train.max_accel = .55
			train.service_decel = .8
			train.max_speed = 100.0 / 3.6
		_:
			if LOCO_VARIANTS.has(choice):
				# Another locomotive on the same rake: the booked performance of
				# the base family, so timetables hold whichever engine is rostered.
				var count: int = RAKES[train.rake_profile].reduce(func(total, group): return total + int(group[1]), 0)
				train.mass = 123000.0 + count * (45000.0 if base(choice) == "icf" else 54000.0)
				train.max_accel = minf(.6, 322600.0/train.mass)
				train.max_speed = (110.0 if base(choice) == "icf" else 140.0)/3.6
			elif IR_RAKES.has(choice):
				# One locomotive (about 320 kN starting effort, 4 MW) and a
				# shorter LHB rake than the 22-coach express.
				var count := formation(choice).size()-1
				train.mass = 120000.0 + count * 52000.0
				train.max_power = 4000000.0
				train.max_accel = minf(.6, 320000.0/train.mass)
				train.max_speed = (160.0 if choice == "tejas" else 130.0)/3.6
			elif IR_UNITS.has(choice):
				var count := int(IR_UNITS[choice][1])
				train.mass = count * 55000.0
				train.max_power = count * (350000.0 if choice == "demu" else 600000.0)
				train.max_accel = .45 if choice == "demu" else .6
				train.max_speed = 110.0/3.6
	train.status = "Imported fleet test drive"


static func sound_axles(choice: String, reversed: bool = false, profile: String = "") -> Array:
	var result := []
	var total := length_of(choice, profile)
	var cars := formation(choice, profile)
	for i in cars.size():
		var car: Dictionary = cars[i]
		var spec := geometry(car.model)
		for bogie in 2:
			for axle in spec.axle_offsets.size():
				# The rear bogie mirrors the front one (uneven three-axle bogies).
				var offset: float = spec.axle_offsets[axle] if bogie == 0 else -spec.axle_offsets[spec.axle_offsets.size() - 1 - axle]
				var back: float = car.center + (bogie * 2 - 1) * spec.bogie + offset
				var order: int = spec.axle_offsets.size() - 1 - axle if reversed else axle
				result.append({x = total - back if reversed else back, cls = bogie * 2 + order % 2, car = i})
	return result
