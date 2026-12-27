extends RefCounted
## Chaos and saves (docs/chaos-core.md): every kind saved in every phase goes on exactly as if it had not been; damaged saves are refused
## with a reason; older ones load.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Chaos := preload("res://disruptions/chaos.gd")
const Registry := preload("res://disruptions/registry.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 5): w.step(.2)

func test_works_saved_in_every_phase(): return _saved(Trial.small_line, "chaos_works")
func test_a_tree_saved_in_every_phase(): return _saved(Trial.small_line, "chaos_tree")
func test_rocks_saved_in_every_phase(): return _saved(Trial.small_line, "chaos_rockfall")
func test_water_saved_in_every_phase(): return _saved(Trial.small_line, "chaos_flood")
func test_a_signal_saved_in_every_phase(): return _saved(Trial.small_line, "chaos_signal")
func test_points_saved_in_every_phase(): return _saved(Trial.small_line, "chaos_points")
func test_cattle_saved_in_every_phase(): return _saved(Trial.small_line, "chaos_cattle")

## One run to its end; a save shortly after each change of stage, and in the middle of nothing before; each of them loaded and run
## to the same moment: the same railway to the last bit, and the same rows to be seen just after loading.
func _saved(build: Callable, kind: String):
	var w: RailWorld = build.call()
	Trial.steady(w)
	_run(w, 60)
	var first: String = w.active_trains()[0].id
	var chosen := Disruptions.choose(w, {mode = "chaos", level = "full", service = first, seed = 5, empty = true})
	if not chosen.ok: return chosen.reason
	var put: Dictionary = w.disruptions.chaos.put(kind, first, 600.0)
	if not put.ok: return put.reason
	var saves := []; var stage := ""; var since := 0; var length := 2700
	for second in length:
		_run(w, 1)
		var rows: Array = w.disruptions.chaos.scenes()
		var now: String = rows[0].stage if not rows.is_empty() else "gone"
		if now != stage: stage = now; since = second
		if second == 0 or (second == since + 47 and saves.size() < 8): saves.append([second, stage, var_to_bytes(Snapshot.capture(w)), var_to_str(rows)])
	var wanted := Trial.world_hash(w)
	for save: Array in saves:
		var loaded := Snapshot.restore(bytes_to_var(save[2]))
		if not loaded.ok: return "saved in %s: %s" % [save[1], loaded.reason]
		var v: RailWorld = loaded.world
		Trial.steady(v)
		if var_to_str(v.disruptions.chaos.scenes()) != save[3]: return "loaded in %s it looks different:\n%s\n%s" % [save[1], save[3], var_to_str(v.disruptions.chaos.scenes())]
		_run(v, length - 1 - save[0])
		if Trial.world_hash(v) != wanted: return "saved in %s after %d s it ends differently" % [save[1], save[0]]
	return true if saves.size() >= 3 else "only %d saves" % saves.size()

## The plan of a service, saved before the first of it has begun.
func test_a_plan_saved_before_it_begins():
	var w := Trial.small_line()
	Trial.steady(w)
	var chosen := {}
	for seed_value in 20:
		chosen = Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = seed_value})
		if not chosen.ok: return chosen.reason
		if w.disruptions.chaos.events.any(func(e): return e.state == "waiting"): break
	if not w.disruptions.chaos.events.any(func(e): return e.state == "waiting"): return "nothing was planned in twenty tries"
	_run(w, 20)
	var bytes := var_to_bytes(Snapshot.capture(w))
	var v: RailWorld = Snapshot.restore(bytes_to_var(bytes)).world
	Trial.steady(v)
	_run(w, 2400); _run(v, 2400)
	return true if Trial.world_hash(w) == Trial.world_hash(v) else "it goes differently"

func test_damaged_and_old_saves():
	var w := Trial.small_line()
	_run(w, 60)
	Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = 3, empty = true})
	var put: Dictionary = w.disruptions.chaos.put("chaos_works", "T1", 800.0)
	if not put.ok: return put.reason
	_run(w, 30)
	var good := var_to_bytes(Snapshot.capture(w))
	var harms := {
		"no chaos": func(d): d.erase("chaos"), "no level": func(d): d.chaos.level = "wild", "no service": func(d): d.chaos.service = "nobody", "no list": func(d): d.chaos.events = 3,
		"a kind nobody knows": func(d): d.chaos.events[0].kind = "chaos_dragon", "no place": func(d): d.chaos.events[0].place.edge = "nowhere", "a state nobody knows": func(d): d.chaos.events[0].state = "?",
		"the run is missing": func(d): d.runs.clear(), "a clock that is a word": func(d): d.chaos.events[0].began = "soon", "a way without numbers": func(d): d.chaos.calls = ["x"]}
	for harm: String in harms:
		var data: Dictionary = bytes_to_var(good)
		harms[harm].call(data.disruptions)
		var loaded := Snapshot.restore(data)
		if loaded.ok: return "it loads with " + harm
		if str(loaded.reason).is_empty(): return "no reason for " + harm
	if not Snapshot.restore(bytes_to_var(good)).ok: return "the good one does not load"
	# A save from before there was chaos: the other modes keep nothing of it.
	Disruptions.choose(w, {mode = "few", seed = 1})
	var old := Snapshot.capture(w)
	if old.disruptions.has("chaos"): return "a save without chaos has a part for it"
	return true if Snapshot.restore(bytes_to_var(var_to_bytes(old))).ok else "a save without chaos does not load"
