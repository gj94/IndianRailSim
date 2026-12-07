extends RefCounted
## One simulation of a document in a child Godot process (sim_runner.gd), so
## the UI never waits on it: start(), then poll() from _process until `done`;
## cancel() stops it. The child is this same Godot, headless, on the native core.
const Clock := preload("res://sim/world_clock.gd")

static var _count := 0

var done := false
var result: Dictionary = {}
var progress: Dictionary = {fraction = 0.0, clock = -1.0, text = "Starting"}
var pid := -1
var folder := ""
var began := 0

func start(doc: Dictionary) -> void:
	began = Time.get_ticks_msec()
	_count += 1
	var root := OS.get_user_data_dir().path_join("tt_builder/check/runs")
	_sweep(root)
	folder = root.path_join("%d-%d-%d" % [OS.get_process_id(), Time.get_ticks_msec(), _count])
	DirAccess.make_dir_recursive_absolute(folder)
	var doc_path := folder.path_join("doc.ttb.json")
	var f := FileAccess.open(doc_path, FileAccess.WRITE)
	if f == null:
		_end({ok = false, error = "Could not write the run folder " + folder})
		return
	f.store_string(JSON.stringify(doc))
	f.close()
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/tt_builder/check/sim_runner.gd",
		"--", "--doc=" + doc_path, "--out=" + folder, "--native-core"])
	pid = OS.create_process(OS.get_executable_path(), args, false)
	if pid <= 0:_end({ok = false, error = "Could not start the simulation process"})

## {done, progress: {fraction, clock, text, wall}}; `result` once done.
func poll() -> Dictionary:
	if done:return {done = true, progress = progress}
	var read = _read(folder.path_join("progress.json"))
	if read is Dictionary:progress = read
	var answer = _read(folder.path_join("result.json"))
	if answer is Dictionary:
		_end(answer)
	elif pid > 0 and not OS.is_process_running(pid):
		# It may have written its answer just before ending.
		answer = _read(folder.path_join("result.json"))
		_end(answer if answer is Dictionary else {ok = false, error = "The simulation process ended without an answer"})
	return {done = done, progress = progress}

## The child stops at its next look at the cancel file, or is killed now; its
## folder is left for the next start() to clear.
func cancel() -> void:
	if done:return
	FileAccess.open(folder.path_join("cancel"), FileAccess.WRITE)
	if pid > 0 and OS.is_process_running(pid):OS.kill(pid)
	_end({ok = false, error = "Cancelled"}, false)

func _end(answer: Dictionary, clean: bool = true) -> void:
	done = true
	# JSON gives every number as a float: call indices back to ints.
	var findings: Array = answer.get("findings", [])
	for f in findings:
		if f is Dictionary:f.call_index = int(f.get("call_index", -1))
	var services: Array = answer.get("services", [])
	for s in services:
		if not s is Dictionary:continue
		for h in s.get("holds", []):
			if h is Dictionary:
				h.call = int(h.get("call", -1))
				h.stop = int(h.get("stop", -1))
	result = {ok = bool(answer.get("ok", false)), services = services, findings = findings,
		seconds_taken = (Time.get_ticks_msec() - began) * .001, error = str(answer.get("error", ""))}
	for key in ["report", "finished", "sim_seconds", "native", "wall_seconds", "timing"]:
		if answer.has(key):result[key] = answer[key]
	progress.fraction = 1.0
	if clean:_clean(folder)

static func _clean(path: String) -> void:
	for name in DirAccess.get_files_at(path):DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)

## Run folders left by cancelled runs, an hour on.
static func _sweep(root: String) -> void:
	if not DirAccess.dir_exists_absolute(root):return
	for name in DirAccess.get_directories_at(root):
		var path := root.path_join(name)
		var doc := path.path_join("doc.ttb.json")
		if FileAccess.file_exists(doc) and Time.get_unix_time_from_system() - FileAccess.get_modified_time(doc) > 3600:_clean(path)

## The file's JSON, or null (missing, or caught while being replaced).
static func _read(path: String):
	if not FileAccess.file_exists(path):return null
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():return null
	# Quietly: JSON.parse_string() would print every failure.
	var json := JSON.new()
	if json.parse(text) != OK:return null
	return json.data
