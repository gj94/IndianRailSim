extends RefCounted
## The Vande Bharat's sides face outwards and see the sky (tools/blender/turn_inside_out_sides.py):
## inside out, as they were authored, the white side is drawn dark grey beside its own roof.

const SET := ["vb_dtc", "vb_mc", "vb_mc2", "vb_tc_cc", "vb_tc_ec", "vb_ndtc_ec", "vb_ndtc_ec2"]

func test_every_vande_bharat_side_faces_out_under_the_sky():
	for key: String in SET:
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		var wrong := fault(model)
		model.free()
		if wrong != "": return "%s: %s" % [key, wrong]
	return true

static func fault(model: Node3D) -> String:
	var body: MeshInstance3D = model.find_child("Visual_BODY", true, false)
	var out := [0.0, 0.0]  # left, right, m2
	var inward := 0.0
	var sky := 0.0
	for s in body.mesh.get_surface_count():
		if not body.mesh.surface_get_material(s).resource_name.ends_with("_VB02_white"): continue
		var arrays := body.mesh.surface_get_arrays(s)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var seen: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var frame := body.transform
		for i in range(0, order.size(), 3):
			var a := frame * at[order[i]]
			if absf(absf(a.x) - 1.62) > .004: continue
			var cross := (frame * at[order[i + 2]] - a).cross(frame * at[order[i + 1]] - a)  # Godot winds clockwise
			var area := cross.length() * .5
			if absf(cross.x) < area * 1.9: continue
			var faces_out := cross.x * a.x > 0.0
			if faces_out != ((frame.basis * normals[order[i]]).x * a.x > 0.0):
				return "a side triangle and its normal disagree"
			if not faces_out: inward += area
			else:
				out[0 if a.x < 0.0 else 1] += area
				sky += area * (seen[order[i]].g + seen[order[i + 1]].g + seen[order[i + 2]].g) / 3.0
	if out[0] < 20.0 or out[1] < 20.0: return "side sheets facing out %s m2" % [out]
	if inward > .5: return "%.1f m2 of the side faces inwards" % inward
	if sky / (out[0] + out[1]) < .85: return "the sides see %.2f of the sky" % (sky / (out[0] + out[1]))
	return ""
