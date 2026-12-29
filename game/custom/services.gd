extends RefCounted
## My services: the player's own services, kept in one small file. Stations are kept by their
## codes and platforms by the station's roads, so the list outlives a new day; every service is
## looked at again when it is opened. `played` holds each as it was last started, for Restart
## and for saved journeys, whatever became of it in the list.
const Rules := preload("res://game/custom/rules.gd")
const Consists := preload("res://game/custom/consists.gd")
const FORMAT := "train-game-custom-services"
const VERSION := 1
const FILE := "user://custom_services.json"
const MOST := 200
const PREFIX := "MY"
static var file := FILE            # tests put their own here

## {services: [plan], played: {id: plan}, note}. A file that cannot be read is put aside, never overwritten.
static func load_all() -> Dictionary:
	var out := {services = [], played = {}, note = ""}
	if not FileAccess.file_exists(file): return out
	var json := JSON.new()
	var data = json.data if json.parse(FileAccess.get_file_as_string(file)) == OK else null
	if not data is Dictionary or data.get("format") != FORMAT or int(data.get("version", 0)) != VERSION:
		DirAccess.rename_absolute(file, file + ".damaged")
		out.note = "Your list of services could not be read. It was put aside as %s." % (file + ".damaged").get_file()
		return out
	if data.get("services") is Array:
		for entry in data.services:
			var plan := sound(entry)
			if not plan.is_empty() and out.services.size() < MOST: out.services.append(plan)
	if data.get("played") is Dictionary:
		for id in data.played:
			var plan := sound(data.played[id])
			if not plan.is_empty(): out.played[str(plan.id)] = plan
	return out

static func _write(all: Dictionary) -> String:
	while all.played.size() > MOST: all.played.erase(all.played.keys()[0])
	var part := file + ".new"
	var out := FileAccess.open(part, FileAccess.WRITE)
	if out == null: return "The service could not be kept: " + error_string(FileAccess.get_open_error())
	out.store_string(JSON.stringify({format = FORMAT, version = VERSION, services = all.services, played = all.played}, "\t"))
	out.close()
	var failed := DirAccess.rename_absolute(part, file)
	return "" if failed == OK else "The service could not be kept: " + error_string(failed)

## A plan with every part of the right kind, or {}.
static func sound(entry) -> Dictionary:
	if not entry is Dictionary or not entry.get("id") is String or not entry.id.is_valid_identifier() or entry.id.length() > 24 or not entry.get("stops") is Array: return {}
	var stops := []
	for s in entry.stops:
		if not s is Dictionary or not s.get("code") is String or not _number(s.get("arr", -1)) or not _number(s.get("stand", 0)): return {}
		stops.append({code = s.code, arr = clampi(int(s.get("arr", -1)), -1, 3 * 1440), stand = clampi(int(s.get("stand", 0)), 0, Rules.MOST_STAND)})
	if stops.size() > Rules.MOST_STOPS or not _number(entry.get("priority", 0)): return {}
	if not stops.is_empty(): stops[0].arr = clampi(stops[0].arr, 0, 1439)
	return {id = entry.id, name = words(str(entry.get("name", ""))), rake = str(entry.get("rake", "")), type = Rules.type_of(str(entry.get("type", ""))).id,
		priority = clampi(int(entry.get("priority", 0)), 0, 100), road = str(entry.get("road", "")), stops = stops}

static func _number(v) -> bool: return (v is int or v is float) and is_finite(float(v))

## A name fit for the boards and the timetable; "" for one made of its ends (check.gd title()).
static func words(text: String) -> String:
	for sign in ["\n", "\r", "\t", "[", "]"]: text = text.replace(sign, " ")
	text = text.strip_edges().left(60)
	return text

## A new, empty plan. `taken`: the day's own service numbers.
static func fresh(all: Dictionary, taken: Dictionary) -> Dictionary:
	var used := taken.duplicate()
	for plan: Dictionary in all.services: used[plan.id] = true
	for id: String in all.played: used[id] = true
	var n := 1
	while used.has("%s%03d" % [PREFIX, n]): n += 1
	return {id = "%s%03d" % [PREFIX, n], name = "", rake = Consists.LIST[0].id, type = Consists.LIST[0].type, priority = 0, road = "", stops = []}

## Puts a plan in the list, in place of the one with its number. "" or why not.
static func keep(plan: Dictionary) -> String:
	var all := load_all()
	var clean := sound(plan)
	if clean.is_empty(): return "The service is not complete."
	for i in all.services.size():
		if all.services[i].id == clean.id: all.services[i] = clean; return _write(all)
	if all.services.size() >= MOST: return "The list is full (%d services). Delete one first." % MOST
	all.services.append(clean)
	return _write(all)

static func remove(id: String) -> String:
	var all := load_all()
	all.services = all.services.filter(func(p): return p.id != id)
	return _write(all)

static func started(plan: Dictionary) -> void:
	var all := load_all()
	var clean := sound(plan)
	if clean.is_empty(): return
	all.played.erase(clean.id); all.played[clean.id] = clean
	_write(all)

static func last_played(id: String) -> Dictionary:
	return load_all().played.get(id, {})
