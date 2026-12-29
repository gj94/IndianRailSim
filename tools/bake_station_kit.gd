extends SceneTree
## Packs the platform kit's models (raw arrays from tools/blender/station_kit.py, in .local/stations/kit) into one
## resource of finished meshes, assets/models/stations/station_kit.res:
##   <godot> --headless --path . --script res://tools/bake_station_kit.gd
## Its meta: meshes {kind: [near, far]}, afar {kind: [corners, normals, colours, uv, uv2, index]} (the far form as plain
## arrays, to be joined without asking the card for them), blocks {kind: [[x0, z0, x1, z1], ..]}, box {kind: AABB}, paint (the tint table).
const FROM := "res://.local/stations/kit/"
const Kit := preload("res://game/station_life_kit.gd")
const TO := "res://assets/models/stations/station_kit.res"

func _initialize() -> void:
	var kinds := []
	for file: String in DirAccess.get_files_at(FROM):
		if file.ends_with("-0.json"): kinds.append(file.trim_suffix("-0.json"))
	kinds.sort()
	var pack := Resource.new()
	var meshes := {}; var afar := {}; var blocks := {}; var boxes := {}; var paint := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	var tris := 0
	for kind: String in kinds:
		var pair := []
		var slots := {}
		for lod in 2:
			var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FROM + "%s-%d.json" % [kind, lod]))
			if lod == 0:
				blocks[kind] = d.blocks
				for t: String in d.palette:
					slots[int(t)] = paint.size() / 4
					for i in 4:
						var c: Array = d.palette[t][i % d.palette[t].size()]
						paint.append(Color(c[0], c[1], c[2]))
			var raw: Array = d.v; var stride := int(d.stride); var n := raw.size() / stride
			var v := PackedVector3Array(); var nn := PackedVector3Array(); var c := PackedColorArray(); var u := PackedVector2Array(); var u2 := PackedVector2Array()
			v.resize(n); nn.resize(n); c.resize(n); u.resize(n); u2.resize(n)
			for i in n:
				var o := i * stride
				v[i] = Vector3(raw[o], raw[o + 1], raw[o + 2]); nn[i] = Vector3(raw[o + 3], raw[o + 4], raw[o + 5]).normalized()
				var col := Vector3(raw[o + 6], raw[o + 7], raw[o + 8]); var tint := int(raw[o + 14]); var slot := 0
				if raw[o + 9] > .5: slot = 250
				elif tint == 9: slot = 251
				elif tint > 0:
					slot = slots[tint]
					var base: Array = d.base[str(tint)]
					for k in 3: col[k] = col[k] / maxf(base[k], .002) / 1.5
				c[i] = Color(sqrt(clampf(col.x, 0, 1)), sqrt(clampf(col.y, 0, 1)), sqrt(clampf(col.z, 0, 1)), slot / 255.0)
				u[i] = Vector2(raw[o + 10], raw[o + 11]); u2[i] = Vector2(raw[o + 12], raw[o + 13])
			var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = nn; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_TEX_UV] = u; arrays[Mesh.ARRAY_TEX_UV2] = u2; arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(d.i)
			if (lod == 0) == (kind in Kit.FLAT): afar[kind] = [v, nn, c, u, u2, PackedInt32Array(d.i)]
			var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if lod == 0:
				var box := AABB(v[0], Vector3.ZERO)
				for p in v: box = box.expand(p)
				boxes[kind] = box
			pair.append(mesh); tris += d.i.size() / 3
		meshes[kind] = pair
	pack.set_meta("meshes", meshes); pack.set_meta("afar", afar); pack.set_meta("blocks", blocks); pack.set_meta("box", boxes); pack.set_meta("paint", paint)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TO.get_base_dir()))
	var to: String = OS.get_environment("KIT_BAKE_OUT") if OS.has_environment("KIT_BAKE_OUT") else TO
	var err := ResourceSaver.save(pack, to, ResourceSaver.FLAG_COMPRESS)
	print("KIT_BAKE %d kinds, %d triangles, %d paint slots, error %d, %d KB" % [kinds.size(), tris, paint.size() / 4 - 1, err, FileAccess.get_file_as_bytes(to).size() / 1024])
	quit(0 if err == OK else 1)
