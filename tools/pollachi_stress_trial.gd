extends SceneTree
## A stress trial of line B (docs/extension-plan.md 9l): about two hours of made-up traffic on
## the single line Palakkad Jn - Pollachi - Palani - Dindigul with line A on (the ring closes at
## Dindigul): through trains Palakkad Jn - Dindigul - Madurai, Podanur - Pollachi - Dindigul,
## Shoranur-side trains reversing at Palakkad Jn, stopping trains and a Vande Bharat each way,
## crossing at the loops. Services are written here (not the operating day; nothing sealed) and
## placed by the trial machinery (sim/trial_services.gd). Reports every train's waits, where it
## stood, the overtakes, the waits at each crossing station, and how long the 22 km Oddanchatram -
## Akkaraipatti section (the longest without a loop) kept trains waiting at its ends.
##   TRAIN_GAME_NATIVE_CORE=1 godot --headless --path . --script res://tools/pollachi_stress_trial.gd [-- --hours=8 --without-a]
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Trial := preload("res://sim/trial_services.gd")
const Workings := preload("res://sim/depot_workings.gd")

func _line(w: RailWorld, id: String) -> Array:
	for l in w.scenery.lines:
		if str(l.id) == id: return l.codes
	return []

func _init() -> void:
	var hours := 8.0
	var with_a := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hours="): hours = float(a.split("=")[1])
		if a == "--without-a": with_a = false
	Kerala.todays_railway(false)
	Kerala.pollachi_line = true
	Kerala.dindigul_line = with_a
	var w := Kerala.build(true)
	var b := _line(w, "pollachi")
	var down_stop := b.slice(b.find("POY"), b.size()).map(func(c): return [c, 1])
	var up_stop := b.slice(0, b.find("PLNI") + 1).map(func(c): return [c, -1]); up_stop.reverse()
	var end_d: Array = [["DG", -1], ["MDU", -1]] if with_a else [["API", 1]]
	var start_u: Array = [["MDU", 1], ["DG", 1], ["PLNI", -1]] if with_a else [["API", -1], ["PLNI", -1]]
	var plan := [
		["S01 express Coimbatore side-Palakkad Jn-Dindigul-Madurai", "lhb", "05:00", [["KJKD", -1], ["PGT", -1, "", [4]], ["POY", 1], ["UDT", 1], ["PLNI", 1]] + end_d],
		["S02 express Shoranur side, reversing at Palakkad Jn", "lhb", "05:30", [["PLL", 1], ["PGT", 1, "R", [4]], ["POY", 1], ["PLNI", 1]] + end_d.slice(0, 1)],
		["S03 express Podanur-Pollachi-Dindigul", "lhb", "05:15", [["PTJ", -1, "", [4]], ["CNV", -1], ["POY", 1], ["UDT", 1], ["PLNI", 1], ["ODC", 1]] + end_d.slice(0, 1)],
		["S04 Vande Bharat Palakkad Jn-Madurai", "vb16", "06:00", [["PGT", -1, "", [4]], ["POY", 1], ["PLNI", 1]] + end_d],
		["S05 stopping Pollachi-Dindigul", "memu3", "05:05", down_stop + ([["DG", -1]] if with_a else [])],
		["S06 express Madurai-Dindigul-Palakkad Jn-Coimbatore side", "lhb", "05:05", start_u + [["POY", -1], ["PGT", 1, "", [4]], ["KJKD", 1]]],
		["S07 express Dindigul-Pollachi-Podanur", "lhb", "05:20", start_u.slice(start_u.size() - 2, start_u.size()) + [["POY", -1], ["CNV", 1], ["PTJ", 1, "", [4]]]],
		["S08 stopping Palani-Palakkad Jn", "memu3", "05:10", up_stop + [["PGT", 1, "", [4]]]],
		["S09 Vande Bharat Madurai-Palakkad Jn", "vb16", "06:20", start_u + [["POY", -1], ["PGT", 1, "", [4]]]],
		["S10 express Dindigul-Palakkad Jn, reversing for Shoranur", "lhb", "06:10", start_u.slice(start_u.size() - 2, start_u.size()) + [["POY", -1], ["PGT", 1, "R", [4]], ["PLL", -1]]]]
	var ids := {}
	for p in plan:
		var id: String = str(p[0]).split(" ")[0]
		var t = Trial.service(w, id, p[1], p[3], p[2], 75.0 if str(p[1]) != "memu3" else 50.0, true)
		if t == null:
			print("NO SERVICE ", p[0], " ", p[3]); quit(1); return
		ids[id] = p
	var r := _run(w, hours * 3600.0, 0.5)
	_report(w, r, ids)
	# Waits at each station (outside booked dwells), and the 22 km section.
	var by_station := {}
	for s in r.stands: by_station[s[2]] = by_station.get(s[2], 0.0) + float(s[1])
	print("WAITS BY PLACE ", by_station)
	quit()

func _run(w: RailWorld, seconds: float, dt: float) -> Dictionary:
	w.dispatcher().enabled = true
	var elapsed := 0.0
	var waits := {}      # train -> current wait (s)
	var total := {}      # train -> total waiting (s)
	var stands := []     # [train, seconds, where, clock] for each wait over a minute
	var calls := {}      # train -> [[station code, clock s entering its roads]]
	var last_move := 0.0
	var standoff := {}
	var started := Time.get_ticks_msec()
	while elapsed < seconds:
		w.step(dt)
		elapsed += dt
		var all_done := true
		var moved := false
		for t: Train in w.trains.values():
			if not Workings.finished(w, t): all_done = false
			if t.lifecycle != "active": continue
			var head: String = t.path[0].edge
			var st: Dictionary = Frames.platform_station(w, head)
			if not st.is_empty():
				var seq: Array = calls.get(t.id, [])
				if seq.is_empty() or seq[-1][0] != st.code: seq.append([st.code, w.clock_seconds()])
				calls[t.id] = seq
			var standing: bool = t.speed < .05 and not (t.timetable != null and t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time()) and not Workings.finished(w, t)
			if t.speed >= .05: moved = true
			if standing:
				waits[t.id] = waits.get(t.id, 0.0) + dt
				# A wait reaching ten minutes: where every other train is, to see what holds it.
				if waits[t.id] >= 600.0 and waits[t.id] < 600.0 + dt:
					print("HELD %s at %s %s; others: %s" % [t.id, head, w.clock_text(), ", ".join(w.trains.values().filter(func(o): return o != t and o.lifecycle == "active").map(func(o): return "%s %s %.0f km/h%s" % [o.id, o.path[0].edge, o.speed * 3.6, " (done)" if o.service_complete else ""]))])
				total[t.id] = total.get(t.id, 0.0) + dt
			else:
				if waits.get(t.id, 0.0) >= 60.0: stands.append([t.id, waits[t.id], str(st.get("code", head)), w.clock_text()])
				waits[t.id] = 0.0
		if moved: last_move = elapsed
		elif not all_done and elapsed - last_move > 1800.0 and standoff.is_empty():
			standoff = {clock = w.clock_text(), trains = w.trains.values().filter(func(t): return not Workings.finished(w, t)).map(func(t): return "%s on %s" % [t.id, t.path[0].edge if t.lifecycle == "active" else t.lifecycle])}
			break
		if all_done: break
	for id in waits:
		if waits[id] >= 60.0: stands.append([id, waits[id], "(still standing)", w.clock_text()])
	return {total = total, stands = stands, calls = calls, standoff = standoff, clock = w.clock_text(), events = w.events.map(func(e): return "%s %s %s" % [e.kind, e.train, e.text]),
		finished = w.trains.values().filter(func(t): return t.service_complete).map(func(t): return t.id), trains = w.trains.size(), wall = (Time.get_ticks_msec() - started) / 1000.0}

func _report(w: RailWorld, r: Dictionary, ids: Dictionary) -> void:
	print("STRESS clock %s, %d of %d finished, %.0f s of CPU" % [r.clock, r.finished.size(), r.trains, r.wall])
	print("EVENTS %d %s" % [r.events.size(), r.events.slice(0, 6)])
	print("STANDOFF ", r.standoff if not r.standoff.is_empty() else "none")
	var keys := ids.keys(); keys.sort()
	for id in keys:
		var seq: Array = r.calls.get(id, [])
		print("TRAIN %-4s %-40s waits %5.1f min  %s  path %s" % [id, ids[id][0], r.total.get(id, 0.0) / 60.0, "finished" if id in r.finished else "NOT FINISHED",
			" ".join(seq.map(func(c): return "%s@%s" % [c[0], _hhmm(c[1])]))])
	r.stands.sort_custom(func(a, b): return a[1] > b[1])
	for s in r.stands: print("WAIT %-4s %5.1f min at %s until %s" % [s[0], s[1] / 60.0, s[2], s[3]])
	# Overtakes: two trains with the same two calls in a row, in the other order at the second.
	var names: Array = r.calls.keys()
	for i in names.size():
		for j in names.size():
			if i == j: continue
			var a: Array = r.calls[names[i]]; var b: Array = r.calls[names[j]]
			var at_b := {}
			for c in b: at_b[c[0]] = c[1]
			for k in range(a.size() - 1):
				var x: String = a[k][0]; var y: String = a[k + 1][0]
				if not (at_b.has(x) and at_b.has(y)): continue
				# same sense: both reach x before y
				if at_b[x] > at_b[y]: continue
				if a[k][1] < at_b[x] and a[k + 1][1] > at_b[y]:
					print("OVERTAKE %s passed %s between %s and %s (%s, %s)" % [names[j], names[i], x, y, _hhmm(at_b[x]), _hhmm(at_b[y])])

func _hhmm(s: float) -> String:
	var m := int(s / 60.0)
	return "%02d:%02d" % [(m / 60) % 24, m % 60]
