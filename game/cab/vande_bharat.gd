extends RefCounted
## The working driver's desk of the Vande Bharat driving car (docs/cabs/vande-bharat.md): the 2022/23 set
## with the Medha desk. The model is made by tools/blender/build_cab_desk_vande_bharat.py; the two ends of
## the train are the same vehicle. In every part's own frame x is to the right in its panel, y up in it
## (on the table: away from the driver) and z out of it.
const OUT_OF := Vector3(0, 0, 1)
const ACROSS := Vector3(1, 0, 0)
const DESK := {
	model = "res://assets/models/cabs/vande_bharat_desk.glb",
	replaces = [
		"VB02_CAB_side_controls_1", "VB02_CAB_side_controls_-1", "VB02_CAB_TCMS_interface", "VB02_CAB_TCAS_reserved_bay",
		"VB02_CAB_speed_instrument", "VB02_CAB_annunciators", "VB02_CAB_secondary_display", "VB02_CAB_CCTV_interface",
		"VB02_CAB_pressure_instruments_-1", "VB02_CAB_pressure_instruments_1", "VB02_CAB_master_controller",
		"VB02_CAB_automatic_brake_controller", "VB02_CAB_independent_brake_controller", "VB02_CAB_direction_selector",
		"VB02_CAB_gooseneck_microphones", "VB02_CAB_desk_pushbuttons", "VB02_CAB_emergency_controls", "VB02_CAB_communications",
		"VB02_CAB_lower_equipment_cabinet", "VB02_CAB_desktop removable panel*", "VB02_CAB_sculpted horseshoe desktop",
	],
	parts = [
		# 0 to 200 km/h over 240 degrees; at rest it lies on the 0.
		{node = "Needle_speed", value = "speed_kmh", axis = OUT_OF, map = [[0, 0.0], [200, -240.0]], time = .18},
		# The one handle: away from the driver 11 to 45 degrees of power, near 11 to 36 of brake, 45 the emergency.
		{node = "Handle_master", value = "handle", axis = ACROSS, map = [[-2, 45.0], [-1, 36.0], [-.01, 11.0], [0, 0.0], [.01, -11.0], [1, -45.0]], time = .14},
		# Its square end points at the marks: far for forward.
		{node = "Handle_reverser", value = "reverser", axis = OUT_OF, map = [[-1, -27.0], [0, 0.0], [1, 27.0]], time = .15},
		# The key is on in the cab that drives.
		{node = "Switch_key", value = "reverser", axis = OUT_OF, map = [[-1, -90.0], [0, 0.0], [1, -90.0]], time = .15},
		{node = "Button_horn_high", value = "horn", slide = Vector3(0, 0, -.0035), time = .05},
		{node = "Button_horn_low", value = "horn", slide = Vector3(0, 0, -.0035), time = .05},
		{node = "Switch_cab_light", value = "cab_lamp", axis = OUT_OF, map = [[0, 0.0], [1, -90.0]], time = .08},
		# On the switch: off, bright, dim. The view counts off, dim, full.
		{node = "Switch_headlight", value = "headlight", axis = OUT_OF, map = [[0, 0.0], [1, -90.0], [2, -45.0]], time = .08},
		# Off at the top, then clockwise: now and then, slow, fast.
		{node = "Switch_wiper", value = "wipers", axis = OUT_OF, map = [[0, 0.0], [3, -270.0]], time = .1},
	],
	lamps = [
		{node = "Lamp_emr_brake", value = "emergency", colour = Color("f01808"), energy = .75},
		{node = "Lamp_brake", value = "brake", at = .02, colour = Color("f01808"), energy = .75},
		{node = "Lamp_door_open", value = "doors_closed", at = 0.0, only = true, colour = Color("f01808"), energy = .75},
		{node = "Lamp_doors_closed", value = "doors_closed", at = 1.0, colour = Color("06c038"), energy = .7},
		{node = "Lamp_panto", value = "panto", at = 1.0, colour = Color("0a5cf0"), energy = .9},
	],
	glow = [{material = "vbdesk_dial_glow", value = "night", energy = .35}],
	screens = [{node = "Screen_train", script = "res://game/cab/vande_bharat_screen.gd", pixels = Vector2i(1024, 768), every = .2, bright = 1.0, dim = .6}],
	still = {
		"Needle_mr" = "main reservoir pressure is not simulated",
		"Needle_bp" = "brake pipe pressure is not simulated",
		"Needle_bc" = "brake cylinder pressure is not simulated (only the share of the full brake)",
		"Needle_ar" = "auxiliary reservoir pressure is not simulated",
		"Needle_bp_assistant" = "brake pipe pressure is not simulated",
		"Needle_volts" = "the battery is not simulated",
		"Handle_brake_controller" = "the hand brake valve is the back-up; the game brakes with the one handle",
	},
}
