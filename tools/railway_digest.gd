extends SceneTree
## A fingerprint of the railway as built: a hash of every node, track, switch, signal, depot,
## station, single-line section, speed zone and of the scenery data (alignment, frames, lines),
## order included. Two versions of the code that print the same lines build the same railway to
## the bit. Used to show that a new line's switch, off, changes nothing (docs/chennai/map.md).
##   TRAIN_GAME_NATIVE_CORE=1 godot --headless --path . --script res://tools/railway_digest.gd [-- --on=chennai_line] [--out=FILE]
static var Kerala = load("res://sim/layouts/kerala_coast.gd")

static func _hash(value: Variant) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256); h.update(var_to_bytes(value))
	return h.finish().hex_encode()

static func of(w: RailWorld) -> Dictionary:
	var parts := {nodes = w.graph.nodes, edges = w.graph.edges, switches = w.graph.switches, metric_nodes = w.graph.metric_nodes, signals = w.signals,
		automatic_signals = w.automatic_signals, depots = w.depots, stations = w.stations, single_line_sections = w.single_line_sections,
		timed_limits = w.timed_limits, foul_rows = w.foul_rows, scenery = w.scenery}
	var out := {}
	for name: String in parts: out[name] = "%d %s" % [parts[name].size(), _hash(parts[name])]
	return out

func _init() -> void:
	var file := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--on="):
			for name in a.trim_prefix("--on=").split(","): Kerala.set(name, true)
		elif a.begins_with("--out="): file = a.trim_prefix("--out=")
	var text := ""
	for boundary in [true, false]:
		var w: RailWorld = Kerala.build(boundary)
		var d := of(w)
		for name: String in d: text += "portals=%s %s %s\n" % [boundary, name, d[name]]
	print(text)
	if not file.is_empty():
		var f := FileAccess.open(file, FileAccess.WRITE); f.store_string(text); f.close()
	quit(0)
