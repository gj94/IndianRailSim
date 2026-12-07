extends RefCounted
## "Is this timetable realistic?": the timetable builder's checks against the
## game's own simulation (docs/tt-builder-check.md).
##
##   quick(doc, cat) -> Array of findings, instant (the UI runs it on every edit)
##   minimum_run(stock, stations, stop_at_start, stop_at_end) -> Dictionary
##   simulate(doc, cat, on_progress) -> Dictionary (blocks; run it on a Thread)
##   start_simulation(doc, cat) -> a job to poll from the UI (no thread needed)
##   prepare() -> reads (or, the first time, builds) the railway on a thread;
##     ready() joins that thread once it is done, finish() waits for it
##   suggested_dwell(stock, station) -> seconds to book for its passengers
##
## A finding is {service, call_index, severity ("error" | "warn" | "info"),
## kind, message, suggestion, detail}: `suggestion` is {} or the call's fields
## to set ({"arr": 22140, "dep": 22200}, {"platform": "ERS_P2"}, {"pass": true}),
## `detail` the numbers behind it.
const Network := preload("res://tools/tt_builder/check/network.gd")
const Routing := preload("res://tools/tt_builder/check/routing.gd")
const Running := preload("res://tools/tt_builder/check/running.gd")
const Quick := preload("res://tools/tt_builder/check/quick.gd")
const Dwell := preload("res://tools/tt_builder/check/dwell.gd")
const SimJob := preload("res://tools/tt_builder/check/sim_job.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Export := preload("res://tools/tt_builder/core/export_game.gd")

static var _minimum := {}
## quick(), minimum_run() and suggested_dwell() share their caches: one at a
## time, whichever thread calls (the app runs quick() on a worker thread).
static var _lock := Mutex.new()

## Every instant check of the document. `cat` (the core catalogue) is not
## needed: the checks read the sim's railway directly.
static func quick(doc: Dictionary, cat = null) -> Array:
	_lock.lock()
	var found := Quick.run(doc, cat)
	_lock.unlock()
	return found

## The technical minimum running time of `stock` through `stations` (codes in
## order, every station passed included, as the catalogue's path() lists them),
## from a stand at the first (or passing it at full speed) to a stand at the last
## (or passing it). seconds counts from the booked departure: the departure
## horns and the driver taking power (start_seconds) and the run (run_seconds).
## by_section: [{from, to, seconds, length_m}] between neighbouring stations.
## The train is the one the export would make of a service of this stock: its
## class's speed cap (110 km/h, a Vande Bharat 130) and its first rake, unless
## `options` gives a service's {class, rake, speed_kmh}.
static func minimum_run(stock: String, stations: Array, stop_at_start: bool, stop_at_end: bool, options: Dictionary = {}) -> Dictionary:
	_lock.lock()
	var result := _minimum_run(stock, stations, stop_at_start, stop_at_end, options)
	_lock.unlock()
	return result

static func _minimum_run(stock: String, stations: Array, stop_at_start: bool, stop_at_end: bool, options: Dictionary) -> Dictionary:
	var key := "%s|%s|%s|%s|%s" % [stock, ",".join(stations.map(func(s): return str(s))), stop_at_start, stop_at_end, JSON.stringify(options)]
	if _minimum.has(key):return _minimum[key].duplicate(true)
	var fail := func(text: String) -> Dictionary: return {ok = false, seconds = 0.0, by_section = [], error = text}
	if stock not in Stock.CHOICES:return fail.call("Unknown train " + stock)
	if stations.size() < 2:return fail.call("Give at least two stations")
	var m := Network.model(true)
	var cat := Quick.catalogue()
	var service := options.duplicate()
	service.stock = stock
	var klass: String = Export.service_class(service, cat)
	var rake: String = Export.service_rake(service, cat)
	var top: float = Running.train_for(stock, 0.0, rake).max_speed * 3.6
	var t := Running.train_for(stock, clampf(float(options.get("speed_kmh", Export.SPEED_KMH.get(klass, 110.0))), 5.0, top), rake)
	var calls := []
	for i in stations.size():
		var code := str(stations[i])
		if not m.stations.has(code):return fail.call("Unknown station " + code)
		calls.append({station = code, road = "", stop = (i == 0 and stop_at_start) or (i == stations.size() - 1 and stop_at_end)})
	var routed := Routing.plan(m, calls, t.length, t.max_speed, t)
	if not routed.ok:return fail.call(routed.error)
	# The fastest roads where the train stands at the ends.
	var made := Routing.fastest(m, calls, t, stop_at_start, stop_at_end)
	if not made.ok:return fail.call("No route")
	var plan: Dictionary = made.plan
	var pc: Dictionary = made.pc
	var r: Dictionary = made.r
	var start: float = Running.horn_seconds() + Running.ramp_seconds() if stop_at_start else 0.0
	var sections := []
	for i in stations.size() - 1:
		sections.append({from = str(stations[i]), to = str(stations[i + 1]), seconds = float(r.marks[i + 1]) - float(r.marks[i]) + (start if i == 0 else 0.0),
			length_m = float(pc.marks[i + 1]) - float(pc.marks[i])})
	var result := {ok = true, seconds = float(r.seconds) + start, by_section = sections, error = "", run_seconds = float(r.seconds), start_seconds = start,
		length_m = float(pc.end_x), top_kmh = float(r.top_kmh), speed_cap_kmh = t.max_speed * 3.6, rake = rake, roads = plan.calls.map(func(c): return c.road)}
	if _minimum.size() > 4096:_minimum.clear()
	_minimum[key] = result
	return result.duplicate(true)

## The dwell (seconds) to book for a stop of `stock` at `station`: how long the
## sim's passengers take to get off and on there (dwell.gd; more at a major
## station), the most of a few services', rounded up to 15 s. -1 if unknown.
static func suggested_dwell(stock: String, station: String) -> int:
	_lock.lock()
	var seconds := _suggested_dwell(stock, station)
	_lock.unlock()
	return seconds

static func _suggested_dwell(stock: String, station: String) -> int:
	if stock not in Stock.CHOICES:return -1
	var m := Network.model(true)
	if not m.stations.has(station):return -1
	var rake: String = Export.service_rake({stock = stock}, Quick.catalogue())
	var major: bool = m.stations[station].major
	var most := 0.0
	for id in ["S001", "S002", "S003", "S004", "S005"]:
		most = maxf(most, float(Dwell.exchanges(id, stock, [true, major, false], rake)[1]))
	return int(ceilf(most / 15.0) * 15.0)

## Runs the document's services on the sim (native core, the game's dispatcher,
## the services alone on the railway) in a child Godot process, and reports what
## they did: {ok, services: [{id, calls: [{station, sched_arr, sched_dep,
## sim_arr, sim_dep, late_s}], holds: [...]}], findings, seconds_taken, error}.
## Blocks until it is done: call it on a Thread. on_progress is called with
## {fraction, clock, text}; when it returns false the run is stopped (cancelled).
static func simulate(doc: Dictionary, cat, on_progress: Callable) -> Dictionary:
	var job := start_simulation(doc, cat)
	while not job.done:
		OS.delay_msec(100)
		var state: Dictionary = job.poll()
		if on_progress.is_valid() and state.has("progress"):
			var answer = on_progress.call(state.progress)
			if answer is bool and answer == false:
				job.cancel()
	return job.result

## The same without blocking: poll() the job from _process (it returns
## {done, progress: {fraction, clock, text}}), cancel() it, read `result`.
static func start_simulation(doc: Dictionary, _cat = null) -> RefCounted:
	var job := SimJob.new()
	job.start(doc)
	return job

## Reads (or builds, the first time on this PC) the railway model on a thread,
## so the first quick() does not wait for it.
static func prepare() -> void:
	Network.prepare_async()

## True once the railway is read (and prepare()'s thread is joined then).
static func ready() -> bool:
	return Network.ready()

## Waits for prepare()'s thread if it is still reading; call it before quitting.
static func finish() -> void:
	Network.finish()
