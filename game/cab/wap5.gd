extends RefCounted
## The working cab of the WAP5 (docs/cabs/wap5.md; the contract: docs/cabs/system.md): the WAP7's desk, which
## the real one has word for word, in a room of its own, walls, seats and all.
## Model: tools/blender/build_cab_desk_wap5.py. The brake is the turning A9, as on 30003: how the handles
## of the newer two-handle unit move was not found.
const X := Vector3(1, 0, 0)
const Z := Vector3(0, 0, 1)
const SWITCH := .10
const LSDJ := Color("ff3018")      # lit
const LSVW := Color("ffa21c")
const NOT_KNOWN := "not in the game: it stands at its zero stop"

const DESK := {
	model = "res://assets/models/cabs/wap5_desk.glb",
	wear = true,
	eye = Vector3(-.62, 3.16, -7.44),
	desk_lamp = {at = Vector3(-.50, 3.04, -7.56), range = 1.3, energy = .25},
	# The whole room of the front cab, its back wall with it.
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.56, 1.70, -8.45), to = Vector3(1.56, 3.96, -5.97)},
	parts = [
		# (As in game/cab/wap7.gd, where each is explained.) 0 at eight o'clock, 180 at four: 1.33 degrees for each km/h.
		{node = "Needle_speed", value = "speed_kmh", axis = Z, map = [[0, 120.0], [180, -120.0]], time = .25},
		# Per cent of the greatest pull at a stand; 40 mm from 0 to 100. The game has one pull for both bogies.
		{node = "Needle_bogie_1", value = "pull", slide = Vector3(0, .040, 0), time = .45},
		{node = "Needle_bogie_2", value = "pull", slide = Vector3(0, .040, 0), time = .50},
		# Pushed away from the driver for power. On the train brake it stays at 0.
		{node = "Handle_throttle", value = "power_order", axis = X, map = [[0, 0.0], [1, -25.4]], time = .18},
		# Forward: the long end swings away from the driver, the mark on the right to F.
		{node = "Handle_reverser", value = "reverser", axis = Z, map = [[-1, 35.0], [0, 0.0], [1, -35.0]], time = .25},
		# Drawn in Running. Anticlockwise to apply: Initial, Full service, Emergency.
		{node = "Handle_a9", value = "brake_handle", axis = Z, map = [[0, 0.0], [.02, 26.0], [1, 96.0], [2, 117.0]], time = .22},
		# Away from the driver: lettered HT, the high tone, on a sister class.
		{node = "Handle_horn", value = "horn", axis = X, map = [[0, 0.0], [1, -14.0]], time = .06},
		{node = "Switch_zlc", value = "cab_lamp", axis = X, map = [[0, -22.0], [1, 22.0]], time = SWITCH},
		# The light of the dials is switched on as it gets dark.
		{node = "Switch_zli", value = "night", axis = X, map = [[.05, -22.0], [.10, 22.0]], time = SWITCH},
		{node = "Switch_blpr", value = "headlight", axis = X, map = [[0, 0.0], [1, 22.0]], time = SWITCH},
		{node = "Switch_zprd", value = "headlight", axis = X, map = [[1, 22.0], [2, -22.0]], time = SWITCH},
	],
	glow = [
		{material = "wap5desk_face_air_glow", value = "night", energy = .55},
		{material = "wap5desk_face_meter_glow", value = "night", energy = .55},
		{material = "wap5desk_face_speed_glow", value = "night", energy = .50},
		{material = "wap5desk_needle_glow", value = "night", energy = .55},
	],
	screens = [
		{node = "Screen_ddu", script = "res://game/cab/wap5_screen.gd", pixels = Vector2i(1024, 768), every = .2, bright = 1.15, dim = .85},
		{node = "Screen_speed_window", script = "res://game/cab/wap7_window.gd", pixels = Vector2i(232, 80), every = .2, bright = .9, dim = .5},
	],
	# Ready, should they be wanted: {node = "Lamp_lsdj", value = ..., colour = LSDJ, energy = .8} and the same for Lamp_lsvw in `lamps`.
	still = {
		"Lamp_lsdj" = "the main breaker is not in the game", "Lamp_lsvw" = "there is no vigilance device in the game",
		"Needle_bc_1" = NOT_KNOWN, "Needle_bc_2" = NOT_KNOWN,     # brake cylinders: the game has an effort, no pressure
		"Needle_mr" = NOT_KNOWN, "Needle_fp" = NOT_KNOWN, "Needle_bp" = NOT_KNOWN,
		"Needle_flow" = NOT_KNOWN, "Needle_flow_mark" = "set by hand", "Needle_parking" = NOT_KNOWN,
		"Needle_line_volts" = NOT_KNOWN, "Needle_battery" = NOT_KNOWN,
	},
}
