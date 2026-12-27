extends RefCounted
## The windscreen's water worked out on the GPU (docs/windshield-rain.md): what can be asked without
## one. How the water itself behaves is asked on the graphics card: tools/check_glass_water.gd.
const Water := preload("res://game/glass_water.gd")
const Lights := preload("res://game/glass_lights.gd")

func _water(rake_deg: float, rain: float, kmh: float):
	var w := Water.new()
	w.rake = deg_to_rad(rake_deg); w.rain = rain; w.speed = kmh / 3.6
	return w

func test_the_faster_the_train_the_more_rain_it_meets():
	for rake in [12.0, 55.0]:
		var last := -1.0
		for kmh in [0.0, 30.0, 60.0, 100.0, 130.0]:
			var got: float = _water(rake, 0.8, kmh).landing()
			if got <= last: return "raked %d: no more rain at %d km/h" % [rake, kmh]
			last = got
	if _water(12.0, 0.0, 130.0).landing() != 0.0: return "rain lands from a clear sky"
	return true

func test_an_upright_glass_takes_less_than_a_raked_one_standing():
	return true if _water(5.0, 1.0, 0.0).landing() < 0.4 * _water(60.0, 1.0, 0.0).landing() else "standing, an upright glass is as wet as a raked one"

func test_only_heavy_rain_has_great_drops():
	if _water(20.0, 0.4, 0.0).great_drops() > 0.0: return "great drops in light rain"
	return true if _water(20.0, 1.0, 0.0).great_drops() > 0.03 else "none in a downpour"

func test_the_swept_line_is_the_blades_own():
	# A blade set across its arm: every point of the rubber lies the same way past the pivot.
	var w := {r0 = 0.3, r1 = 0.9, phi = 0.25}
	var past := Water.blade_past_pivot(w)
	var near := Vector2.from_angle(0.25) * 0.3
	var tip := Vector2(0.9, 0.0)
	for k in 11:
		var at := near.lerp(tip, k / 10.0)
		var angle := asin(past / at.length()) - asin(past / 0.9)
		if absf(angle_difference(angle, at.angle())) > 1e-4: return "off the blade by %.4f rad at %d%%" % [angle_difference(angle, at.angle()), k * 10]
	return true

func test_the_water_catches_the_strongest_lamps_ahead():
	var found := []
	var eye := Vector3(1000, 5, 1000)
	var ahead := Vector3(0, 0, -1)
	Lights._add(found, eye, ahead, eye + Vector3(0, 2, 40), Color.WHITE, 1.0)
	if not found.is_empty(): return "a lamp behind the cab is caught"
	Lights._add(found, eye, ahead, eye + Vector3(-3, 2, -60), Color.RED, 1.5, Vector3(0, 0, -1))
	if not found.is_empty(): return "a signal showing the other way is caught"
	Lights._add(found, eye, ahead, eye + Vector3(-3, 2, -60), Color.RED, 1.5, Vector3(0, 0, 1))
	if found.size() != 1: return "the signal ahead is not caught"
	for k in 30: Lights._add(found, eye, ahead, eye + Vector3(5, 6, -20.0 - 10.0 * k), Color.WHITE, 1.0)
	var kept := Lights.strongest(found)
	if kept.size() != Lights.MOST: return "%d lamps kept" % kept.size()
	for i in range(1, kept.size()):
		if kept[i].power > kept[i - 1].power: return "not the strongest first"
	return true

func test_without_a_graphics_card_the_old_water_is_used():
	if Water.supported(): return true # (Run in a window: nothing to ask.)
	var view := preload("res://game/windshield_view.gd").new()
	view.glass = {size = Vector2(1, 1), grid = Vector2i(100, 100), mask = PackedByteArray(), rake_deg = 20.0, frame = Transform3D.IDENTITY,
		local_triangles = PackedVector3Array([Vector3.ZERO, Vector3(1, 0, 0), Vector3(0, 1, 0)]), panes = []}
	view._build_water()
	var ok: bool = view.drops != null and view.water == null and view.built()
	view.release()
	view.free()
	return true if ok else "no water at all without compute"

func _on_a_glass():
	var w := Water.new()
	var mask := PackedByteArray(); mask.resize(100); mask.fill(1)
	w.setup({size = Vector2(0.1, 0.1), grid = Vector2i(10, 10), mask = mask, rake_deg = 30.0, frame = Transform3D.IDENTITY}, [], "low")
	return w

## The work is handed out evenly (docs/windshield-rain.md, "An even load"): the parts of a step over the
## frames there are, never more than one step in a frame, and the water's time keeps to the clock's.
func test_a_slow_frame_never_brings_more_than_one_step():
	for fps in [170.0, 120.0, 60.0, 40.0, 31.0]:
		var w = _on_a_glass()
		var most := 0
		var parts := 0
		# (It starts at a guess of 60 frames a second, a step a frame, and soon knows better.)
		for i in 80:
			w.step(1.0 / fps, PackedFloat32Array())
			if Water.parts_done > Water.PARTS.size(): return "%d parts in one of the first frames" % Water.parts_done
		var from: float = w._time
		for i in 400:
			w.step(1.0 / fps, PackedFloat32Array())
			parts += Water.parts_done
			most = maxi(most, Water.parts_done)
		var usual := minf(60.0 / fps, 1.0) * Water.PARTS.size()
		if most > ceili(usual) or most > Water.PARTS.size(): return "%d parts in one frame at %d frames a second" % [most, fps]
		if absf(parts / 400.0 - usual) > 0.1: return "%.2f parts a frame at %d frames a second, not %.2f" % [parts / 400.0, fps, usual]
		if absf(w._time - from - 400.0 / fps) > 0.1: return "%.2f s of water in %.2f s at %d frames a second" % [w._time - from, 400.0 / fps, fps]
		# A hitch: the frame after it is no heavier than a whole step, and the next are as usual.
		w.step(0.25, PackedFloat32Array())
		if Water.parts_done > Water.PARTS.size(): return "%d parts after a hitch" % Water.parts_done
	return true

func test_coming_back_to_the_cab_brings_no_more_than_a_step_a_frame():
	var w = _on_a_glass()
	w.catch_up(24, 6.0)
	for i in 60:
		w.step(1.0 / 120.0, PackedFloat32Array())
		if Water.parts_done > Water.PARTS.size(): return "%d parts in a frame" % Water.parts_done
	if w._hurried != 0 or w._more_rain != 1.0: return "it goes on hurrying"
	return true
