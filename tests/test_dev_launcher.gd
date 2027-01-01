extends RefCounted
## The development launcher (game/dev_launch.gd, docs/dev-launcher.md): its flags become a
## start request, bad flags a clear message, and a request the railway Explore by time or
## the departures browser would load. The user, 5 Dec 2026: "a development launcher that
## jumps into a save or a service at a given time under AI control without the UI".
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_platform_or_a_track_becomes_explore_by_times_start_there", "test_a_service_at_a_time_rides_it_there_or_says_when_it_runs", "test_a_service_on_its_own_is_its_prepared_start_with_the_ai_or_you_driving", "test_a_time_between_the_five_minute_states_is_run_on_to_the_second"]
const Dev := preload("res://game/dev_launch.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Times := preload("res://persistence/railway_times.gd")

static func _fails(args: Array, words: String) -> Variant:
	var parsed := Dev.parse(args)
	if parsed.is_empty() or parsed.ok: return "%s was accepted" % [args]
	if not str(parsed.reason).begins_with("Developer start: "): return "the message does not say it is the developer start: " + parsed.reason
	if not words.to_lower() in str(parsed.reason).to_lower(): return "%s: \"%s\" does not mention %s" % [args, parsed.reason, words]
	return true

func test_without_dev_flags_nothing_is_asked():
	if not Dev.parse([]).is_empty(): return "an empty command line asked for a start"
	return true if Dev.parse(["--service=V016", "--benchmark-day=08:00", "--ui-tour=x.txt"]).is_empty() else "other flags were taken for the launcher's"

func test_a_full_command_line_becomes_one_request():
	var parsed := Dev.parse(["--dev-service=v001", "--dev-time=07:20", "--dev-view=headout:right:back", "--dev-speed=x8", "--dev-ai", "--dev-clean", "--dev-weather=Monsoon", "--dev-graphics=epic", "--dev-shot=C:/pics/a.png", "--dev-shot-after=12"])
	if not parsed.get("ok", false): return "refused: %s" % [parsed]
	if not parsed.launch: return "no start"
	var r: Dictionary = parsed.request
	if r.service != "V001" or r.time != 7 * 3600.0 + 20 * 60.0: return "service %s at %s" % [r.service, r.time]
	if r.view.kind != "headout" or r.view.side != 1 or not r.view.back: return "view %s" % [r.view]
	if r.speed != 8 or r.driver != "ai" or not r.clean or r.paused: return "speed %d driver %s clean %s paused %s" % [r.speed, r.driver, r.clean, r.paused]
	if r.weather != "monsoon" or r.graphics != "Epic": return "weather %s graphics %s" % [r.weather, r.graphics]
	if r.shot != "C:/pics/a.png" or r.shot_after != 12.0: return "shot %s after %s" % [r.shot, r.shot_after]
	return true if Dev.describe(r) == "V001 · 07:20 · head out, right, looking back · AI driving · ×8" else "described as " + Dev.describe(r)

func test_times_are_read_as_the_railway_clock_on_either_day():
	var cases := {"07:20": 26400.0, "7:20": 26400.0, "07:20:30": 26430.0, "00:00": 0.0, "31:20": 86400.0 + 26400.0, "D2-07:20": 86400.0 + 26400.0, "d1-23:59": 86340.0}
	for text: String in cases:
		if Dev.parse_time(text) != cases[text]: return "%s read as %s, not %s" % [text, Dev.parse_time(text), cases[text]]
	for bad: String in ["7", "07:60", "07:20:61", "48:00", "D2-24:00", "D3-01:00", "x7:20", "07-20", "", "07:20:00:00"]:
		if Dev.parse_time(bad) >= 0.0: return "%s was taken as a time" % bad
	return true if Dev.time_text(86400.0 + 26400.0) == "D2 07:20" and Dev.time_text(26430.0) == "07:20:30" else "shown as %s, %s" % [Dev.time_text(86400.0 + 26400.0), Dev.time_text(26430.0)]

func test_each_view_is_read_with_its_details():
	var cases := {
		"cab": {kind = "cab"}, "desk": {kind = "desk"}, "free": {kind = "free"}, "tied": {kind = "tied"}, "outside": {kind = "outside", preset = "close"}, "outside:tail": {kind = "outside", preset = "tail"},
		"headout": {kind = "headout", side = -1, back = false}, "HeadOut:Left": {kind = "headout", side = -1, back = false},
		"passenger": {kind = "passenger", which = "first"}, "passenger:last": {kind = "passenger", which = "last"},
		"seat:3": {kind = "seat", coach = 3, seat = 0}, "seat:3:41": {kind = "seat", coach = 3, seat = 41},
		"platform:ERS": {kind = "platform", station = "ERS", platform = 0}, "platform:Ernakulam Junction:3": {kind = "platform", station = "Ernakulam Junction", platform = 3},
		"track:E_1:250": {kind = "track", edge = "E_1", s = 250.0}, "track:A:B:12.5": {kind = "track", edge = "A:B", s = 12.5},
	}
	for text: String in cases:
		var view := Dev.parse_view(text)
		if not view.ok: return "%s refused: %s" % [text, view.reason]
		if view.view != cases[text]: return "%s read as %s" % [text, view.view]
	for bad: String in ["", "cockpit", "cab:left", "outside:above", "headout:up", "passenger:fourth", "seat", "seat:0", "seat:a:1", "platform", "platform:ERS:one", "track:E_1", "track:E_1:-3", "track::5"]:
		if Dev.parse_view(bad).ok: return "%s was taken as a view" % bad
	return true

func test_bad_flags_say_what_is_wrong():
	var cases := [
		[["--dev-servce=V001"], "unknown flag"],
		[["--dev-time=7.20"], "HH:MM"],
		[["--dev-time"], "needs a value"],
		[["--dev-ai=yes", "--dev-time=07:20"], "takes no value"],
		[["--dev-view=cockpit"], "unknown view"],
		[["--dev-time=07:20", "--dev-ai", "--dev-drive"], "choose one"],
		[["--dev-time=07:20", "--dev-view=seat:3", "--dev-drive"], "cannot drive"],
		[["--dev-save=quick", "--dev-service=V001"], "cannot be combined"],
		[["--dev-save=myjourney"], "not a slot"],
		[["--dev-time=07:20", "--dev-speed=3"], "1, 2, 4, 8, 16, 32"],
		[["--dev-time=07:20", "--dev-weather=snow"], "monsoon"],
		[["--dev-time=07:20", "--dev-graphics=Ultra"], "Epic"],
		[["--dev-time=07:20", "--dev-shot=a.jpg"], ".png"],
		[["--dev-time=07:20", "--dev-shot=shots/a.png"], "full path"],
		[["--dev-time=07:20", "--dev-shot-after=5"], "needs --dev-shot"],
		[["--dev-speed=8"], "no start was given"],
		[["--dev-service=V 001"], "not a service id"],
	]
	for case: Array in cases:
		var result: Variant = _fails(case[0], case[1])
		if result is String: return result
	return true

func test_weather_or_graphics_alone_change_a_run_without_starting_one():
	var parsed := Dev.parse(["--dev-weather=overcast", "--dev-graphics=Performance"])
	if not parsed.get("ok", false) or parsed.launch: return "%s" % [parsed]
	var saves := Dev.parse(["--dev-save=3:backup"])
	if not saves.get("ok", false) or saves.request.save != "3" or not saves.request.backup: return "a slot's backup: %s" % [saves]
	var latest := Dev.parse(["--dev-save=Latest"])
	if not latest.get("ok", false) or latest.request.save != "latest": return "latest: %s" % [latest]
	# tools/dev-launch.ps1 passes a file with Windows' own separators.
	for file: String in ["C:\\Users\\me\\saves\\save-1.tgs", "D:/saves/save-2.tgs", "user://saves/save-3.tgs"]:
		var parsed_file := Dev.parse(["--dev-save=" + file])
		if not parsed_file.get("ok", false) or parsed_file.request.save != file: return "%s: %s" % [file, parsed_file]
	return true

func test_homes_developer_page_gives_the_same_flags_and_command():
	var home: Control = preload("res://game/launch_home.gd").new()
	Engine.get_main_loop().root.add_child(home)
	# The page reads the last choices from the user folder (nothing is written here).
	home.show_developer()
	for key in ["save", "weather", "hud"]: home._dev_fields[key].select(0)
	home._dev_fields.service.text = "v001"
	home._dev_fields.time.text = "07:20"
	home._dev_fields.view.text = "platform:Ernakulam Junction:1"
	home._dev_fields.speed.select(3)
	home._dev_fields.driver.select(1)
	var args: PackedStringArray = home._dev_args()
	var command: String = home._dev_command()
	home.queue_free()
	var parsed := Dev.parse(Array(args))
	if not parsed.get("ok", false) or not parsed.launch: return "the page's flags %s were refused: %s" % [args, parsed]
	var r: Dictionary = parsed.request
	if r.service != "V001" or r.time != 26400.0 or r.view.station != "Ernakulam Junction" or r.speed != 8 or r.driver != "ai": return "read back as %s" % [r]
	return true if command == "tools/dev-launch.ps1 -Service v001 -Time 07:20 -View 'platform:Ernakulam Junction:1' -Speed 8 -AI" else "command: " + command

# --- On the installed day (loads prepared states: a few seconds each) -------------------

static func _request(args: Array) -> Dictionary:
	return Dev.parse(args).request

func test_a_service_on_its_own_is_its_prepared_start_with_the_ai_or_you_driving():
	Kerala.todays_railway(false)
	var ai := Dev.prepare(_request(["--dev-service=K1"]))
	if not ai.ok: return "K1: " + ai.reason
	if ai.mode != "departure" or ai.service != "K1" or not ai.dev: return "staged %s %s" % [ai.mode, ai.service]
	if not ai.world.trains.K1.automatic: return "the AI start left K1 to the player"
	var drive := Dev.prepare(_request(["--dev-service=K1", "--dev-drive"]))
	if not drive.ok: return "K1 drive: " + drive.reason
	if drive.world.trains.K1.automatic or drive.world.dispatcher().manual_service != "K1": return "the drive start did not hand K1 to the player"
	var missing := Dev.prepare(_request(["--dev-service=V999"]))
	return true if not missing.ok and "V999" in missing.reason and "V001" in missing.reason else "a missing service: %s" % [missing.get("reason", "accepted")]

func test_a_service_at_a_time_rides_it_there_or_says_when_it_runs():
	Kerala.todays_railway(false)
	var at := Dev.prepare(_request(["--dev-service=V001", "--dev-time=07:20", "--dev-view=headout"]))
	if not at.ok: return "V001 at 07:20: " + at.reason
	var state: Array = Times.catalogue().data.states.filter(func(row): return absf(row.clock - 26400.0) < .5)
	if at.mode != "ride" or at.service != "V001" or state.is_empty() or at.timeline != state[0].id: return "staged %s %s %s" % [at.mode, at.service, at.timeline]
	if absf(at.world.clock_seconds() - 26400.0) > .01: return "clock %s" % at.world.clock_text()
	# One that leaves in the evening.
	var day := preload("res://persistence/operating_days.gd").definition("round_the_clock")
	var evening: Array = preload("res://persistence/service_starts.gd").catalogue(day.starts).data.services.filter(func(r): return r.departure >= 19 * 3600.0 + 300.0 and r.departure < 19 * 3600.0 + 3000.0)
	if evening.is_empty(): return "nothing leaves between 19:05 and 19:50"
	var later := Dev.prepare(_request(["--dev-service=" + str(evening[0].id), "--dev-time=07:20"]))
	if later.ok: return "%s, an evening train, was found running at 07:20" % evening[0].id
	return true if "Try --dev-time=" in later.reason and "19:" in later.reason else "said: " + later.reason

func test_a_time_between_the_five_minute_states_is_run_on_to_the_second():
	Kerala.todays_railway(false)
	var seen := []
	var r := Dev.prepare(_request(["--dev-time=07:21:30"]), "round_the_clock", func(clock: float): seen.append(clock))
	if not r.ok: return r.reason
	if absf(r.world.clock_seconds() - (26400.0 + 90.0)) > .01: return "clock %s, not 07:21:30" % r.world.clock_text()
	if seen.is_empty(): return "no progress was reported while it ran on"
	if not r.get("chosen", false) or not Times.available(r.world).any(func(t): return t.id == r.service): return "the chosen train %s is not running" % r.service
	# The fastest running service, as the benchmark's observer.
	for t: Train in Times.available(r.world):
		if t.speed > r.world.trains[r.service].speed + .001: return "%s runs faster than the chosen %s" % [t.id, r.service]
	var cancelled := Dev.prepare(_request(["--dev-time=07:24"]), "round_the_clock", Callable(), func(): return true)
	if cancelled.ok or not "cancelled" in cancelled.reason: return "cancel was not heard"
	# The first full hour at least an hour after the day's last state, wherever this day ends.
	var states: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/timetables/round_the_clock/times/catalogue.json")).states
	var late := "D2-%02d:00" % (ceili(float(states[-1].clock) / 3600.0) + 1 - 24)
	var outside := Dev.prepare(_request(["--dev-time=" + late]))
	return true if not outside.ok and "outside the prepared day" in outside.reason else "%s: %s" % [late, outside]

func test_a_platform_or_a_track_becomes_explore_by_times_start_there():
	Kerala.todays_railway(false)
	var platform := Dev.prepare(_request(["--dev-time=07:20", "--dev-view=platform:ERS:1"]))
	if not platform.ok: return "ERS 1: " + platform.reason
	if platform.mode != "station" or not platform.spot.has("road") or not platform.spot.has("eye"): return "staged %s %s" % [platform.mode, platform.spot]
	if platform.world.stations[platform.station].code != "ERS": return "at %s" % platform.world.stations[platform.station].name
	# The other places on the same railway (a prepared state takes seconds to load).
	var w: RailWorld = platform.world
	var place := func(view: String) -> Dictionary: return Dev._place({ok = true, world = w, mode = "ride"}, _request(["--dev-time=07:20", "--dev-view=" + view]))
	var by_name: Dictionary = place.call("platform:kottayam")
	if not by_name.ok or w.stations[by_name.station].code != "KTYM": return "Kottayam by name: %s" % [by_name.get("reason", by_name.get("station"))]
	var no_platform: Dictionary = place.call("platform:ERS:99")
	if no_platform.ok or not "its platforms are" in no_platform.reason: return "platform 99: %s" % [no_platform.get("reason", "accepted")]
	var nowhere: Dictionary = place.call("platform:Atlantis")
	if nowhere.ok or not "no station" in nowhere.reason: return "Atlantis: %s" % [nowhere.get("reason", "accepted")]
	var edge: String = platform.spot.road
	var length: float = w.graph.edges[edge].length
	var track: Dictionary = place.call("track:%s:%.1f" % [edge.to_lower(), length * .5])
	if not track.ok: return "beside %s: %s" % [edge, track.reason]
	if track.mode != "track" or track.spot.edge != edge: return "staged %s %s" % [track.mode, track.spot]
	var long: Dictionary = place.call("track:%s:%.0f" % [edge, length + 500.0])
	if long.ok or not "m long" in long.reason: return "past the edge's end: %s" % [long.get("reason", "accepted")]
	var unknown: Dictionary = place.call("track:NO_SUCH_EDGE:5")
	return true if not unknown.ok and "no track edge" in unknown.reason else "unknown edge: %s" % [unknown.get("reason", "accepted")]

func test_a_missing_save_file_is_named():
	var r := Dev.prepare(_request(["--dev-save=C:/no/such/folder/save-9.tgs"]))
	return true if not r.ok and "no save file at C:/no/such/folder/save-9.tgs" in r.reason else "%s" % [r.get("reason", "accepted")]

## The build plays these starts for the shader files (tools/gather-shader-cache.mjs). A new day gives
## the numbers to other trains, and a start that cannot begin stops the build at its end.
func test_every_start_the_build_plays_is_out_on_the_railway_then():
	var day := preload("res://persistence/operating_days.gd").definition("round_the_clock")
	var rows := {}
	for row: Dictionary in preload("res://persistence/service_starts.gd").catalogue(day.starts).data.services: rows[str(row.id)] = row
	var starts := RegEx.create_from_string("--dev-service=(\\w+)', '--dev-time=(\\d\\d):(\\d\\d)'").search_all(FileAccess.get_file_as_string("res://tools/gather-shader-cache.mjs"))
	if starts.size() < 8: return "only %d starts read" % starts.size()
	for found: RegExMatch in starts:
		var id := found.get_string(1)
		if not rows.has(id): return id + " is not in the day"
		var clock := int(found.get_string(2)) * 3600.0 + int(found.get_string(3)) * 60.0
		var calls: Array = rows[id].calls
		if clock < float(rows[id].departure) or clock > float(calls[-1].arrival) - 180.0: return "%s at %s:%s: it runs from %s to %s" % [id, found.get_string(2), found.get_string(3), Dev.time_text(float(rows[id].departure)), Dev.time_text(float(calls[-1].arrival))]
	return true
