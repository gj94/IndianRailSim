extends RefCounted
## The start of a custom service, on the loading thread (docs/custom-service.md). The running
## day's last five-minute state before the departure is loaded, the train is put on its platform
## there and handed over as any prepared start is. A platform a passing train still needs is
## waited for: the railway runs on under AI, at the latest to a minute before the departure.
## Nothing of the day is changed; up to this moment it is the day as it was made.
const Rules := preload("res://game/custom/rules.gd")
const Consists := preload("res://game/custom/consists.gd")
const Check := preload("res://game/custom/check.gd")
const Roads := preload("res://game/custom/road_model.gd")
const StartRoads := preload("res://game/custom/start_roads.gd")
const Services := preload("res://game/custom/services.gd")
const Days := preload("res://persistence/operating_days.gd")
const Times := preload("res://persistence/railway_times.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Advance := preload("res://sim/time_skip.gd")
const Life := preload("res://sim/service_lifecycle.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
## The railway runs this long before it is asked whether the train may come in, and between two
## such questions: its dispatcher looks round once a second.
const SETTLE := 1.0
const STEP := .2

## {ok, reason, world, service, timetable_id, passenger_start}. `row`: check.gd row(), or only {plan}
## (a restart). `progress` is told the railway's clock
## and what the platform is waited for, `cancelled` is asked between steps.
static func prepare(row: Dictionary, timetable_id: String, progress: Callable = Callable(), cancelled: Callable = Callable()) -> Dictionary:
	var plan := Services.sound(row.get("plan"))
	if plan.is_empty(): return Snapshot.error("This service cannot be read.")
	var day := Days.definition(timetable_id)
	var held := StartRoads.of_day(day)
	if not held.ok: return Snapshot.error(held.reason)
	if held.ids.has(plan.id): return Snapshot.error("The day has a train %s of its own. Give yours another number." % plan.id)
	var result := Check.look(Roads.model(), plan, held)
	if not result.ok: return Snapshot.error(fault(result))
	var made := on_railway(plan, result, day, held, progress, cancelled)
	if made.ok:
		Services.started(plan)
		made.service = plan.id; made.timetable_id = day.id; made.passenger_start = row.get("passenger_start", false) == true
	return made

## The first thing wrong, in the page's words.
static func fault(result: Dictionary) -> String:
	for part in ["fits", "route", "times", "start"]:
		if result[part].state == Check.BAD: return result[part].text
	return "This service is not complete."

static func on_railway(plan: Dictionary, result: Dictionary, day: Dictionary, held: Dictionary, progress: Callable = Callable(), cancelled: Callable = Callable()) -> Dictionary:
	var departure := float(result.stops[0].dep) * 60.0
	var clock := StartRoads.state_before(held.clocks, departure)
	var found := Times.catalogue(day.times)
	if not found.ok: return found
	var state: Array = found.data.states.filter(func(s): return absf(float(s.clock) - clock) < .001)
	if state.is_empty(): return Snapshot.error("The day has no state before this departure.")
	var loaded := Times.load_state(state[0], day.times)
	if not loaded.ok: return loaded
	var w: RailWorld = loaded.world
	if w.dispatcher().predictive.enabled != (day.dispatcher == "predictive"): return Snapshot.error("Prepared journey uses a different dispatcher. Update the game.")
	var advance := Advance.new(w)
	advance.to_time(departure - Rules.LATEST_ENTRY)
	var settled := w.clock_seconds() + SETTLE
	var entered := {}
	while true:
		if cancelled.is_valid() and cancelled.call(): return Snapshot.error("Loading cancelled.")
		if w.clock_seconds() >= settled - .001:
			entered = enter(w, plan, result)
			if entered.ok: break
			if not entered.wait: return Snapshot.error(entered.reason)
			settled = w.clock_seconds() + SETTLE
		if advance.done: break
		advance.step(STEP)
		if progress.is_valid() and w.clock_seconds() > clock + SETTLE + STEP: progress.call(w.clock_seconds(), "%s at %s: %s" % [Check.platform(Roads.model(), result.stops[0].road), result.stops[0].name, entered.get("reason", "")] if entered.has("reason") else "")
	if not entered.get("ok", false):
		StartRoads.refuse(day, result.stops[0].road, departure, str(entered.get("by", "another train")))
		return Snapshot.error("%s at %s does not clear in time: %s. Choose another time or platform." % [Check.platform(Roads.model(), result.stops[0].road), result.stops[0].name, str(entered.get("reason", advance.report))])
	return {ok = true, reason = "", world = w, session = {}}

## Puts the train on its platform, standing, if the railway lets it. {ok, wait, reason}: `wait`, ask again later.
static func enter(w: RailWorld, plan: Dictionary, result: Dictionary) -> Dictionary:
	var row := Consists.find(plan.rake)
	var t := Consists.train(row, plan.id)
	var first: Dictionary = result.stops[0]
	t.path = [{edge = first.road, dir = first.direction}]
	w.trains[t.id] = t
	var timed := w.set_timetable(t.id, Check.timetable(result))
	if not timed.ok: w.trains.erase(t.id); return {ok = false, wait = false, reason = timed.reason}
	w.place_train(t, first.road, t.timetable.stops[0].s, first.direction)
	t.lifecycle = "scheduled"
	var reason := ""; var by := ""
	if not Life.can_enter(w, t):
		by = str(w.occupancy().get(first.road, ""))
		reason = "%s is there" % by if not by.is_empty() else "it is kept for a train that is coming"
		if by.is_empty(): by = "a train that is coming"
	else:
		var shut: Array = w.dispatcher()._planner.way_out.shut_in(w, w.dispatcher()._planner, t)
		if not shut.is_empty(): by = ", ".join(shut); reason = "it is the way out for " + by
	if not reason.is_empty(): w.trains.erase(t.id); return {ok = false, wait = true, reason = reason, by = by}
	t.service_name = Check.title(Roads.model(), plan)
	t.dispatch_priority = Rules.priority(plan)
	t.journey = {origin = first.name, destination = result.stops[-1].name, category = Rules.type_of(plan.type).id}
	t.automatic = true; t.controller = -1.0
	t.lifecycle = "active"; t.status = "Preparing for booked departure"
	w.dispatcher().predictive.services_changed()
	return {ok = true, wait = false, reason = ""}

## A custom service as it was last played, as the front page's restart takes one; {} when there is none.
static func again(id: String) -> Dictionary:
	var plan := Services.last_played(id)
	return {} if plan.is_empty() else {id = plan.id, name = plan.name if not str(plan.name).is_empty() else plan.id, plan = plan}
