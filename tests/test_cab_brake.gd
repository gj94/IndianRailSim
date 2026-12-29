extends RefCounted
## The brake of a train driven by hand (game/cab_brake.gd, docs/disruptions/brakes.md):
## stopping distances on level track against stated figures, building up and coming off, what
## reads it, and that a train the computer drives, script or native, is as it always was.
const Line := preload("res://tests/cab_line.gd")
const Brake := preload("res://game/cab_brake.gd")
const Drive := preload("res://tests/journey_drive.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Kit := preload("res://game/cab_protection.gd")

## Metres to a stand from 100, 110 and 130 km/h, the handle put to full service (or the
## emergency brake) at a stroke from coast. Before, every one stopped in 453 / 549 / 767 m
## (296 / 359 / 501 m in emergency) whatever its length; a Vande Bharat in 385 / 466 / 652 m.
const FIGURES := {
	"lhb": [[563, 665, 892], [380, 449, 603]],    # 549 m, air brake
	"ddeck": [[527, 626, 847], [359, 426, 575]],  # 309 m, air brake
	"icf": [[557, 659, 885], [377, 446, 599]],    # 511 m, air brake
	"memu3": [[482, 576, 789], [318, 381, 523]],  # 178 m, electro-pneumatic
	"vb16o": [[404, 485, 669], [313, 376, 519]],
	"vb16": [[404, 485, 669], [313, 376, 519]]}   # 384 m, electric and electro-pneumatic

func _stop(choice: String, kmh: float, emergency: bool) -> Dictionary:
	var l := Line.new(choice, "strict", 9000.0)
	l.w.protection = false
	l.t.controller = 0.0
	l.step()
	l.t.speed = kmh / 3.6
	var said := Brake.stop_distance(l.t, l.t.speed, 0.0, emergency)
	if emergency: l.t.emergency = true
	else: l.t.controller = -1.0
	return {metres = l.until_stand(), said = said, hardest = l.hardest}

func test_stopping_distances_on_level_track():
	for choice in FIGURES:
		for emergency in [false, true]:
			for i in 3:
				var got := _stop(choice, [100.0, 110.0, 130.0][i], emergency)
				var figure: float = FIGURES[choice][int(emergency)][i]
				var what := "%s from %d km/h, %s" % [choice, [100, 110, 130][i], "emergency" if emergency else "service"]
				if absf(got.metres - figure) > 3.0: return "%s: %.1f m, not %d" % [what, got.metres, figure]
				# What the protection reckons with is a little long, never short.
				if got.said < got.metres or got.said > got.metres * 1.06: return "%s: reckoned %.1f m for %.1f" % [what, got.said, got.metres]
	return true

func test_a_long_train_answers_later_than_a_short_one():
	var after := {}
	for choice in ["lhb", "ddeck", "memu3", "vb16"]:
		var l := Line.new(choice, "strict", 9000.0)
		l.w.protection = false
		l.t.speed = 25.0; l.t.controller = 0.0; l.step()
		l.t.controller = -1.0; l.run(2.0)
		after[choice] = Brake.effort(l.t)
		l.run(10.0)
		if Brake.effort(l.t) < .999: return choice + " never had the full brake"
		l.t.controller = 0.0; l.run(1.0)
		if Brake.effort(l.t) < .1: return choice + " let the brake go at once"
		var kept := l.t.speed
		l.run(1.0)
		if l.t.speed > kept - .05: return choice + " did not brake while the brake came off"
		l.run(16.0)
		if Brake.effort(l.t) > 0.0: return choice + " still brakes"
	return true if after.lhb < after.ddeck and after.ddeck < after.memu3 and after.memu3 < after.vb16 and after.vb16 > .9 and after.lhb < .3 else "after two seconds: " + str(after)

func test_the_gauges_and_sounds_read_the_real_brake():
	var l := Line.new("icf", "strict", 9000.0)
	l.w.protection = false
	l.t.speed = 25.0; l.t.controller = 0.0; l.step()
	l.t.emergency = true; l.run(1.0)
	var part: float = Brake.effort(l.t)
	if part <= 0.0 or part > .6: return "one second into the emergency brake: %.2f" % part
	if preload("res://game/brake_sparks.gd").demand(l.t) != part: return "the sparks read the handle"
	if Brake.power(l.t) != 0.0 or Brake.drive(l.t) != -part: return "the motors: %s" % Brake.drive(l.t)
	# A train the computer drives answers at once, as before.
	l.t.emergency = false; l.t.automatic = true; l.t.controller = -.4
	return true if is_equal_approx(Brake.effort(l.t), .4) else "the computer's train: %.2f" % Brake.effort(l.t)

func test_the_brake_is_taken_over_as_it_stands():
	var l := Line.new("lhb", "standard", 9000.0)
	l.w.signals.sa.s = 8000.0
	l.t.speed = 25.0; l.t.automatic = true; l.w.protection = false
	l.t.controller = -.6; l.t.automatic = false; l.step()
	return true if Brake.effort(l.t) > .55 else "%.2f of .6 left" % Brake.effort(l.t)

# --- Unchanged ------------------------------------------------------------------------------------

func _day(kit: bool) -> PackedByteArray:
	var w := preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	w.dispatcher().enabled = true
	w.dispatcher().predictive.asynchronous = false
	if kit: w.cab = Kit.new()
	for i in 2400: w.step(.1)
	return var_to_bytes(Snapshot.capture(w))

func test_trains_the_computer_drives_are_unchanged():
	return true if _day(false) == _day(true) else "the railway differs with the equipment in it"

func test_the_players_train_under_the_ai_is_unchanged_native_and_script():
	var was := RailWorld.native_core
	var states := []
	for case in [[true, false], [true, true], [false, true]]:
		RailWorld.native_core = case[0]
		var d := Drive.new(3); d.recording = false; d.ai()
		if case[1]: d.w.cab = Kit.new()
		d.run(300)
		if d.t.odometer < 800.0: states.clear(); break
		states.append(var_to_bytes(Snapshot.capture(d.w)))
	RailWorld.native_core = was
	if states.is_empty(): return "it did not run"
	return true if states[0] == states[1] and states[0] == states[2] else "the AI drives it differently"

# --- Saves ---------------------------------------------------------------------------------------------

func _journey() -> Drive:
	var d := Drive.new(3)
	d.w.cab = Kit.new(); d.w.cab.level = "beginner"
	d.recording = false
	for i in 9000:
		d.step()
		if d.t.speed >= 20.0: break
	return d

func test_a_save_in_the_middle_of_a_brake_application_carries_on():
	var d := _journey()
	d.t.controller = -1.0
	for i in 30: d.w.step(.05)
	var force: float = d.t.cab.force
	if force <= .02 or force >= .9: return "not in the middle: %.2f" % force
	var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(d.w))))
	if not loaded.ok: return loaded.reason
	var w: RailWorld = loaded.world
	w.cab = Kit.new()
	if w.trains.K1.cab.force != force: return "the brake was not kept"
	for i in 200: d.w.step(.05); w.step(.05)
	return true if var_to_bytes(Snapshot.capture(d.w)) == var_to_bytes(Snapshot.capture(w)) else "they part: %.3f m/s and %.3f" % [d.t.speed, w.trains.K1.speed]

func test_a_save_from_before_loads():
	var d := _journey()
	d.t.controller = -.5; d.w.step(.05)
	var saved: Dictionary = bytes_to_var(var_to_bytes(Snapshot.capture(d.w)))
	saved.trains.filter(func(r): return r.id == "K1")[0].erase("cab")
	var loaded := Snapshot.restore(saved)
	return _half_brake(loaded.world, loaded.world.trains.K1) if loaded.ok else loaded.reason

## Taken over as the handle stands: half the service brake.
func _half_brake(w: RailWorld, t: Train):
	w.cab = Kit.new()
	var before := t.speed
	w.step(.05)
	var a := (before - t.speed) / .05
	return true if absf(a - .5 * t.service_decel) < .08 else "%.3f m/s²" % a

func test_a_damaged_brake_in_a_save_is_made_afresh():
	var l := Line.new("lhb", "strict", 9000.0)
	l.w.protection = false
	l.t.speed = 25.0; l.t.controller = -.5; l.step()
	var good: Dictionary = l.t.cab.duplicate(true)
	for bad in [{}, {force = 1.0}, good.merged({force = NAN}, true), good.merged({warn = {sid = 4}}, true), good.merged({tally = {}}, true),
			good.merged({incident = {sid = "NOWHERE"}}, true), good.merged({incident = 3}, true), good.merged({version = 9}, true)]:
		l.t.cab = bad; l.t.speed = 25.0
		var said = _half_brake(l.w, l.t)
		if said is String: return "%s: %s" % [bad, said]
	return true
