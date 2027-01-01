extends SceneTree
## Where to look at the brake sparks and pantograph arcs (docs/night-effects.md): in the
## installed day's five-minute states, trains about to brake into a call (ICF rakes: sparks;
## LHB rakes: none, the control) and electric trains running through Ernakulam Junction's
## points (arcs). Read only: it loads states and, with --step, runs one on in memory.
##   <godot> --headless --path . --script res://tools/find_night_effects.gd [-- --from=19:00 --to=D2-05:30
##        --near=700 --far=2600 --station=ERS --step=<minutes>]
## Times: HH:MM, or D2-HH:MM for the second morning. --service=<id>: also where that train is
## (its path's edges and its next call's road), for a trackside view (--dev-view=track:<edge>:<m>).
## --step=<minutes>: also runs the first state on and prints how hard the AI brakes, per
## coach family (the brake handle while a train slows above 2 m/s): calibrates the sparks.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

func _time(text: String) -> float:
	if text.begins_with("D2-"): return Clock.parse_time(text.trim_prefix("D2-")) + Clock.DAY
	return Clock.parse_time(text)

func _initialize() -> void:
	var from := _time("19:00"); var to := _time("D2-05:30")
	var near := 700.0; var far := 2600.0; var code := "ERS"; var step := 0.0; var service := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="): from = _time(arg.get_slice("=", 1))
		if arg.begins_with("--to="): to = _time(arg.get_slice("=", 1))
		if arg.begins_with("--near="): near = float(arg.get_slice("=", 1))
		if arg.begins_with("--far="): far = float(arg.get_slice("=", 1))
		if arg.begins_with("--station="): code = arg.get_slice("=", 1)
		if arg.begins_with("--step="): step = float(arg.get_slice("=", 1))
		if arg.begins_with("--service="): service = arg.get_slice("=", 1)
	var catalogue := Times.catalogue()
	if not catalogue.ok:
		printerr("no catalogue: ", catalogue.reason); quit(1); return
	var stepped := false
	for row: Dictionary in catalogue.data.states:
		if row.clock < from or row.clock > to: continue
		var loaded := Times.load_state(row)
		if not loaded.ok: continue
		var w: RailWorld = loaded.world
		var hub := Vector3.INF
		for st: Dictionary in w.stations:
			if str(st.get("code", "")) == code: hub = st.origin
		for t: Train in Times.available(w):
			if t.path.is_empty(): continue
			if t.id == service:
				var tt0 = t.timetable
				var next: Dictionary = tt0.stops[mini(tt0.index + (1 if tt0.at_stop else 0), tt0.stops.size() - 1)] if tt0 != null else {}
				print("TRAIN %s %s head %s @ %.0f m (dir %d), path %s; next call %s on %s @ %.0f m" % [Clock.stamp(w.clock_seconds()), t.id, t.path[0].edge, t.head_s, int(t.path[0].dir), t.path.map(func(p): return p.edge), next.get("name", "?"), next.get("block", "?"), float(next.get("s", 0.0))])
			var choice := t.stock_kind.trim_prefix("ported:")
			var family := Stock.base(choice)
			var head: Vector3 = w.graph.position(t.path[0].edge, t.head_s)
			var electric := _electric(choice)
			if electric and hub != Vector3.INF and t.speed > 3.0 and head.distance_to(hub) < 1800.0:
				print("ARC   %s  %-5s %-10s %5.0f m from %s  %3.0f km/h  %s" % [Clock.stamp(w.clock_seconds()), t.id, choice, head.distance_to(hub), code, t.speed * 3.6, t.service_name.left(34)])
			if t.speed < 12.0 or t.timetable == null: continue
			var tt = t.timetable
			var call := -1
			for i in range(tt.index + (1 if tt.at_stop else 0), tt.stops.size()):
				if not tt.stops[i].has("boundary"): call = i; break
			if call < 0 or not tt.stops[call].has("block"): continue
			var stop: Dictionary = tt.stops[call]
			var to_go := head.distance_to(w.graph.position(stop.block, float(stop.s)))
			if to_go < near or to_go > far: continue
			var kind := "SPARK" if _sparks(choice) else ("NONE " if family in ["lhb"] or Stock.IR_RAKES.has(choice) or choice.begins_with("vb") else "")
			if kind.is_empty(): continue
			print("%s %s  %-5s %-10s -> %-26s %5.0f m  %3.0f km/h  %s" % [kind, Clock.stamp(w.clock_seconds()), t.id, choice, str(stop.name).left(26), to_go, t.speed * 3.6, t.service_name.left(34)])
		if step > 0.0 and not stepped:
			stepped = true
			_calibrate(w, step)
	quit(0)

static func _electric(choice: String) -> bool:
	var formation := Stock.formation(choice)
	for entry: Dictionary in formation:
		if str(entry.model) in ["wap7", "wag9", "wag12b_a", "wag12b_b", "ir_wap4", "ir_wap5", "ab2_wap5", "vb_tc_cc", "vb_tc_ec", "ir_emu_dmc", "ir_chn_dmc", "ir_memu_dmc"]: return true
	return false

static func _sparks(choice: String) -> bool:
	var formation := Stock.formation(choice)
	for entry: Dictionary in formation:
		if str(entry.model).begins_with("icf_"): return true
	return false

## Runs the state on for `minutes` and prints, per family, how far the AI pulls the brake
## handle while a train slows above 2 m/s (seconds spent in each tenth of the handle).
func _calibrate(w: RailWorld, minutes: float) -> void:
	var dt := .2
	var hist := {}
	var fast := {}
	for i in int(minutes * 60.0 / dt):
		w.step(dt)
		for t: Train in w.active_trains():
			if t.speed < 2.0: continue
			var demand := 1.0 if t.emergency else maxf(-t.controller, 0.0)
			if demand <= 0.0: continue
			var family := Stock.base(t.stock_kind.trim_prefix("ported:"))
			if not hist.has(family):
				var bins := PackedFloat64Array(); bins.resize(10); hist[family] = bins
				var by_speed := PackedFloat64Array(); by_speed.resize(10); fast[family] = by_speed
			var bins: PackedFloat64Array = hist[family]
			var k := mini(9, int(demand * 10.0))
			bins[k] += dt
			hist[family] = bins
			var by_speed: PackedFloat64Array = fast[family]
			by_speed[k] = maxf(by_speed[k], t.speed * 3.6)
			fast[family] = by_speed
	print("BRAKE handle while slowing above 2 m/s, %.0f min from %s (seconds in each tenth of the handle; top speed seen)" % [minutes, Clock.stamp(w.clock_seconds() - minutes * 60.0)])
	for family in hist:
		var bins: PackedFloat64Array = hist[family]
		var by_speed: PackedFloat64Array = fast[family]
		var text := ""
		for k in 10: text += " %.1f-%.1f:%5.0fs/%3.0f" % [k * .1, k * .1 + .1, bins[k], by_speed[k]]
		print("BRAKE %-10s%s" % [family, text])
