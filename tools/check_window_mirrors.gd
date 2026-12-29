extends "res://tools/bake_window_mirrors.gd"
## Holds the light copies of tools/bake_window_mirrors.gd against the coaches themselves: from some seats, each pane near the
## seat is drawn twice, once with the real lit coach and once with its copy, as the pane mirrors them.
##
##   <godot console> --path . --resolution 320x200 --script res://tools/check_window_mirrors.gd -- [--only=lhb_3a] [--seats=4] [--out=res://.local/mirror/check]
##
## (Windowed: it draws.) A line a coach: how far the tone is off on average (of 1), and what part of the glass is a hole: dark in the
## copy where the coach is lit. The worst pane of each coach is saved, the coach on the left, its copy on the right.
const COPY := preload("res://game/shaders/night_mirror_copy.gdshader")

func _bake_cab(_key: String, _spec: Dictionary) -> void: pass

func _bake(key: String, spec: Dictionary) -> void:
	var path := OUT + key + ".res"
	if not ResourceLoader.exists(path): return
	var kept: Resource = load(path); var folder: String = _args.get("out", "res://.local/mirror/check")
	DirAccess.make_dir_recursive_absolute(folder)
	var made := _coach(key); var model: Node3D = made[0].models[0]; var car: Node3D = made[0].cars[0]
	model.set_meta("unlit", true)
	_triangles(car, model, key, spec, key); DirAccess.remove_absolute(WORK + key + ".tri") # (it also takes the glass away)
	var copies := []
	for which in ["copy", "far"]:
		var material := ShaderMaterial.new(); material.shader = COPY
		var holder := Node3D.new(); _view.add_child(holder); copies.append(holder)
		for piece: Mesh in kept.get_meta(which):
			var node := MeshInstance3D.new(); node.mesh = piece; node.material_override = material; holder.add_child(node)
		holder.visible = false
	_depth.visible = false
	for i in 8: await process_frame
	var seats: Array = spec.passengers; var wanted := int(_args.get("seats", "4"))
	var off := [0.0, 0.0]; var holes := [0.0, 0.0]; var shown := 0; var worst := -1.0; var picture: Image; var where := ""
	for n in wanted:
		var seat := int((n + .5) * seats.size() / wanted); var p: Array = seats[seat].position; var eye := Vector3(p[0], p[1] + 1.12, p[2])
		for side: Dictionary in kept.get_meta("sides"):
			var plane: float = side.sign * side.plane; var turned := Vector3(2.0 * plane - eye.x, eye.y, eye.z)
			for w: Rect2 in side.windows:
				if absf(w.get_center().x - eye.z) > 3.0 or w.size.y < .1: continue
				# The real coach from behind the glass, the near face of the picture the pane itself; its copy as the game has it:
				# turned over, from the eye where it is, and then the picture turned about.
				var size := Vector2i(512, clampi(int(512.0 * w.size.y / w.size.x), 32, 1024)); _view.size = size
				var middle := w.get_center(); var drawn := []
				for which in [-1, 0, 1]:
					var out := side.sign as float if which >= 0 else -(side.sign as float); var from := eye if which >= 0 else turned
					_camera.global_transform = model.global_transform * Transform3D(Basis.looking_at(Vector3(out, 0, 0), Vector3.UP), from)
					_camera.set_frustum(w.size.y, Vector2((middle.x - eye.z) * out, middle.y - eye.y), absf(eye.x - plane), 40.0)
					car.visible = which < 0
					for i in 2:
						copies[i].visible = i == which; copies[i].global_transform = model.global_transform * Mirror.turned_over(Vector3(side.sign, 0, 0), side.plane)
					await process_frame; await process_frame; await RenderingServer.frame_post_draw
					var image := _view.get_texture().get_image(); image.convert(Image.FORMAT_RGBF)
					if which >= 0: image.flip_x()
					drawn.append(image)
				var bytes := drawn.map(func(i: Image) -> PackedFloat32Array: return i.get_data().to_float32_array())
				var count := size.x * size.y; var steps := count / 7
				for which in 2:
					var sum := 0.0; var gone := 0
					for i in steps:
						var at := i * 21 + 1
						var real := sqrt(clampf(bytes[0][at], 0.0, 4.0) / 4.0); var ours := sqrt(clampf(bytes[which + 1][at], 0.0, 4.0) / 4.0)
						sum += absf(real - ours)
						if real > .15 and ours < real * .45: gone += 1
					off[which] += sum / steps; holes[which] += float(gone) / steps
					if which == 0 and (float(gone) / steps > worst):
						worst = float(gone) / steps; where = "seat %d, pane at %.1f" % [seat, middle.x]
						picture = Image.create(size.x * 2 + 8, size.y, false, Image.FORMAT_RGBF)
						for i in 2: picture.blit_rect(drawn[i], Rect2i(Vector2i.ZERO, size), Vector2i(i * (size.x + 8), 0))
				shown += 1
	for holder: Node3D in copies: holder.queue_free()
	made[1].queue_free(); _camera.set_perspective(92.0, .02, 40.0); await process_frame
	if shown == 0: print("CHECK %s: no pane near its seats" % key); return
	print("CHECK %s: %d panes; fine copy off by %.3f, holes %.1f %%; coarse off by %.3f, holes %.1f %%; worst %.0f %% (%s)" % [key, shown, off[0] / shown, holes[0] / shown * 100, off[1] / shown, holes[1] / shown * 100, worst * 100, where])
	for y in picture.get_height():
		for x in picture.get_width():
			var c := picture.get_pixel(x, y); picture.set_pixel(x, y, Color(minf(sqrt(maxf(c.r, 0.0)) , 1.0), minf(sqrt(maxf(c.g, 0.0)), 1.0), minf(sqrt(maxf(c.b, 0.0)), 1.0)))
	picture.convert(Image.FORMAT_RGB8); picture.save_png(folder.path_join(key + ".png"))

