extends RefCounted
## The day's trains over the whole map, Kozhikode to Nagercoil Jn (the density pass, 9
## December 2026; docs/new-day.md, "Full-length trains where the expresses pass them"):
## since the long-haul day one local, overnight (no daytime departure fits within the
## caps); it is the train the expresses pass, so it stands often and never long.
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

## The long-haul day (12 Dec 2026, docs/long-haul-day.md): one local runs the whole map,
## overnight, Nagercoil Jn to Kozhikode. No express ends at both ends of the map: a mail
## over the whole map runs on beyond it (the user: "have believable routes even if our map
## only goes till Kozhikode and Nagercoil").
func test_one_local_runs_the_whole_map_overnight_and_no_express_ends_at_both_ends():
	var locals := []
	for s: Dictionary in _whole_map():
		var c := str(s.journey.category)
		if c != "local": return "a %s ends at both ends of the map: %s" % [c, s.id]
		locals.append(s)
	if locals.size() != 1: return "%d locals over the whole map (1 wanted)" % locals.size()
	if not _overnight(locals[0]): return "%s does not run overnight (%s)" % [locals[0].id, locals[0].departure]
	if str(locals[0].stops[0].name) != "Nagercoil Junction": return "%s does not start at Nagercoil Junction" % locals[0].id
	return true

## The local is passed often: a dozen stands and more for the expresses, none over 30
## minutes (the user's limit at a major station; the longest booked is 28), an hour and a
## half to two and a half of them in all (145 minutes booked).
func test_the_whole_map_locals_stand_often_and_never_long():
	for s: Dictionary in _whole_map():
		if str(s.journey.category) != "local": continue
		var stands := 0; var longest := 0.0; var total := 0.0
		for stop: Dictionary in s.stops:
			var held := float(stop.get("booked_wait_minutes", 0.0))
			if held >= 1.0: stands += 1
			longest = maxf(longest, held); total += held
		if stands < 12: return "%s stands %d times for other trains (12 and more wanted)" % [s.id, stands]
		if longest > 30.0: return "%s is held %.0f min at one call" % [s.id, longest]
		if total < 90.0 or total > 150.0: return "%s is held %.0f min in all" % [s.id, total]
	return true
