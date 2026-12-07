extends RefCounted
## Brake sparks and pantograph arcs (docs/night-effects.md, overnight pass 7 December 2026):
## which stock sparks, how hard, which way the sparks fly, where pantographs arc, the
## setting, and that nothing the simulation owns is touched.
const Sparks := preload("res://game/brake_sparks.gd")
const Arcs := preload("res://game/pantograph_arcs.gd")
const Effects := preload("res://game/train_effects.gd")
const View := preload("res://game/ported_train_view.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Options := preload("res://game/graphics_options.gd")

func test_only_tread_braked_stock_sparks():
	for model in ["icf_sl", "icf_gs", "icf_2a", "icf_1a", "ir_wap4", "ir_wdm3a", "ir_wdm3d", "ir_wdp4", "ir_wdp4d"]:
		if not Sparks.tread_braked(model): return "%s has cast-iron tread brakes but would not spark" % model
	# Disc brakes (LHB and its kin, Amrit Bharat, units) and the regenerative three-phase locomotives.
	for model in ["lhb_sl", "lhb_3a", "ir_tejas_cc", "ir_humsafar_3a", "ir_garibrath_3a", "ir_antyodaya_gs", "ir_ddeck", "ir_eog", "ir_pantry",
			"ir_vistadome", "ab2_sl", "ab2_gs", "ab2_wap5", "vb_dtc", "vb_mc", "vb_tc_cc", "ir_memu_dmc", "ir_emu_dmc", "ir_demu_dpc", "wap7", "ir_wap5", "wag9", "wag12b_a"]:
		if Sparks.tread_braked(model): return "%s would spark (it has no cast-iron tread brakes)" % model
	return true

func test_sparks_follow_the_brake_handle_and_the_speed():
	var stop := Sparks.intensity(.45, 60.0 / 3.6)   # the AI's ordinary station stop
	var hard := Sparks.intensity(.7, 60.0 / 3.6)
	var emergency := Sparks.intensity(1.0, 80.0 / 3.6)
	var slower := Sparks.intensity(.7, 30.0 / 3.6)
	var ok := Sparks.intensity(0.0, 25.0) == 0.0 and Sparks.intensity(1.0, 0.0) == 0.0 and Sparks.intensity(.15, 25.0) == 0.0
	ok = ok and stop > .3 and stop < .6 and hard > stop and emergency == 1.0
	# At a walking pace they are gone; at 15 km/h they thin out.
	ok = ok and Sparks.intensity(1.0, .9) == 0.0 and Sparks.intensity(1.0, 15.0 / 3.6) < 1.0 and slower < hard and slower > hard * .5
	var t := Train.new("T", 100.0)
	t.controller = -.45
	ok = ok and is_equal_approx(Sparks.demand(t), .45)
	t.emergency = true
	ok = ok and Sparks.demand(t) == 1.0
	t.emergency = false; t.controller = .8
	ok = ok and Sparks.demand(t) == 0.0
	return ok if ok else "stop %.2f hard %.2f emergency %.2f" % [stop, hard, emergency]

func test_sparks_stream_back_and_down_from_the_wheel():
	# A train running at 60 km/h along +x: in the train's own frame (what you see leaning out)
	# the sparks leave the block and fall behind the wheel, down onto the rail, within a
	# few tenths of a second; and they never go below the rail head they land on.
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var speed := 60.0 / 3.6
	var travel := Vector3(1, 0, 0)
	var behind := 0
	var count := 200
	for i in count:
		var ahead := i % 5 < 3
		var mean := Sparks.launch(travel, Vector3.UP, Vector3(0, 0, 1), speed, ahead)
		var v := Sparks.spark_velocity(mean, speed * .25, Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)))
		var tau := .09 * rng.randf_range(.55, 1.5)
		var p0 := Vector3(0, .5, 0)
		var at := Sparks.flight(p0, v, tau, 1.0, .5, .25)
		var wheel := travel * speed * .25
		if at.x < wheel.x - 1.0: behind += 1
		if at.y < -.0001: return "A spark went below the rail head: %s" % at
		if at.y > 2.5: return "A spark rose %.1f m" % at.y
	return true if behind > count * .9 else "Only %d of %d sparks fell behind the wheel" % [behind, count]

## A straight double line with a facing crossover: one switch at x = 1000 m on the up line.
func _world() -> RailWorld:
	var w := RailWorld.new()
	var g := w.graph
	g.add_node("a", Vector3(0, 0, 0)); g.add_node("sw", Vector3(1000, 0, 0)); g.add_node("b", Vector3(3000, 0, 0))
	g.add_node("c", Vector3(1060, 0, 4.5)); g.add_node("d", Vector3(3000, 0, 4.5)); g.add_node("e", Vector3(0, 0, 4.5))
	g.add_edge("up1", "a", "sw"); g.add_edge("up2", "sw", "b"); g.add_edge("x", "sw", "c")
	g.add_edge("dn1", "e", "c"); g.add_edge("dn2", "c", "d")
	g.add_switch("sw", "up1", "up2", "x")
	w.trains.clear()
	return w

func _indexed(w: RailWorld) -> Arcs:
	var arcs := Arcs.new()
	Engine.get_main_loop().root.add_child(arcs)
	arcs.index_spots(w.graph, null)
	while not arcs.spots_ready:
		OS.delay_msec(2)
		arcs.poll_index()
	return arcs

func test_pantographs_arc_where_the_wires_meet_over_points():
	var w := _world()
	var arcs := _indexed(w)
	var ok := ""
	if arcs.spot_count[0] != 1: ok = "Found %d points (one switch)" % arcs.spot_count[0]
	# Over the switch on its own road: passed once in steps of 0.4 m (a frame at 86 km/h).
	var passes := 0
	var x := 990.0
	while x < 1010.0:
		if arcs.passed(Vector3(x, 6.1, 0), Vector3(x + .4, 6.1, 0)) == Arcs.POINTS: passes += 1
		x += .4
	if ok.is_empty() and passes != 1: ok = "Passed the switch %d times" % passes
	# The other line 4.5 m away never meets that wire.
	if ok.is_empty() and arcs.passed(Vector3(995, 6.1, 4.5), Vector3(1005, 6.1, 4.5)) >= 0: ok = "Arced over the neighbouring line's switch"
	# Standing still, or the step running back over the same spot, counts no new pass.
	if ok.is_empty() and arcs.passed(Vector3(1000, 6.1, 0), Vector3(1000, 6.1, 0)) >= 0: ok = "Arced standing still"
	arcs.free()
	return true if ok.is_empty() else ok

func test_arcs_are_likelier_at_speed_with_current_and_in_the_rain():
	var crawl := Arcs.chance(Arcs.POINTS, 3.0, .35, 0.0)
	var fast := Arcs.chance(Arcs.POINTS, 25.0, .35, 0.0)
	var drawing := Arcs.chance(Arcs.POINTS, 25.0, 1.0, 0.0)
	var wet := Arcs.chance(Arcs.POINTS, 25.0, 1.0, 1.0)
	var overlap := Arcs.chance(Arcs.OVERLAP, 25.0, 1.0, 0.0)
	var ok := crawl < fast and fast < drawing and drawing < wet and wet <= .95 and overlap < drawing and crawl > .1
	# An arc burns a few hundredths of a second at speed, longer at a crawl, never long.
	ok = ok and Arcs.burn_time(1.0, 30.0) < .06 and Arcs.burn_time(.5, 2.0) > .15 and Arcs.burn_time(1.0, 0.0) <= .3
	ok = ok and Arcs.envelope(0.0, .1) > 2.0 and Arcs.envelope(.11, .1) == 0.0 and Arcs.envelope(.05, .1) > 0.0
	return ok if ok else "crawl %.2f fast %.2f drawing %.2f wet %.2f overlap %.2f" % [crawl, fast, drawing, wet, overlap]

func _drawn(choice: String) -> Array:
	var w := _world()
	var holder := Node3D.new()
	Engine.get_main_loop().root.add_child(holder)
	var t := Train.new("FX", 100.0)
	Stock.configure(t, choice)
	w.place_train(t, "up2", 900.0, 1)
	var view = View.new()
	view.build(t, w.graph, holder, null)
	return [w, holder, t, view]

func test_the_view_reports_the_raised_pantograph_at_the_wire():
	var made := _drawn("icf")
	var view = made[3]
	var ok := ""
	var raised := 0
	for c in view.panto_contacts.size():
		for p: Vector3 in view.panto_contacts[c]:
			raised += 1
			if c != 0: ok = "A pantograph raised on car %d" % c
			if not is_equal_approx(p.y, View.CONTACT_HEIGHT): ok = "Contact at %.2f m" % p.y
			# The WAP-7 raises the one trailing: behind the locomotive's middle, the way it runs.
			var trailing: float = p.z * float(view._direction(0))
			if trailing <= 1.0: ok = "Raised pantograph %.1f m along the locomotive, not at its trailing end" % p.z
	if ok.is_empty() and raised != 1: ok = "%d pantographs raised (a WAP-7 runs on one)" % raised
	made[1].free()
	return true if ok.is_empty() else ok

func test_effects_read_the_train_and_never_change_it():
	# Sparks and arcs at full strength on an ICF train running, braking: its simulated state
	# (speed, handle, place, path, odometer) is the same before and after.
	var made := _drawn("icf")
	var w: RailWorld = made[0]; var t: Train = made[2]; var view = made[3]
	t.speed = 20.0; t.controller = -.7
	view.update()
	var before := [t.speed, t.controller, t.head_s, t.odometer, t.path.duplicate(true), t.emergency, t.cab_end, t.core_revision, t.state_revision]
	var sparks := Sparks.new(); var arcs := Arcs.new(); arcs.sparks = sparks
	var root: Node = Engine.get_main_loop().root
	root.add_child(sparks); root.add_child(arcs)
	var rig = Effects.Rig.new(view)
	var ok := ""
	if rig.spark_cars.size() != view.cars.size() - 1: ok = "%d of %d ICF coaches would spark" % [rig.spark_cars.size(), view.cars.size() - 1]
	var eye: Vector3 = view.cars[3].global_position + Vector3(0, 3, 8)
	for frame in 30:
		sparks.advance(1.0 / 60.0); arcs.advance(1.0 / 60.0)
		sparks.emit(rig, eye, Vector3.FORWARD, 240.0, 1.0 / 60.0, 1.0, 1.0)
		arcs.watch(rig, Vector3.ZERO, eye, 1.0, 0.0, 1.0, 1.0)
		# The drawn train moves on as the simulation would have moved it.
		w.graph.position(t.path[0].edge, t.head_s)
		for car in view.cars: car.global_position += Vector3(20.0 / 60.0, 0, 0)
	if ok.is_empty() and sparks.thrown == 0: ok = "No sparks thrown"
	if ok.is_empty() and arcs.arcs_struck == 0: ok = "No arc struck"
	var after := [t.speed, t.controller, t.head_s, t.odometer, t.path.duplicate(true), t.emergency, t.cab_end, t.core_revision, t.state_revision]
	if ok.is_empty() and str(before) != str(after): ok = "The train changed: %s -> %s" % [before, after]
	# The sound side's hook: the arcs are listed with their place and strength.
	if ok.is_empty() and (arcs.arc_events.is_empty() or not arcs.arc_events[-1].has("strength")): ok = "No arc events for sound"
	sparks.free(); arcs.free(); made[1].free()
	return true if ok.is_empty() else ok

func test_an_lhb_train_has_no_sparks_and_a_diesel_no_arcs():
	var made := _drawn("lhb")
	var rig = Effects.Rig.new(made[3])
	var ok: bool = rig.spark_cars.is_empty() and not rig.prev.is_empty()
	made[1].free()
	made = _drawn("icf_wdm3a")
	rig = Effects.Rig.new(made[3])
	# WDM-3A and its ICF rake: every vehicle sparks, nothing arcs.
	ok = ok and rig.spark_cars.size() == made[3].cars.size() and rig.prev.is_empty()
	made[1].free()
	return ok

func test_the_setting_has_off_low_and_full():
	var option: Dictionary = Options.OPTIONS.get("night_effects", {})
	if option.is_empty() or option.values != ["off", "low", "full"] or option.default != "full" or option.group != "trains": return "Option missing or wrong: %s" % option
	var settings := Options.new()
	settings.preset("Performance")
	if settings.values.night_effects != "low": return "Performance keeps the effects at %s" % settings.values.night_effects
	settings.set_option("night_effects", "off")
	settings.apply()
	var off := Effects.level == "off"
	settings.preset("High"); settings.apply()
	return off and Effects.level == "full"
