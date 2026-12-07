extends RefCounted
## Read-only preview on the currently selected route, never authority to proceed.
const Assists := preload("res://game/assists.gd")

const Boards := preload("res://game/track_speed_board_view.gd")
const REACH := 5000.0

## The facts: {grade (‰), next_limit (m/s, or -1), limit_in (m), limit_rise (bool),
## limit_road ("" where a yellow board marks it, else "points", "loop" or "depot":
## Boards.unposted(), the same rule that places the boards), platform ("left",
## "right", "both" or "")}.
static func parts(world: RailWorld, train: Train) -> Dictionary:
	var out:={grade=0.0,next_limit=-1.0,limit_in=-1.0,limit_rise=false,limit_road="",platform=""}
	if train.path.is_empty():return out
	var current: Dictionary=train.path[0];var graph:=world.graph
	var tangent:=graph.tangent(current.edge,train.head_s,current.dir)
	out.grade=tangent.y/maxf(.001,Vector2(tangent.x,tangent.z).length())*1000
	var change:=limit_change(world,train)
	if not change.is_empty():
		out.next_limit=change.limit;out.limit_in=change.distance
		out.limit_rise=change.rise;out.limit_road=change.road
	var tt=train.timetable
	if tt!=null and not tt.complete():
		var index: int=mini(tt.index+1,tt.stops.size()-1) if tt.at_stop else tt.index
		var road: String=tt.stops[index].block
		var station:=preload("res://sim/priority_dispatch.gd").station(world,road)
		var detail: Dictionary=station.get("platform_details",{}).get(road,{})
		if not detail.is_empty():
			var side: float=detail.get("platform_side",0)*int(tt.stops[index].direction)
			out.platform="both" if detail.get("platform_sides",[]).size()>1 else ("right" if side>0 else "left")
	return out

## Where this train's own limit next changes along the set route (within REACH):
## the limit the sim holds it to, RailWorld.speed_limit_for(), the lowest under the
## whole train. A reduction counts from the head reaching the boundary, where its
## speed board stands. A rise counts from the tail clearing the slower road: the
## boundary plus the train's length, the moment the limit really rises. The T/P board
## stands a clearance length past the boundary (the longest supported train + 25 m),
## so it is never before that point; a driver who waits for the T/P is always right,
## and the readout tells how soon this train may go.
## {limit (m/s), distance (m), rise, road (Boards.unposted)} or {}.
static func limit_change(world: RailWorld, train: Train) -> Dictionary:
	var g:=world.graph
	var head: Dictionary=train.path[0]
	var behind:=absf(train.head_s-g.entry_s(head.edge,head.dir))
	var route_end:=absf(g.exit_s(head.edge,head.dir)-train.head_s)
	# Roads under the train and ahead, as metres from the head (behind is negative).
	var spans:=[{edge=head.edge,from=-behind,to=route_end}]
	var back:=behind
	for i in range(1,train.path.size()):
		var length: float=g.edges[train.path[i].edge].length
		spans.push_front({edge=train.path[i].edge,from=-back-length,to=-back})
		back+=length
	var current:=head;var visited:={head.edge:true}
	while route_end<REACH and spans.size()<96:
		var next: Dictionary=g.next(current.edge,current.dir)
		if next.is_empty() or visited.has(next.edge):break
		visited[next.edge]=true
		var length: float=g.edges[next.edge].length
		spans.append({edge=next.edge,from=route_end,to=route_end+length})
		current=next;route_end+=length
	var span_count:=spans.size()
	var under:=func(x: float) -> float:
		# The lowest limit under a train whose head stands x metres ahead.
		var limit:=INF
		for sp: Dictionary in spans:
			if sp.from<x and sp.to>x-train.length:limit=minf(limit,g.edges[sp.edge].speed_limit)
		return limit
	var now: float=under.call(.01)
	# The limit can change only where the head enters a road or the tail leaves one.
	var at:=[]
	for i in span_count:
		if spans[i].from>0:at.append({x=spans[i].from,i=i,head=true})
		if spans[i].to+train.length>0 and i+1<span_count:at.append({x=spans[i].to+train.length,i=i,head=false})
	at.sort_custom(func(a,b):return a.x<b.x)
	for c: Dictionary in at:
		if c.x>=minf(route_end,REACH):break
		var limit: float=under.call(c.x+.01)
		if absf(limit-now)<=.1:continue
		var codes:=Boards.station_codes(world)
		var rise:=limit>now
		# The boundary that makes the change: a road the head enters (reduction) or
		# the slower road the tail leaves (rise), against its neighbour.
		var i: int=c.i
		if rise and c.head:
			for j in span_count:
				if j+1<span_count and absf(spans[j].to+train.length-c.x)<.01:i=j
		elif not rise and not c.head:
			for j in span_count:
				if absf(spans[j].from-c.x)<.01:i=j
		var road:=""
		if rise and i+1<span_count:road=Boards.unposted(g,spans[i].edge,spans[i+1].edge,codes)
		elif not rise and i>0:road=Boards.unposted(g,spans[i-1].edge,spans[i].edge,codes)
		return {limit=limit,distance=c.x,rise=rise,road=road}
	return {}

## The line under the driver's strip, with only the parts the player's assists allow.
static func text_for(facts: Dictionary, show: Callable=Callable()) -> String:
	if not show.is_valid():show=Assists.on
	var pieces:=[]
	if show.call("gradient"):pieces.append("Grade %+.1f‰" % float(facts.grade))
	if float(facts.limit_in)>=0.0:
		var value: bool=show.call("limit_next_value");var far: bool=show.call("limit_next_distance")
		var kmh:=roundi(float(facts.next_limit)*3.6);var metres:=roundi(float(facts.limit_in))
		# No yellow board for points, loops and depots: say whose limit it is, so the
		# player knows why there is nothing to see (Boards.unposted()).
		var road:=str(facts.get("limit_road",""))
		var what:=("Clear of "+road if facts.get("limit_rise",false) else road.capitalize()) if not road.is_empty() else ""
		if road.is_empty():
			if value and far:pieces.append("%d km/h in %d m" % [kmh,metres])
			elif far:pieces.append("Limit change in %d m" % metres)
			elif value:pieces.append("Next limit %d km/h" % kmh)
		elif value and far:pieces.append("%s %d km/h in %d m" % [what,kmh,metres])
		elif far:pieces.append(("%s in %d m" if facts.get("limit_rise",false) else "%s limit in %d m") % [what,metres])
		elif value:pieces.append("Next limit %d km/h (%s)" % [kmh,what.to_lower()])
	if show.call("platform_side") and not str(facts.platform).is_empty():
		pieces.append("Booked platform "+("both sides" if facts.platform=="both" else str(facts.platform)))
	return " · ".join(pieces)

## Everything, as the line always read before assists (kept for tools and tests).
static func describe(world: RailWorld, train: Train) -> String:
	if train.path.is_empty():return ""
	return text_for(parts(world,train),func(_id):return true)
