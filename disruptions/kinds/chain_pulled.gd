extends "res://disruptions/kind.gd"
## Somebody pulls the alarm chain: the train brakes to a stand by itself. The guard, from the rear, and
## the assistant driver, from the engine, walk along it to the coach that shows, find out why, put the chain back,
## and the train goes on. It holds whatever the train happens to stand across.
const Lineside := preload("res://disruptions/lineside.gd")
const Places := preload("res://disruptions/places.gd")

const MOVING := 5.0          # m/s: no chain is pulled in a train that crawls or stands
const GIVE_UP := 1500.0      # no good moment in this time: nothing happens
const NO_CALL := 480.0      # a train that has made no call in this time has it pulled on the way
const SET_OUT := 45.0        # till both are down on the ballast
const WALK := 1.2            # m/s beside the train; by night slower
const CAUSES := ["a passenger had left his bag on the platform", "somebody was in the wrong train and wanted to get down", "a family was not all aboard when the train left",
	"somebody wanted to get down nearer home", "it was pulled by mistake with a suitcase", "nobody will say who pulled it"]

func _init() -> void: Lineside.read()
func id() -> String: return "chain_pulled"
func title() -> String: return "Alarm chain pulled"

func weight(w: RailWorld) -> float:
	var hour := Lineside.hour(w)
	return .5 if hour < 5.0 or hour > 23.0 else 1.5

## A train with passengers aboard, the likelier the more often it stops. The moment comes later (tick): mostly as
## it draws away from a station.
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var found := []
	var total := 0.0
	for t: Train in Places.running(w, ctx.get("train", "")):
		var tt = t.timetable
		if tt.index >= tt.stops.size() - 1: continue # on its way to its last call
		if preload("res://sim/stock/ported_stock.gd").light_engine(t.stock_kind): continue # nobody aboard to pull it
		var calls := 0
		for i in range(tt.index, tt.stops.size()):
			if tt.planned_arrival(i) < w.clock_seconds() + 3600.0: calls += 1
		var share := .5 + minf(calls, 8.0)
		if t.stock_kind.contains("vb"): share *= .2 # an alarm button, and somebody to talk to
		found.append([t.id, share])
		total += share
	if found.is_empty(): return {}
	var mark: float = ctx.rng.randf() * total
	for i in found.size():
		mark -= found[i][1]
		if mark <= 0.0 or i == found.size() - 1:
			return {train = found[i][0], moment = "leaving" if ctx.rng.randf() < .75 else "running", wait = ctx.rng.randf_range(15.0, 80.0)}
	return {}

func minutes(_rng: RandomNumberGenerator) -> float: return 1.0 # it ends itself (finish)
func can_end(_run) -> bool: return false

func begin(run) -> void:
	run.stage = "riding"
	run.data.moving = 0.0
	var t: Train = run.train(run.place.train)
	run.data.left = t.timetable.index if t != null and t.timetable != null and run.place.get("moment", "") == "leaving" and not t.timetable.at_stop else -1

func tick(run) -> void:
	var w: RailWorld = run.world()
	var t: Train = run.train(run.place.train)
	if t == null or t.lifecycle != "active" or t.path.is_empty():
		run.finish()
		return
	match run.stage:
		"riding": _riding(run, t)
		"stopping":
			if t.speed < .05: _stands(run, w, t)
		"looking":
			if run.now() >= run.data.until:
				run.stage = "resetting"
				run.data.until = run.now() + lerpf(60.0, 150.0, run.chance())
				run.data.cause = CAUSES[int(run.chance() * CAUSES.size()) % CAUSES.size()]
				run.tell(["driver"], "The guard has found it: %s; %s. He is putting the chain back." % [run.data.coach, run.data.cause], t.id, "info")
				run.tell(["desk"], "%s: the chain was pulled in %s; %s. Nobody is ill. It goes on in two or three minutes." % [t.id, run.data.coach, run.data.cause], t.id, "info")
		"resetting":
			if run.now() >= run.data.until: run.finish()

func _riding(run, t: Train) -> void:
	if run.lasted() > GIVE_UP or t.service_complete or t.timetable == null:
		run.finish()
		return
	if run.place.has("pull_on"):
		# A given place (a test, a scenario): as the front of the moving train is on that track.
		if t.path[0].edge != run.place.pull_on or t.speed < 1.0: return
	else:
		if t.timetable.at_stop or t.speed < MOVING or t.timetable.index == run.data.left and run.lasted() < NO_CALL: return
		run.data.moving += 1.0
		if run.data.moving < run.place.get("wait", 0.0): return
	run.stage = "stopping"
	run.stand(t.id, "the alarm chain was pulled", true)
	run.tell(["driver"], "Brake pipe pressure is falling by itself: somebody has pulled the alarm chain. Shut off power and let the train stand.", t.id)
	run.tell(["passengers"], "Somebody has pulled the alarm chain. The train is stopping.", t.id, "info")

func _stands(run, w: RailWorld, t: Train) -> void:
	var coaches := Lineside.coaches(t)
	var coach: Dictionary = coaches[int(run.chance() * coaches.size()) % coaches.size()]
	run.data.coach = coach.name
	run.data.car = coach.car
	run.data.from_front = coach.from_front
	run.data.stood = run.now()
	run.data.pace = WALK * (.75 if Lineside.dark(w) else 1.0)
	run.data.until = run.now() + SET_OUT + minf(coach.from_front, coach.from_rear) / run.data.pace
	run.stage = "looking"
	var where := Places.words(w, t.path[0].edge)
	var on := across(w, t)
	run.tell(["driver"], "Standing %s. Your assistant walks back along the train and the guard comes from the rear, to find the coach. Tell control, and wait." % where, t.id, "info")
	run.tell(["desk"], "%s stands %s: the alarm chain was pulled.%s About %d minutes." % [t.id, where, (" It stands %s." % on) if not on.is_empty() else "", ceili((run.data.until - run.now()) / 60.0) + 2], t.id)

## What it stands on that matters to others: "across points, where other trains must wait for it", "on a bridge", or "".
static func across(w: RailWorld, t: Train) -> String:
	for i in range(1, t.path.size()):
		if w.graph.switches.has(w.graph.exit_node(t.path[i].edge, t.path[i].dir)): return "across points, where other trains must wait for it"
	return Lineside.on_structure(w, t.path[0].edge, t.head_s)

func end(run) -> void:
	if not run.data.has("stood"): return # there was no good moment
	run.tell(["driver"], "The chain is back and the brake pipe is full again. The guard shows green: whistle and go on.", run.place.train, "clear")
	run.tell(["desk"], "%s: chain reset after %d minutes. It goes on." % [run.place.train, maxi(1, roundi((run.now() - run.data.stood) / 60.0))], run.place.train, "clear")
	run.tell(["passengers"], "All is well. The train goes on.", run.place.train, "clear")

func order(run, id: String) -> Dictionary:
	if id != run.place.train or run.stage in ["", "riding"]: return {}
	return {metres = 0.0, kmh = 0.0, text = "Alarm chain pulled: wait for the guard"}

func scene(run) -> Array:
	if run.stage in ["", "riding"]: return []
	var row := {what = "chain", train = run.place.train, stage = run.stage, car = run.data.get("car", -1), hiss = run.stage != "resetting"}
	if run.data.has("stood"):
		# Both walk towards the coach: metres behind the front of the train.
		var gone: float = maxf(0.0, run.now() - run.data.stood - SET_OUT) * run.data.pace
		row.assistant_at = minf(gone, run.data.from_front)
		row.guard_at = maxf(run.train(run.place.train).length - gone, run.data.from_front)
	return [row]
