extends RefCounted
## The working cab of the Chennai suburban EMU with direct-current motors (docs/cabs/chn_emu.md; the contract:
## docs/cabs/system.md): the whole room, desk and all. Model: tools/blender/build_cab_desk_chn_emu.py.
## In every part's own frame x is to the right in its panel, y up in it (on the desk: away from the driver) and z out
## of it. Each part is drawn at rest: needles on their zero, the controller OFF with its handle let go, the brake released.
const OUT_OF := Vector3(0, 0, 1)
const ACROSS := Vector3(1, 0, 0)
const STEPS := 3      # SHUNT, HALF, FULL
const NOT_KNOWN := "not in the game: it stands at its zero stop"
const DESK := {
	model = "res://assets/models/cabs/chn_emu_desk.glb",
	eye = Vector3(-.92, 2.70, -9.26),
	desk_lamp = {at = Vector3(-.72, 2.66, -9.62), range = 1.5, energy = .13},
	cab_light = {at = Vector3(0, 3.28, -9.35), range = 3.2, energy = .7},
	# The cab at rest with its desk, seats, cupboards and lamps; the coach's own walls and long floor only reach in and stay.
	room = {mesh = "Visual_PASSENGER_INTERIOR", from = Vector3(-1.80, 1.23, -10.45), to = Vector3(1.80, 3.90, -8.57)},
	notches = {steps = STEPS, time = .15},
	parts = [
		# The speed recorder on the left pillar, 0 to 120 over 240 degrees.
		{node = "Needle_speed", value = "speed_kmh", axis = OUT_OF, map = [[0, 0.0], [120, -240.0]], time = .25},
		# OFF, SHUNT, HALF, FULL: the order is known, 30 degrees for each is guessed.
		{node = "Handle_master", value = "notch", axis = OUT_OF, map = [[0, 0.0], [STEPS, 90.0]], time = .12},
		# The dead man's handle: held down while the train moves or power is asked for, else its spring lifts it.
		{node = "Handle_grip", value = "grip", axis = ACROSS, map = [[0, 0.0], [1, -30.0]], time = .15},
		{node = "Handle_reverser", value = "reverser", axis = OUT_OF, map = [[-1, 45.0], [0, 0.0], [1, -45.0]], time = .2},
		# RELEASE, FULL EP, LAP, AUTO, EMERGENCY, turned towards the driver. The order is known, the angles are guessed.
		{node = "Handle_brake", value = "brake_handle", axis = OUT_OF, map = [[0, 0.0], [1, 45.0], [2, 125.0]], time = .18},
		{node = "Handle_wiper", value = "wipers", axis = OUT_OF, map = [[0, 0.0], [3, -120.0]], time = .15},
		{node = "Switch_headlight", value = "headlight", axis = OUT_OF, map = [[0, 0.0], [2, -90.0]], time = .12},
		{node = "Switch_cab_light", value = "cab_lamp", axis = ACROSS, map = [[0, 0.0], [1, 40.0]], time = .08},
		# The horn is under the left foot.
		{node = "Button_horn", value = "horn", axis = ACROSS, map = [[0, 0.0], [1, -9.0]], time = .06},
	],
	lamps = [
		{node = "Lamp_ep", value = "brake_order", at = .02, colour = Color(.25, .95, .40), energy = 1.1},
	],
	glow = [
		{material = "chnemudesk_face_air_glow", value = "night", energy = .45},
		{material = "chnemudesk_face_speed_glow", value = "night", energy = .30},
		{material = "chnemudesk_needle_glow", value = "night", energy = .35},
		{material = "chnemudesk_lamp_glow", value = "cab_lamp", energy = 1.4},      # the glass of the ceiling lamps
	],
	still = {
		"Needle_mr" = NOT_KNOWN, "Needle_bp" = NOT_KNOWN, "Needle_bc" = NOT_KNOWN, "Needle_bc_guard" = NOT_KNOWN, "Needle_bp_guard" = NOT_KNOWN,
		"Needle_battery" = NOT_KNOWN, "Needle_line" = NOT_KNOWN, "Needle_motor" = NOT_KNOWN,
	},
}
