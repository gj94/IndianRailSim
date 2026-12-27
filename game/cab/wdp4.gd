extends RefCounted
## The working cab of the WDP4 and the WDP4B, desk and room (docs/cabs/wdp4.md; the contract: docs/cabs/system.md).
## Models: tools/blender/build_cab_desk_wdp4.py. One dark desk for both; the WDP4 has a needle for the speed, the WDP4B lit
## figures, and its room is 15 cm wider. Every part turns about its own axes: x right along its board, y up it, z out of it.
const X := Vector3(1, 0, 0)
const Z := Vector3(0, 0, 1)
const NOT_KNOWN := "not in the game: it stands at its zero stop"

## The throttle, the reverser and the brake: the same on the WDP4D.
const THROTTLE := {node = "Handle_throttle", value = "notch", axis = X, map = [[0, 0.0], [8, 60.0]], time = .10}
const REVERSER := {node = "Handle_reverser", value = "reverser", axis = X, map = [[-1, 16.0], [0, 0.0], [1, -16.0]], time = .25}
## Drawn in RUN. Away from the driver: least brake, full service, emergency.
const BRAKE := {node = "Handle_auto", value = "brake_handle", axis = X, map = [[0, 0.0], [.02, -10.0], [1, -52.0], [2, -72.0]], time = .22}
## Eight notches; one rule for all diesels (the WDM3A and WDM3D as well).
const NOTCHES := {steps = 8, time = .12}

const PARTS := [
	THROTTLE, REVERSER, BRAKE,
	# 0 at the top, pulling to the right, 540 kN at its end.
	{node = "Needle_effort", value = "pull_kn", axis = Z, map = [[0, 0.0], [540, -121.5]], time = .45},
	{node = "Button_horn", value = "horn", slide = Vector3(0, 0, -.004), time = .05},
	{node = "Switch_headlight", value = "headlight", axis = Z, map = [[0, 0.0], [1, -45.0], [2, -90.0]], time = .12},
	{node = "Handle_wiper", value = "wipers", axis = Z, map = [[0, 0.0], [3, -110.0]], time = .25},
]
## PCS OPEN: the brake pipe is below 2.8 kg/cm2, as the emergency brake leaves it.
const LAMPS := [{node = "Lamp_alerter", value = "warn", colour = Color("ff9a2a"), energy = 1.6}, {node = "Lamp_pcs", value = "emergency", colour = Color("ff2a1c"), energy = 1.4}]
const STILL := {
	"Needle_mr" = NOT_KNOWN, "Needle_er" = NOT_KNOWN, "Needle_bc" = NOT_KNOWN, "Needle_bp" = NOT_KNOWN, "Needle_flow" = NOT_KNOWN,
	"Handle_direct" = "the engine's own brake is not in the game: it stands released",
}

const DESK := {
	model = "res://assets/models/cabs/wdp4_desk.glb",
	wear = true,
	# The vehicle's cab and engine room are one object: what stands in this place is taken out at rest.
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.6, 1.6, -8.75), to = Vector3(1.6, 4.2, -6.55)},
	eye = Vector3(-.70, 3.30, -7.60),
	desk_lamp = {at = Vector3(-.70, 3.30, -8.02), range = 1.3, energy = .25},
	cab_light = {at = Vector3(0, 3.98, -7.60), range = 3.2, energy = .85},
	notches = NOTCHES,
	parts = PARTS + [{node = "Needle_speed", value = "speed_kmh", axis = Z, map = [[0, 0.0], [160, -270.0]], time = .25}],
	lamps = LAMPS,
	glow = [
		{material = "wdp4desk_face_air_glow", value = "night", energy = .50},
		{material = "wdp4desk_face_speed_glow", value = "night", energy = .50},
		{material = "wdp4desk_needle_glow", value = "night", energy = .50},
		{material = "wdp4desk_red_glow", value = "night", energy = .50},
	],
	still = STILL,
}
