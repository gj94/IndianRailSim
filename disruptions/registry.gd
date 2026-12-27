extends RefCounted
## The kinds there are: every script in res://disruptions/kinds/, found by looking in
## the folder, so a new kind is a new file and no list is edited. In order of their ids,
## so a day drawn from a seed does not hang on the order a disk lists its files.
const FOLDER := "res://disruptions/kinds"
static var _kinds := {}
static var _some := {} # those asked for by name before all of them were read

static func kinds() -> Dictionary:
	if _kinds.is_empty():
		var found := {}
		# ResourceLoader, not DirAccess: in a packaged game the scripts are remapped.
		for file: String in ResourceLoader.list_directory(FOLDER):
			if file.get_extension() != "gd": continue
			if _some.has(file.get_basename()):
				found[file.get_basename()] = _some[file.get_basename()]
				continue
			var script = load(FOLDER.path_join(file))
			if script == null or not script.can_instantiate():
				push_error("Disruption kind does not compile: " + file)
				continue
			var made = script.new()
			if made.id().is_empty() or found.has(made.id()):
				push_error("Disruption kind without a name of its own: " + file)
				continue
			found[made.id()] = made
		var ids := found.keys(); ids.sort()
		for id in ids: _kinds[id] = found[id]
	return _kinds

## One by its name: only its own file is read, as long as nobody needs them all (reading them all takes a second).
static func kind(id: String):
	if not _kinds.is_empty(): return _kinds.get(id)
	if _some.has(id): return _some[id]
	var path := FOLDER.path_join(id + ".gd")
	if id.is_valid_ascii_identifier() and ResourceLoader.exists(path):
		var script = load(path)
		var made = script.new() if script != null and script.can_instantiate() else null
		if made != null and made.id() == id:
			_some[id] = made
			return made
	return kinds().get(id)

## Tests only: a kind that is not in the folder (remove() takes it out again).
static func add(made) -> void: kinds()[made.id()] = made
static func remove(id: String) -> void: kinds().erase(id)
