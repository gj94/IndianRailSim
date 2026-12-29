extends RefCounted
## Detached numerical railway forecast. No RailWorld, scenes, signals or mutation
## of live trains. A worker owns this instance and its route cache exclusively.
const SAMPLE_METRES := 60.0
const MAX_DISTANCE := 60000.0
const NativeCore := preload("res://sim/native_core.gd")
var topology: Dictionary
var _paths := {}
## Native twin of route, pieces and running (tools/native/railcore RailForecast),
## used by arrival() when RailWorld.native_core is on. Same numbers as the script.
var _native: RefCounted
var _native_edges := -1

func _init(network: Dictionary) -> void:topology=network

## Shortest legal directional route; branch joins cannot jump between switch arms.
## The input adjacency already excludes depot spurs and incompatible directions.
func route(edge: String, direction: int, target: String) -> Array:
	var cache_key:=edge+":"+str(direction)+":"+target
	if _paths.has(cache_key):return _paths[cache_key]
	var start:=edge+":"+str(direction)
	var queue: Array=[{key=start,edge=edge,dir=direction,cost=0.0}]
	var costs:={start:0.0};var previous:={};var states:={start:{edge=edge,dir=direction}}
	var found:=""
	while not queue.is_empty():
		var current: Dictionary=_pop(queue)
		if current.cost>costs.get(current.key,INF):continue
		if current.edge==target:found=current.key;break
		if current.cost>MAX_DISTANCE:continue
		for next: Dictionary in topology.edges[current.edge].next[str(current.dir)]:
			var key: String=next.edge+":"+str(next.dir)
			var cost: float=current.cost+topology.edges[next.edge].length
			if cost>=costs.get(key,INF):continue
			costs[key]=cost;previous[key]=current.key;states[key]=next
			_push(queue,{key=key,edge=next.edge,dir=next.dir,cost=cost})
	var result:=[]
	while not found.is_empty():
		result.push_front(states[found]);found=previous.get(found,"")
	_paths[cache_key]=result
	return result

func _push(heap: Array, value: Dictionary) -> void:
	heap.append(value);var i:=heap.size()-1
	while i>0:
		var parent: int=(i-1)/2
		if heap[parent].cost<=value.cost:break
		heap[i]=heap[parent];i=parent
	heap[i]=value

func _pop(heap: Array) -> Dictionary:
	var result: Dictionary=heap[0];var last: Dictionary=heap.pop_back()
	if heap.is_empty():return result
	var i:=0
	while i*2+1<heap.size():
		var child:=i*2+1
		if child+1<heap.size() and heap[child+1].cost<heap[child].cost:child+=1
		if last.cost<=heap[child].cost:break
		heap[i]=heap[child];i=child
	heap[i]=last;return result

## Builds the native forecast for a topology once and keeps it in the topology
## itself, for every forecast object made from it (the dispatcher makes one per
## train per cycle, on worker threads). Call from the owner before any worker.
static func prepare_native(network: Dictionary) -> void:
	if network.has("native_forecast") or not RailWorld.native_core or not NativeCore.available() or not ClassDB.class_exists(&"RailForecast"):return
	network.native_forecast=_build_native(network)

## Other limits on some tracks of a prepared map: {edge: m/s}. The lists it was made of are kept
## with it, so nothing is walked again.
static func limits_changed(network: Dictionary,changed: Dictionary) -> void:
	if not network.has("native_forecast"):return
	var lists: Array=network.native_lists
	var limits: PackedFloat64Array=lists[2]
	for id: String in changed:limits[network.native_at[id]]=changed[id]
	lists[2]=limits
	var made: RefCounted=ClassDB.instantiate(&"RailForecast")
	made.setup(lists[0],lists[1],lists[2],lists[3],lists[4])
	network.native_forecast=made

## The native forecast for this topology, or null on the script path.
func _native_forecast() -> RefCounted:
	if not RailWorld.native_core or not NativeCore.available() or not ClassDB.class_exists(&"RailForecast"):return null
	var shared=topology.get("native_forecast")
	if shared!=null:return shared
	if _native!=null and _native_edges==topology.edges.size():return _native
	_native=_build_native(topology)
	_native_edges=topology.edges.size()
	return _native

static func _build_native(topology: Dictionary) -> RefCounted:
	var ids:=PackedStringArray(topology.edges.keys());var at:={}
	var lengths:=PackedFloat64Array();var limits:=PackedFloat64Array()
	for id in ids:
		at[id]=at.size();lengths.append(float(topology.edges[id].length));limits.append(float(topology.edges[id].limit))
	var offsets:=PackedInt32Array([0]);var states:=PackedInt32Array()
	for id in ids:
		for direction in ["-1","1"]:
			for next: Dictionary in topology.edges[id].next[direction]:
				if at.has(next.edge):states.append(at[next.edge]*2+(1 if next.dir==1 else 0))
			offsets.append(states.size())
	var built: RefCounted=ClassDB.instantiate(&"RailForecast")
	built.setup(ids,lengths,limits,offsets,states)
	topology.native_lists=[ids,lengths,limits,offsets,states];topology.native_at=at
	return built

## Test aid (RailWorld.verify_native): the script's answer for one native leg.
func _verify_leg(leg_train: Dictionary, native: PackedFloat64Array, edge: String, direction: int, from_s: float, checkpoint: Dictionary, speed: float, stop: bool, cautious: bool) -> void:
	var sections:=pieces(edge,direction,from_s,checkpoint.road,checkpoint.s)
	var leg:=running(leg_train,sections,speed,stop,cautious)
	var same: bool=leg.ok==(native[0]>0.0)
	if same and leg.ok:
		var tail:=PackedFloat64Array()
		for item: Dictionary in leg.get("tail_limits",[]):
			tail.append(float(item.behind));tail.append(float(item.limit))
		same=leg.seconds==native[1] and leg.speed==native[2] and leg.distance==native[3] and sections[-1].dir==int(native[4]) and tail==native.slice(5)
	if not same:
		RailWorld.native_mismatches+=1
		if RailWorld.native_mismatches<=20:push_error("Native forecast differs from the script: %s to %s" % [edge,checkpoint.road])

func pieces(edge: String, direction: int, from_s: float, target: String, target_s: float) -> Array:
	var path:=route(edge,direction,target)
	if path.is_empty():return []
	var result:=[]
	for i in path.size():
		var entry: Dictionary=path[i];var e: Dictionary=topology.edges[entry.edge]
		var a: float=from_s if i==0 else (0.0 if entry.dir==1 else e.length)
		var b: float=target_s if i==path.size()-1 else (e.length if entry.dir==1 else 0.0)
		if (b-a)*entry.dir<-.01:return []
		result.append({length=absf(b-a),limit=e.limit,edge=entry.edge,dir=entry.dir})
	return result

## A bounded spatial speed envelope: line/equipment limits, full-rake restriction
## release, comfort braking, power/mass traction and Davis resistance. It predicts
## unconstrained running; observed occupied/locked routes are checked separately.
func running(train: Dictionary, sections: Array, start_speed: float, stop: bool, cautious: bool=true) -> Dictionary:
	if sections.is_empty():return {ok=false}
	var lengths:=[];var ceilings: Array[float]=[];var total:=0.0
	var prior:=[]
	for tail: Dictionary in train.get("tail_limits",[]):prior.append({end=-float(tail.behind),limit=float(tail.limit)})
	for section: Dictionary in sections:
		var end: float=total+section.length
		while total<end-.001:
			var length:=minf(SAMPLE_METRES,end-total)
			var limit: float=minf(train.max_speed,section.limit)-.4
			for previous: Dictionary in prior:
				if total-previous.end<train.length:limit=minf(limit,previous.limit-.4)
			lengths.append(length);ceilings.append(maxf(.5,limit));total+=length
		prior.append({end=end,limit=section.limit})
		prior=prior.filter(func(p):return end-p.end<train.length)
	if lengths.is_empty():return {ok=true,seconds=0.0,speed=0.0 if stop else start_speed,distance=0.0}
	var brake: float=maxf(.08,train.decel*(.40 if cautious else .50))
	var envelope: Array[float]=[];envelope.resize(lengths.size()+1)
	envelope[-1]=0.0 if stop else ceilings[-1]
	for i in range(lengths.size()-1,-1,-1):
		envelope[i]=minf(ceilings[i],sqrt(envelope[i+1]*envelope[i+1]+2*brake*lengths[i]))
	var speed:=maxf(0,start_speed);var seconds:=0.0
	for i in lengths.size():
		var traction: float=minf(train.accel,train.power/maxf(1.0,train.mass*maxf(speed,5.0)))
		var accel: float=maxf(.02,traction*(.78 if cautious else 1.0)-(.006+.00004*float(train.get("drag",1.0))*speed*speed))
		var next:=minf(envelope[i+1],sqrt(speed*speed+2*accel*lengths[i]))
		next=minf(next,ceilings[i])
		# A low start/end speed interval still accelerates and brakes between its
		# endpoints; using a fixed crawl floor would grossly overestimate short moves.
		if speed+next<.01:
			var peak:=minf(ceilings[i],sqrt(2*lengths[i]/(1/accel+1/brake)))
			seconds+=peak/accel+peak/brake+maxf(0,lengths[i]-peak*peak*.5*(1/accel+1/brake))/maxf(.1,peak)
		else:seconds+=2*lengths[i]/maxf(.01,speed+next)
		speed=next
	return {ok=true,seconds=seconds,speed=speed,distance=total,tail_limits=prior.map(func(p):return {behind=total-p.end,limit=p.limit})}

## Calls contain absolute planned departures. Include intervening booked waits,
## passenger dwell and stationary departure horns, not just distance / top speed.
func arrival(train: Dictionary, road: String, at_s: float, stop: bool, cautious: bool=true) -> Dictionary:
	var edge: String=train.edge;var direction: int=train.direction;var from_s: float=train.head_s
	var speed: float=train.speed;var clock: float=train.clock;var distance:=0.0
	var leg_train:=train.duplicate(false)
	if train.get("at_stop",false):clock=maxf(clock,train.release)+train.get("departure_allowance",5.0)
	var target: Dictionary=topology.edges[road]
	var target_chainage: float=preload("res://sim/line_frames.gd").seen(topology.get("frames",[]),lerpf(target.start,target.end,at_s/target.length),train.chainage)
	# A passenger working terminates at its final call. Its eventual depot
	# movement is a separate working, not continued progress along the corridor.
	# `sense`: the way the train runs at each call; it turns at a reversing call
	# (sim/reversal.gd), after which positions are measured from that call.
	var sense:=direction
	for call: Dictionary in train.calls:
		if call.get("final",false) and (target_chainage-call.chainage)*sense>1:
			if target.get("station","").is_empty() or call.get("code","")!=target.station:
				return {ok=false,reason="Target is beyond the final booked call"}
		if call.get("reverse",false):sense=-sense
	var checkpoints:=[]
	sense=direction
	var reference: float=train.chainage
	var beyond_turn:=false
	if not target.get("station","").is_empty():
		var turned:=false
		for call: Dictionary in train.calls:
			if turned and call.get("code","")==target.station:beyond_turn=true;break
			if call.has("reverse"):turned=true
	for call: Dictionary in train.calls:
		if not target.get("station","").is_empty() and call.get("code","")==target.station:break
		# A call within one metre is still pending until the arrival controller
		# marks it berthed. Keep its dwell/booked departure, including a train
		# exactly at the marker; InputData already omits an acknowledged stop.
		# Calls in this input are unserved. A manual overshoot cannot certify
		# onward running by silently discarding that still-unacknowledged call.
		if (call.chainage-reference)*sense<-.01:
			return {ok=false,reason="An unacknowledged call is behind the train"}
		# Before this call, unless the target is a call after a turn still to come
		# (positions alone cannot tell: a line that leaves behind the train is seen there).
		if (target_chainage-call.chainage)*sense<=1 and not beyond_turn:break
		checkpoints.append(call)
		if call.get("reverse",false):
			sense=-sense;reference=call.chainage;beyond_turn=false
	checkpoints.append({road=road,s=at_s,final=true})
	var core:=_native_forecast()
	if core!=null:
		var tail:=PackedFloat64Array()
		for item: Dictionary in train.get("tail_limits",[]):
			tail.append(float(item.behind));tail.append(float(item.limit))
		for checkpoint: Dictionary in checkpoints:
			var last: bool=checkpoint.get("final",false)
			var ran: PackedFloat64Array=core.leg(edge,direction,from_s,checkpoint.road,checkpoint.s,speed,stop if last else true,cautious,
				train.max_speed,train.length,train.decel,train.accel,train.power,train.mass,float(train.get("drag",1.0)),tail)
			if RailWorld.verify_native:_verify_leg(leg_train,ran,edge,direction,from_s,checkpoint,speed,stop if last else true,cautious)
			if ran[0]==0.0:return {ok=false,reason="No compatible forward route"}
			clock+=ran[1];distance+=ran[3];speed=ran[2]
			if not last:clock=maxf(clock+checkpoint.dwell,checkpoint.departure)+train.get("departure_allowance",5.0)
			direction=int(ran[4])
			tail=ran.slice(5)
			if RailWorld.verify_native:
				var limits:=[]
				for i in range(0,tail.size(),2):limits.append({behind=tail[i],limit=tail[i+1]})
				leg_train.tail_limits=limits
			edge=checkpoint.road;from_s=checkpoint.s
			# Out of a reversing call the other way, from a stand, its head where its tail was.
			if checkpoint.get("reverse",false):
				direction=-direction;from_s=float(checkpoint.depart_s);speed=0.0;tail=PackedFloat64Array();leg_train.tail_limits=[]
		return {ok=true,arrival=clock,seconds=clock-train.clock,speed=speed,distance=distance}
	for checkpoint: Dictionary in checkpoints:
		var sections:=pieces(edge,direction,from_s,checkpoint.road,checkpoint.s)
		var final: bool=checkpoint.get("final",false)
		var leg:=running(leg_train,sections,speed,stop if final else true,cautious)
		if not leg.ok:return {ok=false,reason="No compatible forward route"}
		clock+=leg.seconds;distance+=leg.distance;speed=leg.speed
		if not final:clock=maxf(clock+checkpoint.dwell,checkpoint.departure)+train.get("departure_allowance",5.0)
		if not sections.is_empty():direction=sections[-1].dir
		leg_train.tail_limits=leg.get("tail_limits",[])
		edge=checkpoint.road;from_s=checkpoint.s
		if checkpoint.get("reverse",false):
			direction=-direction;from_s=float(checkpoint.depart_s);speed=0.0;leg_train.tail_limits=[]
	return {ok=true,arrival=clock,seconds=clock-train.clock,speed=speed,distance=distance}
