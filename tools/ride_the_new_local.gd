extends SceneTree
## The game on the railway into Chennai with a few made-up trains, among them the Chennai suburban EMU, to look at and to drive
## (docs/chennai/main-pc-chennai.md). No timetable has the line yet, and the recorded day belongs to the railway without it: this
## opens the journey itself, past the menu, and it stands paused as every journey does at first.
##   <godot> --path . --resolution 1600x900 --script res://tools/ride_the_new_local.gd [-- options]
##   --from=MSB --to=CGL   where the player's train goes (codes in LINE, either way)
##   --stock=emu_chn       the player's train: any of sim/stock/ported_stock.gd CHOICES
##   --time=08:00          its departure; two minutes before it the picture comes up
##   --ai                  the AI drives (X takes over); without it you drive
##   --alone               no other trains
##   --check=<seconds>     for a run without a window: lets the AI drive, says after so many seconds of railway time where the train is, and ends
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Services := preload("res://sim/trial_services.gd")
const Clock := preload("res://sim/world_clock.gd")
const Starts := preload("res://persistence/service_starts.gd")
const Days := preload("res://persistence/operating_days.gd")
const LINE := ["CGL", "PWU", "SKL", "MMNK", "CTM", "POTI", "GI", "UPM", "VDR", "PRGL", "TBM", "TBMS", "CMP", "PV", "TLM", "MN", "PZA", "STM", "GDY", "SP", "XMBM", "MKK", "NBK", "MSC", "XMS",
	"MPK", "MSF", "MSB"]
const KMH := 40.0   # Beach - Tambaram and Tambaram - Chengalpattu are booked an hour each
var _ends := 0
var _train := ""

func option(name: String, standard: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name): return arg.get_slice("=", 1)
	return standard

func _initialize() -> void: go.call_deferred()

func go() -> void:
	Kerala.todays_railway(false); Kerala.chennai_line = true
	var w: RailWorld = Kerala.build(true); w.trains.clear()
	var line := LINE
	var a := line.find(option("from", "MSB")); var b := line.find(option("to", "CGL"))
	if a < 0 or b < 0 or a == b: print("RIDE from and to must be two of ", " ".join(line)); quit(1); return
	var at := Clock.parse_time(option("time", "08:00")); var stock := option("stock", "emu_chn")
	w.clock_start = at - 120.0
	_put(w, "MY001", stock, line, a, b, at)
	if not w.trains.has("MY001"): print("RIDE no way from %s to %s for %s" % [line[a], line[b], stock]); quit(1); return
	if "--alone" not in OS.get_cmdline_user_args():
		var last := line.size() - 1; var tambaram := line.find("TBM")
		for i in 3:
			_put(w, "LU%d" % i, "emu_chn", line, 0, last, at + 300.0 + i * 1200.0)
			_put(w, "LD%d" % i, "emu_chn", line, last, 0, at + 420.0 + i * 1200.0)
			_put(w, "LT%d" % i, "emu_chn", line, tambaram, last, at + 700.0 + i * 1200.0)
	var t: Train = w.trains["MY001"]
	t.lifecycle = "active"; t.status = "Preparing for booked departure"; t.dispatch_priority = 60
	Starts.select(w, t.id)
	if "--ai" in OS.get_cmdline_user_args(): t.automatic = true
	Days.stage_start(self, {ok = true, world = w, service = t.id, timetable_id = "round_the_clock", session = {}, passenger_start = false})
	print("RIDE %s from %s to %s at %s, %d trains" % [stock, line[a], line[b], Clock.format_time(at), w.trains.size()])
	_train = t.id; _ends = int(option("check", "0"))
	change_scene_to_file("res://game/main.tscn")
	if _ends > 0: _watch.call_deferred()

func _put(w: RailWorld, id: String, stock: String, line: Array, a: int, b: int, at: float) -> void:
	var codes := line.slice(mini(a, b), maxi(a, b) + 1); var dir := 1 if b > a else -1
	if dir < 0: codes.reverse()
	var t := Services.service(w, id, stock, codes.map(func(c): return [c, dir]), Clock.format_time(at), KMH, true)
	if t == null: print("RIDE not booked: ", id); return
	for k in range(1, t.timetable.stops.size() - 1): t.timetable.stops[k].dwell_minutes = .5
	t.dispatch_priority = 40
	t.journey = {origin = t.timetable.stops[0].name, destination = t.timetable.stops[-1].name, category = "local"}

func _watch() -> void:
	while current_scene == null or current_scene.get("wv") == null or current_scene.wv.loading: await process_frame
	var game = current_scene
	var t: Train = game.world.trains[_train]; t.automatic = true
	var till: float = game.world.clock_seconds() + _ends; var began := Time.get_ticks_msec()
	game._set_paused(false)
	while game.world.clock_seconds() < till and Time.get_ticks_msec() - began < 900000: await process_frame
	print("RIDE after %d s: %s, %s at %.0f km/h on %s, stop %d, %d trains, %d views, events %s" % [_ends, game.world.clock_text(), t.status, t.speed * 3.6, t.path[0].edge, t.timetable.index, game.world.active_trains().size(), game.train_views.size(), game.world.events.map(func(e): return e.kind)])
	quit()
