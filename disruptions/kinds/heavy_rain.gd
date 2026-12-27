extends "res://disruptions/kind.gd"
## Heavy rain over a stretch of line: trains slow down while it lasts; at a low place the water rises,
## and when it is over the rails the line is closed. When it has gone down a patrolman walks the stretch,
## the first train goes over it very slowly, and the speed comes back by steps. Only where the map
## really has the rain (disruptions/local_weather.gd). docs/disruptions/slow.md says what is assumed.
const SlowOrders := preload("res://disruptions/slow_orders.gd")
const LocalWeather := preload("res://disruptions/local_weather.gd")
const Places := preload("res://disruptions/places.gd")

## Rain at the place (0..1, as the weather's levels) from which trains are held to so many km/h, day and night.
const HEAVY := .8
const STEADY := .6
const HEAVY_KMH := 45.0
const STEADY_KMH := 60.0
const EASED := .10          # a limit is taken off again this much under the rain that brought it
## The water, in millimetres from the top of the rail.
const DRY := -400.0
const AT_SLEEPERS := -150.0
const GONE := -120.0
const RISE := 1400.0        # mm an hour for each 1 of rain above what the drains take
const DRAINS := .35         # the rain they take
const FALL := 480.0         # mm an hour, when the rain is under that
const WATER_KMH := 20.0     # water at the sleepers, and the first train after the line was closed
const AFTER_KMH := 45.0
const CLOSED_AT_MOST := 30.0 * 60.0
const PATROL_MS := 4.0 / 3.6
const LOOK := 30.0          # seconds between two looks at the rain and the water
const AREA := 2400.0

func id() -> String: return "heavy_rain"
func title() -> String: return "Heavy rain"
## Under a dry sky never; in wet weather more often than other things (but `pick` wants real rain).
func weight(w: RailWorld) -> float: return 2.5 if LocalWeather.can_rain(_weather(w)) else 0.0
func heavy() -> bool: return true
## Nobody knows when a line under water can be opened again.
func expected(run) -> float: return -1.0 if run.world().disruptions.closed.has(run.place.edges[0]) else maxf(run.ends_at(), run.now())
func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(60.0, 120.0)

static func _weather(w: RailWorld) -> Dictionary:
	return LocalWeather.now(w.disruptions.weather if w.disruptions != null else {})

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var source := _weather(w)
	var soon := w.clock_seconds() + 600.0
	var ways := Places.track_ahead(w, ctx, 3000.0, 25000.0).filter(func(row): return SlowOrders.is_plain(w, row.edge))
	if ways.is_empty(): return {}
	var wet := []
	if LocalWeather.can_rain(source):
		# One look every 2.5 km or so along each train's way.
		var seen := {}
		for row: Dictionary in ways:
			var key := "%s %d" % [row.train, int(row.distance / 2500.0)]
			if seen.has(key): continue
			seen[key] = true
			if LocalWeather.rain(source, _at(w, row.edge), soon) >= STEADY: wet.append(row.edge)
	if wet.is_empty():
		if ctx.control.mode != "one": return {}
		# Asked for by name where it is dry: a storm of its own.
		source = {storm = [w.clock_seconds(), 600.0, ctx.rng.randf_range(1500.0, 3300.0), 900.0, ctx.rng.randf_range(.8, 1.0)]}
		wet.append(ways[ctx.rng.randi_range(0, ways.size() - 1)].edge)
	var low := lowest(w, wet[ctx.rng.randi_range(0, wet.size() - 1)])
	var edges := SlowOrders.stretch(w, low.edge, AREA)
	var both := edges + SlowOrders.beside(w, edges)
	return {edges = both, low = low.edge, lies = low.lies, where = SlowOrders.where(w, edges), between = Places.words(w, low.edge), weather = source, at = [_at(w, low.edge).x, _at(w, low.edge).y]}

static func _at(w: RailWorld, edge: String) -> Vector2:
	var p := w.graph.position(edge, w.graph.edges[edge].length * .5)
	return Vector2(p.x, p.z)

## The lowest rails of the plain line about a piece of track, by the heights of the map: {edge, lies: 0 (the
## water runs off) to 1 (it gathers here)}. Water gathers in a dip, with the line rising both ways, and
## on the flat land by the sea.
static func lowest(w: RailWorld, edge: String) -> Dictionary:
	var line := Places.section(w, edge).filter(func(id): return SlowOrders.is_plain(w, id, 100.0, 40.0))
	var from := maxi(0, line.find(edge) - 3)
	line = line.slice(from, from + 7)
	if line.is_empty(): return {edge = edge, lies = 0.0}
	var heights := line.map(func(id): return bottom(w, id))
	var least: float = heights.min()
	var at := heights.find(least)
	if least < 8.0: return {edge = line[at], lies = 1.0 if least < 5.5 else .8}
	var rise := minf(heights.slice(0, at).max() if at > 0 else least, heights.slice(at + 1).max() if at < heights.size() - 1 else least) - least
	return {edge = line[at], lies = clampf(rise / 3.0, 0.0, 1.0)}

static func bottom(w: RailWorld, id: String) -> float:
	var least := INF
	for p: Vector3 in w.graph.edges[id].points: least = minf(least, p.y)
	return least

func begin(run) -> void:
	var p: Dictionary = run.place
	run.data.order = SlowOrders.order(p.edges, STEADY_KMH, "heavy rain", p.where, run.state.ends, false)
	run.data.merge({rain = 0.0, water = DRY, look = 0.0, stage_at = run.now(), passed = [], was = false, walked = 0.0})
	run.stage = "rain"
	run.tell(["desk"], "Heavy rain %s. Trains slow down there while it lasts." % p.where)
	tick(run)

func tick(run) -> void:
	var d: Dictionary = run.data
	if run.now() >= d.look:
		d.rain = LocalWeather.rain(run.place.weather, Vector2(run.place.at[0], run.place.at[1]), run.now())
		if d.look > 0.0:
			# At last the drains are opened up and the water goes, whatever the sky does.
			var falls: bool = run.now() >= run.state.ends or run.stage == "closed" and _in_stage(run) > CLOSED_AT_MOST - 1500.0
			var rate: float = maxf(0.0, d.rain - DRAINS) * RISE * run.place.lies if not falls and d.rain > DRAINS else -FALL
			d.water = clampf(d.water + rate * LOOK / 3600.0, DRY, 80.0)
		d.look = run.now() + LOOK
	match run.stage:
		"rain": _raining(run)
		"water":
			_hold(run, WATER_KMH, "water at the sleepers")
			if d.water >= 0.0: _close(run)
			elif d.water < GONE - 40.0:
				_to(run, "rain")
				run.tell(["driver", "desk"], "The water %s is going down." % run.place.where, "", "info")
		"closed":
			_hold(run, WATER_KMH, "water over the rails") # for a train let in before
			if d.water < GONE and not _occupied(run) or _in_stage(run) > CLOSED_AT_MOST:
				_to(run, "patrol")
				run.tell(["desk"], "The water is off the rails %s. A patrolman walks the stretch before the first train." % run.place.where, "", "info")
		"patrol":
			if _in_stage(run) >= patrol_seconds(run): _open(run)
		"first train":
			_hold(run, WATER_KMH, "the line was under water")
			if _train_was_through(run):
				_to(run, "after")
				run.tell(["desk"], "The first train is over the stretch %s. %d km/h until the track has been looked at again." % [run.place.where, roundi(AFTER_KMH)], "", "info")
			elif _in_stage(run) > 900.0: _to(run, "after") # nobody came: the gang has been over it again
		"after":
			_hold(run, AFTER_KMH, "the line was under water")
			if _train_was_through(run) and d.passed.size() >= 3 or _in_stage(run) > 900.0: _to(run, "rain")
	d.order.until = run.state.ends
	SlowOrders.tell_drivers(run)

func _raining(run) -> void:
	var d: Dictionary = run.data
	var on: float = d.get("speed", 0.0)
	var wants := HEAVY_KMH if d.rain >= HEAVY else (STEADY_KMH if d.rain >= STEADY else 0.0)
	# Not on and off with every gust.
	if on == HEAVY_KMH and d.rain >= HEAVY - EASED: wants = HEAVY_KMH
	elif on == STEADY_KMH and wants == 0.0 and d.rain >= STEADY - EASED: wants = STEADY_KMH
	if wants != on:
		d.speed = wants
		if wants > 0.0: run.tell(["desk"], "%d km/h %s: %s." % [roundi(wants), run.place.where, LocalWeather.words(d.rain)], "", "info")
	_hold(run, wants, "heavy rain")
	if d.water >= AT_SLEEPERS:
		_to(run, "water")
		run.tell(["driver", "desk"], "Water is up to the sleepers %s. %d km/h, ready to stop." % [run.place.where, roundi(WATER_KMH)])
	if wants > 0.0: d.dry_at = run.now()
	# Over, long before its time, when the rain has gone.
	elif run.now() - d.get("dry_at", d.stage_at) > 900.0 and d.water <= GONE: run.finish()

func _close(run) -> void:
	_to(run, "closed")
	run.data.passed.clear(); run.data.here = []
	run.close(run.place.edges, "water is over the rails %s" % run.place.between)
	run.tell(["driver", "desk"], "Water is over the rails %s. The line is closed; trains wait at the stations." % run.place.where)
	run.tell(["passengers"], "The line %s is under water. Trains wait at the stations until it is safe." % run.place.between)

func _open(run) -> void:
	_to(run, "first train")
	run.lift("closed")
	run.tell(["driver", "desk"], "The stretch %s is safe to run over again. First train: %d km/h." % [run.place.where, roundi(WATER_KMH)], "", "info")
	run.tell(["passengers"], "The line %s is open again. Trains run slowly there at first." % run.place.between, "", "clear")

func _to(run, stage: String) -> void:
	run.stage = stage
	run.data.stage_at = run.now()

func _in_stage(run) -> float: return run.now() - run.data.stage_at

func _hold(run, kmh: float, why: String) -> void:
	if kmh > 0.0: run.data.order.why = why
	SlowOrders.hold(run, kmh)

## The patrolman walks the low piece of line, for ten minutes at most: a train waits at each end.
static func patrol_seconds(run) -> float:
	return clampf(run.world().graph.edges[run.place.low].length / PATROL_MS, 300.0, 600.0)

## Where the patrolman is, for whoever draws him: {edge, s} or {}.
static func patrolman(run) -> Dictionary:
	if run.stage != "patrol": return {}
	var share: float = clampf((run.now() - run.data.stage_at) / patrol_seconds(run), 0.0, 1.0)
	return {edge = run.place.low, s = share * run.world().graph.edges[run.place.low].length}

static func _occupied(run) -> bool:
	return run.world().active_trains().any(func(t): return t.path.any(func(seg): return seg.edge in run.place.edges))

## A train has been over the stretch with its whole length since it was opened. (Others may be on it: where
## trains follow each other after the closure it is never empty, and they would all creep.)
static func _train_was_through(run) -> bool:
	var d: Dictionary = run.data
	var here := []
	for t: Train in run.world().active_trains():
		if t.path.any(func(seg): return seg.edge in run.place.edges): here.append(t.id)
	for id: String in d.get("here", []):
		if id not in here and id not in d.passed: d.passed.append(id)
	d.here = here
	return not d.passed.is_empty()

## Not from the water at the sleepers until the speed has come back by its steps (the base ends it at
## last whatever this says).
func can_end(run) -> bool: return run.stage == "rain"

func end(run) -> void:
	run.tell(["driver", "desk"], "Line speed again %s." % run.place.where, "", "clear")
