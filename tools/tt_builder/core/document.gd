extends RefCounted
## A timetable builder document (docs/tt-builder.md, "The file format"): services
## with their calls, in memory a Dictionary, on disk JSON (`.ttb.json`).
##
## { "format": "ttb/1", "name": "...", "notes": "",
##   "services": [ { "id": "S001", "name": "...", "stock": "<ported_stock id>",
##     "calls": [ {"station": "<code>", "platform": "<platform road id or ''>",
##                 "arr": -1, "dep": 21600, "pass": false} ] } ] }
##
## Times are whole seconds after midnight of the timetable's day (-1: none; past
## 86400 after midnight). Preloaded by path (no class_name).

const FORMAT := "ttb/1"
const EXTENSION := ".ttb.json"
const DAY := 86400
## The game's limits (sim/service_pack.gd): stopping calls per service, services,
## and the 48 hours a service's last booked arrival must fall within.
const MAX_STOPS := 64
const MAX_SERVICES := 1024
const LAST_TIME := 2 * DAY
## Optional service keys the builder understands (all may be absent):
## "class" (local, mail, superfast, vande_bharat; default from the stock),
## "rake" (one of the stock's rakes; default its first), "speed_kmh" (the
## service's speed cap; default the class's), "notes".
const SERVICE_OPTIONS := ["class", "rake", "speed_kmh", "notes"]

static func new_document(name: String = "My timetable") -> Dictionary:
	return {format = FORMAT, name = name, notes = "", services = []}

static func new_service(id: String, name: String = "", stock: String = "memu3") -> Dictionary:
	return {id = id, name = name, stock = stock, calls = []}

static func new_call(station: String, arr: int = -1, dep: int = -1, platform: String = "", passing: bool = false) -> Dictionary:
	return {"station": station, "platform": platform, "arr": arr, "dep": dep, "pass": passing}

## {ok, doc, error}. The document is normalised: times become ints, missing keys
## get their defaults, unknown keys are kept.
static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):return {ok = false, doc = {}, error = "No such file: " + path}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return {ok = false, doc = {}, error = "%s, line %d: %s" % [path.get_file(), parser.get_error_line(), parser.get_error_message()]}
	return from_data(parser.data)

## {ok, doc, error} from parsed JSON (see load_file).
static func from_data(raw) -> Dictionary:
	if not raw is Dictionary:return {ok = false, doc = {}, error = "A timetable file holds one JSON object"}
	if raw.get("format", "") != FORMAT:return {ok = false, doc = {}, error = "Not a timetable builder file (format must be \"%s\")" % FORMAT}
	if not raw.get("services", []) is Array:return {ok = false, doc = {}, error = "\"services\" must be a list"}
	var doc: Dictionary = raw.duplicate(true)
	doc.name = str(doc.get("name", ""))
	doc.notes = str(doc.get("notes", ""))
	doc.services = doc.get("services", [])
	for k in doc.services.size():
		var service = doc.services[k]
		if not service is Dictionary:return {ok = false, doc = {}, error = "Service %d is not an object" % (k + 1)}
		service.id = str(service.get("id", ""))
		service.name = str(service.get("name", ""))
		service.stock = str(service.get("stock", ""))
		if not service.get("calls", []) is Array:return {ok = false, doc = {}, error = "%s: \"calls\" must be a list" % service.id}
		service.calls = service.get("calls", [])
		for i in service.calls.size():
			var c = service.calls[i]
			if not c is Dictionary:return {ok = false, doc = {}, error = "%s: call %d is not an object" % [service.id, i + 1]}
			c.station = str(c.get("station", ""))
			c.platform = str(c.get("platform", ""))
			c.arr = _int_time(c.get("arr", -1))
			c.dep = _int_time(c.get("dep", -1))
			c["pass"] = c.get("pass", false) == true
	return {ok = true, doc = doc, error = ""}

static func _int_time(value) -> int:
	if value is String:return parse_time(value)
	if (value is int or value is float) and is_finite(float(value)) and float(value) >= 0:return int(round(float(value)))
	return -1

## {ok, error}. Writes UTF-8 JSON, tab-indented, keys in the document's order
## (format, name, notes, services; id, name, stock, calls); makes the folder.
static func save_file(doc: Dictionary, path: String) -> Dictionary:
	var folder := path.get_base_dir()
	if not folder.is_empty() and not DirAccess.dir_exists_absolute(folder):
		var made := DirAccess.make_dir_recursive_absolute(folder)
		if made != OK:return {ok = false, error = "Could not make the folder " + folder}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:return {ok = false, error = "Could not write %s (%s)" % [path, error_string(FileAccess.get_open_error())]}
	file.store_string(JSON.stringify(doc, "\t", false) + "\n")
	file.close()
	return {ok = true, error = ""}

## "HH:MM", or "HH:MM:SS" when the seconds are not zero; after midnight of the
## next day "HH:MM+1" (+2 ...). -1 (or any negative) gives "".
static func time_text(sec: int) -> String:
	if sec < 0:return ""
	var days := sec / DAY
	var rest := sec % DAY
	var text := "%02d:%02d" % [rest / 3600, (rest % 3600) / 60]
	if rest % 60 != 0:text += ":%02d" % (rest % 60)
	if days > 0:text += "+%d" % days
	return text

## Seconds after midnight from "HH:MM", "HH:MM:SS", "H:MM", "HH.MM", "HHMM",
## with an optional "+N" (N days later); hours up to 47 are taken as after
## midnight ("24:30" is "00:30+1"). -1 when the text is not a time.
static func parse_time(text: String) -> int:
	var t := text.strip_edges().replace(".", ":")
	if t.is_empty():return -1
	var days := 0
	var plus := t.find("+")
	if plus >= 0:
		var tail := t.substr(plus + 1).strip_edges()
		if tail.is_empty():days = 1
		elif tail.is_valid_int() and int(tail) >= 0 and int(tail) <= 9:days = int(tail)
		else:return -1
		t = t.substr(0, plus).strip_edges()
	if not ":" in t and t.is_valid_int() and t.length() in [3, 4]:t = t.substr(0, t.length() - 2) + ":" + t.substr(t.length() - 2)
	var parts := t.split(":")
	if parts.size() < 2 or parts.size() > 3:return -1
	var values := []
	for p in parts:
		if p.is_empty() or not p.is_valid_int() or p.begins_with("-") or p.begins_with("+"):return -1
		values.append(int(p))
	if parts[1].length() != 2 or (parts.size() == 3 and parts[2].length() != 2):return -1
	if values[0] > 47 or values[1] > 59 or (values.size() == 3 and values[2] > 59):return -1
	var seconds: int = values[0] * 3600 + values[1] * 60 + (values[2] if values.size() == 3 else 0)
	return seconds + days * DAY

## Whether a call stops (any call that is not a pass).
static func stops_at(c: Dictionary) -> bool:
	return not c.get("pass", false)

## The time a call is booked at for ordering: its arrival, else its departure.
static func first_time(c: Dictionary) -> int:
	return int(c.arr) if int(c.arr) >= 0 else int(c.dep)

## Its departure, else its arrival.
static func last_time(c: Dictionary) -> int:
	return int(c.dep) if int(c.dep) >= 0 else int(c.arr)

## Structural findings: [{service, call_index, severity ("error", "warn", "info"),
## kind, message}] plus `service_index` (-1 for the document). Only what the
## catalogue and the file itself can tell: unknown station, platform or stock,
## missing or backwards times, duplicate ids, the game's own limits. Whether the
## times can be run is the checks' work (tools/tt_builder/check/). `cat` is a
## catalogue (catalogue.gd); null skips the catalogue's checks.
static func validate(doc: Dictionary, cat) -> Array:
	var out := []
	var add := func(service: String, index: int, call: int, severity: String, kind: String, message: String):
		out.append({service = service, service_index = index, call_index = call, severity = severity, kind = kind, message = message})
	if doc.get("format", "") != FORMAT:add.call("", -1, -1, "error", "format", "The document's format is not \"%s\"" % FORMAT)
	if str(doc.get("name", "")).strip_edges().is_empty():add.call("", -1, -1, "warn", "name", "The timetable has no name")
	var services = doc.get("services", [])
	if not services is Array:
		add.call("", -1, -1, "error", "format", "\"services\" must be a list")
		return out
	if services.is_empty():add.call("", -1, -1, "info", "empty", "The timetable has no services yet")
	if services.size() > MAX_SERVICES:add.call("", -1, -1, "error", "too_many_services", "The game takes at most %d services" % MAX_SERVICES)
	var seen := {}
	for k in services.size():
		var s = services[k]
		if not s is Dictionary:
			add.call("", k, -1, "error", "format", "Service %d is not an object" % (k + 1))
			continue
		var id := str(s.get("id", ""))
		var label := id if not id.is_empty() else "Service %d" % (k + 1)
		if id.is_empty():add.call(id, k, -1, "error", "bad_id", "%s has no id" % label)
		elif seen.has(id):add.call(id, k, -1, "error", "duplicate_id", "%s: the id is used by another service too" % id)
		elif not _identifier(id):add.call(id, k, -1, "error", "bad_id", "%s: an id is 1-24 letters, digits and _, not starting with a digit" % id)
		seen[id] = true
		var name := str(s.get("name", ""))
		if name.strip_edges().is_empty():add.call(id, k, -1, "warn", "name", "%s has no name (the game shows its id)" % label)
		elif name.length() > 100 or "\n" in name or "[" in name or "]" in name:add.call(id, k, -1, "error", "name", "%s: a name is up to 100 characters, on one line, without [ or ]" % label)
		var stock := str(s.get("stock", ""))
		var stock_row: Dictionary = {}
		if stock.is_empty():add.call(id, k, -1, "error", "unknown_stock", "%s: choose the train" % label)
		elif cat != null:
			stock_row = cat.stock(stock)
			if stock_row.is_empty():add.call(id, k, -1, "error", "unknown_stock", "%s: there is no train \"%s\"" % [label, stock])
		if not stock_row.is_empty():
			var rake := str(s.get("rake", ""))
			if not rake.is_empty() and not stock_row.rakes.any(func(r): return r.id == rake):
				add.call(id, k, -1, "error", "unknown_rake", "%s: %s has no \"%s\" rake" % [label, stock, rake])
		var klass := str(s.get("class", ""))
		if not klass.is_empty() and klass not in ["local", "mail", "superfast", "vande_bharat"]:
			add.call(id, k, -1, "error", "unknown_class", "%s: the class is local, mail, superfast or vande_bharat" % label)
		var calls = s.get("calls", [])
		if not calls is Array:
			add.call(id, k, -1, "error", "format", "%s: \"calls\" must be a list" % label)
			continue
		_validate_calls(calls, cat, id, k, label, add)
	return out

static func _validate_calls(calls: Array, cat, id: String, k: int, label: String, add: Callable) -> void:
	if calls.size() < 2:
		add.call(id, k, -1, "error", "too_few_calls", "%s needs at least a first and a last call" % label)
	var stopping := calls.filter(func(c): return c is Dictionary and not c.get("pass", false)).size()
	if stopping > MAX_STOPS:add.call(id, k, -1, "error", "too_many_calls", "%s stops %d times; the game takes at most %d" % [label, stopping, MAX_STOPS])
	var previous := -1
	var previous_station := ""
	for i in calls.size():
		var c = calls[i]
		if not c is Dictionary:
			add.call(id, k, i, "error", "format", "%s: call %d is not an object" % [label, i + 1])
			continue
		var code := str(c.get("station", ""))
		var where := "%s at %s" % [label, code if not code.is_empty() else "call %d" % (i + 1)]
		var station: Dictionary = {}
		if code.is_empty():add.call(id, k, i, "error", "unknown_station", "%s: call %d has no station" % [label, i + 1])
		elif cat != null:
			station = cat.station(code)
			if station.is_empty():add.call(id, k, i, "error", "unknown_station", "%s: there is no station \"%s\"" % [label, code])
		if not code.is_empty() and code == previous_station:add.call(id, k, i, "error", "same_station", "%s: the call before is at the same station" % where)
		previous_station = code
		var platform := str(c.get("platform", ""))
		if not platform.is_empty() and not station.is_empty() and not station.platforms.any(func(p): return p.id == platform):
			add.call(id, k, i, "error", "unknown_platform", "%s: %s has no platform \"%s\"" % [where, station.name, platform])
		var arr := int(c.get("arr", -1)) if _time_value(c.get("arr", -1)) else -2
		var dep := int(c.get("dep", -1)) if _time_value(c.get("dep", -1)) else -2
		if arr == -2 or dep == -2:
			add.call(id, k, i, "error", "bad_time", "%s: times are whole seconds after midnight, or -1" % where)
			continue
		var passing: bool = c.get("pass", false) == true
		var first := i == 0
		var last := i == calls.size() - 1
		if passing and (first or last):
			add.call(id, k, i, "error", "pass_at_end", "%s: the %s call must stop" % [where, "first" if first else "last"])
		if first:
			if dep < 0:add.call(id, k, i, "error", "missing_time", "%s: the first call needs a departure time" % where)
			elif dep >= DAY:add.call(id, k, i, "error", "time_range", "%s: the first departure must be before midnight (the timetable's day)" % where)
			if arr >= 0:add.call(id, k, i, "info", "ignored_time", "%s: an arrival at the first call is not used" % where)
		elif last:
			if arr < 0:add.call(id, k, i, "error", "missing_time", "%s: the last call needs an arrival time" % where)
			if dep >= 0:add.call(id, k, i, "info", "ignored_time", "%s: a departure from the last call is not used" % where)
		elif passing:
			if arr >= 0 and dep >= 0 and arr != dep:add.call(id, k, i, "warn", "pass_times", "%s: a passing time is one time; the arrival and departure differ" % where)
		else:
			if arr < 0 or dep < 0:add.call(id, k, i, "error", "missing_time", "%s: a stop needs an arrival and a departure time" % where)
			elif dep < arr:add.call(id, k, i, "error", "time_order", "%s: departs before it arrives" % where)
			elif dep == arr:add.call(id, k, i, "warn", "no_dwell", "%s: no time to stand at the stop" % where)
		var start := arr if arr >= 0 and not first else dep
		var end := dep if dep >= 0 and not last else arr
		if start >= 0 and previous >= 0:
			if start < previous:add.call(id, k, i, "error", "time_order", "%s: %s is before the call before it (%s)" % [where, time_text(start), time_text(previous)])
			elif start == previous:add.call(id, k, i, "warn", "no_run", "%s: no running time from the call before" % where)
		if end >= LAST_TIME or start >= LAST_TIME:add.call(id, k, i, "error", "time_range", "%s: the game runs a service within 48 hours of its day's start" % where)
		if end >= 0:previous = end
		elif start >= 0:previous = start
		if station.is_empty() or passing:continue
		if first and station.get("halt", false):
			add.call(id, k, i, "error", "start_at_halt", "%s: %s is a halt without signals; a service can start only where there is a starting signal" % [where, station.name])
		# The game's trains stop only at a platform of a station open to passengers
		# (sim/berth_clearance.gd); elsewhere a call must be a pass.
		if not station.get("passenger", true):
			add.call(id, k, i, "error", "no_passengers", "%s: %s is not open to passengers; a train can only pass it" % [where, station.name])
		if not platform.is_empty():
			var p: Dictionary = {}
			for row: Dictionary in station.platforms:
				if row.id == platform:p = row
			if not p.is_empty() and not p.get("platform", true):
				add.call(id, k, i, "error", "no_platform", "%s: %s has no platform; choose another or leave it to the dispatcher" % [where, p.label])

static func _time_value(value) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= -1

## The game's ids for prepared services: letters, digits and _, not starting with a
## digit, 1-24 characters (persistence/service_starts.gd, sim/service_pack.gd).
static func _identifier(id: String) -> bool:
	return id.length() <= 24 and id.is_valid_identifier()

## Errors only, from validate().
static func errors(findings: Array) -> Array:
	return findings.filter(func(f): return f.severity == "error")
