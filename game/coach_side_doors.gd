extends RefCounted
## How a coach's outside passenger doors move. Read by game/passenger_portals.gd.
## - ICF and LHB doors are hinged leaves that swing in, into the vestibule.
## - Vande Bharat doors are plug doors: they step out, then slide along the body
##   towards the middle of the car.
## - The gj94 stock has its doors drawn as part of the body. The door is cut out
##   of the body as a leaf of its own and swung in (coaches) or slid into the wall
##   (multiple units).
## The simulation's door amount runs 0 to 1 in three seconds; the leaves follow
## it eased, so they start and stop gently.
const SWING := deg_to_rad(86.0)
const PLUG := .045
const PLUG_PART := .25
const POCKET := ["ir_chn_dmc", "ir_chn_tc", "ir_chn_tl", "ir_emu_dmc", "ir_memu_dmc", "ir_demu_dpc"]
## Doorways drawn as part of the body, measured from the models: [half length,
## bottom, top] in carriage metres. Unit cars have two leaves that part.
const DOORWAYS := {
	"ir_memu_dmc": [.65, 1.24, 3.25], "ir_demu_dpc": [.60, 1.24, 3.25],
	"ir_emu_dmc": [.75, 1.21, 3.22], "ir_chn_dmc": [.625, 1.21, 3.16], "ir_chn_tc": [.625, 1.21, 3.16], "ir_chn_tl": [.625, 1.21, 3.16], "ir_ddeck": [.40, 1.12, 3.20]}
## The gj94 LHB-shell coaches and Amrit Bharat: 0.79 m by 1.85 m leaves.
const DOORWAY := [.40, 1.24, 3.11]
## Outside of the body side, in carriage x: the doorway cut and a baked leaf lie beyond it.
const SIDE_SKIN := 1.42

static func eased(amount: float) -> float:
	return smoothstep(0.0, 1.0, clampf(amount, 0.0, 1.0))

static func doorway(model: String) -> Array:
	return DOORWAYS.get(model, DOORWAY)

static func kind_for(model: String, authored_kind: String) -> String:
	if not authored_kind.is_empty():return authored_kind
	return "pocket" if model in POCKET else "swing"

## The leaf's movement from its rest pose, in the carriage's axes, about its hinge.
## leaf: {kind, side (+1 right/-1 left, carriage x), end (sign of the door's z),
## toward (sign of the leaf's run from its hinge along z), travel (m), and for a
## leaf sliding into the wall, dir (the sign it moves along z)}.
static func pose(leaf: Dictionary, amount: float) -> Transform3D:
	var e := eased(amount)
	match str(leaf.kind):
		"swing":
			# Inward is towards x = 0: the leaf's far edge must move to -side.
			return Transform3D(Basis(Vector3.UP, -float(leaf.side) * float(leaf.toward) * SWING * e), Vector3.ZERO)
		"slide":
			var plug := clampf(e / PLUG_PART, 0.0, 1.0)
			var run := clampf((e - PLUG_PART) / (1.0 - PLUG_PART), 0.0, 1.0)
			return Transform3D(Basis(), Vector3(float(leaf.side) * PLUG * plug, 0.0, -float(leaf.end) * float(leaf.travel) * run))
		"pocket":
			return Transform3D(Basis(), Vector3(0.0, 0.0, float(leaf.get("dir", -int(leaf.end))) * float(leaf.travel) * e))
	return Transform3D()

## Where the leaf's far edge is, in carriage x and z, at an amount. For tests.
static func far_edge(leaf: Dictionary, hinge: Vector3, amount: float) -> Vector3:
	var p := pose(leaf, amount)
	var length: float = float(leaf.travel) - .02
	return hinge + p.origin + p.basis * Vector3(0.0, 0.0, float(leaf.toward) * length)
