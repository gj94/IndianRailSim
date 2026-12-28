extends SceneTree
## Chooses the arrival the benchmark rides (game/performance_benchmark.gd ARRIVAL) on the installed
## day and writes it on the day's card (starts/day.json, `benchmark`): after a day is made again
## nothing has to be edited by hand. It looks for candidates as tools/find_benchmark_arrival.gd does and
## follows the best in, one after another, until one runs straight in to a station with trains standing
## there, by the measure of tests/test_benchmark_arrival.gd with something to spare.
##   <godot> --headless --path . --script res://tools/choose_benchmark_arrival.gd [-- --try=12 --dry-run --station=<name>]
## One run in takes about half a minute, looking for candidates about five (every fourth state of the
## day; --every=1 looks at all of them, 20 minutes). --dry-run chooses and writes nothing; --if-missing does nothing
## on a day whose card names one already.
const Times := preload("res://persistence/railway_times.gd")
const Clock := preload("res://sim/world_clock.gd")
const Days := preload("res://persistence/operating_days.gd")
const Find := preload("res://tools/find_benchmark_arrival.gd")
const Follow := preload("res://tools/follow_benchmark_arrival.gd")
const RUN_IN_SECONDS := 400.0

func _init() -> void:
	var tries := 12; var write := true; var station := ""; var every := 4
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--try="): tries = int(arg.get_slice("=", 1))
		if arg.begins_with("--every="): every = maxi(1, int(arg.get_slice("=", 1)))
		if arg.begins_with("--station="): station = arg.get_slice("=", 1)
		if arg == "--dry-run": write = false
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var day := Days.definition("round_the_clock")
	var card := Days.card(day.starts)
	if card.is_empty() and write:
		printerr("This day has no card (%s): install it with tools/install-day.mjs first." % day.starts.path_join(Days.CARD)); quit(1); return
	if "--if-missing" in OS.get_cmdline_user_args() and card.has("benchmark"):
		print("CHOSEN already: ", card.benchmark); quit(0); return
	var catalogue := Times.catalogue()
	if not catalogue.ok: printerr("no catalogue: ", catalogue.reason); quit(1); return
	# A state takes about ten seconds to load, so only every --every'th is looked at.
	var looked := []
	for i in range(0, catalogue.data.states.size(), every): looked.append(catalogue.data.states[i])
	var found := Find.candidates(looked, Clock.parse_time("07:00"), Clock.parse_time("17:30"), 2000.0, 4800.0)
	if not station.is_empty(): found = found.filter(func(c): return c.station == station)
	print("%d candidates by day; following the best %d" % [found.size(), mini(tries, found.size())])
	for c: Dictionary in found.slice(0, tries):
		var clock: String = str(c.clock).substr(0, 5)
		var went := Follow.probe(catalogue.data.states, clock, c.service)
		if went.is_empty() or went.seconds < 0.0 or went.seconds > RUN_IN_SECONDS or went.held > 0.0 or went.standing < 2: continue
		card.benchmark = {clock = clock, service = str(c.service), station = str(c.station)}
		print("CHOSEN %s: in after %.0f s with %d trains standing" % [card.benchmark, went.seconds, went.standing])
		if write:
			var file := FileAccess.open(day.starts.path_join(Days.CARD), FileAccess.WRITE)
			file.store_string(JSON.stringify(card, " ", false) + "\n"); file.close()
		quit(0); return
	printerr("None of them runs straight in: raise --try."); quit(1)
