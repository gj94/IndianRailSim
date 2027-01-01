extends SceneTree
## The works beside the railway into Chennai by the shared tools' own rules, into files of their own beside the shared ones
## (game/scenery_tables.gd), which stay as they are:
##   <godot> --headless --path . --script res://tools/maps/chennai_works.gd -- flyovers|bridges|ends|roads
##       flyovers  tools/build_flyover_works.gd     -> assets/open_trackside/works/flyover_works-chennai.json
##       bridges   tools/build_rail_bridges.gd      -> rail_bridges-chennai.json
##       ends      tools/build_bridge_end_banks.gd  -> bridge_ends-chennai.json
##       roads     tools/check_road_render_geometry.gd: the roads as they are drawn -> .local/road-render-chennai.jsonl, for the audits
## In that order, as each reads the one before. The tool's text is run with other places for its input and output; a line
## that is no longer there stops it, so a change to the tool cannot go by unseen. docs/chennai/scenery.md has all steps.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const HEAD := "const _Tables := preload(\"res://game/scenery_tables.gd\")\nconst _Chennai := preload(\"res://tools/maps/chennai_crossings.gd\")\nvar _slots := _Chennai.slots()\nfunc _ours(s: float) -> bool: return _slots.has(_Chennai.slot_of(s))\n"
const GEO := "geo.install_railway(world)"      # (after it geo.station_sites and the rest come; the heights are in by then)
const PROFILES := "geo.road_profiles = preload(\"res://game/geographic_road_profiles.gd\").new()"
const TOOLS := {
	flyovers = ["res://tools/build_flyover_works.gd", [
		["FileAccess.open(Works.FILE,", "FileAccess.open(_Tables.beside(Works.FILE),"],
		["for id: String in by: rows", "for id: String in by.keys().filter(func(o): return _ours(world.graph.edges[o].chainage_start) or by[o].any(func(p): return _ours(world.graph.edges[p.under].chainage_start))): rows"]]],
	bridges = ["res://tools/build_rail_bridges.gd", [
		["FileAccess.open(Works.FILE,", "FileAccess.open(_Tables.beside(Works.FILE),"],
		[PROFILES, "pass"],
		["FileAccess.get_file_as_string(Works.FILE)).bridges:", "FileAccess.get_file_as_string(Works.FILE)).bridges + _Tables.more(Works.FILE).get(\"bridges\", []):"],
		["for span: Dictionary in geo.bridges:", "for span: Dictionary in geo.bridges.filter(func(b): return _ours(b.start)):"]]],
	ends = ["res://tools/build_bridge_end_banks.gd", [
		["FileAccess.open(Ends.FILE,", "FileAccess.open(_Tables.beside(Ends.FILE),"],
		[PROFILES, "pass"],
		["for id: String in world.graph.edges:\n\t\tvar e: Dictionary = world.graph.edges[id]\n\t\tfor key in range(", "for id: String in world.graph.edges:\n\t\tvar e: Dictionary = world.graph.edges[id]\n\t\tif not _ours(e.chainage_start): continue\n\t\tfor key in range("],
		["hills = hills}", "hills = []}"]]],
	roads = ["res://tools/check_road_render_geometry.gd", [
		["geo.road_profiles=preload(\"res://game/geographic_road_profiles.gd\").new()", "pass"],
		["\"res://.local/road-render-triangles.jsonl\"", "\"res://.local/road-render-chennai.jsonl\""],
		["for key in geo.tile_keys:", "for key in JSON.parse_string(FileAccess.get_file_as_string(_Chennai.TILES)).scenery_tiles.map(func(k): return Vector2i(int(k[0]), int(k[1]))):"],
		# The tool is older than two of the calls that road bridges make and than what hangs on the tile itself.
		["\tfunc beam(_kind,_a", "\tfunc quad_colours(_kind,_points,_normals,_colours,_uv):pass\n\tfunc quad_normals(_kind,_points,_normals,_color,_uv):pass\n\tfunc beam(_kind,_a"],
		["\t\tchunk.batch=Capture.new()\n", "\t\tchunk.batch=Capture.new();chunk.root=Node3D.new()\n"],
		["\t\ttiles+=1\n", "\t\tchunk.root.free();tiles+=1\n"],
		["\"--all\" in OS.get_cmdline_user_args()", "true"]]],
}
var tool

func _initialize() -> void:
	Kerala.chennai_line = true
	for name in OS.get_cmdline_user_args():
		if name.begins_with("--"): continue   # (the tool reads its own options)
		if not TOOLS.has(name): push_error("no such step: " + name); quit(1); return
		var text := FileAccess.get_file_as_string(TOOLS[name][0]).replace("\r\n", "\n")
		var changes: Array = [["extends SceneTree\n", "extends RefCounted\n" + HEAD], ["func _initialize() -> void:" + ("\n\t" if name == "roads" else " ") + "call_deferred(\"run\")\n", ""], ["\tquit()\n", "\treturn\n"], ["quit(2);", ""],
			[GEO, GEO + "; _Tables.add(geo)"]] + TOOLS[name][1]
		for change: Array in changes:
			if change[0] == "quit(2);" and not text.contains(change[0]): continue
			if text.count(change[0]) != 1: push_error("%s: %d times: %s" % [name, text.count(change[0]), change[0]]); quit(1); return
			text = text.replace(change[0], change[1])
		var script := GDScript.new(); script.source_code = text
		if script.reload() != OK: quit(1); return
		var began := Time.get_ticks_msec()
		tool = script.new(); tool.run()
		print("CHENNAI_WORKS %s in %.0f s" % [name, (Time.get_ticks_msec() - began) * .001])
	quit()
