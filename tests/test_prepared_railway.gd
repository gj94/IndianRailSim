extends RefCounted
## The prepared railway (sim/prepared_railway.gd) is the railway the map lays out: field by
## field, order included, and a service started on either runs the same.
# They read the installed day, which was recorded with the line into Chennai (tests/run_tests.gd).
const NEEDS_THE_LINE := ["test_a_service_runs_the_same_on_the_prepared_railway"]
const Railway := preload("res://sim/prepared_railway.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Times := preload("res://persistence/railway_times.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
## Lists of the signals themselves, made again on the first question. Nothing else may be
## excused; the run below shows whether these may.
const REMADE := ["_automatic_dicts_cache", "_automatic_dicts_of", "_automatic_dicts_key", "_station_move_signals_cache",
	"_automatic_sections_cache", "_dispatcher", "graph"]

func test_prepared_railway_is_the_laid_out_one() -> Variant:
	Kerala.todays_railway(false)
	var parts := Railway.parts_of(Kerala.lay_out(true))
	var file := "user://prepared-railway-test.bin"
	Railway.write(file, ["a", "b"], parts)
	if not Railway.read(file, "c").is_empty(): return "a copy of another railway was taken"
	var got := Railway.of(Railway.read(file, "b"))
	DirAccess.remove_absolute(file)
	if got == null: return "the copy could not be read back"
	var made := Kerala.lay_out(true)
	for p: Dictionary in made.get_property_list():
		if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE or p.name in REMADE: continue
		var a = made.get(p.name); var b = got.get(p.name)
		if typeof(a) == TYPE_OBJECT: continue
		if var_to_bytes(a) != var_to_bytes(b): return "field %s differs" % p.name
	for name: String in Railway.GRAPH:
		if var_to_bytes(made.graph.get(name)) != var_to_bytes(got.graph.get(name)): return "graph %s differs" % name
	if Snapshot.kept_signature(got) != Snapshot.signature(made): return "signature"
	return true

func test_a_service_runs_the_same_on_the_prepared_railway() -> Variant:
	Kerala.todays_railway(false)
	if not FileAccess.file_exists(Railway.FILE): return true # none made here: the game lays it out
	# 06:00: trains and routes on the single lines south of Thiruvananthapuram.
	var folder := "res://data/timetables/round_the_clock/times"
	var row: Dictionary = Times.catalogue(folder).data.states.filter(func(r): return r.id == "T021600")[0]
	var worlds := []
	for off: bool in [false, true]:
		var was := Railway.off
		Railway.off = off
		var got := Times.load_state(row, folder)
		Railway.off = was
		if not got.ok: return got.reason
		var w: RailWorld = got.world
		if off and w.has_meta(Railway.META): return "asked for the laid-out railway"
		w.simulation_workers = 0; w.dispatcher().predictive.asynchronous = false
		if not off: preload("res://game/simulation_warmup.gd").warm(w)
		worlds.append(w)
		for sig: Dictionary in w._station_move_signals():
			if not is_same(sig, w.signals[sig.id]): return "after a restore the depots' signals are the old railway's"
	for i in 900:
		for w: RailWorld in worlds: w.step(1.0 / 30.0)
		if i % 90 == 14 and var_to_bytes(Snapshot.capture(worlds[0])) != var_to_bytes(Snapshot.capture(worlds[1])):
			return "the two railways differ after %d steps" % (i + 1)
	return true
