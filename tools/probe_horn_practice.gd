extends SceneTree
## Runs the shipped day headless from a prepared state and prints every horn the
## practice (game/horn_practice.gd) would sound, for every active train as if all
## were heard, with the time each poll took. Nothing is rendered or played.
##   <godot> --headless --path . --script res://tools/probe_horn_practice.gd -- [--clock=08:00] [--minutes=10] [--train=K1] [--step=0.25]
## HORN lines: clock, train, automatic, kind, place, speed km/h, chainage of the head.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Practice := preload("res://game/horn_practice.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var text := "08:00"; var minutes := 10.0; var only := ""; var dt := .25
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--clock="): text = arg.trim_prefix("--clock=")
		if arg.begins_with("--minutes="): minutes = float(arg.trim_prefix("--minutes="))
		if arg.begins_with("--train="): only = arg.trim_prefix("--train=")
		if arg.begins_with("--step="): dt = float(arg.trim_prefix("--step="))
	var directory := "res://data/timetables/round_the_clock/times"
	var clock := Clock.parse_time(text)
	var id := "T%06d" % (roundi(clock / 300.0) * 300)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	var w: RailWorld = restored.world
	w.simulation_workers = 0
	var practice := Practice.new()
	var began := Time.get_ticks_usec()
	practice.set_maps(Practice.read_maps())
	print("MAPS crossings=", practice.crossings.size(), " tunnels=", practice.tunnels.size(), " read_ms=", (Time.get_ticks_usec() - began) / 1000.0)
	var polls := PackedFloat64Array()
	var counts := {}
	var steps := int(minutes * 60.0 / dt)
	for i in steps:
		w.step(dt)
		var now_ms := int(w.time * 1000.0)
		var t0 := Time.get_ticks_usec()
		practice.begin()
		var fired := []
		for t: Train in w.trains.values():
			if t.lifecycle != "active": continue
			if not only.is_empty() and t.id != only: continue
			var blast: Dictionary = practice.poll(w, t, true, now_ms)
			if not blast.is_empty(): fired.append([t, blast])
		polls.append((Time.get_ticks_usec() - t0) / 1000.0)
		for pair in fired:
			var t: Train = pair[0]; var blast: Dictionary = pair[1]
			var e: Dictionary = w.graph.edges[t.path[0].edge]
			var c: float = lerpf(e.chainage_start, e.chainage_end, t.head_s / e.length)
			counts[blast.kind] = int(counts.get(blast.kind, 0)) + 1
			print("HORN %s %-6s auto=%s %-16s %-22s %5.1f km/h  km %.3f  dir %d" % [w.clock_text(), t.id, t.automatic, blast.kind, blast.place, t.speed * 3.6, c / 1000.0, t.path[0].dir])
	# One walk of the way ahead for every active train, timed alone.
	var walks := PackedFloat64Array()
	for t: Train in w.trains.values():
		if t.lifecycle != "active": continue
		var state = practice._states.get(t.id)
		if state == null: continue
		var t1 := Time.get_ticks_usec()
		practice._walk(w, t, state)
		walks.append((Time.get_ticks_usec() - t1) / 1000.0)
	var ws := Array(walks); ws.sort()
	if not ws.is_empty(): print("COST one walk: median_ms=", snappedf(ws[ws.size() / 2], .001), " worst_ms=", snappedf(ws[-1], .001), " walks=", ws.size())
	var sorted := Array(polls); sorted.sort()
	var mean := 0.0
	for v in sorted: mean += v
	print("COST all-trains poll: mean_ms=", snappedf(mean / sorted.size(), .001), " p99_ms=", snappedf(sorted[int(sorted.size() * .99)], .001), " worst_ms=", snappedf(sorted[-1], .001), " polls=", sorted.size())
	print("COUNTS ", counts)
	quit()
