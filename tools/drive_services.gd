extends SceneTree
## Drives services of a day by hand, one at a time and alone on the railway, as a player would who
## keeps to the rules, and reports what goes wrong on the way: signals, speed, the cab's protection,
## stopping short or past the mark, doors that do not open, a line-ahead card that does not know the
## next stop, a walker with nowhere to stand, reversals, saves. For a line nobody has driven yet.
##   TRAIN_GAME_NATIVE_CORE=1 <godot> --headless --path . --script res://tools/drive_services.gd -- \
##       --pack=res://art/timetables/kerala-round-the-clock.json --services=L253,L254 [--level=standard] [--save-every=900] [--ai-first=2] [--dt=.1]
## The AI drives to call number --ai-first and a moment beyond; there the player takes over, running.
## With --depot the player has the train from its depot road, behind the red signal, and brings it in.
## --stop-after=3 ends each drive at that call. Every --save-every railway seconds the railway is saved, loaded, and the drive goes on in the loaded one.
const Pack := preload("res://sim/service_pack.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Pax := preload("res://sim/passenger_service.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Protection := preload("res://game/cab_protection.gd")
const LineAhead := preload("res://game/line_ahead.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Board := preload("res://game/station_board.gd")
const Hand := preload("res://tests/journey_drive.gd").Hand
const Reversal := preload("res://sim/reversal.gd")

var options := {pack = "res://art/timetables/kerala-round-the-clock.json", services = "", level = "standard", dt = ".1"}
var save_every := 900.0
var ai_first := 2
var faults := 0
var _said := {}
var _id := ""

func _initialize() -> void: call_deferred("run")

func fault(kind: String, text: String) -> void:
	var key := kind + text
	if _said.has(key): return
	_said[key] = true; faults += 1
	print("FAULT %s %s: %s" % [_id, kind, text])

func run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--save-every="): save_every = float(a.get_slice("=", 1))
		elif a.begins_with("--ai-first="): ai_first = int(a.get_slice("=", 1))
		elif a.begins_with("--") and "=" in a: options[a.substr(2, a.find("=") - 2)] = a.get_slice("=", 1)
	Kerala.todays_railway(false)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(options.pack))
	for id: String in str(options.services).split(",", false):
		var found: Array = pack.services.filter(func(s): return s.id == id)
		if found.is_empty(): print("NO SERVICE ", id); faults += 1; continue
		drive(pack, found[0])
	print("DRIVEN, %d faults" % faults)
	quit(0 if faults == 0 else 1)

func drive(pack: Dictionary, definition: Dictionary) -> void:
	_id = definition.id; _said = {}
	var one := pack.duplicate(false)
	one.services = [definition.duplicate(true)]
	var minutes := float(str(definition.departure).get_slice(":", 0)) * 60.0 + float(str(definition.departure).get_slice(":", 1))
	var early := fposmod(minutes - 5.0, 1440.0)
	one.day = 1; one.services[0].day = 1 if minutes >= 5.0 else 2
	one.world_start = "%02d:%02d" % [int(early / 60.0), int(early) % 60]
	var built := Pack.build(one)
	if not built.ok: fault("pack", built.reason); return
	var w: RailWorld = built.world
	var t: Train = w.trains[_id]
	w.dispatcher().enabled = true
	var cab := Protection.new(); cab.level = options.level
	w.cab = cab
	var line := LineAhead.new()
	var hand: Hand = null
	var dt := float(options.dt)
	var calls: int = t.timetable.stops.size()
	var names: Array = t.timetable.stops.map(func(s): return str(s.name))
	var limit: float = w.clock_seconds() + t.timetable.planned_arrival(calls - 1) - w.clock_start + 7200.0
	var saved_at := w.time; var checked_at := -10.0; var last_event := -1
	var served := {}; var worst := 0.0; var top := 0.0; var stood := 0.0; var stood_where := ""; var longest := 0.0; var longest_at := ""
	var line_empty := 0; var line_seen := 0; var reversals := 0; var saves := 0; var wall := Time.get_ticks_msec(); var taken := ""
	var call_was := 0; var since := 0.0
	while w.clock_seconds() < limit:
		var tt = t.timetable
		if t.service_complete or tt == null or (options.has("stop-after") and tt.index >= int(options["stop-after"])): break
		if hand == null and (preload("res://game/depot_start.gd").on_depot_road(w, t) if "--depot" in OS.get_cmdline_user_args() else tt.index > ai_first or (tt.index == ai_first and not tt.at_stop and t.speed > 12.0)):
			t.automatic = false; w.dispatcher().manual_service = _id; w.door_control_train = _id
			hand = Hand.new(w, t); taken = "%s at %.0f km/h" % [t.path[0].edge, t.speed * 3.6]
		if hand != null:
			if tt.at_stop and served.get(tt.index, -1) < 0 and not tt.stops[tt.index].has("boundary"): _doors(w, t, served)
			if Reversal.pending(tt) and t.speed <= .01 and served.get(tt.index, 0) == 1:
				var before := int(t.path[0].dir)
				var r := w.reverse_train(_id)
				if int(t.path[0].dir) == before: fault("reversal", "ends not changed at %s (%s)" % [tt.stops[tt.index].name, r.reason])
				else: reversals += 1
			# Looking for the way ahead is dear: at speed the hand moves the handle less often.
			since += dt
			if t.speed < 12.0 or tt.at_stop or since >= .75:
				# (Its own rest between two looks would move the handle at half the rate a hand has.)
				hand._hold = 0.0
				hand.drive(since); since = 0.0
		w.step(dt)
		for e: Dictionary in w.events:
			if int(e.seq) <= last_event: continue
			last_event = int(e.seq)
			if e.kind in ["info", "arrival", "departure"]: continue
			fault("event", "%s %s at %s" % [e.kind, e.text, t.path[0].edge if not t.path.is_empty() else "-"])
		if tt.index != call_was:
			call_was = tt.index
			print("  %s %s leaves for call %d %s, %.0f s of this PC" % [w.clock_text() if w.has_method("clock_text") else "%.0f" % w.clock_seconds(), _id, tt.index, names[mini(tt.index, calls - 1)], (Time.get_ticks_msec() - wall) / 1000.0])
		if t.path.is_empty(): continue
		var allowed: float = w.speed_limit_for(t)
		top = maxf(top, t.speed)
		if t.speed > allowed + 1.0: fault("speed", "%s: %.0f km/h where %.0f is allowed" % [t.path[0].edge, t.speed * 3.6, allowed * 3.6])
		if not tt.at_stop and t.speed < .1 and t.lifecycle == "active":
			stood += dt; stood_where = "%s, before %s: %s" % [t.path[0].edge, w.next_signal(t).get("id", "-"), str(w.dispatcher().states.get(_id, {}).get("reason", t.status)).substr(0, 90)]
			if stood > longest: longest = stood; longest_at = stood_where
		else: stood = 0.0
		if t.cab.get("tripped", false): fault("cab", "the protection stopped the train at %s" % t.path[0].edge)
		if w.time - checked_at >= 12.0 and t.lifecycle == "active" and not t.service_complete and t.timetable != null:
			checked_at = w.time; line_seen += 1
			line._walked = {}
			var card := line.ahead(w, t)
			var target: int = t.timetable.index + (1 if t.timetable.at_stop else 0)
			if target < calls and not t.timetable.stops[target].has("boundary") and not Reversal.pending(t.timetable):
				var stops_ahead: Array = card.rows.filter(func(r): return r.stop)
				if stops_ahead.is_empty(): line_empty += 1; fault("line ahead", "no next stop shown at %s for %s" % [t.path[0].edge, names[target]])
				elif not str(stops_ahead[0].code) == str(t.timetable.stops[target].block).get_slice("_P", 0): fault("line ahead", "%s shown, the next stop is %s" % [stops_ahead[0].name, names[target]])
				elif stops_ahead[0].road == 0 or not stops_ahead[0].face: fault("line ahead", "%s: no platform number or face (%s)" % [stops_ahead[0].name, stops_ahead[0]])
		if w.time - saved_at >= save_every:
			saved_at = w.time; saves += 1
			var bytes := var_to_bytes(Snapshot.capture(w, {player = _id}))
			var loaded := Snapshot.restore(bytes_to_var(bytes))
			if not loaded.ok: fault("save", loaded.reason); continue
			var other: RailWorld = loaded.world
			if var_to_bytes(Snapshot.capture(other, {player = _id})) != bytes: fault("save", "not the same railway after loading at %s" % t.path[0].edge)
			w = other; t = w.trains[_id]; w.cab = cab; w.dispatcher().manual_service = _id if hand != null else ""
			w.door_control_train = _id if hand != null else ""
			if hand != null: hand.w = w; hand.t = t
	var done = t.completed_timetable if t.completed_timetable != null else t.timetable
	if not t.service_complete and not options.has("stop-after"): fault("unfinished", "at %s, call %d of %d (%s); %s" % [t.path[0].edge if not t.path.is_empty() else "-", done.index, calls, names[mini(done.index, calls - 1)], stood_where])
	else:
		for i in calls:
			worst = maxf(worst, done.actual_arrivals[i] - done.planned_arrival(i)) if done.actual_arrivals.size() > i else worst
	print("DROVE %s %s (%s %s): %d calls, %d served by hand, top %.0f km/h, latest %.1f min, %d reversals, %d saves, taken over at %s, longest stand %.0f s %s; line card %d looks; %.0f s of this PC" % [_id, definition.name, definition.stock, definition.get("rake", ""),
		calls, served.values().count(1), top * 3.6, worst / 60.0, reversals, saves, taken, longest, longest_at if longest > 60.0 else "", line_seen, (Time.get_ticks_msec() - wall) / 1000.0])

## The player at a call: the train where its mark is, doors open, the exchange, doors shut, and
## somebody who gets out has a platform under their feet.
func _doors(w: RailWorld, t: Train, served: Dictionary) -> void:
	var tt = t.timetable
	var stop: Dictionary = tt.stops[tt.index]
	var state := Pax.door_state(w, t)
	if served.get(tt.index, 0) == 0 and not served.has(tt.index):
		var off: float = absf(t.head_s - float(stop.s))
		if off > 6.0: fault("mark", "stands %.1f m from the mark at %s" % [off, stop.block])
		var opened := Pax.open_doors(w, t)
		if not opened.ok:
			if opened.reason in ["Stop the train first", "No passenger working"]: return
			if not str(opened.reason).begins_with("The doors are open"): fault("doors", "%s: %s" % [stop.block, opened.reason])
			served[tt.index] = 1 if opened.reason == "Empty stock: no passengers" else -2
			return
		served[tt.index] = -1
		var side: int = int(t.passengers.side)
		var station := preload("res://sim/priority_dispatch.gd").station(w, stop.block)
		var detail: Dictionary = station.platform_details[stop.block]
		if side == 0 or side != int(detail.platform_side): fault("doors", "%s: doors on side %d, platform on %s" % [stop.block, side, detail.platform_side])
		var nav := Nav.new(w, stop.block, side)
		if nav.edge.is_empty(): fault("walk", "%s: no platform to step onto" % stop.block)
		else:
			# At each coach's place the first step out of a door.
			var bad := 0; var tried := 0
			for k in range(10, int(t.length), 12):
				var s: float = t.head_s - int(stop.direction) * k
				tried += 1
				if s < nav.start or s > nav.end: bad += 1
				elif not [.35, .5, .7, .9].any(func(x): return nav.allowed(Vector2(s, 2.02 + x))): bad += 1
			if bad > tried / 6: fault("walk", "%s: no room to step out at %d of %d places along the train (platform %.1f m wide)" % [stop.block, bad, tried, nav.width])
		if Board.platform_number(station, stop.block) <= 0: fault("number", "%s has no platform number" % stop.block)
		return
	if served.get(tt.index) == -1:
		state = Pax.door_state(w, t)
		if state.get("served", false) and t.passengers.elapsed >= float(t.passengers.get("natural", 0.0)) or w.clock_seconds() > tt.release_time() - 8.0 and state.get("served", false):
			var shut := Pax.close_doors(w, t)
			if not shut.ok: fault("doors", "%s: will not close: %s" % [stop.block, shut.reason])
			served[tt.index] = 1
