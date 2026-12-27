extends SceneTree
## Pictures of the pages chaos has a part in (docs/chaos-screens.md), without a journey: the row on
## "The weather for your journey" at every level and in every state, and the journey report.
##   $env:APPDATA=<a scratch folder>
##   <godot> --path . --resolution 1600x900 --script res://tools/capture_chaos_screens.gd -- --out=<folder> [--service=K1] [--only=<part of a name>]
const Chaos := preload("res://game/disruption_chaos.gd")
const Choice := preload("res://game/disruption_choice.gd")
var out := ""
var only := ""

func _initialize() -> void: call_deferred("run")

func _arg(name: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--" + name + "="): return argument.trim_prefix("--" + name + "=")
	return fallback

func shot(label: String) -> void:
	if not only.is_empty() and not only in label: return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.save_png(out.path_join(label + ".png"))
	print("saved ", label, " ", picture.get_size())

func run() -> void:
	out = _arg("out", ProjectSettings.globalize_path("res://.local/chaos-screens")); only = _arg("only", "")
	DirAccess.make_dir_recursive_absolute(out)
	Chaos.remember("off"); Choice.remember("none")
	var browser: Control = load("res://game/launch.tscn").instantiate(); root.add_child(browser); current_scene = browser
	for i in 60: await process_frame
	browser.show_browser()
	var id := _arg("service", "K1")
	for row: Dictionary in browser.services:
		if row.id == id: browser.selected = row
	browser.start_selected(false)
	var page = browser.weather_prompt
	for i in 400:
		await process_frame
		if page._shown_serial == page._serial and page._paint_cursor < 0 and not page.stops.is_empty(): break
	await shot("page-off-first-time")
	page.switch_section(-1); await shot("page-reached-by-LB")
	for level in ["light", "steady", "full"]: page.navigate(Vector2i.RIGHT); await shot("page-" + level)
	page.navigate(Vector2i.UP); await shot("page-full-weather-in-hand")
	page.switch_section(); await shot("page-full-sliders-in-hand")
	Choice.remember("few"); page.choose_chaos("off"); await shot("page-off-few")
	page.choose_chaos("steady"); await shot("page-steady-few")
	Choice.remember("none")
	browser._close_weather()
	page.chaos_level = ""; browser.weather_page.show(); page.open(browser.selected, false, "clear")
	for i in 200: await process_frame
	await shot("page-where-it-is-not-asked")
	root.remove_child(browser); browser.free()

	var book: Script = load("res://game/journey_pages.gd")
	var sheet = book.new(); root.add_child(sheet)
	load("res://sim/layouts/kerala_coast.gd").todays_railway() # the built-in traffic is made for this one
	var d = load("res://tests/journey_drive.gd").new(5)
	d.begin(); d.run(1500.0)
	var report: Dictionary = d.report()
	var works := {kind = "chaos_works", asked = 20, fastest = 22, whistled = true, clear = 100.0, moved = 12.0}
	report.troubles = [
		{run = 1, title = "Line blocked by track work", where = "between Ochira and Kayamkulam", clock = 29900.0, ended = 31100.0, stood = 540.0, cost = 660.0, own = false, did = [], how = "The line is open again.", handled = works},
		{run = 2, title = "Cattle on the line", where = "near Kollam", clock = 33000.0, ended = 33900.0, stood = 40.0, cost = 130.0, own = false, did = [], how = "The line is clear.", handled = {kind = "chaos_cattle", asked = 30, fastest = 47, whistled = false, clear = 100.0, moved = 3.0}}]
	report.chaos = {level = "full", planned = 4, came = 3, dropped = 1, events = [
		{run = 1, kind = "chaos_works", title = "Line blocked by track work", where = "between Ochira and Kayamkulam", began = 29700.0, ended = 31100.0, held = ["K1", "L035", "S038", "M060"], early = false},
		{run = 2, kind = "chaos_cattle", title = "Cattle on the line", where = "near Kollam", began = 32900.0, ended = 33900.0, held = ["K1"], early = false},
		{run = 3, kind = "chaos_signal", title = "Signal failure", where = "at Varkala", began = 35200.0, ended = 36100.0, held = ["V002"], early = false}]}
	sheet.show_report(report, [["Carry on", "report:resume"], ["Logbook", "report:logbook"], ["Pause menu", "report:pause"]])
	await shot("report-full")
	sheet.scroll(400); await shot("report-full-scrolled")
	quit()
