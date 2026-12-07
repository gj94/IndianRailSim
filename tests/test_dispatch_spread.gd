extends RefCounted
## The dispatcher's decision cycle is spread over several simulation slices.
## Its results are still published whole, an operator's request still gets a
## complete cycle at once, and a save taken mid-cycle resumes it exactly.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")

func _world() -> RailWorld:
	var w := Kerala.build_traffic()
	w.dispatcher().predictive.asynchronous = false # forecasts in step, never by wall time
	for i in 240: w.step(1.0 / 60.0)
	return w

func _step_until_in_flight(w: RailWorld, stage: int) -> bool:
	for i in 400:
		w.step(1.0 / 60.0)
		var cycle: Dictionary = w.dispatcher()._cycle
		if not cycle.is_empty() and cycle.stage >= stage and (stage < 2 or cycle.index > 0): return true
	return false

func test_a_cycle_takes_several_slices_and_publishes_whole():
	var w := _world()
	var d = w.dispatcher()
	if d.spread <= 1: return "Cycles are not spread by default"
	if not _step_until_in_flight(w, 2): return "No decision cycle was ever in flight between slices"
	var active := w.active_trains().size()
	if active < 3: return "Too little traffic to judge"
	# Mid-cycle the desk still sees the last complete cycle: every train has a state.
	for t: Train in w.active_trains():
		if not d.states.has(t.id): return "A running train lost its published state mid-cycle: " + t.id
	var revision: int = d.revision
	var slices := 0
	while not d._cycle.is_empty() and slices < 40:
		w.step(1.0 / 60.0); slices += 1
	if not d._cycle.is_empty(): return "Cycle still in flight after 40 slices"
	if d.revision != revision + 1: return "Finishing a cycle published %d revisions" % (d.revision - revision)
	if slices > d.spread + 2: return "Cycle took %d more slices (spread %d)" % [slices, d.spread]
	return true

func test_an_operator_request_completes_the_cycle_at_once():
	var w := _world()
	var d = w.dispatcher()
	if not _step_until_in_flight(w, 0): return "No decision cycle in flight"
	var cycles: int = d.cycles
	d.run_cycle(d.enabled)
	if not d._cycle.is_empty(): return "A requested cycle was left in flight"
	if d.cycles != cycles + 1: return "Expected the cycle in flight to finish and one whole cycle to follow"
	for t: Train in w.active_trains():
		if not d.states.has(t.id): return "No decision for " + t.id
	return true

func test_unspread_cycles_still_run_in_one_slice():
	var w := _world()
	var d = w.dispatcher()
	d.run_cycle(d.enabled)
	d.spread = 1
	for i in 200:
		w.step(1.0 / 60.0)
		if not d._cycle.is_empty(): return "A cycle was left in flight with spread 1"
	return true

func test_a_save_taken_mid_cycle_resumes_it_exactly():
	var w := _world()
	if not _step_until_in_flight(w, 2): return "No decision cycle in flight"
	var saved := Snapshot.capture(w)
	if saved.dispatcher._cycle.is_empty(): return "The cycle in flight is not in the save"
	var restored := Snapshot.restore(saved)
	if not restored.ok: return "Restore failed: " + str(restored.get("reason", ""))
	var again: RailWorld = restored.world
	again.dispatcher().predictive.asynchronous = false
	if var_to_bytes(Snapshot.capture(again)) != var_to_bytes(saved): return "Restored state differs from the save"
	for i in 180:
		w.step(1.0 / 60.0); again.step(1.0 / 60.0)
	if var_to_bytes(Snapshot.capture(again)) != var_to_bytes(Snapshot.capture(w)): return "The restored world diverged within three seconds"
	return true
