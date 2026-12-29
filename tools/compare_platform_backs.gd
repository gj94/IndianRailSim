extends SceneTree
## What the strips of floor behind the platforms (game/platform_back.gd, docs/platform-width.md) do to the scenery
## beside them: every scenery tile a strip reaches is built twice, headless, with the clearance as it is and with one
## that knows no strips, and everything planted, placed or built is compared.
##   <godot console> --headless --path . --script res://tools/compare_platform_backs.gd [-- --shard=0/4 --tiles=x:z;x:z --control --list=20]
## A plant on the strip or at its very edge has to go; anything else that goes, comes or moves is a fault. Prints a
## line a tile where something differs and FAULTS at the end. --control compares a tile with itself.
const EDGE_OF_IT := 6.0     # (the widest room a plant or bush asks for from a platform)
var args := {}
var world: RailWorld
var wv

func _initialize() -> void: call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args(): args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else "1"
	# The library notes what is planted before it makes the batches (which cannot be read back without a window).
	var swapped := GDScript.new()
	var source := FileAccess.get_file_as_string("res://game/scenery_library.gd").replace("\r\n", "\n")
	var head := source.find("\nfunc flush(")
	var body := source.find("\n", head + 1)
	if head < 0: printerr("no flush() in scenery_library.gd"); quit(2); return
	swapped.source_code = source.substr(0, body) + "\n\tif Engine.has_meta(\"planted\"): (Engine.get_meta(\"planted\") as Array).append([placements.duplicate(true), far_placements.duplicate(true)])" + source.substr(body)
	if swapped.reload() != OK: printerr("scenery_library.gd does not compile with the note"); quit(2); return
	swapped.take_over_path("res://game/scenery_library.gd")
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES", "1")
	world = load("res://sim/layouts/kerala_coast.gd").build(true)
	var stand_in := Train.new("COMPARE", 20.0); stand_in.lifecycle = "active"
	world.trains.clear(); world.trains[stand_in.id] = stand_in
	var road: String = world.stations[0].platform_tracks[0]
	world.place_train(stand_in, road, world.graph.edges[road].length * .5, 1)
	var stage := Node3D.new(); root.add_child(stage)
	wv = load("res://game/geographic_world.gd").new(); wv.selected_train = stand_in.id
	wv.build(world, stage)
	var Clearance = load("res://game/vegetation_clearance.gd"); var Prepared = load("res://game/prepared_scenery.gd")
	var Back = load("res://game/platform_back.gd"); var Bands = load("res://game/station_platform_bands.gd"); var Side = load("res://game/lineside_furniture_view.gd")
	var two := []; var states := []
	for backs: bool in [true, bool(args.has("control"))]:
		var c = Clearance.build(world)
		var boards = load("res://game/track_speed_board_view.gd").new(world, c)
		Prepared.add_boards(c, boards)
		wv.geo.vegetation_clearance = c
		var side = Side.new(world, wv.geo, c)
		states.append(var_to_str(side.state()).hash())
		Prepared.add_lineside(c, side); two.append(c)
		if backs: Clearance.add_backs(c, world)
	print("LINESIDE posts and boards ", "the same" if states[0] == states[1] else "DIFFER")
	var strips = load("res://game/geographic_scenery_occupancy.gd").new(); var keys := {}
	for station: Dictionary in world.stations:
		if station.get("platform_tracks", []).is_empty(): continue
		for face: Dictionary in Bands.faces(station):
			for piece: Array in Back.pieces(Back.strip(station, face.edge, face.platform_side)):
				var ring := PackedVector2Array()
				for corner: Array in [[piece[0], 0.0], [piece[1], 0.0], [piece[1], piece[3]], [piece[0], piece[2]]]:
					if corner[1] == 0.0 and ring.size() > 1: continue
					var p: Vector3 = world.graph.position(face.edge, corner[0]) + world.graph.tangent(face.edge, corner[0], 1).cross(Vector3.UP) * face.platform_side * (2.02 + face.platform_width + corner[1])
					ring.append(Vector2(p.x, p.z))
					for dx in [-10, 10]:
						for dz in [-10, 10]: keys[Vector2i(floori((p.x + dx) / 512), floori((p.z + dz) / 512))] = station.code
				strips.add_polygon(ring, 0.0)
	var tiles: Array = keys.keys(); tiles.sort()
	if args.has("tiles"):
		tiles = []
		for text: String in str(args.tiles).split(";", false): tiles.append(Vector2i(text.get_slice(":", 0).to_int(), text.get_slice(":", 1).to_int())); keys[tiles[-1]] = keys.get(tiles[-1], "?")
	var shard: PackedStringArray = str(args.get("shard", "0/1")).split("/")
	var faults := 0; var gone_all := 0; var done := 0; var began := Time.get_ticks_msec()
	for i in tiles.size():
		if i % int(shard[1]) != int(shard[0]): continue
		var key: Vector2i = tiles[i]; var seen := []
		for c in two:
			wv.geo.vegetation_clearance = c
			var data = wv._worker_data()
			var chunk = load("res://game/geographic_scenery_chunk.gd").new(data.geo, data.materials, data.assets) if data is Object and "geo" in data else load("res://game/geographic_scenery_chunk.gd").new(wv.geo, wv.materials, wv.assets)
			var notes := []; Engine.set_meta("planted", notes)
			var made: Dictionary = chunk.build(key)
			Engine.remove_meta("planted")
			var things := {}
			for note: Array in notes:
				for k in 2:
					for kind: String in note[k]:
						for pose: Transform3D in note[k][kind]:
							var name := "%s%s %.2f %.2f" % ["far " if k == 1 else "", kind, pose.origin.x + key.x * 512, pose.origin.z + key.y * 512]
							things[name] = Vector2(pose.origin.x + key.x * 512, pose.origin.z + key.y * 512)
			for b: Dictionary in chunk.rendered_buildings: things["building " + str(b.id)] = b.centre + Vector2(key) * 512
			things["infill"] = Vector2.INF; seen.append(things)
			made.node.free()
		var gone := []; var wrong := []
		for name: String in seen[1]:
			if seen[0].has(name): continue
			gone.append(name)
			if name.begins_with("building ") or strips.clear_wide(seen[1][name], EDGE_OF_IT): wrong.append("- " + name)
		for name: String in seen[0]:
			if not seen[1].has(name): wrong.append("+ " + name)
		done += 1; gone_all += gone.size(); faults += wrong.size()
		if not gone.is_empty() or not wrong.is_empty(): print("TILE %d:%d %s  %d things, gone %d, faults %d  %s" % [key.x, key.y, keys[key], seen[1].size(), gone.size(), wrong.size(), wrong.slice(0, int(args.get("list", "4")))])
	print("COMPARED %d of %d tiles, gone from the strips %d, FAULTS %d  (%.0f s)" % [done, tiles.size(), gone_all, faults, (Time.get_ticks_msec() - began) * .001])
	quit(0 if faults == 0 else 1)
