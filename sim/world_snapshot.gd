extends RefCounted
## Versioned, data-only railway checkpoints. Loading constructs an isolated world.
const Pack := preload("res://sim/service_pack.gd")
const Timetable := preload("res://sim/timetable.gd")
const VERSION := 1
const WORLD := ["time","clock_start","protection","signals","depot_reservations","dispatch_notices","dispatch_holds","dispatch_history","events","_event_seq","_next_auto_update"]
const TRAIN := ["lifecycle","id","length","path","head_s","speed","odometer","controller","emergency","automatic","service_name","stock_kind","rake_profile","cab_end","can_change_ends","destination","service_complete","status","depot","passengers","dispatch_priority","mass","max_power","max_accel","max_speed","service_decel","emergency_decel"]
const TIMETABLE := ["departure","stops","index","at_stop","actual_arrivals","actual_departures","missed_stop","passenger_release"]
const DISPATCH := ["enabled","manual_service","hold_maruthur","operator_holds","inhibited_signals","platform_preferences","states","journal","alerts","revision","cycles","_next_tick","_wait_since","_last_state","_advisory_release_until","_seq","_cycle"]
const FUTURE := ["enabled","plans","_next_search"]
const ARRIVAL := ["station_approach","horn_sequence","horn_pending_at","horn_emitted_at","horn_ready_at"]

## The signature a capture writes. A railway's layout does not change while it
## runs, and hashing it costs 1.8 s on the Kerala map, so it is worked out once
## for each railway (at its first capture, or when it is restored), not once for
## each save. Until 1 December 2026 every save, autosave and saved state of a
## prepared day paid it: 1,766 of the 1,847 ms a capture took at 08:00.
## `signature()` itself stays a plain calculation.
const KEPT_SIGNATURE := "layout_signature"

static func kept_signature(w: RailWorld) -> String:
	if not w.has_meta(KEPT_SIGNATURE):w.set_meta(KEPT_SIGNATURE,signature(w))
	return w.get_meta(KEPT_SIGNATURE)

static func signature(w: RailWorld, legacy_depot_limits: bool=false) -> String:
	# Platform faces/clearance and depot inventory affect valid saved movements too.
	var platforms:=[]
	for station in w.stations:
		var row:={}
		for key in ["code","passenger_open","through_halt","platform_tracks","platform_details"]:row[key]=station.get(key)
		platforms.append(row)
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes([Pack.signature(w,legacy_depot_limits),platforms,w.depots,w.single_line_sections,w.automatic_signals]))
	return hash.finish().hex_encode()

## fields(w, WORLD), with the signals (3,326 of them, most unchanged from one autosave to
## the next) taken from the last capture's copies where they are equal to them: comparing
## costs a quarter of copying. Kept copies are shared like the trains' (see capture()).
const KEPT_SIGNALS := "\nsignals"
static func _world_fields(w: RailWorld, cache) -> Dictionary:
	if cache==null:return fields(w,WORLD)
	var kept: Dictionary=cache.get(KEPT_SIGNALS,{})
	var copies:={}
	for id in w.signals:
		var sig: Dictionary=w.signals[id]
		var copy=kept.get(id)
		copies[id]=copy if copy!=null and copy==sig else sig.duplicate(true)
	cache[KEPT_SIGNALS]=copies
	var result:={}
	for key in WORLD:result[key]=copies if key=="signals" else w.get(key)
	for key in WORLD:
		if key!="signals" and (result[key] is Array or result[key] is Dictionary):result[key]=result[key].duplicate(true)
	return result

static func fields(object, names: Array) -> Dictionary:
	var result:={}
	for key in names:result[key]=object.get(key)
	return result.duplicate(true)

## Everything capture() reads of a train, hashed field by field (containers by content).
static func _stamp(t: Train) -> Array:
	var stamp:=[t.lifecycle]
	for key in TRAIN:stamp.append(hash(t.get(key)))
	for key in ARRIVAL:stamp.append(hash(t.get(key)))
	stamp.append(hash(t.journey));stamp.append(hash(t.lookahead_cache));stamp.append(hash(t.cab))
	for timetable in [t.timetable,t.completed_timetable]:
		if timetable==null:
			stamp.append(0)
			continue
		for key in TIMETABLE:stamp.append(hash(timetable.get(key)))
	stamp.append(t.timetable!=null and t.timetable==t.completed_timetable)
	return stamp

static func apply(object, data: Dictionary, names: Array) -> void:
	for key in names:object.set(key,data[key])

## `cache` (optional, the game's autosave): a Dictionary kept between captures. A train
## that is not running (scheduled, stored, exited) and whose saved fields all hash as they
## did at the last capture reuses that capture's copy instead of being copied again: at
## 08:00 two thirds of a capture was re-copying the passenger records of finished trains
## (4 Dec 2026: 110-160 ms on the main thread). The result is equal, value for value, to a
## capture without the cache (tests/test_snapshot_cache.gd); reused train records are
## shared between checkpoints and must not be changed (restore() copies before use).
## Without `cache` nothing here runs: day-making and every tool capture as before.
static func capture(w: RailWorld, session: Dictionary = {}, cache = null) -> Dictionary:
	var trains:=[];var switches:={}
	for t: Train in w.trains.values():
		var stamp: Array=[]
		if cache!=null and t.lifecycle!="active":
			stamp=_stamp(t)
			var kept=cache.get(t.id)
			if kept!=null and kept.stamp==stamp:
				trains.append(kept.data)
				continue
		var data:=fields(t,TRAIN)
		if not t.journey.is_empty():data.journey=t.journey.duplicate(true)
		data.merge(fields(t,ARRIVAL))
		# Optional extension: a held AI driver decision (see RailWorld._drive_automatic).
		if not t.lookahead_cache.is_empty():data.lookahead_cache=t.lookahead_cache.duplicate(true)
		# Optional extension: a train driven by hand, its brake part applied (Train.cab).
		if not t.cab.is_empty():data.cab=t.cab.duplicate(true)
		data.timetable=fields(t.timetable,TIMETABLE) if t.timetable!=null else null
		data.completed_timetable=fields(t.completed_timetable,TIMETABLE) if t.completed_timetable!=null else null
		data.shared_timetable=t.timetable!=null and t.timetable==t.completed_timetable
		trains.append(data)
		if cache!=null:
			if stamp.is_empty():cache.erase(t.id)
			else:cache[t.id]={stamp=stamp,data=data}
	for id in w.graph.switches:switches[id]=w.graph.switches[id].reversed
	var result:={format="train-game-save",version=VERSION,layout=Pack.layout_id(w),layout_signature=kept_signature(w),
		world=_world_fields(w,cache),trains=trains,switches=switches,dispatcher=fields(w.dispatcher(),DISPATCH),
		future=fields(w.dispatcher().future_clearances,FUTURE),session=session.duplicate(true)}
	# Optional extension: original Classic checkpoints remain byte-identical.
	if w.dispatcher().predictive.enabled:result.predictive=w.dispatcher().predictive.checkpoint()
	if w.scenery.get("boundary_network",false):result.boundary_network=true
	if w.disruptions!=null:result.disruptions=w.disruptions.checkpoint()
	# Optional extension: when services next enter (RailWorld.step asks once a second). Without it a
	# loaded railway asks at once, and a train enters up to a second before its time in the unsaved one.
	# Only in a player's save and where things go wrong: a prepared day's states stay byte-identical.
	if w.disruptions!=null or not session.is_empty():
		result.service_entry=w._next_service_entry
		# And since when a train gives way to a Vande Bharat (DispatchEngine.VB_YIELD_MAX counts from there).
		if not w.dispatcher()._vb_yield.is_empty():result.vb_yield=w.dispatcher()._vb_yield.duplicate(true)
	return result

static func restore(data) -> Dictionary:
	if not data is Dictionary or data.get("format")!="train-game-save":return error("This is not a Train Game save")
	if data.get("version")!=VERSION:return error("This save uses an unsupported version")
	if not data.get("layout") is String or data.layout not in ["kerala_coast","southern_corridor","first_line"]:return error("Unknown saved railway")
	if not data.get("world") is Dictionary or not data.get("dispatcher") is Dictionary or not data.get("future") is Dictionary or not data.get("switches") is Dictionary or not data.get("session") is Dictionary:return error("Incomplete save")
	if not data.get("trains") is Array or data.trains.is_empty() or data.trains.size()>Pack.MAX_SERVICES:return error("Invalid saved service list")
	data=data.duplicate(true) # Restoring/stepping must never mutate the checkpoint.
	if not data.dispatcher.has("_cycle"):data.dispatcher._cycle={} # saves from before spread decision cycles
	var boundaries=data.get("boundary_network",false)
	if not boundaries is bool or (boundaries and data.layout!="kerala_coast"):return error("Invalid saved boundary network")
	var w:=Pack.blank(data.layout,boundaries)
	var current:=kept_signature(w) # (a prepared railway brings its own)
	if data.get("layout_signature")!=current and data.get("layout_signature")!=signature(w,true):return error("The track, platforms or signalling layout has changed; this save cannot be resumed in this build")
	if not matches(w,data.world,WORLD) or not matches(w.dispatcher(),data.dispatcher,DISPATCH) or not matches(w.dispatcher().future_clearances,data.future,FUTURE):return error("Invalid railway state")
	if not is_finite(data.world.time) or data.world.time<0 or not is_finite(data.world.clock_start):return error("Invalid saved clock")
	if data.switches.size()!=w.graph.switches.size() or data.world.signals.size()!=w.signals.size():return error("Incomplete points or signals")
	for id in data.switches:
		if not w.graph.switches.has(id) or not data.switches[id] is bool:return error("Invalid saved points")
		w.graph.switches[id].reversed=data.switches[id]
	w.trains.clear()
	for entry in data.trains:
		if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty() or w.trains.has(entry.id):return error("Invalid or duplicate train")
		if not entry.has("lifecycle"): entry.lifecycle="active"
		if entry.lifecycle not in ["active","scheduled","stored","exited"]: return error("Invalid service lifecycle")
		var t:=Train.new(entry.id,1)
		if not matches(t,entry,TRAIN):return error("Incomplete train "+entry.id)
		for key in ["length","head_s","speed","odometer","controller","mass","max_power","max_accel","max_speed","service_decel","emergency_decel"]:
			if not is_finite(entry[key]):return error("Invalid train physics")
		if entry.length<=0 or entry.mass<=0 or entry.max_speed<=0 or entry.service_decel<=0 or entry.emergency_decel<=0 or entry.speed<0 or absf(entry.controller)>1:return error("Invalid train controls")
		if not valid_path(w,entry.path) or entry.head_s<0 or entry.head_s>w.graph.edges[entry.path[0].edge].length+.001:return error("Invalid occupied track for "+entry.id)
		if not entry.stock_kind.begins_with("ported:") or entry.stock_kind.trim_prefix("ported:") not in preload("res://sim/stock/ported_stock.gd").CHOICES:return error("Unsupported saved rolling stock")
		var stock=preload("res://sim/stock/ported_stock.gd")
		if stock.resolve_profile(entry.stock_kind.trim_prefix("ported:"),entry.rake_profile) not in stock.profiles(entry.stock_kind.trim_prefix("ported:")):return error("Invalid saved rake")
		apply(t,entry,TRAIN)
		t.drag_factor=stock.drag_for(entry.stock_kind.trim_prefix("ported:"))
		var journey=entry.get("journey",{})
		if not preload("res://sim/boundary_services.gd").journey_reason(journey).is_empty():return error("Invalid saved journey identity")
		t.journey=journey.duplicate(true)
		# Optional extension: R29-R32 journeys retain compatibility.
		for key in ARRIVAL:
			if entry.has(key):
				if typeof(entry[key]) != typeof(t.get(key)): return error("Invalid arrival state")
				t.set(key,entry[key])
		if not t.station_approach.is_empty():
			if not t.station_approach.get("key") is String or not (t.station_approach.get("ceiling") is float) or not is_finite(t.station_approach.ceiling) or t.station_approach.ceiling<0:return error("Invalid approach speed")
		var held=entry.get("lookahead_cache",{})
		if not valid_lookahead_cache(held):return error("Invalid held driver decision")
		t.lookahead_cache=held.duplicate(true)
		if entry.get("cab") is Dictionary:t.cab=entry.cab # (checked where it is read, game/cab_protection.gd)
		if t.horn_sequence<0 or not is_finite(t.horn_pending_at) or not is_finite(t.horn_emitted_at) or not is_finite(t.horn_ready_at):return error("Invalid departure cue")
		# R20 and earlier built-in K1 saves retain the retired scenario cap.
		# Authored packs (including deliberately slower services) remain untouched.
		if _legacy_passenger_cap(data,t):t.max_speed=110.0/3.6
		for key in ["timetable","completed_timetable"]:
			if not entry.has(key):return error("Missing saved timetable")
			if entry[key]==null:continue
			var tt:=Timetable.new()
			if not valid_timetable(w,entry[key],tt):return error("Invalid timetable for "+t.id)
			apply(tt,entry[key],TIMETABLE);t.set(key,tt)
		if entry.get("shared_timetable",false):t.completed_timetable=t.timetable
		if t.lifecycle=="exited" and not preload("res://sim/boundary_services.gd").cleared(w,t):return error("Saved boundary exit has not cleared the whole train")
		w.trains[t.id]=t
	for id in data.world.signals:
		if not w.signals.has(id) or not data.world.signals[id] is Dictionary:return error("Unknown saved signal")
		var saved: Dictionary=data.world.signals[id];var original: Dictionary=w.signals[id]
		for key in original:
			if not saved.has(key) or typeof(saved[key])!=typeof(original[key]):return error("Invalid signal state")
		for key in ["id","edge","dir","s"]:
			if saved[key]!=original[key]:return error("Signal geometry differs")
		if not saved.owner.is_empty() and not w.trains.has(saved.owner):return error("Missing route owner")
		if not saved.destination.is_empty() and not w.signals.has(saved.destination) and not (saved.destination.begins_with("BUFFER:") and w.graph.nodes.has(saved.destination.trim_prefix("BUFFER:"))):return error("Unknown route destination")
		if not saved.route.is_empty() and not valid_path(w,saved.route):return error("Invalid locked route")
	for id in data.world.dispatch_holds:
		var hold=data.world.dispatch_holds[id]
		if not w.trains.has(id) or not hold is Dictionary or not w.trains.has(hold.get("other","")) or hold.get("kind","") not in ["crossing","overtake"]:return error("Invalid dispatch commitment")
	for road in data.world.depot_reservations:
		if not w.depots.has(road) or not w.trains.has(data.world.depot_reservations[road]):return error("Invalid depot reservation")
	for plan in data.future.plans:
		if not plan is Dictionary:return error("Invalid future clearance")
		for key in ["incoming","opponent","vacater"]:
			if not w.trains.has(plan.get(key,"")):return error("Missing future-clearance participant")
		for key in ["future_road","opponent_road","escape_road"]:
			if not w.graph.edges.has(plan.get(key,"")):return error("Missing future-clearance road")
	apply(w,data.world,WORLD)
	apply(w.dispatcher(),data.dispatcher,DISPATCH)
	apply(w.dispatcher().future_clearances,data.future,FUTURE)
	if data.has("predictive"):
		var issue: String=w.dispatcher().predictive.restore(w,data.predictive)
		if not issue.is_empty():return error(issue)
	if data.has("service_entry"):
		var entry=data.service_entry
		if not entry is float or not is_finite(entry) or entry>w.time+1.001:return error("Invalid service entry time")
		w._next_service_entry=entry
	if data.has("vb_yield"):
		if not data.vb_yield is Dictionary:return error("Invalid yield")
		for id in data.vb_yield:
			var row=data.vb_yield[id]
			if not w.trains.has(id) or not row is Dictionary or not w.signals.has(row.get("source","")) or not row.get("since") is float or not is_finite(row.since):return error("Invalid yield")
		w.dispatcher()._vb_yield=data.vb_yield.duplicate(true)
	# Optional extension: only a save of a railway on which things go wrong has it.
	if data.has("disruptions"):
		var wrong: String=load("res://disruptions/control.gd").restore(w,data.disruptions)
		if not wrong.is_empty():return error(wrong)
	return {ok=true,reason="",world=w,session=data.session.duplicate(true)}

static func matches(object, data: Dictionary, names: Array) -> bool:
	for key in names:
		if not data.has(key) or typeof(data[key])!=typeof(object.get(key)):return false
	return true

static func _legacy_passenger_cap(data: Dictionary, t: Train) -> bool:
	var session: Dictionary=data.session
	var authored=session.get("authored_pack",true)
	var builtin: bool=(authored is bool and not authored) or (authored is Dictionary and authored.is_empty())
	if not builtin:return false
	var meta=session.get("meta",{})
	if not meta is Dictionary or meta.has("service_pack"):return false
	return data.layout=="kerala_coast" and t.id=="K1" and t.stock_kind=="ported:icf" and t.rake_profile=="passenger" and is_equal_approx(t.max_speed,65.0/3.6)

static func valid_path(w: RailWorld, path) -> bool:
	if not path is Array or path.is_empty() or path.size()>w.graph.edges.size():return false
	for seg in path:
		if not seg is Dictionary or not w.graph.edges.has(seg.get("edge","")) or seg.get("dir",0) not in [-1,1]:return false
	return true

static func valid_timetable(w: RailWorld, data, tt) -> bool:
	if not data is Dictionary or not matches(tt,data,TIMETABLE):return false
	if data.stops.size()<2 or data.stops.size()>Pack.MAX_STOPS or data.index<0 or data.index>=data.stops.size():return false
	if data.actual_arrivals.size()!=data.stops.size() or data.actual_departures.size()!=data.stops.size():return false
	for stop in data.stops:
		if not stop is Dictionary or not w.graph.edges.has(stop.get("block","")) or stop.get("direction",0) not in [-1,1]:return false
		if not preload("res://sim/boundary_services.gd").stop_reason(w,stop,data.stops.find(stop),data.stops.size()).is_empty():return false
		if not stop.get("name") is String:return false
		for key in ["s","minutes_from_origin","dwell_minutes"]:
			if not (stop.get(key) is float or stop.get(key) is int) or not is_finite(float(stop[key])) or stop[key]<0:return false
	return true

static func error(reason: String) -> Dictionary:
	return {ok=false,reason=reason}

static func valid_lookahead_cache(c) -> bool:
	if not c is Dictionary:return false
	if c.is_empty():return true
	for key in ["odometer","stop_at","station_distance","station_zone","request"]:
		if not c.get(key) is float or is_nan(c[key]):return false
	if not c.get("slices") is int or not c.get("call") is int or c.slices<1:return false
	if not c.get("edge") is String or not c.get("status") is String:return false
	return absf(c.request)<=1.0 and c.size()==9
