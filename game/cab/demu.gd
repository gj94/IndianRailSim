extends RefCounted
## The working cab of the diesel-electric multiple unit's power car (docs/cabs/demu.md; the contract:
## docs/cabs/system.md): the whole room, desk and all. Model: tools/blender/build_cab_desk_demu.py.
## In every part's own frame x is to the right in its panel, y up in it (on the desk: away from the
## driver) and z out of it. Each part is drawn at rest: needles on their zero, the throttle at idle.
const OUT_OF := Vector3(0, 0, 1)
const ACROSS := Vector3(1, 0, 0)
const NOTCHES := 8
const NOT_KNOWN := "not in the game: it stands at its zero stop"
const DESK := {
	model = "res://assets/models/cabs/demu_desk.glb",
	eye = Vector3(-.70, 2.57, -9.42),
	desk_lamp = {at = Vector3(-.72, 2.62, -9.86), range = 1.3, energy = .13},
	cab_light = {at = Vector3(0, 3.33, -9.52), range = 3.2, energy = .7},
	# The old cab with its rear wall, lamp and seats; the car's own long floor only reaches in and stays.
	room = {mesh = "Visual_PASSENGER_INTERIOR", from = Vector3(-1.62, 1.20, -10.70), to = Vector3(1.62, 3.90, -8.55)},
	notches = {steps = NOTCHES, time = .12},
	parts = [
		# Speed indicator at the right, 0 to 160 over 248 degrees.
		{node = "Needle_speed", value = "speed_kmh", axis = OUT_OF, map = [[0, 0.0], [160, -248.0]], time = .25},
		# Idle leans away from the driver, notch 8 towards them, 7 degrees each (guessed).
		{node = "Handle_throttle", value = "notch", axis = ACROSS, map = [[0, 0.0], [NOTCHES, 56.0]], time = .10},
		# RELEASE, EP, LAP, AUTO, EMERGENCY, turned towards the driver. The order is known, the angles are guessed but for RELEASE.
		{node = "Handle_brake", value = "brake_handle", axis = OUT_OF, map = [[0, 0.0], [1, 45.0], [2, 125.0]], time = .18},
		{node = "Handle_reverser", value = "reverser", axis = OUT_OF, map = [[-1, -45.0], [0, 0.0], [1, 45.0]], time = .2},
		# P, O, W: from O to W.
		{node = "Switch_wiper", value = "wipers", axis = OUT_OF, map = [[0, 0.0], [1, 35.0]], time = .12},
		{node = "Switch_wiper_speed", value = "wipers", axis = OUT_OF, map = [[0, 0.0], [1, 0.0], [2, -120.0], [3, -240.0]], time = .12},
	],
	glow = [
		{material = "demudesk_face_air_glow", value = "night", energy = .45},
		{material = "demudesk_face_speed_glow", value = "night", energy = .30},
		{material = "demudesk_needle_glow", value = "night", energy = .35},
		{material = "demudesk_lamp_glow", value = "cab_lamp", energy = 1.4},      # the glass of the ceiling lamps
	],
	screens = [
		{node = "Screen_left", script = "res://game/cab/demu_screen.gd", pixels = Vector2i(1024, 768), every = .2, bright = 1.05, dim = .5},
		{node = "Screen_right", script = "res://game/cab/demu_table.gd", pixels = Vector2i(1024, 768), every = .5, bright = 1.05, dim = .5},
	],
	still = {
		"Needle_mr" = NOT_KNOWN, "Needle_bp" = NOT_KNOWN, "Needle_bc" = NOT_KNOWN, "Needle_pb" = NOT_KNOWN, "Needle_bc_guard" = NOT_KNOWN,
	},
}
