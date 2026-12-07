extends SceneTree
## A light trial of the day at Kayamkulam (docs/kayamkulam-junction.md): only the
## services of the pack that call there inside a window, run under the predictive
## dispatcher as the day tool runs them (2 s steps, every train automatic), from
## the first of them leaving its origin to the end of the window. Prints, for each
## call at Kayamkulam, the road booked and the road used, how late it came and
## went; stands of five minutes or more outside a booked call; events; and what
## became of the rakes that end or begin there. Not a day: the other trains of
## the line are absent.
##   <godot> --headless --path . --script res://tools/trial_kayamkulam_hour.gd [-- --from=07:00 --to=09:00 --pack=res://art/timetables/kerala-round-the-clock.json]
## Without --from/--to: the busiest two hours by booked calls.
const Pack := preload("res://sim/service_pack.gd")
const Clock := preload("res://sim/world_clock.gd")
func _initialize() -> void:call_deferred("run")

func option(name: String, fallback: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="):return arg.trim_prefix("--" + name + "=")
	return fallback

func run() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(option("pack", "res://art/timetables/kerala-round-the-clock.json")))
	var calls := []
	for s: Dictionary in data.services:
		for stop: Dictionary in s.stops:
			if str(stop.block).begins_with("KYJ_P"):calls.append([Clock.parse_time(s.departure) + float(stop.minutes_from_origin) * 60.0, s.id])
	var by_hour := {}
	for c in calls:by_hour[int(c[0] / 3600.0) % 24] = by_hour.get(int(c[0] / 3600.0) % 24, 0) + 1
	print("calls at Kayamkulam by hour: ", " ".join(range(24).map(func(h):return "%02d:%d" % [h, by_hour.get(h, 0)])))
	var from := Clock.parse_time(option("from", "")); var to := Clock.parse_time(option("to", ""))
	if from < 0 or to < 0:
		var best := 0
		for h in 23:
			if by_hour.get(h, 0) + by_hour.get(h + 1, 0) > by_hour.get(best, 0) + by_hour.get(best + 1, 0):best = h
		from = best * 3600.0; to = (best + 2) * 3600.0
	var chosen := {}
	for c in calls:
		if c[0] >= from and c[0] < to:chosen[c[1]] = true
	var services: Array = data.services.filter(func(s):return chosen.has(s.id))
	var first := INF
	for s: Dictionary in services:first = minf(first, Clock.parse_time(s.departure))
	var trial := data.duplicate(false)
	trial.services = services
	trial.world_start = "%02d:%02d" % [int(maxf(0.0, first - 600.0) / 3600.0), int(fmod(maxf(0.0, first - 600.0), 3600.0) / 60.0)]
	var built: Dictionary = Pack.build(trial)
	if not built.ok:
		printerr(built.reason); quit(1); return
	var w: RailWorld = built.world
	w.dispatcher().predictive.configure(true, false)
	w.dispatcher().predictive.offline_workers = 4
	w.dispatcher().enabled = true
	for t: Train in w.trains.values():t.automatic = true
	w.dispatcher().manual_service = ""
	print("TRIAL %d services calling at Kayamkulam %s-%s, from %s, native=%s" % [services.size(), Clock.format_time(from), Clock.format_time(to), trial.world_start, RailWorld.native_core])
	var began := Time.get_ticks_msec()
	var waits := {}; var longest := {}; var where := {}; var used := {}; var over := {}; var last_edge := {}
	while w.clock_seconds() < to + 1800.0 and w.events.is_empty():
		w.step(2.0)
		for t: Train in w.active_trains():
			var head: String = t.path[0].edge
			if head.begins_with("KYJ_P") and t.speed < .1 and t.timetable != null and t.timetable.at_stop:used[t.id] = head
			if head != last_edge.get(t.id, "") and head.begins_with("KYJ_XOVER"):over[head] = over.get(head, 0) + 1
			last_edge[t.id] = head
			var waiting: bool = not t.service_complete and t.speed < .1 and t.timetable != null and (not t.timetable.at_stop or w.clock_seconds() > t.timetable.release_time() + 2)
			waits[t.id] = float(waits.get(t.id, 0.0)) + 2.0 if waiting else 0.0
			if waits[t.id] > float(longest.get(t.id, 0.0)):
				longest[t.id] = waits[t.id]; where[t.id] = head
	print("ended %s, events=%d, wall %.0f s" % [w.clock_text(), w.events.size(), (Time.get_ticks_msec() - began) * .001])
	for e in w.events:print("  EVENT %s %s %s" % [e.kind, e.train, e.text])
	var moved := 0; var late := 0.0; var worst := ""; var called := 0
	for s: Dictionary in services:
		var t: Train = w.trains[s.id]
		var tt = t.completed_timetable if t.completed_timetable != null else t.timetable
		for i in tt.stops.size():
			var block: String = str(tt.stops[i].block)
			if not str(s.stops[mini(i, s.stops.size() - 1)].block).begins_with("KYJ_P") and not block.begins_with("KYJ_P"):continue
			var booked: String = str(s.stops[i].block)
			var arrived: float = tt.actual_arrivals[i]; var departed: float = tt.actual_departures[i]
			var plan_a: float = tt.planned_arrival(i); var plan_d: float = tt.planned_departure(i)
			var road: String = used.get(s.id, block)
			if arrived < 0 and departed < 0:
				print("  %s %-10s booked %s: not there by the end" % [s.id, s.stock, booked]); continue
			called += 1
			if road != booked:moved += 1
			var lateness: float = (departed - plan_d) if departed >= 0 else (arrived - plan_a)
			if lateness > late:late = lateness; worst = s.id
			print("  %s %-6s dir %2d booked %s used %s  arrived %s (%+.1f min)  left %s (%+.1f min)" % [s.id, s.stock, int(s.stops[i].direction), booked, road,
				Clock.format_time(arrived) if arrived >= 0 else "-", (arrived - plan_a) / 60.0 if arrived >= 0 else 0.0, Clock.format_time(departed) if departed >= 0 else "-", (departed - plan_d) / 60.0 if departed >= 0 else 0.0])
	print("calls made %d, on another road than booked %d, latest %.1f min (%s)" % [called, moved, late / 60.0, worst])
	print("crossovers used: ", over)
	var rows := []
	for id in longest:
		if longest[id] >= 300.0:rows.append([longest[id], id])
	rows.sort_custom(func(a, b):return a[0] > b[0])
	for row in rows:print("  WAIT %s %.1f min at %s" % [row[1], row[0] / 60.0, where[row[1]]])
	if rows.is_empty():print("  no stand of five minutes or more outside a booked call")
	for s: Dictionary in services:
		var t: Train = w.trains[s.id]
		if str(s.stops[-1].block).begins_with("KYJ_P") or str(s.stops[0].block).begins_with("KYJ_P"):
			print("  %s %s at Kayamkulam: lifecycle %s, complete %s, now on %s" % [s.id, "ends" if str(s.stops[-1].block).begins_with("KYJ_P") else "begins", t.lifecycle, t.service_complete, t.path[0].edge if not t.path.is_empty() else "-"])
	quit(0)
