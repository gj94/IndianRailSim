extends RefCounted
## The installed day as the short drives read it (docs/disruptions/drives.md): the services with
## their booked and real times at every call, the recorded states, and every crossing and
## overtake of the day as it was run (starts/traffic.json). The real times are the made day's
## audit.json, which is with the source and not in the packaged game: without it the booked ones
## stand in.
const Starts := preload("res://persistence/service_starts.gd")
const Times := preload("res://persistence/railway_times.gd")

## {ok, reason, services: {id: {...}}, states: [{id, clock}], events: [...]}
static func installed(day: Dictionary) -> Dictionary:
	var starts := Starts.catalogue(day.starts)
	if not starts.ok: return {ok = false, reason = starts.reason}
	var times := Times.catalogue(day.times)
	if not times.ok: return {ok = false, reason = times.reason}
	var traffic = _json(day.starts.path_join("traffic.json"))
	var audit = _json(day.starts.get_base_dir().path_join("audit.json"))
	var actual: Dictionary = audit.get("services", {}) if audit is Dictionary else {}
	return from(starts.data.services, times.data.states, traffic.get("events", []) if traffic is Dictionary else [], actual)

static func _json(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null

static func from(rows: Array, states: Array, events: Array, actual: Dictionary) -> Dictionary:
	var day := {ok = true, reason = "", services = {}, states = [], events = events}
	for state: Dictionary in states: day.states.append({id = str(state.id), clock = float(state.clock)})
	for row: Dictionary in rows:
		var real: Dictionary = actual.get(row.id, {})
		var arrivals: Array = real.get("actual_arrivals", []); var departures: Array = real.get("actual_departures", [])
		var calls := []
		for i in row.calls.size():
			var call: Dictionary = row.calls[i]
			var arr: float = float(arrivals[i]) if i < arrivals.size() and float(arrivals[i]) >= 0.0 else float(call.arrival)
			var dep: float = float(departures[i]) if i < departures.size() and float(departures[i]) >= 0.0 else float(call.departure)
			calls.append({name = str(call.name), edge = not str(call.get("boundary", "")).is_empty(), metres = float(call.distance_m),
				booked_arr = float(call.arrival), booked_dep = float(call.departure), arr = arr, dep = maxf(arr, dep) if i > 0 else dep})
		var journey: Dictionary = row.get("journey", {})
		day.services[row.id] = {id = str(row.id), name = str(row.name), stock = str(row.stock), cars = int(row.cars), start_clock = float(row.start_clock),
			category = str(journey.get("category", "")), origin = str(journey.get("origin", row.origin)), destination = str(journey.get("destination", row.destination)), calls = calls}
	return day

## What tells one installed day from another: a list of drives is of the day it was found in.
static func stamp(day: Dictionary) -> String:
	var parts := PackedStringArray()
	for path in [day.starts.path_join("catalogue.json"), day.starts.path_join("traffic.json"), day.times.path_join("catalogue.json")]:
		parts.append(FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "none")
	return "\n".join(parts).sha256_text()
