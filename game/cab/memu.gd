extends RefCounted
## The working cab of the three-phase MEMU's driving motor coach (docs/cabs/memu.md; the contract:
## docs/cabs/system.md): the whole room, desk and all. Model: tools/blender/build_cab_desk_memu.py.
## In every part's own frame x is to the right in its panel, y up in it (on the desk: away from the
## driver) and z out of it. Each part is drawn at rest: needles on their zero, switches at OFF.
const OUT_OF := Vector3(0, 0, 1)
const ACROSS := Vector3(1, 0, 0)
const CLICK := .08
const NOT_KNOWN := "not in the game: it stands at its zero stop"
const DESK := {
	model = "res://assets/models/cabs/memu_desk.glb",
	eye = Vector3(-.70, 2.57, -9.42),
	desk_lamp = {at = Vector3(-.72, 2.62, -9.86), range = 1.3, energy = .13},
	cab_light = {at = Vector3(0, 3.33, -9.52), range = 3.2, energy = .7},
	# The old cab with its rear wall, lamp and the seats that stood through it; the coach's own long floor only reaches in and stays.
	room = {mesh = "Visual_PASSENGER_INTERIOR", from = Vector3(-1.62, 1.20, -10.70), to = Vector3(1.62, 3.90, -8.55)},
	parts = [
		# White dial, 0 to 160 over 240 degrees.
		{node = "Needle_speed", value = "speed_kmh", axis = OUT_OF, map = [[0, 0.0], [160, -240.0]], time = .25},
		# Away from the driver DRIVING, near BRAKING, last EB. The angles are guessed.
		{node = "Handle_master", value = "handle", axis = ACROSS, map = [[-2, 45.0], [-1, 35.0], [0, 0.0], [1, -28.0]], time = .16},
		# The dead man's device: the grip is held turned 25 degrees clockwise while the train runs.
		{node = "Handle_grip", value = "grip", axis = OUT_OF, map = [[0, 0.0], [1, -25.0]], time = .2},
		{node = "Handle_reverser", value = "reverser", axis = OUT_OF, map = [[-1, -45.0], [0, 0.0], [1, 45.0]], time = .2},
		{node = "Button_horn", value = "horn", slide = Vector3(0, 0, -.004), time = .05},
		{node = "Switch_cab_light", value = "cab_lamp", axis = OUT_OF, map = [[0, 0.0], [1, -90.0]], time = CLICK},
		# On the panel OFF, BR, DIM; the view counts off, dim, full.
		{node = "Switch_headlight", value = "headlight", axis = OUT_OF, map = [[0, 0.0], [1, -64.0], [2, -32.0]], time = CLICK},
		{node = "Switch_wiper", value = "wipers", axis = OUT_OF, map = [[0, 0.0], [1, -90.0]], time = CLICK},
		# LOW, PARK, HIGH: low for now and then and for slow.
		{node = "Switch_wiper_speed", value = "wipers", axis = OUT_OF, map = [[0, 0.0], [1, 32.0], [2, 32.0], [3, -32.0]], time = CLICK},
	],
	lamps = [
		{node = "Lamp_emr_brake", value = "emergency", colour = Color("ff2415"), energy = .9},
		# At a stand the train holds itself with .8 kg/cm2 in its cylinders: the lamp burns then too.
		{node = "Lamp_brake", value = "holding", colour = Color("ff2415"), energy = .9},
	],
	glow = [
		{material = "memudesk_face_air_glow", value = "night", energy = .45},
		{material = "memudesk_face_speed_glow", value = "night", energy = .30},
		{material = "memudesk_needle_glow", value = "night", energy = .35},
		{material = "memudesk_lamp_glow", value = "cab_lamp", energy = 1.4},      # the glass of the two ceiling lamps
	],
	screens = [{node = "Screen_display", script = "res://game/cab/memu_screen.gd", pixels = Vector2i(1024, 768), every = .2, bright = 1.05, dim = .5}],
	still = {
		"Lamp_panto" = "it burns only in the rescue mode (RDM), which the game does not have",
		"Needle_mr" = NOT_KNOWN, "Needle_bp" = NOT_KNOWN, "Needle_bc" = NOT_KNOWN, "Needle_pb" = NOT_KNOWN, "Needle_bp_guard" = NOT_KNOWN,
		"Handle_brake" = "the driver brakes with the T-handle; the steel handle, the train's air brake by itself, stays in RELEASE",
	},
}
