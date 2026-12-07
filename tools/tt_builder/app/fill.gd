extends RefCounted
## "Fill realistic times" for one service: from its first departure, each run between
## stops takes the checks' minimum running time plus a recovery margin, each stop the
## dwell given (or, where the checks asked for more, theirs), and the stations passed on
## the way get their passing times from the run's sections. Plain functions: the minimum
## running time comes in as a Callable (the checks' minimum_run), so the tests can give
## their own; the app fills once, asks the checks which dwells are short, and fills again
## with those (main.gd fill_times).

const Ops := preload("res://tools/tt_builder/app/ops.gd")
const PASS_STEP := 30


## Changes `service` in place. `minimum_run(stock, stations, stop_at_start, stop_at_end)`
## -> {ok, seconds, by_section, error}; `dwells`: call index -> the least dwell there in
## seconds (the checks'). Returns {ok, error, summary}.
static func fill_times(service: Dictionary, minimum_run: Callable, margin: float, dwell_s: int, keep_longer: bool, round_stops: bool, dwells: Dictionary = {}) -> Dictionary:
	var calls: Array = service.calls
	if calls.size() < 2:
		return {"ok": false, "error": "A service needs two calls before its times can be filled."}
	if calls[0].dep < 0:
		return {"ok": false, "error": "Give the first call a departure time first."}
	var stops := []
	for i in calls.size():
		if i == 0 or i == calls.size() - 1 or not calls[i].pass:
			stops.append(i)
	var t: int = calls[0].dep
	var total_run := 0
	var total_dwell := 0
	for n in range(1, stops.size()):
		var a: int = stops[n - 1]
		var b: int = stops[n]
		var stations := []
		for k in range(a, b + 1):
			stations.append(calls[k].station)
		var run: Dictionary = minimum_run.call(service.stock, stations, true, true)
		if not run.get("ok", false):
			return {"ok": false, "error": "No running time from %s to %s: %s" % [calls[a].station, calls[b].station, run.get("error", "")]}
		var factor := 1.0 + margin
		var arrive := t + int(ceil(float(run.seconds) * factor))
		if round_stops:
			arrive = int(ceil(arrive / 60.0)) * 60
		_fill_passes(calls, a, b, t, arrive, run)
		total_run += arrive - t
		# The dwell already written, before the arrival moves.
		var old_dwell: int = calls[b].dep - calls[b].arr if calls[b].dep >= 0 and calls[b].arr >= 0 else -1
		calls[b].arr = arrive
		if b == calls.size() - 1:
			calls[b].dep = -1
			break
		var dwell := maxi(dwell_s, int(dwells.get(b, 0)))
		if keep_longer and old_dwell > dwell:
			dwell = old_dwell
		var leave := arrive + dwell
		if round_stops:
			leave = int(ceil(leave / 60.0)) * 60
		calls[b].dep = leave
		total_dwell += leave - arrive
		t = leave
	var summary := "running %d:%02d with %d%% recovery, dwells %d:%02d" % [total_run / 3600, (total_run % 3600) / 60, int(round(margin * 100.0)), total_dwell / 60, total_dwell % 60]
	return {"ok": true, "error": "", "summary": summary}


## Passing times between stops a and b: where the run's sections say the train is, scaled
## to the run as timed; else in proportion to the call's place in the run.
static func _fill_passes(calls: Array, a: int, b: int, leave: int, arrive: int, run: Dictionary) -> void:
	if b - a < 2:
		return
	var at := {}
	var sections = run.get("by_section", [])
	if sections is Array and not sections.is_empty():
		var cumulative := 0.0
		for section in sections:
			if not section is Dictionary:
				continue
			cumulative += float(section.get("seconds", 0.0))
			var to := str(section.get("to", ""))
			if not to.is_empty():
				at[to] = cumulative
	var span := maxi(arrive - leave, 1)
	for k in range(a + 1, b):
		var t: int
		if at.has(calls[k].station) and float(run.seconds) > 0.0:
			# The share of the minimum run spent reaching this station, of the run as timed.
			t = leave + int(round(at[calls[k].station] / float(run.seconds) * span))
		else:
			t = leave + span * (k - a) / (b - a)
		t = int(round(t / float(PASS_STEP))) * PASS_STEP
		t = clampi(t, leave, arrive)
		if calls[k].arr >= 0 and calls[k].dep < 0:
			calls[k].arr = t
		else:
			calls[k].dep = t
			calls[k].arr = -1
