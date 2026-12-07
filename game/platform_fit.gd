extends RefCounted
## The "whole train on the platform" aid: where the driven train stands on the usable
## length of its next booked platform. Read-only; the stop itself is judged by
## RailWorld.arrival_window(), which this mirrors so the bar turns green exactly when a
## stop made there would count.
const Clearance := preload("res://sim/berth_clearance.gd")

## {} when there is nothing to show (no booked platform stop on the road the head is
## on). Otherwise {head, tail} as fractions along the usable platform in the direction
## of travel (0 = the end the train enters by, 1 = the far end; below 0 or above 1 is
## off it), and all_on when a stop here would count.
static func facts(world: RailWorld, train: Train) -> Dictionary:
	if train==null or train.automatic or train.path.is_empty():return {}
	var tt=train.timetable
	if tt==null or tt.complete():return {}
	var stop: Dictionary=tt.stops[tt.index]
	if train.path[0].edge!=stop.block or int(train.path[0].dir)!=int(stop.direction):return {}
	var platform:=false
	for st in world.stations:
		if stop.block in st.platform_tracks:platform=true;break
	if not platform:return {}
	var bounds:=Clearance.limits(world,stop.block)
	if bounds.y<=bounds.x:return {}
	var direction:=int(stop.direction)
	var entry:=bounds.x if direction==1 else bounds.y
	var span:=bounds.y-bounds.x
	var head:=(train.head_s-entry)*direction/span
	var tail:=head-train.length/span
	var window:=world.arrival_window(train)
	var ahead:=(float(stop.s)-train.head_s)*direction
	return {head=head,tail=tail,all_on=tt.at_stop or (ahead>=window.x and ahead<=window.y),
		fits=train.length<=span}
