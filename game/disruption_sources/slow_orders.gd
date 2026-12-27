extends RefCounted
## The driver's paper of slow stretches (disruptions/slow_orders.gd, next/gw-slow), as rows for
## the card. Nothing without that file: the base's own limits are shown then.
const FILE := "res://disruptions/slow_orders.gd"
const FROM := 6000.0 # metres before a stretch at which it is worth a row
var _orders

func usable() -> bool:
	if ResourceLoader.exists(FILE): _orders = load(FILE)
	return _orders != null

func driver(w: RailWorld, id: String) -> Array:
	var t: Train = w.trains[id]
	var under: Dictionary = _orders.under(w, t)
	for order: Dictionary in _orders.list(w, id):
		if not order.in_force or not (under.is_empty() or order.run == under.run) or order.ahead > FROM: continue
		var Facts := load("res://game/disruption_facts.gd")
		# How far it still goes the base works out (key "limit"); this has its own words for why.
		var row: Dictionary = Facts._limit(w, w.disruptions, t)
		if row.is_empty(): return []
		# (Its own speed, not the order's: one that was lowered while he is on it is for those after him.)
		row.merge({run = order.run, title = "%d km/h %s" % [row.kmh, order.where], text = Facts._upper(str(order.why)) + "."}, true)
		return [row]
	return []
