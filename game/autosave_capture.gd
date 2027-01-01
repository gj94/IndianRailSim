extends RefCounted
## The checkpoint of an autosave, equal byte for byte to sim/world_snapshot.gd capture(), with less held up on the main thread
## (docs/performance.md "The five-minute save"). capture() copies the passenger records of every running train at each save:
## 12 MB on the day of 733 trains, two thirds of the 140 ms the frame stood still. They change at stops only, so here a copy is
## kept until they do. warm() makes the copies ahead, a little a frame; capture() takes one only if it equals the live record.
## The proper place for this is capture() itself (its `cache`); when it is there, this file can go.
const Snapshot := preload("res://sim/world_snapshot.gd")
## The fields this file knows, in the simulation's order. If the simulation saves others, its own capture is used.
const TRAIN := ["lifecycle","id","length","path","head_s","speed","odometer","controller","emergency","automatic","service_name","stock_kind","rake_profile","cab_end","can_change_ends","destination","service_complete","status","depot","passengers","dispatch_priority","mass","max_power","max_accel","max_speed","service_decel","emergency_decel"]
const TIMETABLE := ["departure","stops","index","at_stop","actual_arrivals","actual_departures","missed_stop","passenger_release"]
const ARRIVAL := ["station_approach","horn_sequence","horn_pending_at","horn_emitted_at","horn_ready_at"]
static var SHARES := clampi(OS.get_processor_count()/2,2,8)
var _world := 0
var _riders := {}  # train id -> passenger record of a running train
var _still := {}   # train id -> whole record of a train that is not running
var _signals := {} # signal id -> copy
var _next := 0     # warm(): the next train
var _ids: Array = []

static func known() -> bool:
	return TRAIN==Snapshot.TRAIN and TIMETABLE==Snapshot.TIMETABLE and ARRIVAL==Snapshot.ARRIVAL

func _on(w: RailWorld) -> void:
	if w.get_instance_id()==_world:return
	_world=w.get_instance_id();_riders={};_still={};_signals={};_next=0;_ids=[]

## A kept copy is used only when it IS what the railway holds at this moment: compared value by value (types too), never by a
## counter or a time that some change might forget to move. Comparing costs a quarter of copying. `==` does not look at the order
## of keys, which the file has, so that is compared as well.
static func _same(live, kept) -> bool:
	return live==kept and (not live is Dictionary or live.keys()==kept.keys())

## `fresh` takes the new copies: several threads read the kept ones at once, and only the main thread adds to them.
func _riders_of(t: Train, fresh: Dictionary) -> Dictionary:
	var kept=_riders.get(t.id)
	if kept==null or not _same(t.passengers,kept):
		kept=t.passengers.duplicate(true);fresh.riders[t.id]=kept
	return kept

static func _same_table(tt, kept) -> bool:
	if tt==null or kept==null:return tt==null and kept==null
	for key in TIMETABLE:
		if not _same(tt.get(key),kept[key]):return false
	return true

## Whether a whole kept record is what capture() would write of this train now.
static func _same_record(t: Train, kept: Dictionary) -> bool:
	for key in TRAIN:
		if not _same(t.get(key),kept[key]):return false
	for key in ARRIVAL:
		if not _same(t.get(key),kept[key]):return false
	return _same(t.journey,kept.get("journey",{})) and _same(t.lookahead_cache,kept.get("lookahead_cache",{})) and _same(t.cab,kept.get("cab",{})) \
		and _same_table(t.timetable,kept.timetable) and _same_table(t.completed_timetable,kept.completed_timetable) \
		and kept.shared_timetable==(t.timetable!=null and t.timetable==t.completed_timetable)

## One train's record, as capture() writes it (the order of the keys counts).
func _record(t: Train, fresh: Dictionary) -> Dictionary:
	if t.lifecycle!="active":
		var kept=_still.get(t.id)
		if kept!=null and _same_record(t,kept):return kept
	var data:={}
	for key in TRAIN:
		if key=="passengers":
			data[key]=_riders_of(t,fresh) if t.lifecycle=="active" else t.passengers.duplicate(true)
			continue
		var value=t.get(key)
		data[key]=value.duplicate(true) if value is Array or value is Dictionary else value
	if not t.journey.is_empty():data.journey=t.journey.duplicate(true)
	data.merge(Snapshot.fields(t,ARRIVAL))
	if not t.lookahead_cache.is_empty():data.lookahead_cache=t.lookahead_cache.duplicate(true)
	if not t.cab.is_empty():data.cab=t.cab.duplicate(true)
	data.timetable=Snapshot.fields(t.timetable,TIMETABLE) if t.timetable!=null else null
	data.completed_timetable=Snapshot.fields(t.completed_timetable,TIMETABLE) if t.completed_timetable!=null else null
	data.shared_timetable=t.timetable!=null and t.timetable==t.completed_timetable
	if t.lifecycle!="active":fresh.still[t.id]=data
	return data

static func _nothing() -> Dictionary:
	return {riders={},still={}}

func _keep(fresh: Dictionary) -> void:
	_riders.merge(fresh.riders,true);_still.merge(fresh.still,true)

static func _railway(w: RailWorld, kept: Dictionary) -> Dictionary:
	preload("res://game/frame_threads.gd").waited_for()
	return Snapshot._world_fields(w,kept)

func _records(list: Array) -> Dictionary:
	if OS.get_thread_caller_id()!=OS.get_main_thread_id():preload("res://game/frame_threads.gd").waited_for()
	var fresh:=_nothing();var data:=[]
	for t: Train in list:data.append(_record(t,fresh))
	return {data=data,fresh=fresh}

## Copies ahead of a save, for at most `usec` of this frame (and one train more); true when every train has had its turn.
## Nothing is trusted later: capture() compares every copy.
func warm(w: RailWorld, usec: int) -> bool:
	_on(w)
	if not known():return true
	var until:=Time.get_ticks_usec()+usec
	if _next>=_ids.size():_ids=w.trains.keys();_next=0
	var fresh:=_nothing()
	while _next<_ids.size() and Time.get_ticks_usec()<until:
		var t: Train=w.trains.get(_ids[_next]);_next+=1
		if t==null:continue
		# Only a hint of what is worth copying again: whatever it misses, capture() sees and copies itself.
		if t.lifecycle=="active":
			var kept=_riders.get(t.id)
			if kept==null or kept.get("revision")!=t.passengers.get("revision") or kept.get("phase")!=t.passengers.get("phase"):_riders_of(t,fresh)
		elif not _still.has(t.id) or _still[t.id].lifecycle!=t.lifecycle:_record(t,fresh)
	_keep(fresh)
	return _next>=_ids.size()

func capture(w: RailWorld, session: Dictionary) -> Dictionary:
	if not known():return Snapshot.capture(w,session)
	_on(w)
	# Reading 733 trains and 3,326 signals is shared by threads of our own while this one waits for them, so the railway
	# stands still as before. They live for this save only; the shared pool may be busy with long jobs.
	var all: Array=w.trains.values();var share:=ceili(all.size()/float(SHARES));var parts: Array[Thread]=[]
	for i in range(1,SHARES):
		var part:=Thread.new();parts.append(part);part.start(_records.bind(all.slice(i*share,(i+1)*share)))
	var kept_signals:={Snapshot.KEPT_SIGNALS:_signals}
	var signals:=Thread.new();signals.start(_railway.bind(w,kept_signals))
	var done: Array=[_records(all.slice(0,share))]
	var switches:={};var trains:=[]
	for id in w.graph.switches:switches[id]=w.graph.switches[id].reversed
	var dispatcher:=Snapshot.fields(w.dispatcher(),Snapshot.DISPATCH)
	for part in parts:done.append(part.wait_to_finish())
	for part in done:
		trains.append_array(part.data);_keep(part.fresh)
	var result:={format="train-game-save",version=Snapshot.VERSION,layout=Snapshot.Pack.layout_id(w),layout_signature=Snapshot.kept_signature(w),
		world=signals.wait_to_finish(),trains=trains,switches=switches,dispatcher=dispatcher,
		future=Snapshot.fields(w.dispatcher().future_clearances,Snapshot.FUTURE),session=session.duplicate(true)}
	_signals=kept_signals[Snapshot.KEPT_SIGNALS]
	if w.dispatcher().predictive.enabled:result.predictive=w.dispatcher().predictive.checkpoint(not w.dispatcher()._cycle.is_empty())
	if w.scenery.get("boundary_network",false):result.boundary_network=true
	if w.disruptions!=null:result.disruptions=w.disruptions.checkpoint()
	result.service_entry=w._next_service_entry
	if not w.dispatcher()._vb_yield.is_empty():result.vb_yield=w.dispatcher()._vb_yield.duplicate(true)
	return result
