extends RefCounted
## The timetable builder's simulation (checker.gd simulate(), docs/tt-builder-check.md):
## a document's services run on the sim in a child process, alone on the railway
## with the game's dispatcher.
const Checker := preload("res://tools/tt_builder/check/checker.gd")
const Dwell := preload("res://tools/tt_builder/check/dwell.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Quick := preload("res://tests/test_ttb_check_quick.gd")

func test_a_document_runs_on_the_sim():
	if not RailWorld.native_core:return "Run with TRAIN_GAME_NATIVE_CORE=1"
	# Booked at the minimum plus 12%, so the trains keep time; a minute's dwell.
	var a := Quick.booked("S1", "memu3", ["ERS", "KUMM", "AROR", "EZP"], 21600, .12, 60)
	var b := Quick.booked("S2", "memu3", ["TCR", "PUK~", "IJK"], 22200, .12, 60)
	# Booked tight with 20 s stops: its passengers, not the booked dwell, hold it.
	var tight := Quick.booked("S3", "memu3", ["QLN", "IRP", "MYY"], 23400, 0.0, 20)
	var seen := [0]
	var result := Checker.simulate(Quick.doc([a, b, tight]), null, func(p: Dictionary):
		seen[0] += 1
		return true)
	if not result.ok:return "Simulation failed: %s" % result.error
	if result.services.size() != 3:return "Services: %s" % result.services
	if not result.get("native", false):return "Not on the native core"
	for s: Dictionary in result.services:
		var booked: Dictionary = {S1 = a, S2 = b, S3 = tight}[s.id]
		if s.calls.size() != booked.calls.size():return "%s: %d calls for %d" % [s.id, s.calls.size(), booked.calls.size()]
		for k in s.calls.size():
			var c: Dictionary = s.calls[k]
			if k > 0 and c.sim_arr < 0:return "%s did not reach %s" % [s.id, c.station]
			# On time with the margin: early or a few seconds late (the horns).
			if k > 0 and s.id != "S3" and c.late_s > 30.0:return "%s %s late by %.0f s" % [s.id, c.station, c.late_s]
	if result.findings.any(func(f): return f.severity == "error"):return "Errors: %s" % result.findings
	if result.seconds_taken <= 0.0 or seen[0] == 0:return "No progress or time: %s, %d" % [result.seconds_taken, seen[0]]
	# The sim kept S3 at Iravipuram for its passengers as dwell.gd says: released
	# at the booked departure, the booked dwell after arriving or when the
	# passengers are done, whichever is last; then the horns.
	var call: Dictionary = result.services.filter(func(s): return s.id == "S3")[0].calls[1]
	var needs: float = Dwell.exchanges("S3", "memu3", [true, false, false])[1]
	var stood: float = call.sim_dep - call.sim_arr
	var expected := maxf(float(call.sched_dep) - float(call.sim_arr), maxf(20.0, needs)) + Running.horn_seconds()
	if needs < 30.0 or absf(stood - expected) > 1.5:return "Stood %.1f s at Iravipuram; passengers %.1f s, horns %.2f s" % [stood, needs, Running.horn_seconds()]
	return true

func test_a_simulation_can_be_cancelled():
	var job := Checker.start_simulation(Quick.doc([Quick.booked("S1", "memu3", ["ERS", "KUMM"], 21600)]))
	var began := Time.get_ticks_msec()
	job.poll()
	job.cancel()
	if not job.done or job.result.ok or job.result.error != "Cancelled":return "Not cancelled: %s" % job.result
	if Time.get_ticks_msec() - began > 3000:return "Cancelling took %d ms" % (Time.get_ticks_msec() - began)
	var running := OS.is_process_running(job.pid)
	return true if not running else "The child process %d is still running" % job.pid

func test_a_broken_document_fails_cleanly():
	var s := Quick.booked("S1", "memu3", ["ERS", "KUMM"], 21600)
	s.stock = "steam"
	var result := Checker.simulate(Quick.doc([s]), null, Callable())
	if result.ok or result.error.is_empty():return "A broken document simulated: %s" % result
	return true
