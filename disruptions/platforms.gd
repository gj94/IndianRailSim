extends RefCounted
## Says so when a train gets another platform than its own because of a disruption: to its
## driver, and to those who ride in it or wait for it.
const Places := preload("res://disruptions/places.gd")
const Roads := preload("res://disruptions/roads.gd")
const EVERY := 5 # seconds of the clock; nothing changes a platform faster than that matters

## Once a second from kind.tick(). `code`: the station; `cut`: whether train t cannot be given
## road r as usual, Callable(t, road, dir) -> bool; `why`: ends "... platform 2 today, not platform 1: ".
static func watch(run, code: String, cut: Callable, why: String) -> void:
	if int(run.now()) % EVERY != 0: return
	var w: RailWorld = run.world()
	var known: Dictionary = run.data.get_or_add("booked", {})
	var coming := {}
	for t: Train in Places.running(w):
		var call := _call(t, code)
		if call.is_empty(): continue
		coming[t.id] = true
		if not known.has(t.id):
			known[t.id] = [call.block, cut.call(t, call.block, int(call.direction))]
			continue
		var was: String = known[t.id][0]
		if was == call.block: continue
		var ours: bool = known[t.id][1] or cut.call(t, was, int(call.direction))
		known[t.id] = [call.block, false]
		if not ours or Roads.name_of(w, was) == Roads.name_of(w, call.block): continue
		var st := Places.station(w, call.block)
		run.tell(["driver"], "At %s you are taken to %s, not %s: %s." % [st.name, Roads.name_of(w, call.block), Roads.name_of(w, was), why], t.id, "info")
		run.tell(["passengers"], "%s comes in on %s at %s today, not %s, because %s." % [named(t), Roads.name_of(w, call.block), st.name, Roads.name_of(w, was), why], t.id)
	for id: String in known.keys():
		if not coming.has(id): known.erase(id)

## The call train t has before it at this station, looked for from the stop before it on, also while it stands there: it may be given
## another platform in the very step in which it leaves. {}: none.
static func _call(t: Train, code: String) -> Dictionary:
	var tt = t.timetable
	var next: int = tt.index + (1 if tt.at_stop else 0)
	for i in range(next, mini(next + 2, tt.stops.size())):
		if preload("res://sim/line_frames.gd").call_code(tt.stops[i]) == code: return tt.stops[i]
	return {}

static func named(t: Train) -> String: return t.service_name if not t.service_name.is_empty() else t.id
