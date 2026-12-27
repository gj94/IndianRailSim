extends "res://disruptions/kind.gd"
## A level crossing's gate will not close. Until it is mended every train is told, comes on slowly, stops
## short of the road, and passes at a walking pace once the gateman has stopped the road by hand.
##
## The game's signals know nothing of its level crossings (they are not interlocked), so this is done
## as at a gate that is not: by a caution order to every driver, not by a signal at danger. No
## signal, route or point changes, and a train always stops before the road, so no road
## vehicle is ever in its way.
const Lineside := preload("res://disruptions/lineside.gd")
const Places := preload("res://disruptions/places.gd")

const SHORT := 30.0          # metres before the road at which a train stands
const NEAR := 150.0          # standing this near is standing at it
const WALK_KMH := 8.0
const PAST := 20.0           # over the road by this much, the engine may take the train on
const FIRST := [60.0, 130.0] # seconds to stop the road by hand, the gateman alone
const LATER := [20.0, 45.0]  # with chains and a second man, after HELP
const HELP := 600.0
const ALONE := "the gateman is alone"
const HELPED := "two men with chains"
const CAUSES := ["a lorry has bent the boom", "the winch rope has parted", "the gate lock has jammed", "the winding gear has stuck"]
## Busy roads wear their gates out, and have vehicles to run into them.
const ROADS := {trunk = 5.0, primary = 4.0, secondary = 3.0, tertiary = 2.0}

func _init() -> void: Lineside.read()
func id() -> String: return "crossing_fails"
func title() -> String: return "Level crossing gate failed"

func weight(w: RailWorld) -> float:
	if not w.scenery.get("geographic", false): return 0.0
	var hour := Lineside.hour(w)
	return .3 if hour < 6.0 or hour > 21.0 else .9

## A crossing that running trains come to in the next minutes.
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var found := []
	var total := 0.0
	for ahead: Dictionary in Places.track_ahead(w, ctx, 2500.0, 15000.0):
		for row: Dictionary in Lineside.crossings_on(w, ahead.edge):
			var share: float = ROADS.get(row.highway, 1.0)
			found.append([row, ahead.edge, share])
			total += share
	if found.is_empty(): return {}
	var mark: float = ctx.rng.randf() * total
	for i in found.size():
		mark -= found[i][2]
		if mark <= 0.0 or i == found.size() - 1: return place(w, found[i][0], found[i][1])
	return {}

## The place for one crossing (a row of Lineside.crossings_on) on `edge`.
static func place(w: RailWorld, row: Dictionary, edge: String) -> Dictionary:
	var tracks := Lineside.tracks_across(w, row.at, row.road, row.reach, row.y)
	return {crossing = row.id, number = row.number, edge = edge, edges = tracks.keys(), tracks = tracks, where = Places.words(w, edge)}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(20.0, 45.0)

func _name(run) -> String: return "Level crossing %d %s" % [run.place.number, run.place.where]

func begin(run) -> void:
	run.data.cause = CAUSES[int(run.chance() * CAUSES.size()) % CAUSES.size()]
	run.stage = ALONE
	run.data.stopped = false
	for row in Lineside.comers(run, 200.0):
		# It was shut for a train as near as this: it failed when it was opened after it.
		if row[1] < maxf(400.0, Lineside.to_stop(row[0])): row[2].state = "past"
	run.tell(["desk"], "%s: the gate will not close, %s. Trains are told to stop short of it and to go over at a walking pace once the gateman has stopped the road. A fitter is on his way." % [_name(run), run.data.cause])

func tick(run) -> void:
	if run.stage == ALONE and run.lasted() >= HELP:
		run.stage = HELPED
		run.tell(["desk"], "%s: a second man has come with chains; the road is stopped more quickly now." % _name(run), "", "info")
	var rows := Lineside.comers(run, 200.0)
	for row in rows: _train(run, row[0], row[1], row[2])
	run.data.stopped = rows.any(func(row): return row[2].state == "going")

func _train(run, t: Train, metres: float, known: Dictionary) -> void:
	if known.state == "":
		known.state = "coming"
		run.tell(["driver"], "Caution order: the gate of level crossing %d %s will not close. Whistle for it, stop short of the road, and wait for the gateman." % [run.place.number, run.place.where], t.id)
	if known.state in ["coming", "waiting"]:
		if metres < 0.0:
			# Only a driver at the controls gets here.
			known.state = "past"
			Lineside.let_go(run, t.id)
			run.tell(["driver", "desk"], "%s went over level crossing %d before the gateman's green flag. The road had been stopped in time; the gateman reports it." % [t.id, run.place.number], t.id)
			return
		var stands := Lineside.stop(run, t, metres - SHORT, "the gate of level crossing %d will not close" % run.place.number)
		if known.state == "coming" and t.speed < .05 and metres < NEAR:
			known.state = "waiting"
			var wait: Array = FIRST if run.stage == ALONE else LATER
			known.until = run.now() + lerpf(wait[0], wait[1], run.chance())
			run.tell(["driver"], "Standing short of level crossing %d. The gateman is stopping the road: wait for his green %s." % [run.place.number, _flag(run)], t.id, "info")
			run.tell(["passengers"], "We are waiting at a level crossing whose gate has failed. The road is being stopped by hand; we go on in a minute or two.", t.id, "info")
		if known.state == "waiting" and stands and (run.now() >= known.until or run.data.stopped):
			known.state = "going"
			run.lift("standing", t.id)
			run.tell(["driver"], "Green %s from the gateman: the road is stopped. Whistle, and go over at a walking pace." % _flag(run), t.id, "clear")
	if known.state == "going":
		Lineside.slow(run, t, 0.0, WALK_KMH)
		if metres < 0.0 and not known.has("over"): known.over = t.speed
		if metres < -PAST:
			known.state = "past"
			Lineside.let_go(run, t.id)
			var fast: bool = known.get("over", 0.0) * 3.6 > 15.0
			run.tell(["driver"], ("Over the road at %d km/h: it should have been a walking pace. Normal speed now." % roundi(known.over * 3.6)) if fast else "Clear of the road. Normal speed.", t.id, "clear")

func _flag(run) -> String: return "lamp" if Lineside.dark(run.world()) else "flag"

func end(run) -> void:
	run.tell(["desk"], "%s: the gate is mended and tested. Trains run as usual." % _name(run), "", "clear")
	for id: String in run.data.trains:
		if run.data.trains[id].state in ["coming", "waiting"]: run.tell(["driver"], "The gate of level crossing %d is mended and closed. Go on as usual." % run.place.number, id, "clear")

func order(run, id: String) -> Dictionary:
	if not run.data.has("trains") or not run.data.trains.has(id): return {}
	var known: Dictionary = run.data.trains[id]
	var metres: float = known.at - run.train(id).odometer
	match known.state:
		"coming": return {metres = metres - SHORT, kmh = 0.0, text = "Stop short of level crossing %d" % run.place.number}
		"waiting": return {metres = metres - SHORT, kmh = 0.0, text = "Wait for the gateman's green %s" % _flag(run)}
		"going": return {metres = metres, kmh = WALK_KMH, text = "Walking pace over the road"}
	return {}

func scene(run) -> Array:
	if not run.data.has("trains"): return []
	var known: Dictionary = run.data.trains
	var near := known.keys().filter(func(id): return known[id].state in ["waiting", "going"] or known[id].state == "coming" and known[id].at - run.train(id).odometer < 1000.0)
	return [{what = "crossing", id = run.place.crossing, number = run.place.number, tracks = run.place.tracks, boom = "stuck half down", road_stopped = not near.is_empty(),
		flag = "green" if run.data.stopped else ("red" if not near.is_empty() else ""), men = 1 if run.stage == ALONE else 2,
		whistling = near.filter(func(id): return known[id].state != "waiting")}]
