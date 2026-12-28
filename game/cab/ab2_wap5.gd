extends RefCounted
## The working cab of the Amrit Bharat's WAP5 (docs/cabs/ab2_wap5.md; the contract: docs/cabs/system.md): the WAP5's
## desk, handle for handle, in the streamlined cab. The locomotive's other, blunt cab is never driven from in the
## push-pull train (a locomotive stands at each end, its nose outwards): it keeps its plain desk.
## Model: tools/blender/build_cab_desk_ab2_wap5.py.
const Wap5 := preload("res://game/cab/wap5.gd")
const OWN := {
	model = "res://assets/models/cabs/ab2_wap5_desk.glb",
	eye = Vector3(-.67, 3.20, -8.05),
	desk_lamp = {at = Vector3(-.50, 3.10, -8.30), range = 1.3, energy = .25},
	front_only = true,
	under_lamp = true,             # the headlamps are over the windscreen, 8.4 m ahead: behind the desk's far edge
	# The whole room of the streamlined cab, its back wall with it.
	room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(-1.56, 1.70, -9.15), to = Vector3(1.56, 3.97, -7.17)},
	# Two panels of the body beside the doors are turned inwards and stood dark before the side windows.
	blinds = {mesh = "Visual_BODY_PIVOT", material = "LocoPanel", beyond = 1.565},
}
static var DESK := _described()

static func _described() -> Dictionary:
	var out: Dictionary = Wap5.DESK.duplicate(true)
	out.merge(OWN, true)
	for row: Dictionary in out.glow: row.material = "ab2_" + str(row.material)
	for row: Dictionary in out.screens:
		if row.node == "Screen_ddu": row.script = "res://game/cab/ab2_wap5_screen.gd"
	return out
