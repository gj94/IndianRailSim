extends RefCounted
## Stock rules for the detail sounds of 7 December 2026 (the user: "train sway physics,
## screech etc.", without touching the timetable): brake squeal, flange squeal through
## points, the points' clatter, wheel flats and buffer clank. Pure functions of a vehicle's
## model and the service: presentation only, nothing here is read by the simulation.
## docs/train-sounds.md has the account.
const Stock := preload("res://sim/stock/ported_stock.gd")

## How a vehicle brakes, couples and carries its wheels:
##   "icf"   ICF coach: cast-iron / composite blocks on the treads, screw coupling, side buffers
##   "disc"  LHB-built coach (LHB, Amrit Bharat, the gj94 rakes): axle discs, centre buffer coupler
##   "vb"    Vande Bharat car: regenerative braking, then discs; semi-permanent couplers
##   "unit"  MEMU / EMU / DEMU car: tread blocks, close-coupled unit
##   "loco"  locomotive: tread blocks, screw coupling and buffers to an ICF rake
static func family(model: String) -> String:
	if model in Stock.LOCOMOTIVES or model.begins_with("wag"): return "loco"
	if model.begins_with("icf_"): return "icf"
	if model.begins_with("vb_"): return "vb"
	if model in ["ir_memu_dmc", "ir_emu_dmc", "ir_demu_dpc"] or model.begins_with("ir_chn"): return "unit"
	return "disc"

## A well-mixed 32-bit number from a text, for the deterministic draws below. String.hash
## alone is no good for them: texts that differ in their last character hash to
## neighbouring numbers, so every car of a train drew alike. Murmur3's finaliser mixes it.
static func draw(text: String) -> int:
	var h: int = hash(text) & 0xffffffff
	h ^= h >> 16; h = (h * 0x85ebca6b) & 0xffffffff
	h ^= h >> 13; h = (h * 0xc2b2ae35) & 0xffffffff
	h ^= h >> 16
	return h

## Brake squeal loudness at full squeal (linear, before distance): blocks on treads scream,
## discs whisper, a Vande Bharat stops on its motors and is almost silent.
const BRAKE_LEVEL := {"icf": 1.0, "loco": .3, "unit": .55, "disc": .2, "vb": .07}
## Speed (m/s) below which the brakes begin to squeal, and where they are at their loudest.
## Only in the last 5 km/h of a stop (9 December 2026, the user: "the screech when braking is too
## prolonged. It should only be heard under 5 kmph to 0"; tread blocks began at 22 km/h and were
## loudest under 10): tread blocks from 5 km/h, loudest under 2.5; discs and the Vande Bharat later.
const BRAKE_ONSET := {"icf": Vector2(1.39, .7), "loco": Vector2(1.3, .65), "unit": Vector2(1.35, .7), "disc": Vector2(1.1, .5), "vb": Vector2(.8, .35)}
## Share of the vehicles whose wheels squeal at a given stop (each stop draws again).
const BRAKE_SHARE := {"icf": .8, "loco": .5, "unit": .6, "disc": .45, "vb": .3}

static func brake_level(model: String) -> float:
	return BRAKE_LEVEL[family(model)]

static func brake_onset(model: String) -> Vector2:
	return BRAKE_ONSET[family(model)]

## Whether this vehicle squeals at this stop, and how strongly (0 = silent), fixed for the
## stop: the same wheels and blocks do not always sing.
static func brake_voice(service: String, car: int, stop: int, model: String) -> Dictionary:
	var f := family(model)
	var h: int = draw("%s/%d/%d" % [service, car, stop])
	var draw := float(posmod(h, 1000)) / 1000.0
	if draw >= float(BRAKE_SHARE[f]): return {}
	var bank: Array = ["disc-0", "disc-1"] if f in ["disc", "vb"] else ["tread-0", "tread-1", "tread-2", "tread-3"]
	return {level = .55 + .45 * float(posmod(h >> 10, 100)) / 99.0,
		wave = bank[posmod(h >> 17, bank.size())],
		pitch = 1.0 + (float(posmod(h >> 21, 41)) - 20.0) * .002}

## Flange squeal (curves and the diverging road of points) by stock: worn ICF profiles and
## the long, stiff locomotive bogies squeal most; LHB and Vande Bharat bogies less.
const FLANGE := {"icf": 1.0, "loco": 1.0, "unit": .85, "disc": .8, "vb": .65}

static func flange_factor(model: String) -> float:
	return FLANGE[family(model)]

## Buffer clank on slack running in or out, by the coupling between two vehicles: screw
## couplings and side buffers knock (ICF, and a locomotive coupled to an ICF rake), centre
## buffer couplers give a softer, duller knock, units and Vande Bharat none.
static func coupling_clank(front: String, back: String) -> Dictionary:
	var a := family(front)
	var b := family(back)
	if a in ["vb", "unit"] or b in ["vb", "unit"]: return {}
	if a == "disc" or b == "disc": return {level = .3, dull = true}
	return {level = 1.0, dull = false}

## Wheel radius (m) by model, for the wheel flats' turn.
static func wheel_radius(model: String) -> float:
	return float(Stock.geometry(model).get("radius", .4575))

## Share of vehicles running with a flat on a wheel: ICF without wheel-slide protection
## most often, LHB and Vande Bharat (with it) seldom; never the locomotive here.
const FLAT_SHARE := {"icf": .05, "unit": .04, "disc": .02, "vb": .015, "loco": 0.0}

## The flat wheels of a vehicle, deterministic by service and car: [] for most, else one
## (now and then two) {axle, side, depth, phase}: axle 0..3 within the car, side -1 / 1,
## depth 0.55..1 (how big the flat is), phase 0..1 of a turn where it meets the rail.
static func flats(service: String, car: int, model: String) -> Array:
	var f := family(model)
	var h: int = draw("flat/%s/%d" % [service, car])
	if float(posmod(h, 1000)) / 1000.0 >= float(FLAT_SHARE[f]): return []
	var result := []
	for i in (2 if posmod(h >> 11, 5) == 0 else 1):
		var k: int = draw("flat/%s/%d/%d" % [service, car, i])
		var axle := posmod(k, 4)
		if i == 1 and axle == int(result[0].axle): axle = (axle + 1) % 4
		result.append({axle = axle, side = -1 if posmod(k >> 3, 2) == 0 else 1,
			depth = .55 + .45 * float(posmod(k >> 5, 100)) / 99.0, phase = float(posmod(k >> 12, 1000)) / 1000.0})
	return result

## A train's vehicle models in formation order (the sound's car index): the view's own
## formation when the game has one, else the stock's.
static func models(game, train) -> Array:
	var result := []
	if game != null:
		var views = game.get("train_views")
		if views is Dictionary and views.has(train.id):
			var formation = views[train.id].get("formation")
			if formation is Array:
				for entry in formation: result.append(str(entry.model))
				return result
	var kind := str(train.stock_kind)
	if kind.begins_with("ported:"):
		var choice := kind.trim_prefix("ported:")
		if choice in Stock.CHOICES:
			var profile := str(train.rake_profile)
			if profile not in Stock.profiles(choice): profile = ""
			for entry in Stock.formation(choice, profile): result.append(str(entry.model))
	return result
