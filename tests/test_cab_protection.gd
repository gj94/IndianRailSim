extends RefCounted
## The protection of a train driven by hand (game/cab_protection.gd, docs/disruptions/brakes.md):
## the warning and its acknowledgement, a stop short of a red signal, one passed at danger, and
## that the interlocking stays safe behind and beyond it.
const Line := preload("res://tests/cab_line.gd")
const Kit := preload("res://game/cab_protection.gd")
const Brake := preload("res://game/cab_brake.gd")

func _at(l: Line, kmh: float, power: float = 0.0) -> void:
	l.t.controller = power; l.step()
	l.t.speed = kmh / 3.6

## Up to signal sa until its warning comes.
func _to_warning(l: Line) -> bool:
	for i in 6000:
		if l.t.cab.has("warn") and not l.t.cab.warn.is_empty(): return true
		l.step()
	return false

## No train is ever slowed faster than its emergency brake can.
func _magic(l: Line) -> String:
	return "" if l.hardest < l.t.emergency_decel + .08 else "stopped by magic: %.1f m/s²" % l.hardest

# --- The warning -------------------------------------------------------------------------------------

func test_a_warning_comes_and_is_acknowledged():
	for red in [true, false]:
		var l := Line.new("memu3")
		if not red: l.w.set_signal("sa", true) # yellow: sb beyond is red
		_at(l, 60.0)
		if not _to_warning(l): return "no warning"
		if l.t.cab.warn.red != red or l.t.cab.warn.sid != "sa": return "warned of " + str(l.t.cab.warn)
		if absf(l.short_of("sa") - Kit.WARN_AT) > 2.0: return "%.0f m before the signal" % l.short_of("sa")
		var shown := l.kit.display(l.w, l.t)
		if not shown.ack or not shown.title.contains("RED" if red else "YELLOW"): return str(shown)
		if not l.kit.acknowledge(l.t) or l.kit.acknowledge(l.t): return "the acknowledgement"
		l.run(6.0)
		if not l.t.cab.warn.is_empty(): return "warned twice of one signal"
		if not l.t.cab.penalty.is_empty() or l.t.cab.tally.ignored > 0: return "braked although acknowledged"
	return true

func test_a_green_signal_gives_no_warning():
	var l := Line.new("memu3")
	l.w.set_signal("sa", true); l.w.set_signal("sb", true); l.w.set_signal("sc", true)
	_at(l, 60.0, .2)
	while l.t.path[0].edge == "a": l.step()
	return true if l.t.cab.warn.is_empty() and l.t.cab.seen.is_empty() else str(l.t.cab)

func test_a_warning_ignored_brakes_the_train():
	var l := Line.new("memu3")
	l.w.set_signal("sa", true)
	_at(l, 60.0)
	_to_warning(l)
	l.run(Kit.ACK_SECONDS + 3.0)
	if l.t.cab.penalty.get("kind") != "ack" or Brake.effort(l.t) < .9: return "no brake: " + str(l.t.cab)
	if l.t.emergency: return "the emergency brake for a yellow signal"
	l.kit.acknowledge(l.t); l.run(.2)
	if not l.t.cab.penalty.is_empty(): return "the brake stays on after the acknowledgement"
	# With the handle at power it stays until the handle is brought back.
	l = Line.new("memu3"); l.w.set_signal("sa", true); _at(l, 60.0, .3)
	_to_warning(l); l.run(Kit.ACK_SECONDS + 3.0); l.kit.acknowledge(l.t); l.run(.2)
	if l.t.cab.penalty.is_empty(): return "released into power"
	l.t.controller = 0.0; l.run(.2)
	return true if l.t.cab.penalty.is_empty() else "never released"

func test_strict_gives_the_emergency_brake_for_a_warning_ignored():
	var l := Line.new("memu3", "strict")
	l.w.set_signal("sa", true)
	_at(l, 60.0)
	_to_warning(l); l.run(Kit.ACK_SECONDS + 1.0)
	if not l.t.emergency: return "no emergency brake"
	l.until_stand()
	var m := _magic(l)
	if not m.is_empty(): return m
	return true if l.w.release_emergency("T").ok else "it cannot be released"

func test_beginner_has_nothing_to_acknowledge():
	var l := Line.new("memu3", "beginner")
	l.w.set_signal("sa", true)
	_at(l, 60.0, .2)
	while l.t.path[0].edge == "a":
		l.step()
		if not l.t.cab.warn.is_empty() or not l.t.cab.penalty.is_empty(): return str(l.t.cab)
	return true

# --- Short of a red signal --------------------------------------------------------------------------------

func test_a_train_stops_short_of_a_red_signal_by_its_own_brake():
	for level in ["beginner", "standard"]:
		for choice in ["lhb", "memu3", "vb16"]:
			for power in [0.0, 1.0]: # hands off, and pressing on
				var l := Line.new(choice, level)
				_at(l, 100.0, power)
				for i in 9000:
					l.kit.acknowledge(l.t) # acknowledged at once, and nothing else done
					l.step()
					if l.t.speed <= 0.0: break
				var what := "%s, %s, power %d" % [level, choice, power]
				var gap := l.short_of("sa")
				if l.t.speed > 0.0 or gap < 1.0 or gap > 90.0: return "%s: %.1f m short" % [what, gap]
				if l.t.emergency or l.told("spad") > 0: return what + ": not by the service brake"
				var m := _magic(l)
				if not m.is_empty(): return "%s: %s" % [what, m]
				# Pressing on from there never takes it past.
				l.t.controller = 0.0; l.run(1.0)
				for i in 5:
					l.t.controller = 1.0; l.run(30.0); l.t.controller = 0.0; l.run(20.0)
				gap = l.short_of("sa")
				if gap < 0.0 or gap > 12.0 or l.told("spad") > 0: return "%s: crept to %.1f m" % [what, gap]
				# The signal clears: away.
				l.w.set_signal("sa", true)
				l.t.controller = 1.0; l.run(30.0)
				l.t.controller = 0.0; l.run(.1); l.t.controller = 1.0; l.run(60.0)
				if l.t.path[0].edge != "b" or l.told("spad") > 0: return "%s: did not go on (%.1f m)" % [what, l.short_of("sa")]
	return true

func test_a_driver_who_brakes_in_time_is_left_alone():
	var l := Line.new("lhb")
	_at(l, 100.0)
	var room := func() -> float: return l.short_of("sa") - 40.0
	for i in 9000:
		l.kit.acknowledge(l.t)
		# About .4 m/s² to a stand 40 m before the signal.
		l.t.controller = clampf(-(l.t.speed * l.t.speed / (2.0 * maxf(1.0, room.call()))) / l.t.service_decel, -1.0, 0.0) if l.t.speed * l.t.speed / .8 > room.call() else 0.0
		l.step()
		if l.t.speed <= 0.0: break
		if not l.t.cab.penalty.is_empty(): return "braked for him at %.0f m, %.0f km/h" % [l.short_of("sa"), l.t.speed * 3.6]
	return true if l.t.cab.tally.service == 0 and l.short_of("sa") > 3.0 else "%s, %.1f m" % [l.t.cab.tally, l.short_of("sa")]

# --- Past it -------------------------------------------------------------------------------------------------

## A strict train pressed past sa at danger; stood.
func _past(choice: String = "memu3", kmh: float = 50.0, loop: bool = false) -> Line:
	var l := Line.new(choice, "strict", 4000.0, loop)
	_at(l, kmh)
	for i in 9000:
		l.kit.acknowledge(l.t); l.step()
		if l.t.speed <= 0.0: break
	return l

func test_a_signal_passed_at_danger_stops_the_train_and_brings_in_control():
	for case in [["memu3", 50.0], ["lhb", 100.0], ["memu3", 110.0]]: # the last runs further than its own length
		var l := _past(case[0], case[1])
		var what := "%s at %d km/h" % case
		var over := -l.short_of("sa")
		if over < 30.0 or not l.t.emergency or l.told("spad") != 1: return "%s: %.0f m past, %s" % [what, over, l.w.events]
		if case[1] == 110.0 and over < l.t.length: return "%s: the case is not far enough: %.0f m" % [what, over]
		var m := _magic(l)
		if not m.is_empty(): return "%s: %s" % [what, m]
		var expected := Brake.stop_distance(l.t, case[1] / 3.6, 0.0, true)
		if over > expected: return "%s: ran %.0f m, the emergency brake needs %.0f" % [what, over, expected]
		l.run(2.0)
		if l.told("control") != 1: return what + ": no report to control"
		if l.w.release_emergency("T").ok or l.w.reverse_train("T").ok: return what + ": it may go before control answers"
		var from := l.w.time
		while l.t.cab.has("incident") and l.w.time < from + 2000.0: l.step()
		if l.w.time - from < Kit.CONTROL_WAIT.strict - 5.0: return "%s: only %.0f s" % [what, l.w.time - from]
		if absf(l.short_of("sa") - Kit.BACK_BEHIND) > .1 or l.t.speed > 0.0 or l.t.emergency: return "%s: stands %.1f m before the signal" % [what, l.short_of("sa")]
		if l.t.path.size() != 1 or l.w.occupancy() != {a = "T"}: return "%s: the line is not clear: %s" % [what, l.w.occupancy()]
		# The signal can be cleared for it, and it goes on as any train does.
		if not l.w.set_signal("sa", true).ok or not l.w.set_signal("sb", true).ok: return what + ": no way on"
		l.t.controller = 0.0; l.run(20.0); l.t.controller = 1.0
		for i in 9000:
			l.step()
			if l.t.path[-1].edge == "b" and l.t.path[0].edge == "b" and l.t.speed > 5.0: break
		if l.t.path[0].edge != "b" or l.told("spad") != 1: return what + ": did not go on"
		l.run(3.0)
		if not l.w.signals.sa.route.is_empty(): return "%s: its route is not released behind it: %s" % [what, l.w.signals.sa]
	return true

func test_a_signal_put_back_in_the_drivers_face():
	var l := Line.new("lhb")
	l.w.set_signal("sa", true); l.w.set_signal("sb", true); l.w.set_signal("sc", true)
	_at(l, 100.0)
	while l.short_of("sa") > 150.0: l.step()
	l.w.signals.sa.cleared = false; l.w.native_invalidate()
	l.until_stand()
	if l.told("spad") != 1 or not l.t.emergency or not l.t.cab.has("incident"): return str(l.w.events)
	var m := _magic(l)
	if not m.is_empty(): return m
	return true if -l.short_of("sa") > 100.0 else "%.0f m past" % -l.short_of("sa")

func test_a_train_ahead_is_never_run_into():
	for level in ["strict", "standard", "off"]:
		# Standing just beyond the signal, and further on.
		for tail in [30.0, 250.0]:
			var l := Line.new("lhb", level if level != "off" else "standard")
			if level == "off": l.w.protection = false
			var other := l.put("OTHER", "memu3", "b", tail + 178.0)
			other.automatic = true
			_at(l, 110.0, 1.0)
			for i in 9000:
				l.kit.acknowledge(l.t); l.step()
				if l.t.speed <= 0.0: break
			var what := "%s, %.0f m beyond" % [level, tail]
			if l.t.speed > 0.0: return what + ": never stopped"
			if l.t.path[0].edge != "a": return what + ": entered the section of the train ahead"
			if l.told("safety") > 0: return what + ": stopped by magic at the section"
			var m := _magic(l)
			if not m.is_empty(): return "%s: %s" % [what, m]
	return true

func test_a_conflicting_route_is_neither_entered_nor_disturbed():
	for level in ["strict", "off"]:
		var l := Line.new("lhb", "strict", 4000.0, true)
		if level == "off": l.w.protection = false
		# Another train has the road out of the branch, over the points at Q and on along c.
		var other := l.put("OTHER", "memu3", "e", 900.0)
		if not l.w.set_route("se", "sc").ok or not l.w.set_route("sa", "sb").ok: return "the fixture's routes"
		_at(l, 110.0, 1.0)
		for i in 12000:
			l.kit.acknowledge(l.t); l.step()
			if l.t.speed <= 0.0: break
		var what := "%s: " % level
		if l.t.speed > 0.0 or l.t.path[0].edge != "b": return what + "stands on " + str(l.t.path[0])
		if l.told("safety") > 0 or l.w.events.any(func(e): return e.text.contains("ran through")): return what + str(l.w.events)
		var m := _magic(l)
		if not m.is_empty(): return what + m
		# The other runs through on its route.
		if l.w.is_red("se"): return what + "the other train's signal was thrown back"
		other.controller = 1.0
		for i in 6000:
			l.kit.acknowledge(other); l.w.step(Line.STEP)
			if other.path[-1].edge == "c": break
		if other.path[-1].edge != "c" or other.emergency: return what + "the other train did not get through"
	return true

## Same edges, but only a route locked over them, no points against: the way beyond the signal
## is given to a train coming the other way.
func test_an_opposing_route_beyond_the_signal_is_not_entered():
	var l := Line.new("lhb", "strict")
	l.w.add_signal("sx", "c", -1)
	l.w.native_invalidate()
	var other := l.put("OTHER", "memu3", "c", 1500.0, -1)
	if not l.w.set_route("sx", "BUFFER:A").ok:
		# (up to the train's own section only)
		l.w.signals.sx.route = [{edge = "b", dir = -1, switch = "", reversed = false, seen = false}]
		l.w.signals.sx.cleared = true; l.w.signals.sx.destination = "BUFFER:P"; l.w._claims_dirty = true; l.w.native_invalidate()
	_at(l, 110.0, 1.0)
	for i in 9000:
		l.kit.acknowledge(l.t); l.step()
		if l.t.speed <= 0.0: break
	if l.t.path[0].edge != "a" or l.told("safety") > 0: return "stands on %s; %s" % [l.t.path[0], l.w.events]
	return _magic(l).is_empty() and not other.emergency

func test_the_way_back_waits_for_a_train_behind():
	var l := _past("memu3", 110.0)
	var over := -l.short_of("sa")
	if over < l.t.length: return "the case is not far enough"
	# Its old section has been given to the next train, and that one has come into it.
	var next := l.put("NEXT", "memu3", "a", 3900.0)
	l.run(Kit.CONTROL_WAIT.strict + 60.0)
	if not l.t.cab.has("incident") or l.t.path.any(func(p): return p.edge == "a"): return "went back into the other train"
	if absf(-l.short_of("sa") - over) > .1: return "it moved"
	# It is not left there for good: control lets it go forward.
	for i in 40000:
		l.step()
		if not l.t.cab.has("incident"): break
	if l.t.cab.has("incident"): return "still there after %.0f s" % l.w.time
	if not l.w.release_emergency("T").ok: return "the brake cannot be released"
	next.automatic = true
	l.t.controller = 0.0; l.run(10.0); l.t.controller = .5; l.run(20.0)
	return true if l.t.speed > 1.0 else "it does not move: " + str(l.t.cab)

func test_handed_to_the_ai_nothing_stands_for_good():
	# Stopped short by the emergency brake, and past a red signal: the AI has both on their way.
	for past in [false, true]:
		var l: Line
		if past: l = _past()
		else:
			l = Line.new("memu3", "strict"); l.w.set_signal("sa", true); _at(l, 60.0)
			_to_warning(l); l.run(Kit.ACK_SECONDS + 2.0)
		if not l.t.emergency: return "the case"
		l.t.automatic = true
		l.run(500.0)
		if l.t.emergency or l.t.cab.has("incident"): return "%s: the brake is still on" % past
		if past:
			if l.short_of("sa") < 0.0: return "it is still past the signal"
			l.w.set_signal("sa", true)
		var from := l.t.odometer
		if not past: l.w.set_signal("sb", true); l.w.set_signal("sc", true)
		l.run(60.0)
		if l.t.odometer < from + 50.0: return "%s: it stands: %s" % [past, l.t.status]
	return true

func test_a_save_with_a_report_open_carries_on():
	const Snapshot := preload("res://sim/world_snapshot.gd")
	var d := preload("res://tests/journey_drive.gd").new(3)
	d.recording = false
	d.w.cab = Kit.new(); d.w.cab.level = "strict"
	d.t.controller = -1.0; d.step()
	# Away from its first call past the starter, still at danger.
	d.w.dispatcher().enabled = false
	var passed := false
	for i in 6000:
		d.w.cab.acknowledge(d.t); d.t.controller = 1.0 if not d.t.emergency else -1.0
		d.w.step(.05)
		if d.t.cab.has("incident"): passed = true
		if passed and d.t.speed <= 0.0: break
	if not passed: return "never got past: %s, %s" % [d.t.status, d.w.events]
	d.t.cab.incident.wait = 30.0
	var worlds := [d.w]
	var at := 0
	for seconds in [10, 35]: # waiting for control, and going back
		while at < seconds * 20:
			at += 1
			for w in worlds: w.step(.05)
		if d.t.cab.incident.stage != ("waiting" if seconds == 10 else "back"): return "after %d s: %s" % [seconds, d.t.cab.incident.stage]
		var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(worlds[-1]))))
		if not loaded.ok: return loaded.reason
		worlds = [d.w, loaded.world]; worlds[1].cab = Kit.new(); worlds[1].cab.level = "strict"
	for i in 1200: d.w.step(.05); worlds[1].step(.05)
	if d.t.cab.has("incident"): return "the report never ended"
	return true if var_to_bytes(Snapshot.capture(d.w)) == var_to_bytes(Snapshot.capture(worlds[1])) else "they part"

func test_the_setting_is_kept():
	var path := "user://cab-test.cfg"
	var kit := Kit.new(); kit.save_level("strict", path)
	var again := Kit.new(); again.load_level(path)
	if again.level != "strict" or again.next_level() != "beginner": return again.level
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	again.load_level(path)
	return true if again.level == Kit.DEFAULT else again.level
