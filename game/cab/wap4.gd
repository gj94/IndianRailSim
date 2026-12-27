extends RefCounted
## The working cab of the WAP4, desk and room (docs/cabs/wap4.md; the contract: docs/cabs/system.md).
## Model: tools/blender/build_cab_desk_wap4.py. Boards lie tilted: every part turns about its own axes,
## x right along its board, y up it, z out of it.
const X := Vector3(1, 0, 0)
const Z := Vector3(0, 0, 1)
const KEY := .09
const NOT_KNOWN := "not in the game: it stands at its zero stop"

const DESK := {
	model = "res://assets/models/cabs/wap4_desk.glb",
	wear = true,
	# The vehicle's cabs and machine room are one object: what stands in this place is taken out at rest.
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.6, 1.73, -8.7), to = Vector3(1.6, 4.1, -6.93)},
	eye = Vector3(-.66, 3.30, -7.60),
	desk_lamp = {at = Vector3(-.62, 3.22, -7.98), range = 1.3, energy = .25},
	# The real lamp hangs at the ceiling behind the driver.
	cab_light = {at = Vector3(0, 3.74, -7.45), range = 3.2, energy = .85},
	# A tap changer: 32 steps, all of them run in 11 to 13 seconds.
	notches = {steps = 32, time = .4},
	parts = [
		# 0 at eight o'clock, 180 at four: 1.33 degrees for each km/h.
		{node = "Needle_speed", value = "speed_kmh", axis = Z, map = [[0, 120.0], [180, -120.0]], time = .25},
		# (No node may end in "wheel": Godot would make a car's wheel of it.) It does not stand at the notch: 0, then to the driver's left -, N and +.
		{node = "Handle_notch", value = "notch_handle", axis = Z, map = [[0, 0.0], [1, -35.0], [2, -80.0], [3, -120.0]], time = .22},
		# At 0 it points right; forward is away from the driver.
		{node = "Handle_reverser", value = "reverser", axis = Z, map = [[-1, -40.0], [0, 0.0], [1, 40.0]], time = .25},
		# Drawn in Running. Anticlockwise to apply: first application, full service, emergency.
		{node = "Handle_a9", value = "brake_handle", axis = Z, map = [[0, 0.0], [.02, 26.0], [1, 96.0], [2, 117.0]], time = .22},
		{node = "Handle_horn", value = "horn", axis = X, map = [[0, 0.0], [1, 9.0]], time = .06},
		{node = "Handle_zpt", value = "panto", axis = Z, map = [[0, 0.0], [1, -45.0]], time = .25},
		{node = "Handle_wiper", value = "wipers", axis = Z, map = [[0, 0.0], [3, 75.0]], time = .25},
		{node = "Switch_zlc", value = "cab_lamp", axis = X, map = [[0, -22.0], [1, 22.0]], time = KEY},
		{node = "Switch_blprf", value = "headlight", axis = X, map = [[0, -14.0], [1, 14.0]], time = KEY},
		{node = "Switch_blprd", value = "headlight", axis = X, map = [[0, -14.0], [1, 14.0], [2, -14.0]], time = KEY},
	],
	lamps = [
		# Tap changer: lit while it stands at 0. Braking: lit while the reverser stands at 0.
		{node = "Lamp_lsgr", value = "notch", at = 0.0, only = true, colour = Color("35e06a"), energy = 1.5},
		{node = "Lamp_lsb", value = "reverser", at = 0.0, only = true, colour = Color("ffc53a"), energy = 1.5},
	],
	glow = [
		{material = "wap4desk_face_air_glow", value = "night", energy = .50},
		{material = "wap4desk_face_meter_glow", value = "night", energy = .55},
		{material = "wap4desk_face_speed_glow", value = "night", energy = .50},
		{material = "wap4desk_face_labels_glow", value = "night", energy = .90},
		{material = "wap4desk_needle_glow", value = "night", energy = .50},
		{material = "wap4desk_lamp_glow", value = "cab_lamp", energy = .9},
	],
	screens = [
		{node = "Screen_notch", script = "res://game/cab/wap4_notch.gd", pixels = Vector2i(336, 192), every = .1, bright = 1.3, dim = .7},
		{node = "Screen_text", script = "res://game/cab/wap4_text.gd", pixels = Vector2i(416, 128), every = .2, bright = .9, dim = .5},
		{node = "Screen_speed_window", script = "res://game/cab/wap7_window.gd", pixels = Vector2i(264, 80), every = .2, bright = .9, dim = .5},
	],
	still = {
		"Needle_bp" = NOT_KNOWN, "Needle_ar" = NOT_KNOWN, "Needle_pr" = NOT_KNOWN, "Needle_bc" = NOT_KNOWN,
		"Needle_mr" = NOT_KNOWN, "Needle_fp" = NOT_KNOWN, "Needle_flow" = NOT_KNOWN, "Needle_flow_mark" = "set by hand",
		"Needle_am" = NOT_KNOWN, "Needle_um1" = NOT_KNOWN, "Needle_um2" = NOT_KNOWN, "Needle_ua_line" = NOT_KNOWN, "Needle_ua_aux" = NOT_KNOWN,
	},
}
