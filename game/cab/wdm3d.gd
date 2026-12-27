extends RefCounted
## The working cab of the WDM-3D: the WDM-3A's (game/cab/wdm3.gd) with the black speedometer, the black grip and a
## higher shell that stands 25 cm further forward.
const Same := preload("res://game/cab/wdm3.gd")

const DESK := {
	model = "res://assets/models/cabs/wdm3d_desk.glb",
	eye = Vector3(-1.17, 3.32, -5.41),
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.5, 1.6, -6.45), to = Vector3(1.5, 4.25, -4.2)},
	cab_light = {at = Vector3(0, 4.02, -5.28), range = 3.0, energy = .85},
	desk_lamp = {at = Vector3(-.98, 3.44, -5.67), range = 1.2, energy = .22},
	notches = {steps = Same.NOTCHES, time = .12},
	parts = Same.PARTS,
	glow = [
		{material = "wdm3ddesk_face_air_glow", value = "night", energy = .50},
		{material = "wdm3ddesk_face_speed_glow", value = "night", energy = .50},
		{material = "wdm3ddesk_needle_glow", value = "night", energy = .12},
	],
	screens = [{node = "Screen_speed", script = "res://game/cab/wdm3_window.gd", pixels = Vector2i(312, 68), every = .25, bright = .9, dim = .5}],
	still = Same.STILL,
}
