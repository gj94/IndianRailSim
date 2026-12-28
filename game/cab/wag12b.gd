extends RefCounted
## The working cab of the WAG-12B (docs/cabs/wag12b.md; the contract: docs/cabs/system.md), one at the outer end of
## each section. Model: tools/blender/build_cab_desk_wag12b.py, the desk and the whole room.
const X := Vector3(1, 0, 0)
const Z := Vector3(0, 0, 1)
const NOT_KNOWN := "not in the game: it stands at its zero stop"

const DESK := {
	model = "res://assets/models/cabs/wag12b_desk.glb",
	wear = true,
	eye = Vector3(-.69, 3.00, -7.80),
	desk_lamp = {at = Vector3(-.55, 2.98, -8.02), range = 1.35, energy = .25},
	cab_light = {at = Vector3(0, 3.60, -7.35), range = 3.2, energy = .85},
	# All that stood in the plain cab. Floor, ceiling and the wall behind stay under the new ones, as do the posts
	# beside the windows, which belong to the body.
	replaces = ["Analog_gauge_*", "Gauge_*", "Cab_fan_*", "Cab_central_window_pillar*", "Cab_ceiling_lamp*", "Cab_extinguisher*", "Extinguisher_*",
		"Cab_machine_door*", "Rear_door_jamb*", "Cab_pillar_vents*", "Cab_rear_lockers*", "Control_lever_*", "Crew_*", "Seat_*", "Desk_*", "Display_*", "Driver_pedals*",
		"Instrument_fascia*", "Pushbutton*", "Rotary_*", "Sunblind_rolls*", "Section_cab_label*", "HVAC_cab_vent_*", "Floor_antislip_ribs*"],
	parts = [
		# Away from the driver for power: 116 mm along the scale from 0 to 100 %, the pivot 110 mm below the table.
		{node = "Handle_power", value = "power_order", axis = X, map = [[0, 0.0], [1, -46.5]], time = .18},
		# Towards the driver to apply: least service, full service, emergency. The game has one brake: the locomotive's own stands still.
		{node = "Handle_brake", value = "brake_handle", axis = X, map = [[0, 0.0], [.02, 10.3], [1, 28.6], [2, 38.0]], time = .20},
		{node = "Handle_reverser", value = "reverser", axis = X, map = [[-1, 13.0], [0, 0.0], [1, -13.0]], time = .20},
		{node = "Button_horn", value = "horn", slide = Vector3(0, 0, -.0035), time = .05},
		# From the mark OFF on: dim, full. OFF, ON. OFF, now and then, slow, fast.
		{node = "Switch_headlight", value = "headlight", axis = Z, map = [[0, 0.0], [2, -100.0]], time = .08},
		{node = "Switch_cab_light", value = "cab_lamp", axis = Z, map = [[0, 0.0], [1, -70.0]], time = .08},
		{node = "Switch_wiper", value = "wipers", axis = Z, map = [[0, 0.0], [3, -150.0]], time = .10},
	],
	lamps = [
		{node = "Lamp_emergency", value = "emergency", colour = Color("ff2a1c"), energy = 1.2},
		{node = "Lamp_brake", value = "brake", at = .02, colour = Color("ffa21c"), energy = 1.0},
		{node = "Lamp_panto", value = "panto", at = 1.0, colour = Color("2ce05c"), energy = .9},
	],
	glow = [
		{material = "wag12bdesk_face_air_glow", value = "night", energy = .55},
		{material = "wag12bdesk_needle_glow", value = "night", energy = .55},
	],
	screens = [
		{node = "Screen_drive", script = "res://game/cab/wag12b_drive.gd", pixels = Vector2i(1024, 768), every = .2, bright = 1.1, dim = .6},
		{node = "Screen_loco", script = "res://game/cab/wag12b_loco.gd", pixels = Vector2i(1024, 768), every = .3, bright = 1.1, dim = .6},
	],
	still = {
		"Needle_mr" = "main reservoir pressure: " + NOT_KNOWN,
		"Needle_bc" = "brake cylinder pressure (only the share of the full brake is known): " + NOT_KNOWN,
		"Needle_bp" = "brake pipe pressure: " + NOT_KNOWN,
		"Needle_fp" = "feed pipe pressure: " + NOT_KNOWN,
		"Needle_bp_assistant" = "brake pipe pressure: " + NOT_KNOWN,
	},
}
