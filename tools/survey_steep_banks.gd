extends SceneTree
## Headless: where the railway's own bank ends in an upright face of earth: across the line at a bridge's end, and
## along it beside a track within 60 m of one. Prints a line for each place, highest first (docs/flyover-works.md).
##   <godot> --headless --path . --script res://tools/survey_steep_banks.gd [-- --least=2.5]
const NEAR := 60.0
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var least := 2.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--least="): least = a.get_slice("=", 1).to_float()
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES", "1")
	var world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	var geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world)
	var rows := []; var ends := 0; var cuts := 0
	var seen := {}
	for id: String in world.graph.edges:
		if "_DEPOT_" in id: continue
		var e: Dictionary = world.graph.edges[id]
		var scale: float = e.length / (e.chainage_end - e.chainage_start)
		for key in range(floori(minf(e.chainage_start, e.chainage_end) / 500), floori(maxf(e.chainage_start, e.chainage_end) / 500) + 1):
			for span: Dictionary in geo.bridge_bins.get(key, []):
				for way: int in [-1, 1]:
					var chain: float = span.start if way < 0 else span.end
					var s: float = (chain - e.chainage_start) * scale
					var name := "%.0f" % chain
					if s < 4.0 or s > e.length - 4.0 or seen.has(name): continue
					seen[name] = true; ends += 1
					var worst := {face = 0.0, side = 0.0, face_at = Vector2.ZERO, side_at = Vector2.ZERO}
					var p: Vector3 = world.graph.position(id, s); var t: Vector3 = world.graph.tangent(id, s, 1); var r := t.cross(Vector3.UP).normalized()
					for sign: float in [-1.0, 1.0]:
						for out: float in [8.0, 11.0]:
							# (the wing walls close the first 7 m)
							var land := p + t * way * 2.5 + r * sign * out; var front := p - t * way * 2.5 + r * sign * out
							var step: float = geo.ground_at(land.x, land.z) - geo.ground_at(front.x, front.z)
							if step > worst.face: worst.face = step; worst.face_at = Vector2(land.x, land.z)
					for k in range(1, int(NEAR / 6.0)):
						var at := s + way * k * 6.0
						if at < 1.0 or at > e.length - 1.0 or not geo.bridge_at(lerpf(e.chainage_start, e.chainage_end, at / e.length)).is_empty(): break
						var q: Vector3 = world.graph.position(id, at); var side: Vector3 = world.graph.tangent(id, at, 1).cross(Vector3.UP).normalized()
						for sign: float in [-1.0, 1.0]:
							var before := NAN
							for m in range(5, 34):
								var v := q + side * sign * m; var y: float = geo.ground_at(v.x, v.z)
								if not is_nan(before) and before - y > worst.side and before > q.y - 4.0 and before < q.y + .5: worst.side = before - y; worst.side_at = Vector2(v.x, v.z)
								before = y
					if worst.face > least or worst.side > least:
						rows.append([maxf(worst.face, worst.side), "%s at %.0f (%s): across the line %.1f m, xz:%.0f,%.0f; beside it %.1f m, xz:%.0f,%.0f%s" % [id, chain, "start" if way < 0 else "end", worst.face, worst.face_at.x, worst.face_at.y, worst.side, worst.side_at.x, worst.side_at.y, ", water" if span.get("water_height") != null else ""]])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("STEEP %d of %d bridge ends with an upright face over %.1f m" % [rows.size(), ends, least])
	for row: Array in rows: print("  ", row[1])
	quit()
