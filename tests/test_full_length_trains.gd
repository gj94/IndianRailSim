extends RefCounted
## The day's trains over the whole map, Kozhikode to Nagercoil Jn (the density pass, 9
## December 2026; docs/new-day.md, "Full-length trains where the expresses pass them"):
## locals, one each way, at least one of them overnight; the expresses pass them, and they are never held long.
const PACK := "res://art/timetables/kerala-round-the-clock.json"
const ENDS := ["Kozhikode", "Nagercoil Junction"]

static func _whole_map() -> Array:
	var data = JSON.parse_string(FileAccess.get_file_as_string(PACK))
	var out := []
	for s: Dictionary in data.services:
		var first := str(s.stops[0].name); var last := str(s.stops[-1].name)
		if first in ENDS and last in ENDS and first != last: out.append(s)
	return out

static func _start(s: Dictionary) -> float:
	var p := str(s.departure).split(":")
	return float(p[0]) * 60.0 + float(p[1])

## Leaves in the evening and arrives the next morning.
static func _overnight(s: Dictionary) -> bool:
	return _start(s) >= 17.0 * 60.0 and _start(s) + float(s.stops[-1].minutes_from_origin) >= 24.0 * 60.0 + 3.0 * 60.0

## The whole-map day (27 Dec 2026, docs/whole-map/planner.md): one local each way runs the whole
## map. Both ran overnight until the day of 733 trains (28 Dec 2026): there the one from Kozhikode (L077) leaves
## at 08:10, so that expresses can pass it more than ten times, as the plan wants of a few trains (planner.md, "Overtaken
## ten times"); the one from Nagercoil Jn (L243) keeps the night. The user
## decided on 29 December 2026 that this timetable stays as it is; so one of the two by night is enough.
## No express ends at both ends of the map: a mail over the whole map runs
## on beyond it (the user: "have believable routes even if our map only goes till Kozhikode and
## Nagercoil"). The long-haul day before it had one, from Nagercoil Jn;
## the user asked for a couple of locals over the whole map, so one each way is what was wanted.
func test_a_local_each_way_runs_the_whole_map_one_overnight_and_no_express_ends_at_both_ends():
	var starts := {}; var by_night := 0
	for s: Dictionary in _whole_map():
		var c := str(s.journey.category); var from := str(s.stops[0].name)
		if c != "local": return "a %s ends at both ends of the map: %s" % [c, s.id]
		if starts.has(from): return "%s and %s both start at %s" % [starts[from], s.id, from]
		if _overnight(s): by_night += 1
		starts[from] = s.id
	for end: String in ENDS:
		if not starts.has(end): return "no local runs the whole map from %s" % end
	if by_night < 1: return "neither runs overnight: %s" % [starts.values()]
	return true

## The expresses pass it, and it is never held long for them: none over 30 minutes (the user's
## limit at a major station), two and a half hours at most in all. The user wants few long holds,
## so the dozen stands asked for on the long-haul day are not asked any more: with the passing loops the expresses mostly pass while it calls (2 and 5
## booked stands, 8 and 30 minutes), where the long-haul day's stood 13 times, 95 minutes.
func test_the_whole_map_locals_are_passed_and_never_held_long():
	var traffic: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/timetables/round_the_clock/service-traffic.json")).services
	for s: Dictionary in _whole_map():
		if str(s.journey.category) != "local": continue
		var longest := 0.0; var total := 0.0
		for stop: Dictionary in s.stops:
			var held := float(stop.get("booked_wait_minutes", 0.0))
			longest = maxf(longest, held); total += held
		if longest > 30.0: return "%s is held %.0f min at one call" % [s.id, longest]
		if total > 150.0: return "%s is held %.0f min in all" % [s.id, total]
		if int(traffic[s.id].overtaken) < 1: return "nothing passes %s" % s.id
	return true
