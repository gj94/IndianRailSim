extends RefCounted
## The working cab of the WDM-3A: desk and room (docs/cabs/wdm3.md; the contract: docs/cabs/system.md). The WDM-3D's
## (game/cab/wdm3d.gd) shares its parts.
## Models: tools/blender/build_cab_desk_wdm3.py. One cab with two speedometers and two grips; the 3D's shell is
## higher and stands 25 cm further forward. Boards lie tilted: every part turns about its own axes, x right along
## its board, y up it, z out of it; on the desk's top y is ahead and z up.
const X := Vector3(1, 0, 0)
const Z := Vector3(0, 0, 1)
const NOT_KNOWN := "not in the game: it stands at its zero stop"
const NOTCHES := 8

const PARTS := [
	# 0 at eight o'clock, 160 at four: 1.5 degrees for each km/h.
	{node = "Needle_speed", value = "speed_kmh", axis = Z, map = [[0, 120.0], [160, -120.0]], time = .25},
	# The load meter has zones and no figures: per cent of the greatest pull at a stand, from the left end of the
	# green to the top of the red. No amperes are claimed.
	{node = "Needle_load", value = "pull", axis = Z, map = [[0, 45.0], [1, -40.0]], time = .45},
	# Drawn towards the driver, notch by notch; upright at idle. The far half of the slot is the dynamic brake,
	# which the game does not have.
	{node = "Handle_throttle", value = "notch", axis = X, map = [[0, 0.0], [NOTCHES, 32.0]], time = .10},
	# Forward: away from the driver. Its level lever points to the right at OFF.
	{node = "Handle_reverser", value = "reverser", axis = Z, map = [[-1, -35.0], [0, 0.0], [1, 35.0]], time = .25},
	# Towards the driver released, away from the driver applied; the emergency at the far end.
	{node = "Handle_a9", value = "brake_handle", axis = X, map = [[0, 0.0], [.02, -10.0], [1, -40.0], [2, -52.0]], time = .22},
	{node = "Button_horn", value = "horn", slide = Vector3(0, 0, -.004), time = .05},
	# OFF at half past seven; clockwise: dim rear, DIM FRONT, bright rear, BRIGHT FRONT, dim and bright both.
	{node = "Switch_headlamp", value = "headlight", axis = Z, map = [[0, 0.0], [1, -90.0], [2, -180.0]], time = .12},
]
const STILL := {
	"Needle_afi" = NOT_KNOWN, "Needle_fp" = NOT_KNOWN, "Needle_bp" = NOT_KNOWN, "Needle_mr" = NOT_KNOWN,
	"Needle_bc" = NOT_KNOWN,      # brake cylinders: the game has an effort, no pressure
	"Handle_sa9" = "the locomotive's own brake: the game has one brake for the whole train",
}

const DESK := {
	model = "res://assets/models/cabs/wdm3a_desk.glb",
	eye = Vector3(-1.17, 3.30, -5.16),
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.5, 1.6, -6.2), to = Vector3(1.5, 4.1, -3.86)},
	cab_light = {at = Vector3(0, 3.86, -4.98), range = 3.0, energy = .85},
	desk_lamp = {at = Vector3(-.98, 3.42, -5.42), range = 1.2, energy = .22},
	notches = {steps = NOTCHES, time = .12},
	parts = PARTS,
	glow = [
		{material = "wdm3adesk_face_air_glow", value = "night", energy = .50},
		{material = "wdm3adesk_face_speed_glow", value = "night", energy = .50},
		{material = "wdm3adesk_needle_glow", value = "night", energy = .12},
	],
	screens = [{node = "Screen_speed", script = "res://game/cab/wdm3_window.gd", pixels = Vector2i(172, 64), every = .25, bright = .9, dim = .5}],
	still = STILL,
}
