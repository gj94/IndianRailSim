extends RefCounted
## Edits on a ttb/1 document (docs/tt-builder-app.md): plain functions on the Dictionary,
## with no undo and no UI, so the app's model can wrap each in one undo step and the tests
## can call them directly. Times are seconds after midnight, -1 for none.

const DAY := 86400


## The next free id of the form S001, S002, ...
static func next_service_id(doc: Dictionary, taken: Dictionary = {}) -> String:
	var used := taken.duplicate()
	for service in doc.services:
		used[service.id] = true
	var n := 1
	while used.has("S%03d" % n):
		n += 1
	return "S%03d" % n


static func new_call(station: String, platform := "", arr := -1, dep := -1, passing := false) -> Dictionary:
	return {"station": station, "platform": platform, "arr": arr, "dep": dep, "pass": passing}


static func new_service(doc: Dictionary, stock: String) -> Dictionary:
	var id := next_service_id(doc)
	return {"id": id, "name": "New service %s" % id, "stock": stock, "calls": []}


## Inserts the service at `at` (the end when -1); returns its index.
static func add_service(doc: Dictionary, service: Dictionary, at := -1) -> int:
	if at < 0 or at > doc.services.size():
		at = doc.services.size()
	doc.services.insert(at, service)
	return at


static func duplicate_service(doc: Dictionary, index: int) -> int:
	var copy: Dictionary = doc.services[index].duplicate(true)
	copy.id = next_service_id(doc)
	copy.name = _copy_name(doc, copy.name)
	return add_service(doc, copy, index + 1)


static func _copy_name(doc: Dictionary, name: String) -> String:
	var names := {}
	for s in doc.services:
		names[s.name] = true
	var base := name + " copy"
	if not names.has(base):
		return base
	var n := 2
	while names.has("%s %d" % [base, n]):
		n += 1
	return "%s %d" % [base, n]


static func delete_service(doc: Dictionary, index: int) -> void:
	doc.services.remove_at(index)


## Moves a service up (delta -1) or down (+1); returns its new index.
static func move_service(doc: Dictionary, index: int, delta: int) -> int:
	var to := clampi(index + delta, 0, doc.services.size() - 1)
	if to == index:
		return index
	var service = doc.services[index]
	doc.services.remove_at(index)
	doc.services.insert(to, service)
	return to


## The first call has only a departure and the last only an arrival (the contract).
static func normalise_ends(service: Dictionary) -> void:
	var calls: Array = service.calls
	if calls.is_empty():
		return
	calls[0].arr = -1
	if calls.size() > 1:
		calls[-1].dep = -1
		calls[0].pass = false
		calls[-1].pass = false


static func insert_call(service: Dictionary, at: int, call: Dictionary) -> int:
	at = clampi(at, 0, service.calls.size())
	# A call that stops being the last one keeps its arrival and needs a departure;
	# one that stops being the first keeps its departure.
	service.calls.insert(at, call)
	normalise_ends(service)
	return at


static func delete_call(service: Dictionary, at: int) -> void:
	service.calls.remove_at(at)
	normalise_ends(service)


static func move_call(service: Dictionary, at: int, delta: int) -> int:
	var to := clampi(at + delta, 0, service.calls.size() - 1)
	if to == at:
		return at
	var call = service.calls[at]
	service.calls.remove_at(at)
	service.calls.insert(to, call)
	normalise_ends(service)
	return to


## The time a call is reached (its arrival, or its departure when it has none), -1 if untimed.
static func reach_time(call: Dictionary) -> int:
	return call.arr if call.arr >= 0 else call.dep


## The time a call is left (its departure, or its arrival when it has none), -1 if untimed.
static func leave_time(call: Dictionary) -> int:
	return call.dep if call.dep >= 0 else call.arr


## The last time before field `field` of call `at`: the call's own arrival for its
## departure, else the nearest earlier call's departure (or arrival). -1 if none.
static func time_before(service: Dictionary, at: int, field: String) -> int:
	var calls: Array = service.calls
	if field == "dep" and at < calls.size() and calls[at].arr >= 0:
		return calls[at].arr
	for i in range(mini(at, calls.size()) - 1, -1, -1):
		var t := leave_time(calls[i])
		if t >= 0:
			return t
	return -1


## The stations a path passes between call `at` and the next one, without the two ends.
static func stations_between(cat, service: Dictionary, at: int) -> Array:
	var calls: Array = service.calls
	if cat == null or at < 0 or at + 1 >= calls.size():
		return []
	var p: Dictionary = cat.path(calls[at].station, calls[at + 1].station)
	if not p.get("ok", false):
		return []
	var between: Array = p.stations.slice(1, p.stations.size() - 1)
	return between


## Inserts the stations passed between call `at` and the next as passing calls (no times,
## the dispatcher's platform); returns how many were inserted.
static func insert_passing(cat, service: Dictionary, at: int) -> int:
	var between := stations_between(cat, service, at)
	for i in between.size():
		service.calls.insert(at + 1 + i, new_call(between[i], "", -1, -1, true))
	return between.size()


## insert_passing for every gap of the service; returns how many were inserted.
static func insert_all_passing(cat, service: Dictionary) -> int:
	var total := 0
	var i := 0
	while i < service.calls.size() - 1:
		var n := insert_passing(cat, service, i)
		total += n
		i += n + 1
	return total


static func shift_service(service: Dictionary, delta: int) -> void:
	for call in service.calls:
		if call.arr >= 0:
			call.arr += delta
		if call.dep >= 0:
			call.dep += delta


static func first_departure(service: Dictionary) -> int:
	for call in service.calls:
		var t := leave_time(call)
		if t >= 0:
			return t
	return -1


static func last_arrival(service: Dictionary) -> int:
	for i in range(service.calls.size() - 1, -1, -1):
		var t := reach_time(service.calls[i])
		if t >= 0:
			return t
	return -1


## Copies of service `index` leaving every `every_s` from `from_s` to `to_s` (first
## departures; the original's own time is skipped). Inserted after the original, in time
## order; returns their indexes.
static func repeat_service(doc: Dictionary, index: int, every_s: int, from_s: int, to_s: int, text := Callable()) -> Array:
	var original: Dictionary = doc.services[index]
	var start := first_departure(original)
	var made := []
	if start < 0 or every_s <= 0 or to_s < from_s:
		return made
	var taken := {}
	var at := index + 1
	var t := from_s
	while t <= to_s:
		if t != start:
			var copy: Dictionary = original.duplicate(true)
			shift_service(copy, t - start)
			copy.id = next_service_id(doc, taken)
			taken[copy.id] = true
			var stamp: String = text.call(t) if text.is_valid() else "%02d:%02d" % [t / 3600, (t % 3600) / 60]
			copy.name = "%s %s" % [_base_name(original.name), stamp]
			doc.services.insert(at, copy)
			made.append(at)
			at += 1
		t += every_s
	return made


static func _base_name(name: String) -> String:
	# "Kollam MEMU 06:15" repeats as "Kollam MEMU 06:45", not "Kollam MEMU 06:15 06:45".
	var parts := name.split(" ")
	if parts.size() > 1 and parts[-1].contains(":") and parts[-1].replace(":", "").is_valid_int():
		parts.remove_at(parts.size() - 1)
		return " ".join(parts)
	return name


## The return working of service `index`: the calls reversed, the running and dwell times
## mirrored, leaving its last station `layover_s` after it arrives. Platforms are cleared
## (the dispatcher chooses) unless `keep_platforms`; the first call keeps the platform the
## train arrived at. Inserted after the original; returns its index.
static func return_working(doc: Dictionary, index: int, layover_s: int, keep_platforms := false) -> int:
	var original: Dictionary = doc.services[index]
	var calls: Array = original.calls
	var end := last_arrival(original)
	var back := {"id": next_service_id(doc), "name": "%s return" % original.name, "stock": original.stock, "calls": []}
	if end < 0:
		end = 0
	var start := end + layover_s
	for i in range(calls.size() - 1, -1, -1):
		var c: Dictionary = calls[i]
		var arr: int = start + (end - c.dep) if c.dep >= 0 else -1
		var dep: int = start + (end - c.arr) if c.arr >= 0 else -1
		if c.pass and (c.arr < 0) != (c.dep < 0):
			# A pass with one time keeps it in the same field.
			var t := start + end - maxi(c.arr, c.dep)
			arr = t if c.arr >= 0 else -1
			dep = t if c.dep >= 0 else -1
		var platform: String = c.platform if keep_platforms or i == calls.size() - 1 else ""
		back.calls.append(new_call(c.station, platform, arr, dep, c.pass))
	if not back.calls.is_empty():
		# The train leaves its terminus at the turnround time.
		back.calls[0].dep = start
	normalise_ends(back)
	return add_service(doc, back, index + 1)


## Applies a finding's suggestion ({"arr": 22140}, {"dep": ...}, {"platform": ...}, ...) to
## call `at` of the service, or to the service when `at` is -1. Returns false if nothing applied.
static func apply_suggestion(service: Dictionary, at: int, suggestion: Dictionary) -> bool:
	if suggestion.is_empty():
		return false
	var target: Dictionary = service
	if at >= 0:
		if at >= service.calls.size():
			return false
		target = service.calls[at]
	for key in suggestion:
		var value = suggestion[key]
		if typeof(value) == TYPE_FLOAT and key in ["arr", "dep"]:
			value = int(value)
		target[key] = value
	return true


## Where the service's id is in the document, -1 if it is not.
static func index_of(doc: Dictionary, id: String) -> int:
	for i in doc.services.size():
		if doc.services[i].id == id:
			return i
	return -1
