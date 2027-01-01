extends RefCounted
## A station no train of the loaded day calls at is open but quiet, one with calls is exactly
## as it always was, even hours before its next train (game/station_calls.gd,
## docs/platform-life.md). Which is which comes from the day's timetable.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_new_train_brings_the_people", "test_a_quiet_station_has_its_staff_and_no_crowd", "test_a_station_hours_from_its_next_train_keeps_its_people", "test_a_station_with_calls_is_exactly_as_it_was", "test_nothing_is_announced_where_nothing_calls", "test_the_timetable_says_who_is_quiet"]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Calls := preload("res://game/station_calls.gd")
const Crowd := preload("res://game/platform_crowd_plan.gd")
const Life := preload("res://game/platform_life_plan.gd")
const Board := preload("res://game/station_board.gd")
const PACK := "res://art/timetables/kerala-round-the-clock.json"
static var _day: RailWorld
static var _plain: RailWorld

## The shipped day's railway, known; and the same railway with no trains, not known: as before.
func _worlds() -> String:
	Kerala.todays_railway(false)
	if _day == null:
		var made: Dictionary = preload("res://sim/service_pack.gd").decode(FileAccess.get_file_as_string(PACK), "kerala_coast")
		if not made.ok: return "the day does not load: " + str(made.reason)
		_day = made.world
		_plain = Kerala.build(true)
		Calls.know(_day)
		Calls.know(_plain)
	return ""

func _called(w: RailWorld) -> Dictionary:
	var roads := {}
	for t: Train in w.trains.values():
		for stop: Dictionary in Board.schedule(t).stops: roads[stop.block] = true
	return roads

func _roles(plan: Dictionary) -> Dictionary:
	var out := {}
	for a: Dictionary in plan.actors: out[a.role] = out.get(a.role, 0) + 1
	for e: Dictionary in plan.extras: out[e.kind] = out.get(e.kind, 0) + 1
	return out

func test_the_timetable_says_who_is_quiet():
	var bad := _worlds()
	if bad != "": return bad
	var roads := _called(_day)
	var owned := {}
	var quiet := 0; var busy := 0
	for st: Dictionary in _day.stations:
		for road in st.platform_tracks: owned[road] = true
		var calls: bool = st.platform_tracks.any(func(r): return roads.has(r))
		if Calls.quiet(_day.graph, st) == calls: return "%s: calls %s, quiet %s" % [st.code, calls, not calls]
		if calls: busy += 1
		else: quiet += 1
		if Calls.quiet(_plain.graph, _plain.stations[0]): return "a railway with no timetable has quiet stations"
	for road in roads:
		if not owned.has(road) and "_PORTAL" not in road: return "a call at %s, which is no station's platform road" % road
	# (How many are quiet is the day's business: 6 of 199 since the whole-map day. One is needed for the tests below.)
	return true if quiet > 0 and busy > 100 else "%d quiet, %d with calls" % [quiet, busy]

func test_a_quiet_station_has_its_staff_and_no_crowd():
	var bad := _worlds()
	if bad != "": return bad
	var seen := {}
	for st: Dictionary in _day.stations:
		if st.platform_tracks.is_empty() or not Calls.quiet(_day.graph, st): continue
		var people := 0
		var crowd := Crowd.plan(_day.graph, st)
		for road in crowd:
			for item in crowd[road]:
				people += 1
				if not item.get("seated", false) or not item.bags.is_empty(): return "%s: somebody waits with luggage or on foot" % st.code
		if people > Crowd.SHELTERING: return "%s: %d people wait" % [st.code, people]
		var plan := Life.plan(_day, st, Vector3.ZERO)
		for role: String in _roles(plan):
			if role not in ["master", "pointsman", "stray", "tap", "dog", "crow", "hand", "fan", "moths"]: return "%s has a %s" % [st.code, role]
		if plan.actors.size() > 3: return "%s: %d on the platforms" % [st.code, plan.actors.size()]
		if str(st.code) == "MDU": seen = _roles(plan)
	if not Calls.quiet(_day.graph, Board.station(_day, "MDU")): return true   # (its trains have come)
	return true if seen.get("master", 0) == 1 else "Madurai is not staffed: %s" % seen

func test_a_station_with_calls_is_exactly_as_it_was():
	var bad := _worlds()
	if bad != "": return bad
	var checked := 0; var lives := 0
	for i in _day.stations.size():
		var st: Dictionary = _day.stations[i]
		if st.platform_tracks.is_empty() or Calls.quiet(_day.graph, st): continue
		var was := Board.station(_plain, st.code)
		if str(Crowd.plan(_day.graph, st)) != str(Crowd.plan(_plain.graph, was)): return "%s: its waiting crowd changed" % st.code
		checked += 1
		if st.code in ["ERS", "TVC", "KTYM", "SRR", "PGT", "NCJ"] or checked % 25 == 0:
			if str(Life.plan(_day, st, Vector3.ZERO)) != str(Life.plan(_plain, was, Vector3.ZERO)): return "%s: its platform life changed" % st.code
			lives += 1
	return true if checked > 100 and lives > 8 else "only %d crowds and %d platforms compared" % [checked, lives]

func test_a_station_hours_from_its_next_train_keeps_its_people():
	var bad := _worlds()
	if bad != "": return bad
	var now := _day.clock_start + 3.0 * 3600.0
	for st: Dictionary in _day.stations:
		if st.get("through_halt", false) or st.platform_tracks.is_empty() or Calls.quiet(_day.graph, st): continue
		var next := INF
		for t: Train in _day.trains.values():
			var tt = Board.schedule(t)
			for i in tt.stops.size():
				if tt.stops[i].block in st.platform_tracks and tt.planned_departure(i) >= now: next = minf(next, tt.planned_departure(i))
		if next - now < 2.0 * 3600.0: continue
		var people := 0
		var crowd := Crowd.plan(_day.graph, st)
		for road in crowd: people += crowd[road].size()
		if people > Crowd.SHELTERING: return true
	return "no station two hours from its next train had its crowd"

func test_a_new_train_brings_the_people():
	var bad := _worlds()
	if bad != "": return bad
	var w: RailWorld = Kerala.build(true)
	var t = preload("res://sim/trial_services.gd").service(w, "NEW", "lhb", [["TEN", 1], ["MDU", 1]], "09:00")
	if t == null: return "no trial service from Tirunelveli to Madurai"
	Calls.know(w)
	var mdu := Board.station(w, "MDU")
	if Calls.quiet(w.graph, mdu): return "Madurai is quiet with a train calling"
	if not Calls.quiet(w.graph, Board.station(w, "DG")): return "Dindigul is not quiet"
	if str(Crowd.plan(w.graph, mdu)) != str(Crowd.plan(_plain.graph, Board.station(_plain, "MDU"))): return "Madurai's crowd is not the usual one"
	return true if _roles(Life.plan(w, mdu, Vector3.ZERO)).get("tea", 0) > 0 else "no tea seller came"

func test_nothing_is_announced_where_nothing_calls():
	var bad := _worlds()
	if bad != "": return bad
	for st: Dictionary in _day.stations:
		if not Calls.quiet(_day.graph, st): continue
		for hour in [0.0, 6.0, 12.0, 18.0]:
			if not preload("res://game/station_announcements.gd").due(_day, st.code, _day.clock_start + hour * 3600.0, {}).is_empty(): return "an announcement at " + st.code
	return true
