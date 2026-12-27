extends "res://disruptions/blocked_line.gd"
## A tree has come down across one line of a double line. Men saw it up and roll the pieces aside; then trains run at
## line speed again (docs/chaos-core.md).

func id() -> String: return "chaos_tree"
func title() -> String: return "Tree across the line"
func what() -> String: return "tree"
## Trees fall in wind and wet ground.
func odds(_w: RailWorld, how: Dictionary) -> float: return .7 + 1.0 * float(how.get("rain", 0.0))
func shut_minutes() -> Array: return [8.0, 18.0]
func slow_minutes() -> Array: return [0.0, 0.0]
func metres(rng: RandomNumberGenerator) -> float: return rng.randf_range(8.0, 14.0)

func why() -> String: return "a tree lies across the line ahead"
func waits_for(_run) -> String: return "We are waiting because a tree has fallen across the line ahead. It is being sawn up; we go on as soon as the line is clear."
func said_shut(run) -> String:
	return "A tree lies across the line %s, towards %s. Men with a saw are at it, for %s. Trains towards %s are held at %s or before; the line the other way works as usual." % [run.place.where, run.place.towards, about(run.data.opens - run.now()), run.place.towards, held_name(run)]
func said_over(run) -> String:
	return "The tree %s is off the line. Trains towards %s run at line speed again." % [run.place.where, run.place.towards]

func sight(w: RailWorld, run, event: Dictionary, row: Dictionary) -> void:
	super(w, run, event, row)
	row.done = cleared(run)
