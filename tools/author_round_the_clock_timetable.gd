extends SceneTree
## Author the Kerala Round the Clock day (356 services, predictive V2) from
## tools/timetables/kerala_round_the_clock.gd, planned from scratch on the whole
## map by kerala_overtakes.gd's path planner in free mode, and print the plan.
## <godot> --headless --path . --script res://tools/author_round_the_clock_timetable.gd [-- --output=res://... --check --log --plan=res://...json]
var PATH := "res://art/timetables/kerala-round-the-clock.json"
var capacity := {}
func _initialize() -> void:call_deferred("run")
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):PATH = arg.trim_prefix("--output=")
	# --day=<definitions script>: another day's definitions in the same form (the long-haul
	# day, tools/timetables/kerala_long_haul.gd). Such a day has no kept departures.
	# The installed day is the long-haul day (12 Dec 2026, docs/long-haul-day.md);
	# --day=res://tools/timetables/kerala_round_the_clock.gd authors the day before it.
	var DAY := "res://tools/timetables/kerala_long_haul.gd"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--day="):DAY = arg.trim_prefix("--day=")
	var own_day := DAY == "res://tools/timetables/kerala_round_the_clock.gd"
	var Gen = load("res://tools/timetables/kerala_overtakes.gd")
	Gen.pattern_override = load(DAY).PATTERN
	Gen.terminals = load(DAY).TERMINALS
	var slack: Dictionary = load(DAY).HOLDS_AS_SLACK
	Gen.holds_as_slack = slack.values().has(true)
	Gen.slack_coast_line = slack.get("coast_line", false)
	Gen.slack_nagercoil_line = slack.get("nagercoil_line", false)
	Gen.slack_double_line = slack.get("double_line", false)
	Gen.planner_tuning = load(DAY).PLANNER.duplicate()
	# --refuge-road=on|off: the planner's refuge road rule (path_planner.gd) either
	# way; --planner=<setting>=on|off|<number> any planner setting. For before-and-after
	# reports and trials (never for the pack).
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--refuge-road="):Gen.planner_tuning.refuge_road = arg.trim_prefix("--refuge-road=") == "on"
		# --stand-caps: the day's STAND_CAPS as the planner's stand_caps (trials only).
		if arg == "--stand-caps":Gen.planner_tuning.stand_caps = load(DAY).STAND_CAPS
		if arg.begins_with("--planner="):
			var kv := arg.trim_prefix("--planner=").split("=")
			Gen.planner_tuning[kv[0]] = (kv[1] == "on") if kv[1] in ["on", "off"] else float(kv[1])
	# The new day (docs/new-day.md): the five further lines are on by default; with
	# them off (TRAIN_GAME_TODAYS_RAILWAY=1) the day is the R101 one.
	var Kerala := load("res://sim/layouts/kerala_coast.gd")
	var trial: Dictionary = {}
	var new_day: bool = Kerala.palakkad_line and Kerala.nilambur_line and Kerala.guruvayur_line and Kerala.shoranur_chord and Kerala.ernakulam_chord
	if new_day:
		Gen.extra_pattern = load(DAY).EXTRA_PATTERN
		Gen.routes = load(DAY).ROUTES
		# --capacity=<name>: a named variant of the day (kerala_round_the_clock.gd CAPACITY):
		# route rows added after the day's own (their ids follow), moves, free and cut on top,
		# BOOKING settings over the day's. Off (no argument): the day as defined.
		# The day's own variant (kerala_round_the_clock.gd DAY_CAPACITY, "" none) unless
		# --capacity names another ("--capacity=" none).
		var variant: String = load(DAY).DAY_CAPACITY
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--capacity="):variant = arg.trim_prefix("--capacity=")
		if not variant.is_empty():
			capacity = load(DAY).CAPACITY[variant]
			Gen.optional_from = Gen.routes.size()
			Gen.routes = Gen.routes + Array(capacity.get("routes", []))
		Gen.general_terminals = load(DAY).GENERAL_TERMINALS
		# The day's own 356 trains leave when they did on the R101 railway.
		if own_day:Gen.pinned_departures = JSON.parse_string(FileAccess.get_file_as_string("res://tools/timetables/round_the_clock_r101_departures.json"))
		# The waits pass (docs/new-day.md): every train's planned-from time, fixed, with
		# the hand moves on top; and the few trains cut where the line is overloaded.
		var fixed_path := "res://tools/timetables/round_the_clock_fixed_departures.json"
		if own_day and FileAccess.file_exists(fixed_path) and not "--free" in OS.get_cmdline_user_args():
			Gen.fixed_departures = JSON.parse_string(FileAccess.get_file_as_string(fixed_path))
			var moves: Dictionary = load(DAY).MOVES.duplicate()
			# --trial=<json file> {"moves": {...}, "free": [...], "cut": [...], "uncut": [...]}: a move
			# there replaces the definitions' move of that train; free and cut add to theirs,
			# uncut takes trains out of their cut. Inputs on
			# top of the definitions, for trying move sets side by side (never for the pack).
			moves.merge(capacity.get("moves", {}), true)
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--trial="):
					trial = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--trial=")))
					moves.merge(trial.get("moves", {}), true)
			for id in moves:
				var at: float = load("res://sim/world_clock.gd").parse_time(Gen.fixed_departures[id]) + float(moves[id]) * 60.0
				Gen.fixed_departures[id] = "%02d:%02d" % [int(at / 3600.0), int(fposmod(at, 3600.0) / 60.0)]
		# The single legs come from the layout (kerala_overtakes.layout_legs), plus any
		# listed by hand in SINGLE_LEGS.
		if not "--no-legs" in OS.get_cmdline_user_args():
			Gen.single_legs = load(DAY).SINGLE_LEGS
			Gen.legs_from_layout = true
		# Running times from the trains' own physics (7 Dec 2026): BOOKING in the
		# definitions; for trials (never for the pack) --physics=on|off,
		# --allowance=<share of the minimum> and --booking-mode=replace|floor (which turn it
		# on), and --no-booking-rules (the planner settings that go with it off).
		Gen.booking = load(DAY).BOOKING.duplicate(true)
		for key in capacity.get("booking", {}):Gen.booking[key] = capacity.booking[key]
		for key in capacity.get("planner", {}):Gen.booking.planner[key] = capacity.planner[key]
		for arg in OS.get_cmdline_user_args():
			if arg == "--physics=on" or arg.begins_with("--allowance="):Gen.booking.physics = true
			if arg.begins_with("--allowance="):Gen.booking.allowance = float(arg.trim_prefix("--allowance="))
			if arg.begins_with("--booking-mode="):
				Gen.booking.physics = true
				Gen.booking.mode = arg.trim_prefix("--booking-mode=")
			if arg == "--no-booking-rules":Gen.booking.erase("planner")
			# --booking=<key>=<number>: a BOOKING setting other than the planner's (trials only).
			if arg.begins_with("--booking="):
				var bkv := arg.trim_prefix("--booking=").split("=")
				Gen.booking[bkv[0]] = float(bkv[1])
			if arg == "--physics=off":Gen.booking = {}
		Gen.free = load(DAY).FREE.duplicate() + Array(trial.get("free", [])) + Array(capacity.get("free", []))
		Gen.cut = load(DAY).CUT.duplicate() + Array(trial.get("cut", [])) + Array(capacity.get("cut", []))
		for id in Array(capacity.get("uncut", [])):Gen.cut.erase(id)
		# A trial's "uncut" list restores trains the definitions cut (for trying them back).
		for id in Array(trial.get("uncut", [])):Gen.cut.erase(id)
	Gen.pinned = false
	Gen.via_kottayam = true
	Gen.north_services = true
	var w = load("res://sim/layouts/kerala_coast.gd").build(true)
	var began := Time.get_ticks_msec()
	var day: Dictionary = Gen.pack(w, true)
	if not day.ok:printerr(day.reason);quit(1);return
	day.data.name = "Kerala Round the Clock · Predictive V2"
	day.data.provenance.notice = "Not a published Indian Railways timetable. A new authored day of %d services, busier through the night%s; portal times are corridor entry or exit times and distant journey names are off-map continuations. Booked waits come from an offline path plan in precedence order." % [day.data.services.size(), ", over the Palakkad line to Coimbatore, the Nilambur and Guruvayur branches and the Shoranur and Ernakulam chords" if new_day else ""]
	# Booked passers (10 Dec 2026): each booked overtake is written at the passed train's call
	# there (`passers`: the ids of the trains booked to pass it), so the dispatcher can hold it
	# for those trains and not for them elsewhere (rule booked_passers). On the trial day about
	# half the booked overtakes happened where booked; the rest were made somewhere else.
	# Always for the long-haul day (its dispatcher rule booked_passers reads them).
	if "--passers" in OS.get_cmdline_user_args() or not own_day:
		var by_id := {}
		for sv: Dictionary in day.data.services:by_id[sv.id] = sv
		for o: Dictionary in day.overtakes:
			var sv: Dictionary = by_id.get(str(o.passed), {})
			for stop: Dictionary in sv.get("stops", []):
				if str(stop.block).get_slice("_P", 0) == str(o.station):
					if not stop.has("passers"):stop.passers = []
					if str(o.passer) not in stop.passers:stop.passers.append(str(o.passer))
					break
	var checked: Dictionary = load("res://sim/service_pack.gd").build(day.data)
	if not checked.ok:printerr(checked.reason);quit(1);return
	var places := {}
	for o in day.overtakes:places[o.station] = places.get(o.station, 0) + 1
	var hours := {}
	var night := 0
	for s in day.data.services:
		var h: int = int(s.departure.get_slice(":", 0))
		hours[h] = hours.get(h, 0) + 1
		if h >= 22 or h < 5:night += 1
	var by: Dictionary = {}
	for s in day.data.services:by[s.journey.category] = by.get(s.journey.category, 0) + 1
	print("services=%d by_category=%s departures_22_to_05=%d planned_overtakes=%d locations=%d unresolved=%d dropped=%d planned_in=%.1fs" % [day.data.services.size(), by, night, day.overtakes.size(), places.size(), day.unresolved.size(), day.dropped.size(), (Time.get_ticks_msec() - began) / 1000.0])
	var line := []
	for h in 24:line.append("%02d:%d" % [h, hours.get(h, 0)])
	print("departures by hour: ", " ".join(line))
	if Gen.booker != null:
		print("running times from physics: allowance %.1f%%, %d runs worked out, %d not routed (timed as before)" % [Gen.booker.allowance * 100.0, Gen.booker.computed, Gen.booker.failed.size()])
		for f in Gen.booker.failed:print("NOT ROUTED ", f)
	for u in day.unresolved:print("UNRESOLVED ", u.train, " ", u.conflict)
	for d in day.dropped:print("DROPPED ", d)
	if new_day:
		# Services on each new line, each way (by the line's stations they call at
		# or pass), and those that reverse.
		var w2 = w
		var line_of := {}
		for st in w2.stations:line_of[st.name] = str(st.get("line", ""))
		var per := {}
		var reversing := []
		for s in day.data.services:
			var seen := {}
			for stop in s.stops:
				var l: String = line_of.get(stop.name, "")
				if l in ["palakkad", "nilambur", "guruvayur"]:seen[l] = true
				if stop.get("reverse", false):reversing.append("%s@%s" % [s.id, stop.name])
			if s.stops.any(func(x):return x.name.begins_with("Ernakulam Town")) and s.stops.any(func(x):return line_of.get(x.name, "") == "kottayam") and not s.stops.any(func(x):return x.name.begins_with("Ernakulam Junction")):seen["ernakulam chord"] = true
			for l in seen:per[l] = per.get(l, 0) + 1
		print("new lines (services calling there): ", per, " reversing calls: ", reversing.size(), " ", reversing)
	if "--log" in OS.get_cmdline_user_args():
		for l in day.log:print("LOG ", l)
	if "--refuges" in OS.get_cmdline_user_args():
		# Held calls booked on the other line's main (the refuge road), by station,
		# and those with an opposing train planned there in the stand's window.
		var by_station := {}
		var due := 0
		for s: Dictionary in day.refuges:
			var row: Array = by_station.get(s.code, [0, 0])
			row[0] += 1
			if not str(s.opposing).is_empty():row[1] += 1; due += 1
			by_station[s.code] = row
		print("refuges: stands_on_other_main=%d with_opposing_due=%d stations=%s" % [day.refuges.size(), due, by_station])
		for s: Dictionary in day.refuges:
			print("REFUGE %s %s %s %s-%s opposing=%s" % [s.train, s.code, s.road, "%02d:%02d" % [int(s.from / 3600.0) % 24, int(fposmod(s.from, 3600.0) / 60.0)], "%02d:%02d" % [int(s.to / 3600.0) % 24, int(fposmod(s.to, 3600.0) / 60.0)], s.opposing])
	for arg in OS.get_cmdline_user_args():
		# --plan=<file>: the planner's booked overtakes and resolved conflicts, for reports.
		if arg.begins_with("--dump-departures="):
			var out := {}
			for id in Gen.chosen_departures:
				var at: float = Gen.chosen_departures[id]
				out[id] = "%02d:%02d" % [int(at / 3600.0), int(fposmod(at, 3600.0) / 60.0)]
			FileAccess.open(arg.trim_prefix("--dump-departures="), FileAccess.WRITE).store_string(JSON.stringify(out, "\t", true) + "\n")
		if arg.begins_with("--plan="):FileAccess.open(arg.trim_prefix("--plan="), FileAccess.WRITE).store_string(JSON.stringify({overtakes=day.overtakes, unresolved=day.unresolved, log=day.log}, " "))
	var text := JSON.stringify(checked.data, "\t") + "\n"
	if "--check" in OS.get_cmdline_user_args():
		if JSON.parse_string(FileAccess.get_file_as_string(PATH)) != JSON.parse_string(JSON.stringify(checked.data)):
			printerr("Authored pack differs from definitions: ", PATH);quit(1);return
		print("REPRODUCED ", PATH);quit();return
	FileAccess.open(PATH, FileAccess.WRITE).store_string(text)
	print("AUTHORED ", PATH, " services=", checked.world.trains.size())
	quit()
