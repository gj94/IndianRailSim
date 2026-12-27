extends RefCounted
## The working cab of the WDP4B: the WDP4's desk (game/cab/wdp4.gd) in a wider room, the speed in lit figures.
const Wdp4 := preload("res://game/cab/wdp4.gd")

const DESK := {
	model = "res://assets/models/cabs/wdp4b_desk.glb",
	wear = true,
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.6, 1.6, -8.75), to = Vector3(1.6, 4.2, -6.55)},
	eye = Vector3(-.755, 3.30, -7.60),
	desk_lamp = {at = Vector3(-.755, 3.30, -8.02), range = 1.3, energy = .25},
	cab_light = Wdp4.DESK.cab_light,
	notches = Wdp4.NOTCHES,
	parts = Wdp4.PARTS,
	lamps = Wdp4.LAMPS,
	glow = [
		{material = "wdp4bdesk_face_air_glow", value = "night", energy = .50},
		{material = "wdp4bdesk_face_speed_glow", value = "night", energy = .50},
		{material = "wdp4bdesk_needle_glow", value = "night", energy = .50},
		{material = "wdp4bdesk_red_glow", value = "night", energy = .50},
	],
	screens = [{node = "Screen_speed", script = "res://game/cab/wdp4_figures.gd", pixels = Vector2i(292, 164), every = .2, bright = 1.4, dim = .7}],
	still = Wdp4.STILL,
}
