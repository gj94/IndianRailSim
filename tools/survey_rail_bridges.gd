extends SceneTree
## Headless: what stands at every bridge that carries the railway, as numbers (docs/rail-bridges.md).
## One JSON line for each bridge span: its tracks, the ground and water under them, roads and streams
## through it, and every box and beam the bridge's own builder makes. tools/maps/rail_bridge_faults.py reads it.
##   <godot> --headless --path . --script res://tools/survey_rail_bridges.gd -- --out=<file> [--only=<start>,<start>]
const Bridges := preload("res://game/geographic_bridges.gd")
const Styles := preload("res://game/geographic_bridge_styles.gd")
const Clear := preload("res://game/geographic_bridge_clearance.gd")
class Capture extends RefCounted:
	var parts := []
	var tris := 0
	func triangle(k, a, b, c, _n, _col = Color.WHITE, _uv = [], _uv2 = []): tris += 1; parts.append([k, "t", _v(a), _v(b), _v(c)])
	func quad(k, a, b, c, d, _n, _col = Color.WHITE, _uv = [], _uv2 = []): tris += 2; parts.append([k, "q", _v(a), _v(b), _v(c), _v(d)])
	func beam(k, a, b, width, _col = Color.WHITE, depth = -1): tris += 12; parts.append([k, "b", _v(a), _v(b), snappedf(width, .01), snappedf(depth if depth >= 0 else width, .01)])
	func box(k, p, size, _col = Color.WHITE, basis = Basis.IDENTITY): tris += 12; parts.append([k, "x", _v(p), _v(size), _w(basis.x), _w(basis.y)])
	static func _v(p: Vector3) -> Array: return [snappedf(p.x, .01), snappedf(p.y, .01), snappedf(p.z, .01)]
	static func _w(p: Vector3) -> Array: return [snappedf(p.x, .001), snappedf(p.y, .001), snappedf(p.z, .001)]
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var out := "res://.local/rail-bridges.jsonl"; var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--only="): only = Array(a.get_slice("=", 1).split(",")).map(func(t): return t.to_float())
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES", "1")
	var world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	var geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world)
	geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
	var layout = preload("res://game/geographic_ohe_layout.gd").new(world)
	var graph = world.graph
	var file := FileAccess.open(out, FileAccess.WRITE); var n := 0; var tris := 0
	for span: Dictionary in geo.bridges:
		if not only.is_empty() and not only.any(func(c: float) -> bool: return absf(c - span.start) < 2.0): continue
		var tracks := []; var c := Capture.new(); var origin := Vector3.INF
		var ids := []
		for eid: String in graph.edges:
			var e: Dictionary = graph.edges[eid]
			if not preload("res://game/rail_bridge_works.gd").on_bank(eid) and e.chainage_start < span.end + 3.0 and e.chainage_end > span.start - 3.0: ids.append(eid)
		var box := Rect2(); var used := 0
		for eid: String in ids:
			var e: Dictionary = graph.edges[eid]; var scale: float = e.length / (e.chainage_end - e.chainage_start)
			var lo := maxf(0.0, (span.start - 40.0 - e.chainage_start) * scale); var hi := minf(e.length, (span.end + 40.0 - e.chainage_start) * scale)
			if origin == Vector3.INF:
				var p: Vector3 = graph.position(eid, (lo + hi) * .5); origin = Vector3(floorf(p.x / 256) * 256, 0, floorf(p.z / 256) * 256); box = Rect2(p.x, p.z, 0, 0)
			var began := Time.get_ticks_usec()
			Bridges.draw(c, graph, geo, layout, eid, lo, hi, origin)
			used += Time.get_ticks_usec() - began
			var points := []; var count := maxi(2, ceili((hi - lo) / 2.0))
			for i in count + 1:
				var s := lerpf(lo, hi, float(i) / count); var p: Vector3 = graph.position(eid, s); box = box.expand(Vector2(p.x, p.z))
				points.append([snappedf(lerpf(e.chainage_start, e.chainage_end, s / e.length), .01), snappedf(p.x, .01), snappedf(p.y, .01), snappedf(p.z, .01), snappedf(geo.ground_at(p.x, p.z), .01), snappedf(geo.height_at(p.x, p.z), .01)])
			tracks.append({edge = eid, spec = Styles.spec(span, eid, layout), points = points})
		if tracks.is_empty(): continue
		var ways := []; box = box.grow(30.0)
		for x in range(floori(box.position.x / 512), floori(box.end.x / 512) + 1):
			for z in range(floori(box.position.y / 512), floori(box.end.y / 512) + 1):
				var corner := Vector2(x, z) * 512.0
				for f: Dictionary in geo.tile(Vector2i(x, z)).get("features", []):
					if f.kind not in ["road", "stream", "water"]: continue
					var lines: Array = [f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates
					if f.geometry.type == "MultiPolygon":
						lines = []
						for polygon in f.geometry.coordinates: lines.append_array(polygon)
					for line: Array in lines:
						if line.is_empty(): continue
						var points := []; var bounds := Rect2(line[0][0] + corner.x, line[0][1] + corner.y, 0, 0)
						for v: Array in line:
							var q := Vector2(v[0], v[1]) + corner; bounds = bounds.expand(q); points.append([snappedf(q.x, .01), snappedf(q.y, .01)])
						if not bounds.grow(.1).intersects(box): continue
						if f.kind == "road":
							var fine := []
							for i in range(1, points.size()):
								var a := Vector2(points[i - 1][0], points[i - 1][1]); var b := Vector2(points[i][0], points[i][1]); var m := maxi(1, ceili(a.distance_to(b) / 2.0))
								for j in m + (1 if i == points.size() - 1 else 0):
									var q := a.lerp(b, float(j) / m)
									if not box.has_point(q): continue
									var sample: Dictionary = geo.road_profiles.sample(f.id, q)
									fine.append([snappedf(q.x, .01), snappedf(q.y, .01), snappedf(sample.get("height", geo.ground_at(q.x, q.y) + .07), .01), int(not sample.is_empty()) + int(sample.get("bridge", false)), i])
							points = fine
						if not points.is_empty(): ways.append({kind = f.kind, id = f.id, tags = f.get("tags", {}), points = points, width = Clear.WIDTHS.get(f.get("tags", {}).get("highway", ""), 4.0)})
		var plain := span.duplicate()
		if plain.has("style"): plain.style = str(plain.style.get("source", ""))
		file.store_line(JSON.stringify({span = plain, origin = [origin.x, origin.z], tracks = tracks, ways = ways, parts = c.parts, tris = c.tris, us = used})); n += 1; tris += c.tris
	print("RAILBRIDGES %d spans, %d triangles -> %s" % [n, tris, out])
	quit()
