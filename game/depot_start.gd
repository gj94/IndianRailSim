extends RefCounted
## "Start in the depot" (service browser, game/launch.gd). A service whose rake comes
## out of a depot (sim/depot_starts.gd) can begin there instead of at its platform:
## the latest five-minute state (persistence/railway_times.gd) before the baseline put
## the rake on its depot road is loaded and run on with every train under AI, which is
## the made day again, unchanged, until the rake is on that road. The caller then hands
## it to the player as any prepared start. Reads sim/, never changes it. The world is
## new and nothing else holds it, so this can run on a loading thread.
const Times:=preload("res://persistence/railway_times.gd")
const Snapshot:=preload("res://sim/world_snapshot.gd")
const Advance:=preload("res://sim/time_skip.gd")
## The rake is waited for this long past the baseline's time at most (never past departure).
const OVERRUN:=600.0

## The states before `spawned`, latest first. The audit notes the rake at its next
## two-second sample, so the latest may already have it out: the caller tries the next.
static func states_before(states: Array,spawned: float) -> Array:
	var found:=states.filter(func(state):return float(state.clock)<spawned)
	found.reverse()
	return found

## `depot` is the service's entry of the day's facts ({road, platform, spawned}).
## `progress` is called with the railway clock as it runs; `cancelled` is asked between steps.
static func prepare(id: String,depot: Dictionary,departure: float,day: Dictionary,progress: Callable=Callable(),cancelled: Callable=Callable()) -> Dictionary:
	if depot.is_empty():return Snapshot.error(id+" does not start from a depot.")
	var times:=Times.catalogue(day.times)
	if not times.ok:return times
	var spawned: float=depot.spawned
	var result:={}
	for state in states_before(times.data.states,spawned).slice(0,2):
		result=Times.load_state(state,day.times)
		if not result.ok:return result
		if not result.world.trains.has(id):return Snapshot.error("Selected service is missing.")
		var waiting: Train=result.world.trains[id]
		# Out already but still standing on its depot road (the first rakes of the day,
		# out at the day's first step): that is the start.
		if waiting.lifecycle=="scheduled" or (on_depot_road(result.world,waiting) and waiting.speed<.01):break
		result=Snapshot.error(id+" is already on the railway at "+result.world.clock_text()+".")
	if result.is_empty():return Snapshot.error("No railway state before "+id+"'s rake comes out of the depot.")
	if not result.ok:return result
	var w: RailWorld=result.world
	if w.dispatcher().predictive.enabled!=(day.dispatcher=="predictive"):return Snapshot.error("Prepared journey uses a different dispatcher. Update the game.")
	var t: Train=w.trains[id]
	if on_depot_road(w,t):
		result.depot_road=t.path[0].edge
		return result
	var advance:=Advance.new(w)
	var started:=advance.to_time(minf(spawned+OVERRUN,departure))
	if not started.ok:return Snapshot.error(started.reason)
	if progress.is_valid():progress.call(w.clock_seconds())
	while not advance.done and t.lifecycle=="scheduled":
		if cancelled.is_valid() and cancelled.call():return Snapshot.error("Loading cancelled.")
		advance.step(.2)
		if progress.is_valid():progress.call(w.clock_seconds())
	if not on_depot_road(w,t):
		var why: String=advance.report if advance.done and not advance.ok else t.status
		return Snapshot.error(id+"'s rake did not come out of the depot this time ("+why+"). Drive it from the platform instead.")
	result.depot_road=t.path[0].edge
	return result

## The service's empty rake standing on a depot road, about to run to its platform.
static func on_depot_road(w: RailWorld,t: Train) -> bool:
	return t.lifecycle=="active" and t.depot.get("phase","")=="positioning" and not t.path.is_empty() and w.depots.has(t.path[0].edge)
