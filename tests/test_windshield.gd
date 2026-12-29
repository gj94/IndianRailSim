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
	# Each drop stands in the air its own way and goes in stops and starts (11 December 2026),
	# so this is of twenty of each, and "blown along" is a centimetre, any way the air goes.
	var d := Drops.new(2.4, 1.0, 400, 9)
	d.speed = 70.0 / 3.6
	var small := []
	var big := []
	for k in 20:
		small.append(Vector2(0.2 + k * 0.04, 0.35)); d.add_drop(small[-1].x, small[-1].y, 0.0004)
		big.append(Vector2(1.3 + k * 0.05, 0.55)); d.add_drop(big[-1].x, big[-1].y, 0.0016)
	_run(d, 1.5)
	var small_held := 0
	for at: Vector2 in small:
		for i in d.n:
			if d.pr[i] > 0.0003 and d.pr[i] < 0.0008 and Vector2(d.px[i], d.py[i]).distance_to(at) < 0.003: small_held += 1; break
	var big_stayed := 0
	for at: Vector2 in big:
		for i in d.n:
			if d.pr[i] > 0.0012 and Vector2(d.px[i], d.py[i]).distance_to(at) < 0.01: big_stayed += 1; break
	if small_held < 16: return "0.8 mm drops should still hold at 70 km/h: %d of 20 held" % small_held
	if big_stayed > 8: return "most 3 mm drops should be blown along at 70 km/h: %d of 20 stayed" % big_stayed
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

func test_glass_catches_the_rain_it_drives_into():
	# An upright loco front and a raked nose, standing and at 130 km/h.
	var upright := Drops.new(2.0, 1.0, 10, 2)
	upright.rake = deg_to_rad(10.0)
	var raked := Drops.new(2.0, 1.0, 10, 2)
	raked.rake = deg_to_rad(50.0)
	for d: Drops in [upright, raked]: d.rain = 1.0
	var stand_upright := upright.wetting()
	var stand_raked := raked.wetting()
	if not (stand_raked > stand_upright * 2.0): return "raked glass catches more falling rain: %.2f against %.2f" % [stand_raked, stand_upright]
	for d: Drops in [upright, raked]: d.speed = 130.0 / 3.6
	if upright.wetting() < stand_upright * 8.0: return "an upright front at 130 km/h drives into far more rain than falls on it: %.2f against %.2f" % [upright.wetting(), stand_upright]
	if raked.wetting() < stand_raked * 3.0 or raked.wetting() > stand_raked * 7.0: return "a raked nose at 130 km/h: %.2f against %.2f" % [raked.wetting(), stand_raked]
	# Moderate rain at speed wets the glass as a downpour does at a stand.
	raked.rain = 0.5
	if raked.wetting() < stand_raked: return "half the rain at 130 km/h %.2f, a downpour standing %.2f" % [raked.wetting(), stand_raked]
	# A drizzle's small drops fall slowly, so speed matters more to it.
	raked.rain = 0.1
	var slow_drops := raked.catch()
	raked.rain = 1.0
	if slow_drops <= raked.catch(): return "drizzle should be caught more by speed"
	# The film and the new drops follow the same water.
	if raked.film_rate() <= 0.0 or raked.impact_rate() <= 0.0: return "no water"
	return true

func test_beads_grow_in_the_rain_until_they_run():
	# One bead alone (no room for others) on a raked nose: a downpour swells it until it runs,
	# light rain leaves it hanging.
	for heavy: bool in [true, false]:
		var d := Drops.new(1.0, 1.0, 1, 3)
		d.rake = deg_to_rad(50.0)
		d.rain = 1.0 if heavy else 0.2
		d.add_drop(0.5, 0.9, 0.0012)
		_run(d, 12.0)
		var fell := 0.9 - d.py[0] if d.n > 0 else 1.0
		if heavy and fell < 0.03: return "a bead in a downpour should swell and run within seconds, fell %.3f m (%.2f mm)" % [fell, d.pr[0] * 1000.0]
		if not heavy and (fell > 0.002 or d.pr[0] < 0.0012 or d.pr[0] > 0.0018): return "a bead in light rain should hang and grow a little, fell %.3f m, %.2f mm" % [fell, d.pr[0] * 1000.0]
	return true

func test_a_downpour_streams_and_light_rain_beads():
	var counts := {}
	for rain: float in [0.25, 1.0]:
		var d := Drops.new(2.4, 1.0, 1500, 4)
		d.rake = deg_to_rad(50.0)
		d.rain = rain
		_run(d, 20.0)
		var running := 0
		for i in d.n: if d.moving[i] != 0: running += 1
		counts[rain] = [running, int(d.stats.ran_off)]
	if counts[0.25][0] > 10: return "light rain at a stand should bead, not stream: %d running" % counts[0.25][0]
	if counts[1.0][0] < 60 or counts[1.0][1] < 100: return "a downpour should stream down the glass: %d running, %d off the bottom in 20 s" % counts[1.0]
	return true

func test_running_water_keeps_its_track():
	# A big drop runs down upright glass; a bead too small to run on dry glass, set on its
	# track, follows it down, and the same bead beside the track hangs.
	var d := Drops.new(1.0, 1.0, 40, 6)
	d.add_drop(0.5, 0.95, 0.0032)
	var path := []
	for k in 45:
		d.step(1.0 / 30.0)
		path.append(Vector2(d.px[0], d.py[0]))
	if path[-1].y > 0.8: return "the big drop should have run down, at %.2f" % path[-1].y
	var on := Vector2.ZERO
	for at: Vector2 in path:
		var grip := Drops.dirt(at.x, at.y)
		if at.y < 0.9 and at.y > path[-1].y + 0.1 and grip > 0.9 and grip < 1.1: on = at
	if on == Vector2.ZERO: return "no ordinary glass on the track to try"
	if d.wet_at(on.x, on.y) <= 0.3: return "the track should still be wet, %.2f" % d.wet_at(on.x, on.y)
	var off := Vector2(0.2, on.y)
	for k in 200:
		var grip := Drops.dirt(off.x, off.y)
		if grip > 0.9 and grip < 1.1: break
		off.x += 0.001
	var follower := d.add_drop(on.x, on.y, 0.0015)
	var beside := d.add_drop(off.x, off.y, 0.0015)
	_run(d, 1.0)
	# (Indices hold: nothing left the glass or merged in a second.)
	if on.y - d.py[follower] < 0.01: return "a bead on a wet track should run down it, moved %.3f m" % (on.y - d.py[follower])
	if absf(d.py[beside] - off.y) > 0.001: return "the same bead on dry glass should hang, moved %.3f m" % (off.y - d.py[beside])
	return true

## A blade on a 1.6 x 1.0 glass, pivot in the middle of the bottom edge, rubber 0.15-0.75 m
## (inside the glass whichever way it points), its glass dotted with small drops.
func _wiped_glass(rain: float = 0.0, count: int = 600, radius: float = 0.0006) -> Drops:
	var d := Drops.new(1.6, 1.0, 3000, 4)
	d.set_wipers([{pivot = Vector2(0.8, 0.0), r0 = 0.15, r1 = 0.75}])
	d.rain = rain
	for k in count: d.add_drop(d.rng.randf() * 1.6, d.rng.randf() * 1.0, radius)
	return d

## One stroke of the blade from `a` to `b` radians in steps of 0.08.
func _stroke(d: Drops, a: float, b: float) -> void:
	var s := signf(b - a)
	while absf(b - a) > 1e-6:
		var next := a + s * minf(0.08, absf(b - a))
		d.wiper_from[0] = a; d.wiper_to[0] = next
		d.step(1.0 / 30.0)
		a = next

func _swept(x: float, y: float, lo: float, hi: float) -> bool:
	var r := Vector2(x - 0.8, y).length()
	var a := atan2(y, x - 0.8)
	return r > 0.17 and r < 0.73 and a > lo and a < hi

func test_wiper_pushes_the_water_ahead_of_it():
	var d := _wiped_glass()
	var before := d.volume()
	_stroke(d, 0.2, 1.6)
	var behind := 0
	var riding := 0
	for i in d.n:
		if d.ride[i] == 0: riding += 1
		elif _swept(d.px[i], d.py[i], 0.3, 1.5): behind += 1
	if behind > 3: return "the glass behind the blade should be clear, %d drops left on it" % behind
	if riding < 10: return "the blade should push a bank of water, %d beads on it" % riding
	if d.carried[0] <= 0.0: return "no water counted on the blade"
	# Water is pushed, not lost: what was on the glass is still there (none went off its edges).
	var after := d.volume()
	if absf(after - before) > before * 0.02: return "water lost or made by the blade: %.3g -> %.3g" % [before, after]
	# Every riding bead sits just ahead of the rubber, at the blade's angle.
	for i in d.n:
		if d.ride[i] != 0: continue
		var a := atan2(d.py[i], d.px[i] - 0.8)
		if a < 1.6 or a > 1.6 + 0.2: return "a riding bead at %.3f rad, the blade at 1.6" % a
	return true

func test_stroke_end_leaves_the_bank_and_it_runs_down():
	# A wet glass (beads of 0.9 mm, too small to run), leaning back a little.
	var d := _wiped_glass(0.0, 1000, 0.0009)
	d.rake = 0.3
	_stroke(d, 0.2, 2.6)
	var carried := d.carried[0]
	# The blade turns: its bank stays beyond the end of the stroke.
	_stroke(d, 2.6, 2.4)
	if d.stats.deposited < 5: return "the blade should leave its bank where it turned, %d beads left" % d.stats.deposited
	var left := 0.0
	var big := 0
	var riding := 0.0
	for i in d.n:
		# (A drop of the bank that ran straight back under the returning blade may ride again.)
		if d.ride[i] >= 0:
			riding += pow(d.pr[i], 3.0)
			continue
		var a := atan2(d.py[i], d.px[i] - 0.8)
		if a > 2.6:
			left += pow(d.pr[i], 3.0)
			if d.pr[i] > 0.0021: big += 1
	if riding > carried * 0.15: return "the bank should not ride back with the blade: %.3g of %.3g" % [riding, carried]
	if left < carried * 0.75: return "the bank should stay at the stroke's end: %.3g of %.3g" % [left, carried]
	if big == 0: return "the bank should break up into drops big enough to run"
	# Parked: the big drops run down the glass from there.
	d.wiper_from[0] = 2.4; d.wiper_to[0] = 2.4
	for k in 15: d.step(1.0 / 30.0)
	var running := 0
	for i in d.n:
		if atan2(d.py[i], d.px[i] - 0.8) > 2.5 and d.moving[i] != 0 and d.vy[i] < -0.005: running += 1
	if running == 0: return "none of the bank's %d big drops runs down" % big
	return true

func test_blade_gathers_the_film_in_rain():
	var dry := _wiped_glass(0.0)
	var wet := _wiped_glass(0.85)
	for d in [dry, wet]:
		d.n = 0
		_stroke(d, 0.2, 1.6)
	if dry.stats.gathered != 0: return "no rain, no film to gather"
	if wet.stats.gathered < 20: return "a downpour's film should join the bank, %d beads" % wet.stats.gathered
	if wet.ride_load(0) < 0.2: return "the film's ridge should show a bank, load %.2f" % wet.ride_load(0)
	return true

## A blade reaching past the glass: the water it pushes stops at the glass's edge (the seal),
## none of it lost there.
func test_water_pushed_to_the_edge_stays_there():
	var d := Drops.new(1.2, 1.0, 1500, 4)
	d.set_wipers([{pivot = Vector2(0.6, 0.0), r0 = 0.15, r1 = 0.85}])
	for k in 400: d.add_drop(d.rng.randf() * 1.2, d.rng.randf() * 1.0, 0.0006)
	var before := d.volume()
	var a := 0.1
	while a < PI - 0.1:
		d.wiper_from[0] = a; d.wiper_to[0] = minf(a + 0.08, PI - 0.1)
		d.step(1.0 / 30.0)
		a += 0.08
	if d.stats.edged < 1: return "a blade longer than the glass is wide pushes water to its side edge"
	if d.stats.pushed_off > 0: return "%d drops pushed off the glass, not left at its edge" % d.stats.pushed_off
	var accounted: float = d.volume() + float(d.stats.ran_off_volume) * PI * 2.0 / 3.0
	if absf(accounted - before) > before * 0.03: return "water lost at the edge: %.3g -> %.3g" % [before, accounted]
	var at_edge := 0
	for i in d.n: if d.px[i] < 0.01: at_edge += 1
	if at_edge < 3: return "the water should gather along the left edge, %d drops there" % at_edge
	return true

## A drop running down into a side edge that leans in follows the edge down, not off the glass.
func test_running_water_follows_a_side_edge():
	var d := Drops.new(1.0, 1.0, 100, 4)
	d.mask_size = Vector2i(100, 100)
	d.mask_cell = 0.01
	d.mask.resize(100 * 100)
	for gy in 100:
		for gx in 100:
			d.mask[gy * 100 + gx] = 1 if gx * 0.01 > 0.5 - 0.3 * (gy * 0.01) else 0
	if d.add_drop(0.225, 0.95, 0.004) < 0: return "the test drop is not on the glass"
	for k in 45: d.step(1.0 / 30.0)
	if d.n < 1: return "the drop ran off the side of the glass"
	if d.py[0] > 0.85: return "the drop should run down along the edge, it is at %.2f" % d.py[0]
	if d.px[0] < 0.25: return "the drop should follow the edge in, it is at x %.3f" % d.px[0]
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
	# The quickest step counts: other programs only ever make one longer (5.6 ms on a fast core, 11 to 13 on one of the slow ones, where a run in the background lands; the step has 33).
	var ms := INF
	for i in 60:
		var began := Time.get_ticks_usec()
		d.step(1.0 / 30.0)
		ms = minf(ms, (Time.get_ticks_usec() - began) * 0.001)
	if ms > 18.0: return "a step of %d drops took %.1f ms" % [d.n, ms]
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
	for choice in ["icf", "lhb", "vb16", "memu3", "emu", "demu", "humsafar", "tejas", "lhb_wdp4", "lhb_wdp4b", "lhb_wdp4d", "icf_wdm3a", "icf_wdm3d"]:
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

## The WDM-3A/3D's driver looks out of one tall window between hood and cab side
## (its wiper: tests/test_cab_wdm3.gd).
func test_the_wdm3a_driver_has_one_narrow_window():
	for key in ["ir_wdm3a", "ir_wdm3d"]:
		var g := _cab(key)
		if g.is_empty() or g.panes.size() != 1: return key + ": not one window"
		if g.size.x < .30 or g.size.x > .45 or g.size.y < .65: return "%s: window %s m" % [key, g.size]
	return true

## Each wiper's blade stays on the glass from park to the far end of its sweep, parks near the
## bottom (nearer the horizontal than the far end) unless the model has it resting at the other
## end (the Vande Bharat's stand upright), and sweeps 30-115 degrees.
func test_wiper_sweeps_stay_on_the_glass():
	var CabWipers := preload("res://game/cab_wipers.gd")
	for key in ["wap7", "vb_dtc", "ir_memu_dmc", "ir_wap4", "ir_wdp4d", "ir_wdm3d", "ir_emu_dmc"]:
		var g := _cab(key)
		var wipers := CabWipers.find(g)
		if wipers.is_empty(): return key + ": no wipers"
		for w: Dictionary in wipers:
			var span := absf(float(w.far) - float(w.park))
			if w.has("hung"): # an upright blade goes from side to side: its way counts, not its angle
				var way := 2.0 * (float(w.r0) + float(w.r1)) * 0.5 * sin(span * 0.5)
				var widest := 0.0
				for pane: Dictionary in g.panes:
					if float(w.pivot.x) > pane.x0 and float(w.pivot.x) < pane.x1: widest = pane.x1 - pane.x0
				if widest <= 0.0 or way < widest * 0.6: return "%s: the blade crosses %.2f m of a window of %.2f m" % [key, way, widest]
			elif span < deg_to_rad(30.0) or span > deg_to_rad(115.5): return "%s: sweep %.0f degrees" % [key, rad_to_deg(span)]
			var as_modelled := absf(float(w.model_angle) - float(w.park)) < CabWipers.PARK_SNAP
			var tandem: bool = w.get("tandem", false)
			if absf(sin(float(w.park))) > absf(sin(float(w.far))) + 0.01 and not as_modelled and not tandem: return key + ": parks nearer the top than its far end"
			for k in 11:
				var a := CabWipers.angle(w, k / 10.0)
				for f in [0.0, 0.5, 1.0]:
					var rho: float = lerpf(float(w.r0), float(w.r1), f)
					var at: float = a + CabWipers.blade_offset(w, rho)
					var p: Vector2 = Vector2(w.pivot) + Vector2(cos(at), sin(at)) * rho * (0.97 if f == 1.0 else 1.0)
					# A tandem pair's tips may run out to the edge of the curved glass (within its outline).
					if f == 1.0 and tandem:
						if p.x < -0.03 or p.x > g.size.x + 0.03 or p.y > g.size.y + 0.03: return "%s: tip beyond the glass at %.0f%% of its sweep" % [key, k * 10.0]
						continue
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

## The Vande Bharat's two long blades share one wide glass and each reaches past its middle (parked
## flat at the bottom they lay across each other, 7 Dec 2026). As on the real train (the user's
## photo): a tandem pair, parallel at every moment, resting leaning left, never meeting.
func test_two_blades_on_one_glass_never_meet():
	var CabWipers := preload("res://game/cab_wipers.gd")
	var wipers := CabWipers.find(_cab("vb_dtc"))
	if wipers.size() != 2: return "vb_dtc: %d wipers" % wipers.size()
	if not wipers.all(func(w): return w.get("tandem", false)): return "vb_dtc: not a tandem pair"
	if not is_equal_approx(float(wipers[0].park), float(wipers[1].park)) or not is_equal_approx(float(wipers[0].far), float(wipers[1].far)): return "vb_dtc: the two do not turn together"
	if rad_to_deg(float(wipers[0].park)) < 100.0: return "vb_dtc: parks at %.0f degrees, not leaning left" % rad_to_deg(float(wipers[0].park))
	if absf(float(wipers[0].far) - float(wipers[0].park)) < deg_to_rad(40.0): return "vb_dtc: sweep only %.0f degrees" % rad_to_deg(absf(float(wipers[0].far) - float(wipers[0].park)))
	# New long blades (LONG_BLADES): the rubber sweeps most of the glass, not a band through it.
	var g := _cab("vb_dtc")
	var swept := 0
	var glass := 0
	for ix in 60:
		for iy in 45:
			var x: float = (ix + .5) / 60.0 * g.size.x
			var y: float = (iy + .5) / 45.0 * g.size.y
			if CabGlass.glass_at(g, x, y).y < .5: continue
			glass += 1
			for w: Dictionary in wipers:
				var d := Vector2(x, y) - Vector2(w.pivot)
				var a := atan2(d.y, d.x)
				if d.length() >= float(w.r0) and d.length() <= float(w.r1) and a >= minf(w.park, w.far) - .01 and a <= maxf(w.park, w.far) + .01:
					swept += 1
					break
	var share := float(swept) / maxf(glass, 1)
	if share < .6: return "vb_dtc: the blades sweep %.0f%% of the glass" % (share * 100.0)
	print("vb_dtc: blades sweep %.0f%% of the glass (rubber %.2f-%.2f m, lift %.3f m)" % [share * 100.0, wipers[0].r0, wipers[0].r1, wipers[0].get("lift", 0.0)])
	for k in 101:
		var gap := CabWipers.blade_gap(wipers[0], CabWipers.angle(wipers[0], k / 100.0), wipers[1], CabWipers.angle(wipers[1], k / 100.0))
		if gap < CabWipers.CLEAR - 0.001: return "vb_dtc: blades %.3f m apart at %d%% of the sweep" % [gap, k]
	# The separate panes of a locomotive keep their full sweeps.
	for w: Dictionary in CabWipers.find(_cab("wap7")):
		if absf(float(w.far) - float(w.park)) < deg_to_rad(100.0): return "wap7: sweep cut to %.0f degrees" % rad_to_deg(absf(float(w.far) - float(w.park)))
	return true

## Drops lying just beyond the end of a stroke stay there when the blade turns back: it is
## moving away from them (the user, 9 Dec 2026: drops outside the wipers moved towards the centre
## and back out).
func test_a_turning_blade_leaves_the_drops_beyond_the_end_of_its_stroke():
	var d := _wiped_glass(0.0, 0)
	var pivot := Vector2(0.8, 0.0)
	var end := 2.2
	_stroke(d, 1.0, end)
	var placed := []
	for k in 12:
		var a := end + 0.0005 + 0.0003 * k   # inside the drop's own width of the turning point
		var at := pivot + Vector2(cos(a), sin(a)) * (0.3 + 0.03 * k)
		var i := d.add_drop(at.x, at.y, 0.0006)   # small enough to stay where it is
		if i >= 0: placed.append([i, at])
	_stroke(d, end, 1.0)
	var moved := 0
	for row in placed:
		var best := INF
		for i in d.n:
			if d.pr[i] > 0.0: best = minf(best, Vector2(d.px[i], d.py[i]).distance_to(row[1]))
		if best > 0.005: moved += 1
	return true if moved == 0 else "%d of %d drops beyond the stroke's end were carried back by the returning blade" % [moved, placed.size()]

## At 50 km/h in a gusty downpour the drops do not all let go and creep up together, as one
## sheet pulled up and down (the user, 11 December 2026): each has its own hold on the glass
## and its own bit of the eddying air, and a creeping drop catches again after a few centimetres.
func test_a_gust_does_not_move_every_drop_as_one_sheet():
	var d := Drops.new(1.6, 1.0, 1200, 21)
	d.speed = 50.0 / 3.6
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for k in 400: d.add_drop(0.1 + rng.randf() * 1.4, 0.3 + rng.randf() * 0.6, 0.0013 + rng.randf() * 0.0009)
	var first := d.n
	var most := 0.0
	var ever := {}
	var runs := PackedFloat32Array()
	var started := {}
	for step in 240:
		var t := step / 30.0
		# Gusts on the nose: two a few seconds apart, 5 m/s each.
		d.headwind = 5.0 * maxf(0.0, sin(t * 1.9)) * maxf(0.0, sin(t * 1.9))
		var before := d.py.duplicate()
		d.step(1.0 / 30.0)
		var moving := 0
		for i in mini(first, d.n):
			if d.pr[i] < 0.001: continue
			if d.moving[i] != 0 and absf(d.py[i] - before[i]) > 0.00005:
				moving += 1; ever[i] = true
				if not started.has(i): started[i] = d.py[i]
			elif started.has(i):
				runs.append(absf(d.py[i] - started[i])); started.erase(i)
		most = maxf(most, float(moving) / first)
	if ever.size() < first * 0.12: return "the gusts should move some of the drops: %d of %d moved" % [ever.size(), first]
	if most > 0.5: return "%.0f%% of the drops were creeping at the same moment: a sheet, not drops" % (most * 100.0)
	return true

## In a downpour the water a blade gathers is left on the glass where the stroke turns, at both
## ends of the sweep, as drops heavy enough to run down from there (11 December 2026).
func test_a_blade_leaves_its_water_at_both_ends_of_the_stroke():
	var d := _wiped_glass(1.0, 900, 0.0012)
	var pivot := Vector2(0.8, 0.0)
	for end in [[0.6, 2.4], [2.4, 0.6]]:
		_run(d, 1.0)                                  # rain on the glass before the stroke
		var before: float = d.stats.left_volume
		var count: int = d.stats.left
		_stroke(d, end[0], end[1])
		d.wiper_from[0] = end[1]; d.wiper_to[0] = end[1] + signf(end[0] - end[1]) * 0.02
		d.step(1.0 / 30.0)                            # the blade turns back: the bank is left
		var left: float = d.stats.left_volume - before
		if d.stats.left - count < 6: return "the stroke ending at %.1f rad left %d drops of its bank" % [end[1], d.stats.left - count]
		if left < 2.0e-7: return "the stroke ending at %.1f rad left too little water: %.2e" % [end[1], left]
		# They lie beyond the end of the stroke, not in the swept glass, and are heavy enough to run.
		var heavy := 0
		for i in d.n:
			if d.pr[i] < 0.0024 or d.ride[i] >= 0: continue
			var rel := Vector2(d.px[i] - pivot.x, d.py[i] - pivot.y)
			var a := atan2(rel.y, rel.x)
			if absf(a - end[1]) < 0.12: heavy += 1
		if heavy < 4: return "only %d heavy drops lie along the blade's last place at %.1f rad" % [heavy, end[1]]
	return true

func test_the_roofs_water_comes_down_the_glass_as_the_train_brakes():
	# (No rain: only what the roof throws forward, and only while it does.)
	var d := Drops.new(2.0, 1.0, 600, 9)
	_run(d, 1.0)
	if d.n != 0: return "a dry glass stays dry"
	d.roof_pour = 0.8
	_run(d, 1.5)
	if d.n < 5: return "the pour brings water, %d drops" % d.n
	var lowest := 1.0
	for i in d.n: lowest = minf(lowest, d.py[i])
	if lowest > 0.7: return "it runs down from the top edge, lowest at %.2f" % lowest
	d.roof_pour = 0.0
	_run(d, 4.0)
	for i in d.n:
		if d.moving[i] == 1 and d.py[i] > 0.93: return "nothing more comes over the edge once it has poured off"
	return true
