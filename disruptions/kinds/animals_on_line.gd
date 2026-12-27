extends "res://disruptions/kind.gd"
## Cattle on the line, or in the forest an elephant. The first driver to see them whistles, slows down, stands if
## he must, and reports it; the trains after him are warned and run slowly over the stretch, whistling; now and
## then the animals are back on the line and a train waits for them.
##
## An animal is only ever put on the line while every train is far enough off to stop, and it has left
## before one could reach it, whatever the driver does: nothing here can be hit, and
## nothing is told that way.
const Lineside := preload("res://disruptions/lineside.gd")
const Places := preload("res://disruptions/places.gd")

const SLOW_KMH := 30.0       # over the stretch, by caution order
const OFF := 130.0           # metres before the animals at which a train stands
const SIGHT := 1200.0        # a driver sees them this far off by day; by headlight less
const SIGHT_DARK := 1000.0
const AGAIN := .2            # that they are back on the line when a warned train comes
const PATIENCE := 240.0      # the longest they stay on once a train is there
const MORE := 600.0          # seconds more when the desk keeps the caution on; or till the trackman has looked

func _init() -> void: Lineside.read()
func id() -> String: return "animals_on_line"
func title() -> String: return "Animals on the line"

func weight(w: RailWorld) -> float: return .5 if Lineside.dark(w) else 1.0

## Open line that trains come to soon: not a station, a bridge or a tunnel. An elephant only where
## the railway itself has its elephant limits, and mostly between dusk and dawn.
func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var forest := _forest(w)
	if not forest.is_empty() and ctx.rng.randf() < (.35 if Lineside.dark(w) else .06):
		var row := elephant(w, ctx, forest)
		if not row.is_empty(): return row
	var ways := Places.track_ahead(w, ctx, 2500.0, 15000.0).filter(func(a): return _open(w, a.edge) and not forest.has(a.edge))
	for _try in 6:
		if ways.is_empty(): break
		var made := _place(w, ways.pop_at(ctx.rng.randi_range(0, ways.size() - 1)).edge, ctx.rng, "cattle")
		if not made.is_empty(): return made
	return {}

static func _open(w: RailWorld, edge: String) -> bool: return w.graph.edges[edge].length > 150.0 and Places.station(w, edge).is_empty()

static func _forest(w: RailWorld) -> Dictionary:
	var found := {}
	for zone: Dictionary in w.timed_limits:
		if str(zone.id).begins_with("elephant"):
			for edge: String in zone.edges: found[edge] = true
	return found

## A stretch of forest with a train on its way to it (the forest is a small part of the railway: a few
## trains drawn from all would hardly ever be near it).
static func elephant(w: RailWorld, ctx: Dictionary, forest: Dictionary = {}) -> Dictionary:
	if forest.is_empty(): forest = _forest(w)
	var edges := forest.keys().filter(func(e): return _open(w, e))
	for _try in 6:
		if edges.is_empty(): break
		var made := _place(w, edges.pop_at(ctx.rng.randi_range(0, edges.size() - 1)), ctx.rng, "elephant")
		if made.is_empty(): continue
		var near := Lineside.leading(w, made.tracks, 12000.0)
		if Places.running(w, ctx.get("train", "")).any(func(t): return near.has("%s|%d" % [t.path[0].edge, t.path[0].dir])): return made
	return {}

static func _place(w: RailWorld, edge: String, rng: RandomNumberGenerator, animal: String) -> Dictionary:
	var s: float = w.graph.edges[edge].length * rng.randf_range(.2, .8)
	if not Lineside.on_structure(w, edge, s, 200.0).is_empty(): return {}
	return place(w, edge, s, animal, rng.randf_range(400.0, 900.0), 1 if animal == "elephant" else rng.randi_range(2, 6))

## The place for `count` animals at `s` metres along `edge`, with a caution over `metres` of line round them.
static func place(w: RailWorld, edge: String, s: float, animal: String, metres: float, count: int) -> Dictionary:
	var tracks := Lineside.tracks_beside(w, edge, s)
	return {edge = edge, edges = tracks.keys(), tracks = tracks, metres = metres, animal = animal, count = count, where = Places.words(w, edge)}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(20.0, 45.0)
## Not before somebody has said the line is clear (_clear).
func can_end(run) -> bool: return run.stage == "clear"

func _they(run) -> String: return "an elephant" if run.place.animal == "elephant" else "cattle"
func _off(run) -> String: return "The elephant has walked off into the forest" if run.place.animal == "elephant" else "The cattle have walked off the line"

func begin(run) -> void:
	run.stage = "about"
	run.data.merge({on = false, came = false, off_at = -1.0, patience = -1.0, reported = false, asked = 0, asking = false, clear_at = -1.0, last = "", side = 1 if run.chance() < .5 else -1})
	# Forest watchers send word of an elephant before a train meets it.
	if run.place.animal == "elephant": _report(run, "Forest watchers report an elephant by the line %s." % run.place.where)

func _report(run, text: String) -> void:
	run.data.reported = true
	run.tell(["desk"], "%s Trains both ways are told: %d km/h over that stretch, whistling, ready to stop." % [text, roundi(SLOW_KMH)])

func tick(run) -> void:
	var half: float = run.place.metres * .5
	var rows := Lineside.comers(run, half + 800.0)
	var sight := SIGHT_DARK if Lineside.dark(run.world()) else SIGHT
	if run.data.on: _step_off(run, rows)
	else: _step_on(run, rows, sight)
	for row in rows: _train(run, row[0], row[1], row[2], sight, half)
	if run.stage != "clear": run.stage = "on the line" if run.data.on else "beside the line"
	if run.now() >= run.ends_at(): _clear(run)

## They come onto the line, at first and now and then again: only with every train far enough off.
func _step_on(run, rows: Array, sight: float) -> void:
	if run.now() >= run.ends_at(): return
	var far: bool = rows.all(func(row): return row[1] > maxf(sight, Lineside.to_stop(row[0]) + 300.0) or row[1] < -row[0].length - 50.0)
	if not run.data.came: run.data.on = far
	else:
		for row in rows:
			if row[2].has("drawn") or row[1] > sight + 300.0 or row[1] < 0.0: continue
			row[2].drawn = true
			if run.chance() < AGAIN and far: run.data.on = true
	if run.data.on:
		run.data.came = true
		run.data.off_at = -1.0
		run.data.patience = -1.0

## They leave: some way off at the whistle, some only when the train has stood a while; always in time.
func _step_off(run, rows: Array) -> void:
	var d: Dictionary = run.data
	for row in rows:
		var t: Train = row[0]
		if row[1] < 0.0 or not row[2].get("seen", false): continue
		if d.patience < 0.0: d.patience = run.now() + PATIENCE
		if d.off_at < 0.0:
			if not row[2].has("shy"): row[2].shy = run.chance() < .55
			if row[2].shy and row[1] < 900.0 and (t.automatic or row[2].has("whistled")): d.off_at = run.now() + lerpf(8.0, 25.0, run.chance())
			elif t.speed < .5 and row[1] < 500.0: d.off_at = run.now() + (lerpf(60.0, 150.0, run.chance()) if run.place.animal == "elephant" else lerpf(25.0, 90.0, run.chance()))
		# Whoever does not slow down finds them gone all the same.
		if row[1] < maxf(90.0, t.speed * t.speed / 1.6 + t.speed * 4.0): d.off_at = run.now()
	# Nobody came, or they have stood long enough: they go by themselves.
	if d.off_at < 0.0 and (run.now() >= run.ends_at() or d.patience >= 0.0 and run.now() >= d.patience): d.off_at = run.now()
	if d.off_at < 0.0 or run.now() < d.off_at: return
	d.on = false
	for row in rows:
		if row[2].get("seen", false) and row[1] > 0.0: run.tell(["driver", "passengers"], _off(run) + ". The train goes on slowly.", row[0].id, "clear")

func _train(run, t: Train, metres: float, known: Dictionary, sight: float, half: float) -> void:
	if known.state == "past": return
	if known.state == "" and run.data.reported and metres > half:
		known.state = "warned"
		known.asked = true
		run.tell(["driver"], "Caution order: %s on the line %s. %d km/h over that stretch; whistle all the way and be ready to stop." % [_they(run), run.place.where, roundi(SLOW_KMH)], t.id)
	if run.data.on and metres > 0.0 and metres <= sight and not known.get("seen", false):
		known.seen = true
		known.state = "warned"
		run.tell(["driver"], "%s on the line, %s ahead. Whistle and slow down; stop short if they stay." % [_they(run).capitalize(), Lineside.far(metres)], t.id)
	if known.get("seen", false) and not run.data.reported and (t.speed < SLOW_KMH / 3.6 or metres < 400.0):
		_report(run, "%s has met cattle on the line %s." % [t.id, run.place.where])
	if known.state == "": return
	if metres < -half:
		known.state = "past"
		Lineside.let_go(run, t.id)
		var fast: bool = known.get("fast", 0.0) * 3.6 > SLOW_KMH + 8.0
		run.tell(["driver"], ("Past the stretch. You went over it at up to %d km/h; %d was asked for." % [roundi(known.fast * 3.6), roundi(SLOW_KMH)]) if fast else "Past the stretch. Normal speed.", t.id, "clear")
		run.data.last = t.id
		return
	# (Who had to find them himself was asked for nothing until he had passed them.)
	if metres < (half if known.has("asked") else 0.0): known.fast = maxf(known.get("fast", 0.0), t.speed)
	if run.data.on and known.get("seen", false) and metres > 0.0:
		if Lineside.stop(run, t, metres - OFF, "%s on the line" % _they(run), Lineside.FIRM) and not known.has("waits"):
			known.waits = true
			run.tell(["passengers"], "We are waiting for %s to leave the line." % _they(run), t.id, "info")
	else:
		run.lift("standing", t.id)
		Lineside.slow(run, t, metres - half, SLOW_KMH, Lineside.EASY if metres > half + 600.0 else Lineside.FIRM)

## The time is up and they are off the line: the next driver over the stretch says so, or after a while the
## trackman, and the desk takes the caution off.
func _clear(run) -> void:
	var d: Dictionary = run.data
	if d.on or run.stage == "clear" or d.asking: return
	if not d.reported or d.asked >= 2:
		run.stage = "clear"
		return
	if d.clear_at < 0.0:
		d.clear_at = run.now() + MORE
		d.last = ""
	if not str(d.last).is_empty():
		d.asking = true
		run.ask("clear", d.last, "%s has come over the stretch %s and seen no animals. Take the caution order off?" % [d.last, run.place.where], 45.0)
	elif run.now() >= d.clear_at: run.stage = "clear"

func answered(run, request: Dictionary) -> void:
	run.data.asking = false
	if request.answer == "given": run.stage = "clear"
	else:
		run.data.asked += 1
		run.data.clear_at = -1.0
		run.end_in(MORE / 60.0)

func end(run) -> void:
	if not run.data.reported: return
	run.tell(["desk"], "The line %s is clear of animals. The caution order is off." % run.place.where, "", "clear")
	for id: String in run.data.trains:
		if run.data.trains[id].state == "warned": run.tell(["driver"], "The line ahead is reported clear of animals. Normal speed.", id, "clear")

func order(run, id: String) -> Dictionary:
	if not run.data.has("trains") or not run.data.trains.has(id): return {}
	var known: Dictionary = run.data.trains[id]
	if known.state != "warned": return {}
	var metres: float = known.at - run.train(id).odometer
	if run.data.on and known.get("seen", false): return {metres = metres - OFF, kmh = 0.0, text = "%s on the line: whistle, stop short" % _they(run).capitalize()}
	return {metres = metres - run.place.metres * .5, kmh = SLOW_KMH, text = "Caution, animals: whistle, %d km/h" % roundi(SLOW_KMH)}

func scene(run) -> Array:
	if not run.data.has("trains"): return []
	var known: Dictionary = run.data.trains
	var near := known.keys().filter(func(id): return known[id].state == "warned" and absf(known[id].at - run.train(id).odometer) < 1000.0)
	return [{what = "animals", animal = run.place.animal, count = run.place.count, edge = run.place.edge, s = run.place.tracks.get(run.place.edge, 0.0), tracks = run.place.tracks,
		metres = run.place.metres, on_line = run.data.on, leaves_at = run.data.off_at if run.data.on else -1.0, side = run.data.side, whistling = near}]
