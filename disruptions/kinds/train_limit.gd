extends "res://disruptions/kind.gd"
## One train that may not run at its speed for a while: something is wrong with a coach. Its driver
## keeps to the lower speed; the dispatcher reckons with a slow train and gives it the place of one, so faster
## trains are let by. At a station where it stands, after its time, the coach is put right.
const Places := preload("res://disruptions/places.gd")

const FAULTS := [
	{why = "a wheel of one coach has a flat spot", fixed = "The flat wheel has been looked at and may run", kmh = 60.0},
	{why = "a spring of one coach is broken", fixed = "The broken spring is packed", kmh = 50.0},
	{why = "the brakes of two coaches do not work and are shut off", fixed = "All coaches brake again", kmh = 75.0},
]
## Its place among the trains while it is slow: behind every express, before the stopping trains.
const PLACE := 40

func id() -> String: return "train_limit"
func title() -> String: return "Train may only run slowly"
func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(35.0, 80.0)

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	# With some way still to go, and used to a higher speed.
	var trains := Places.running(w, ctx.train).filter(func(t): return t.max_speed > 80.0 / 3.6 and t.odometer > 500.0 and _to_go(w, t) > 2400.0)
	if trains.is_empty(): trains = Places.running(w, ctx.train).filter(func(t): return t.max_speed > 80.0 / 3.6) if ctx.control.mode == "one" else []
	if trains.is_empty(): return {}
	var fault: int = ctx.rng.randi_range(0, FAULTS.size() - 1)
	return {train = trains[ctx.rng.randi_range(0, trains.size() - 1)].id, fault = fault}

static func _to_go(w: RailWorld, t: Train) -> float:
	return t.timetable.planned_arrival(t.timetable.stops.size() - 1) - w.clock_seconds()

func begin(run) -> void:
	var fault: Dictionary = FAULTS[run.place.fault]
	run.limit_train(run.place.train, fault.kmh)
	run.rank_train(run.place.train, PLACE)
	run.stage = "%d km/h" % roundi(fault.kmh)
	run.tell(["driver"], "Not faster than %d km/h from now on: %s." % [roundi(fault.kmh), fault.why], run.place.train)
	run.tell(["desk"], "%s may run at %d km/h only: %s. Let faster trains by." % [run.place.train, roundi(fault.kmh), fault.why], run.place.train)
	run.tell(["passengers"], "This train runs more slowly for now: %s." % fault.why, run.place.train)

func tick(run) -> void:
	var t: Train = run.train(run.place.train)
	if t == null or t.lifecycle != "active" or t.service_complete: run.finish()

## Put right where the train stands at a station.
func can_end(run) -> bool:
	var t: Train = run.train(run.place.train)
	return t == null or t.timetable == null or t.timetable.at_stop

func end(run) -> void:
	var t: Train = run.train(run.place.train)
	if t == null or t.lifecycle != "active" or t.service_complete: return
	run.tell(["driver", "desk", "passengers"], "%s. %s may run at its usual speed again." % [FAULTS[run.place.fault].fixed, run.place.train], run.place.train, "clear")
