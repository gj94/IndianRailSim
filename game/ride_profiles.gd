extends RefCounted
## Suspension and coupling by stock family, for the sprung-body ride (sim/ride_dynamics.gd,
## game/vehicle_ride.gd, docs/ride-dynamics.md). Presentation only: nothing here reaches
## the simulation, the timetable or the sound's contacts.
##
## Mode order in hz/zeta: lateral, vertical (bounce), longitudinal, pitch, yaw, roll.
## The longitudinal mode is the body and the person in it together (a coach body sits
## firmly on its centre pivots; what moves fore and aft is the passenger's view).
## Frequencies and damping ratios are typical published values for each kind of bogie
## (ICF coil and swing-link bolster; LHB FIAT flexicoil with lateral and yaw dampers and
## an anti-roll bar; Vande Bharat and the three-phase units on air springs; Co-Co
## locomotives on stiff flexicoil). Amplitudes are scaled between families by their ride
## indices (ICF about 3.25, LHB about 2.5): accelerations go with Wz^(10/3), so an LHB
## body moves about half as much as an ICF body on the same track.
const Stock := preload("res://sim/stock/ported_stock.gd")

## rough_v/rough_l: track irregularity seen by the body (m, on the RMS-1 tables) at
## 80 km/h; rough_roll: cross-level (rad). contact: vertical, lateral, roll gains on the
## joint and point impulses. kick: share of a point's lateral turn reaching the body;
## kick_roll: roll rate per m/s of that kick. shift: lateral shift per m/s² of
## uncompensated curve acceleration; roll_coeff: roll per g of it (the coach's flexibility
## coefficient). surge/pitch_acc: fore-aft shift and pitch per m/s² of acceleration.
## hunt: [lateral m, yaw rad, roll rad, onset km/h, wavelength m]. travel: lateral stop (m).
const FAMILIES := {
	"icf": {hz = [.9, 1.3, 1.6, 1.5, 1.1, .8], zeta = [.16, .25, .25, .25, .18, .18],
		rough_v = .0030, rough_l = .0042, rough_roll = .0010, sway_roll = .25,
		contact = [1.0, 1.0, 1.0], kick = .35, kick_roll = .7,
		shift = .016, roll_coeff = .26, surge = .010, pitch_acc = .0016,
		hunt = [.0040, .00042, .0006, 95.0, 19.0], travel = .05},
	"lhb": {hz = [.8, 1.1, 1.6, 1.3, 1.0, 1.0], zeta = [.33, .3, .3, .3, .45, .33],
		rough_v = .0018, rough_l = .0020, rough_roll = .0006, sway_roll = .16,
		contact = [.6, .55, .55], kick = .28, kick_roll = .55,
		shift = .012, roll_coeff = .22, surge = .008, pitch_acc = .0012,
		hunt = [.0012, .00012, .0002, 125.0, 24.0], travel = .045},
	"vb": {hz = [.75, 1.0, 1.6, 1.2, .9, 1.1], zeta = [.45, .42, .35, .42, .5, .45],
		rough_v = .0013, rough_l = .0013, rough_roll = .0004, sway_roll = .12,
		contact = [.42, .38, .38], kick = .2, kick_roll = .4,
		shift = .010, roll_coeff = .16, surge = .006, pitch_acc = .001,
		hunt = [0.0, 0.0, 0.0, 999.0, 30.0], travel = .04},
	"unit": {hz = [.85, 1.15, 1.6, 1.35, 1.0, 1.15], zeta = [.38, .35, .3, .35, .45, .38],
		rough_v = .0018, rough_l = .0018, rough_roll = .0006, sway_roll = .14,
		contact = [.55, .5, .5], kick = .25, kick_roll = .5,
		shift = .011, roll_coeff = .2, surge = .007, pitch_acc = .0012,
		hunt = [0.0, 0.0, 0.0, 999.0, 30.0], travel = .04},
	"loco": {hz = [1.5, 2.0, 3.2, 2.4, 1.8, 1.6], zeta = [.22, .25, .3, .25, .3, .25],
		rough_v = .0014, rough_l = .0016, rough_roll = .0006, sway_roll = .1,
		contact = [.75, .7, .6], kick = .35, kick_roll = .45,
		shift = .006, roll_coeff = .12, surge = .004, pitch_acc = .002,
		hunt = [.0010, .00010, .0002, 105.0, 16.0], travel = .035},
	"diesel": {hz = [1.4, 1.9, 3.2, 2.3, 1.7, 1.5], zeta = [.18, .2, .3, .22, .25, .2],
		rough_v = .0020, rough_l = .0022, rough_roll = .0008, sway_roll = .12,
		contact = [.95, .85, .8], kick = .4, kick_roll = .55,
		shift = .007, roll_coeff = .15, surge = .004, pitch_acc = .002,
		hunt = [.0012, .00012, .0002, 95.0, 15.0], travel = .035},
}

## Couplings between vehicles: free play (m, total, both ways), then the draw and buffing
## gear's spring travel (m) and stiffness (N/m), then solid (N/m); damping (N s/m) while
## engaged. screw: ICF screw coupling with side buffers (UIC buffers stroke about 105 mm;
## screw couplings are rarely wound fully home); cbc: LHB AAR-H tightlock centre buffer
## coupler (2 mm between heads, a few more in a worn draft gear, a stiff short draft gear);
## none: semi-permanent couplers in fixed sets and units (Vande Bharat, MEMU/EMU/DEMU,
## Amrit Bharat). brake_share: the locomotive's own (regenerative/dynamic) part of a
## brake application, taken at once, the rest by the train's air brakes from the front.
const COUPLINGS := {
	"screw": {play = .030, travel = .045, stiffness = 2.5e6, solid = 6.0e7, damping = 1.6e5, brake_share = .3},
	"cbc": {play = .004, travel = .015, stiffness = 1.2e7, solid = 8.0e7, damping = 8.0e5, brake_share = .3},
}

## Masses (t) for the slack chain: locomotives, then coaches by family.
const MASS := {"wap7": 123.0, "ir_wap4": 112.0, "ir_wap5": 78.0, "ab2_wap5": 78.0, "ir_wdm3a": 117.0, "ir_wdm3d": 117.0,
	"ir_wdp4": 119.0, "ir_wdp4b": 119.0, "ir_wdp4d": 121.0}

static func family(model: String) -> String:
	if model in Stock.DIESELS: return "diesel"
	if model in Stock.LOCOMOTIVES or model.begins_with("wag") or model == "wap7": return "loco"
	if model.begins_with("icf_"): return "icf"
	if model.begins_with("vb_"): return "vb"
	if model in ["ir_memu_dmc", "ir_emu_dmc", "ir_demu_dpc"] or model.begins_with("ir_chn"): return "unit"
	# LHB, the gj94 LHB-built rakes (Tejas, Humsafar, Garib Rath, Antyodaya, double
	# deckers, Vistadome) and Amrit Bharat coaches all ride on FIAT-type bogies.
	return "lhb"

static func for_model(model: String) -> Dictionary:
	return FAMILIES[family(model)]

## The coupling a choice of stock runs with: "screw", "cbc" or "none".
static func coupling(choice: String) -> String:
	var base := Stock.base(choice)
	if base == "icf": return "screw"
	if base == "lhb" or Stock.IR_RAKES.has(choice): return "cbc"
	return "none"

static func mass(model: String) -> float:
	if MASS.has(model): return float(MASS[model]) * 1000.0
	if model.begins_with("wag"): return 123000.0
	match family(model):
		"icf": return 50000.0
		"lhb": return 46000.0
		"vb": return 52000.0
		"unit": return 55000.0
	return 50000.0

# --- Track quality by line (read-only from the track graph) ---------------------------

## The older branches (data/routes/kerala_coast/lines/<line>.json "stations" codes;
## tests/test_ride_profiles.gd holds these to the files). Edges are named after the
## station they start from.
const BRANCH_CODES := {
	"nilambur": ["VDKS", "VPZ", "KZC", "CQA", "AAM", "PKQ", "MLTR", "TUV", "TDPM", "VNB", "NIL"],
	"guruvayur": ["AMLR", "GUV"],
}
## Roughness multiplier of each older branch: Shoranur–Nilambur Road (85 km/h single
## line, lighter rail and older formation) and the Guruvayur branch (90 km/h).
const BRANCH_QUALITY := {"nilambur": 1.5, "guruvayur": 1.3}
static var _branch_of := {}

## How rough an edge's track is for the ride, 1 on main lines. Loops, sidings and yards
## are kept to lower standards than running lines; work sites are freshly disturbed;
## curve restrictions say nothing about the track itself.
static func quality(edge: Dictionary) -> float:
	if _branch_of.is_empty():
		for line in BRANCH_CODES:
			for code in BRANCH_CODES[line]: _branch_of[code] = line
	var id: String = edge.id
	var line_q := 1.0
	var cut := id.find("_")
	var code := id.substr(0, cut) if cut > 0 else id
	if _branch_of.has(code): line_q = BRANCH_QUALITY[_branch_of[code]]
	if edge.get("depot", false) or "_DEPOT_" in id or "_YARD_" in id or str(edge.get("kink_class", "")) == "yard": return maxf(line_q, 1.75)
	var restriction := str(edge.get("restriction", ""))
	if restriction.begins_with("works"): return maxf(line_q, 1.35)
	if restriction == "curve": return line_q
	var kmh: float = float(edge.get("base_limit", edge.speed_limit)) * 3.6
	var by_speed := 1.0 if kmh >= 105.0 else (1.08 if kmh >= 85.0 else (1.2 if kmh >= 60.0 else (1.35 if kmh >= 40.0 else 1.5)))
	return maxf(line_q, by_speed)

## The acceleration (m/s²) a curve's cant balances on this edge, for a curvature (1/m):
## Indian Railways sets cant for a speed below the limit (here 80% of it), at most
## 165 mm on 1750 mm between rail centres. Turnouts and roads of 50 km/h or less carry none.
static func cant_acceleration(edge: Dictionary, curvature: float) -> float:
	var limit: float = float(edge.get("base_limit", edge.speed_limit))
	if limit <= 50.0 / 3.6: return 0.0
	var v := .8 * limit
	return minf(9.81 * .165 / 1.75, v * v * absf(curvature))
