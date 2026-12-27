extends "res://disruptions/kind.gd"
## A fault the driver can find and mend. The engine gives no power (or the brakes hold); the
## driver reads his instruments, and tries what they point to. The right thing first costs a
## minute or a few; each wrong one costs its own time. An AI driver does it by himself, and so
## does the assistant of a player who has tried nothing for a while: it always ends.
##
## For a screen: shows(run) is what the instruments show, offers(run) what can be tried now,
## attempt(run, id) tries it, doing(run) what goes on.
const Engines := preload("res://disruptions/engines.gd")
## What can be tried: what the driver reads, what he is told while it goes on, seconds, and
## whether the train must stand for it.
const ACTIONS := {
	reset_breaker = {text = "Close the main breaker again", doing = "Closing the main breaker", seconds = 40.0, stand = false},
	other_pantograph = {text = "Lower this pantograph and raise the other", doing = "Changing over the pantographs", seconds = 60.0, stand = false},
	reset_relay = {text = "Reset the protection relay", doing = "Resetting the protection relay", seconds = 40.0, stand = false},
	cool_engine = {text = "Let the engine run without load until it has cooled", doing = "The engine cools", seconds = 360.0, stand = false},
	restart_engine = {text = "Prime the fuel and start the engine again", doing = "Starting the engine", seconds = 180.0, stand = true},
	cut_out = {text = "Cut out the motors that show the fault", doing = "Cutting out the motors", seconds = 150.0, stand = true},
	restart_control = {text = "Switch the control computer off and on", doing = "The control computer starts again", seconds = 300.0, stand = true},
	check_doors = {text = "Find the door that does not show closed", doing = "Looking at the doors", seconds = 240.0, stand = true},
	walk_brakes = {text = "Walk along the train and look at the brakes", doing = "Walking along the train", seconds = 480.0, stand = true}}
## The order a driver goes through them when he does not know better: the quickest first.
const ORDER := {
	electric = ["reset_breaker", "other_pantograph", "cut_out", "restart_control", "walk_brakes"],
	pair = ["reset_breaker", "other_pantograph", "restart_control", "walk_brakes"],
	diesel = ["reset_relay", "restart_engine", "cut_out", "cool_engine", "walk_brakes"],
	demu = ["reset_relay", "restart_engine", "cool_engine", "walk_brakes"],
	memu = ["reset_breaker", "other_pantograph", "cut_out", "walk_brakes"],
	vande = ["reset_breaker", "other_pantograph", "check_doors", "restart_control", "walk_brakes"]}
## The cause goes by what mends it. SIGNS: what the instruments show.
const SIGNS := {
	reset_breaker = "No power. The line voltmeter reads 25 kV, and the lamp shows the main breaker open.",
	other_pantograph = "No power. The line voltmeter reads nothing, but the signaller says the wire is live.",
	reset_relay = "The engine runs but gives no power. The lamp of the protection relay is lit.",
	cool_engine = "The engine has cut back to idling. The water is too hot.",
	restart_engine = "The diesel engine has stopped. The fuel gauge reads no pressure.",
	cut_out = "The power goes off again each time it is taken. The lamp of one group of motors is lit.",
	restart_control = "No power. The breaker is closed, but the screen of the control computer is blank.",
	check_doors = "No power. The breaker is closed, but one door does not show closed.",
	walk_brakes = "The brake pipe does not fill, and the brakes hold."}
const READ := 60.0        # an AI driver takes this long to stop and think
const BETWEEN := 20.0     # and this between two tries
const PATIENCE := 150.0   # a player who tries nothing: his assistant goes on by himself
const PLACE_WAIT := 180.0 # an AI train rolls on this long at most to stand clear of points
const LONGEST := 120.0    # minutes; it is mended long before
const LIMP_MINUTES := [15.0, 35.0] # with motors cut out, to the fitter

func id() -> String: return "engine_fault"
func title() -> String: return "Engine fault"
func weight(_w: RailWorld) -> float: return 1.5
func own_fault() -> Array: return ["few", "bad"]

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var t := Engines.draw(w, ctx)
	if t == null: return {}
	var causes: Array = ORDER[Engines.sort(t)]
	return {train = t.id, cause = causes[ctx.rng.randi_range(0, causes.size() - 1)]}

func minutes(_rng: RandomNumberGenerator) -> float: return LONGEST

func begin(run) -> void:
	var t := Engines.under_way(run)
	if t == null: return run.finish()
	var known: Array = ORDER[Engines.sort(t)]
	if run.place.get("cause", "") not in known: run.state.place.cause = known[0]
	run.data.merge({tried = [], doing = "", until = 0.0, next_try = run.now() + READ, plan = _plan(run, known)})
	run.stage = "looking for the fault"
	run.reduce_power(t.id, 0.0)
	if run.place.cause == "walk_brakes": run.stand(t.id, "its brakes hold", true)
	else: run.unreliable(t.id, "its engine gives no power")
	run.tell(["driver"], shows(run) + " Find the fault: what the instruments show is where to begin.", t.id)
	run.tell(["desk"], "%s %s: %s. The driver looks for the fault." % [t.id, Engines.where(run.world(), t), "its brakes hold" if run.place.cause == "walk_brakes" else "its engine gives no power"], t.id)
	run.tell(["passengers"], "There is a fault on our train. The driver is looking for it. We are sorry for the delay.", t.id)

## What a driver tries by himself, in order: mostly the right thing at once, sometimes one or
## two of the usual ones before it.
func _plan(run, known: Array) -> Array:
	var luck: float = run.chance()
	var wrong: int = 0 if luck < .5 else (1 if luck < .85 else 2)
	# (Nobody walks along the train for a lamp, or resets a breaker for brakes that hold.)
	var likely: Array = [] if run.place.cause == "walk_brakes" else known.filter(func(a): return a != run.place.cause and a != "walk_brakes")
	return likely.slice(0, wrong) + [run.place.cause]

func tick(run) -> void:
	var t := Engines.under_way(run)
	if t == null: return run.finish()
	if run.data.get("limping", false): return
	if t.speed < Engines.DEAD_SPEED and not str(run.data.doing).is_empty() and run.data.until - run.now() > 120.0: Engines.give_roads_back(run, t)
	if not str(run.data.doing).is_empty():
		if run.now() >= run.data.until: _tried(run, t)
		return
	var mine: bool = Engines.own(run.world(), t)
	if run.now() < run.data.next_try + (PATIENCE - READ if mine else 0.0): return
	var left: Array = run.data.plan.filter(func(a): return a not in run.data.tried)
	# (The assistant of a player who tries nothing has read the instruments.)
	var action: String = left[0] if not left.is_empty() and not mine else str(run.place.cause)
	if ACTIONS[action].stand and t.speed > Engines.DEAD_SPEED:
		# An AI driver brakes to a stand, clear of points if he soon can; a player's train rolls
		# to one, without power.
		if not mine and (Engines.can_stop_here(run.world(), t) or t.speed < 3.0 or run.now() > run.data.next_try + PLACE_WAIT):
			run.stand(t.id, "its driver looks for a fault")
		return
	if mine: run.tell(["driver"], "Your assistant goes on by himself: %s." % str(ACTIONS[action].text).to_lower(), t.id, "info")
	_start(run, t, action)

func _start(run, t: Train, action: String) -> void:
	run.data.doing = action
	run.data.until = run.now() + ACTIONS[action].seconds
	run.stage = str(ACTIONS[action].doing).to_lower()
	if ACTIONS[action].stand: run.stand(t.id, "its driver looks for a fault")
	run.tell(["driver"], "%s: about %s." % [ACTIONS[action].doing, words_for(ACTIONS[action].seconds)], t.id, "info")

func _tried(run, t: Train) -> void:
	var action: String = run.data.doing
	run.data.doing = ""
	run.data.tried.append(action)
	run.data.next_try = run.now() + BETWEEN
	run.stage = "looking for the fault"
	if action != run.place.cause:
		run.tell(["driver"], "No change. " + shows(run), t.id)
		return
	var full: bool = action != "cut_out"
	run.lift("standing"); run.lift("unreliable"); run.lift("train_power")
	Engines.forget_roads(run)
	run.tell(["passengers"], "The fault is mended. We are on our way again.", t.id, "clear")
	if full:
		run.tell(["driver", "desk"], "%s: the fault is mended. Go on." % t.id, t.id, "clear")
		run.finish()
		return
	run.data.limping = true
	run.stage = "going on with less power"
	Engines.limp(run, t, .67)
	run.end_in(lerpf(LIMP_MINUTES[0], LIMP_MINUTES[1], run.chance()))
	run.tell(["driver", "desk"], "%s: the bad motors are cut out. Go on with the others, at %d km/h at most, to a station with a fitter." % [t.id, roundi(Engines.limping_kmh(.67))], t.id, "clear")

func can_end(run) -> bool: return run.data.get("limping", false) and Engines.at_a_call(run.train(run.place.train))

func end(run) -> void:
	if run.data.get("limping", false) and Engines.under_way(run) != null:
		run.tell(["driver", "desk"], "%s: the fitter has put the motors right. It has its full power again." % run.place.train, run.place.train, "clear")

# --- for a screen --------------------------------------------------------------------

func shows(run) -> String: return SIGNS[run.place.cause]

## What the driver can try now: [{id, text, seconds, stand}]; [] while something goes on, or
## when it is mended.
func offers(run) -> Array:
	var t := Engines.under_way(run)
	if t == null or run.phase != "active" or run.data.get("limping", false) or run.state.finished or not str(run.data.get("doing", "")).is_empty(): return []
	return ORDER[Engines.sort(t)].filter(func(a): return a not in run.data.tried).map(func(a): return {id = a, text = ACTIONS[a].text, seconds = ACTIONS[a].seconds, stand = ACTIONS[a].stand})

## What goes on: {text, left: seconds}, or {}.
func doing(run) -> Dictionary:
	var action := str(run.data.get("doing", ""))
	return {} if action.is_empty() else {text = ACTIONS[action].doing, left = maxf(0.0, run.data.until - run.now())}

## The driver tries this. {ok, reason}.
func attempt(run, action: String) -> Dictionary:
	if not offers(run).any(func(o): return o.id == action): return {ok = false, reason = "That cannot be tried now"}
	var t := Engines.under_way(run)
	if ACTIONS[action].stand and t.speed > Engines.DEAD_SPEED: return {ok = false, reason = "Stop the train first"}
	_start(run, t, action)
	return {ok = true, reason = ""}

static func words_for(seconds: float) -> String:
	return "%d seconds" % roundi(seconds) if seconds < 90.0 else "%d minutes" % ceili(seconds / 60.0)
