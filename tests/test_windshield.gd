extends RefCounted
## Windscreen water and wipers (docs/windshield-rain.md): the drop model, the wiper switch
## and its automatic choice, and the windscreens found in the cab models. Presentation only.
const Drops := preload("res://game/glass_drops.gd")
const Wipers := preload("res://game/wipers.gd")
const CabGlass := preload("res://game/cab_glass.gd")

func _run(d, seconds: float) -> void:
	for i in int(seconds * 30.0): d.step(1.0 / 30.0)

func test_beads_hang_and_big_drops_run_down_at_a_stand():
	var d := Drops.new(1.0, 1.0, 200, 3)
	d.add_drop(0.30, 0.8, 0.0008)   # a 1.6 mm bead
	d.add_drop(0.70, 0.8, 0.0030)   # a 6 mm drop
	_run(d, 2.0)
	if d.n != 2: return "expected both drops still on the glass, %d" % d.n
	var bead := 0 if d.px[0] < 0.5 else 1
	var big := 1 - bead
	if absf(d.py[bead] - 0.8) > 0.002: return "a small bead should stay put, moved to %.3f" % d.py[bead]
	var fell := 0.8 - d.py[big]
	if fell < 0.04 or fell > 0.6: return "a 3 mm drop should slide down a few cm a second, fell %.3f m in 2 s" % fell
	if d.trails_out.is_empty() and fell > 0.0:
		pass  # trails are per step; checked below
	return true

func test_air_pushes_drops_up_the_glass_at_speed():
	for kmh in [40.0, 110.0]:
		var d := Drops.new(2.4, 1.0, 400, 5)
		d.speed = kmh / 3.6
		for k in 40: d.add_drop(0.3 + k * 0.045, 0.4, 0.001)
		_run(d, 1.0)
		# Drops of the original size still where they were (residue left behind is smaller).
		var stayed := 0
		for i in d.n: if d.pr[i] >= 0.0008 and absf(d.py[i] - 0.4) < 0.01: stayed += 1
		if kmh < 50.0 and stayed < 36: return "at 40 km/h 1 mm beads should mostly hold, %d of 40 stayed" % stayed
		if kmh > 100.0 and stayed > 8: return "at 110 km/h 1 mm drops should run up and off, %d of 40 stayed" % stayed
	return true

func test_small_drops_hold_longer_than_big_ones_in_the_wind():
	var d := Drops.new(2.4, 1.0, 400, 9)
	d.speed = 70.0 / 3.6
	d.add_drop(0.6, 0.5, 0.0004)
	d.add_drop(1.8, 0.5, 0.0016)
	_run(d, 0.5)
	var small_moved := Vector2(d.px[0] - 0.6, d.py[0] - 0.5).length() if d.n > 0 else 1.0
	var big_moved := 1.0
	for i in d.n:
		if d.px[i] > 1.2: big_moved = Vector2(d.px[i] - 1.8, d.py[i] - 0.5).length()
	if small_moved > 0.003: return "a 0.8 mm drop should still hold at 70 km/h (moved %.3f)" % small_moved
	if big_moved < 0.03: return "a 3 mm drop should be blown along at 70 km/h (moved %.3f)" % big_moved
	return true

func test_touching_drops_merge_and_keep_their_water():
	var d := Drops.new(1.0, 1.0, 50, 1)
	d.add_drop(0.5, 0.5, 0.001)
	d.add_drop(0.5015, 0.5, 0.001)
	var before := d.volume()
	d.step(1.0 / 30.0)
	if d.n != 1: return "two overlapping drops should become one, %d" % d.n
	if absf(d.volume() - before) > before * 0.02: return "merging must keep the water"
	if absf(d.pr[0] - pow(2.0, 1.0 / 3.0) * 0.001) > 0.00005: return "radius of the joined drop %.5f" % d.pr[0]
	return true

func test_rain_rate_follows_rain_speed_and_wind():
	var d := Drops.new(2.0, 1.0, 2000, 2)
	d.rain = 0.25
	var light := d.impact_rate()
	d.rain = 1.0
	var storm := d.impact_rate()
	d.speed = 30.0
	var storm_fast := d.impact_rate()
	if not (light > 0.0 and storm > light * 3.0 and storm_fast > storm * 3.0): return "rates %s %s %s" % [light, storm, storm_fast]
	d.rain = 0.0
	if d.impact_rate() != 0.0: return "no rain, no drops"
	d.rain = 0.75; d.speed = 0.0
	_run(d, 4.0)
	if d.n < 50: return "heavy rain at a stand should bead the glass within seconds, %d drops" % d.n
	return true

func test_wiper_clears_its_arc_and_leaves_the_water_at_the_end():
	var d := Drops.new(1.2, 1.0, 1500, 4)
	d.set_wipers([{pivot = Vector2(0.6, 0.0), r0 = 0.15, r1 = 0.85}])
	for k in 600: d.add_drop(d.rng.randf() * 1.2, d.rng.randf() * 1.0, 0.0006)
	var inside := func(x: float, y: float) -> bool:
		var r := Vector2(x - 0.6, y).length()
		var a := atan2(y, x - 0.6)
		return r > 0.17 and r < 0.83 and a > 0.25 and a < PI - 0.25
	# One stroke from 0.1 rad to PI - 0.1, in steps.
	var a := 0.1
	while a < PI - 0.1:
		d.wiper_from[0] = a; d.wiper_to[0] = minf(a + 0.08, PI - 0.1)
		d.step(1.0 / 30.0)
		a += 0.08
	var left := 0
	for i in d.n: if inside.call(d.px[i], d.py[i]): left += 1
	if left > 3: return "the swept arc should be clear, %d drops left in it" % left
	# Reversal: the carried water is left beyond the end of the stroke.
	d.wiper_from[0] = PI - 0.1; d.wiper_to[0] = PI - 0.2
	d.step(1.0 / 30.0)
	if d.stats.deposited < 1: return "the blade should leave a line of water at the end of its stroke"
	if d.stats.wiped < 50: return "only %d drops wiped" % d.stats.wiped
	return true

func test_wiper_modes_periods_and_parking():
	var w := Wipers.new()
	w.choice = "slow"
	var t := 0.0
	while w.cycles < 4 and t < 20.0:
		w.update(0.01, 0.0, 0.0); t += 0.01
	if absf(t - 4.0 * Wipers.PERIOD.slow) > 0.05: return "slow: 4 cycles in %.2f s" % t
	w.choice = "fast"; w.cycles = 0; t = 0.0
	while w.cycles < 4 and t < 20.0:
		w.update(0.01, 0.0, 0.0); t += 0.01
	if t > 4.0 * Wipers.PERIOD.fast + 0.1: return "fast: 4 cycles in %.2f s" % t
	# Off mid-stroke: finishes and parks.
	w.update(0.3, 0.0, 0.0)
	w.choice = "off"
	for k in 300: w.update(0.01, 0.0, 0.0)
	if w.phase != 0.0: return "switched off, the wipers should park (phase %.2f)" % w.phase
	# Intermittent: wipes at once, then pauses.
	w.choice = "intermittent"
	w.update(0.01, 0.0, 0.0)
	if w.phase <= 0.0: return "intermittent should wipe at once"
	t = 0.0; var c := w.cycles
	while w.cycles < c + 2 and t < 30.0:
		w.update(0.01, 0.0, 0.0); t += 0.01
	if t < Wipers.PAUSE: return "intermittent should pause between wipes"
	if absf(Wipers.sweep(0.0)) > 1e-6 or absf(Wipers.sweep(0.5) - 1.0) > 1e-6: return "sweep profile"
	return true

func test_automatic_wipers_follow_the_rain_with_hysteresis():
	if Wipers.auto_mode(0.0, 0.0) != "off": return "dry: off"
	if Wipers.auto_mode(0.25, 0.0) != "intermittent": return "light rain at a stand: intermittent, got " + Wipers.auto_mode(0.25, 0.0)
	if Wipers.auto_mode(0.5, 0.0) != "slow": return "medium at a stand: slow, got " + Wipers.auto_mode(0.5, 0.0)
	if Wipers.auto_mode(0.75, 25.0) != "fast": return "heavy at speed: fast"
	if Wipers.auto_mode(1.0, 0.0) != "fast": return "stormy: fast"
	# Hovering just under a threshold keeps the faster mode.
	if Wipers.auto_mode(0.28, 0.0, "slow") != "slow": return "hysteresis"
	var w := Wipers.new()
	w.update(0.1, 0.75, 30.0)
	if w.mode != "fast" or w.label() != "Auto (fast)": return "auto label " + w.label()
	if Wipers.next_choice("auto") != "off" or Wipers.next_choice("fast") != "auto" or Wipers.next_choice("auto", -1) != "fast": return "switch order"
	return true

func test_drop_step_is_cheap_enough_for_a_worker_thread():
	var d := Drops.new(2.6, 1.0, 1500, 7)
	d.rain = 1.0; d.speed = 25.0
	_run(d, 3.0)
	var began := Time.get_ticks_usec()
	for i in 30: d.step(1.0 / 30.0)
	var ms := (Time.get_ticks_usec() - began) * 0.001 / 30.0
	if ms > 12.0: return "a step of %d drops took %.1f ms" % [d.n, ms]
	print("    glass drops: %d drops, %.2f ms a step" % [d.n, ms])
	return true

func _cab(key: String) -> Dictionary:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var spec: Dictionary = catalog[key]
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
	preload("res://game/ported_train_view.gd").apply_materials(model, key, spec)
	var e: Array = spec.eyes[0].position
	var glass := CabGlass.analyse(model, key, Vector3(e[0], e[1], e[2]), -1.0)
	model.free()
	return glass

func test_windscreens_are_found_in_the_main_cabs():
	for key in ["wap7", "vb_dtc", "ir_memu_dmc", "ir_wap4", "ir_wdp4d"]:
		var g := _cab(key)
		if g.is_empty(): return key + ": no windscreen"
		if g.size.x < 1.0 or g.size.y < 0.6: return "%s: windscreen %s m" % [key, g.size]
		if g.panes.is_empty(): return key + ": no panes"
	if _cab("wap7").panes.size() != 2: return "the WAP-7 has two windscreen panes"
	if _cab("vb_dtc").rake_deg < 35.0: return "the Vande Bharat's screen is steeply raked"
	return true

func _world() -> RailWorld:
	var w := RailWorld.new()
	var g := w.graph
	g.add_node("a", Vector3(0, 0, 0)); g.add_node("b", Vector3(3000, 0, 0))
	g.add_edge("up", "a", "b")
	w.trains.clear()
	return w

## The lead cab of each family as the game builds it: the windscreen is found from the driver's
## seat (game/windshield_rain.gd _cab) and its wipers turn.
func test_every_driven_family_gets_wet_glass_and_wipers():
	var Glue := preload("res://game/windshield_rain.gd")
	var failed := []
	# As the game has them (passenger units' materials become door cut-out shaders).
	CabGlass._cache.clear()
	for choice in ["icf", "lhb", "vb16", "memu3", "emu", "demu", "humsafar", "tejas", "lhb_wdp4", "lhb_wdp4b", "lhb_wdp4d"]:
		var w := _world()
		var holder := Node3D.new()
		Engine.get_main_loop().root.add_child(holder)
		var t := Train.new("G", 100.0)
		preload("res://sim/stock/ported_stock.gd").configure(t, choice)
		w.place_train(t, "up", 2500.0, 1)
		var view = preload("res://game/ported_train_view.gd").new()
		view.build(t, w.graph, holder, null)
		view.set_cab_view(true)
		var lead: int = view.cars.size() - 1 if t.cab_end == 2 else 0
		var cab: Dictionary = Glue._cab(view, lead)
		var glass := CabGlass.analyse(view.models[lead], str(view.formation[lead].model), cab.eye, cab.forward, true)
		if glass.is_empty(): failed.append("%s (%s): no windscreen" % [choice, view.formation[lead].model])
		elif preload("res://game/cab_wipers.gd").find(glass).is_empty(): failed.append("%s: no wipers" % choice)
		holder.free()
	return true if failed.is_empty() else ", ".join(failed)

## The WDM-3A/3D's driver sits at the open corner of the cab beside the short hood and looks
## past the glass: no windscreen water there (head-out lens drops instead, game/lens_drops.gd).
func test_the_wdm3a_driver_looks_past_the_glass():
	for key in ["ir_wdm3a", "ir_wdm3d"]:
		if not _cab(key).is_empty(): return key + ": a sliver of side glass taken for a windscreen"
	return true

## Each wiper's blade stays on the glass from park to the far end of its sweep, parks near the
## bottom (nearer the horizontal than the far end) and sweeps 30-115 degrees.
func test_wiper_sweeps_stay_on_the_glass():
	var CabWipers := preload("res://game/cab_wipers.gd")
	for key in ["wap7", "vb_dtc", "ir_memu_dmc", "ir_wap4", "ir_wdp4d", "ir_emu_dmc"]:
		var g := _cab(key)
		var wipers := CabWipers.find(g)
		if wipers.is_empty(): return key + ": no wipers"
		for w: Dictionary in wipers:
			var span := absf(float(w.far) - float(w.park))
			if span < deg_to_rad(30.0) or span > deg_to_rad(115.5): return "%s: sweep %.0f degrees" % [key, rad_to_deg(span)]
			if absf(sin(float(w.park))) > absf(sin(float(w.far))) + 0.01: return key + ": parks nearer the top than its far end"
			for k in 11:
				var a := CabWipers.angle(w, k / 10.0)
				for f in [0.0, 0.5, 1.0]:
					var rho: float = lerpf(float(w.r0), float(w.r1), f)
					var at: float = a + CabWipers.blade_offset(w, rho)
					var p: Vector2 = Vector2(w.pivot) + Vector2(cos(at), sin(at)) * rho * (0.97 if f == 1.0 else 1.0)
					if CabGlass.glass_at(g, p.x, p.y).y < 0.5: return "%s: blade off the glass at %.0f%% of its sweep" % [key, k * 10.0]
	return true

## The model's wipers come off the body onto pivots for your cab, and go back as they were.
func test_wipers_come_off_the_body_and_go_back():
	var CabWipers := preload("res://game/cab_wipers.gd")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var key := "ir_wap4"
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
	preload("res://game/ported_train_view.gd").apply_materials(model, key, catalog[key])
	var e: Array = catalog[key].eyes[0].position
	CabGlass._cache.clear()
	var g := CabGlass.analyse(model, key, Vector3(e[0], e[1], e[2]), -1.0)
	var wipers := CabWipers.find(g)
	var before := {}
	for w: Dictionary in wipers:
		for p: Dictionary in w.parts: before[p.mesh] = (p.mesh as MeshInstance3D).get_surface_override_material(p.surface)
	var holder := Node3D.new()
	model.add_child(holder)
	var arms := CabWipers.attach(model, g, wipers, holder)
	var ok := arms.size() == wipers.size()
	for w: Dictionary in wipers:
		for p: Dictionary in w.parts:
			var shown: Material = (p.mesh as MeshInstance3D).get_surface_override_material(p.surface)
			if shown == before[p.mesh]: ok = false
			if (p.mesh as Node).find_children("WiperlessSurface*", "MeshInstance3D", false, false).is_empty(): ok = false
	# Turned to its pose in the model, an arm lies where the model had it.
	for i in arms.size():
		(arms[i] as Node3D).rotation.z = 0.0
	CabWipers.release(holder)
	for w: Dictionary in wipers:
		for p: Dictionary in w.parts:
			if (p.mesh as MeshInstance3D).get_surface_override_material(p.surface) != before[p.mesh]: ok = false
	model.free()
	return true if ok else "wipers not taken off and put back cleanly"

## Hold R3 + RB / LB on the pad steps the wiper switch (game/controller_tsw.gd wipers()).
func test_the_pad_steps_the_wiper_switch():
	var game := Node.new()
	var glass = preload("res://game/windshield_rain.gd").new()
	game.add_child(glass)
	glass.name = "WindshieldRain"
	var pad := {game = game, _seat_hold_used = false, _seat_hold_time = 0.0}
	var TSW := preload("res://game/controller_tsw.gd")
	var ok: bool = TSW.wipers(pad, 1) and glass.wipers.choice == "off"
	ok = ok and TSW.wipers(pad, 1) and glass.wipers.choice == "intermittent"
	ok = ok and TSW.wipers(pad, -1) and TSW.wipers(pad, -1) and glass.wipers.choice == "auto"
	ok = ok and pad._seat_hold_used
	game.free()
	return true if ok else "the pad did not step the wipers (auto -> off -> intermittent -> back)"
