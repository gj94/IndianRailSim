extends RefCounted
## The signal failures (docs/disruptions/signals.md): signal_failed, signal_out,
## section_signals_out and post_dark, on the small double line and on the single line where six
## trains must cross.
const Trial := preload("res://tests/disruption_trial.gd")
const Disruptions := preload("res://disruptions/control.gd")
const Working := preload("res://disruptions/signal_working.gd")
const Asset := preload("res://game/signal_asset.gd")

## The small line with `kind` at `place` from the start.
func _with(kind: String, place: Dictionary, minutes: float = 40.0, w: RailWorld = null, seed: int = 1) -> RailWorld:
	if w == null: w = Trial.small_line()
	var made := Disruptions.choose(w, {mode = "one", kind = kind, place = place, minutes = minutes, seed = seed})
	assert(made.ok, made.reason)
	return w

func _run(w: RailWorld, seconds: float) -> void:
	for i in int(seconds * 10): w.step(.1)

## Runs until `done` (Callable(w)) or `seconds` have gone; whether it came to that.
func _until(w: RailWorld, seconds: float, done: Callable) -> bool:
	for i in int(seconds):
		_run(w, 1)
		if done.call(w): return true
	return false

func _said(w: RailWorld, part: String) -> bool:
	return w.disruptions.feed.rows.any(func(r): return str(r.text).contains(part))

func _stretch(w: RailWorld) -> Dictionary:
	var way: Dictionary = preload("res://disruptions/kinds/section_signals_out.gd").stretch(w, "W-AE1")
	return {ways = [way], edges = way.edges, where = "between here and there"}

func _maruthur(w: RailWorld) -> Dictionary:
	var st: Dictionary = w.stations[1]
	var post: Dictionary = preload("res://disruptions/kinds/post_dark.gd").worked_from(w, st)
	return {station = st.code, name = st.name, signals = post.signals, points = post.points, edges = Array(st.platform_tracks).duplicate()}

# --- the railway comes through -----------------------------------------------------

func _twice(kind: String, options: Dictionary = {}):
	return Trial.passes(Trial.small_line, {mode = "one", kind = kind, seed = 1, after = 120}.merged(options, true), {minutes = 65, save_at = 14, finish = true})
func test_signal_failed_on_the_small_line(): return _twice("signal_failed")
func test_signal_out_on_the_small_line(): return _twice("signal_out")
func test_signals_out_between_stations_on_the_small_line(): return _twice("section_signals_out")
func test_a_post_without_power_on_the_small_line(): return _twice("post_dark")

func test_every_kind_on_a_single_line_with_crossings():
	for kind in ["signal_failed", "signal_out", "post_dark"]: # (no automatic signals there)
		for after in [10, 900]:
			var w := Trial.single_line()
			_run(w, after)
			var result := Trial.run(w, {mode = "one", kind = kind, seed = 0}, {minutes = 120, finish = true})
			if not result.ok: return "%s after %d s: %s" % [kind, after, result.text]
	return true

func test_two_at_once():
	var w := Trial.small_line()
	_with("post_dark", _maruthur(w), 25, w)
	w.disruptions.start("section_signals_out", {place = _stretch(w), minutes = 25})
	if not _until(w, 5400, func(x): return x.trains.values().all(func(t): return t.service_complete)):
		return "not all trains arrived: " + str(w.trains.values().filter(func(t): return not t.service_complete).map(func(t): return t.id + " " + t.status))
	return true if w.events.is_empty() and w.disruptions.runs.is_empty() else str(w.events)

# --- one train at a time -----------------------------------------------------------

func test_one_train_at_a_time_between_the_stations_without_stopping_at_each_signal():
	var w := Trial.small_line()
	var place := _stretch(w)
	if place.ways[0].signals != ["W-AE1", "W-AE2"] or place.ways[0].next != "W-AE3": return "the stretch: " + str(place)
	_with("section_signals_out", place, 60, w)
	var let_in := 0; var inside := ""; var fastest := 0.0
	for i in 2700:
		_run(w, 1)
		var on := {}
		for t: Train in w.active_trains():
			for seg in t.path:
				if seg.edge in place.edges: on[t.id] = true
		if on.size() > 1: return "%s are on the stretch together" % str(on.keys())
		if on.is_empty(): inside = ""; continue
		var t: Train = w.trains[on.keys()[0]]
		if t.id != inside: inside = t.id; let_in += 1
		elif t.speed < .05 and w.next_signal(t).get("id", "") == "W-AE2": return t.id + " stands at a signal inside the stretch"
		if w.disruptions.runs[0].data.inside.has(t.id): fastest = maxf(fastest, t.speed) # (its tail is on it for longer)
	if let_in < 2: return "only %d trains were let through" % let_in
	if fastest > 25.0 / 3.6 + .3: return "%.0f km/h on the stretch" % (fastest * 3.6)
	return true if fastest > 5.5 and w.events.is_empty() and _said(w, "Caution over") else "%.1f m/s, events %s" % [fastest, w.events]

func test_a_post_without_power_lets_one_train_move_at_a_time_and_winds_the_points():
	var w := Trial.small_line()
	var place := _maruthur(w)
	if place.signals.size() != 10 or place.points.size() != 4: return "the post works %s" % place
	_with("post_dark", place, 60, w)
	var lie := {}
	for node in place.points: lie[node] = w.graph.switches[node].reversed
	var turns := []; var wound := 0
	for i in 3300:
		_run(w, 1)
		if w.disruptions.passing.size() > 1: return "two trains have leave at once: " + str(w.disruptions.passing)
		var turn: Dictionary = w.disruptions.runs[0].data.turn
		if not turn.is_empty() and [turn.train, turn.signal_id] not in turns: turns.append([turn.train, turn.signal_id])
		for node in place.points:
			if w.graph.switches[node].reversed == lie[node]: continue
			lie[node] = not lie[node]
			wound += 1
			if turn.is_empty() or node not in turn.wound or w.clock_seconds() - turn.began < 90.0: return "%s moved without being wound: %s" % [node, turn]
	if w.throw_switch(place.points[0]).ok: return "points without power were thrown from the desk"
	return true if turns.size() >= 6 and wound >= 1 and w.events.is_empty() else "%d turns, %d points wound, %s" % [turns.size(), wound, w.events]

func test_the_players_answers_set_the_order():
	var w := Trial.small_line()
	_with("post_dark", _maruthur(w), 60, w)
	var asked := func(x): return x.disruptions.authority.open().size() == 2
	if not _until(w, 1200, asked): return "two trains never waited together"
	var open: Array = w.disruptions.authority.open()
	w.disruptions.authority.answer(open[1].number, true)
	w.disruptions.authority.answer(open[0].number, false)
	_until(w, 60, func(x): return not x.disruptions.runs[0].data.turn.is_empty())
	return w.disruptions.runs[0].data.turn.get("train", "") == open[1].train

# --- each kind's own story -----------------------------------------------------------

func _maintainer(give: bool) -> Dictionary:
	var w := _with("signal_failed", {signal_id = "MRT-HE", where = "near here"}, 20, null, 2)
	var asks := func(x): return x.disruptions.authority.requests.any(func(r): return r.what == "signal_to_maintainer")
	if not _until(w, 1800, asks): return {text = "he never asked"}
	var at := w.clock_seconds()
	w.disruptions.authority.answer(w.disruptions.authority.requests.filter(func(r): return r.what == "signal_to_maintainer")[0].number, give)
	var passed := false
	while not w.disruptions.runs.is_empty() and w.time < 7200:
		_run(w, 1)
		if not w.disruptions.runs.is_empty() and w.disruptions.runs[0].stage == "the maintainer has the signal" and w.disruptions.passing.has("MRT-HE"): passed = true
	return {text = "", took = w.clock_seconds() - at, passed = passed, stage_said = _said(w, "between trains, for about")}

func test_the_maintainer_gets_the_signal_or_works_between_trains():
	var given := _maintainer(true); var refused := _maintainer(false)
	if given.text + refused.text != "": return given.text + refused.text
	if given.passed: return "a train was let past while he worked on the signal"
	return true if refused.stage_said and refused.took > 500.0 and given.took < refused.took else "given %s, refused %s" % [given, refused]

func test_a_man_with_a_lamp_shows_trains_past_without_a_stand():
	var w := Trial.small_line()
	w.clock_start += 13 * 3600 # by night
	for t: Train in w.trains.values(): t.timetable.departure += 13 * 3600.0
	_with("signal_out", {signal_id = "MRT-HE", where = "near here"}, 60, w)
	if Working.look(w, "MRT-HE") != "": return "dark before it begins"
	if Asset.shown(w, "MRT-HE") != w.aspect("MRT-HE"): return "it shows something else before it begins"
	var stood := {}; var past := {}; var crept := false
	for i in 2700:
		_run(w, 1)
		for t: Train in w.active_trains():
			var ahead: Dictionary = w.next_signal(t)
			if ahead.get("id", "") != "MRT-HE":
				if stood.has(t.id): past[t.id] = stood[t.id]; stood.erase(t.id)
				continue
			stood[t.id] = stood.get(t.id, false) or (t.speed < .05 and ahead.distance < 100.0)
			crept = crept or t.max_speed < 12.0
	if Working.look(w, "MRT-HE") != "dark" or Asset.shown(w, "MRT-HE") != -1: return "it does not look dark"
	if not crept: return "nobody looked for the dark signal by night"
	return true if past.size() >= 2 and past.values().has(false) and w.events.is_empty() else "past it: %s, %s" % [past, w.events]

func test_the_drivers_card_follows_him_past_the_signal():
	if not Working.card(Trial.small_line(), "T1").is_empty(): return "a card with nothing wrong"
	var w := _with("signal_failed", {signal_id = "MRT-HE", where = "near here"}, 60)
	var seen := []; var after := {}
	for i in 1500:
		_run(w, 1)
		var before := Trial.world_hash(w) if i % 300 == 0 else ""
		var card := Working.card(w, "T1")
		if not before.is_empty() and Trial.world_hash(w) != before: return "asking for the card changed the railway"
		if card.is_empty():
			if seen.has("caution"): after = {done = true}; break
			continue
		if seen.is_empty() or seen[-1] != card.state: seen.append(card.state)
		if card.state == "caution" and (card.kmh != 15 or card.metres <= 0.0): return str(card)
		if str(card.text).is_empty() or str(card.title).is_empty(): return "no words: " + str(card)
	return true if seen == ["ahead", "waiting", "road_set", "caution"] and after.has("done") else str(seen)

func test_the_native_core_and_the_script_agree_with_a_post_worked_by_hand():
	RailWorld.verify_native = true
	var before := RailWorld.native_mismatches
	var w := Trial.small_line()
	_with("post_dark", _maruthur(w), 20, w)
	w.disruptions.start("section_signals_out", {place = _stretch(w), minutes = 20})
	_run(w, 900)
	RailWorld.verify_native = false
	return true if RailWorld.native_mismatches == before else "%d answers differ" % (RailWorld.native_mismatches - before)

func test_a_signal_without_a_light_shows_no_lens_lit():
	var post := Node3D.new()
	var lamps: Array = Asset.build(post)
	var lit := func(): return lamps.filter(func(lamp): return lamp.material_override != Asset.unlit).size()
	Asset.apply(lamps, RailWorld.Aspect.RED)
	var before: int = lit.call()
	Asset.apply(lamps, -1)
	var out: int = lit.call()
	Asset.apply(lamps, RailWorld.Aspect.GREEN)
	var again: int = lit.call()
	post.free()
	return true if [before, out, again] == [1, 0, 1] else str([before, out, again])

func test_the_dispatchers_answer_is_the_same_asked_quickly():
	var w := Trial.single_line()
	Disruptions.choose(w, {mode = "one", kind = "post_dark", seed = 0, minutes = 50})
	var asked := 0; var roads := 0
	for i in 2400:
		_run(w, 1)
		if w.disruptions.runs.is_empty(): break
		var run = w.disruptions.runs[0]
		if i % 10 != 0: continue
		for r in Working.requests(run):
			var quick := Working.road_for(run, r, run.place.points)
			var native := w.native_core
			w.native_core = false # quickly() then asks the script
			var slow := Working.road_for(run, r, run.place.points)
			w.native_core = native
			if quick != slow: return "%s at %s: %s, by the script %s" % [r.train, r.signal_id, quick, slow]
			asked += 1
			if not quick.is_empty(): roads += 1
	return true if asked >= 10 and roads >= 3 else "asked %d times, %d roads" % [asked, roads]
