extends RefCounted
## Chaos mode (docs/chaos-core.md): how many, where and when; each kind to its end on the small line, twice, once
## through a save; the save's own part; what is to be seen. The shipped day is tried by tools/chaos_lots.gd
## and tools/chaos_run.gd.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Chaos := preload("res://disruptions/chaos.gd")
const Registry := preload("res://disruptions/registry.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 5): w.step(.2)

# --- how many -------------------------------------------------------------------------

func test_the_words_for_a_level():
	var said := [Chaos.about(172, "off"), Chaos.about(172, "full"), Chaos.about(172, "light"), Chaos.about(614, "full"), Chaos.about(40, "full"), Chaos.about(40, "light")]
	return true if said == ["", "About 2 on this service", "Perhaps one on this service", "About 7 on this service", "About one on this service", "Perhaps one on this service"] else str(said)

func test_the_number_keeps_to_the_rate():
	for level in ["light", "steady", "full"]:
		for minutes in [60.0, 108.0, 172.0, 614.0]:
			var sum := 0.0
			for seed_value in 4000:
				var n := Chaos.count(minutes, level, Disruptions._rng(["rate", seed_value]))
				if level == "full" and n < 1: return "none on full"
				sum += n
			var wanted: float = minutes / 60.0 / Chaos.LEVELS[level].hours
			if level == "full": wanted = maxf(1.0, wanted)
			if absf(sum / 4000.0 / wanted - 1.0) > .06: return "%s, %d min: %.2f instead of %.2f" % [level, minutes, sum / 4000.0, wanted]
	for seed_value in 200:
		if Chaos.count(40.0, "full", Disruptions._rng([seed_value])) != 1: return "a short service has more than one"
	return true

# --- each kind on the small line ----------------------------------------------------------

func test_track_work_holds_one_way_then_lets_trains_past_slowly():
	return _goes("chaos_works", ["shut", "slow", "after"])

func test_a_tree_holds_one_way_until_it_is_off(): return _goes("chaos_tree", ["shut", "after"])
func test_rocks_hold_one_way_then_let_trains_past_slowly(): return _goes("chaos_rockfall", ["shut", "slow", "after"])
func test_water_rises_stands_and_falls(): return _goes("chaos_flood", ["rising", "water", "falling", "after"])
func test_points_stay_stuck_and_are_wound(): return _goes("chaos_points", [])

# --- what is said is true ------------------------------------------------------------------

func test_works_open_when_it_was_said(): return _as_said("chaos_works", true)
func test_a_tree_is_off_when_it_was_said(): return _as_said("chaos_tree", true)
func test_rocks_are_off_when_it_was_said(): return _as_said("chaos_rockfall", true)
func test_a_signal_works_when_it_was_said(): return _as_said("chaos_signal", false)
func test_points_let_him_on_when_it_was_said(): return _as_said("chaos_points", false)
func test_cattle_leave_when_it_was_said(): return _as_said("chaos_cattle", false)

## From the moment the player's own train is held, it opens within a minute of what expected() said then (`exactly`), or he is let on
## by then at the latest. Begun near and far before him, so that some have to last longer for him.
func _as_said(kind: String, exactly: bool):
	var held := 0
	for row in [[1, 700.0], [2, 2500.0], [3, 5000.0], [4, 9000.0]]:
		var w := Trial.small_line()
		_run(w, 60)
		Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = row[0], empty = true})
		var put: Dictionary = w.disruptions.chaos.put(kind, "T1", row[1])
		if not put.ok: continue
		var said := -1.0; var at := 0.0
		for second in 2400:
			_run(w, 1)
			var run = w.disruptions.run(put.number)
			var now := w.clock_seconds()
			var holds: bool = run != null and "T1" in w.disruptions.chaos.holds(put.number)
			if said < 0.0:
				if holds and w.disruptions.chaos.events[0].held.has("T1"): said = run.kind().expected(run); at = now; held += 1
				elif run == null: break
				continue
			var opened: bool = run == null or run.stage != "shut" if exactly else not holds
			if now > said + 60.0 and not opened: return "seed %d: held since %.0f, it was said to open in %.0f s, and does not" % [row[0], at, said - at]
			if opened:
				if exactly and now < said - 60.0: return "seed %d: it opens %.0f s before it was said" % [row[0], said - now]
				break
	return true if held > 0 or kind == "chaos_points" else "his train was never held"

## Points begun ahead of him are always something for him: another platform, a wait, or slowly over clamped points.
func test_points_are_always_something_for_him():
	var tried := 0
	for row in [[1, 700.0], [2, 2500.0], [3, 6000.0], [4, 12000.0]]:
		var w := Trial.small_line()
		_run(w, 60)
		Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = row[0], empty = true})
		var put: Dictionary = w.disruptions.chaos.put("chaos_points", "T1", row[1])
		if not put.ok: continue
		tried += 1
		var what := []
		for second in 2400:
			_run(w, 1)
			var event: Dictionary = w.disruptions.chaos.events[0]
			var t: Train = w.trains.T1
			if t.timetable != null and str(t.timetable.stops[put.place.call].block) != put.place.road and "platform" not in what: what.append("platform")
			if event.held.has("T1") and "held" not in what: what.append("held")
			if t.path.any(func(seg): return w.disruptions.edge_speed.has(seg.edge)) and "slow" not in what: what.append("slow")
			if event.state == "over": break
		if what.is_empty(): return "seed %d: nothing came of points at %s for him" % [row[0], put.place.points]
	return true if tried > 0 else "no place for it"

## The player's train never stands at a failed signal with nobody at it: the men are there within a minute of its stopping. It waits three to
## six minutes, and both ends happen: let past beside them, or mended before its eyes. Put near and far, saved and loaded while it stands.
func test_men_work_at_the_signal_while_he_stands_there():
	var ends := {}; var stood := 0
	for seed_value in 12:
		var w := Trial.small_line()
		Trial.steady(w)
		_run(w, 60)
		Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = seed_value, empty = true})
		var put: Dictionary = w.disruptions.chaos.put("chaos_signal", "T1", [600.0, 2500.0, 5000.0][seed_value % 3])
		if not put.ok: continue
		var since := -1.0; var leave := false
		for second in 1900:
			_run(w, 1)
			var rows: Array = w.disruptions.chaos.scenes()
			var t: Train = w.trains.T1
			var here: bool = t.speed < .1 and w.next_signal(t).get("id", "") == put.place.signal_id and not t.timetable.at_stop
			if since < 0.0:
				if here: since = w.clock_seconds()
				elif rows[0].stage == "after": break
				continue
			leave = leave or rows[0].leave
			var waited := w.clock_seconds() - since
			if here and waited > 61.0 and rows[0].stage != "mending" and rows[0].stage != "after": return "seed %d: he has stood %.0f s and it is %s" % [seed_value, waited, rows[0].stage]
			if here and int(waited) == 100:
				w = Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(w)))).world
				Trial.steady(w)
			if here and waited > 420.0: return "seed %d: he waits over seven minutes" % seed_value
			if not here:
				stood += 1
				if waited < 150.0: return "seed %d: he waited %.0f s only" % [seed_value, waited]
				ends["past" if leave else "mended"] = true
				if leave and rows[0].stage != "mending": return "seed %d: nobody works there when he goes past" % seed_value
				break
	return true if stood >= 6 and ends.size() == 2 else "he stood there %d times; ends %s" % [stood, ends.keys()]

## The desk that has given him leave itself is not told when he gets it; a time told for the signal is kept, also when he has gone past.
func test_a_desk_that_gave_leave_is_told_no_other_time():
	var ends := {}
	for seed_value in 12:
		var w := Trial.small_line()
		Trial.steady(w)
		_run(w, 60)
		Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = seed_value, empty = true})
		var put: Dictionary = w.disruptions.chaos.put("chaos_signal", "T1", 2500.0)
		if not put.ok: continue
		var run = null; var given := false; var said := -1.0
		for second in 1900:
			_run(w, 1)
			if run == null and not w.disruptions.runs.is_empty(): run = w.disruptions.runs[0]
			if run == null: continue
			if said < 0.0 and run.data.get("stopped", -1.0) >= 0.0: said = run.ends_at()
			for r: Dictionary in w.disruptions.authority.open("T1"): given = w.disruptions.authority.answer(r.number, true).ok or given
			if w.disruptions.runs.is_empty(): break
		if not given: continue
		var told: Array = w.disruptions.feed.rows.filter(func(r): return "desk" in r.to).map(func(r): return r.text)
		if told.any(func(text): return "gets leave to pass" in text): return "seed %d: the desk is told of the leave it gave" % seed_value
		if not run.data.gone: return "seed %d: he had leave and did not go" % seed_value
		var mends: bool = run.data.mends
		if mends and (absf(run.ends_at() - said) > 1.0 or not told.any(func(text): return "should work again" in text)): return "seed %d: the signal works at another time than was said" % seed_value
		ends[mends] = true
	return true if ends.size() == 2 else "only %s" % [ends]

## A train that crept under the ceiling of its arrival, far from its berth and with a clear signal, starts afresh once chaos has begun;
## not before its first event, and never without chaos.
func test_a_train_does_not_creep_the_last_kilometres():
	var went := {}
	for how in ["begun", "waiting", "none"]:
		var w := Trial.small_line()
		Trial.steady(w)
		_run(w, 60)
		Disruptions.choose(w, {mode = "none"} if how == "none" else {mode = "chaos", level = "full", service = "T1", seed = 1, empty = true})
		if how == "begun": # (long over, elsewhere: only that there was one counts)
			var event: Dictionary = Chaos._event("chaos_signal", {signal_id = "x"})
			event.merge({state = "over", began = 1.0}, true)
			w.disruptions.chaos.events.append(event)
		var t: Train = null; var from := 0.0
		for second in 900:
			_run(w, 1)
			if t == null:
				for x: Train in w.active_trains():
					if x.timetable == null or x.timetable.at_stop or x.speed < 15.0: continue
					var stop: Dictionary = x.timetable.stop_ahead()
					var left := w._stop_distance(x.path[0].edge, x.path[0].dir, x.head_s, stop, [])
					if left < 400.0 or left > 850.0: continue
					t = x; from = w.time
					t.speed = 2.0
					t.station_approach = {key = "%d:%s:%d" % [t.timetable.index, stop.block, stop.direction], ceiling = 2.0}
					break
			elif t.timetable.at_stop: break
		if t == null or not t.timetable.at_stop: return "%s: no train came in" % how
		went[how] = w.time - from
	if went.waiting != went.none: return "it is changed before the first event: %s" % went
	return true if went.begun < went.none * .6 else "it creeps all the same: %s" % went

## Starting afresh is never unsafe: not while a red signal lies before the berth, right into a berth 150 m away, and never a train that
## is driven by hand.
func test_starting_afresh_is_safe():
	var seen := {}
	for how in ["red", "near", "hand"]:
		var w := Trial.small_line()
		Trial.steady(w)
		var t: Train = null; var index := -1
		for second in 5400:
			_run(w, 1)
			if t == null:
				for x: Train in w.active_trains():
					if x.timetable == null or x.timetable.at_stop or x.speed < 4.0 or x.path.is_empty(): continue
					var stop: Dictionary = x.timetable.stop_ahead()
					var left := w._stop_distance(x.path[0].edge, x.path[0].dir, x.head_s, stop, [])
					var ahead := w.next_signal(x)
					var red: bool = not ahead.is_empty() and ahead.distance < left and w.is_red(ahead.id)
					if red != (how == "red") or (how == "red" and (ahead.distance < 40.0 or left > 4000.0)) or (how == "near" and (left < 152.0 or left > 200.0)) or (how == "hand" and (left < 300.0 or left > 1500.0)): continue
					t = x; index = x.timetable.index
					t.speed = 2.0
					t.station_approach = {key = "%d:%s:%d" % [index, stop.block, stop.direction], ceiling = 2.0}
					if how == "hand": t.automatic = false
					Chaos._roll_on(w)
					if t.station_approach.get("restarting", false) != (how == "near"): return "%s: starts afresh is %s" % [how, how != "near"]
					if how == "hand": t.automatic = true
					break
				if t == null: continue
			if second % 5 == 0: Chaos._roll_on(w)
			if t.timetable.missed_stop: return "%s: it ran past its berth" % how
			if t.timetable.at_stop: seen[how] = true; break
		var bad: Array = w.events.filter(func(e): return e.kind in Trial.UNSAFE)
		if not bad.is_empty(): return "%s: %s" % [how, bad[0].text]
	return true if seen.size() == 3 else "only %s" % [seen.keys()]

## The water is over both tracks: each slows down its own trains, and has its own boards and flags.
func test_water_is_over_both_tracks():
	var w := Trial.small_line()
	_run(w, 60)
	Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = 3, empty = true})
	var put: Dictionary = w.disruptions.chaos.put("chaos_flood", "T1", 800.0)
	if not put.ok: return put.reason
	if put.place.tracks.size() != 2 or put.place.dir != 0: return "tracks %s" % put.place.tracks
	var crossed := {}; var slowed := false
	for second in 1800:
		_run(w, 1)
		var rows: Array = w.disruptions.chaos.scenes()
		if rows[0].stage != "water": continue
		if rows[0].flags.map(func(f): return f.edge) != put.place.tracks.keys(): return "flags %s" % [rows[0].flags]
		for track in put.place.tracks:
			var way: int = w.graph.edges[track].allowed_dir
			if not ["speed", "end"].all(func(b): return rows[0].boards.any(func(x): return x.board == b and x.dir == way)): return "no boards on %s: %s" % [track, rows[0].boards]
			if w.occupancy().has(track):
				var t: Train = w.trains[w.occupancy()[track]]
				if t.speed * 3.6 > 20.5: return "%s runs at %.0f km/h on %s" % [t.id, t.speed * 3.6, track]
				crossed[track] = true
				slowed = slowed or rows[0].on
	return true if crossed.size() == 2 and slowed else "trains on %s only, on it %s" % [crossed.keys(), slowed]

func test_a_signal_stays_red_until_it_is_mended(): return _goes("chaos_signal", ["failed", "mending", "after"])
func test_cattle_come_and_go(): return _goes("chaos_cattle", [])

## Asked for on the double line: its stages in this order, no train on the place while it is shut, none faster than
## its limit while slow, over within thirty minutes, and all put back.
func _goes(kind: String, stages: Array):
	var w := Trial.small_line()
	_run(w, 60)
	var made := Disruptions.choose(w, {mode = "chaos", level = "full", service = "T1", seed = 3, empty = true})
	if not made.ok: return made.reason
	var put: Dictionary = w.disruptions.chaos.put(kind, "T1", 800.0)
	if not put.ok: return put.reason
	var limit: float = w.graph.edges[put.place.edge].speed_limit
	var seen := []; var held := {}
	for second in 3600:
		_run(w, 1)
		var rows: Array = w.disruptions.chaos.scenes()
		if rows.is_empty() and not seen.is_empty() and seen[-1] == "after": break # (forty minutes after)
		if rows.size() != 1: return "%d rows" % rows.size()
		var row: Dictionary = rows[0]
		var bad := _row(w, row)
		if not bad.is_empty(): return bad
		if seen.is_empty() or seen[-1] != row.stage: seen.append(row.stage)
		for id in w.disruptions.chaos.holds(put.number): held[id] = true
		if row.stage == "shut" and w.occupancy().has(put.place.edge): return "a train is on it while it is shut"
		if row.stage == "slow" and w.occupancy().has(put.place.edge) and w.trains[w.occupancy()[put.place.edge]].speed > 20.0 / 3.6 + .5: return "a train runs over it at %.0f km/h" % (w.trains[w.occupancy()[put.place.edge]].speed * 3.6)
	if kind == "chaos_points":
		if seen[0] != "stuck" or seen[1] != "by_hand" or seen[-1] != "after": return "it went %s" % [seen]
	elif stages.is_empty(): # cattle come and go as they like, and are gone at the end
		if seen[-1] != "after" or "on" not in seen: return "it went %s" % [seen]
	elif seen != stages: return "it went %s" % [seen]
	if held.is_empty() and "shut" in stages: return "nobody was held"
	var told: Dictionary = w.disruptions.chaos.account()
	if told.came != 1 or told.events[0].ended - told.events[0].began > Chaos.CAP * 60.0 + 1.0: return str(told)
	if w.graph.edges[put.place.edge].speed_limit != limit or not w.disruptions.runs.is_empty(): return "something was left behind"
	return true

const ROW := {number = TYPE_INT, what = TYPE_STRING, stage = TYPE_STRING, clock = TYPE_FLOAT, since = TYPE_FLOAT, until = TYPE_FLOAT, edge = TYPE_STRING, s = TYPE_FLOAT, dir = TYPE_INT, metres = TYPE_FLOAT,
	side = TYPE_INT, seed = TYPE_INT, near = TYPE_FLOAT, on = TYPE_BOOL, flags = TYPE_ARRAY, boards = TYPE_ARRAY}
const STAGES := {"works": ["shut", "slow", "after"], "rockfall": ["shut", "slow", "after"], "tree": ["shut", "after"], "flood": ["rising", "water", "falling", "after"], "signal": ["failed", "mending", "after"], "cattle": ["on", "off", "after"], "points": ["stuck", "by_hand", "winding", "after"]}
const MORE := {"rockfall": {"done": TYPE_FLOAT}, "tree": {"done": TYPE_FLOAT}, "flood": {"water": TYPE_FLOAT}, "signal": {"signal_id": TYPE_STRING, "leave": TYPE_BOOL}, "cattle": {"count": TYPE_INT, "leaves_at": TYPE_FLOAT, "whistling": TYPE_ARRAY}, "points": {"points": TYPE_STRING, "wound": TYPE_FLOAT, "clamped": TYPE_BOOL}}

## Whether a row is what docs/chaos-contract.md promises.
static func _row(w: RailWorld, row: Dictionary) -> String:
	for key in ROW:
		if typeof(row.get(key)) != ROW[key]: return "%s of the row is %s" % [key, row.get(key)]
	if not STAGES.has(row.what) or row.stage not in STAGES[row.what]: return "stage %s of %s" % [row.stage, row.what]
	for key in MORE.get(row.what, {}):
		if typeof(row.get(key)) != MORE[row.what][key]: return "%s of the row is %s" % [key, row.get(key)]
	if row.s < 0.0 or row.s > w.graph.edges[row.edge].length or row.side not in [-1, 1] or row.dir not in [-1, 0, 1]: return "place %s" % row
	if row.since > row.clock or (row.until >= 0.0 and row.until < row.since) or (row.stage == "after") != (row.until < 0.0): return "clock %s" % row
	for flag in row.flags:
		if flag.shows not in ["red", "green", "none"] or not w.graph.edges.has(flag.edge) or flag.s < 0.0 or flag.s > w.graph.edges[flag.edge].length: return "flag %s" % flag
	for board in row.boards:
		if board.board not in ["caution", "speed", "end"] or not w.graph.edges.has(board.edge) or not board.kmh is int: return "board %s" % board
	return ""

func test_track_work_on_a_small_line_repeats_through_a_save():
	return Trial.passes(Trial.small_line, {mode = "one", kind = "chaos_works", seed = 1, after = 100}, {minutes = 80, save_at = 12, finish = true})

# --- the other modes are as they were ---------------------------------------------------------

## "A few" and "A bad day" never draw a chaos kind.
func test_the_other_modes_draw_no_chaos():
	for id: String in Chaos.KINDS:
		if Registry.kind(id) == null: return id + " is missing"
		if Registry.kind(id).weight(Trial.small_line()) != 0.0: return id + " can be drawn"
	return true

## The same seeds draw the same troubles whether the chaos kinds are there or not.
func test_the_other_modes_draw_what_they_drew():
	var with := _drawn()
	var kinds := {}
	for id: String in Chaos.KINDS: kinds[id] = Registry.kind(id); Registry.remove(id)
	var without := _drawn()
	for id: String in kinds: Registry.add(kinds[id])
	Registry._kinds.sort()
	if with.count("[]") == with.size(): return "nothing was drawn at all"
	return true if with == without else "the draws differ"

func _drawn() -> Array:
	var found := []
	for mode in ["few", "bad"]:
		for seed_value in 6:
			var w := Trial.small_line()
			Disruptions.choose(w, {mode = mode, seed = seed_value})
			_run(w, 1500)
			found.append(var_to_str(w.disruptions.over + w.disruptions.runs.map(func(r): return [r.state.kind, r.place, r.state.starts, r.state.ends])))
	return found
