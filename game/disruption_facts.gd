extends RefCounted
## What goes wrong on the railway, put as facts for the screens (docs/disruptions/screens.md):
## for a driver, for the dispatcher's desk, for passengers. Only plain values come out, so the
## cards and pages (disruption_card.gd, disruption_board.gd) draw them without a railway.
##
## No kind of disruption is named here. Everything is read from what the base knows of every
## kind (the effects a run states, its requests, its stage, what it told people) and from what
## a kind offers of itself. A kind may have any of these methods, and needs none:
##
##   card(run, train_id) -> Dictionary      a driver's row of its own, fields as ROW below
##   shows(run) -> String                   what the driver's instruments show
##   offers(run) -> [{id, text, seconds, stand}]   what he can try; attempt(run, id) -> {ok, reason}
##   doing(run) -> {text, left}             what goes on now
##   desk_offers(run) -> [{id, text}]       what the desk can order; desk_do(run, id) -> {ok, reason}
##   choices(run, request) -> {yes, no, otherwise}   the words for the answers to its request
##   expected(run) -> float                 the clock when it should be over (-1: nobody knows)
##
## The same can come from a file in game/disruption_sources/ (rows several kinds share): each
## with driver(w, train_id) -> Array of rows, and, if wanted, desk(w, run) -> {offers} and
## desk_do(w, run, id), choices(w, request). A row with the `key` of one made here takes its place; `OWNS` names keys that are
## the file's alone ("signal"): when it has no such row, there is none.
const Places := preload("res://disruptions/places.gd")
const Authority := preload("res://disruptions/authority.gd")
const Requests := preload("res://disruptions/requests.gd")
const Clock := preload("res://sim/world_clock.gd")
const SOURCES := "res://game/disruption_sources"
## A driver's row. tone: "stop", "slow", "fault" or "info"; kmh: the most he may run (-1: nothing
## to keep to, 0: stand); metres: to `where_to` ("to it" or "more"; -1: no distance).
const ROW := {key = "", run = 0, rank = 50, tone = "info", title = "", text = "", now = "", next = "", kmh = -1, metres = -1.0, where_to = "to it", state = "", answers = []}
const LOOK := 6000.0        # how far ahead a lowered limit is told
const SIGNAL_FROM := 3000.0 # and a signal that stays at danger
const CLOSED_LOOK := 15000.0 # and a closed line
## Stages of chaos that are one word for the picture of it (docs/chaos-contract.md), put plainly for the desk.
const STAGES := {stuck = "a man is on his way", shut = "nothing runs there", slow = "trains pass slowly", rising = "the water is rising", water = "under water", falling = "the water is falling", by_hand = "worked by hand", winding = "being wound over"}

static var _sources: Array = []
static var _looked := false

static func sources() -> Array:
	if _looked: return _sources
	_looked = true
	# (ResourceLoader, not DirAccess, as in disruptions/registry.gd: a packaged game remaps scripts.)
	for name: String in ResourceLoader.list_directory(SOURCES):
		if name.get_extension() != "gd": continue
		var script = load(SOURCES.path_join(name))
		var source = script.new() if script != null and script.can_instantiate() else null
		if source != null and source.usable(): _sources.append(source)
	return _sources

static func hhmm(clock: float) -> String: return Clock.format_time(clock).left(5)

static func far(metres: float) -> String:
	if metres >= 1000.0: return "%.1f km" % (metres / 1000.0)
	return "%d m" % maxi(0, ceili(metres / 10.0) * 10)

static func minutes(seconds: float) -> String:
	if seconds < 90.0: return "%d seconds" % maxi(1, roundi(seconds))
	return "%d minutes" % ceili(seconds / 60.0)

static func _upper(text: String) -> String: return text.left(1).to_upper() + text.substr(1)

# --- Where, and until when ---------------------------------------------------------------

## The place of a run in words, or "".
static func where(w: RailWorld, run) -> String:
	for kept: Dictionary in [run.data, run.place]:
		if kept.get("where") is String and not kept.where.is_empty(): return kept.where
	var t: Train = w.trains.get(str(run.place.get("train", "")))
	if t != null: return Places.words(w, t.path[0].edge) if t.lifecycle == "active" and not t.path.is_empty() else ""
	var edges := edges_of(w, run)
	return Places.words(w, edges[0]) if not edges.is_empty() else ""

## The track a run touches, for the map: what it states, or else its place.
static func edges_of(w: RailWorld, run) -> Array:
	var found := {}
	for effect in ["shut", "shows", "dead", "edge_speed", "closed"]:
		for edge in run.state.effects.get(effect, {}):
			if w.graph.edges.has(edge): found[edge] = true
		if not found.is_empty(): break
	for sid in run.state.effects.get("signals", {}):
		if w.signals.has(sid): found[w.signals[sid].edge] = true
	if found.is_empty():
		var place: Dictionary = run.place
		for edge in [place.get("edge", "")] + Array(place.get("edges", [])):
			if w.graph.edges.has(edge): found[edge] = true
		if w.signals.has(place.get("signal_id", "")): found[w.signals[place.signal_id].edge] = true
		if w.graph.switches.has(str(place.get("points", ""))): found[w.graph.switches[str(place.points)].trunk] = true
	return found.keys()

## Metres along the train's way to the place of a run (place.tracks: {edge: metres on it}), or -1 when it is past it or does not come to it.
static func metres_to(w: RailWorld, run, t: Train) -> float:
	var tracks: Dictionary = run.place.get("tracks", {})
	if tracks.is_empty() or t.timetable == null or t.path.is_empty(): return -1.0
	var head: Dictionary = t.path[0]
	if tracks.has(head.edge) and (tracks[head.edge] - t.head_s) * head.dir >= 0.0: return maxf(.1, (tracks[head.edge] - t.head_s) * head.dir)
	if t.path.any(func(p): return tracks.has(p.edge)): return -1.0 # its front is past it
	for row: Dictionary in Places.way_ahead(w, t, CLOSED_LOOK):
		if row.signal_id.is_empty() and tracks.has(row.edge): return maxf(.1, row.distance + absf(tracks[row.edge] - w.graph.entry_s(row.edge, row.dir)))
	return -1.0

## The clock when it should be over, or -1 when nobody can say.
static func expected(run) -> float:
	var kind = run.kind()
	if kind.has_method("expected"): return float(kind.expected(run))
	if kind.has_method("offers"): return -1.0 # as long as the driver takes
	return maxf(run.ends_at(), run.now())

static func until_words(run) -> String:
	var clock := expected(run)
	if clock < 0.0: return ""
	return "Expected to be over at about %s." % hhmm(clock) if clock > run.now() + 60.0 else "It should be over any minute now."

## The last `to` was told about it (for a train: the words for that train), questions left out:
## those are shown where they are answered.
static func last_word(w: RailWorld, run, to: String, train: String = "") -> String:
	var rows: Array = w.disruptions.feed.rows
	for i in range(rows.size() - 1, -1, -1):
		var r: Dictionary = rows[i]
		if r.run == run.number() and to in r.to and (train.is_empty() or r.train.is_empty() or r.train == train) and not r.text.ends_with("?"): return r.text
	return ""

## Whether `to` (for a train: its driver) knows of it yet. Some things go on before anybody has noticed:
## animals no train has met, an alarm chain nobody has pulled so far. Known is what he was told, or
## what works on the railway and nobody was told about at all.
static func known(w: RailWorld, run, to: String, train: String = "") -> bool:
	var rows: Array = w.disruptions.feed.rows
	var silent := true
	for r: Dictionary in rows:
		if r.run != run.number(): continue
		silent = false
		if to in r.to and (train.is_empty() or r.train.is_empty() or r.train == train): return true
	if rows.size() >= w.disruptions.Feed.LIMIT and rows[0].clock > run.state.began: return true # what was said is no longer kept
	return silent and run.state.effects.values().any(func(table): return not table.is_empty())

# --- The driver ------------------------------------------------------------------------------

## Whether his card tells him of this run in its own time, so that the same words of control are not shown as well: another
## platform for points that chaos put on his way.
static func on_his_card(w: RailWorld, number: int, id: String) -> bool:
	var run = w.disruptions.run(number)
	return run != null and run.kind().id() == "chaos_points" and str(run.place.get("train", "")) == id

## Everything the driver of `id` has to know now, the most pressing first. [] when nothing is wrong
## for him.
static func driver(w: RailWorld, id: String) -> Array:
	var control = w.disruptions
	var t: Train = w.trains.get(id)
	if control == null or t == null or t.lifecycle != "active" or t.path.is_empty(): return []
	var found := {}
	for row: Dictionary in [_signal(w, control, t), _power(w, control, t), _closed(w, control, t), _limit(w, control, t)]:
		if not row.is_empty(): found[row.key] = row
	for run in control.active_runs():
		if _felt(run, id) or (_own(run, id) and known(w, run, "driver", id) and not on_his_card(w, run.number(), id)): found["run:%d" % run.number()] = _fault(w, run, t)
		if run.kind().has_method("card"):
			var row: Dictionary = run.kind().card(run, id)
			if not row.is_empty(): found[row.get("key", "run:%d" % run.number())] = row
	for source in sources():
		for key in source.get("OWNS") if source.get("OWNS") != null else []: found.erase(key)
		for row: Dictionary in source.driver(w, id): found[row.key] = row
	# Nobody gets to a limit beyond a line that is closed to him; and "normal speed again" is not so
	# while something else holds him down.
	if found.has("closed") and found.get("limit", {}).get("state", "") == "ahead" and found.limit.metres >= found.closed.metres: found.erase("limit")
	if found.get("signal", {}).get("state", "") == "caution" and found.values().any(func(row): return row.key != "signal" and row.get("kmh", 0) > 0 and row.get("state", "") != "ahead"):
		found.signal.now = str(found.signal.now).replace("Then normal speed again.", "Then as fast as the rest allows.")
		found.signal.next = ""
	var rows := []
	for row: Dictionary in found.values():
		# What stops or slows the train has its own row: the disruption behind it is not told twice.
		if str(row.key).begins_with("run:") and found.values().any(func(other): return other.run == row.run and other.key != row.key) and str(control.run(row.run).place.get("train", "")) != id: continue
		rows.append(row.merged(ROW))
	rows.sort_custom(func(a, b): return a.rank < b.rank if a.rank != b.rank else a.key < b.key)
	return rows

## The disruption is this train's own: it is its place, or it is brought to a stand by it.
static func _own(run, id: String) -> bool: return str(run.place.get("train", "")) == id or _felt(run, id)
## He feels it, whether anybody told him or not.
static func _felt(run, id: String) -> bool: return ["standing", "train_speed", "train_power"].any(func(e): return run.states(e, id))

## A signal that a disruption keeps at danger, the leave to pass it, and the caution after it.
static func _signal(w: RailWorld, control, t: Train) -> Dictionary:
	var ahead := w.next_signal(t)
	var sid := str(ahead.get("id", ""))
	if control.caution.has(t.id) and control.caution[t.id].until > t.odometer:
		var c: Dictionary = control.caution[t.id]
		var kmh := roundi(c.speed * 3.6)
		var left: float = c.until - t.odometer
		if sid == c.signal_id:
			return {key = "signal", run = control.run_at(sid), rank = 0, tone = "slow", state = "road", title = "You may pass signal %s" % sid, kmh = kmh, metres = ahead.distance,
				text = "It still shows red. You have leave to pass it, and your road is set.",
				now = "Go on at %d km/h at most, ready to stop." % kmh, next = "Normal speed again after %s." % far(left)}
		return {key = "signal", run = control.run_at(c.signal_id), rank = 5, tone = "slow", state = "caution", title = "Go on slowly", kmh = kmh, metres = left, where_to = "more",
			text = "The signal behind you has failed.", now = "Keep to %d km/h, ready to stop." % kmh, next = "Then normal speed again, by the signals."}
	if sid.is_empty() or not w.signals[sid].route.is_empty() or ahead.distance > SIGNAL_FROM: return {}
	var why: String = control.why_red(sid)
	if why.is_empty(): return {}
	var row := {key = "signal", run = control.run_at(sid), rank = 0, tone = "stop", kmh = 0, metres = ahead.distance, title = "Signal %s stays red" % sid, text = _upper(why) + "."}
	for r: Dictionary in control.authority.requests:
		if r.train != t.id or r.what != Authority.PASS or r.signal_id != sid: continue
		match str(r.answer):
			"": return row.merged({state = "asked", now = "Ask control for leave to pass it.",
				next = "Control answers by itself at %s at the latest. Then slowly, at %d km/h." % [hhmm(r.due + 59.0), roundi(Authority.CAUTION_KMH)],
				answers = [{id = "ask:%d" % r.number, text = "Ask control"}]})
			"refused": return row.merged({state = "refused", now = "Wait here: control cannot let you pass yet.", next = "Control is asked again at %s." % hhmm(r.due + 59.0)})
			_: return row.merged({state = "given", tone = "slow", now = "Wait here: you have leave to pass it as soon as your road is set.",
				next = "Then slowly, at %d km/h at most." % roundi(Authority.CAUTION_KMH)}, true)
	var run = control.run(row.run)
	return row.merged({state = "ahead", now = "Stop before it.", next = "There, control gives you leave to pass it slowly." if run == null or str(run.place.get("train", "")) != t.id else ""})

## No current in the overhead line where an electric train is.
static func _power(_w: RailWorld, control, t: Train) -> Dictionary:
	if not control.dead.has(t.path[0].edge) or not Places.electric(t): return {}
	var number := 0
	for run in control.active_runs():
		if run.states("dead", t.path[0].edge): number = run.number()
	var run = control.run(number)
	return {key = "power", run = number, rank = 10, tone = "stop" if t.speed < .1 else "slow", state = "stands" if t.speed < .1 else "rolls", title = "No power in the overhead line",
		text = _upper(str(control.dead[t.path[0].edge])) + ".",
		now = "Stay at a stand, with the brake on." if t.speed < .1 else "Let the train roll. Stop at a station if you can reach one.",
		next = until_words(run) if run != null else ""}

## The line ahead is closed: nobody can say when he goes on, so nothing here promises an arrival.
static func _closed(w: RailWorld, control, t: Train) -> Dictionary:
	if control.closed.is_empty() or t.timetable == null or t.path.any(func(p): return control.closed.has(p.edge)): return {}
	for row: Dictionary in Places.way_ahead(w, t, CLOSED_LOOK):
		var why = control.closed.get(row.edge)
		if why == null or not row.signal_id.is_empty() or (why[1] == "electric" and not Places.electric(t)): continue
		for run in control.active_runs():
			if not run.states("closed", row.edge): continue
			var clock := expected(run)
			var waits: bool = t.speed < .1
			# At a stand for passengers, with a call or two still before it: chaos knows whether it holds him.
			if waits and control.get("chaos") != null and str(run.kind().id()).begins_with("chaos_"): waits = t.id in control.chaos.holds(run.number())
			return {key = "closed", run = run.number(), rank = 4 if waits else 12, tone = "stop" if waits else "slow", state = "closed", title = "The line ahead is closed", metres = row.distance,
				text = _upper(str(why[0])) + ".", now = "Wait here: no train is let in." if waits else "Go on by the signals. You are held at the station before it.",
				next = "Nobody knows yet when it opens: any arrival time shown until then is uncertain." if clock < 0.0 else until_words(run) + " Until then any arrival time shown is uncertain."}
	return {}

## A speed limit that a disruption put on the track under the train or ahead of it.
static func _limit(w: RailWorld, control, t: Train) -> Dictionary:
	if control.edge_speed.is_empty() or t.timetable == null: return {}
	var limits: Dictionary = control.edge_speed
	var lowered := func(edge): return limits.has(edge) and limits[edge] < control._edges.get(edge, INF)
	var lowest := INF
	var edge := ""
	for p in t.path:
		if lowered.call(p.edge):
			lowest = minf(lowest, limits[p.edge])
			if edge.is_empty(): edge = p.edge
	var on := not edge.is_empty()
	var inside: bool = lowered.call(t.path[0].edge) # the front is still on it, not only the coaches
	var start := 0.0
	var end: float = absf(w.graph.exit_s(t.path[0].edge, t.path[0].dir) - t.head_s) if inside else 0.0
	if inside or not on:
		for row: Dictionary in Places.way_ahead(w, t, LOOK):
			if not row.signal_id.is_empty(): continue
			if not lowered.call(row.edge):
				if edge.is_empty(): continue
				break
			if edge.is_empty(): edge = row.edge; start = row.distance
			lowest = minf(lowest, limits[row.edge])
			end = row.distance + w.graph.edges[row.edge].length
	if edge.is_empty(): return {}
	var run = null
	for r in control.active_runs():
		if r.states("edge_speed", edge): run = r
	var kmh := roundi(lowest * 3.6)
	var row := {key = "limit", run = run.number() if run != null else 0, rank = 20, tone = "slow", kmh = kmh, title = "%d km/h %s" % [kmh, where(w, run) if run != null else "ahead"],
		text = run.kind().title() + "." if run != null else ""}
	if not on:
		return row.merged({state = "ahead", metres = start, now = "Be at %d km/h when you reach it." % kmh, next = "It is %s long. Line speed again when your last coach is off it." % far(end - start)})
	var left := end + t.length
	if not inside:
		left = t.length - absf(t.head_s - w.graph.entry_s(t.path[0].edge, t.path[0].dir))
		for i in range(1, t.path.size()):
			if t.path[i].edge == edge: break
			left -= w.graph.edges[t.path[i].edge].length
	return row.merged({state = "on", rank = 6, metres = maxf(0.0, left), where_to = "more", now = "Keep to %d km/h until your last coach is off it." % kmh, next = "Then line speed again."}, true)

## Something is wrong with the train itself.
static func _fault(w: RailWorld, run, t: Train) -> Dictionary:
	var kind = run.kind()
	var control = w.disruptions
	var stands: bool = run.states("standing", t.id) # (another one may hold it: that has its own row)
	var row := {key = "run:%d" % run.number(), run = run.number(), rank = 3 if stands else 8, tone = "fault", title = kind.title(), state = run.stage,
		text = kind.shows(run) if kind.has_method("shows") else last_word(w, run, "driver", t.id)}
	if row.text.is_empty(): row.text = _upper(run.stage) + "." if not run.stage.is_empty() else ""
	if stands: row.now = "Stay at a stand: the brake cannot be released yet." if t.speed < .1 else "The brake is on: let the train come to a stand."
	elif control.train_power.has(t.id): row.now = "There is no power: let the train roll." if control.train_power[t.id] <= .001 else "Go on with what power there is, about %d %% of it." % roundi(control.train_power[t.id] * 100.0)
	else: row.now = "Go on, and listen for control." if t.speed >= .1 else "Wait for control."
	if control.train_speed.has(t.id) and not stands:
		row.kmh = roundi(control.train_speed[t.id] * 3.6)
		row.now = "Keep to %d km/h." % row.kmh
	row.next = until_words(run)
	var going: Dictionary = kind.doing(run) if kind.has_method("doing") else {}
	var offers: Array = kind.offers(run) if kind.has_method("offers") else []
	if not going.is_empty():
		row.state = "doing " + str(going.text)
		row.now = "%s: %s left." % [going.text, minutes(going.left)]
		row.next = "Then you see whether it helped."
	elif not offers.is_empty():
		row.now = "Look at what the instruments show, and try what they point to."
		row.next = "Each try takes its time."
		for o: Dictionary in offers:
			row.answers = row.get("answers", []) + [{id = "try:%d:%s" % [run.number(), o.id], text = o.text, note = ("about " + minutes(o.seconds) if o.has("seconds") else "") + (", standing" if o.get("stand", false) else ""), stand = o.get("stand", false), enabled = not o.get("stand", false) or t.speed < .1}]
	# A question about this very train may be answered in its cab too.
	for r: Dictionary in control.authority.open(t.id):
		if r.run != run.number() or r.what == Authority.PASS: continue
		var words := request_words(w, r)
		row.text = r.text; row.now = "Tell control what you want."; row.next = words.otherwise
		row.answers = [{id = "yes:%d" % r.number, text = words.yes}, {id = "no:%d" % r.number, text = words.no}]
	return row

## Do what an answer of a row (or of the desk) says. {ok, reason, said: for the record}.
static func answer(w: RailWorld, id: String) -> Dictionary:
	var control = w.disruptions
	if control == null: return {ok = false, reason = "Nothing is wrong any more", said = ""}
	var parts := id.split(":", true, 2)
	var over := {ok = false, reason = "That is over already", said = ""}
	var number := int(parts[1]) if parts.size() > 1 else 0
	match parts[0]:
		"ask", "yes", "no":
			var done: Dictionary = Requests.answer(w, number, parts[0] != "no")
			return done.merged({said = {ask = "You asked control for leave", yes = "You said yes", no = "You said no"}[parts[0]]})
		"try":
			var run = control.run(number)
			if run == null or not run.kind().has_method("attempt"): return over
			var text := ""
			for o: Dictionary in run.kind().offers(run):
				if o.id == parts[2]: text = o.text
			var done = run.kind().attempt(run, parts[2])
			return (done if done is Dictionary else {ok = true, reason = ""}).merged({said = "You tried: " + text.left(1).to_lower() + text.substr(1)})
		"order":
			var run = control.run(number)
			if run == null: return over
			if run.kind().has_method("desk_do"): return run.kind().desk_do(run, parts[2]).merged({said = ""})
			for source in sources():
				if source.has_method("desk_do") and not source.desk(w, run).get("offers", []).is_empty(): return source.desk_do(w, run, parts[2]).merged({said = ""})
	return over

# --- The desk -------------------------------------------------------------------------------------

## The words for the answers to a request, and what happens when nobody answers.
static func request_words(w: RailWorld, r: Dictionary) -> Dictionary:
	var words := {yes = "Yes", no = "No, not now", otherwise = "If nobody answers, it is yes at %s." % Clock.format_time(r.due)}
	if r.what == Authority.PASS:
		words = {yes = "Yes, with caution", no = "No, keep it waiting", otherwise = "If nobody answers, %s gets leave at %s. After a no it asks again in two minutes." % [r.train, Clock.format_time(r.due)]}
	for source in sources():
		if source.has_method("choices"): words.merge(source.choices(w, r), true)
	var run = w.disruptions.run(r.run)
	if run != null and run.kind().has_method("choices"): words.merge(run.kind().choices(run, r), true)
	return words

## What the desk is asked now: [{number, train, text, asked, due, yours, yes, no, otherwise}], the most urgent
## first. Not `yours` to answer: a train that waits for control past a red signal.
static func requests(w: RailWorld) -> Array:
	if w.disruptions == null: return []
	var rows: Array = Requests.open(w).map(func(r): return {number = r.number, train = r.train, text = r.text, asked = r.asked, due = r.due, yours = r.yours}.merged(
		request_words(w, r) if r.yours else {yes = "", no = "", otherwise = "Control answers this one itself at about %s, then the train goes back behind the signal." % Clock.format_time(r.due)}))
	rows.sort_custom(func(a, b): return a.due < b.due if a.due != b.due else a.number < b.number)
	return rows

## What is wrong now, for the desk: [{run, title, where, since, until (-1: nobody knows), stage, text,
## holds: [train ids], edges, signals, points, train, offers}], in the order it began. Told of before
## it begins, `since` is when it will.
static func desk(w: RailWorld) -> Array:
	var rows := []
	if w.disruptions == null: return rows
	var runs: Array = w.disruptions.runs.filter(func(r): return r.phase in ["active", "warned"] and known(w, r, "desk"))
	var held := _held(w, runs) if not runs.is_empty() else {}
	for run in runs:
		var kind = run.kind()
		var offers: Array = kind.desk_offers(run) if kind.has_method("desk_offers") else []
		for source in sources():
			if source.has_method("desk"): offers = offers + source.desk(w, run).get("offers", [])
		rows.append({run = run.number(), title = kind.title(), where = where(w, run), since = run.state.began if run.phase == "active" else run.state.starts, coming = run.phase != "active",
			until = expected(run), stage = STAGES.get(run.stage, run.stage) if str(kind.id()).begins_with("chaos_") else run.stage, text = last_word(w, run, "desk"), holds = held.get(run.number(), []), edges = edges_of(w, run),
			signals = run.state.effects.get("signals", {}).keys().filter(func(s): return w.signals.has(s)), points = run.state.effects.get("points", {}).keys().filter(func(p): return w.graph.nodes.has(p)),
			train = str(run.place.get("train", "")), offers = offers.map(func(o): return {id = "order:%d:%s" % [run.number(), o.id], text = o.text})})
	return rows

## The trains each run holds up: those it stops itself, those that ask or stand for it, those the
## dispatcher says wait for its reason, and those that wait for one of these. run -> [ids].
static func _held(w: RailWorld, runs: Array) -> Dictionary:
	var control = w.disruptions
	var found := {}
	var by_train := {}
	var note := func(number: int, id: String):
		if not w.trains.has(id) or by_train.has(id): return
		by_train[id] = number
		if not found.has(number): found[number] = []
		found[number].append(id)
	for run in runs:
		if run.phase != "active": continue
		for effect in ["standing", "unreliable"]:
			for id in run.state.effects.get(effect, {}): note.call(run.number(), str(id))
		if control.get("chaos") != null: # it counts those it holds itself (disruptions/chaos.gd)
			for id in control.chaos.holds(run.number()): note.call(run.number(), str(id))
	for r: Dictionary in control.authority.requests:
		if r.what == Authority.PASS: note.call(r.run, r.train)
	var states: Dictionary = w.dispatcher().states
	for t: Train in w.active_trains():
		if t.speed >= .1 or t.path.is_empty() or by_train.has(t.id): continue
		var state: Dictionary = states.get(t.id, {})
		if state.get("status", "") not in ["held", "waiting", "blocked", "attention"]: continue
		var said := str(state.get("reason", ""))
		for run in runs:
			if run.phase == "active" and _reasons(run).any(func(why): return why in said): note.call(run.number(), t.id)
	for _step in 3: # whoever waits for a train that is held
		for id: String in w.dispatch_holds:
			var other := str(w.dispatch_holds[id].get("other", ""))
			if by_train.has(other) and w.trains.has(id) and w.trains[id].speed < .1: note.call(by_train[other], id)
	return found

static func _reasons(run) -> Array:
	var words := []
	for effect in ["signals", "shows", "shut", "closed", "dead", "avoid", "points"]:
		for why in run.state.effects.get(effect, {}).values():
			var text := str(why[0]) if why is Array else str(why)
			if text.length() > 3 and text not in words: words.append(text)
	return words

# --- Passengers ------------------------------------------------------------------------------------

## What those aboard `id` were told since number `seq`, the newest last.
static func aboard(w: RailWorld, id: String, seq: int) -> Array:
	return [] if w.disruptions == null else w.disruptions.feed.since(seq, "passengers", id)

## What somebody on a platform is told of the trains he waits for (their ids): one calm line each. `code`: his station.
static func platform(w: RailWorld, ids: Array, code: String = "") -> Array:
	var lines := []
	if w.disruptions == null or w.disruptions.active_runs().is_empty(): return lines
	for row: Dictionary in desk(w):
		if row.coming: continue
		for id: String in row.holds:
			if id not in ids: continue
			var place: String = (" " + row.where) if not row.where.is_empty() else ""
			lines.append("%s is held up%s: %s.%s" % [id, place, row.title.left(1).to_lower() + row.title.substr(1), " It should go on at about %s." % hhmm(row.until) if row.until >= 0.0 else " We will tell you when it goes on."])
	for run in w.disruptions.active_runs(): # points that chaos put on the player's way: another platform than booked
		if run.kind().id() != "chaos_points" or run.place.get("station", "") != code: continue
		for id: String in ids:
			var said := changed(w, run, id)
			if not said.is_empty(): lines.append(said)
	return lines

## The words in which passengers were told that this train comes in on another platform, until it stands there. "": it does not.
static func changed(w: RailWorld, run, id: String) -> String:
	var t: Train = w.trains.get(id)
	if t == null or t.timetable == null or t.service_complete: return ""
	if not range(t.timetable.index + (1 if t.timetable.at_stop else 0), t.timetable.stops.size()).any(func(i): return str(t.timetable.stops[i].block).begins_with(str(run.place.station) + "_P")): return ""
	var rows: Array = w.disruptions.feed.rows
	for i in range(rows.size() - 1, -1, -1):
		var r: Dictionary = rows[i]
		if r.run == run.number() and r.train == id and "passengers" in r.to and " comes in on " in r.text: return r.text
	return ""
