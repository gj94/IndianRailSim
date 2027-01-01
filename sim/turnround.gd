extends RefCounted
## A rake that ends one service and goes out again as another (docs/chennai/engine.md, "Turnround"):
## a suburban train comes into its terminal platform and leaves within minutes under the next number. The
## pack writes `forms: "<service>"` on the service that ends; both timetables carry the link, so it
## is saved with them:
##   the ending service's last stop:  forms = the next service, turn_minutes = the least time between
##   the next service's first stop:   formed_by = the ending service
## The rake stands where it ended (it goes to no depot), and the next service takes its place
## there, on the same metres of the same road, facing its own way: in one moment, between two steps,
## with no route set for either. The next service comes neither out of a depot nor onto an empty platform while its
## rake is still to come, so it leaves late when the rake is late. The link ends (`waits_for`), and both
## services do as they always did, when the ending service is driven by hand, is gone, or went to a depot.
const Reversal := preload("res://sim/reversal.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Frames := preload("res://sim/line_frames.gd")

## Links `next` to the rake of `ending`; the reason why not, or "".
static func link(w, ending: Train, next: Train, minutes: float = -1.0) -> String:
	if ending == next: return "A service cannot form itself"
	var last: Dictionary = ending.timetable.stops[-1]; var first: Dictionary = next.timetable.stops[0]
	if last.has("boundary") or first.has("boundary"): return "A service at the edge of the map forms no other"
	if Frames.call_code(last) != Frames.call_code(first): return "%s starts at another station than %s ends at" % [next.id, ending.id]
	if ending.stock_kind != next.stock_kind or ending.rake_profile != next.rake_profile: return "%s has another rake than %s" % [next.id, ending.id]
	if last.has("forms") or first.has("formed_by"): return "%s and %s: a rake forms one service" % [ending.id, next.id]
	if next.lifecycle != "scheduled": return "%s is on the railway already" % next.id
	if minutes < 0.0: minutes = Reversal.default_minutes(ending) if int(first.direction) != int(last.direction) else 1.0
	if next.timetable.departure < ending.timetable.planned_arrival(ending.timetable.stops.size() - 1) + minutes * 60.0: return "%s leaves less than %.1f min after %s arrives" % [next.id, minutes, ending.id]
	last.forms = next.id; last.turn_minutes = minutes
	first.formed_by = ending.id
	return ""

## The service that `t`, ending, is to form, while it still waits for it; or null.
static func forms(w, t: Train) -> Train:
	var tt = t.timetable
	if tt == null or tt.stops.is_empty() or not tt.stops[-1].has("forms"): return null
	var next: Train = w.trains.get(tt.stops[-1].forms)
	return next if next != null and waits_for(w, next) == t else null

## The service whose rake `t`, not yet on the railway, waits for; or null.
static func waits_for(w, t: Train) -> Train:
	if t.lifecycle != "scheduled" or t.timetable == null or not t.timetable.stops[0].has("formed_by"): return null
	var ending: Train = w.trains.get(t.timetable.stops[0].formed_by)
	if ending == null or ending.timetable == null or ending.lifecycle not in ["scheduled", "active"]: return null
	if ending.depot.get("phase", "") in ["working", "stabled"] or ending.timetable.stops[-1].get("forms", "") != t.id: return null
	if not ending.automatic or w.dispatcher().manual_service == ending.id: return null
	return ending

## Whether the last call of `t` may be on `road`, entered in `dir`: where the service it forms can
## start, or else, forming none, as any train that ends (depot_workings.gd).
static func ends_on(w, t: Train, st: Dictionary, road: String, dir: int, via: Array = []) -> bool:
	var next := forms(w, t)
	if next == null: return preload("res://sim/depot_workings.gd").terminal_road_compatible(w, st, road, dir, via)
	return _leads_on(w, next, road, Berth.marker(w, t, road, dir), dir, t.length)

static func _leads_on(w, next: Train, road: String, s: float, dir: int, length: float) -> bool:
	var out: int = int(next.timetable.stops[0].direction)
	return w.graph.allows(road, out) and w._reaches(road, out, s if out == dir else s - dir * length, next.timetable.stops[1])

## Once a second for a service near its time that waits for a rake (service_lifecycle.gd): puts it in
## the rake's place when that has unloaded and changed ends. Returns whether it did.
static func take_over(w, t: Train, ending: Train) -> bool:
	t.status = "Waiting for its rake · " + ending.id
	if not ending.service_complete or ending.depot.get("phase", "") != "unloading" or w.clock_seconds() < ending.depot.release: return false
	if ending.speed > .01 or ending.emergency or ending.path.size() != 1: return false
	if preload("res://sim/passenger_service.gd").departure_blocked(ending): return false
	if w.disruptions != null and w.disruptions.standing.has(ending.id): return false
	var last: Dictionary = ending.timetable.stops[-1]
	if w.clock_seconds() < ending.timetable.actual_arrivals[-1] + float(last.turn_minutes) * 60.0: return false
	var road: String = ending.path[0].edge
	var first: Dictionary = t.timetable.stops[0]
	if not _leads_on(w, t, road, ending.head_s, int(ending.path[0].dir), ending.length):
		# (Ended on a road the next service cannot leave from: each goes its own way.)
		last.erase("forms"); first.erase("formed_by")
		return false
	if w.signals.values().any(func(s): return s.owner == ending.id): return false
	if int(ending.path[0].dir) != int(first.direction):
		if not preload("res://sim/fouling.gd").may_turn(w, ending) or not ending.turn_back(w.graph, ending.can_change_ends): return false
	t.path = ending.path.duplicate(true); t.head_s = ending.head_s
	t.cab_end = ending.cab_end; t.odometer = ending.odometer
	t.speed = 0.0; t.controller = -1.0
	first.block = road; first.s = t.head_s
	t.lifecycle = "active"
	t.status = "Preparing for booked departure"
	ending.lifecycle = "stored"
	# (Its last exchange is over: who walked where is half of a finished train's room in a save.)
	if ending.passengers.has("events"): ending.passengers.events = []
	ending.depot = {phase = "stabled", stabled_at = w.clock_seconds(), road = road, name = Frames.platform_station(w, road).get("name", road)}
	ending.status = "Service complete · goes on as " + t.id
	w.dispatch_holds.erase(ending.id)
	w.dispatcher().platform_preferences.erase(ending.id)
	for kept in w.depot_reservations.keys():
		if w.depot_reservations[kept] == ending.id: w.depot_reservations.erase(kept)
	w.native_invalidate()
	return true
