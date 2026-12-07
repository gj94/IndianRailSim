extends SceneTree
## What an autosave's capture costs on the main thread (4 Dec 2026): loads a prepared time,
## then times Snapshot.capture and its parts.
##   --clock=08:00 [--times=res://data/timetables/round_the_clock/times]
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
func _initialize() -> void:call_deferred("run")
func _ms(since: int) -> float:return (Time.get_ticks_usec() - since) * .001
func run() -> void:
	var directory := "res://data/timetables/round_the_clock/times"
	var text := "08:00"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--times="):directory = arg.trim_prefix("--times=")
		if arg.begins_with("--clock="):text = arg.trim_prefix("--clock=")
	var clock := Clock.parse_time(text)
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	if not restored.ok:print("CAPTURE LOAD FAILED ", restored.get("reason", "")); quit(); return
	var w: RailWorld = restored.world
	for i in 60:w.step(1.0 / 30.0)
	for round in 3:
		var t := Time.get_ticks_usec()
		var snap: Dictionary = Snapshot.capture(w)
		print("CAPTURE %s round %d: whole capture %.1f ms (%d trains in the world, %d active)" % [text, round + 1, _ms(t), w.trains.size(), w.active_trains().size()])
	# As the game's autosave captures: the first fills the cache, the rest reuse it.
	var cache := {}
	for round in 4:
		for i in 300:w.step(1.0 / 30.0)
		var t := Time.get_ticks_usec()
		Snapshot.capture(w, {}, cache)
		print("CAPTURE %s cached round %d: %.1f ms (%d trains kept)" % [text, round + 1, _ms(t), cache.size()])
	# Parts, by the same calls capture makes.
	var t0 := Time.get_ticks_usec()
	var by_field := {}
	for t: Train in w.trains.values():
		for key in Snapshot.TRAIN:
			var s := Time.get_ticks_usec()
			var value = t.get(key)
			if value is Dictionary or value is Array:value = value.duplicate(true)
			by_field[key] = int(by_field.get(key, 0)) + Time.get_ticks_usec() - s
	print("CAPTURE train fields %.1f ms" % _ms(t0))
	var rows := []
	for key in by_field:rows.append([by_field[key] * .001, key])
	rows.sort();rows.reverse()
	for row in rows.slice(0, 6):print("CAPTURE   train.%-22s %.1f ms" % [row[1], row[0]])
	t0 = Time.get_ticks_usec();var a = Snapshot.fields(w, Snapshot.WORLD);print("CAPTURE world fields %.1f ms" % _ms(t0))
	var wrows := []
	for key in Snapshot.WORLD:
		var s := Time.get_ticks_usec()
		var value = w.get(key)
		if value is Dictionary or value is Array:value = value.duplicate(true)
		wrows.append([(Time.get_ticks_usec() - s) * .001, key])
	wrows.sort();wrows.reverse()
	for row in wrows.slice(0, 5):print("CAPTURE   world.%-22s %.1f ms" % [row[1], row[0]])
	t0 = Time.get_ticks_usec();a = Snapshot.fields(w.dispatcher(), Snapshot.DISPATCH);print("CAPTURE dispatcher fields %.1f ms" % _ms(t0))
	t0 = Time.get_ticks_usec();a = w.dispatcher().predictive.checkpoint() if w.dispatcher().predictive.enabled else null;print("CAPTURE predictive checkpoint %.1f ms" % _ms(t0))
	t0 = Time.get_ticks_usec();var bytes := var_to_bytes(Snapshot.capture(w));print("CAPTURE capture + var_to_bytes %.1f ms, %.1f MB" % [_ms(t0), bytes.size() / 1048576.0])
	quit()
