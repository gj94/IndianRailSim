extends RefCounted
## A railway saved and loaded goes on as the unsaved one: a scheduled service enters at the same moment.
## The world asks once a second who enters; a save that leaves out when it asks next makes the loaded
## railway ask at once, and every later service enter up to a second early or late.
const Snapshot := preload("res://sim/world_snapshot.gd")
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")

func _run(w: RailWorld, slices: int) -> void:
	for i in slices: w.step(.05)

## Saved half a second after the world last asked; T6 is due in between its next two questions.
func _enters_alike(session: Dictionary, wrong: bool):
	var w := Trial.small_line()
	w.trains["T6"].lifecycle = "scheduled"
	w.trains["T6"].timetable.departure = w.clock_seconds() + 120.0 + .8
	if wrong: Disruptions.choose(w, {mode = "few", seed = 1})
	_run(w, 10)
	var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(w, session))))
	if not loaded.ok: return loaded.reason
	Trial.steady(w)
	Trial.steady(loaded.world)
	for i in 80:
		_run(w, 1)
		_run(loaded.world, 1)
		if w.trains["T6"].lifecycle != loaded.world.trains["T6"].lifecycle: return "%.2f s after the save T6 is %s, in the loaded railway %s" % [(i + 1) * .05, w.trains["T6"].lifecycle, loaded.world.trains["T6"].lifecycle]
	if w.trains["T6"].lifecycle != "active": return "T6 never entered: the test shows nothing"
	return var_to_bytes(Snapshot.capture(w)) == var_to_bytes(Snapshot.capture(loaded.world))

func test_a_service_enters_at_the_same_moment_after_a_players_save(): return _enters_alike({kept = true}, false)
func test_a_service_enters_at_the_same_moment_where_things_go_wrong(): return _enters_alike({}, true)

## A train that has given way to a Vande Bharat for three minutes has one left, in the loaded railway too.
func test_a_yield_to_a_vande_bharat_goes_on_from_where_it_was():
	var w := Trial.small_line()
	_run(w, 10)
	var yields := {T6 = {source = w.signals.keys()[0], since = w.clock_seconds() - 180.0}}
	w.dispatcher()._vb_yield = yields.duplicate(true)
	if Snapshot.capture(w).has("vb_yield"): return "a prepared state has a new field"
	var data := Snapshot.capture(w, {kept = true})
	var loaded := Snapshot.restore(bytes_to_var(var_to_bytes(data)))
	if not loaded.ok: return loaded.reason
	if loaded.world.dispatcher()._vb_yield != yields: return "it begins again: %s" % loaded.world.dispatcher()._vb_yield
	for bad in ["x", {nobody = yields.T6}, {T6 = {source = "nowhere", since = 1.0}}, {T6 = {source = yields.T6.source}}]:
		data.vb_yield = bad
		if Snapshot.restore(data).ok: return "%s was taken" % str(bad)
	return true

## A prepared day's states, captured without a session, stay as they are (the day's seal).
func test_a_prepared_state_has_no_new_field():
	return not Snapshot.capture(Trial.small_line()).has("service_entry")

func test_a_save_without_it_still_loads_and_nonsense_does_not():
	var data := Snapshot.capture(Trial.small_line(), {kept = true})
	data.erase("service_entry")
	if not Snapshot.restore(data).ok: return "an older save does not load"
	for bad in ["x", NAN, 1e9]:
		data.service_entry = bad
		if Snapshot.restore(data).ok: return "%s was taken" % bad
	return true
