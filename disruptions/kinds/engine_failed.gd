extends "res://disruptions/kind.gd"
## The engine has failed for good. The driver lets the train come to a stand clear of points, and
## it stands there until help comes: a relief engine from the nearest depot, or, when the desk
## does not want one sent, fitters by road who get it to move again. It is then worked, slowly, to
## the first station where others can go round it, stands aside there while a fresh engine is
## put on, and goes on its way.
##
## The relief engine is time, not a train on the map: it takes as long as its way is, and is told
## of, not seen. What a real one would need: docs/disruptions/loco.md.
##
## With "A few" the failing engine holds out till the next booked stop where others can go round the
## train: out on the line everything behind it stands for an hour (an ordinary day, 25 Dec 2026).
const Engines := preload("res://disruptions/engines.gd")
const Places := preload("res://disruptions/places.gd")
const FAILING_SHARE := .4
const FAILING_LONGEST := 480.0 # it stands wherever it is after this long
const NURSED_LONGEST := 2400.0 # no such stop after this long: the engine has held out
const GET_READY := 12.0        # minutes till the relief engine leaves its depot
const RELIEF_KMH := 45.0       # and its speed on the way, with waits (assumed)
const ROUNDABOUT := 1.2        # the way by rail, over the straight line
const RELIEF_MINUTES := [18.0, 50.0]
const FITTERS_MINUTES := [35.0, 55.0]
const COUPLE := 8.0            # minutes to couple up and try the brakes
const HAULED_KMH := 40.0       # assumed: a failed train with its relief engine
const PATCHED_KMH := 25.0      # patched up by fitters, on what power it has
const PATCHED_SHARE := .35
const CHANGE := 15.0           # minutes for the fresh engine, aside
const HAULED_LONGEST := 45.0   # minutes; with no station to stand aside at it simply goes on
const WHY := {
	electric = "The main transformer has failed. This engine will not move again today.",
	pair = "The front engine has failed and has shut the rear one down. This train will not move by itself.",
	diesel = "The diesel engine has seized. It will not start again.",
	demu = "The diesel engines have shut down and will not start again.",
	memu = "The main transformer has failed. This unit will not move by itself.",
	vande = "The train's control system has failed altogether. This train will not move by itself."}

func id() -> String: return "engine_failed"
func title() -> String: return "Train failed on the line"
func weight(_w: RailWorld) -> float: return .5
func own_fault() -> Array: return ["bad"]
func heavy() -> bool: return true

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	# Not a train close to the end of its run: there is nothing to clear it to.
	var t := Engines.draw(w, ctx, func(x): return x.timetable.index < x.timetable.stops.size() - 1)
	return {} if t == null else {train = t.id}

func minutes(_rng: RandomNumberGenerator) -> float: return 170.0 # it ends itself, below

func begin(run) -> void:
	var t := Engines.under_way(run)
	if t == null: return run.finish()
	run.stage = "failing"
	run.reduce_power(t.id, FAILING_SHARE)
	run.data.nursed = run.control().mode == "few"
	run.tell(["driver"], "The engine is failing. " + ("It may last to the next stop where others can pass you: help is asked for there." if run.data.nursed else "Let the train run to a place clear of points and stop there."), t.id)
	run.tell(["desk"], "%s %s reports that its engine is failing.%s" % [t.id, Engines.where(run.world(), t), " It tries to reach a stop where others can pass it." if run.data.nursed else ""], t.id)

func tick(run) -> void:
	var w: RailWorld = run.world()
	var t := Engines.under_way(run)
	if t == null:
		# At its last call before the engine was changed: the shunting engine takes the coaches.
		return run.finish()
	match run.stage:
		"failing" when run.data.get("nursed", false):
			if Engines.at_a_call(t) and Engines.others_can_pass(w, t): _fail(run, t)
			elif run.lasted() > NURSED_LONGEST:
				run.tell(["driver", "desk"], "The engine of %s has held out and has its power again. It is looked at after the run." % t.id, t.id, "clear")
				run.finish()
		"failing":
			if t.timetable.at_stop and t.speed < Engines.DEAD_SPEED or Engines.can_stop_here(w, t) or run.lasted() > FAILING_LONGEST: _fail(run, t)
		"stopping":
			if t.speed < Engines.DEAD_SPEED: _call_for_help(run, t)
		"waiting for an answer", "help is on its way":
			Engines.give_roads_back(run, t)
			if run.data.has("left") and run.now() >= run.data.left:
				run.data.erase("left")
				run.tell(["driver", "desk"], "The relief engine for %s has left %s." % [t.id, run.data.depot], t.id, "info")
			if run.data.has("arrives") and run.now() >= run.data.arrives:
				run.data.erase("arrives")
				run.data.ready = run.now() + (COUPLE if run.data.help == "engine" else 0.0) * 60.0
				run.stage = "coupling up"
				if run.data.help == "engine": run.tell(["driver", "desk"], "The relief engine has reached %s. It is coupled up and the brakes are tried: about %d minutes." % [t.id, roundi(COUPLE)], t.id, "info")
		"coupling up":
			Engines.give_roads_back(run, t)
			if run.now() >= run.data.ready: _set_off(run, t)
		"on its way to a station": _look_for_a_road(run, w, t)
		"standing aside":
			if run.now() < run.data.ready: return
			run.tell(["driver", "desk"], "%s has a fresh engine. Go on." % t.id, t.id, "clear")
			run.tell(["passengers"], "Our train has a new engine. We are on our way again.", t.id, "clear")
			run.finish()

func can_end(_run) -> bool: return false

## For a screen: the clock when it should be over; -1 while nobody can say.
func expected(run) -> float: return float(run.data.ready) if run.stage == "standing aside" else -1.0

func _fail(run, t: Train) -> void:
	run.stage = "stopping"
	run.reduce_power(t.id, 0.0)
	run.stand(t.id, "its engine has failed")
	run.tell(["driver"], WHY[Engines.sort(t)] + (" Stop now." if t.speed > Engines.DEAD_SPEED else ""), t.id)

func _call_for_help(run, t: Train) -> void:
	var w: RailWorld = run.world()
	var where := Engines.where(w, t)
	run.stage = "waiting for an answer"
	# Trains are kept at the station behind, not in the section behind it; those in it already wait there.
	if Places.station(w, t.path[0].edge).is_empty():
		run.state.place.edges = Places.section(w, t.path[0].edge)
		run.close(run.place.edges, "%s has failed %s" % [t.id, where])
	var depot := Engines.nearest_depot(w, t)
	run.data.depot = depot.name if not str(depot.name).is_empty() else "its depot"
	run.data.minutes = clampf(GET_READY + depot.km * ROUNDABOUT / RELIEF_KMH * 60.0, RELIEF_MINUTES[0], RELIEF_MINUTES[1])
	run.tell(["passengers"], "Our engine has failed. We wait for another one. This will take the best part of an hour; we are very sorry.", t.id)
	run.ask("relief", t.id, "%s has failed %s and cannot move. Send a relief engine from %s (about %d minutes)? If not, fitters go out by road; that takes longer." % [t.id, where, run.data.depot, roundi(run.data.minutes + COUPLE)], 60.0)

func answered(run, request: Dictionary) -> void:
	if request.what != "relief" or run.stage != "waiting for an answer": return
	var engine: bool = request.answer == "given"
	run.data.help = "engine" if engine else "fitters"
	var takes: float = run.data.minutes if engine else lerpf(FITTERS_MINUTES[0], FITTERS_MINUTES[1], run.chance())
	run.data.arrives = run.now() + takes * 60.0
	if engine: run.data.left = run.now() + GET_READY * 60.0
	run.stage = "help is on its way"
	run.tell(["driver", "desk"], ("A relief engine is sent to %s: about %d minutes." if engine else "Fitters are on their way to %s by road: about %d minutes till it can move.") % [run.place.train, roundi(takes)], run.place.train, "info")

func _set_off(run, t: Train) -> void:
	var engine: bool = run.data.help == "engine"
	if Engines.others_can_pass(run.world(), t):
		# It failed at a station: nothing to clear, the engine that came is its new one.
		run.tell(["driver", "desk"], "%s can go on%s." % [t.id, " with the engine that was sent" if engine else ": the fitters have mended it"], t.id, "clear")
		run.finish()
		return
	run.stage = "on its way to a station"
	run.data.off = run.now()
	run.lift("standing"); run.lift("closed"); run.lift("train_power")
	Engines.forget_roads(run)
	run.limit_train(t.id, HAULED_KMH if engine else PATCHED_KMH)
	if not engine: run.reduce_power(t.id, PATCHED_SHARE)
	run.tell(["driver", "desk"], "%s can move again%s, at %d km/h at most, to the next station where others can pass it." % [t.id, " with the relief engine" if engine else "", roundi(HAULED_KMH if engine else PATCHED_KMH)], t.id, "info")
	run.tell(["passengers"], "We go on slowly to the next station, where our train gets a fresh engine.", t.id, "info")

## The first road with another beside it: the train is kept there. Its starter is held, for the
## dispatcher may have set the road on already.
func _look_for_a_road(run, w: RailWorld, t: Train) -> void:
	if t.speed < Engines.DEAD_SPEED and (t.path[0].edge == run.data.get("road", "") or t.timetable.at_stop and Engines.others_can_pass(w, t)):
		run.stage = "standing aside"
		run.data.ready = run.now() + CHANGE * 60.0
		run.stand(t.id, "it gets a fresh engine")
		run.lift("signals"); run.lift("unreliable")
		run.tell(["driver", "desk"], "%s stands aside %s and gets a fresh engine: about %d minutes." % [t.id, Engines.where(w, t), roundi(CHANGE)], t.id, "info")
		return
	if run.data.has("road"):
		# The road into it was taken back: look again.
		if not t.path.any(func(p): return p.edge == run.data.road) and Engines.side_road(w, t).get("road", "") != run.data.road:
			run.data.erase("road")
			run.lift("signals"); run.lift("unreliable")
		return
	var found := Engines.side_road(w, t)
	if not found.is_empty():
		run.data.road = found.road
		run.unreliable(t.id, "it is to stand aside for a fresh engine")
		run.hold_signal(found.starter, "%s stands aside here" % t.id)
	elif run.now() - run.data.off > HAULED_LONGEST * 60.0:
		run.tell(["driver", "desk"], "%s goes on with its relief engine at its usual speed." % t.id, t.id, "clear")
		run.finish()
