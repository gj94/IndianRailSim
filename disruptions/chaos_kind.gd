extends "res://disruptions/kind.gd"
## What the chaos kinds need beside a disruption's own methods (docs/chaos-core.md). chaos.gd asks these. A kind
## that extends another one (chaos_signal, chaos_cattle) has the same methods without extending this.
const Chaos := preload("res://disruptions/chaos.gd")
const Places := preload("res://disruptions/places.gd")

## Never drawn by "A few" or "A bad day".
func weight(_w: RailWorld) -> float: return 0.0
func longest() -> float: return Chaos.CAP * 60.0
## The word of the contract: "works".
func what() -> String: return ""
## How often it is drawn beside the other chaos kinds. how: {weather, most ...}.
func odds(_w: RailWorld, _how: Dictionary) -> float: return 1.0
## A place on this piece of the way (chaos.gd way()), or {}: with edge, s, dir, metres, side, seed, where, minutes and
## `lasts`: the minutes of it that hold trains up. how.most: over within so many; how.like: a place whose lengths to take.
func site(_w: RailWorld, _leg: Dictionary, _rng: RandomNumberGenerator, _how: Dictionary) -> Dictionary: return {}
## "" when it may begin now at this place, else why not.
func hinders(_w: RailWorld, _place: Dictionary) -> String: return ""
## Fills in the row of scenes(); `run` null: it is over.
func sight(_w: RailWorld, _run, _event: Dictionary, _row: Dictionary) -> void: pass
## What sight() works out once for an event, before anybody looks (Chaos.ready()).
func ready(_chaos, _w: RailWorld, _event: Dictionary) -> void: pass

## For whoever asks for it by name (tests, --dev-chaos-now): ahead of a running train.
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	return ahead(self, w, ctx)

static func ahead(kind, w: RailWorld, ctx: Dictionary, nearest: float = 3000.0) -> Dictionary:
	var ways := Places.track_ahead(w, ctx, nearest, 20000.0).filter(func(a): return Places.station(w, a.edge).is_empty() and w.graph.edges[a.edge].length > 150.0)
	for _try in 10:
		if ways.is_empty(): break
		var on: Dictionary = ways.pop_at(ctx.rng.randi_range(0, ways.size() - 1))
		var length: float = w.graph.edges[on.edge].length
		var place: Dictionary = kind.site(w, {edge = on.edge, dir = on.dir, from = w.graph.entry_s(on.edge, on.dir), at = 0.0, length = length, clock = w.clock_seconds(), takes = 60.0, call = 0, open = true}, ctx.rng, {weather = {}, most = Chaos.CAP})
		if not place.is_empty(): return place
	return {}
