extends "res://disruptions/chaos.gd"
## The chaos of several services on one day (run C of docs/chaos-mode-plan.md): harder than play ever is, where there is one
## service with it. Each has its own plan and goes by its own train; two are never nearer than APART_KM at once.
const APART_KM := 30.0

class Part extends "res://disruptions/chaos.gd":
	var all: WeakRef
	func busy(w: RailWorld, event: Dictionary) -> bool:
		var here := w.graph.position(event.place.edge, event.place.s)
		return control().runs.any(func(r): return w.graph.position(r.place.edge, r.place.s).distance_to(here) < APART_KM * 1000.0)

var parts: Array = []

## Adds the plan of one more service. "" or why not.
func join(w: RailWorld, id: String, options: Dictionary) -> String:
	var part := Part.new(control())
	part.all = weakref(self)
	var why := part.begin(w, id, options)
	if why.is_empty(): parts.append(part)
	return why

func whose(number: int):
	for part in parts:
		if not part.of(number).is_empty(): return part
	return self
func of(number: int) -> Dictionary:
	for part in parts:
		var event: Dictionary = part.of(number)
		if not event.is_empty(): return event
	return {}
func step(w: RailWorld) -> void:
	for part in parts: part.step(w)
func ended(run) -> void: whose(run.number()).ended(run)
func adopt(_run) -> void: pass
