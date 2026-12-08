extends RefCounted
## Rain water on a coach body seen from outside: the drop simulation
## (game/train_body_drops.gd), the measured shapes (game/train_body_profiles.gd) and what the
## view hands the GPU (game/train_body_water.gd). No window needed.
const Drops := preload("res://game/train_body_drops.gd")
const Profiles := preload("res://game/train_body_profiles.gd")
const Water := preload("res://game/train_body_water.gd")

func _run(rain: float, kmh: float, seconds: float = 25.0) -> Drops:
	var shape: Dictionary = Profiles.of("vb_tc_cc")
	var d := Drops.new(5.65, float(shape.height), 1200, 5)
	d.set_lean(shape.lean)
	d.fall = float(shape.fall)
	d.rain = rain
	d.air_along = kmh / 3.6
	for k in int(seconds * 30.0): d.step(1.0 / 30.0)
	return d

func test_shape_starts_at_the_lip_and_rounds_the_shoulder():
	var shape: Dictionary = Profiles.of("vb_mc")
	if shape.is_empty(): return "a Vande Bharat car takes its family's shape"
	if not Profiles.of("no_such_model").is_empty(): return "an unmeasured model has no shape"
	var lip: Array = Profiles.at(shape, 0.0)
	var top: Array = Profiles.at(shape, float(shape.height))
	if absf((lip[0] as Vector2).y - 1.18) > .01: return "the lip is the body shell's lower edge"
	if (top[0] as Vector2).x > 1.3 or (top[0] as Vector2).y < 3.6: return "the strip ends on the roof's shoulder, inside the side"
	if (lip[1] as Vector2).x < .95: return "the side faces outwards"
	if (top[1] as Vector2).y < .5: return "the shoulder faces up"
	if float(shape.fall) < 1.2 or float(shape.fall) > 1.5: return "the lip is about 1.4 m over the ballast, got %.2f" % float(shape.fall)
	return true

func test_dry_weather_has_no_water():
	var d := _run(0.0, 0.0, 5.0)
	if d.n != 0 or d.stats.fell != 0: return "no rain, no drops"
	return true

func test_more_rain_more_running_water():
	var light := _run(0.25, 0.0)
	var storm := _run(1.0, 0.0)
	if light.n < 20: return "light rain leaves beads, got %d" % light.n
	if storm.running() < light.running() * 3: return "a downpour runs: %d against %d" % [storm.running(), light.running()]
	if storm.stats.fell < light.stats.fell * 8: return "a downpour pours off the lip: %d drops against %d" % [storm.stats.fell, light.stats.fell]
	var streams := 0
	var light_streams := 0
	for p in storm.point_x.size(): streams += int(storm.neck_of(p) > 0.0)
	for p in light.point_x.size(): light_streams += int(light.neck_of(p) > 0.0)
	if streams < 4: return "in a downpour some drip points run as streams, got %d" % streams
	if light_streams != 0: return "light rain only drips, %d streams" % light_streams
	return true

func test_still_air_runs_down_and_speed_lays_it_back():
	var angle := func(d: Drops) -> float:
		var sum := 0.0; var count := 0
		for i in d.n:
			if d.moving[i] == 0 or d.pr[i] < 0.0018: continue
			sum += rad_to_deg(atan2(absf(d.vx[i]), maxf(-d.vy[i], 0.0001))); count += 1
		return sum / maxf(count, 1)
	var stand: float = angle.call(_run(1.0, 0.0))
	var mid: float = angle.call(_run(1.0, 60.0))
	var fast: float = angle.call(_run(1.0, 130.0))
	if stand > 15.0: return "at a stand the water runs down, got %.0f degrees" % stand
	if mid < 25.0 or mid > 65.0: return "at 60 km/h it lies well back, got %.0f degrees" % mid
	if fast < 65.0: return "at 130 km/h it runs nearly level, got %.0f degrees" % fast
	return true

func test_small_drops_are_torn_off_at_speed():
	var stand := _run(0.5, 0.0)
	var fast := _run(0.5, 130.0)
	if fast.stats.flung == 0 or stand.stats.flung != 0: return "the air strips small drops only at speed"
	if fast.n >= stand.n: return "a fast side holds fewer drops: %d against %d" % [fast.n, stand.n]
	if fast.stats.landed != 0: return "no splashes under a running coach"
	return true

func test_water_leaves_where_it_arrives_and_lands():
	var d := _run(1.0, 0.0)
	if d.stats.ran_off == 0 or d.stats.fell == 0 or d.stats.landed == 0: return "water runs over the lip, falls and lands"
	# What fell is what ran off, less what still hangs (and what a full point let go with its neck).
	if d.stats.fell_volume > d.stats.ran_off_volume * 1.001: return "no water falls that did not run off the body"
	for k in Drops.FALLS:
		if d.fall_at[k] < -50.0: continue
		if d.fall_x[k] < -0.01 or d.fall_x[k] > d.width + 0.01: return "falling water starts on the lip"
		if d.fall_h[k] > Drops.NECK + 0.001: return "a stream's drops start at the foot of its neck"
	return true

func test_drops_run_straight_at_a_stand():
	var d := _run(1.0, 0.0)
	for i in d.n:
		if d.moving[i] != 0 and absf(d.vx[i]) > 0.002: return "a drop on a standing coach runs straight down, got %.3f m/s sideways" % d.vx[i]
	return true

func test_drops_never_alike():
	var d := _run(1.0, 0.0)
	var sizes := {}
	for k in Drops.FALLS:
		if d.fall_at[k] > -50.0: sizes[snappedf(d.fall_r[k], 0.0001)] = true
	if sizes.size() < 6: return "falling drops come in many sizes, got %d" % sizes.size()
	var gaps := {}
	for p in d.point_x.size() - 1: gaps[snappedf(d.point_x[p + 1] - d.point_x[p], 0.01)] = true
	if gaps.size() < 6: return "drip points are unevenly spaced"
	return true

func test_buffers_put_water_on_the_body():
	var shape: Dictionary = Profiles.of("vb_tc_cc")
	var d := _run(1.0, 0.0, 12.0)
	var out := PackedFloat32Array(); out.resize(d.capacity * 20)
	var count := Water.fill_drops(d, shape, out)
	if count != d.n: return "every drop is drawn"
	for i in count:
		var x := out[i * 20 + 3]; var y := out[i * 20 + 7]; var z := out[i * 20 + 11]
		if x > 1.66 or x < 1.2: return "a drop off the side, x %.3f" % x
		if y < 1.17 or y > 3.75: return "a drop above the shoulder or below the lip, y %.3f" % y
		if z < -0.01 or z > d.width + 0.01: return "a drop beyond the strip"
	var falls := PackedFloat32Array(); falls.resize((Drops.FALLS + d.point_x.size() + Drops.SPLASHES) * 20)
	var n := Water.fill_falls(d, shape, falls)
	if n == 0: return "a downpour has water in flight"
	for i in n:
		if falls[i * 20 + 7] > 1.181: return "falling water starts above the lip"
	return true

func test_at_speed_fewer_and_shorter_strings():
	var shape: Dictionary = Profiles.of("vb_tc_cc")
	var d := _run(1.0, 130.0, 12.0)
	var out := PackedFloat32Array(); out.resize(d.capacity * 20)
	var count := Water.fill_drops(d, shape, out)
	if count > d.n * (1.0 - Water.FAST_THIN * 0.7): return "at 130 km/h fewer running drops are drawn: %d of %d" % [count, d.n]
	var longest := 0.0
	for i in count: longest = maxf(longest, out[i * 20 + 13] * 2.0)
	if longest > 0.12: return "at 130 km/h a drop's string is short, got %.2f m" % longest
	if Water.fast_of(0.0) != 0.0 or Water.fast_of(36.0) < 0.99: return "the look at speed starts from still air and is whole at 130 km/h"
	return true

func test_warm_up_settles_in_one_worker_step():
	var w := Water.new()
	if not w.setup("vb_tc_cc"): return "the view builds for a Vande Bharat"
	w.rain = 1.0
	w.drops.rain = 1.0
	var t0 := Time.get_ticks_usec()
	w._work()
	var ms := (Time.get_ticks_usec() - t0) * 0.001
	if not w._warm_done or w.drops.time < 11.9: return "one worker step warms the whole 12 s, got %.1f s" % w.drops.time
	if w.settled: return "settled only once what the worker made has been shown"
	# Near what a strip has after 25 s of fine steps in the same storm.
	var ref := _run(1.0, 0.0, 25.0)
	var scale := float(w.drops.capacity) / ref.capacity
	if w.drops.n < ref.n * scale * 0.8 or w.drops.running() < ref.running() * scale * 0.6: return "settled at once: %d drops, %d running against %d, %d" % [w.drops.n, w.drops.running(), int(ref.n * scale), int(ref.running() * scale)]
	if w.drops.falling() < 20: return "water is falling from the lip at once, got %d" % w.drops.falling()
	print("  warm-up %.0f ms: %d drops, %d running, %d falling" % [ms, w.drops.n, w.drops.running(), w.drops.falling()])
	w.free()
	return true

func test_body_frame_from_each_node():
	var w := Water.new()
	w.setup("vb_tc_cc")
	var places := {}
	for n in w.get_children():
		if n is MultiMeshInstance3D and String(n.name).begins_with("Drops"):
			var p: Vector2 = (n as GeometryInstance3D).get_instance_shader_parameter("body_place")
			if p.x != float(n.get_meta("side")) or absf(p.y - (n as Node3D).position.z) > 1e-4: return "each tile node carries its side and offset (body_place)"
			places[p] = true
	if places.size() != Water.TILES * 2: return "every tile node has its own place"
	for f in ["train_body_drop", "train_body_fall"]:
		var code := FileAccess.get_file_as_string("res://game/shaders/%s.gdshader" % f)
		if "body_inverse" in code or not "body_frame_from(" in code: return "%s takes the body frame from its node, not from a per-material uniform" % f
	# The seed and the side's slope share a number: both come back.
	var shape: Dictionary = Profiles.of("vb_tc_cc")
	var d := _run(1.0, 0.0, 6.0)
	var out := PackedFloat32Array(); out.resize(d.capacity * 20)
	var count := Water.fill_drops(d, shape, out)
	for i in count:
		var z := out[i * 20 + 18]
		var up := clampf(fposmod(z, 1.0) / 0.99, 0.0, 1.0) * 2.0 - 1.0
		var normal: Vector2 = Profiles.at(shape, d.py[i])[1]
		if absf(up - normal.y) > 0.002 or absf(floorf(z) / 256.0 - d.seed[i]) > 1.0 / 256.0: return "seed and slope unpacked"
	w.free()
	return true

func test_holes_and_open_doors():
	var shape: Dictionary = Profiles.of("vb_tc_cc")
	if not shape.has("holes") or (shape.holes as Array).size() != 0: return "a shape without holes has an empty list"
	var u: Array = Profiles.hole_uniforms(shape)
	if int(u[2]) != 0 or (u[0] as PackedVector4Array).size() != Profiles.MAX_HOLES: return "shut doors are no holes; the arrays are MAX_HOLES long"
	u = Profiles.hole_uniforms(shape, [1.0])
	if int(u[2]) != 2: return "the +x side's two doorways open, got %d" % int(u[2])
	var box: Vector4 = (u[0] as PackedVector4Array)[0]
	if (u[1] as PackedFloat32Array)[0] != 1.0 or box.z > 1.4 or box.w < 3.0 or box.y - box.x < 0.8: return "a doorway is a door-sized box on its own side"
	var probe := {holes = [[1.0, 2.0, 1.5, 2.5, -1], [4.0, 5.0, 1.5, 2.5, 0]]}
	if not Profiles.in_hole(probe, 1.5, 2.0, -1.0) or Profiles.in_hole(probe, 1.5, 2.0, 1.0): return "a hole is on its own side only"
	if not Profiles.in_hole(probe, 4.5, 2.0, 1.0) or not Profiles.in_hole(probe, 4.5, 2.0, -1.0): return "side 0 is both sides"
	if Profiles.in_hole(probe, 1.5, 1.4, -1.0) or Profiles.in_hole(probe, 2.1, 2.0, -1.0): return "outside the box is no hole"
	var inc := FileAccess.get_file_as_string("res://game/shaders/train_body_holes.gdshaderinc")
	if not "uniform vec4 holes[24]" in inc or Profiles.MAX_HOLES != 24: return "the shaders take MAX_HOLES boxes"
	for f in ["train_body_drop", "train_body_fall"]:
		if not "train_body_holes.gdshaderinc" in FileAccess.get_file_as_string("res://game/shaders/%s.gdshader" % f): return "%s keeps water out of holes" % f
	if not "below_body_hole" in FileAccess.get_file_as_string("res://game/shaders/train_body_drop.gdshader"): return "nothing runs on below a hole"
	return true

func test_shaders_keep_their_promises():
	var drop := FileAccess.get_file_as_string("res://game/shaders/train_body_drop.gdshader")
	var fall := FileAccess.get_file_as_string("res://game/shaders/train_body_fall.gdshader")
	if "blend_add" in fall or "blend_sub" in fall or "blend_add" in drop: return "water is blended over the picture, never added to it (it went white)"
	if not "(cell + 0.3 + 0.4 * h1) * pitch, 0.0)" in drop: return "a drop's tail lies on its own line (no zigzag)"
	if not "LIGHT_IS_DIRECTIONAL" in drop: return "no spark from the sun on every drop"
	if not "step(seed, streak_share)" in drop: return "only a few running drops leave a streak in heavy rain"
	var wet := FileAccess.get_file_as_string("res://game/shaders/train_wet.gdshaderinc")
	if not "train_air.w>1.5" in wet: return "the body shader leaves its own running drops out where the simulated ones are drawn"
	return true

## Locomotives (game/train_body_loco_shapes.gd).
const LOCOS := ["wap7", "wag9", "ir_wap4", "ir_wap5", "ab2_wap5", "wag12b_a", "wag12b_b", "ir_wdm3a", "ir_wdm3d", "ir_wdp4", "ir_wdp4b", "ir_wdp4d"]

func _front(air_on: float, air_up: float, seconds: float = 20.0) -> Drops:
	var shape: Dictionary = Profiles.parts_of(Profiles.of("wap7"))[0]
	var d := Drops.new(float(shape.z1) - float(shape.z0), float(shape.height), 500, 11)
	d.set_lean(shape.lean)
	d.fall = float(shape.fall)
	d.wrap = false
	d.rain = 1.0
	d.air_on = air_on
	d.air_up = air_up
	d.spread = air_up * 0.8
	d.over_top = true
	for k in int(seconds * 30.0): d.step(1.0 / 30.0)
	return d

func test_locomotives_are_measured():
	for model: String in LOCOS:
		var shape: Dictionary = Profiles.of(model)
		if shape.is_empty(): return "%s has a shape" % model
		var lip: Vector2 = Profiles.at(shape, 0.0)[0]
		if lip.y < 0.95 or lip.y > 1.35: return "%s: the lip is the body's lower edge, got %.2f m" % [model, lip.y]
		if lip.x < 1.4 or lip.x > 1.62: return "%s: the lip is at the side, got %.2f m" % [model, lip.x]
		if float(shape.z1) - float(shape.z0) > 19.0: return "%s: the side stops short of the cab ends" % model
		for part: Dictionary in Profiles.parts_of(shape):
			if float(part.get("turn", 0.0)) == 90.0:
				# A cab front: across the body, within its width, at its end.
				if absf(float(part.z0)) > 1.45 or absf(float(part.z1)) > 1.45: return "%s: a cab front within the body's width" % model
				var face: Vector2 = Profiles.at(part, 0.5)[0]
				if face.x < 7.5 or face.x > 11.0: return "%s: a cab front at the end of the body, got %.2f m" % [model, face.x]
				if (part.sides as Array).size() != 1: return "%s: each cab front has its own water" % model
	if not Profiles.of("vb_tc_cc").get("parts", []).is_empty(): return "a Vande Bharat coach is one strip"
	return true

func test_louvres_are_bare_and_on_the_side():
	for model: String in LOCOS:
		var shape: Dictionary = Profiles.of(model)
		var strips: Array = [shape] + Profiles.parts_of(shape)
		for strip: Dictionary in strips:
			if (strip.holes as Array).size() > Profiles.MAX_HOLES: return "%s: no more louvres than the shaders take" % model
			for h: Array in strip.holes:
				if h[0] >= h[1] or h[2] >= h[3]: return "%s: a louvre box is the right way round" % model
				if not float(h[4]) in [0.0, 1.0, -1.0]: return "%s: a louvre is on a side" % model
				if h[2] < float(strip.section[0][0]) - 0.1 or h[3] > 4.0: return "%s: a louvre is on the side" % model
				if h[0] < float(strip.z0) - 2.5 or h[1] > float(strip.z1) + 2.5: return "%s: a louvre is along its strip" % model
	# The gj94 WAP-5's louvres are not opposite each other: each its own side.
	var ab2: Dictionary = Profiles.of("ab2_wap5")
	if not Profiles.in_hole(ab2, 2.1, 3.0, 1.0) or Profiles.in_hole(ab2, 2.1, 3.0, -1.0): return "the gj94 WAP-5's platform-side louvre is on its own side"
	if not Profiles.in_hole(ab2, 4.9, 3.0, -1.0) or Profiles.in_hole(ab2, 4.9, 3.0, 1.0): return "the gj94 WAP-5's open-side louvre is on its own side"
	var drop := FileAccess.get_file_as_string("res://game/shaders/train_body_drop.gdshader")
	if not "gap > far_behind" in drop: return "a drop seen edge-on beside the body is not drawn across the sky"
	return true

func test_the_leading_front_takes_the_rain_and_the_air_runs_it_up():
	var stand := _front(0.0, 0.0)
	var lead := _front(18.0, 16.2)
	if lead.stats.spawned < stand.stats.spawned * 1.5: return "the leading front at speed takes more rain: %d against %d" % [lead.stats.spawned, stand.stats.spawned]
	var up := 0
	var down := 0
	for i in lead.n:
		if lead.moving[i] == 0: continue
		if lead.vy[i] > 0.0: up += 1
		else: down += 1
	# (The shared front air, game/train_body_drops.gd: on a near-upright face the air meets it head
	# on and runs up it slowly, so many still go down; a good share crawl up.)
	if up < (up + down) * 0.35: return "at 130 km/h many drops go up the front, %d up against %d down" % [up, down]
	if lead.stats.flung == 0: return "drops leave over the top and round the corners"
	for i in stand.n:
		if stand.moving[i] != 0 and stand.vy[i] > 0.001: return "at a stand a front's water runs down"
	return true

func test_open_ends_do_not_wrap():
	var d := Drops.new(2.0, 2.0, 200, 3)
	d.wrap = false
	d.air_along = 40.0
	var k := d.add_drop(1.99, 1.0, 0.003)
	d.moving[k] = 1
	for s in 30: d.step(1.0 / 30.0)
	for i in d.n:
		if d.px[i] < 0.5 and d.pr[i] >= 0.0025: return "a drop blown off the end of a cab front is gone, not at the other end"
	return true

func test_roof_water_comes_over_in_bunches():
	var d := Drops.new(4.7, 2.6, 800, 5)
	d.set_roof(1.0)
	if d.roof_points.size() < 3: return "a few places along the strip"
	d.rain = 1.0
	for s in 90: d.step(1.0 / 30.0)
	var near := 0
	var all := 0
	for i in d.n:
		if d.py[i] < 2.5: continue
		all += 1
		for p in d.roof_points:
			if absf(d.px[i] - p) < 0.06: near += 1; break
	if all == 0 or near < all * 0.7: return "the roof's water arrives at its places, %d of %d" % [near, all]
	var plain := Drops.new(4.7, 2.6, 800, 5)
	if not plain.roof_points.is_empty(): return "a coach's roof water comes over evenly"
	return true

func test_a_hood_drains_across_the_walkway_to_its_edge():
	var shape: Dictionary = Profiles.of("ir_wdm3d")
	var level := false
	for p in shape.lean:
		if absf(float(p[1])) > 1.3: level = true
	if not level: return "the walkway is a level step in the hood's section"
	var parts: Array = Profiles.parts_of(shape)
	if parts.size() < 2: return "a short hood and a cab beside the long hood"
	var cab: Dictionary = parts[1]
	if (Profiles.at(cab, 1.0)[0] as Vector2).x < 1.4: return "the cab is as wide as the walkway"
	var hood: Vector2 = Profiles.at(shape, float(shape.height) * 0.7)[0]
	if hood.x > 1.1: return "the hood is narrower than the cab, got %.2f m" % hood.x
	var d := Drops.new((float(shape.z1) - float(shape.z0)) / 3.0, float(shape.height), 800, 5)
	d.set_lean(shape.lean)
	d.fall = float(shape.fall)
	d.rain = 1.0
	for s in 600: d.step(1.0 / 30.0)
	if d.stats.ran_off == 0 or d.stats.fell == 0: return "water from the hood reaches the walkway's edge and falls"
	return true
