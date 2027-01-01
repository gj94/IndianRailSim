extends RefCounted
## The outside shape of each vehicle family for the water drawn on it (game/train_body_water.gd):
## where the body shell's lower edge is (the lip the water falls from), the side's cross-section
## from there up and round the shoulder of the roof, and how far along the car the straight
## side runs. In the model's frame: rail top y = 0, length along z, the cab or leading end at
## -z. Measured from the models (the train water lab's tools/measure_profile.gd, 8 Dec 2026).
##   section: [[height over rail, half-width], ...] from the lip upwards
##   z0, z1: the straight of the side (short of the rounded ends and of a sloping nose)
##   ground: the ballast under the lip, metres over the rail
##   holes (optional, default none): where the side is open, so no water is drawn there, as
##     [[z0, z1, y0, y1, side], ...]: z0 < z1 along the car and y0 < y1 heights over the rail
##     top (metres, the model's frame as above), side +1 the +x side, -1 the -x side, 0 both.
##     A box per opening that is OPEN as the model is dressed: an open doorway, a grille or
##     louvre, an open window, a gangway opening. Not glass, not a closed door (water runs on
##     those). The view (game/train_body_water.gd, the two shaders) draws no drop inside a box,
##     no run below one (water reaching a hole's top edge leaves the body there), and less
##     water falling from the lip under a box that reaches within 30 cm of the lip. Up to
##     Profiles.MAX_HOLES boxes; a box may overrun the straight of the side (z0, z1).
##   doors (optional, default none): the doorways, in the same form as holes; each is a hole
##     only while its side's doors stand open (train_body_water.gd set_doors_open(side, open)).
##   glass (optional, default none): window glass lying `glass_in` metres in from the section, as
##     [[z0, z1, y0, y1, side], ...] like holes: a drop whose middle is on a pane is drawn on the
##     glass (and as over glass). Up to 48 panes. A pane deeper or shallower than the rest takes
##     its own depth as a sixth number ([z0, z1, y0, y1, side, metres in]).
##   lips (optional, default none): [[z0, z1, height, half-width], ...] where the water leaves the
##     body lower or higher than the section's lip (the footsteps under a door): the falling
##     water starts there. Up to 8.
##   rails (optional, default none): [[z0, z1, height, half-width], ...] drip rails over doorways:
##     no run goes on below one over the doorway, and the lip water near its ends lets go from
##     the rail's ends instead. Up to 8.
const Lhb := preload("res://game/train_body_lhb.gd")
## The multiple units and the Vande Bharat's nose: game/train_body_units.gd (how they were
## measured, and its further keys: roof_share, strip, front).
const MEMU := preload("res://game/train_body_units.gd").MEMU
const DEMU := preload("res://game/train_body_units.gd").DEMU
const EMU := preload("res://game/train_body_units.gd").EMU
const CHENNAI_MOTOR := preload("res://game/train_body_units.gd").CHENNAI_MOTOR
const CHENNAI_TRAILER := preload("res://game/train_body_units.gd").CHENNAI_TRAILER
const VB_NOSE := preload("res://game/train_body_units.gd").VB_NOSE
const MAX_HOLES := 24
const SHAPES := {
	"vb_tc_cc": {section = [[1.18, 1.632], [1.30, 1.640], [3.30, 1.640], [3.40, 1.565], [3.50, 1.491], [3.60, 1.370], [3.70, 1.245]], z0 = -11.3, z1 = 11.3, ground = -0.19,
		doors = [[-11.22, -10.23, 1.30, 3.22, 0], [10.23, 11.22, 1.30, 3.22, 0]]},
	"vb_dtc": {section = [[1.18, 1.632], [1.30, 1.640], [3.30, 1.640], [3.40, 1.565], [3.50, 1.491], [3.60, 1.370], [3.70, 1.245]], z0 = -8.4, z1 = 11.3, ground = -0.19,
		doors = [[-4.53, -3.54, 1.30, 3.22, 0], [10.26, 11.24, 1.30, 3.22, 0]], front = VB_NOSE},
	# The multiple units (game/train_body_units.gd).
	"ir_memu_dmc": MEMU,
	"ir_demu_dpc": DEMU,
	"ir_emu_dmc": EMU,
	"ir_chn_dmc": CHENNAI_MOTOR,
	"ir_chn_tc": CHENNAI_TRAILER,
	"ir_chn_tl": CHENNAI_TRAILER,
	# ICF coaches (all seven share the shell, measured 8 Dec 2026 with tools/measure_icf.gd): the
	# sole bar (1.01-1.26 m, its lower edge the lip), the side sheet turning under from 1.553 m out
	# at 1.28 m to upright at 1.97 m, upright to the rain gutter at 3.38 m (its lip 1.643 m out).
	# The strip ends under the gutter: the roof's water goes to the corner spouts
	# (game/train_body_spouts.gd).
	#   gutter: {y, x} the gutter's lip; spouts: [[x, y, z], ...] where it pours, on each side
	#   holes (icf_sl, gs, 2s): the 18 open windows (bars and shutters, no glass), 0.60 m wide at a
	#     pitch of 0.84 m from z -7.44, 2.02-2.75 m up; doors: the two doorways each side.
	#   lips: the door footsteps' lowest tread (0.44 m up, 1.75 m out): the water there leaves
	#     from it.
	#   side_catch: [[rain, catch], ...] the rain the upright side takes directly (the lab's 0.22
	#     elsewhere): a monsoon storm does not fall plumb, and under a gutter that is the side's water
	#   hoods: open windows have a head that throws the water from above off on to the sill
	"icf_2a": {section = [[1.01, 1.503], [1.15, 1.540], [1.26, 1.541], [1.28, 1.553], [1.97, 1.622], [3.37, 1.622]], z0 = -10.6, z1 = 10.6, ground = -0.19,
		side_catch = [[0.25, 0.3], [0.75, 0.75], [1.0, 1.0]],
		gutter = {y = 3.385, x = 1.643}, spouts = [[1.652, 3.37, -10.45], [1.652, 3.37, 10.45]],
		doors = [[-9.56, -8.66, 1.30, 3.23, 0], [8.66, 9.56, 1.30, 3.23, 0]],
		lips = [[-9.46, -8.76, 0.44, 1.75], [8.76, 9.46, 0.44, 1.75]]},
	"icf_sl": {section = [[1.01, 1.503], [1.15, 1.540], [1.26, 1.541], [1.28, 1.553], [1.97, 1.622], [3.37, 1.622]], z0 = -10.6, z1 = 10.6, ground = -0.19,
		side_catch = [[0.25, 0.3], [0.75, 0.75], [1.0, 1.0]],
		gutter = {y = 3.385, x = 1.643}, spouts = [[1.652, 3.37, -10.45], [1.652, 3.37, 10.45]],
		doors = [[-9.56, -8.66, 1.30, 3.23, 0], [8.66, 9.56, 1.30, 3.23, 0]],
		lips = [[-9.46, -8.76, 0.44, 1.75], [8.76, 9.46, 0.44, 1.75]], hoods = true,
		holes = [[-7.44, -6.84, 2.02, 2.75, 0], [-6.60, -6.00, 2.02, 2.75, 0], [-5.76, -5.16, 2.02, 2.75, 0], [-4.92, -4.32, 2.02, 2.75, 0], [-4.08, -3.48, 2.02, 2.75, 0], [-3.24, -2.64, 2.02, 2.75, 0], [-2.40, -1.80, 2.02, 2.75, 0], [-1.56, -0.96, 2.02, 2.75, 0], [-0.72, -0.12, 2.02, 2.75, 0], [0.12, 0.72, 2.02, 2.75, 0], [0.96, 1.56, 2.02, 2.75, 0], [1.80, 2.40, 2.02, 2.75, 0], [2.64, 3.24, 2.02, 2.75, 0], [3.48, 4.08, 2.02, 2.75, 0], [4.32, 4.92, 2.02, 2.75, 0], [5.16, 5.76, 2.02, 2.75, 0], [6.00, 6.60, 2.02, 2.75, 0], [6.84, 7.44, 2.02, 2.75, 0]]},
	# Amrit Bharat (ab2_*, measured 8 Dec 2026 with tools/measure_icf.gd): an LHB-type 24 m shell,
	# not the ICF's. The skirt's lower edge 1.15 m up turning under to upright 1.62 m at 1.32 m, the
	# roof's curve from 3.28 m; only a narrow rain strip at the cantrail (3.30 m), so the roof's water
	# comes over the shoulder as on a Vande Bharat. Open barred windows (glass above 2.55 m only):
	# holes 2.12-2.54 m up; doors at both ends of each side.
	"ab2_sl": {section = [[1.15, 1.520], [1.23, 1.593], [1.32, 1.620], [3.28, 1.620], [3.39, 1.617], [3.48, 1.612], [3.54, 1.603], [3.60, 1.587], [3.66, 1.562], [3.72, 1.526], [3.78, 1.472], [3.84, 1.396], [3.90, 1.285]], z0 = -11.45, z1 = 11.45, ground = -0.19,
		doors = [[-11.34, -10.46, 1.17, 3.25, 0], [10.46, 11.34, 1.17, 3.25, 0]],
		holes = [[-8.34, -7.32, 2.12, 2.54, 0], [-6.60, -5.58, 2.12, 2.54, 0], [-4.86, -3.84, 2.12, 2.54, 0], [-3.12, -2.12, 2.12, 2.54, 0], [-1.38, -0.36, 2.12, 2.54, 0], [0.36, 1.38, 2.12, 2.54, 0], [2.10, 3.12, 2.12, 2.54, 0], [3.84, 4.86, 2.12, 2.54, 0], [5.58, 6.60, 2.12, 2.54, 0], [7.32, 8.34, 2.12, 2.54, 0]]},
	"ab2_slrd": {section = [[1.15, 1.520], [1.23, 1.593], [1.32, 1.620], [3.28, 1.620], [3.39, 1.617], [3.48, 1.612], [3.54, 1.603], [3.60, 1.587], [3.66, 1.562], [3.72, 1.526], [3.78, 1.472], [3.84, 1.396], [3.90, 1.285]], z0 = -11.45, z1 = 11.45, ground = -0.19,
		doors = [[-11.42, -10.36, 1.17, 3.25, 0], [10.46, 11.34, 1.17, 3.25, 0]],
		holes = [[-7.96, -6.94, 2.12, 2.54, 0], [8.80, 9.58, 2.12, 2.54, 0]]},
	# LHB coaches (game/train_body_lhb.gd: one shell for every class, measured by ray from the fixtures).
	"lhb_3a": {section = Lhb.SHELL, z0 = -11.7, z1 = 11.7, ground = -0.19, holes = Lhb.AC_ROOF_WELLS, lips = Lhb.END_STEPS, doors = Lhb.END_DOORS, rails = Lhb.END_RAILS, glass = Lhb.GLASS_3A, glass_in = 0.014},
	"lhb_1a": {section = Lhb.SHELL, z0 = -11.7, z1 = 11.7, ground = -0.19, holes = Lhb.AC_ROOF_WELLS, lips = Lhb.END_STEPS, doors = Lhb.END_DOORS, rails = Lhb.END_RAILS, glass = Lhb.GLASS_1A, glass_in = 0.014},
	"lhb_2a": {section = Lhb.SHELL, z0 = -11.7, z1 = 11.7, ground = -0.19, holes = Lhb.AC_ROOF_WELLS, lips = Lhb.END_STEPS, doors = Lhb.END_DOORS, rails = Lhb.END_RAILS, glass = Lhb.GLASS_2A, glass_in = 0.014},
	"lhb_cc": {section = Lhb.SHELL, z0 = -11.7, z1 = 11.7, ground = -0.19, holes = Lhb.AC_ROOF_WELLS, lips = Lhb.END_STEPS, doors = Lhb.END_DOORS, rails = Lhb.END_RAILS, glass = Lhb.GLASS_CC, glass_in = 0.014},
	"lhb_sl": {section = Lhb.SHELL, z0 = -11.7, z1 = 11.7, ground = -0.19, holes = Lhb.SL_WINDOWS, lips = Lhb.END_STEPS, doors = Lhb.END_DOORS, rails = Lhb.END_RAILS, glass = Lhb.GLASS_SL, glass_in = 0.023},
	"lhb_gs": {section = Lhb.SHELL, z0 = -11.7, z1 = 11.7, ground = -0.19, holes = Lhb.GS_WINDOWS, lips = Lhb.GS_STEPS, doors = Lhb.GS_DOORS, rails = Lhb.GS_RAILS, glass = Lhb.GLASS_GS, glass_in = 0.023},
	"lhb_2s": {section = Lhb.SHELL, z0 = -11.7, z1 = 11.7, ground = -0.19, holes = Lhb.S2_WINDOWS, lips = Lhb.END_STEPS, doors = Lhb.END_DOORS, rails = Lhb.END_RAILS, glass = Lhb.GLASS_2S, glass_in = 0.023},
	"ir_tejas_cc": {section = Lhb.GJ94_SHELL, z0 = -11.45, z1 = 11.45, ground = -0.19, lips = Lhb.GJ94_STEPS, doors = Lhb.GJ94_DOORS, rails = Lhb.GJ94_RAILS, glass = Lhb.GLASS_TEJAS, glass_in = 0.014},
	"ir_humsafar_3a": {section = Lhb.GJ94_SHELL, z0 = -11.45, z1 = 11.45, ground = -0.19, lips = Lhb.GJ94_STEPS, doors = Lhb.GJ94_DOORS, rails = Lhb.GJ94_RAILS, glass = Lhb.GLASS_HUMSAFAR, glass_in = 0.014},
	"ir_garibrath_3a": {section = Lhb.GJ94_SHELL, z0 = -11.45, z1 = 11.45, ground = -0.19, lips = Lhb.GJ94_STEPS, doors = Lhb.GJ94_DOORS, rails = Lhb.GJ94_RAILS, glass = Lhb.GLASS_GARIBRATH, glass_in = 0.014},
	"ir_pantry": {section = Lhb.GJ94_SHELL, z0 = -11.45, z1 = 11.45, ground = -0.19, lips = Lhb.GJ94_STEPS, doors = Lhb.GJ94_DOORS, rails = Lhb.GJ94_RAILS, glass = Lhb.GLASS_PANTRY, glass_in = 0.014},
	"ir_antyodaya_gs": {section = Lhb.GJ94_SHELL, z0 = -11.45, z1 = 11.45, ground = -0.19, holes = Lhb.ANTYODAYA_WINDOWS, lips = Lhb.GJ94_STEPS, doors = Lhb.GJ94_DOORS, rails = Lhb.GJ94_RAILS, glass = Lhb.GLASS_ANTYODAYA, glass_in = 0.034},
	"ir_eog": {section = Lhb.GJ94_SHELL, z0 = -11.45, z1 = 11.45, ground = -0.19, holes = Lhb.EOG_OPENINGS, lips = Lhb.GJ94_STEPS, doors = Lhb.GJ94_DOORS, rails = Lhb.GJ94_RAILS, glass = Lhb.GLASS_EOG, glass_in = 0.02},
	"ir_vistadome": {section = Lhb.VISTADOME_SHELL, z0 = -11.45, z1 = 11.45, ground = -0.19, lips = Lhb.VISTADOME_STEPS, doors = Lhb.VISTADOME_DOORS, rails = Lhb.VISTADOME_RAILS, glass = Lhb.GLASS_VISTADOME, glass_in = 0.013},
	"ir_ddeck": {section = Lhb.DDECK_SHELL, z0 = -11.75, z1 = 11.75, ground = -0.19, holes = Lhb.DDECK_HOLES, lips = Lhb.DDECK_LIPS, doors = Lhb.DDECK_DOORS, rails = Lhb.DDECK_RAILS, glass = Lhb.GLASS_DDECK, glass_in = 0.012},
	# Locomotives: game/train_body_loco_shapes.gd (their sides, cab fronts, grilles and hoods).
	"wap7": Locos.WAP7,
	"wag9": Locos.WAG9,
	"ir_wap4": Locos.WAP4,
	"ir_wap5": Locos.WAP5,
	"ab2_wap5": Locos.AB2_WAP5,
	"wag12b_a": Locos.WAG12B,
	"ir_wdm3a": Locos.WDM3A,
	"ir_wdm3d": Locos.WDM3D,
	"ir_wdp4": Locos.WDP4,
	"ir_wdp4b": Locos.WDP4B,
	"ir_wdp4d": Locos.WDP4D}
## A model's own entry, else its family's.
const FAMILIES := {"vb_": "vb_tc_cc",
	"icf_": "icf_2a", "icf_gs": "icf_sl", "icf_2s": "icf_sl",
	"lhb_": "lhb_3a",
	"ir_humsafar_": "ir_tejas_cc", "ir_garibrath_": "ir_tejas_cc", "ir_pantry": "ir_tejas_cc",
	"ab2_gs": "ab2_sl",
	"wag12b_": "wag12b_a"}
const Locos := preload("res://game/train_body_loco_shapes.gd")

## The shape for a model, or {} when none is measured. Adds what the simulation and the view
## work from: `height` (the strip's height along the surface), `lean` ([[height along the
## surface, lean from upright in radians], ...]) and `points` ([[height along the surface,
## Vector2(half-width, height over rail), outward normal as Vector2], ...]).
static func of(model: String) -> Dictionary:
	var key := model
	if not SHAPES.has(key):
		key = ""
		for prefix: String in FAMILIES:
			if model.begins_with(prefix): key = FAMILIES[prefix]
	if key == "": return {}
	return build(SHAPES[key])

## A shape entry made ready for the water (what `of` returns). Extra keys an entry may have
## (all optional; without them a car is drawn as before):
##   parts: further strips of the same vehicle, each an entry of its own (a cab front, the
##     narrower hood of a diesel beside its cab); game/train_body_water.gd gives each its own node
##   turn: degrees about the vertical: 90 lays the strip across a cab front (its z is then the
##     model's x, its half-width the front's distance from the middle; the far side is the other end)
##   sides: [1.0, -1.0] by default; [1.0] or [-1.0] for one side (one cab front) only
##   tiles: how many times the strip is drawn along the side (4)
##   share: the strip's drops against the quality's budget (1)
##   head_on: the share of the air meeting a cab front that runs up it (0: none)
##   spread: the share that runs out round the front's corners (0)
##   roof_bunch: the share of the roof's water that comes over the edge at a few places (0)
##   behind: a drop with nothing behind it nearer than this (m) is not drawn (seen edge-on, beside the body)
##   open_ends: a drop leaving the strip's ends is gone (it does not come in at the other)
##   apart: (a part) each of its sides is a strip of its own, with its own water (the two cab
##     fronts: the leading one takes the rain, the trailing one is in the lee)
static func build(entry: Dictionary) -> Dictionary:
	return _measured(entry.duplicate())

## A cab front or nose as a strip of its own (`front` in a model's entry; the view draws it once,
## turned to face ahead), or {} when the model has none. Its section is [[height over rail, how
## far ahead of the model's origin (-z)], ...] up the centre line; `plan` ([[height, half-width,
## how far the face falls back at that half-width], ...]) shapes it across the car.
static func front_of(model: String) -> Dictionary:
	var shape := of(model)
	if shape.is_empty() or not shape.has("front"): return {}
	var front: Dictionary = (shape.front as Dictionary).duplicate()
	var section := []
	var plan := []
	for row: Array in front.rows:
		section.append([row[0], -float(row[1])])
		plan.append([row[0], row[2], row[3]])
	front.section = section
	front.plan = plan
	# (Shorter tracks behind running drops: on a front they are short-lived, driven about by the air.)
	if not front.has("tail"): front.tail = 0.5
	return _measured(front)

## How far a front's face falls back from its centre line `across` metres to the side, at height
## `y` over the rail (the plan is a parabola: flat in the middle, round at the corners); -1 beyond
## the face's edge at that height.
static func recede(shape: Dictionary, y: float, across: float) -> float:
	var plan: Array = shape.plan
	var half: float = plan[-1][1]
	var back: float = plan[-1][2]
	if y <= float(plan[0][0]):
		half = plan[0][1]; back = plan[0][2]
	else:
		for k in plan.size() - 1:
			if y <= float(plan[k + 1][0]):
				var t := (y - float(plan[k][0])) / maxf(float(plan[k + 1][0]) - float(plan[k][0]), 0.0001)
				half = lerpf(float(plan[k][1]), float(plan[k + 1][1]), t)
				back = lerpf(float(plan[k][2]), float(plan[k + 1][2]), t)
				break
	var a := absf(across) / maxf(half, 0.01)
	if a > 1.0: return -1.0
	return back * a * a

static func _measured(shape: Dictionary) -> Dictionary:
	var section: Array = shape.section
	var s := 0.0
	var lean := []
	var points := []
	for i in section.size():
		var here := Vector2(section[i][1], section[i][0])
		var a := Vector2(section[maxi(i - 1, 0)][1], section[maxi(i - 1, 0)][0])
		var b := Vector2(section[mini(i + 1, section.size() - 1)][1], section[mini(i + 1, section.size() - 1)][0])
		if i > 0: s += here.distance_to(a)
		var along := (b - a).normalized()
		lean.append([s, atan2(-along.x, along.y)])
		points.append([s, here, Vector2(along.y, -along.x)])
	shape.height = s
	shape.lean = lean
	shape.points = points
	shape.fall = float(section[0][0]) - float(shape.ground)
	if not shape.has("holes"): shape.holes = []
	return shape

## Is (z, y) on a side (+1 the +x side, -1 the -x side) inside one of the shape's holes?
static func in_hole(shape: Dictionary, z: float, y: float, side: float) -> bool:
	for h: Array in shape.get("holes", []):
		if float(h[4]) != 0.0 and signf(float(h[4])) != signf(side): continue
		if z >= float(h[0]) and z <= float(h[1]) and y >= float(h[2]) and y <= float(h[3]): return true
	return false

## The holes as the shaders take them: [boxes (z0, z1, y0, y1) as PackedVector4Array, sides
## as PackedFloat32Array], each MAX_HOLES long, and how many there are. `open_sides`: the sides
## (+1, -1) whose doors stand open; their doorways count as holes.
static func hole_uniforms(shape: Dictionary, open_sides: Array = []) -> Array:
	var boxes := PackedVector4Array()
	var sides := PackedFloat32Array()
	boxes.resize(MAX_HOLES); sides.resize(MAX_HOLES)
	var holes: Array = (shape.get("holes", []) as Array).duplicate()
	for d: Array in shape.get("doors", []):
		for s: float in open_sides:
			if float(d[4]) == 0.0 or signf(float(d[4])) == signf(s):
				holes.append([d[0], d[1], d[2], d[3], s])
	var count := mini(holes.size(), MAX_HOLES)
	for i in count:
		var h: Array = holes[i]
		boxes[i] = Vector4(float(h[0]), float(h[1]), float(h[2]), float(h[3]))
		sides[i] = float(h[4])
	return [boxes, sides, count]

## Where the surface is at a height along it: [Vector2(half-width, height over rail), normal].
static func at(shape: Dictionary, s: float) -> Array:
	var points: Array = shape.points
	for k in points.size() - 1:
		if s <= float(points[k + 1][0]):
			var t := clampf((s - float(points[k][0])) / maxf(float(points[k + 1][0]) - float(points[k][0]), 0.0001), 0.0, 1.0)
			return [(points[k][1] as Vector2).lerp(points[k + 1][1], t), ((points[k][2] as Vector2).lerp(points[k + 1][2], t)).normalized()]
	return [points[-1][1], points[-1][2]]

## A shape's further strips (its entry's `parts`), each made ready as `build` does.
static func parts_of(shape: Dictionary) -> Array:
	var out := []
	for part: Dictionary in shape.get("parts", []):
		if part.get("apart", false):
			for side: float in part.get("sides", [1.0, -1.0]):
				var one := part.duplicate()
				one.sides = [side]
				out.append(build(one))
		else: out.append(build(part))
	return out
