extends RefCounted
## The app's one door to the core (tools/tt_builder/core/) and the checks
## (tools/tt_builder/check/): it loads the catalogue on a thread, runs the quick checks,
## runs a simulation with progress and cancel, and exports. Every call to the other two
## goes through here, so the UI never depends on how they are written.
##
## The checks and the export are not preloaded: the checks bring much of sim/ with them
## (about 1.5 s to compile), so the catalogue's thread loads them after the catalogue,
## and reads the railway for them, while the window is already up.

signal catalogue_ready(seconds: float, error: String)
## The checks and the export are loaded and the checks have the railway.
signal checks_loaded(seconds: float)
signal simulate_progress(fraction: float, text: String)
signal simulate_done(result: Dictionary)
signal export_done(result: Dictionary)

const Document := preload("res://tools/tt_builder/core/document.gd")
const Catalogue := preload("res://tools/tt_builder/core/catalogue.gd")
const CHECKER := "res://tools/tt_builder/check/checker.gd"
const EXPORTER := "res://tools/tt_builder/core/export_game.gd"

## The checks' and the export's scripts, once loaded (null before).
var Checker: Script = null
var Exporter: Script = null
var cat: RefCounted = null
var catalogue_error := ""
var catalogue_seconds := 0.0

var _instances := {}
var _cat_thread: Thread = null
var _sim_thread: Thread = null
var _sim_cancel := false
## The checks' simulation job (a child process), polled by poll().
var _sim_job: RefCounted = null
var _export_thread: Thread = null
var _stock_kinds := {}
var _names := {}


## Calls `method` on the script: as a static function when it is one, else on one shared
## instance of the script.
func _call(script: Script, method: String, args: Array = []) -> Variant:
	for m in script.get_script_method_list():
		if m.name == method:
			if m.flags & METHOD_FLAG_STATIC:
				return script.callv(method, args)
			break
	if not _instances.has(script):
		_instances[script] = script.new()
	return _instances[script].callv(method, args)


func has_method_in(script: Script, method: String) -> bool:
	for m in script.get_script_method_list():
		if m.name == method:
			return true
	return false


# --- The catalogue -------------------------------------------------------------------

## Starts loading the catalogue on a thread; catalogue_ready is emitted on the main thread.
func load_catalogue_async() -> void:
	if _cat_thread != null:
		return
	_cat_thread = Thread.new()
	_cat_thread.start(_load_catalogue_thread)


func _load_catalogue_thread() -> void:
	var started := Time.get_ticks_usec()
	var loaded = _call(Catalogue, "load")
	call_deferred("_set_catalogue", loaded, (Time.get_ticks_usec() - started) / 1000000.0)
	# Then the checks: compiled here, and one empty run of them reads (or, the first time
	# after the railway changed, builds) their model of the railway, here and not in the
	# check runs. Never beside the catalogue's own build: one after the other.
	started = Time.get_ticks_usec()
	var checker: Script = ResourceLoader.load(CHECKER)
	var exporter: Script = ResourceLoader.load(EXPORTER)
	if checker != null:
		checker.quick({"format": "ttb/1", "name": "", "notes": "", "services": []}, loaded)
	call_deferred("_checks_loaded", checker, exporter, (Time.get_ticks_usec() - started) / 1000000.0)


func _checks_loaded(checker: Script, exporter: Script, seconds: float) -> void:
	if _cat_thread != null:
		_cat_thread.wait_to_finish()
		_cat_thread = null
	Checker = checker
	Exporter = exporter
	checks_loaded.emit(seconds)


## Loads the catalogue, the checks and the export on this thread (the tests).
func load_catalogue_now() -> void:
	var started := Time.get_ticks_usec()
	_set_catalogue(_call(Catalogue, "load"), (Time.get_ticks_usec() - started) / 1000000.0)
	load_checks_now()


## Loads the checks and the export on this thread (the tests).
func load_checks_now() -> void:
	if Checker == null:
		Checker = ResourceLoader.load(CHECKER)
		Exporter = ResourceLoader.load(EXPORTER)
		checks_loaded.emit(0.0)


func _set_catalogue(loaded, seconds: float) -> void:
	catalogue_seconds = seconds
	if loaded == null:
		catalogue_error = "The station catalogue could not be loaded."
		catalogue_ready.emit(seconds, catalogue_error)
		return
	cat = loaded
	_stock_kinds.clear()
	for s in cat.stocks():
		_stock_kinds[s.id] = s.kind
	_names.clear()
	for s in cat.stations():
		_names[s.code] = s.name
	catalogue_ready.emit(seconds, "")


func has_catalogue() -> bool:
	return cat != null


## The catalogue's entry for a stock id ({} if none).
func stock_entry(stock: String) -> Dictionary:
	if cat == null:
		return {}
	if has_method_in(Catalogue, "stock"):
		return cat.stock(stock)
	for s in cat.stocks():
		if s.id == stock:
			return s
	return {}


func stock_kind(stock: String) -> String:
	return _stock_kinds.get(stock, "")


func station_name(code: String) -> String:
	return _names.get(code, "")


func station(code: String) -> Dictionary:
	return cat.station(code) if cat != null else {}


## The stations matching `text` (the catalogue's search-as-you-type, best first) as
## station entries.
func find_stations(text: String, limit := 12) -> Array:
	if cat == null:
		return []
	var out := []
	for found in cat.find(text):
		var entry: Dictionary = found if found is Dictionary else cat.station(str(found))
		if not entry.is_empty():
			out.append(entry)
		if out.size() >= limit:
			break
	return out


func path(from: String, to: String, via: Array = []) -> Dictionary:
	if cat == null:
		return {"ok": false, "stations": [], "length_m": 0.0, "error": "The catalogue is still loading."}
	return cat.path(from, to, via)


# --- The document --------------------------------------------------------------------

func new_document(name: String) -> Dictionary:
	return _call(Document, "new_document", [name])


func load_file(file: String) -> Dictionary:
	return _call(Document, "load_file", [file])


func save_file(doc: Dictionary, file: String) -> Dictionary:
	return _call(Document, "save_file", [doc, file])


func time_text(seconds: int) -> String:
	if seconds < 0:
		return ""
	return _call(Document, "time_text", [seconds])


func parse_time(text: String) -> int:
	var v = _call(Document, "parse_time", [text])
	return int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else -1


## The document's own findings (validate) and the quick checks', together.
func findings(doc: Dictionary) -> Array:
	if cat == null:
		return []
	var found: Array = []
	found.append_array(_call(Document, "validate", [doc, cat]))
	if Checker == null:
		found.append({"service": "", "call_index": -1, "severity": "info", "kind": "model_loading", "message": "The checks are loading and reading the railway; the running times, platforms and conflicts are checked in a few seconds.", "suggestion": {}})
	else:
		found.append_array(_call(Checker, "quick", [doc, cat]))
	return found


## True once the checks are loaded and have the railway.
func checks_ready() -> bool:
	if Checker == null:
		return false
	return _call(Checker, "ready") if has_method_in(Checker, "ready") else true


func minimum_run(stock: String, stations: Array, stop_at_start: bool, stop_at_end: bool) -> Dictionary:
	if Checker == null:
		return {"ok": false, "seconds": 0.0, "by_section": [], "error": "The checks are still loading."}
	return _call(Checker, "minimum_run", [stock, stations, stop_at_start, stop_at_end])


## The dwells the checks find too short in one service on its own ({call index: the
## dwell they suggest, in seconds}): their dwell_short and reversal_time findings.
func short_dwells(service: Dictionary) -> Dictionary:
	var out := {}
	if Checker == null:
		return out
	var alone := {"format": "ttb/1", "name": "", "notes": "", "services": [service]}
	for f in _call(Checker, "quick", [alone, cat]):
		var at := int(f.get("call_index", -1))
		var suggestion = f.get("suggestion", {})
		if str(f.get("kind", "")) in ["dwell_short", "reversal_time"] and suggestion is Dictionary and suggestion.has("dep") and at >= 0 and at < service.calls.size():
			var arr: int = service.calls[at].arr
			if arr >= 0:
				out[at] = maxi(int(out.get(at, 0)), int(suggestion.dep) - arr)
	return out


# --- Simulation ----------------------------------------------------------------------

func simulating() -> bool:
	return _sim_thread != null or _sim_job != null


## Runs the document in the game's simulation: the checks' job (a child process, polled
## by poll()), or their simulate on a thread. Progress and the result arrive as signals on
## the main thread.
func simulate_async(doc: Dictionary) -> bool:
	if simulating() or cat == null or Checker == null:
		return false
	_sim_cancel = false
	if has_method_in(Checker, "start_simulation"):
		_sim_job = _call(Checker, "start_simulation", [doc.duplicate(true), cat])
		return _sim_job != null
	_sim_thread = Thread.new()
	_sim_thread.start(_simulate_thread.bind(doc.duplicate(true)))
	return true


func cancel_simulation() -> void:
	_sim_cancel = true
	if _sim_job != null:
		_sim_job.cancel()


## Called every frame by the app: the simulation job's progress and its end.
func poll() -> void:
	if _sim_job == null:
		return
	var state: Dictionary = _sim_job.poll()
	var p = state.get("progress", {})
	if p is Dictionary:
		simulate_progress.emit(float(p.get("fraction", 0.0)), _progress_text(p))
	if state.get("done", false):
		var result: Dictionary = _sim_job.result
		_sim_job = null
		if _sim_cancel and not result.get("ok", false):
			result.error = "Cancelled."
		simulate_done.emit(result)


static func _progress_text(p: Dictionary) -> String:
	var text := str(p.get("text", ""))
	var clock := float(p.get("clock", -1.0))
	if clock >= 0.0:
		text += "  (railway clock %s)" % Document.time_text(int(clock))
	return text


func _simulate_thread(doc: Dictionary) -> void:
	var result = _call(Checker, "simulate", [doc, cat, _on_sim_progress])
	if not result is Dictionary:
		result = {"ok": false, "error": "The simulation returned nothing."}
	if _sim_cancel and not result.get("ok", false):
		result.error = "Cancelled."
	call_deferred("_simulate_finished", result)


## Called by the checks on their thread with {fraction, clock, text} (or a fraction and
## a text); false asks them to stop.
func _on_sim_progress(progress, text := "") -> bool:
	if progress is Dictionary:
		call_deferred("emit_signal", "simulate_progress", float(progress.get("fraction", 0.0)), _progress_text(progress))
	else:
		call_deferred("emit_signal", "simulate_progress", float(progress), text)
	return not _sim_cancel


func _simulate_finished(result: Dictionary) -> void:
	if _sim_thread != null:
		_sim_thread.wait_to_finish()
		_sim_thread = null
	simulate_done.emit(result)


# --- Export --------------------------------------------------------------------------

func exporting() -> bool:
	return _export_thread != null


## Writes the game's service pack for the document with the core's export (it builds the
## railway the first time, a few seconds) on a thread; export_done brings {ok, messages,
## path, findings, error}.
func export_pack_async(doc: Dictionary, path: String) -> bool:
	if _export_thread != null or cat == null or Exporter == null:
		return false
	_export_thread = Thread.new()
	_export_thread.start(_export_thread_run.bind(doc.duplicate(true), path))
	return true


## The same on this thread (the tests).
func export_pack_now(doc: Dictionary, path: String) -> Dictionary:
	return _export_result(_call(Exporter, "export", [doc, cat, path]))


func _export_thread_run(doc: Dictionary, path: String) -> void:
	var result = _call(Exporter, "export", [doc, cat, path])
	call_deferred("_export_finished", result)


func _export_finished(result) -> void:
	if _export_thread != null:
		_export_thread.wait_to_finish()
		_export_thread = null
	export_done.emit(_export_result(result))


func _export_result(result) -> Dictionary:
	if not result is Dictionary:
		return {"ok": false, "messages": [], "path": "", "findings": [], "error": "The export returned nothing."}
	return result


## Where the export puts things for a document (docs/tt-builder.md, "Playing it in the
## game"): the pack in user://tt_builder/exports/, the prepared day in
## user://tt_builder/prepared/<name>/. {pack, folder} as the system names them.
func export_places(doc: Dictionary) -> Dictionary:
	if Exporter == null:
		return {"pack": "", "folder": ""}
	var pack := str(_call(Exporter, "default_pack_path", [doc]))
	var name := str(_call(Exporter, "day_id", [str(doc.get("name", ""))]))
	return {"pack": ProjectSettings.globalize_path(pack), "folder": ProjectSettings.globalize_path("user://tt_builder/prepared".path_join(name))}


## Starts the game's own preparation of the day and its install as a user timetable
## (the core's command line: --prepare --snapshots --install-after) as a process of its
## own that goes on if the builder closes. It runs the whole day, so it is long. The
## document is written into the folder first; the run's output goes to run.log there.
## {ok, folder, log, script, pid, error}.
func start_prepare(doc: Dictionary, folder: String) -> Dictionary:
	var made := prepare_script(doc, folder)
	if not made.ok:
		return made
	var pid := OS.create_process("cmd.exe", ["/c", made.script.replace("/", "\\")])
	if pid <= 0:
		return {"ok": false, "error": "Could not start " + made.script}
	made.pid = pid
	return made


## The document and the command script start_prepare runs, written into `folder`.
## {ok, folder, log, script, error}.
func prepare_script(doc: Dictionary, folder: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(folder)
	var doc_path := folder.path_join("timetable.ttb.json")
	var saved := save_file(doc, doc_path)
	if not saved.get("ok", false):
		return {"ok": false, "error": str(saved.get("error", ""))}
	var exe: String = _call(Exporter, "godot_path") if Exporter != null and has_method_in(Exporter, "godot_path") else OS.get_executable_path()
	var log_path := folder.path_join("run.log")
	var script := folder.path_join("prepare-and-install.cmd")
	var line := "\"%s\" --headless --path \"%s\" --script res://tools/tt_builder/core/cli.gd -- \"--prepare=%s\" \"--out=%s\" --snapshots --install-after > \"%s\" 2>&1" % [
		exe, ProjectSettings.globalize_path("res://").trim_suffix("/"), doc_path, folder, log_path]
	var file := FileAccess.open(script, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write " + script}
	file.store_string("@echo off\r\nrem The timetable builder's \"prepare and install\" (docs/tt-builder-app.md).\r\nset TRAIN_GAME_NATIVE_CORE=1\r\n" + line + "\r\n")
	file.close()
	return {"ok": true, "folder": folder, "log": log_path, "script": script, "error": ""}


## Waits for the threads (the app is closing).
func shutdown() -> void:
	_sim_cancel = true
	if _sim_job != null:
		_sim_job.cancel()
		_sim_job = null
	if _cat_thread != null:
		_cat_thread.wait_to_finish()
		_cat_thread = null
	if _sim_thread != null:
		_sim_thread.wait_to_finish()
		_sim_thread = null
	if _export_thread != null:
		_export_thread.wait_to_finish()
		_export_thread = null
	# The checks' own reading thread, if they started one (checker.gd finish(); the
	# checks may have been loading on the catalogue's thread, joined just above).
	var checker: Script = Checker if Checker != null else (ResourceLoader.load(CHECKER) if ResourceLoader.has_cached(CHECKER) else null)
	if checker != null and has_method_in(checker, "finish"):
		_call(checker, "finish")
