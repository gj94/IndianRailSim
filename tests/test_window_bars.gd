extends RefCounted
## Rain on the bars of open windows (game/window_bars_rain.gd): the bars are the model's own, and the drops never jump.
const Data := preload("res://game/window_bars_data.gd")
const Bars := preload("res://game/window_bars_rain.gd")
const WindowRain := preload("res://game/coach_window_rain.gd")

func test_the_bars_are_where_the_model_has_them():
	var tool = load("res://tools/find_window_bars.gd")
	for key: String in ["lhb_sl", "icf_sl", "ir_chn_tc"]:
		var rows: Array = Data.WINDOWS[key]
		var model: Node3D = (load("res://assets/models/ported/%s.glb" % key) as PackedScene).instantiate()
		var found: Array = tool.windows_of(model, tool.side_of(key)); model.free()
		if found.size() != rows.size(): return "%s: %d windows in the model, %d in the data: run tools/find_window_bars.gd" % [key, found.size(), rows.size()]
	return true

func test_every_window_has_a_sill_under_its_bars():
	for key: String in Data.WINDOWS:
		for w: Array in Data.WINDOWS[key]:
			for e: Array in w[6]:
				if e[1] <= w[3] or e[1] - w[3] > 1.2: return "%s: a bar at %.2f over a sill at %.2f" % [key, e[1], w[3]]
				if signf(e[0]) != float(w[0]): return "%s: a bar on the wrong side" % key
			if w[2] - w[1] < .3 or w[2] - w[1] > 1.6: return "%s: a window %.2f long" % [key, w[2] - w[1]]
	var without: Array = load("res://tools/find_window_bars.gd").WITHOUT
	for key: String in preload("res://sim/stock/ported_stock.gd").WIDE_HALF:
		if key in without:
			if Bars.has(key): return "%s is to have none" % key
		elif not Bars.has(key): return "%s has none: run tools/find_window_bars.gd" % key
	for key: String in ["wap7", "lhb_3a", "icf_3a"]:
		if Bars.has(key): return "%s has no open windows" % key
	return true

func test_only_windows_near_the_eye_have_drops():
	var rows: Array = Data.WINDOWS["lhb_sl"]
	var edges := Bars.edges_near(rows, Vector3(1.1, 2.5, 0.0))
	if edges.is_empty() or edges.size() > Bars.MOST: return "%d edges" % edges.size()
	for e: Array in edges:
		if e[0].z + e[1].r < -Bars.NEAR - .01 or e[0].z > Bars.NEAR + .01 or e[0].x < 0.0: return "an edge at %s" % e[0]
		if e[1].r > Bars.PLACES * Bars.PLACE + .001 and e[1].a < .5: return "an edge longer than its row of drops"
	return true

func test_drops_hang_longer_as_the_rain_stops_and_slide_little():
	var heavy: float = Bars.life_rate(1.0, 0.0, 1.0); var fast: float = Bars.life_rate(1.0, 1.0, 1.0); var after: float = Bars.life_rate(0.0, 0.0, .5)
	if not (after > 0.0 and after < heavy and heavy < fast): return "lives a second %s" % [[after, heavy, fast]]
	if Bars.life_rate(0.0, 0.0, 0.0) != 0.0: return "dry bars drip"
	if signf(Bars.slide(22.0, 0.0, 1.0)) != 1.0 or signf(Bars.slide(5.0, -1.0, 1.0)) != -1.0: return "the wind pushes back, braking forwards"
	return absf(Bars.slide(45.0, 1.5, -1.0)) <= .035 and Bars.push(0.0) == 0.0

func test_drops_are_only_there_while_it_is_wet():
	var root := Node3D.new(); var bars := Bars.new(); var water := WindowRain.Flow.new()
	bars.put(root, "lhb_3a", false)
	if root.get_child_count() > 0: return "a sealed coach has bars"
	bars.put(root, "lhb_sl", false)
	water.step(1.0, .75, 0.0, 1.0)
	var was := -1.0
	for i in 240:
		bars.update(1.0 / 60.0, Vector3(1.0, 2.3, .01 * i), water, 1.0, 20.0 * float(i) / 240.0, 1.0, .4)
		if was >= 0.0 and fposmod(bars._drips - was, Bars.WRAP) > .02: root.free(); return "the drops jump"
		was = bars._drips
	var shown: int = bars._drops.multimesh.visible_instance_count
	bars.drop(); root.free()
	return true if shown > 20 else "only %d edges drip" % shown
