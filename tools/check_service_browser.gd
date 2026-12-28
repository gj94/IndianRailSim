extends SceneTree
## The service browser and Explore's words with a day that is not made yet: rows worked out from the
## pack, put into the real browser (headless), and asked what a player would. Times each step and says
## which titles do not fit the list at 1280 x 720.
##   <godot> --headless --path . --script res://tools/check_service_browser.gd -- --pack=res://art/timetables/kerala-round-the-clock.json
const Pack := preload("res://sim/service_pack.gd")
const Briefing := preload("res://persistence/service_briefing.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok: failures += 1
	print("%s %s" % ["ok  " if ok else "FAIL", label])

func timed(label: String, limit_ms: float, action: Callable) -> void:
	var began := Time.get_ticks_usec()
	action.call()
	var ms := (Time.get_ticks_usec() - began) / 1000.0
	check(ms <= limit_ms, "%s: %.0f ms (limit %.0f)" % [label, ms, limit_ms])

func run() -> void:
	var path := "res://art/timetables/kerala-round-the-clock.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="): path = a.get_slice("=", 1)
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var built := Pack.build(JSON.parse_string(FileAccess.get_file_as_string(path)))
	if not built.ok: printerr(built.reason); quit(1); return
	var w: RailWorld = built.world
	var rows := []
	for t: Train in w.trains.values():
		var row := Briefing.describe(w, t)
		if row.is_empty(): check(false, t.id + ": its way cannot be measured"); continue
		row.merge({id = t.id, name = t.service_name, origin = t.timetable.stops[0].name, destination = t.timetable.stops[-1].name, stock = t.stock_kind.trim_prefix("ported:"),
			departure = t.timetable.departure, start_clock = t.timetable.departure - 60.0, duration = t.timetable.planned_arrival(t.timetable.stops.size() - 1) - t.timetable.departure,
			stops = t.timetable.stops.size(), cars = Stock.formation(t.stock_kind.trim_prefix("ported:"), t.rake_profile).size(), file = t.id + ".bin", traffic = 0, overtakes = 0, overtaken = 0})
		rows.append(row)
	check(rows.size() == w.trains.size(), "%d services described" % rows.size())
	root.size = Vector2i(1280, 720)
	var page := preload("res://game/launch.gd").new()
	page.store = preload("res://persistence/save_store.gd").new("res://.local/browser-check/saves")
	page.browser_preferences = "user://browser-check-%d.cfg" % OS.get_process_id()
	root.add_child(page)
	for i in 3: await process_frame
	page.services = rows; page.traffic_data = {}; page.facts = {}; page._update_sorts()
	page.show_browser(); page.period = 0; page.search.text = ""; page.library.stock = ""; page.library.through_only = false; page.library.favourites_only = false
	timed("the whole list", 250.0, page.refresh)
	check(page.shown.size() == rows.size(), "all %d services are listed" % page.shown.size())
	for i in 3: await process_frame
	var font: Font = page.roster.get_theme_font("font"); var size: int = page.roster.get_theme_font_size("font_size")
	var wide := []; var widest := 0.0
	for i in page.roster.item_count:
		var width := font.get_string_size(page.roster.get_item_text(i), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		widest = maxf(widest, width)
		if width > page.roster.size.x - 24.0: wide.append(page.roster.get_item_text(i))
	check(wide.is_empty(), "%d titles wider than the list (%.0f px; the widest is %.0f): %s" % [wide.size(), page.roster.size.x, widest, "; ".join(wide.slice(0, 4))])
	# Every station with a call, by its name; and every service by its number.
	var called := {}
	for row in rows:
		for c in row.calls:
			if not c.has("boundary"): called[c.name] = int(called.get(c.name, 0)) + 1
	var lost := []
	for name: String in called:
		var found: int = rows.filter(func(r): return page.library.accepts(r, "round_the_clock", name)).size()
		if found == 0: lost.append(name)
	check(lost.is_empty(), "%d stations found by name %s" % [called.size(), lost])
	page.search.text = "madurai tirunelveli"
	timed("a search", 250.0, page.refresh)
	check(page.shown.size() > 0, "%d services between Madurai and Tirunelveli" % page.shown.size())
	page.search.text = ""
	for period in 5:
		page.period = period; page.refresh()
		print("     %s: %d" % [page.FILTERS[period], page.shown.size()])
	page.period = 0
	for mode in 4: page.sort_mode = mode; timed("sorted by %s" % page.SORTS[mode], 250.0, page.refresh)
	page.sort_mode = 0; page.library.through_only = true; page.refresh()
	print("     Full route: %d" % page.shown.size())
	page.library.through_only = false; page.refresh()
	# The longest journeys: every call listed, a day turned over said so.
	var most: Dictionary = rows.reduce(func(a, b): return a if a.calls.size() >= b.calls.size() else b)
	var longest: Dictionary = rows.reduce(func(a, b): return a if a.duration >= b.duration else b)
	for row in [most, longest]:
		timed("%s chosen (%d calls, %.1f h)" % [row.id, row.calls.size(), row.duration / 3600.0], 120.0, func(): page._select(page.shown.find(row)))
		check(page.calls_grid.get_child_count() == 3 * (row.calls.size() + 1), "all its calls are there")
	for i in 2: await process_frame
	print("     %s" % page.description.text.replace("\n", " / "))
	var names := {}
	for row in rows: names[row.name] = names.get(row.name, []) + [row.id]
	var most_alike: String = names.keys().reduce(func(a, b): return a if names[a].size() >= names[b].size() else b)
	print("     Names: %d, most used by %d: %s" % [names.size(), names[most_alike].size(), most_alike])
	print("     Unnamed rakes: %s" % [rows.map(func(r): return r.stock).filter(func(s): return not page.STOCK.has(s))])
	print("     The railway in words: ", preload("res://game/map_words.gd").way(w))
	print("BROWSER %d failures" % failures)
	page.queue_free(); await process_frame
	quit(1 if failures else 0)
