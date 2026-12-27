extends "res://disruptions/kind.gd"
## The example kind (docs/disruptions/base.md): one signal stays at danger for some
## minutes. Trains stop at it, are given an authority and pass with caution; the base does
## all of that once the signal is held.
const Places := preload("res://disruptions/places.gd")

func id() -> String: return "signal_held"
func title() -> String: return "Signal at danger"
## Never drawn: signal_failed is the real one of this. Tests ask for it by name.
func weight(_w: RailWorld) -> float: return 0.0
func example() -> bool: return true

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var signals := Places.signals_ahead(w, ctx)
	if signals.is_empty(): return {}
	var chosen: Dictionary = signals[ctx.rng.randi_range(0, signals.size() - 1)]
	return {signal_id = chosen.signal_id, where = Places.words(w, w.signals[chosen.signal_id].edge)}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(8.0, 20.0)

func begin(run) -> void:
	run.hold_signal(run.place.signal_id, "it does not clear")
	run.tell(["desk"], "Signal %s %s does not clear. The maintainer is on his way." % [run.place.signal_id, run.place.where])
	run.tell(["passengers"], "Trains are running late %s because of a signal failure." % run.place.where)

func end(run) -> void:
	run.tell(["driver", "desk"], "Signal %s %s works again." % [run.place.signal_id, run.place.where], "", "clear")
