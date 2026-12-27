extends RefCounted
## What went wrong on a journey, for its report (docs/journey-report.md): each disruption the
## train met, what was done about it, how it ended, and about what it cost. The time it cost goes to
## the railway's side of the ledger, never the driver's, a fault of the player's own train
## included. The journey's record (game/journey_record.gd) asks once a second, and only on a
## railway that has disruptions.
##
## A row, in `troubles` of the record: {run, title, where, clock, ended, stood, cost, own, did, how}.
##
## With chaos (docs/chaos-screens.md) a row also has `handled`, how the player dealt with it: {kind,
## asked, fastest: km/h where he was slowest to obey, whistled, clear: when he could go on, moved: seconds
## until he did}; and the record has `chaos`, what was drawn, came and held trains on the whole railway.
const Facts := preload("res://game/disruption_facts.gd")
const Places := preload("res://disruptions/places.gd")
const Clock := preload("res://sim/world_clock.gd")
const Chaos := preload("res://game/disruption_chaos.gd")
const Points := preload("res://game/disruption_sources/points.gd")
const LIMIT := 40
const DID := 8

## The brake of this train was put on by a disruption, not by its driver.
static func braked(w: RailWorld, t: Train) -> bool:
	return w.disruptions != null and w.disruptions._braked.has(t.id)

static func _row(record, w: RailWorld, run) -> Dictionary:
	for row: Dictionary in record.data.troubles:
		if int(row.run) == run.number() and float(row.ended) < 0.0: return row
	var row := {run = run.number(), title = run.kind().title(), where = Facts.where(w, run), clock = record.data.clock, ended = -1.0,
		stood = 0.0, cost = 0.0, own = false, did = [], how = ""}
	if Chaos.ours(run): row.handled = {kind = run.kind().id(), asked = -1, fastest = 0, whistled = false, clear = -1.0, moved = -1.0}
	if record.data.troubles.size() < LIMIT: record.data.troubles.append(row)
	return row

## Something was done about it (the player's answers: game/disruption_screens.gd).
static func note(record, w: RailWorld, number: int, text: String) -> void:
	var run = w.disruptions.run(number) if w.disruptions != null else null
	if run == null or text.is_empty() or not record.data.has("troubles"): return
	_did(_row(record, w, run), text)

static func _did(row: Dictionary, text: String) -> void:
	if text not in row.did and row.did.size() < DID: row.did.append(text)

## The disruptions that touch this train now: {run number: "stops" or "slows"}.
static func touching(w: RailWorld, t: Train) -> Dictionary:
	var control = w.disruptions
	var found := {}
	var note_run := func(number: int, how: String):
		if number > 0 and found.get(number, "") != "stops": found[number] = how
	var ahead := w.next_signal(t)
	var sid := str(ahead.get("id", ""))
	var near := maxf(800.0, t.speed * t.speed / .6)
	if control.caution.has(t.id): note_run.call(control.run_at(control.caution[t.id].signal_id), "slows")
	if not sid.is_empty() and ahead.distance < near and w.signals[sid].route.is_empty() and not control.why_red(sid).is_empty(): note_run.call(control.run_at(sid), "stops")
	var limits: Dictionary = control.edge_speed
	var limit := {} if limits.is_empty() else Facts._limit(w, control, t)
	if not limit.is_empty() and (limit.state == "on" or limit.metres < near): note_run.call(limit.run, "slows")
	var said := "" # what the desk says it waits for
	if t.speed < .1: said = str(w.dispatcher().states.get(t.id, {}).get("reason", ""))
	for run in control.active_runs():
		if run.states("standing", t.id) or run.states("unreliable", t.id): note_run.call(run.number(), "stops")
		elif run.states("train_power", t.id): note_run.call(run.number(), "stops" if control.train_power[t.id] <= .001 else "slows")
		elif run.states("train_speed", t.id): note_run.call(run.number(), "slows")
		elif run.states("dead", t.path[0].edge) and Places.electric(t): note_run.call(run.number(), "stops")
		elif not said.is_empty() and Facts._reasons(run).any(func(why): return why in said): note_run.call(run.number(), "stops")
		if Chaos.ours(run) and _orders(run): # cattle: the driver is only told, nothing holds his train
			var order: Dictionary = run.kind().order(run, t.id)
			if not order.is_empty() and order.metres < near: note_run.call(run.number(), "stops" if order.kmh <= 0.0 and t.speed < .1 and order.metres < 1000.0 else "slows")
		# Another platform than his, because points are stuck: the way there is the slower one.
		if not found.has(run.number()) and Points.elsewhere(w, run, t).get("metres", INF) < near + t.length + 1000.0: note_run.call(run.number(), "slows")
	return found

const WHISTLE := 2000.0 # metres before cattle from which the horn is meant for them

# --- How the player dealt with what chaos put in his way -------------------------------------------

static func _orders(run) -> bool:
	return run.kind().has_method("order") and preload("res://game/disruption_sources/lineside.gd")._for_a_train(run.kind())

## The horn, sounded by the player's own hand.
static func whistled(record, w: RailWorld, t: Train) -> void:
	if t.path.is_empty() or not record.data.has("troubles"): return
	var near_ := touching(w, t)
	for run in w.disruptions.active_runs():
		if not Chaos.ours(run): continue
		# He whistles at cattle as soon as he sees them, long before they cost him anything.
		var order: Dictionary = run.kind().order(run, t.id) if _orders(run) else {}
		if near_.has(run.number()) or (not order.is_empty() and order.metres < WHISTLE): _row(record, w, run).handled.whistled = true

## km/h this disruption asks for where the train is now, or -1.
static func _asked(w: RailWorld, control, run, t: Train) -> int:
	if control.caution.has(t.id) and control.run_at(control.caution[t.id].signal_id) == run.number(): return roundi(control.caution[t.id].speed * 3.6)
	if _orders(run):
		var order: Dictionary = run.kind().order(run, t.id)
		if not order.is_empty() and order.metres <= 0.0 and order.kmh > 0.0: return roundi(order.kmh)
	var limit := {} if control.edge_speed.is_empty() else Facts._limit(w, control, t)
	return int(limit.kmh) if not limit.is_empty() and limit.run == run.number() and limit.state == "on" else -1

static func _handling(record, w: RailWorld, t: Train, tt, mode: String, touched: Dictionary) -> void:
	var control = w.disruptions
	for row: Dictionary in record.data.troubles:
		if not row.has("handled") or mode != "driven": continue
		var handled: Dictionary = row.handled
		var run = control.run(int(row.run))
		if run != null and touched.has(run.number()):
			var asked := _asked(w, control, run, t)
			var kmh := roundi(t.speed * 3.6)
			if asked > 0 and (handled.asked < 0 or kmh - asked > handled.fastest - handled.asked): handled.asked = asked; handled.fastest = kmh
			if touched[run.number()] == "stops" and not control.caution.has(t.id):
				if t.speed < .1: handled.clear = -1.0; handled.moved = -1.0
				continue
		if row.stood <= 0.0 or handled.moved >= 0.0: continue
		var ahead := w.next_signal(t)
		var held: bool = control.standing.has(t.id) or (record.data.at and w.clock_seconds() < tt.release_time()) \
			or (not ahead.is_empty() and ahead.distance < 150.0 and w.is_red(ahead.id) and not (control.caution.has(t.id) and control.caution[t.id].signal_id == ahead.id))
		if held: handled.clear = -1.0
		elif handled.clear < 0.0: handled.clear = record.data.clock
		if not held and t.speed > .5: handled.moved = record.data.clock - handled.clear

## What chaos did on the whole railway, kept in the record when the player ends it (`stopped`).
static func keep(record, w: RailWorld, stopped: bool = false) -> void:
	var told := Chaos.account(w, record.data.service)
	if told.is_empty(): return
	if stopped: told.stopped = w.clock_seconds()
	record.data.chaos = told

## The report's own copy, as it stands now.
static func into(result: Dictionary, w: RailWorld) -> void:
	var told := Chaos.account(w, result.service)
	if not told.is_empty(): result.chaos = told

## One look, `dt` seconds after the last. True when a disruption accounts for this time, and
## the record need not ask whose it was.
static func look(record, w: RailWorld, t: Train, tt, mode: String, dt: float) -> bool:
	var data: Dictionary = record.data
	var work: Dictionary = data.work
	_close(record, w)
	if tt.complete() or data.index >= data.calls.size() or t.path.is_empty() or tt.missed_stop: return false
	var control = w.disruptions
	var touched := touching(w, t)
	_handling(record, w, t, tt, mode, touched)
	if touched.is_empty(): return false
	var stands: bool = t.speed < .1
	var booked: bool = data.at and w.clock_seconds() < tt.release_time() # it would stand here anyway
	var cost := 0.0
	if stands: cost = dt if touched.values().has("stops") and not booked else 0.0
	else: cost = dt * (1.0 - minf(1.0, t.speed / _free(w, control, t, touched)))
	for number: int in touched:
		var run = control.run(number)
		if run == null: continue
		var row := _row(record, w, run)
		row.own = row.own or Facts._own(run, t.id)
		row.cost += cost / touched.size()
		if stands and cost > 0.0: row.stood += dt
		var other := Points.elsewhere(w, run, t)
		if not other.is_empty(): _did(row, "The train went to %s, not %s" % [other.to, other.from])
		if control.caution.has(t.id) and mode != "skipped":
			_did(row, "Signal %s was passed on leave from control, at %d km/h" % [control.caution[t.id].signal_id, roundi(control.caution[t.id].speed * 3.6)])
	if stands and cost <= 0.0: return false # booked to stand, or free to go and not going: as on any day
	if data.at: work.stand.rail += cost
	else: work.leg.rail += cost
	work.recover = record.RECOVERY # and getting away from it afterwards
	work.clear = 0.0
	record._end_wait()
	return true

## What the line and the train allow without the disruption.
static func _free(w: RailWorld, control, t: Train, touched: Dictionary) -> float:
	for number: int in touched:
		if not Points.elsewhere(w, control.run(number), t).is_empty(): return maxf(Points.straight(w, control.run(number), t), 1.0)
	var free: float = control._trains.get(t.id, {}).get("max_speed", t.max_speed)
	for p in t.path: free = minf(free, control._edges.get(p.edge, w.graph.edges[p.edge].speed_limit))
	return maxf(free, 1.0)

## Those that are over: when, and in what words.
static func _close(record, w: RailWorld) -> void:
	for row: Dictionary in record.data.troubles:
		if float(row.ended) >= 0.0 or w.disruptions.run(int(row.run)) != null: continue
		row.ended = record.data.clock
		for r: Dictionary in w.disruptions.feed.rows:
			if r.run == int(row.run) and r.level == "clear" and (r.train.is_empty() or r.train == record.data.service) and ("driver" in r.to or "desk" in r.to): row.how = r.text

# --- On the report's page (game/journey_pages.gd _facts) -----------------------------------------------

static func show(page, column: Node, report: Dictionary) -> void:
	var rows: Array = report.get("troubles", [])
	const Look := preload("res://game/menu_theme.gd")
	var chaos: Dictionary = report.get("chaos", {})
	if not chaos.is_empty():
		page._group(column, "Chaos: " + Chaos.words(str(chaos.level)))
		for line: String in chaos_words(chaos): page._wrapped(column, line, Look.SMALL)
	var events: Array = chaos.get("events", []).duplicate()
	if rows.is_empty() and events.is_empty(): return
	page._group(column, "What went wrong")
	for row: Dictionary in rows:
		var lines := words(row)
		var event := _event_of(row, events)
		if not event.is_empty():
			events.erase(event)
			if not event.held.is_empty(): lines[1] += " " + held_words(event.held)
			if event.get("early", false): lines[1] += " The line was opened early: somebody had waited too long."
		page._wrapped(column, lines[0], Look.SMALL)
		page._wrapped(column, lines[1], Look.SMALL - 1, Look.MUTED)
	for event: Dictionary in events: # it came, and his train had nothing of it
		page._wrapped(column, "%s  %s%s" % [Clock.format_time(event.began).left(5), event.title, (" " + event.where) if not str(event.where).is_empty() else ""], Look.SMALL)
		page._wrapped(column, " ".join(["Your train was not held up by it.", held_words(event.held)]).strip_edges(), Look.SMALL - 1, Look.MUTED)
	page._wrapped(column, "Time lost to these is not counted against you.", Look.SMALL - 1, Look.MUTED)

static func _event_of(row: Dictionary, events: Array) -> Dictionary:
	for event: Dictionary in events:
		if event.has("run") and int(event.run) == int(row.run) or not event.has("run") and event.title == row.title and event.where == row.where: return event
	return {}

static func held_words(ids: Array) -> String:
	if ids.is_empty(): return ""
	var names := ", ".join(ids.slice(0, 6)) + (" and %d more" % (ids.size() - 6) if ids.size() > 6 else "")
	return "Trains held: %s." % names if ids.size() > 1 else "Train held: %s." % names

static func chaos_words(chaos: Dictionary) -> Array:
	const Rules := preload("res://game/journey_assessment.gd")
	var planned := maxi(int(chaos.planned), int(chaos.came) + int(chaos.dropped)) # (a developer may put in more than were drawn)
	if planned <= 0: return ["Nothing was drawn for this journey."]
	var came := int(chaos.came)
	var dropped := int(chaos.dropped)
	var text := "%d drawn for this journey: %s" % [planned, "all came" if came == planned and planned > 1 else ("it came" if came == planned else "%d came" % came if came > 0 else "none came")]
	if dropped > 0: text += ", %d left out, as there was no safe place for it in time" % dropped
	var never := planned - came - dropped
	if never > 0: text += ", %d not yet" % never if not chaos.has("stopped") else ""
	var lines := [text + "."]
	if chaos.has("stopped"): lines.append("You ended it at %s." % Clock.format_time(chaos.stopped).left(5))
	var held := {}
	for event: Dictionary in chaos.get("events", []):
		for id in event.held: held[str(id)] = true
	if came > 0: lines.append("%s held on the whole railway." % Rules.plural(held.size(), "train was", "trains were") if not held.is_empty() else "No train was held.")
	return lines

## [the heading, how it was dealt with].
static func words(row: Dictionary) -> Array:
	const Rules := preload("res://game/journey_assessment.gd")
	var head := "%s  %s%s" % [Clock.format_time(row.clock).left(5), row.title, (" " + row.where) if not str(row.where).is_empty() else ""]
	var said := []
	for text in row.did: said.append(str(text) + ".")
	var handled: Dictionary = row.get("handled", {})
	if not handled.is_empty():
		var asked := int(handled.asked)
		if asked > 0: said.append("You kept to the %d km/h asked for." % asked if int(handled.fastest) <= asked + 3 else "You ran at up to %d km/h where %d was asked for." % [int(handled.fastest), asked])
		if handled.whistled: said.append("You whistled.")
		elif handled.kind == "chaos_cattle": said.append("You did not whistle.")
		if float(handled.moved) >= 1.0: said.append("You moved off %s after it was clear." % Rules.span(handled.moved))
		elif float(handled.moved) >= 0.0: said.append("You moved off as soon as it was clear.")
	if not str(row.how).is_empty(): said.append(str(row.how))
	elif float(row.ended) >= 0.0: said.append("Over at %s." % Clock.format_time(row.ended).left(5))
	else: said.append("Still going on.")
	if float(row.stood) >= 30.0: said.append("The train stood for %s." % Rules.span(row.stood))
	if float(row.cost) >= 30.0: said.append("It held the train up by about %s." % Rules.span(row.cost)) # against line speed, not the booked time
	return [head, " ".join(said)]
