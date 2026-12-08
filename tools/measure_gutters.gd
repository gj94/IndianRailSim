extends SceneTree
## Where the water leaves each model's roof (game/weather_drips.gd GUTTERS): for every model in
## the ported manifest, the half-width of the body side and the height where the side ends and
## the roof's curve begins (the highest 10 cm band still within 3 % of the widest), in the car's
## frame. Headless: <godot> --headless --path . --script res://tools/measure_gutters.gd
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var out := PackedStringArray()
	for key: String in manifest:
		var path := "res://assets/models/ported/%s.glb" % key
		if not ResourceLoader.exists(path): continue
		var model: Node3D = (load(path) as PackedScene).instantiate()
		var bands := {}   # 10 cm band above the car's origin -> widest |x|
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null: continue
			var xf := mesh.transform
			var node: Node = mesh.get_parent()
			while node != null and node != model:
				if node is Node3D: xf = (node as Node3D).transform * xf
				node = node.get_parent()
			for s in mesh.mesh.get_surface_count():
				var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for i in range(0, verts.size(), 3):
					var p := xf * verts[i]
					if p.y < 2.2 or p.y > 5.2: continue
					var band := int(p.y * 10.0)
					bands[band] = maxf(float(bands.get(band, 0.0)), absf(p.x))
		model.free()
		# The body's width at window height (the middle of the bands 2.5-3.0 m: handrails and
		# door fittings stand out further in one band or another).
		var mid := []
		for band in range(25, 31): mid.append(float(bands.get(band, 0.0)))
		mid.sort()
		var side: float = mid[mid.size() / 2]
		var top := 0
		var edge := 25
		for band in bands:
			top = maxi(top, int(band))
		# Upwards from the windows: the side ends where it has drawn in by 6 cm.
		for band in range(26, top + 1):
			if float(bands.get(band, 0.0)) >= side - .06: edge = band
			else: break
		out.append('"%s": [%.2f, %.2f]' % [key, float(bands.get(edge, side)), edge * .1 + .1])
	print("GUTTERS {" + ", ".join(out) + "}")
	quit()
