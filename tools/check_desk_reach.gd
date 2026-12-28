extends SceneTree
## Can the dispatcher's desk reach and name everything on the shipped map? The real desk, headless, at
## 1280 x 720 and with a pack's services: every station in its picker, found by its name and named when
## chosen, every signal there to be pressed when gone to, in both views; and which principal stations
## go unnamed as one looks along each line at wider scales.
##   <godot> --headless --path . --script res://tools/check_desk_reach.gd [-- --pack=res://art/timetables/kerala-round-the-clock.json] [--quick]
## Five minutes; --quick leaves the 3,300 signals out.
const Pack := preload("res://sim/service_pack.gd")
const Desk := preload("res://game/dispatch_desk.gd")
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok: failures += 1
	print("%s %s" % ["ok  " if ok else "FAIL", label])

func hit(map: Control, key: String) -> bool: return map._hits.any(func(h): return h.key == key)

## The map redrawn as it stands.
func drawn(map: Control) -> void:
	map._hits.clear(); map.queue_redraw()
	await process_frame
	await process_frame

func run() -> void:
	var path := "res://art/timetables/kerala-round-the-clock.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="): path = a.get_slice("=", 1)
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var built := Pack.build(JSON.parse_string(FileAccess.get_file_as_string(path)))
	if not built.ok: printerr(built.reason); quit(1); return
	var w: RailWorld = built.world
	root.size = Vector2i(1280, 720)
	var desk = Desk.new(); root.add_child(desk)
	var began := Time.get_ticks_msec()
	desk.setup(w); desk.set_open(true)
	for i in 3: await process_frame
	print("     the desk opened in %d ms with %d services in its roster" % [Time.get_ticks_msec() - began, desk._roster.size()])
	desk.process_mode = Node.PROCESS_MODE_DISABLED
	var map: Control = desk._map
	print("     the map is %s on the page" % map.size)
	check(desk._station_picker.item_count == w.stations.size() + 1, "every one of %d stations is in the picker" % w.stations.size())
	var unfound := []
	for st: Dictionary in w.stations:
		desk._search.text = st.name; desk._populate_stations()
		if desk._station_picker.item_count < 2: unfound.append(st.name)
	desk._search.text = ""; desk._populate_stations()
	check(unfound.is_empty(), "each is found by its name %s" % [unfound])
	for plan in [true, false]:
		var view := "map" if plan else "track diagram"
		map.set_geographic(plan)
		var unnamed := []; var slowest := 0.0
		for i in w.stations.size():
			map.focus_station(i)
			var at := Time.get_ticks_usec()
			await drawn(map)
			slowest = maxf(slowest, (Time.get_ticks_usec() - at) / 1000.0)
			if not hit(map, "station:%d" % i): unnamed.append(w.stations[i].code)
		check(unnamed.is_empty(), "%s: each station is named when chosen %s; slowest redraw %.0f ms" % [view, unnamed, slowest])
		var lost := []
		for sid: String in ([] if "--quick" in OS.get_cmdline_user_args() else w.signals.keys()):
			map.focus_signal(sid)
			await drawn(map)
			if not hit(map, "signal:" + sid): lost.append(sid)
		if "--quick" in OS.get_cmdline_user_args(): print("     %s: signals not looked at" % view)
		else: check(lost.is_empty(), "%s: each of %d signals can be pressed when gone to; not: %s" % [view, w.signals.size(), lost.slice(0, 20)])
		for span: float in [12000.0, 40000.0, 90000.0]:
			var quiet := []
			for i in w.stations.size():
				var st: Dictionary = w.stations[i]
				if span > 18000.0 and not st.get("major", true): continue
				map.focus_station(i); map.focus_index = -1; map.span = span
				await drawn(map)
				if not hit(map, "station:%d" % i): quiet.append(st.code)
			print("     %s at %.0f km across, unnamed in the middle of the view: %s" % [view, span / 1000.0, quiet])
		map.focus_station(-1)
		await drawn(map)
		var named := []
		for i in w.stations.size():
			if hit(map, "station:%d" % i): named.append(w.stations[i].code)
		var missing: Array = map.KEY_STATIONS.filter(func(c): return c not in named)
		check(missing.is_empty(), "%s: the whole railway (%.0f km across) names %s; not %s" % [view, map.span / 1000.0, named, missing])
	print("DESK %d failures" % failures)
	desk.queue_free(); await process_frame
	quit(1 if failures else 0)
