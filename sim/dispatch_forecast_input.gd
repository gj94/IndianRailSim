extends RefCounted
## Called only by the simulation owner. Worker input is detached scalar data;
## topology is immutable after construction and contains no engine resources.
const Berths:=preload("res://sim/berth_clearance.gd")
const Reversal:=preload("res://sim/reversal.gd")
const Frames:=preload("res://sim/line_frames.gd")

static func topology(w: RailWorld) -> Dictionary:
	var result:={edges={},stations=[],frames=w.scenery.get("frames",[])}
	for id: String in w.graph.edges:
		if w.depots.has(id):continue
		var e: Dictionary=w.graph.edges[id];var adjacent:={"1":[],"-1":[]}
		for direction in [1,-1]:
			var node: String=w.graph.exit_node(id,direction);var exits:=[]
			if w.graph.switches.has(node):
				var sw: Dictionary=w.graph.switches[node]
				exits=[sw.normal,sw.reverse] if id==sw.trunk else [sw.trunk]
			else:exits=w.graph.nodes[node].edges
			for other: String in exits:
				if other==id or w.depots.has(other):continue
				var dir:=1 if w.graph.edges[other].a==node else -1
				if w.graph.allows(other,dir):adjacent[str(direction)].append({edge=other,dir=dir})
		result.edges[id]={length=e.length,limit=e.speed_limit,start=e.get("chainage_start",0.0),end=e.get("chainage_end",0.0),next=adjacent,station=""}
	for st: Dictionary in w.stations:
		var roads:=[]
		for road: String in st.platform_tracks:
			if not result.edges.has(road):continue
			result.edges[road].station=st.code
			var details: Dictionary=st.platform_details[road]
			var bounds:=Berths.limits(w,road,false);var platform:=Berths.limits(w,road,true)
			roads.append({id=road,main=details.get("service","")=="main",lane=details.get("lane","M"),storage=details.get("storage",false),
				bounds=[bounds.x,bounds.y],platform=[platform.x,platform.y],passenger=details.get("platform_width",0)>0})
		result.stations.append({code=st.code,name=st.name,s=st.s,half=st.get("yard_half",500.0),halt=st.get("through_halt",false),roads=roads})
		# Walayar's Down roads on line B (LineFrames.station_s).
		if st.has("lane_axis"):result.stations[-1].lane_axis=st.lane_axis
	return result

static func chainage(w: RailWorld,t: Train) -> float:
	var e: Dictionary=w.graph.edges[t.path[0].edge]
	return lerpf(e.get("chainage_start",0.0),e.get("chainage_end",0.0),t.head_s/e.length)

static func _calls(w: RailWorld,t: Train,frames: Array,here: float) -> Array:
	var tt=t.timetable;var calls:=[]
	var first: int=tt.index+(1 if tt.at_stop else 0)
	var places:=preload("res://sim/dispatch_prediction.gd").call_places(w,t,here,frames,first)
	for i in range(first,tt.stops.size()):
		var stop: Dictionary=tt.stops[i]
		calls.append({code=Frames.call_code(stop),road=stop.block,s=stop.s,chainage=places[i-first],
			arrival=tt.planned_arrival(i),departure=tt.planned_departure(i),dwell=tt.stand_seconds(i),final=i==tt.stops.size()-1})
		# A reversal still to be made: the train leaves the call the other way, its
		# head where its tail stood (sim/reversal.gd, DispatchForecast.arrival).
		if Reversal.is_reversal(stop):
			calls[-1].reverse=true;calls[-1].depart_s=float(stop.depart_s)
	return calls

static func train(w: RailWorld,t: Train) -> Dictionary:
	var tt=t.timetable;var calls:=[]
	# Calls are expressed on this train's present axis, along its booked way.
	var frames: Array=w.scenery.get("frames",[]);var here:=chainage(w,t)
	if RailWorld.native_core:
		# Fast path: the list is the same from one forecast to the next until the
		# train makes a call, is given another road, or crosses to the other
		# line's axis. Workers only ever see a copy (Worker.Job).
		var first: int=tt.index+(1 if tt.at_stop else 0)
		var side: int=preload("res://sim/line_frames.gd").side(frames,here)*2+(1 if t.path[0].dir>0 else 0)
		var next_road: String=tt.stops[first].block if first<tt.stops.size() else ""
		var next_marker: float=tt.stops[first].s if first<tt.stops.size() else 0.0
		var kept: Dictionary=t.forecast_calls
		if kept.is_empty() or not is_same(kept.table,tt) or kept.first!=first or kept.count!=tt.stops.size() or kept.departure!=tt.departure or kept.side!=side or kept.road!=next_road or kept.marker!=next_marker:
			kept={table=tt,first=first,count=tt.stops.size(),departure=tt.departure,side=side,road=next_road,marker=next_marker,calls=_calls(w,t,frames,here)}
			t.forecast_calls=kept
		calls=kept.calls
		if RailWorld.verify_native and calls!=_calls(w,t,frames,here):w._native_mismatch("forecast calls "+t.id)
	else:calls=_calls(w,t,frames,here)
	var tail:=[];var behind: float=t.head_s if t.path[0].dir==1 else w.graph.edges[t.path[0].edge].length-t.head_s
	for part: Dictionary in t.path.slice(1):
		tail.append({behind=behind,limit=w.graph.edges[part.edge].speed_limit});behind+=w.graph.edges[part.edge].length
	var current: Dictionary=tt.stops[tt.index]
	# The player's train standing at a reversing call before its driver changed
	# ends is forecast as it will leave: the other way, from its tail.
	if Reversal.pending(tt) and t.path[0].edge==current.block:
		return _turned(train_item(w,t,calls,tail,current,tt),current)
	return train_item(w,t,calls,tail,current,tt)

static func _turned(item: Dictionary,current: Dictionary) -> Dictionary:
	item.direction=int(current.depart_direction);item.head_s=float(current.depart_s);item.tail_limits=[]
	return item

static func train_item(w: RailWorld,t: Train,calls: Array,tail: Array,current: Dictionary,tt) -> Dictionary:
	return {id=t.id,edge=t.path[0].edge,head_s=t.head_s,direction=t.path[0].dir,chainage=chainage(w,t),clock=w.clock_seconds(),
		speed=t.speed,length=t.length,max_speed=t.max_speed,accel=t.max_accel,power=t.max_power,mass=t.mass,decel=t.service_decel,drag=t.drag_factor,
		calls=calls,tail_limits=tail,priority=t.dispatch_priority,at_stop=tt.at_stop,release=tt.release_time() if tt.at_stop else w.clock_seconds(),
		current_call={code=Frames.call_code(current),road=current.block,dwell=tt.stand_seconds(tt.index),departure=tt.planned_departure(tt.index),final=tt.index==tt.stops.size()-1},
		departure_allowance=maxf(0,t.horn_ready_at-w.clock_seconds()) if t.horn_ready_at>=0 else 5.0,
		manual=not t.automatic,emergency=t.emergency,call_index=tt.index,missed=tt.missed_stop}

## `known_claims`: claims(w) already worked out at this instant (fast path), or null.
static func frame(w: RailWorld,known_claims=null) -> Dictionary:
	var engine=w.dispatcher();var trains:=[];var occupied:=w.occupancy().duplicate()
	var one: Dictionary=w._fouls.get("as_one",{})
	for road: String in one:
		if occupied.has(road):
			for other: String in one:
				if one[other]==one[road] and not occupied.has(other):occupied[other]=occupied[road]
	for t: Train in w.active_trains():
		# An empty rake coming out of a depot (depot_starts) is not forecast: its depot road is off the forecast's map.
		if t.timetable==null or t.service_complete or t.depot.get("phase","")=="positioning" or preload("res://sim/depot_starts.gd").standing_start(w,t):continue
		var item:=train(w,t)
		item.operator_hold=engine.operator_holds.has(t.id)
		item.platform_override=engine.platform_preferences.has(t.id)
		item.crossing=engine.future_clearances.controls_order(t.id)
		item.advisory_held=w.dispatch_holds.has(t.id)
		var ahead_signal: Dictionary=w.next_signal(t)
		item.inhibited=not ahead_signal.is_empty() and engine.inhibited_signals.has(ahead_signal.id)
		trains.append(item)
	var held: Dictionary
	if known_claims==null:held=claims(w)
	else:
		held=known_claims
		if RailWorld.verify_native:
			var scripted:=claims(w)
			if scripted!=held or scripted.keys()!=held.keys():w._native_mismatch("forecast claims")
	return {clock=w.clock_seconds(),time=w.time,trains=trains,occupied=occupied,claims=held,holds=w.dispatch_holds.duplicate(true)}

static func claims(w: RailWorld) -> Dictionary:
	var engine=w.dispatcher();var result:={}
	var approaching:={}
	var planner=engine._planner
	# Fast path (exact): the approach chains straight from the track mirror, by
	# signal index, as approach_signals would make them (it asks the mirror on the
	# same terms), without a Dictionary for every signal of every chain; the
	# platform roads' holders are named by the same index. Not while the planner
	# keeps chains for an evaluation in progress: then they are asked of it.
	var by_index: bool=w.native_live() and engine.inhibited_signals.is_empty() and not planner._evaluating and not RailWorld.verify_native
	var nearest_train:={};var nearest:={}
	var reach: float=25000.0 if w._native_geographic else 5000.0
	# Perf (exact): with the mirror live, the platform roads' holders are named
	# first (platform_claims only reads the mirror, so asking it before the walk
	# below gives the same answer). Of the approach chains only the signals among
	# those holders that have no owner are ever looked up below, so only they are
	# kept from each chain (the nearest train of each, found the same way: the
	# least distance, the first train in order on a tie); and with no such signal
	# no chain is looked up at all (asking for one changes nothing). Not in the
	# verify mode, which compares every routed signal's answer.
	var restrict: bool=w.native_live() and not RailWorld.verify_native
	var held: Dictionary={}
	var needed:={}
	if restrict:
		held=w._core.platform_claims()
		for road: String in held:
			var holder: Dictionary=w.signals[w._native_signal_ids[held[road]]]
			if holder.owner.is_empty():needed[held[road] if by_index else holder.id]=true
	for t: Train in w.active_trains():
		if restrict and needed.is_empty():break
		# An empty rake coming out of a depot (depot_starts) is not forecast: its depot road is off the forecast's map.
		if t.timetable==null or t.service_complete or t.depot.get("phase","")=="positioning" or preload("res://sim/depot_starts.gd").standing_start(w,t):continue
		if by_index:
			var chain: PackedFloat64Array=w._core.approach_signals(t.path[0].edge,t.path[0].dir,t.head_s,reach,t.id)
			for i in range(0,chain.size(),2):
				var index: int=int(chain[i])
				if restrict and not needed.has(index):continue
				var distance: float=chain[i+1]
				if not nearest.has(index) or distance<nearest[index]:nearest[index]=distance;nearest_train[index]=t.id
			continue
		for ahead: Dictionary in planner.approach_signals(w,t):
			if restrict and not needed.has(ahead.id):continue
			if not approaching.has(ahead.id) or ahead.distance<approaching[ahead.id].distance:approaching[ahead.id]={id=t.id,distance=ahead.distance}
	if w.native_live():
		# Fast path: the mirror walks the routes and names the platform roads.
		if not restrict:held=w._core.platform_claims()
		for road: String in held:
			var index: int=held[road]
			var sig: Dictionary=w.signals[w._native_signal_ids[index]]
			if by_index:result[road]=sig.owner if not sig.owner.is_empty() else nearest_train.get(index,"@committed")
			else:result[road]=sig.owner if not sig.owner.is_empty() else approaching.get(sig.id,{}).get("id","@committed")
		if RailWorld.verify_native:
			var scripted:={}
			for sig: Dictionary in w.routed_signals():
				for part: Dictionary in sig.route:
					if part.edge.get_slice("_P",1).is_valid_int():scripted[part.edge]=sig.owner if not sig.owner.is_empty() else approaching.get(sig.id,{}).get("id","@committed")
			if scripted!=result or scripted.keys()!=result.keys():w._native_mismatch("platform claims")
	else:
		for sig: Dictionary in w.routed_signals():
			for part: Dictionary in sig.route:
				if part.edge.get_slice("_P",1).is_valid_int():result[part.edge]=sig.owner if not sig.owner.is_empty() else approaching.get(sig.id,{}).get("id","@committed")
	# Only a road that a clearance plan names can have an owner (perf: with no plan,
	# as usual, none has, and the walk asked about every platform road on the map).
	var future=engine.future_clearances
	var named:={}
	for p in future.plans:
		named[p.future_road]=true;named[p.opponent_road]=true;named[p.escape_road]=true
	for road: String in future.blocked:
		if not result.has(road):result[road]=future.BLOCKED
	if named.is_empty():return result
	for st: Dictionary in w.stations:
		for road: String in st.platform_tracks:
			if not named.has(road):continue
			var owner: String=future.owner(road)
			if not owner.is_empty():result[road]=owner
	return result
