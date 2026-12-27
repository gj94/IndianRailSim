extends RefCounted
## The working cab of the WDP4D, desk and room, the same at both ends (docs/cabs/wdp4.md; the contract: docs/cabs/system.md).
## Model: tools/blender/build_cab_desk_wdp4d.py. The throttle, the reverser and the brake are the WDP4's.
const Wdp4 := preload("res://game/cab/wdp4.gd")
const X := Vector3(1, 0, 0)
const Z := Vector3(0, 0, 1)

const DESK := {
	model = "res://assets/models/cabs/wdp4d_desk.glb",
	wear = true,
	# Both ends: the rear cab, which is 15 cm shorter, is this box turned about.
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.6, 1.6, -10.62), to = Vector3(1.6, 4.2, -8.20)},
	eye = Vector3(-.755, 3.30, -9.46),
	desk_lamp = {at = Vector3(-.75, 3.28, -9.88), range = 1.3, energy = .25},
	cab_light = {at = Vector3(0, 3.98, -9.50), range = 3.2, energy = .85},
	notches = Wdp4.NOTCHES,
	parts = [
		Wdp4.THROTTLE, Wdp4.REVERSER, Wdp4.BRAKE,
		{node = "Button_horn", value = "horn", slide = Vector3(0, 0, -.005), time = .05},
		{node = "Handle_wiper", value = "wipers", axis = Z, map = [[0, 0.0], [3, -110.0]], time = .25},
	],
	lamps = [
		{node = "Lamp_alerter_1", value = "warn", colour = Color("ff9a2a"), energy = 1.6},
		{node = "Lamp_alerter_2", value = "warn", colour = Color("ff9a2a"), energy = 1.6},
	],
	glow = [
		{material = "wdp4ddesk_face_air_glow", value = "night", energy = .50},
		{material = "wdp4ddesk_needle_glow", value = "night", energy = .50},
		{material = "wdp4ddesk_red_glow", value = "night", energy = .50},
	],
	screens = [{node = "Screen_1", script = "res://game/cab/wdp4d_screen.gd", pixels = Vector2i(1024, 768), every = .2, bright = 1.0, dim = .32}],
	still = {
		"Needle_mr" = Wdp4.NOT_KNOWN, "Needle_er" = Wdp4.NOT_KNOWN, "Needle_bc1" = Wdp4.NOT_KNOWN, "Needle_bc2" = Wdp4.NOT_KNOWN,
		"Needle_fp" = Wdp4.NOT_KNOWN, "Needle_bp" = Wdp4.NOT_KNOWN, "Needle_feed" = Wdp4.NOT_KNOWN,
		"Handle_direct" = "the engine's own brake is not in the game: it stands released",
	},
}
