extends RefCounted
## What every journey loads, read on threads while Home is on the screen (docs/load-time.md):
## the journey scene's scripts, models, pictures and shaders. A file already read costs the
## start nothing, and the graphics driver has its programs under way before Drive is pressed.
## The list is data/prepared/read-ahead.txt, written by the game itself after a start with
## `-- --note-resources=<file>` (tools/gather-shader-cache.mjs joins the lists of its starts).
## A file that is gone or not needed any more does no harm.
const LIST := "res://data/prepared/read-ahead.txt"
const HANDS := 4
static var kept: Array = [] # holding them keeps them in the engine's cache
static var _threads: Array[Thread] = []
static var _names := PackedStringArray() # models, pictures and shaders: any thread
static var _scripts := PackedStringArray() # scripts and scenes: one thread, in turn (they load each other)
static var _next := 0
static var _stop := false
static var _lock := Mutex.new()
static var off := OS.get_environment("TRAIN_GAME_READ_AHEAD") == "0"

static func begin() -> void:
	if off or not _threads.is_empty() or not kept.is_empty() or DisplayServer.get_name() == "headless": return
	if not FileAccess.file_exists(LIST): return
	_names.clear(); _scripts = ["res://game/main.tscn"]
	for line in FileAccess.get_file_as_string(LIST).split("\n", false):
		var path := line.strip_edges()
		if path.get_extension() in ["gd", "tscn"]: _scripts.append(path)
		else: _names.append(path)
	_next = 0; _stop = false
	for i in HANDS:
		var thread := Thread.new()
		if thread.start(_read if i > 0 else _read_scripts) == OK: _threads.append(thread)

static func _read_scripts() -> void:
	for path in _scripts:
		if _stop: return
		_keep(path)
	_read()

static func _read() -> void:
	while true:
		_lock.lock()
		var at := _next; _next += 1
		var over := _stop or at >= _names.size()
		_lock.unlock()
		if over: return
		_keep(_names[at])

static func _keep(path: String) -> void:
	if not ResourceLoader.exists(path): return
	var found := ResourceLoader.load(path)
	_lock.lock(); kept.append(found); _lock.unlock()

## The threads that are through are collected; `wait`: all of them (at exit).
static func collect(wait: bool = false) -> void:
	if wait: _lock.lock(); _stop = true; _lock.unlock()
	for thread: Thread in _threads.duplicate():
		if wait or not thread.is_alive(): thread.wait_to_finish(); _threads.erase(thread)

## Writes down what is loaded now, scripts last: `-- --note-resources=<file>`.
const KINDS := ["glb", "gltf", "res", "tres", "png", "jpg", "webp", "hdr", "exr", "svg", "ttf", "otf", "wav", "ogg", "mp3", "gdshader", "gd", "tscn"]
static func note(path: String) -> void:
	var out := PackedStringArray()
	var folders := ["res://"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for name in DirAccess.get_directories_at(folder):
			if not name.begins_with(".") and not folder.path_join(name) in ["res://addons", "res://tools", "res://tests", "res://docs", "res://export"]: folders.append(folder.path_join(name))
		for name in DirAccess.get_files_at(folder):
			var file := folder.path_join(name).trim_suffix(".import").trim_suffix(".remap")
			if file.get_extension() in KINDS and not file in out and ResourceLoader.has_cached(file): out.append(file)
	out.sort()
	var to := FileAccess.open(path, FileAccess.WRITE)
	if to != null: to.store_string("\n".join(out) + "\n")
	print("NOTE %d resources in use: %s" % [out.size(), path])
