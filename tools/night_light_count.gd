extends "res://tools/look.gd"
## tools/look.gd with --gpu, plus a LOOKLIGHTS line after each LOOKGPU line: the
## omni and spot lights that are on and whose reach meets the camera's view
## (what the clustered renderer has to shade), and how many of them cast shadows.
## Same arguments as tools/look.gd; pass --gpu.

func _measure(label: String) -> void:
	await super(label)
	var planes:=cam.get_frustum()
	var omni:=0;var spot:=0;var shadowed:=0
	for light: Node in root.find_children("*","Light3D",true,false):
		if light is DirectionalLight3D or not light.is_visible_in_tree():continue
		if (light as Light3D).light_energy<=0.0:continue
		var reach: float=light.omni_range if light is OmniLight3D else light.spot_range
		var at: Vector3=(light as Node3D).global_position
		var inside:=true
		for plane: Plane in planes:
			if plane.distance_to(at)>reach:inside=false;break
		if not inside:continue
		if light is OmniLight3D:omni+=1
		else:spot+=1
		if (light as Light3D).shadow_enabled:shadowed+=1
	print("LOOKLIGHTS %s  omni %d  spot %d  shadowed %d" % [label,omni,spot,shadowed])
