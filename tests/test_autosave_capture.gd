extends RefCounted
## A save's capture on several threads with copies kept ahead (game/autosave_capture.gd) is the simulation's own, byte for byte.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_capture_is_not_touched_by_what_happens_after_it", "test_a_save_is_whole_while_the_railway_runs_on_and_when_the_player_leaves", "test_another_railway_starts_afresh", "test_doors_worked_by_hand_and_changes_no_setter_sees", "test_equal_to_a_full_capture_as_the_day_runs", "test_every_optional_part_is_in_it"]
const Times := preload("res://persistence/railway_times.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Capture := preload("res://game/autosave_capture.gd")
const Passengers := preload("res://sim/passenger_service.gd")

func _world() -> RailWorld:
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var directory := "res://data/timetables/round_the_clock/times"
	var restored: Dictionary = Times.load_state({id="T043500", file="T043500.bin", clock=43500.0, sha256=FileAccess.get_sha256(directory.path_join("T043500.bin"))}, directory)
	return restored.world if restored.ok else null

func test_it_knows_every_field_the_simulation_saves():
	return true if Capture.known() else "sim/world_snapshot.gd saves other fields than game/autosave_capture.gd: saves fall back to the slow capture"

func test_equal_to_a_full_capture_as_the_day_runs():
	var w := _world()
	if w == null: return "The 12:05 state did not load"
	var keep := Capture.new()
	var session := {player = "x", list = [1, 2.5, {"a": Vector3.ONE}]}
	var exchanging := 0
	for round in 6:
		# Copies made ahead go stale while trains run, stop and exchange passengers.
		if round > 0:
			for i in 2000:
				if keep.warm(w, 500): break
		for i in ([1, 30, 900, 1800, 7, 3600][round]): w.step(1.0 / 30.0)
		for t: Train in w.trains.values(): exchanging += int(not t.passengers.is_empty() and t.passengers.phase in Passengers.DOOR_PHASES)
		if var_to_bytes(keep.capture(w, session)) != var_to_bytes(Snapshot.capture(w, session)): return "Differs from a full capture in round %d" % round
	if exchanging < 6: return "Hardly a train was exchanging passengers: nothing was tried"
	return true

func test_a_capture_is_not_touched_by_what_happens_after_it():
	var w := _world()
	if w == null: return "The 12:05 state did not load"
	var keep := Capture.new()
	var first: Dictionary = keep.capture(w, {})
	var before := var_to_bytes(first).hex_encode().sha256_text()
	for i in 3600: w.step(1.0 / 30.0)
	keep.warm(w, 1000000); keep.capture(w, {})
	if var_to_bytes(first).hex_encode().sha256_text() != before: return "A save being written changed with the railway"
	var again: Dictionary = Snapshot.restore(first)
	return true if again.ok else "It does not load: " + str(again.reason)

func test_doors_worked_by_hand_and_changes_no_setter_sees():
	var w := _world()
	if w == null: return "The 12:05 state did not load"
	var keep := Capture.new(); keep.capture(w, {})
	var t: Train = null
	for x: Train in w.trains.values():
		if x.lifecycle == "active" and not x.passengers.is_empty() and x.passengers.phase == "riding": t = x; break
	if t == null: return "No riding train"
	Passengers._begin(t, 1, 3, {road = t.path[0].edge, side = 1, name = "X", major = false})
	t.automatic = false; w.door_control_train = t.id; t.passengers.held = true; t.passengers.elapsed = 8.0
	for e: Dictionary in t.passengers.events:
		if e.begin < 8.0: e.state = 1
	if var_to_bytes(keep.capture(w, {})) != var_to_bytes(Snapshot.capture(w)): return "Open doors were missed"
	var closed: Dictionary = Passengers.close_doors(w, t)
	if not closed.ok: return "The doors did not close: " + str(closed.reason)
	if var_to_bytes(keep.capture(w, {})) != var_to_bytes(Snapshot.capture(w)): return "Closing the doors was missed"
	for x: Train in w.trains.values():
		if x.lifecycle == "scheduled": x.passengers["probe"] = 7; x.depot["probe"] = 1; break
	if var_to_bytes(keep.capture(w, {})) != var_to_bytes(Snapshot.capture(w)): return "A change to a waiting train was missed"
	return true

func test_another_railway_starts_afresh():
	var a := _world(); var b := _world()
	if a == null or b == null: return "The 12:05 state did not load"
	var keep := Capture.new(); keep.capture(a, {})
	for i in 900: b.step(1.0 / 30.0)
	return true if var_to_bytes(keep.capture(b, {})) == var_to_bytes(Snapshot.capture(b)) else "Copies of another railway were used"

## capture()'s own text, and what it leans on. When the simulation saves something new or in another way, this turns red before a
## save can lose it: bring game/autosave_capture.gd in line, compare with tools/soak_autosave_capture.gd, then note the new sum here.
const CAPTURE_TEXT := "d3f89b153633c8c70cfdf8b6a742f32028706aa15c056c8d09666929e0190141"
func test_the_simulations_own_capture_is_the_one_this_was_written_for():
	var text := FileAccess.get_file_as_string("res://sim/world_snapshot.gd").replace("\r", "")
	var parts := ""
	for start: String in ["const VERSION", "const TRAIN", "const TIMETABLE", "const ARRIVAL", "static func _world_fields(", "static func fields(", "static func capture("]:
		var at := text.find("\n" + start)
		if at < 0: return "sim/world_snapshot.gd has no `%s` any more" % start
		var end := text.find("\n", at + 1)
		if start.begins_with("static"): # to the next line that is not the function's
			while end >= 0 and (text.substr(end + 1, 1) in ["\t", "\n"]): end = text.find("\n", end + 1)
		parts += text.substr(at, end - at)
	var sum := parts.sha256_text()
	return true if sum == CAPTURE_TEXT else "sim/world_snapshot.gd takes its state in another way (%s): a save from game/autosave_capture.gd may lose something" % sum

func test_every_optional_part_is_in_it():
	var w := _world()
	if w == null: return "The 12:05 state did not load"
	var keep := Capture.new(); keep.capture(w, {})
	var t: Train = w.trains.values()[0]; var still: Train = null
	for x: Train in w.trains.values():
		if x.lifecycle == "scheduled": still = x
	for x: Train in [t, still]:
		x.cab = {pipe = 4.5, warnings = [1]}; x.journey = {origin = "A", number = 3}; x.lookahead_cache = {until = 5.5}
	w.dispatcher()._vb_yield = {t.id: 43500.0}; w.scenery["boundary_network"] = true
	var made: Dictionary = preload("res://disruptions/control.gd").choose(w, {mode = "chaos", level = "full", service = "K1", seed = 2, weather = {}})
	if not made.ok: return "No chaos: " + str(made.reason)
	for i in 300: w.step(1.0 / 30.0)
	var full: Dictionary = Snapshot.capture(w, {a = 1})
	for part in ["predictive", "boundary_network", "disruptions", "service_entry", "vb_yield"]:
		if not full.has(part): return "Not tried: " + part
	if var_to_bytes(keep.capture(w, {a = 1})) != var_to_bytes(full): return "An optional part differs"
	# Every kind of change a kept record of a train at rest can have, one at a time.
	for change: Callable in [func(): still.cab.pipe = 4.6, func(): still.cab = {}, func(): still.journey.number = 3.0, func(): still.lookahead_cache.until = 6.0, func(): still.horn_ready_at += 1.0,
			func(): still.timetable.stops[0]["note"] = "x", func(): still.timetable.departure += 1.0, func(): still.status = "?", func(): still.passengers["b"] = 1, func(): still.completed_timetable = still.timetable]:
		change.call()
		if var_to_bytes(keep.capture(w, {})) != var_to_bytes(Snapshot.capture(w)): return "A change to a train at rest was missed"
	return true

func test_a_save_is_whole_while_the_railway_runs_on_and_when_the_player_leaves():
	var w := _world()
	if w == null: return "The 12:05 state did not load"
	var folder := "user://test_autosave_capture_%d" % OS.get_process_id()  # two runs at once must not clear each other's files
	var store := preload("res://persistence/save_store.gd").new(folder)
	var writer := preload("res://game/stream_worker.gd").new()
	writer.start(func(job: Dictionary) -> Dictionary: return store.write_slot(job.slot, job.checkpoint, {}))
	var keep := Capture.new(); var fault: Variant = true
	for slot in ["1", "2", "3"]:
		for i in 300: w.step(1.0 / 30.0)
		var full := var_to_bytes(Snapshot.capture(w, {s = slot}))
		writer.submit({slot = slot, checkpoint = keep.capture(w, {s = slot})})
		if slot == "3":
			# The player leaves with the save just begun: journey_tools.close() waits for it first, then ends the worker.
			while writer.busy(): OS.delay_msec(1)
			writer.close()
		else:
			while writer.busy(): w.step(1.0 / 30.0); keep.warm(w, 500); keep.capture(w, {})
			if not writer.take().result.ok: fault = "Not written"
		var read: Dictionary = store.read_slot(slot)
		if not read.ok: fault = "Slot %s: %s" % [slot, read.reason]
		elif var_to_bytes(read.data.checkpoint) != full: fault = "Slot %s is not the moment it was taken" % slot
		if fault is String: break
	if writer.thread.is_started(): writer.close()
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	return fault
