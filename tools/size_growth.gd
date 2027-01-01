extends SceneTree
## How the railway grows with more lines (docs/chennai/engine.md, "Size"): the made-up suburban lines of
## tools/suburban_load.gd added one by one to the whole railway, and the table of ways between lines
## (sim/line_frames.gd network) for made-up maps of more lines and crossovers.
##   <godot> --headless --path . --script res://tools/size_growth.gd -- --work=<folder> [--lines=0,2,4,8] [--ways] [--apart=40]
const Load := preload("res://tools/suburban_load.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")

func _initialize() -> void: call_deferred("run")
func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	preload("res://sim/prepared_railway.gd").off = true
	Kerala.todays_railway(false)
	for count in option("lines", "0,2,4,8").split(",", false):
		var files: Array[String] = []
		for k in int(count):
			var path := option("work").path_join("size_%d.json" % k)
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(JSON.stringify(Load.line(k, 430000.0 + k * (float(option("apart", "40")) - 40.0), -250000.0))); file.close()
			files.append(path)
		Kerala.test_lines = files
		var memory := OS.get_static_memory_usage()
		var began := Time.get_ticks_msec()
		var w := Kerala.build(true)
		var built := Time.get_ticks_msec() - began
		began = Time.get_ticks_msec()
		var signature := Snapshot.signature(w)
		var signed := Time.get_ticks_msec() - began
		began = Time.get_ticks_msec()
		var bytes := var_to_bytes(Snapshot.capture(w))
		var metres := 0.0
		for e in w.graph.edges.values(): metres += e.length
		print("SIZE lines=%s track=%.0f km edges=%d signals=%d stations=%d build=%d ms signature=%d ms empty save=%.2f MB (%.2f packed) memory=%.0f MB frames=%d KB" % [count, metres / 1000.0, w.graph.edges.size(), w.signals.size(), w.stations.size(), built, signed, bytes.size() / 1e6, bytes.compress(FileAccess.COMPRESSION_ZSTD).size() / 1e6, (OS.get_static_memory_usage() - memory) / 1e6, var_to_bytes(w.scenery.frames).size() / 1000])
		w = null
	if "--ways" in OS.get_cmdline_user_args():
		for shape in [[15, 0], [25, 0], [25, 20], [25, 40], [25, 80], [25, 160]]:
			var specs := []
			for k in int(shape[0]):
				specs.append({slot = k, base = k * 400000.0, length = 60000.0, links = [] if k == 0 else [{end = "start", slot = k - 1, s = (k - 1) * 400000.0 + 30000.0, out = 1.0}]})
			for i in int(shape[1]):
				var k: int = 1 + i % (int(shape[0]) - 1)
				specs[k].links.append({end = "point", at = k * 400000.0 + 5000.0 + 200.0 * i, own_out = -1.0, slot = k - 1, s = (k - 1) * 400000.0 + 40000.0 + 100.0 * i, out = 1.0, shut = "out"})
			var began := Time.get_ticks_usec()
			var net := Frames.network(specs)
			print("WAYS lines=%d crossovers=%d: %.1f ms, table %d numbers" % [shape[0], shape[1], (Time.get_ticks_usec() - began) / 1000.0, net.size()])
	quit()
