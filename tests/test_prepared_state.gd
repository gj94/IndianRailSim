extends RefCounted
## A prepared day's saved states on disk (persistence/prepared_state.gd, docs/small-day.md):
## both forms load to the same railway, and a damaged or oversized file is refused.
const State := preload("res://persistence/prepared_state.gd")
const Times := preload("res://persistence/railway_times.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const DIRECTORY := "res://.local/prepared-state-tests"

func _path(name: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY))
	return DIRECTORY + "/" + name

func _railway() -> RailWorld:
	var w := preload("res://sim/layouts/traffic_service.gd").build()
	for t in w.trains.values(): t.automatic = true
	w.dispatcher().enabled = true; w.dispatcher().manual_service = ""
	for i in 150: w.step(2)
	return w

func _row(w: RailWorld, file: String) -> Dictionary:
	return {id = file.get_basename(), file = file, clock = w.clock_seconds(), sha256 = FileAccess.get_sha256(DIRECTORY + "/" + file)}

func test_both_forms_load_to_the_same_railway():
	var w := _railway()
	var state := Snapshot.capture(w)
	var before := FileAccess.open_compressed(_path("Tbefore.bin"), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	before.store_var(state); before.close()
	if State.write(_path("Tpacked.bin"), state) != OK: return "Not written"
	for file in ["Tbefore.bin", "Tpacked.bin"]:
		var loaded := Times.load_state(_row(w, file), DIRECTORY)
		if not loaded.ok: return file + ": " + loaded.reason
		if var_to_bytes(Snapshot.capture(loaded.world)) != var_to_bytes(state): return file + " loads to another railway"
	if FileAccess.get_file_as_bytes(_path("Tpacked.bin")).size() >= FileAccess.get_file_as_bytes(_path("Tbefore.bin")).size(): return "Packing whole is no smaller"
	return true

func test_damaged_short_and_oversized_files_are_refused():
	var state := {format = "train-game-save", rows = range(5000)}
	var good := State.pack(state)
	# (A flipped byte is caught by the row's checksum before read(); these reach it.)
	var cases := {size = good.duplicate(), huge = good.duplicate(), empty = State.MAGIC.to_ascii_buffer()}
	cases.size.encode_s64(8, 17 + var_to_bytes(state).size())
	cases.huge.encode_s64(8, State.MAX_BYTES + 1)
	for name in cases:
		var f := FileAccess.open(_path(name + ".bin"), FileAccess.WRITE); f.store_buffer(cases[name]); f.close()
		if State.read(_path(name + ".bin")).ok: return "Accepted: " + name
	if State.read(_path("never-written.bin")).ok: return "Accepted a missing file"
	var f := FileAccess.open(_path("good.bin"), FileAccess.WRITE); f.store_buffer(good); f.close()
	var back := State.read(_path("good.bin"))
	return back.ok and back.data == state

## A finished train, a running one and one yet to start, with people aboard and door events.
func _mixed_state() -> Dictionary:
	var w := _railway()
	const Pax := preload("res://sim/passenger_service.gd")
	var ids := w.trains.keys()
	for i in ids.size():
		var t: Train = w.trains[ids[i]]
		t.passengers = {}
		Pax.setup(t)
		if t.passengers.is_empty(): continue
		t.passengers.events = [{kind = "board", car = 0, seat = 0, door = 0, begin = 3.0, end = 25.0, id = 9, destination = 1, state = 2}]
		t.passengers.boarded = 12 + i; t.passengers.alighted = 5; t.passengers.left = [{car = 0}]
	w.trains[ids[0]].lifecycle = "stored"; w.trains[ids[1]].lifecycle = "active"
	return Snapshot.capture(w)

func test_only_finished_trains_lose_only_their_seats_and_door_events():
	var state := _mixed_state()
	var whole := var_to_bytes(state)
	var small := State.reduce(state)
	if var_to_bytes(state) != whole: return "The state given was changed"
	if var_to_bytes(small).size() >= whole.size(): return "Nothing was dropped"
	if var_to_bytes(State.reduce(small)) != var_to_bytes(small): return "Reducing twice changes more"
	for key in state:
		if key != "trains" and var_to_bytes(small[key]) != var_to_bytes(state[key]): return "Changed: " + key
	for i in state.trains.size():
		var before: Dictionary = state.trains[i]; var after: Dictionary = small.trains[i]
		if before.lifecycle != "stored":
			if var_to_bytes(before) != var_to_bytes(after): return "Changed a train that is not finished: " + before.id
			continue
		for key in before:
			if key != "passengers" and var_to_bytes(after[key]) != var_to_bytes(before[key]): return "Changed %s of a finished train" % key
		var p: Dictionary = before.passengers; var q: Dictionary = after.passengers
		if p.keys() != q.keys(): return "The passenger record's fields changed"
		for key in p:
			if key not in ["cars", "events", "left"] and p[key] != q[key]: return "Lost " + key
		if q.cars.size() != p.cars.size() or not q.events.is_empty() or not q.left.is_empty(): return "Wrong coaches or events"
		for c in p.cars.size():
			if q.cars[c].model != p.cars[c].model or not q.cars[c].seats.is_empty() or not q.cars[c].ids.is_empty(): return "Wrong coach %d" % c
	return true

func test_a_finished_trains_displays_read_the_same_without_its_seats():
	var state := _mixed_state()
	var a := Snapshot.restore(state); var b := Snapshot.restore(State.reduce(state))
	if not a.ok or not b.ok: return a.reason + b.reason
	const Progress := preload("res://sim/service_progress.gd")
	for id in a.world.trains:
		if Progress.snapshot(a.world, a.world.trains[id]) != Progress.snapshot(b.world, b.world.trains[id]): return "Progress differs for " + id
	var finished: Train = b.world.trains.values().filter(func(t): return t.lifecycle == "stored")[0]
	# What walks a train's coaches meets every coach, with no seat taken.
	var seats: Array = preload("res://game/coach_directory.gd").available({specs = [{passengers = [{}, {}]}]}, finished, 0)
	if seats != [0, 1]: return "An empty coach shows %s free" % str(seats)
	# The railway runs on alike, and the finished train's totals stay as they were.
	for i in 40: a.world.step(.5); b.world.step(.5)
	return var_to_bytes(State.reduce(Snapshot.capture(a.world))) == var_to_bytes(State.reduce(Snapshot.capture(b.world)))

## tools/pack_day.gd checks each state it packs with its own comparison, not with reduce().
func test_the_packing_tool_notices_anything_else_lost():
	const Tool := preload("res://tools/pack_day.gd")
	var state := _mixed_state()
	if not Tool.changed(state, State.reduce(state)).is_empty(): return "Refused a good state: " + Tool.changed(state, State.reduce(state))
	var finished := -1; var running := -1
	for i in state.trains.size():
		if state.trains[i].lifecycle == "stored": finished = i
		elif state.trains[i].lifecycle == "active": running = i
	var faults := {
		"a total": func(s): s.trains[finished].passengers.boarded = 0,
		"a finished train's timetable": func(s): s.trains[finished].timetable.departure += 1.0,
		"a coach": func(s): s.trains[finished].passengers.cars.pop_back(),
		"a running train's seats": func(s): s.trains[running].passengers.cars[0].seats = [],
		"a running train's events": func(s): s.trains[running].passengers.events = [],
		"the clock": func(s): s.world.time += 1.0,
		"a train": func(s): s.trains.pop_back()}
	for name in faults:
		var small: Dictionary = State.reduce(state).duplicate(true)
		faults[name].call(small)
		if Tool.changed(state, small).is_empty(): return "Did not notice the loss of " + name
	return true
