extends RefCounted
## tools/checkpoint_writer.gd writes a day run's saved states off the simulation thread
## (tools/prepare_timetable_variant.gd --snapshots --defer-verify). Its files and checksums
## must be what the synchronous writer made; the files that list states (the departure
## catalogue, the resume bookkeeping) must carry each listed state's checksum; a write that
## fails is reported, never waited on for ever.
const Writer := preload("res://tools/checkpoint_writer.gd")

func _dir(name: String) -> String:
	var dir := OS.get_user_data_dir().path_join("test-checkpoint-writer").path_join(name)
	_clear(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir

func _clear(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null: return
	for name in d.get_files(): d.remove(name)

## A stand-in for a saved state: nested, a few hundred kB.
func _state(i: int) -> Dictionary:
	var trains := []
	for k in 200: trains.append({id = "T%d" % k, s = float(i * 1000 + k) * .5, path = [{edge = "E%d" % k, dir = 1}], calls = range(k % 7)})
	return {format = "train-game-save", clock = i * 300.0, trains = trains}

func test_states_are_the_bytes_the_synchronous_writer_wrote():
	var dir := _dir("bytes")
	var writer = Writer.new()
	var expected := {}
	for i in 12:
		var sync_path := dir.path_join("S%02d.bin" % i)
		var f := FileAccess.open_compressed(sync_path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		f.store_var(_state(i)); f.close()
		var path := dir.path_join("A%02d.bin" % i)
		expected[path] = FileAccess.get_sha256(sync_path)
		writer.state(path, _state(i))
	var failed: String = writer.finish()
	if not failed.is_empty(): return failed
	for path: String in expected:
		if FileAccess.get_sha256(path) != expected[path]: return "Differs from the synchronous write: " + path.get_file()
		if writer.sha(path) != expected[path]: return "Wrong checksum kept for " + path.get_file()
	if writer.stats().written != 12: return "Written %d of 12" % writer.stats().written
	_clear(dir)
	return true

func test_listing_files_carry_every_states_checksum_and_leave_the_callers_rows_alone():
	var dir := _dir("ordered")
	var writer = Writer.new()
	var rows := []
	for i in 9:
		var row := {id = "T%d" % i, file = "T%d.bin" % i, sha256 = ""}
		writer.state(dir.path_join(row.file), _state(i))
		rows.append(row)
		# After each state, as the departure catalogue is written: its own copy of the rows so far.
		var copy := {services = rows.duplicate(true)}
		writer.ordered("json", dir.path_join("catalogue.json"), copy, [[copy.services, dir]])
	var side := {times = rows.duplicate(true), metrics = {waits = 3}}
	writer.ordered("var", dir.path_join("side.bin"), side, [[side.times, dir]])
	var failed: String = writer.finish()
	if not failed.is_empty(): return failed
	var catalogue = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("catalogue.json")))
	if catalogue.services.size() != 9: return "The last catalogue lists %d of 9" % catalogue.services.size()
	for row in catalogue.services:
		if row.sha256 != FileAccess.get_sha256(dir.path_join(row.file)): return "Catalogue checksum wrong for " + row.id
	var f := FileAccess.open_compressed(dir.path_join("side.bin"), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var back = f.get_var(); f.close()
	if back.metrics.waits != 3: return "Side file lost its other contents"
	for row in back.times:
		if row.sha256 != FileAccess.get_sha256(dir.path_join(row.file)): return "Side file checksum wrong for " + row.id
	# The run fills its own rows (finish_writing); the writer only fills the copies it was given.
	if rows.any(func(r): return not str(r.sha256).is_empty()): return "The writer changed the caller's rows"
	_clear(dir)
	return true

func test_a_state_that_cannot_be_written_is_reported_not_waited_for():
	var dir := _dir("failure")
	var writer = Writer.new()
	var row := {id = "X", file = "missing/X.bin", sha256 = ""}
	writer.state(dir.path_join(row.file), _state(1))
	var copy := {services = [row.duplicate()]}
	writer.ordered("json", dir.path_join("catalogue.json"), copy, [[copy.services, dir]])
	var began := Time.get_ticks_msec()
	var failed: String = writer.finish()
	if not failed.begins_with("Cannot write"): return "Expected the failed write reported, got '%s'" % failed
	if Time.get_ticks_msec() - began > 10000: return "The listing file waited %d ms for a state that failed" % (Time.get_ticks_msec() - began)
	_clear(dir)
	return true
