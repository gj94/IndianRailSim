extends SceneTree
## Headless test runner. Runs every tests/test_*.gd file.
## Each test file extends RefCounted and defines test_* methods that return
## true on pass, or a String describing the failure.
##
## Run: godot --headless --path . --script res://tests/run_tests.gd

func _initialize() -> void:
	# Scene fixtures need an initialized main loop and root viewport.
	call_deferred("run_tests")

func run_tests() -> void:
	var timings := []
	var filter := ""
	# --shard=i/n runs every n-th test file starting at i (0-based), so
	# tools/run-tests-parallel.ps1 can spread files over several processes.
	var shard := 0
	var shards := 1
	var files_arg := ""
	# --method=part runs only the test methods whose names contain it.
	var method := ""
	# --whole-map starts every test on the railway the game ships, further lines and
	# all, instead of R101's: the station, platform and signal rules asked of every
	# station there is. Tests about R101's own figures fail on it, rightly.
	var whole := "--whole-map" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="): filter=arg.trim_prefix("--filter=")
		if arg.begins_with("--shard="):
			var parts: PackedStringArray=arg.trim_prefix("--shard=").split("/")
			shard=int(parts[0]);shards=maxi(1,int(parts[1]))
		if arg.begins_with("--files="): files_arg=arg.trim_prefix("--files=")
		if arg.begins_with("--method="): method=arg.trim_prefix("--method=")
	var failures := 0
	var passes := 0
	var dir := DirAccess.open("res://tests")
	var names: Array=Array(dir.get_files()).filter(func(f):return f.begins_with("test_") and f.ends_with(".gd"))
	names.sort()
	if not files_arg.is_empty():
		var wanted: Array=Array(files_arg.split(","))
		names=names.filter(func(f):return f in wanted)
	var index := -1
	for file in names:
		index += 1
		if files_arg.is_empty() and index % shards != shard: continue
		if not filter.is_empty() and not file.contains(filter): continue
		var script = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			failures += 1
			printerr("FAIL %s  does not compile" % file)
			continue
		var suite = script.new()
		for m in suite.get_method_list():
			var name: String = m.name
			if not name.begins_with("test_") or (not method.is_empty() and not name.contains(method)):
				continue
			var start := Time.get_ticks_usec()
			# The new day's railway (five further lines) is the default since M5; the
			# tests pin today's (R101) railway, so each starts on it. Tests of the new
			# lines switch them on themselves.
			preload("res://sim/layouts/kerala_coast.gd").todays_railway(not whole)
			var result = suite.call(name)
			timings.append({test=file+"::"+name,seconds=(Time.get_ticks_usec()-start)/1000000.0})
			if timings[-1].seconds>2: print("SLOW %s %.2fs" % [timings[-1].test,timings[-1].seconds])
			if typeof(result) == TYPE_BOOL and result:
				passes += 1
			else:
				failures += 1
				printerr("FAIL %s::%s  %s" % [file, name, str(result)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--timings="):
			timings.sort_custom(func(a,b):return a.seconds>b.seconds)
			FileAccess.open(arg.trim_prefix("--timings="),FileAccess.WRITE).store_string(JSON.stringify(timings,"\t"))
	print("Tests: %d passed, %d failed" % [passes, failures])
	quit(1 if failures > 0 else 0)
