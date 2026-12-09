extends RefCounted
## The day's trains over the whole map, Kozhikode to Nagercoil Jn (the density pass, 9
## December 2026; docs/new-day.md, "Full-length trains where the expresses pass them"):
## two locals and two mails, one of each by day and one overnight; the locals are the
## trains the expresses pass, so they stand often and never long.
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

func test_two_locals_and_two_mails_run_the_whole_map_one_of_each_overnight():
	var by := {"local": [], "mail": []}
	for s: Dictionary in _whole_map():
		var c := str(s.journey.category)
		if not by.has(c): return "a %s over the whole map: %s" % [c, s.id]
		by[c].append(s)
	for c: String in by:
		if by[c].size() != 2: return "%d %ss over the whole map (2 wanted)" % [by[c].size(), c]
		var night: Array = by[c].filter(func(s): return _overnight(s))
		if night.size() != 1: return "%d overnight %ss (1 wanted): %s" % [night.size(), c, by[c].map(func(s): return "%s %s" % [s.id, s.departure])]
		if str(by[c][0].stops[0].name) == str(by[c][1].stops[0].name): return "both %ss run the same way" % c
	return true

## The locals are passed often: a dozen stands and more for the expresses, none over 20
## minutes (the loop cap of 15 and the 7 minutes in all a long added local may stand
## beyond the caps), an hour and a half to two and a quarter of them in all.
func test_the_whole_map_locals_stand_often_and_never_long():
	for s: Dictionary in _whole_map():
		if str(s.journey.category) != "local": continue
		var stands := 0; var longest := 0.0; var total := 0.0
		for stop: Dictionary in s.stops:
			var held := float(stop.get("booked_wait_minutes", 0.0))
			if held >= 1.0: stands += 1
			longest = maxf(longest, held); total += held
		if stands < 12: return "%s stands %d times for other trains (12 and more wanted)" % [s.id, stands]
		if longest > 20.0: return "%s is held %.0f min at one call" % [s.id, longest]
		if total < 90.0 or total > 140.0: return "%s is held %.0f min in all" % [s.id, total]
	return true
