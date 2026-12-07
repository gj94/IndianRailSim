extends SceneTree
## Where is each driving cab's windscreen, and where is the driver's eye against it?
## For every vehicle model with an eye point: the forward-facing glass within 3.5 m of
## that end (car frame, metres above rail), and the eye's place in it.
##   <godot> --headless --path . --script res://tools/measure_cab_windscreens.gd
const Stock := preload("res://sim/stock/ported_stock.gd")

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var suggestions := {}
	for id: String in manifest:
		var eyes: Array = manifest[id].get("eyes", [])
		if eyes.is_empty(): continue
		var scene: PackedScene = load("res://assets/models/ported/%s.glb" % id)
		if scene == null: continue
		var model: Node3D = scene.instantiate()
		root.add_child(model)
		var bounds: Array = manifest[id].bounds
		for index in eyes.size():
			var eye := Vector3(eyes[index].position[0], eyes[index].position[1], eyes[index].position[2])
			var forward := -1.0 if eye.z < 0 else 1.0
			var nose: float = bounds[0][2] if forward < 0 else bounds[1][2]
			var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
			var driver_lo := Vector3(INF, INF, INF); var driver_hi := Vector3(-INF, -INF, -INF)
			var names := {}
			var panes: Array = [] # the driver's forward-facing glass triangles
			for mesh_instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				var mesh := mesh_instance.mesh
				if mesh == null: continue
				var to_car: Transform3D = model.global_transform.affine_inverse() * mesh_instance.global_transform
				for surface in mesh.get_surface_count():
					var material := mesh_instance.get_active_material(surface)
					var label := (material.resource_name if material != null else "") + " " + mesh_instance.name
					if not ("glass" in label.to_lower() or "windscreen" in label.to_lower() or "windshield" in label.to_lower()): continue
					var arrays := mesh.surface_get_arrays(surface)
					var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var indices = arrays[Mesh.ARRAY_INDEX]
					var count: int = indices.size() if indices != null and not indices.is_empty() else vertices.size()
					for t in range(0, count - 2, 3):
						var a: Vector3 = to_car * vertices[indices[t] if indices != null and not indices.is_empty() else t]
						var b: Vector3 = to_car * vertices[indices[t + 1] if indices != null and not indices.is_empty() else t + 1]
						var c: Vector3 = to_car * vertices[indices[t + 2] if indices != null and not indices.is_empty() else t + 2]
						var normal := (b - a).cross(c - a)
						if normal.length() < .000001: continue
						normal = normal.normalized()
						var centre := (a + b + c) / 3.0
						if absf(normal.z) < .45 or absf(centre.z - nose) > 3.5: continue
						names[label.strip_edges()] = true
						for p: Vector3 in [a, b, c]:
							lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z)); hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
							# The pane in front of the driver: same side of the centre line as the eye.
							if signf(p.x) == signf(eye.x) or absf(p.x) < .05:
								if p == a: panes.append([a, b, c])
								driver_lo = Vector3(minf(driver_lo.x, p.x), minf(driver_lo.y, p.y), minf(driver_lo.z, p.z)); driver_hi = Vector3(maxf(driver_hi.x, p.x), maxf(driver_hi.y, p.y), maxf(driver_hi.z, p.z))
			if is_inf(lo.x):
				print("CAB %-14s eye%d NO forward glass found within 3.5 m of the nose (nose z=%.2f)" % [id, index, nose])
				continue
			var glass_z: float = driver_lo.z if forward < 0 else driver_hi.z
			# Suggested eye: 55% up the driver's pane, 0.95 m behind the glass at that height.
			var eye_y := lerpf(driver_lo.y, driver_hi.y, .55)
			var plane := 0.0; var weight := 0.0
			for triangle: Array in panes:
				var low: float = minf(triangle[0].y, minf(triangle[1].y, triangle[2].y)); var high: float = maxf(triangle[0].y, maxf(triangle[1].y, triangle[2].y))
				if eye_y < low - .05 or eye_y > high + .05: continue
				var area: float = (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]).length()
				plane += (triangle[0].z + triangle[1].z + triangle[2].z) / 3.0 * area; weight += area
			var plane_z: float = plane / weight if weight > 0 else glass_z
			suggestions[id] = suggestions.get(id, []) + [[snappedf(eye.x, .01), snappedf(eye_y, .01), snappedf(plane_z - forward * .95, .01)]]
			print("CAB %-14s eye%d eye=(%.2f, %.2f, %.2f) nose z=%.2f | windscreen y %.2f..%.2f (driver's pane %.2f..%.2f, x %.2f..%.2f) at z %.2f..%.2f | eye is %.0f%% up the pane, %.2f m behind the glass | %s" % [id, index, eye.x, eye.y, eye.z, nose, lo.y, hi.y, driver_lo.y, driver_hi.y, driver_lo.x, driver_hi.x, driver_lo.z, driver_hi.z, 100.0 * (eye.y - driver_lo.y) / maxf(.01, driver_hi.y - driver_lo.y), absf(eye.z - glass_z), ", ".join(names.keys()).left(110)])
		model.queue_free()
	print("SUGGEST ", JSON.stringify(suggestions))
	quit()
