extends RefCounted
## Read-only journey summary. Estimates are in simulation seconds, not wall time.
static func snapshot(world: RailWorld,train: Train) -> Dictionary:
	var tt=train.completed_timetable if train.completed_timetable!=null else train.timetable
	if tt==null:return {scheduled=false}
	# The train starts at its origin; count it among the calls, unless it was not
	# served (manual doors, passenger_service.gd): such calls count as skipped.
	var completed:=0 if tt.stops[0].get("skipped",false) else 1
	for i in range(1,tt.stops.size()):
		if tt.actual_arrivals[i]>=0 and not tt.stops[i].get("skipped",false):completed+=1
	var skipped: int=tt.stops.filter(func(s):return s.get("skipped",false)).size()
	var result:={scheduled=true,total=tt.stops.size(),completed=completed,skipped=skipped,remaining=tt.stops.size()-completed-skipped,
		complete=tt.complete(),current=tt.stops[tt.index].name if tt.at_stop else "",missed=tt.missed_stop}
	result.passengers=preload("res://sim/passenger_service.gd").snapshot(train)
	if result.complete:
		result.depot_status=train.status if not train.depot.is_empty() or train.lifecycle=="exited" else "All scheduled stops completed"
		return result
	var next: int=mini(tt.index+1,tt.stops.size()-1) if tt.at_stop else tt.index
	var stop: Dictionary=tt.stops[next]
	var distance:=world._stop_distance(train.path[0].edge,train.path[0].dir,train.head_s,stop,[])
	var cruise:=preload("res://sim/dispatch_prediction.gd").cruise(train)
	var running:=distance/cruise+maxf(0,cruise-train.speed)/maxf(.1,train.max_accel)*.5+cruise/maxf(.1,train.service_decel)*.5
	if world.disruptions!=null and world.disruptions.slow.version>0:running+=world.disruptions.slow.before_next_call(world,train,cruise)
	var dwell:=maxf(0,tt.release_time()-world.clock_seconds()) if tt.at_stop else 0.0
	var waiting: String=preload("res://sim/priority_dispatch.gd").hold_reason(world,train,true)
	var ns:=world.next_signal(train)
	if waiting.is_empty() and train.speed<.1 and not ns.is_empty() and world.is_red(ns.id):
		waiting="Awaiting a proceed signal; the wait can change the arrival time."
	result.merge({next_name=stop.name,distance_m=distance,scheduled_arrival=tt.planned_arrival(next),
		estimated_seconds=running+dwell,waiting=waiting})
	return result
