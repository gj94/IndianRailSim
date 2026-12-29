extends "res://disruptions/kind.gd"
## A passenger is taken ill: the guard sends word ahead, help stands on the platform at the train's next call,
## and the train is held there some minutes. Kept light: somebody is looked after, and that is all.
const Lineside := preload("res://disruptions/lineside.gd")
const Places := preload("res://disruptions/places.gd")
const SOON := 20.0 * 60.0    # the next call is due within this

func id() -> String: return "passenger_ill"
func title() -> String: return "Passenger taken ill"
func weight(_w: RailWorld) -> float: return .7

## The call a train makes next (not the one it stands at).
static func _next(tt) -> int: return tt.index + (1 if tt.at_stop else 0)

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var now := w.clock_seconds()
	var trains := Places.running(w, ctx.get("train", "")).filter(func(t):
		if preload("res://sim/stock/ported_stock.gd").light_engine(t.stock_kind): return false # nobody aboard
		var tt = t.timetable
		var i := _next(tt)
		# Not its last call, where it stands anyway, nor one where the driver has to change ends.
		return i > 0 and i < tt.stops.size() - 1 and not tt.stops[i].get("reverse", false) and absf(tt.planned_arrival(i) - now) < SOON)
	if trains.is_empty(): return {}
	return {train = trains[ctx.rng.randi_range(0, trains.size() - 1)].id}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(4.0, 9.0) # at the station
func can_end(_run) -> bool: return false # it ends itself

func begin(run) -> void:
	var t: Train = run.train(run.place.train)
	run.data.held = run.ends_at() - run.now()
	if t == null or t.timetable == null or _next(t.timetable) >= t.timetable.stops.size() - 1 or t.timetable.stops[_next(t.timetable)].get("reverse", false):
		run.finish()
		return
	run.data.index = _next(t.timetable)
	var coaches := Lineside.coaches(t)
	var coach: Dictionary = coaches[int(run.chance() * coaches.size()) % coaches.size()]
	run.data.coach = coach.name
	run.data.car = coach.car
	run.stage = "on the way"
	var at: String = t.timetable.stops[run.data.index].name
	run.tell(["driver"], "A passenger in %s has been taken ill. Help will be on the platform at %s: run there as booked." % [coach.name, at], t.id)
	run.tell(["desk"], "%s: a passenger in %s has been taken ill. A doctor is called to %s; keep its road there clear. It will stand there a few minutes." % [t.id, coach.name, at], t.id)
	run.tell(["passengers"], "A passenger in %s has been taken ill. Is there a doctor on the train? Help is waiting at %s." % [coach.name, at], t.id, "info")

func tick(run) -> void:
	var t: Train = run.train(run.place.train)
	if t == null or t.lifecycle != "active" or t.timetable == null or run.lasted() > 3600.0:
		run.finish()
		return
	if run.stage == "on the way":
		if t.timetable.index > run.data.index or t.service_complete: run.finish() # run through, by a driver at the controls
		elif t.timetable.index == run.data.index and t.timetable.at_stop and t.speed < .01:
			run.stage = "with the doctor"
			run.data.until = run.now() + run.data.held
			run.stand(t.id, "a passenger is being looked after")
			run.tell(["driver", "passengers"], "The doctor is at %s. We wait until the passenger is looked after." % run.data.coach, t.id, "info")
	elif run.now() >= run.data.until: run.finish()

func end(run) -> void:
	if not run.data.has("until"): return
	run.tell(["driver", "desk"], "%s: the passenger is in good hands. The train may go on when its signal clears." % run.place.train, run.place.train, "clear")
	run.tell(["passengers"], "The passenger is in good hands. Thank you for waiting.", run.place.train, "clear")

func order(run, id: String) -> Dictionary:
	if id != run.place.train or run.stage != "with the doctor": return {}
	return {metres = 0.0, kmh = 0.0, text = "Wait: a passenger is being looked after"}

func scene(run) -> Array:
	if run.stage.is_empty(): return []
	return [{what = "ill", train = run.place.train, stage = run.stage, car = run.data.get("car", -1)}]
