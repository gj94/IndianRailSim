extends "res://disruptions/kind.gd"
## A caution order: trains keep to a low speed over a short stretch for some hours or the whole
## day, because of work on the track. The day's orders are known from its beginning, as on the
## real railway, where a driver is handed the list with his train. disruptions/slow_orders.gd
## does the work; docs/disruptions/slow.md.
const SlowOrders := preload("res://disruptions/slow_orders.gd")
const Places := preload("res://disruptions/places.gd")

## `hours`: how long; `day`: only between 07:00 and 17:00 (a gang is at work), else at any hour.
const WORK := [
	{id = "renewal", why = "track renewal", kmh = [20.0, 30.0, 30.0], hours = [4.0, 8.0], day = true, metres = 900.0, share = 3.0},
	{id = "ballast", why = "new ballast that has not settled yet", kmh = [30.0, 45.0, 45.0], hours = [10.0, 24.0], day = false, metres = 1500.0, share = 3.0},
	{id = "bridge", why = "a weak bridge", kmh = [20.0, 30.0, 45.0], hours = [24.0, 24.0], day = false, metres = 0.0, share = 2.0},
	{id = "joint", why = "a flaw in a rail, held by plates until it is changed", kmh = [30.0, 45.0], hours = [1.5, 5.0], day = false, metres = 0.0, share = 2.0},
]
## Orders on the whole railway on a day of each choice.
const A_DAY := {few = 4, bad = 9}

func id() -> String: return "slow_order"
func title() -> String: return "Speed restriction"
## Beside the day's own orders one more can be given at short notice.
func weight(_w: RailWorld) -> float: return .6
func heavy() -> bool: return true
func longest() -> float: return 26.0 * 3600.0
func counts() -> bool: return false
func warning(_rng: RandomNumberGenerator) -> float: return 20.0
func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(60.0, 180.0)

## Ahead of a running train, for an order at short notice.
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var ways := Places.track_ahead(w, ctx, 4000.0, 20000.0).filter(func(row): return SlowOrders.is_plain(w, row.edge))
	if ways.is_empty(): return {}
	var chosen: String = ways[ctx.rng.randi_range(0, ways.size() - 1)].edge
	return _place(w, ctx.rng, chosen, WORK.filter(func(x): return x.id != "bridge" or _on_bridge(w, chosen)))

## The orders of one day, wherever they lie on the railway: from the seed and the track alone.
func for_the_day(w: RailWorld, rng: RandomNumberGenerator, mode: String) -> Array:
	var line := SlowOrders.plain(w)
	var found := []
	if line.is_empty(): return found
	var bridges: Array = w.scenery.get("extra_bridges", [])
	for _i in A_DAY.get(mode, 0):
		var kinds := WORK.filter(func(x): return x.id != "bridge" or not bridges.is_empty())
		var work: Dictionary = _drawn(kinds, rng)
		var piece: String = line[rng.randi_range(0, line.size() - 1)]
		if work.id == "bridge": piece = _under(w, line, bridges[rng.randi_range(0, bridges.size() - 1)])
		if piece.is_empty(): continue # that one is in a station
		var place := _place(w, rng, piece, [work])
		var hours := rng.randf_range(work.hours[0], work.hours[1])
		var from := rng.randf_range(7.0, 17.0 - hours) if work.day else (0.0 if hours >= 24.0 else rng.randf_range(0.0, 24.0 - hours))
		# On the half hour: it is a printed order.
		found.append({place = place, starts = roundf(from * 2.0) * 1800.0, minutes = maxf(60.0, roundf(hours * 2.0) * 30.0)})
	return found

static func _drawn(kinds: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for x: Dictionary in kinds: total += x.share
	var mark := rng.randf() * total
	for x: Dictionary in kinds:
		mark -= x.share
		if mark <= 0.0: return x
	return kinds[-1]

static func _place(w: RailWorld, rng: RandomNumberGenerator, edge: String, kinds: Array) -> Dictionary:
	var work := _drawn(kinds, rng)
	var edges := SlowOrders.stretch(w, edge, work.metres)
	return {edges = edges, kmh = work.kmh[rng.randi_range(0, work.kmh.size() - 1)], why = work.why, work = work.id, where = SlowOrders.where(w, edges)}

## Whether a bridge of the map lies in this piece of track.
static func _on_bridge(w: RailWorld, id: String) -> bool:
	var e: Dictionary = w.graph.edges[id]
	if not e.has("chainage_start"): return false
	var low: float = minf(e.chainage_start, e.chainage_end); var high: float = maxf(e.chainage_start, e.chainage_end)
	return w.scenery.get("extra_bridges", []).any(func(b): return float(b.start) > low and float(b.end) < high)

## The first piece of `line` with this whole bridge in it, or "".
static func _under(w: RailWorld, line: Array, bridge: Dictionary) -> String:
	for id: String in line:
		var e: Dictionary = w.graph.edges[id]
		if e.has("chainage_start") and minf(e.chainage_start, e.chainage_end) < float(bridge.start) and maxf(e.chainage_start, e.chainage_end) > float(bridge.end): return id
	return ""

func _ready(run) -> void:
	if not run.data.has("order"): run.data.order = SlowOrders.order(run.place.edges, run.place.kmh, run.place.why, run.place.where, run.state.ends)

func warn(run) -> void:
	_ready(run)
	run.tell(["desk"], "Caution order: %s." % SlowOrders.words({kmh = run.place.kmh, where = run.place.where, why = run.place.why, from = run.state.starts, until = run.state.ends}), "", "info")
	SlowOrders.tell_drivers(run)

func notice(run) -> void: SlowOrders.tell_drivers(run)

func begin(run) -> void:
	if not run.data.has("order"): warn(run)
	tick(run)

func tick(run) -> void:
	run.data.order.until = run.state.ends
	if SlowOrders.hold(run, run.place.kmh):
		if run.stage != "in force":
			run.stage = "in force"
			run.tell(["desk"], "%d km/h in force %s." % [roundi(run.place.kmh), run.place.where])
			run.tell(["passengers"], "Trains run slowly %s because of %s." % [Places.words(run.world(), run.place.edges[0]), run.place.why], "", "info")
	elif run.stage == "": run.stage = "waiting for a gap between trains"
	SlowOrders.tell_drivers(run)

func end(run) -> void:
	run.tell(["driver", "desk"], "Line speed again %s." % run.place.where, "", "clear")
