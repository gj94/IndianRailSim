extends RefCounted
## The working cab of the WAG-9 (docs/cabs/wag9.md; the contract: docs/cabs/system.md): the WAP7's desk, which
## the real one has, in a room of its own, walls, seats and all. What moves and what stands still is the WAP7's
## (game/cab/wap7.gd, where each is explained). Model: tools/blender/build_cab_desk_wag9.py.
const Wap7 := preload("res://game/cab/wap7.gd")

const DESK := {
	model = "res://assets/models/cabs/wag9_desk.glb",
	wear = true,
	eye = Vector3(-.70, 3.21, -8.33),
	desk_lamp = {at = Vector3(-.50, 3.09, -8.50), range = 1.3, energy = .25},
	# All that stood in the plain cab. Its shell, floor and glass stay the vehicle's: the outside is as it was.
	replaces = ["Machinery access door*", "Inner door *", "Control desk lower pedestal*", "Sloped desk top*", "Instrument vertical fascia*",
		"Gauge *", "Diagnostic *", "Switch chrome collar*", "Control switch cap*", "Control label*", "Controller *", "Seat *", "Driver foot pedal*",
		"Windscreen sunblind cassette*", "Sunblind fabric*", "Cab fan *", "Fan cage spoke*", "Cab ceiling light*", "Cab fire extinguisher*", "Fire extinguisher neck*"],
	parts = Wap7.DESK.parts,
	glow = [
		{material = "wag9desk_face_air_glow", value = "night", energy = .55},
		{material = "wag9desk_face_meter_glow", value = "night", energy = .55},
		{material = "wag9desk_face_speed_glow", value = "night", energy = .50},
		{material = "wag9desk_needle_glow", value = "night", energy = .55},
	],
	screens = [
		{node = "Screen_ddu", script = "res://game/cab/wag9_screen.gd", pixels = Vector2i(1024, 768), every = .2, bright = 1.15, dim = .85},
		{node = "Screen_speed_window", script = "res://game/cab/wap7_window.gd", pixels = Vector2i(232, 80), every = .2, bright = .9, dim = .5},
	],
	still = Wap7.DESK.still,
}
