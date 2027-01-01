extends SceneTree
## A fingerprint of a railway and of a stretch of its day, to show that a change to the
## builder or the dispatcher leaves a railway exactly as it was (docs/chennai/engine.md).
##   <godot> --headless --path . --script res://tools/railway_print.gd -- --output=<file.json>
##     [--railway=whole|r101]            the railway the game ships (default), or R101's
##     [--state=<file.bin> --seconds=600 [--dt=0.0333]]   and this saved state run on that long
## Every field the build leaves (prepared_railway.gd WORLD and GRAPH) is hashed by its bytes, in the
## order it was made; two files of the same railway are equal to the last bit.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Prepared := preload("res://sim/prepared_railway.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")

func _initialize() -> void: call_deferred("run")

func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback

static func digest(value) -> String:
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(value))
	return hash.finish().hex_encode().left(24)

static func fingerprint(w: RailWorld) -> Dictionary:
	var out := {}
	for name: String in Prepared.GRAPH: out["graph." + name] = digest(w.graph.get(name))
	for name: String in Prepared.WORLD:
		if name in ["scenery", "_route_options_cache"]: continue
		out["world." + name] = digest(w.get(name))
	for key in w.scenery: out["scenery." + str(key)] = digest(w.scenery[key])
	out.signature = Snapshot.signature(w)
	return out

func run() -> void:
	Prepared.off = true
	Kerala.todays_railway(option("railway", "whole") == "r101")
	var began := Time.get_ticks_msec()
	var w: RailWorld = Kerala.build(true)
	var report := {edges = w.graph.edges.size(), nodes = w.graph.nodes.size(), signals = w.signals.size(), stations = w.stations.size(), print = fingerprint(w)}
	print("built in %d ms, %d edges" % [Time.get_ticks_msec() - began, report.edges])
	if not option("state").is_empty():
		var read: Dictionary = preload("res://persistence/prepared_state.gd").read(option("state"))
		if not read.ok: printerr(read.reason); quit(1); return
		var restored: Dictionary = Snapshot.restore(read.data)
		if not restored.ok: printerr(restored.reason); quit(1); return
		w = restored.world
		w.simulation_workers = 0
		w.dispatcher().predictive.asynchronous = false
		var dt := float(option("dt", "0.0333333333"))
		var steps := int(float(option("seconds", "600")) / dt)
		var hashes := []
		for i in steps:
			w.step(dt)
			if (i + 1) % int(60.0 / dt) == 0: hashes.append(digest(Snapshot.capture(w)))
		report.run = {state = option("state").get_file(), steps = steps, trains = w.active_trains().size(), minutes = hashes, end = digest(Snapshot.capture(w))}
	FileAccess.open(option("output"), FileAccess.WRITE).store_string(JSON.stringify(report, "\t", false) + "\n")
	print("written ", option("output"))
	quit()
