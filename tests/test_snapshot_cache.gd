extends RefCounted
## The autosave's cached capture (sim/world_snapshot.gd `cache`) must equal a full capture.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_train_that_changes_while_waiting_is_copied_again", "test_cached_capture_equals_a_full_capture_as_the_day_runs", "test_cached_capture_restores_to_the_same_railway"]
const Times := preload("res://persistence/railway_times.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")

func _world(clock: float) -> RailWorld:
	# The installed day runs on the railway with the five further lines on.
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var directory := "res://data/timetables/round_the_clock/times"
	var id := "T%06d" % roundi(clock)
	var restored: Dictionary = Times.load_state({id=id, file=id + ".bin", clock=clock, sha256=FileAccess.get_sha256(directory.path_join(id + ".bin"))}, directory)
	return restored.world if restored.ok else null

func test_cached_capture_equals_a_full_capture_as_the_day_runs():
	var w := _world(28800.0)
	if w == null:return "The 08:00 state did not load"
	var cache := {}
	var reused_most := 0
	for round in 6:
		# Two simulated minutes between captures: trains enter, finish and exchange passengers.
		for i in 3600:w.step(1.0 / 30.0)
		var full: Dictionary = Snapshot.capture(w)
		var kept_before := cache.size()
		var cached: Dictionary = Snapshot.capture(w, {}, cache)
		if var_to_bytes(cached) != var_to_bytes(full):return "Cached capture differs from a full capture in round %d" % round
		reused_most = maxi(reused_most, kept_before)
	if reused_most < 200:return "The cache held only %d trains: nothing was reused" % reused_most
	return true

func test_cached_capture_restores_to_the_same_railway():
	var w := _world(28800.0)
	if w == null:return "The 08:00 state did not load"
	var cache := {}
	Snapshot.capture(w, {}, cache)
	for i in 900:w.step(1.0 / 30.0)
	var cached: Dictionary = Snapshot.capture(w, {}, cache)
	var again: Dictionary = Snapshot.restore(cached)
	if not again.ok:return "A cached capture did not restore: " + str(again.reason)
	if var_to_bytes(Snapshot.capture(again.world)) != var_to_bytes(Snapshot.capture(w)):return "The restored railway differs"
	return true

func test_a_train_that_changes_while_waiting_is_copied_again():
	var w := _world(28800.0)
	if w == null:return "The 08:00 state did not load"
	var cache := {}
	Snapshot.capture(w, {}, cache)
	var waiting: Train = null
	for t: Train in w.trains.values():
		if t.lifecycle == "scheduled":waiting = t;break
	if waiting == null:return "No scheduled train at 08:00"
	waiting.passengers["probe"] = 7          # an in-place change no setter sees
	var cached: Dictionary = Snapshot.capture(w, {}, cache)
	if var_to_bytes(cached) != var_to_bytes(Snapshot.capture(w)):return "An in-place change to a waiting train was missed"
	return true
