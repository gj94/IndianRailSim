extends RefCounted
## The locomotives' outside shapes for the rain water on their bodies (game/train_body_profiles.gd
## explains the keys; game/train_body_water.gd draws them). Measured from the models as the game
## dresses them (the train water lab's tools/measure_side_map.gd and near-orthographic pictures
## from the bench, 8 Dec 2026). Model frame: rail top y = 0, length along z, the -z end leads.
##
## A box-cab electric is one straight side from the cab doors to the cab doors, its louvres and
## filter grilles left bare (water runs into a louvre, it does not hang across the opening), and a
## cab front at each end, each its own strip: at speed the leading front takes the rain and the
## air runs its water up the windscreens and round the corners, while the trailing one is in the
## lee. Louvres and grilles are the standard `holes` ([z0, z1, y0, y1, side]). Water on a cab front runs down to the top of the buffer beam and splashes there.

## A cab front catches more of a storm's slanting rain than a side does (the lab's upright side
## takes 0.22 of it): visible runs down the windscreens at a stand ([[rain, catch], ...], as `side_catch`).
const FRONT_CATCH := [[0.25, 0.35], [0.75, 0.6], [1.0, 0.8]]

## WAP-7 (and WAG-9, the same body): the side is flat at 1.585 m from the solebar's lower edge
## (1.30 m over the rail) to 3.50 m, then rounds into the roof by 3.84 m; full width over z ±9.0
## at 3 m (the cab corners round in beyond). Cab fronts at 9.52 m
## from the middle, upright to 2.45 m, raked back to 9.17 m at 3.55 m; the buffer beam's top
## at 1.30 m in front of them.
const WAP7_FRONT := {section = [[1.40, 9.53], [2.45, 9.52], [3.00, 9.38], [3.45, 9.27], [3.55, 9.15], [3.65, 9.03], [3.74, 8.88]],
	z0 = -1.25, z1 = 1.25, ground = 1.30, turn = 90.0, tiles = 1, share = 0.45, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, behind = 4.0}
const WAP7 := {section = [[1.30, 1.545], [1.38, 1.580], [3.50, 1.585], [3.57, 1.550], [3.63, 1.490], [3.70, 1.420], [3.77, 1.350], [3.84, 1.270]],
	z0 = -9.0, z1 = 9.0, ground = -0.19, share = 0.8, roof_bunch = 0.5, behind = 4.0,
	# Louvres (open side -x, the platform side +x turned end for end): the small one beside the
	# cab, a tall narrow one and a wide one.
	holes = [[-6.97, -5.95, 2.80, 3.40, -1], [-4.20, -3.50, 2.24, 3.62, -1], [4.01, 5.59, 2.24, 3.62, -1],
		[5.95, 6.97, 2.80, 3.40, 1], [3.50, 4.20, 2.24, 3.62, 1], [-5.59, -4.01, 2.24, 3.62, 1]],
	parts = [WAP7_FRONT]}

## WAG-9: the WAP-7's body in another livery, its sides 4 cm narrower; two louvres, each the
## same on both sides.
const WAG9_FRONT := {section = [[1.40, 9.76], [1.50, 9.64], [1.70, 9.62], [2.30, 9.53], [2.60, 9.47], [3.00, 9.38], [3.60, 9.23], [3.75, 9.05]],
	z0 = -1.25, z1 = 1.25, ground = 1.22, turn = 90.0, tiles = 1, share = 0.3, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, behind = 4.0}
const WAG9 := {section = [[1.30, 1.520], [1.48, 1.555], [1.56, 1.545], [3.62, 1.545], [3.70, 1.500], [3.76, 1.440], [3.82, 1.360], [3.88, 1.280]],
	z0 = -9.1, z1 = 9.1, ground = -0.19, share = 0.8, roof_bunch = 0.5, behind = 4.0,
	holes = [[-4.68, -3.96, 2.58, 3.69, 0], [3.96, 4.68, 2.58, 3.69, 0]],
	parts = [WAG9_FRONT]}

## WAP-4: a flat side (1.54 m) from the skirt's lower edge at 1.0 m, ten louvres under the
## machine-room windows (the same on both sides), a flat cab front at each end.
const WAP4_FRONT := {section = [[1.30, 8.77], [2.60, 8.76], [3.00, 8.68], [3.50, 8.59], [3.70, 8.53], [3.80, 8.45]],
	z0 = -1.25, z1 = 1.25, ground = 1.22, turn = 90.0, tiles = 1, share = 0.3, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, behind = 4.0}
const WAP4 := {section = [[1.00, 1.520], [1.10, 1.540], [3.55, 1.540], [3.65, 1.520], [3.74, 1.460], [3.82, 1.380], [3.90, 1.300]],
	z0 = -8.5, z1 = 8.5, ground = -0.19, share = 0.8, roof_bunch = 0.5, behind = 4.0,
	holes = [[-5.62, -4.96, 2.46, 3.11, 0], [-4.47, -3.80, 2.46, 3.11, 0], [-3.27, -2.62, 2.46, 3.11, 0],
		[-2.09, -1.42, 2.46, 3.11, 0], [-0.90, -0.25, 2.46, 3.11, 0], [0.26, 0.91, 2.46, 3.11, 0],
		[1.45, 2.10, 2.46, 3.11, 0], [2.63, 3.29, 2.46, 3.11, 0], [3.81, 4.47, 2.46, 3.11, 0],
		[4.98, 5.65, 2.46, 3.11, 0]],
	parts = [WAP4_FRONT]}

## WAP-5 (the game's ir_wap5 has a cab at each end): fluted sides at 1.565 m from 1.15 m up,
## two louvres; the cab fronts raked back above the windscreens' foot.
const WAP5_FRONT := {section = [[1.30, 8.44], [2.50, 8.44], [2.80, 8.30], [3.00, 8.22], [3.30, 8.09], [3.50, 8.01], [3.70, 7.84], [3.80, 7.72]],
	z0 = -1.22, z1 = 1.22, ground = 1.22, turn = 90.0, tiles = 1, share = 0.3, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, behind = 4.0}
const WAP5 := {section = [[1.15, 1.565], [3.60, 1.565], [3.70, 1.520], [3.78, 1.450], [3.86, 1.360]],
	z0 = -8.0, z1 = 8.0, ground = -0.19, share = 0.8, roof_bunch = 0.5, behind = 4.0,
	holes = [[-4.72, -3.78, 2.57, 3.48, 0], [3.78, 4.72, 2.57, 3.48, 0]],
	parts = [WAP5_FRONT]}

## The gj94 WAP-5 (ab2_wap5): one cab, its rounded nose leaning back from 2.4 m (water runs down
## the windscreens to the nose's crown and falls from there); a flat rear end; one louvre.
const AB2_WAP5_FRONT := {section = [[2.40, 9.39], [2.60, 9.23], [3.00, 8.98], [3.40, 8.64], [3.70, 8.45], [3.80, 8.37]],
	z0 = -1.05, z1 = 1.05, ground = 1.30, turn = 90.0, tiles = 1, share = 0.3, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, sides = [1.0], behind = 4.0}
const AB2_WAP5 := {section = [[1.00, 1.530], [1.15, 1.560], [3.70, 1.565], [3.80, 1.510], [3.86, 1.440], [3.92, 1.360]],
	z0 = -8.25, z1 = 8.4, ground = -0.19, share = 0.8, roof_bunch = 0.5, behind = 4.0,
	# (One louvre a side, not opposite each other: the open side's near the rear, the platform side's mid-body.)
	holes = [[4.57, 5.21, 2.45, 3.52, -1], [1.78, 2.52, 2.55, 3.72, 1]],
	parts = [AB2_WAP5_FRONT]}

## WAG-12B (each section): one cab at -z, its nose raked gently; a tall louvre behind the cab.
const WAG12B_FRONT := {section = [[1.40, 9.07], [2.50, 9.01], [3.00, 8.90], [3.50, 8.77], [3.80, 8.67]],
	z0 = -1.22, z1 = 1.22, ground = 1.25, turn = 90.0, tiles = 1, share = 0.3, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, sides = [1.0], behind = 4.0}
const WAG12B := {section = [[1.30, 1.550], [1.60, 1.550], [1.68, 1.530], [3.72, 1.530], [3.78, 1.450], [3.84, 1.350]],
	z0 = -8.6, z1 = 8.9, ground = -0.19, share = 0.8, roof_bunch = 0.5, behind = 4.0,
	holes = [[-4.55, -3.13, 1.66, 3.49, 0]],
	parts = [WAG12B_FRONT]}

## The hood diesels (WDM-3A, WDM-3D): a cab the full width of the walkway, and a narrow long
## hood behind it and short hood in front, each its own strip. A hood strip runs from the
## walkway's edge (the solebar's lower edge, where the water falls from) up the solebar, in
## across the walkway (level: water stands and creeps there) and up the hood side to its top:
## what runs down the hood doors crosses the walkway and leaves by its edge.
const WDM3A_SHORT := {section = [[1.30, 1.45], [1.58, 1.45], [1.59, 1.34], [1.60, 1.23], [1.61, 1.12], [1.62, 1.00], [3.55, 1.00], [3.65, 0.95], [3.72, 0.88]],
	z0 = -7.45, z1 = -6.30, ground = -0.19, tiles = 1, share = 0.08, behind = 4.0}
const WDM3A_CAB := {section = [[1.30, 1.45], [3.80, 1.45], [3.88, 1.38], [3.95, 1.28]],
	z0 = -6.15, z1 = -3.85, ground = -0.19, tiles = 1, share = 0.17, roof_bunch = 0.5, behind = 4.0}
## A hood's end faces (the short hood's nose and the long hood's end): upright, the hood's width,
## from the walkway up; their water runs down on to the walkway's end platform.
const WDM3A_END := {section = [[1.62, 7.58], [3.70, 7.58], [3.76, 7.50]],
	z0 = -0.92, z1 = 0.92, ground = 1.58, turn = 90.0, tiles = 1, share = 0.08, open_ends = true, apart = true, behind = 4.0}
const WDM3D_END := {section = [[1.62, 8.28], [3.85, 8.28], [3.92, 8.20]],
	z0 = -0.98, z1 = 0.98, ground = 1.58, turn = 90.0, tiles = 1, share = 0.08, open_ends = true, apart = true, behind = 4.0}
const WDM3A := {section = [[1.30, 1.45], [1.58, 1.45], [1.59, 1.34], [1.60, 1.23], [1.61, 1.12], [1.62, 1.01], [3.62, 1.00], [3.70, 0.96], [3.76, 0.88]],
	z0 = -3.7, z1 = 7.2, tiles = 3, ground = -0.19, share = 0.55, behind = 4.0,
	# The radiator at the long hood's end and the louvres in its doors.
	holes = [[5.05, 7.60, 1.70, 3.80, 0], [-3.70, -3.00, 2.95, 3.50, 0], [-1.55, -0.85, 2.95, 3.50, 0],
		[0.64, 1.33, 2.95, 3.50, 0], [2.81, 3.50, 2.95, 3.50, 0]],
	parts = [WDM3A_SHORT, WDM3A_CAB, WDM3A_END]}
const WDM3D_SHORT := {section = [[1.30, 1.48], [1.58, 1.48], [1.59, 1.37], [1.60, 1.27], [1.61, 1.16], [1.62, 1.06], [3.65, 1.06], [3.74, 1.00], [3.80, 0.92]],
	z0 = -8.2, z1 = -6.55, ground = -0.19, tiles = 1, share = 0.08, behind = 4.0,
	holes = [[-7.98, -7.48, 2.16, 2.99, 0], [-7.01, -6.54, 2.16, 2.99, 0], [-8.30, -6.38, 3.23, 3.80, 0]]}
const WDM3D_CAB := {section = [[1.30, 1.48], [3.85, 1.48], [3.93, 1.40], [4.00, 1.30]],
	z0 = -6.45, z1 = -4.30, ground = -0.19, tiles = 1, share = 0.17, roof_bunch = 0.5, behind = 4.0}
const WDM3D := {section = [[1.30, 1.48], [1.58, 1.48], [1.59, 1.37], [1.60, 1.27], [1.61, 1.16], [1.62, 1.06], [3.70, 1.06], [3.78, 1.00], [3.84, 0.92]],
	z0 = -4.15, z1 = 7.35, tiles = 3, ground = -0.19, share = 0.55, behind = 4.0,
	# The dark grille along the long hood's top behind the cab, and the radiator at its end.
	holes = [[-4.05, -1.65, 2.92, 3.90, 0], [5.42, 7.60, 2.04, 3.95, 0]],
	parts = [WDM3D_SHORT, WDM3D_CAB, WDM3D_END]}

## The EMD diesels (WDP-4, WDP-4B, WDP-4D): a cab beside a walkway, then one long body the
## hood's width (1.16 m): the dynamic-brake section, the long hood and the radiator section,
## whose housings are wider at the top (drops on the hood under them are hidden by them, as
## water there is). Their grilles bare. Hood strips run from the walkway's edge as the WDM-3's.
const WDP4_HOOD_SECTION := [[1.30, 1.57], [1.58, 1.57], [1.59, 1.47], [1.60, 1.37], [1.61, 1.26], [1.62, 1.16], [3.62, 1.16], [3.70, 1.10], [3.76, 1.00]]
## The WDP-4/4B nose: a low short hood (its top a level step at 2.9 m), the windscreens raked
## back above it; the radiator end flat.
const WDP4_FRONT := {section = [[1.62, 9.63], [2.85, 9.63], [2.86, 9.40], [2.88, 9.10], [2.90, 8.73], [3.30, 8.56], [3.90, 8.33], [4.00, 8.25]],
	z0 = -1.25, z1 = 1.25, ground = 1.58, turn = 90.0, tiles = 1, share = 0.22, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, sides = [1.0], behind = 4.0}
const WDP4_BACK := {section = [[1.62, 9.28], [4.00, 9.28], [4.08, 9.18]],
	z0 = -0.95, z1 = 0.95, ground = 1.58, turn = 90.0, tiles = 1, share = 0.08, open_ends = true, apart = true, sides = [-1.0], behind = 4.0}
## The WDP-4/4B short nose ahead of the cab: a low hood 1.26 m out, its top at 2.75 m, beside the
## walkway; its sides drain across the walkway to its edge as the hood's.
const WDP4_NOSE := {section = [[1.30, 1.57], [1.58, 1.57], [1.59, 1.50], [1.60, 1.43], [1.61, 1.35], [1.62, 1.26], [2.70, 1.26], [2.75, 1.20]],
	z0 = -9.4, z1 = -8.75, ground = -0.19, tiles = 1, share = 0.05, behind = 4.0}
const WDP4_CAB := {section = [[1.30, 1.57], [1.58, 1.57], [1.60, 1.53], [1.62, 1.49], [4.00, 1.49], [4.08, 1.42], [4.14, 1.32]],
	z0 = -8.65, z1 = -6.62, ground = -0.19, tiles = 1, share = 0.15, roof_bunch = 0.5, behind = 4.0}
const WDP4 := {section = WDP4_HOOD_SECTION, z0 = -6.5, z1 = 9.15, tiles = 4, ground = -0.19, share = 0.6, behind = 4.0,
	holes = [[-6.42, -4.02, 2.04, 3.17, 0], [5.85, 9.25, 3.20, 3.98, 0]],
	parts = [WDP4_CAB, WDP4_NOSE, WDP4_FRONT, WDP4_BACK]}
## WDP-4B: the same body with the wider cab (as wide as the walkway).
const WDP4B_CAB := {section = [[1.30, 1.56], [4.00, 1.56], [4.08, 1.48], [4.14, 1.38]],
	z0 = -8.65, z1 = -6.62, ground = -0.19, tiles = 1, share = 0.15, roof_bunch = 0.5, behind = 4.0}
const WDP4B := {section = WDP4_HOOD_SECTION, z0 = -6.5, z1 = 9.15, tiles = 4, ground = -0.19, share = 0.6, behind = 4.0,
	holes = [[-6.36, -3.98, 2.04, 3.22, 0], [6.03, 9.25, 3.20, 3.98, 0]],
	parts = [WDP4B_CAB, WDP4_NOSE, WDP4_FRONT, WDP4_BACK]}
## WDP-4D: a cab at each end, both noses short and upright to 2.95 m, raked back above.
const WDP4D_FRONT := {section = [[1.62, 10.60], [2.95, 10.60], [3.20, 10.48], [3.60, 10.31], [3.85, 10.22], [4.00, 10.15]],
	z0 = -1.30, z1 = 1.30, ground = 1.58, turn = 90.0, tiles = 1, share = 0.18, side_catch = FRONT_CATCH, head_on = 0.45, spread = 0.35, open_ends = true, apart = true, behind = 4.0}
const WDP4D_CAB := {section = [[1.30, 1.56], [4.00, 1.54], [4.08, 1.46], [4.14, 1.36]],
	z0 = -9.75, z1 = -8.2, ground = -0.19, tiles = 1, share = 0.1, roof_bunch = 0.5, behind = 4.0}
const WDP4D_CAB_REAR := {section = [[1.30, 1.56], [4.00, 1.54], [4.08, 1.46], [4.14, 1.36]],
	z0 = 8.33, z1 = 10.45, ground = -0.19, tiles = 1, share = 0.1, roof_bunch = 0.5, behind = 4.0}
const WDP4D := {section = WDP4_HOOD_SECTION, z0 = -8.1, z1 = 8.25, tiles = 4, ground = -0.19, share = 0.6, behind = 4.0,
	holes = [[-8.05, -5.70, 2.04, 3.10, 0], [5.05, 8.30, 3.20, 3.98, 0]],
	parts = [WDP4D_CAB, WDP4D_CAB_REAR, WDP4D_FRONT]}
