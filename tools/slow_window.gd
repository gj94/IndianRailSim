extends SceneTree
## An hour of the shipped day with speed held down somewhere, measured (docs/disruptions/slow.md):
##   <godot> --headless --path . --script res://tools/slow_window.gd --
##     --clock=08:00 --minutes=60 --kind=slow_order|heavy_rain|train_limit|none [--seed=1] [--after=60] [--for=30]
##     [--train=K1] [--place='{...}'] [--weather=coast:7] [--mode=few|bad] [--blind] [--single] [--pick] [--out=file.json]
## Runs the window once and prints one line `SLOW {json}`: total lateness every five minutes
## (compare it with --kind=none), the longest wait at a stand, trains above a limit, how long steps took,
## and how true the arrival shown for each train at its next call was, asked once a minute.
## --blind: without the slow stretches in those estimates and the dispatcher's, for comparison.
## --anew: the native mirror and the forecast built anew at every change of a limit: the same `hash` must come out.
## --wet: heavy rain at the wettest low place that trains come to under --weather.
## --single: a place on a single line. --pick: only say which places there would be.
const Trial := preload("res://tests/disruption_trial.gd")
const Prediction := preload("res://sim/dispatch_prediction.gd")
const Registry := preload("res://disruptions/registry.gd")
const SlowOrders := preload("res://disruptions/slow_orders.gd")
const Places := preload("res://disruptions/places.gd")

class Blind extends "res://disruptions/slow_table.gd":
	func build(_w: RailWorld, _slow: Dictionary, _own: Dictionary) -> void: pass

class Anew extends "res://disruptions/edge_limits.gd":
	func prepare(_w: RailWorld) -> void: pass
	func tell_mirror(w: RailWorld, _changed: Array) -> void: w._core = null
	func tell_forecast(w: RailWorld, _changed: Array, _all: bool) -> void:
		var worker = _worker(w)
		if worker == null: return
		for edge: String in worker._topology.edges: worker._topology.edges[edge].limit = w.graph.edges[edge].speed_limit
		worker._topology.erase("native_forecast")
		preload("res://sim/dispatch_forecast.gd").prepare_native(worker._topology)

var asked := {}   # "train call" -> {told: [[clock, arrival, slow stretch still ahead]], ...}
var errors := {}  # "slowed" / "others" -> [seconds late against what was said]
var late := []
var speeding := {}
var stood := {}
var longest := {minutes = 0.0}
var slowest_steps := []

func _initialize() -> void: call_deferred("run")

func _argument(name: String, otherwise: String = "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + name + "="): return arg.trim_prefix("--" + name + "=")
	return otherwise

func run() -> void:
	var given := OS.get_cmdline_user_args()
	var kind := _argument("kind", "none"); var clock := _argument("clock", "08:00")
	var mode := _argument("mode", "one" if kind != "none" else "none")
	var options := {mode = mode, kind = kind, seed = int(_argument("seed", "1")), after = float(_argument("after", "60")), minutes = float(_argument("for", "0")), train = _argument("train")}
	if mode in ["few", "bad"]: options.kinds = ["slow_order", "heavy_rain", "train_limit"]
	var weather := _argument("weather")
	if not weather.is_empty(): options.weather = {preset = weather.get_slice(":", 0), seed = int(weather.get_slice(":", 1)), tuning = {}}
	var w := Trial.day(clock)
	if not _argument("place").is_empty(): options.place = JSON.parse_string(_argument("place"))
	elif "--wet" in given: options.place = _wet(w, options.weather)
	elif "--single" in given and kind != "none": options.place = _single(w, kind, options)
	if "--pick" in given:
		print("PLACE ", JSON.stringify(options.get("place", {})))
		quit(); return
	var report := Trial.run(w, options, {minutes = float(_argument("minutes", "60")), patience = 20.0, watch = _watch})
	for row: Dictionary in report.notices: print("  %s  %s%s: %s" % [preload("res://sim/world_clock.gd").format_time(row.clock), "/".join(row.to), "" if row.train.is_empty() else " " + row.train, row.text])
	for row: Dictionary in report.over: print("OVER ", JSON.stringify({kind = row.kind, minutes = snappedf((row.ended - row.began) / 60.0, .1), place = row.place}))
	if not report.ok: print("WRONG\n", report.text)
	slowest_steps.sort(); slowest_steps.reverse()
	var out := {clock = clock, kind = kind, mode = mode, seed = options.seed, ok = report.ok, hash = report.hash.left(12), late = late, longest_wait = longest, over_limit = speeding.values(), unsafe = report.unsafe.size(),
		stuck = report.stuck.map(func(r): return "%s %d" % [r.train, r.minutes]), said = {slowed = _sum(errors.get("slowed", [])), order_ended = _sum(errors.get("order_ended", [])), others = _sum(errors.get("others", []))},
		place = options.get("place", {}), stages = _stages, slow_seconds = slowest_steps.slice(0, 6), passed = _passed.size()}
	print("SLOW ", JSON.stringify(out))
	if not _argument("out").is_empty():
		var file := FileAccess.open(_argument("out"), FileAccess.WRITE); file.store_string(JSON.stringify(out)); file.close()
	quit(0 if report.ok and speeding.is_empty() else 1)

## Where the weather has the most rain over the next half hour, at a place where water gathers and trains come.
func _wet(w: RailWorld, source: Dictionary) -> Dictionary:
	const Rain := preload("res://disruptions/kinds/heavy_rain.gd")
	const LocalWeather := preload("res://disruptions/local_weather.gd")
	var best := {}; var most := 0.0; var seen := {}
	for t: Train in Places.running(w):
		for row: Dictionary in Places.way_ahead(w, t, 25000.0):
			if not row.signal_id.is_empty() or row.distance < 3000.0 or seen.has(row.edge) or not SlowOrders.is_plain(w, row.edge): continue
			seen[row.edge] = true
			var at := Rain._at(w, row.edge); var rain := 0.0
			for minute in [5.0, 15.0, 25.0, 35.0]: rain += LocalWeather.rain(source, at, w.clock_seconds() + minute * 60.0) / 4.0
			var worth: float = rain * (.2 + Rain.lowest(w, row.edge).lies)
			if worth > most: most = worth; best = {edge = row.edge, rain = rain}
	print("wettest: ", best)
	var low := Rain.lowest(w, best.edge)
	var one_track := SlowOrders.stretch(w, low.edge, Rain.AREA)
	var p := Rain._at(w, low.edge)
	return {edges = one_track + SlowOrders.beside(w, one_track), low = low.edge, lies = low.lies, where = SlowOrders.where(w, one_track), between = Places.words(w, low.edge), weather = source, at = [p.x, p.y]}

## A busy piece of single line: the plain track most trains are booked over within the hour.
func _single(w: RailWorld, kind: String, options: Dictionary) -> Dictionary:
	var count := {}
	for t: Train in Places.running(w):
		for row: Dictionary in Places.way_ahead(w, t, 30000.0):
			if row.signal_id.is_empty() and row.distance > 4000.0 and w.single_line_sections.has(row.edge) and SlowOrders.is_plain(w, row.edge): count[row.edge] = count.get(row.edge, 0) + 1
	var edges := count.keys(); edges.sort()
	edges.sort_custom(func(a, b): return count[a] > count[b] if count[a] != count[b] else a < b)
	print("single line: ", edges.slice(0, 5).map(func(e): return [e, count[e], Places.words(w, e)]))
	var chosen: String = edges[options.seed % mini(12, edges.size())]
	if kind == "heavy_rain":
		var low := preload("res://disruptions/kinds/heavy_rain.gd").lowest(w, chosen)
		var stretch := SlowOrders.stretch(w, low.edge, 2400.0)
		var p := w.graph.position(low.edge, w.graph.edges[low.edge].length * .5)
		return {edges = stretch, low = low.edge, lies = maxf(.8, low.lies), where = SlowOrders.where(w, stretch), between = Places.words(w, low.edge), at = [p.x, p.z],
			weather = {storm = [w.clock_seconds() + options.after, 600.0, 2100.0, 900.0, 1.0]}}
	var rng := RandomNumberGenerator.new(); rng.seed = options.seed
	return Registry.kind("slow_order")._place(w, rng, chosen, [{id = "ballast", why = "new ballast that has not settled yet", kmh = [20.0, 30.0], metres = 1500.0, share = 1.0}])

var _stages := []
var _passed := {}
var _wall := 0

func _watch(w: RailWorld, _report: Dictionary) -> void:
	var now := Time.get_ticks_usec()
	if _wall == 0 and w.disruptions != null:
		if "--blind" in OS.get_cmdline_user_args(): w.disruptions.slow = Blind.new()
		if "--anew" in OS.get_cmdline_user_args(): w.disruptions._edge_limits = Anew.new()
	if _wall > 0: slowest_steps.append(snappedf((now - _wall) / 1000.0, .1))
	var clock := w.clock_seconds()
	if w.disruptions != null:
		for r in w.disruptions.runs:
			var name: String = "%s %s" % [r.state.kind, r.stage]
			if r.phase == "active" and (_stages.is_empty() or _stages.all(func(s): return s[1] != name)): _stages.append([w.clock_text(), name])
	var total := 0.0; var by_train := []
	for t: Train in w.active_trains():
		var limit := w.speed_limit_for(t)
		if t.speed > limit + .5 and clock - w.timed_changed_at > 120.0: speeding["%s %s" % [t.id, t.path[0].edge]] = "%s %s: %d over %d" % [w.clock_text(), t.id, roundi(t.speed * 3.6), roundi(limit * 3.6)]
		if w.disruptions != null:
			var held: float = w.disruptions.train_limit(t.id)
			if t.speed > held + .5 and clock - w.disruptions.train_limit_since(t.id) > 120.0: speeding[t.id + " own"] = "%s %s: %d over its own %d" % [w.clock_text(), t.id, roundi(t.speed * 3.6), roundi(held * 3.6)]
			for r in w.disruptions.active_runs():
				if r.data.has("order") and t.path.any(func(p): return p.edge in r.data.order.edges): _passed[t.id] = true
		var tt = t.timetable
		if tt == null: continue
		_compare(w, t, tt)
		if t.service_complete: continue
		# Waiting: at a stand, and not for its booked time.
		if t.speed < .1 and not (tt.at_stop and clock < tt.release_time()): stood[t.id] = stood.get(t.id, 0.0) + 1.0
		else: stood.erase(t.id)
		if stood.get(t.id, 0.0) / 60.0 > longest.minutes: longest = {minutes = snappedf(stood[t.id] / 60.0, .1), train = t.id, where = Places.words(w, t.path[0].edge), until = w.clock_text()}
		var next: int = mini(tt.index + (1 if tt.at_stop else 0), tt.stops.size() - 1)
		total += maxf(0.0, clock - tt.planned_arrival(next)) if not tt.at_stop else maxf(0.0, clock - maxf(tt.planned_departure(tt.index), tt.release_time()))
		by_train.append([clock - tt.planned_arrival(next) if not tt.at_stop else clock - maxf(tt.planned_departure(tt.index), tt.release_time()), t.id])
		if int(clock) % 60 == 0 and not tt.at_stop and t.speed > 5.0:
			var call := Prediction.next_call(w, t)
			var slowed := false
			if w.disruptions != null:
				for r in w.disruptions.active_runs():
					if r.data.has("order") and not r.data.order.on.is_empty() and SlowOrders.ahead(w, t, r.data.order.edges) < call.distance: slowed = true
			if is_finite(call.arrival): asked.get_or_add("%s %d" % [t.id, call.index], []).append([clock, call.arrival, slowed])
	if int(clock) % 300 == 0:
		late.append(snappedf(total / 60.0, .1))
		by_train.sort(); by_train.reverse()
		print(w.clock_text(), "  minutes late in all: ", late[-1], "  most: ", by_train.slice(0, 6).map(func(r): return "%s %d" % [r[1], roundi(r[0] / 60.0)]), "  ", [] if w.disruptions == null else w.disruptions.active_runs().map(func(r): return r.state.kind + ": " + r.stage))
	_wall = Time.get_ticks_usec()

## The train has come to its call: how true was what was said?
func _compare(w: RailWorld, t: Train, tt) -> void:
	var key := "%s %d" % [t.id, tt.index]
	if tt.at_stop and asked.has(key):
		# (An order that ends before the train comes to it was reckoned with all the same.)
		var still: bool = w.disruptions != null and w.disruptions.active_runs().any(func(r): return r.data.has("order") and not r.data.order.on.is_empty())
		if asked[key].any(func(r): return r[2]): print("CAME ", key, " ", roundi(tt.actual_arrivals[tt.index]), " said ", asked[key].filter(func(r): return r[2]).map(func(r): return roundi(r[1])))
		for row: Array in asked[key]: errors.get_or_add(("slowed" if still else "order_ended") if row[2] else "others", []).append(tt.actual_arrivals[tt.index] - row[1])
		asked.erase(key)

static func _sum(list: Array) -> Dictionary:
	if list.is_empty(): return {n = 0}
	var sorted := list.duplicate(); sorted.sort()
	var away := list.map(func(e): return absf(e)); away.sort()
	return {n = list.size(), middle = roundi(sorted[sorted.size() / 2]), off_by_middle = roundi(away[away.size() / 2]), off_by_most = roundi(away[int(away.size() * .9)])}
