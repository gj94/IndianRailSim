extends SceneTree
## The landscape against the railway: does a house, tree, road, pond, bank, wall, fence or crossing gate
## of the scenery tiles stand on a track or on a platform? By calculation, headless:
##
##   <godot> --headless --path . --script res://tools/survey_scenery_on_railway.gd -- [options]
##
## tools/survey_lineside_clearance.gd looks at what the game builds beside the track, and leaves the
## tiles out. This builds each tile as the streamer does (game/geographic_scenery_chunk.gd) and looks at
## its triangles, not only their corners (a pond or road is a few large ones), and at each thing placed.
##   --at=CKI,AWY       these stations; default: all whose roads or platforms were laid anew (a station
##                      override with `mapped_loops`, a road with `until_r130`)
##   --also=PGT,LDY    and these besides
##   --xz=74851,-109692 instead: this place (world metres; no station)
##   --radius=900       metres each way
##   --list=200         lines printed
##   --blind            the builders are told of no track and no platform: the tool must then find plenty
## A track: the structure gauge (tools/lineside_clearance.gd). A platform: nothing between its surface
## and 2.5 m above it, over its own width and length. A road within 12 m of a level crossing's middle
## line is where it should be. Exit code 1 when anything stands there.
const Scan := preload("res://tools/lineside_clearance.gd")
const Faces := preload("res://sim/platform_faces.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const CELL := 8.0
const STEP := .7          # triangles are sampled this closely
const DECK := .9          # platform surface over rail (lineside_clearance.gd PLATFORM_HEIGHT)
const HEAD := 2.5

## The game's own tile builder; what the library is to place is kept before it is handed over.
class Tile extends "res://game/geographic_scenery_chunk.gd":
	var kept := {}
	func _planting() -> void:
		super._planting()
		for kind in library.placements:
			var parts := []
			for part in library.asset(kind): parts.append([part.mesh, part.transform])
			kept[kind] = [library.placements[kind].duplicate(), parts]

var args := {}
var world: RailWorld
var wv
var scan
var near := {}             # Vector2i(8 m) -> true: a track or a platform is close
var faces: Array = []      # {road, code, a, b, y, side, width}, a piece of a platform
var face_cells := {}       # Vector2i(8 m) -> [index]
var on_platform := {}      # "kind|road" -> {n, worst, point}
var roads_at_crossing := 0
var crossings: Array = []

func _initialize() -> void: call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args(): args[a.get_slice("=", 0).trim_prefix("--")] = a.substr(a.find("=") + 1) if "=" in a else "1"
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES", "1")
	var began := Time.get_ticks_msec()
	world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	var codes := str(args.get("at", "")).to_upper().split(",", false)
	if codes.is_empty(): codes = _laid_anew()
	for code: String in str(args.get("also", "")).to_upper().split(",", false):
		if not codes.has(code): codes.append(code)
	if args.has("xz"): codes = PackedStringArray(["PTJ"])   # (somewhere for the stand-in train)
	var stand_in := Train.new("SURVEY", 20.0)
	stand_in.lifecycle = "active"
	world.trains.clear(); world.trains[stand_in.id] = stand_in
	var first: String = world.stations.filter(func(s): return s.code == codes[0])[0].platform_tracks[0]
	world.place_train(stand_in, first, world.graph.edges[first].length * .5, 1)
	var stage := Node3D.new(); root.add_child(stage)
	wv = preload("res://game/geographic_world.gd").new()
	wv.selected_train = stand_in.id
	wv.build(world, stage)
	preload("res://game/open_trackside.gd").prepare()
	if wv.geo.vegetation_clearance == null: printerr("SURVEY no clearance index"); quit(2); return
	if args.has("blind"):
		wv.geo.vegetation_clearance = preload("res://game/geographic_scenery_occupancy.gd").new()
		wv.geo.road_reservations = preload("res://game/geographic_road_reservations.gd").new()
	scan = Scan.new(world.graph)
	for job: Dictionary in wv.lineside.jobs:
		if job.item == "level_crossing": crossings.append(job)
	print("SURVEY ready in %d ms: %s" % [Time.get_ticks_msec() - began, ",".join(codes)])
	var radius := float(args.get("radius", "900"))
	var tiles := {}
	if args.has("xz"):
		var at := Vector2(float(str(args.xz).get_slice(",", 0)), float(str(args.xz).get_slice(",", 1)))
		codes.clear()
		_mark({s = 0.0, origin = Vector3(at.x, 0, at.y), platform_tracks = [], platform_details = {}, code = ""}, radius, tiles)
	for st: Dictionary in world.stations:
		if not codes.has(str(st.code)): continue
		_mark(st, radius, tiles)
	var done := 0; var unread := {}; var placed := 0; var houses := 0
	for key: Vector2i in tiles:
		var c := Tile.new(wv.geo, wv.materials, wv.assets)
		var built: Dictionary = c.build(key)
		houses += c.rendered_buildings.size()
		for node in built.node.get_children(): _meshes(node, Transform3D(Basis(), built.origin), unread, c.kept)
		for kind: String in c.kept:
			for pose: Transform3D in c.kept[kind][0]:
				var at: Vector3 = pose.origin + built.origin
				if not _near_any(at.x, at.z, 3): continue
				placed += 1
				for part in c.kept[kind][1]:
					var pts: PackedVector3Array = Transform3D(Basis(), built.origin) * pose * (part[1] as Transform3D) * Scan._shape(part[0])
					_points(pts, "placed/" + kind)
		built.node.free(); scan._fine.clear(); done += 1
		if done % 20 == 0: print("SURVEY %d of %d tiles" % [done, tiles.size()])
	_gates(codes, radius)
	var objects: Array = scan.objects()
	var counts := {}
	for o: Dictionary in objects: counts["track   " + o.kind] = int(counts.get("track   " + o.kind, 0)) + 1
	var limit := int(args.get("list", "200"))
	for o: Dictionary in objects.slice(0, limit):
		print("ON_TRACK %-28s %s:%.0f-%.0f  %.2f m at %.2f m over rail (needs %.2f)  xz:%.0f,%.0f" % [o.kind, o.edge, o.s, o.s_end, o.d, o.h, o.need, o.point.x, o.point.z])
	for k: String in on_platform:
		var f: Dictionary = on_platform[k]
		counts["platform " + k.get_slice("|", 0)] = int(counts.get("platform " + k.get_slice("|", 0), 0)) + 1
		print("ON_PLATFORM %-25s %s  %d points, up to %.2f m over its surface  xz:%.0f,%.0f" % [k.get_slice("|", 0), k.get_slice("|", 1), f.n, f.worst, f.point.x, f.point.z])
	for k: String in counts: print("  %-44s %d" % [k, counts[k]])
	print("SURVEY surfaces read: ", ", ".join(scan.looked.keys()))
	if not unread.is_empty(): print("SURVEY not read headless: ", unread)
	print("SURVEY %d stations, %d tiles, %d houses, %d things placed near a track, %d platform faces, %d road points at level crossings passed, %d s" % [
		codes.size(), tiles.size(), houses, placed, faces.size(), roads_at_crossing, (Time.get_ticks_msec() - began) / 1000])
	print("SURVEY on tracks %d, on platforms %d" % [objects.size(), on_platform.size()])
	quit(0 if objects.is_empty() and on_platform.is_empty() else 1)

func _laid_anew() -> PackedStringArray:
	var out := PackedStringArray()
	var root_dir := "res://data/routes/kerala_coast/"
	for file in DirAccess.get_files_at(root_dir + "station_overrides"):
		var text := FileAccess.get_file_as_string(root_dir + "station_overrides/" + file)
		if file.ends_with(".json") and "mapped_loops" in text: out.append(file.get_basename())
	# A line's own changes: the stations it mends, and those at the ends of a section it lays anew.
	for file in DirAccess.get_files_at(root_dir + "line_overrides"):
		if not file.ends_with(".json"): continue
		var change: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root_dir + "line_overrides/" + file))
		var named: Array = change.get("stations", {}).keys()
		for part: Dictionary in change.get("splits", []) + change.get("sections", []): named.append_array([part.a, part.b])
		for code in named:
			if world.stations.any(func(s): return s.code == code) and not out.has(str(code)): out.append(str(code))
	for file in DirAccess.get_files_at(root_dir + "lines"):
		if not file.ends_with(".json"): continue
		var line = preload("res://sim/layouts/kerala_coast.gd").line_file(root_dir + "lines/" + file)
		if not line is Dictionary: continue
		for op: Dictionary in line.get("operations", {}).get("stations", []):
			if op.get("roads", []).any(func(r): return r.has("until_r130")) and not out.has(str(op.code)): out.append(str(op.code))
	return out

func _cell(x: float, z: float) -> Vector2i: return Vector2i(floori(x / CELL), floori(z / CELL))

func _near_any(x: float, z: float, reach: int) -> bool:
	var c := _cell(x, z)
	for i in range(-reach, reach + 1):
		for j in range(-reach, reach + 1):
			if near.has(c + Vector2i(i, j)): return true
	return false

## The cells and tiles of a station's tracks and platforms.
func _mark(st: Dictionary, radius: float, tiles: Dictionary) -> void:
	var middle := Vector2(st.origin.x, st.origin.z)
	for id: String in world.graph.edges:
		var e: Dictionary = world.graph.edges[id]
		var mid: Vector3 = world.graph.position(id, e.length * .5)
		if Vector2(mid.x, mid.z).distance_to(middle) > radius + e.length: continue
		for s in range(0, ceili(e.length) + 1, 4):
			var p: Vector3 = world.graph.position(id, minf(s, e.length))
			if Vector2(p.x, p.z).distance_to(middle) > radius: continue
			_mark_at(p.x, p.z, tiles)
	for face: Dictionary in Faces.entries(st):
		var span: Vector2 = Berth.platform_span(world, face.edge)
		for s in range(floori(span.x), ceili(span.y), 6):
			var a: Vector3 = world.graph.position(face.edge, s)
			var b: Vector3 = world.graph.position(face.edge, minf(s + 6, span.y))
			var right: Vector3 = world.graph.tangent(face.edge, s, 1).cross(Vector3.UP) * float(face.platform_side)
			var index := faces.size()
			faces.append({road = face.edge, a = Vector2(a.x, a.z), b = Vector2(b.x, b.z), y = a.y + Scan.RAIL_TOP + DECK, right = Vector2(right.x, right.z), width = float(face.platform_width)})
			for k in range(0, ceili(face.platform_width) + 5, 2):
				var q: Vector3 = (a + b) * .5 + right * k
				_mark_at(q.x, q.z, tiles)
				for i in range(-1, 2):
					for j in range(-1, 2):
						var c := _cell(q.x, q.z) + Vector2i(i, j)
						if not face_cells.has(c): face_cells[c] = {}
						face_cells[c][index] = true

func _mark_at(x: float, z: float, tiles: Dictionary) -> void:
	var c := _cell(x, z)
	for i in range(-1, 2):
		for j in range(-1, 2):
			near[c + Vector2i(i, j)] = true
	for i in [-6.0, 6.0]:
		for j in [-6.0, 6.0]: tiles[Vector2i(floori((x + i) / 512), floori((z + j) / 512))] = true

func _meshes(node: Node, base: Transform3D, unread: Dictionary, kept: Dictionary) -> void:
	var xf := base
	if node is Node3D: xf = base * (node as Node3D).transform
	if node is MeshInstance3D and node.mesh != null:
		var kind := str(node.name).trim_prefix("Geography_")
		scan.looked[kind] = true
		for k in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(k)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: continue
			_triangles(xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array), arrays[Mesh.ARRAY_INDEX], kind)
	elif node is MultiMeshInstance3D and node.multimesh != null:
		var kind := str(node.get_meta("scenery_kind", node.name)).rstrip("0123456789@_")
		var known := kept.keys().any(func(k): return str(k) in kind or str(k) in str(node.name))
		var buffer: PackedFloat32Array = node.multimesh.buffer
		if not known and buffer.is_empty(): unread[kind] = int(unread.get(kind, 0)) + node.multimesh.instance_count
		elif not known:
			var wide: int = buffer.size() / maxi(1, node.multimesh.instance_count)
			var shape: PackedVector3Array = Scan._shape(node.multimesh.mesh)
			for n in node.multimesh.instance_count:
				var o: int = n * wide
				var pose := Transform3D(Basis(Vector3(buffer[o], buffer[o + 4], buffer[o + 8]), Vector3(buffer[o + 1], buffer[o + 5], buffer[o + 9]), Vector3(buffer[o + 2], buffer[o + 6], buffer[o + 10])), Vector3(buffer[o + 3], buffer[o + 7], buffer[o + 11]))
				var at: Vector3 = (xf * pose).origin
				if _near_any(at.x, at.z, 1): _points(xf * pose * shape, "placed/" + kind)
	for child in node.get_children(): _meshes(child, xf, unread, kept)

func _triangles(v: PackedVector3Array, index, kind: String) -> void:
	var n: int = index.size() if index != null and not index.is_empty() else v.size()
	var has_index: bool = index != null and not index.is_empty()
	var list := PackedVector3Array()
	for t in range(0, n - 2, 3):
		var a := v[index[t] if has_index else t]; var b := v[index[t + 1] if has_index else t + 1]; var c := v[index[t + 2] if has_index else t + 2]
		var lo := _cell(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
		var hi := _cell(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
		var close := false
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				if near.has(Vector2i(x, z)): close = true; break
			if close: break
		if not close: continue
		var most := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
		var parts := clampi(ceili(most / STEP), 1, 400)
		for i in parts + 1:
			for j in parts + 1 - i:
				var p := a + (b - a) * (i / float(parts)) + (c - a) * (j / float(parts))
				if near.has(_cell(p.x, p.z)): list.append(p)
	if not list.is_empty(): _points(list, kind)

func _points(list: PackedVector3Array, kind: String) -> void:
	if "road" in kind or "path" in kind or "footway" in kind or "asphalt" in kind or "marking" in kind:
		var rest := PackedVector3Array()
		for p in list:
			if _at_crossing(p): roads_at_crossing += 1
			else: rest.append(p)
		list = rest
	if kind.begins_with("ground") or kind == "paddy":
		# Ground this far under the rail top lies inside the ballast.
		list = PackedVector3Array(Array(list).filter(func(p): return not _under_ballast(p)))
	scan.points(list, kind)
	for p: Vector3 in list:
		var cell = face_cells.get(_cell(p.x, p.z))
		if cell == null: continue
		var q := Vector2(p.x, p.z)
		for i: int in cell:
			var f: Dictionary = faces[i]
			var h: float = p.y - float(f.y)
			if h < .06 or h > HEAD: continue
			var ab: Vector2 = f.b - f.a
			var t: float = (q - f.a).dot(ab) / maxf(1e-6, ab.length_squared())
			if t < 0.0 or t > 1.0: continue
			var out: float = (q - f.a - ab * t).dot(f.right)
			if out < 1.75 or out > 2.0 + float(f.width): continue
			var k := "%s|%s" % [kind, f.road]
			if not on_platform.has(k): on_platform[k] = {n = 0, worst = 0.0, point = p}
			on_platform[k].n += 1
			if h > on_platform[k].worst: on_platform[k].worst = h; on_platform[k].point = p

func _under_ballast(p: Vector3) -> bool:
	for i: int in scan._near(p.x, p.z):
		var a: Vector2 = scan.seg_a[i]; var ab: Vector2 = scan.seg_b[i] - a
		var t := clampf((Vector2(p.x, p.z) - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.y > lerpf(scan.seg_y[i].x, scan.seg_y[i].y, t) + Scan.RAIL_TOP - .25: return false
	return true

func _at_crossing(p: Vector3) -> bool:
	for job: Dictionary in crossings:
		var d := Vector2(p.x - job.point.x, p.z - job.point.z)
		if d.length_squared() > 3600.0: continue
		var f := Vector2(job.forward.x, job.forward.z).normalized()
		if absf(d.dot(f.orthogonal())) < maxf(12.0, float(job.width) * .5 + 6.0): return true
	return false

## The gates, posts and lodge of the level crossings (the road and its deck cross the track by design).
func _gates(codes: PackedStringArray, radius: float) -> void:
	for job: Dictionary in crossings:
		if not _near_any(job.point.x, job.point.z, 1): continue
		var basis := Basis.looking_at(job.forward, Vector3.UP)
		for g: Dictionary in job.get("gates", []):
			for u in 13:
				var x: float = lerpf(float(g.x), -float(g.x), u / 12.0)
				_points(PackedVector3Array([job.point + basis * Vector3(x, Scan.RAIL_TOP + 1.0, float(g.z))]), "crossing gate")
		if (job.get("lodge", []) as Array).size() >= 2:
			var pts := PackedVector3Array()
			for x in [-2.6, 0.0, 2.6]:
				for z in [-2.6, 0.0, 2.6]: pts.append(job.point + basis * Vector3(float(job.lodge[0]) + x, Scan.RAIL_TOP + 1.5, float(job.lodge[1]) + z))
			_points(pts, "crossing lodge")
