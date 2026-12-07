extends RefCounted
## How long the sim keeps a train at each stop for its passengers: the sim's own
## exchange (sim/passenger_service.gd: doors, alighters, then boarders, by
## coach and door, from the train's seeded riders) replayed call by call for one
## service, without a railway. The sim releases a train no earlier than the end
## of this exchange, so a dwell booked shorter makes it leave late.
const Passengers := preload("res://sim/passenger_service.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

static var _memo := {}

## Seconds of exchange at each stop of a service `id` of `stock` (and `rake`) whose stops
## are at stations with `major` flags (true at a major station), in order. The
## first stop's is the boarding before departure (it begins a minute before),
## the last's the alighting.
static func exchanges(id: String, stock: String, major: Array, rake: String = "") -> Array:
	var key := "%s|%s|%s|%s" % [id, stock, rake, ",".join(major.map(func(x): return "1" if x else "0"))]
	if _memo.has(key):return _memo[key]
	var t := Train.new(id, 1.0)
	Stock.configure(t, stock, rake)
	t.timetable = {stops = major}
	Passengers.setup(t)
	var out := []
	var p: Dictionary = t.passengers
	for call in major.size():
		if p.is_empty():
			out.append(0.0)
			continue
		Passengers._begin(t, call, major.size(), {road = "", side = 1, major = bool(major[call]), name = ""})
		out.append(float(p.duration))
		for e: Dictionary in p.events:
			if e.kind == "alight":p.cars[e.car].seats[e.seat] = -1
			Passengers._finish(p, e)
		p.events = []
	t.timetable = null
	if _memo.size() > 4096:_memo.clear()
	_memo[key] = out
	return out
