extends RefCounted
## A stopped train must fit between signals, fouling limits and platform ends.
## Shared by timetable validation, route admission, platform changes and walking.
const POINT_MARGIN := 5.0
const SIGNAL_MARGIN := 6.0
const PLATFORM_MARGIN := 5.0

static func platform_span(w, road: String) -> Vector2:
	# A road on a station's mapped plan carries its platform where it is mapped
	# (kerala_coast.gd _plan_station), not about the middle of the road.
	var mapped=w.graph.edges[road].get("platform_span")
	if mapped!=null:return Vector2(mapped[0],mapped[1])
	# A road that ends on a turnout of its own (kerala_coast.gd `road_ends`) does not hold
	# the 200 m of its ladder's turnouts at that end: `platform_ends` is how far in the
	# platform begins from each end, [a, b].
	var ends=w.graph.edges[road].get("platform_ends")
	if ends!=null:
		var centre: float=(float(ends[0])+w.graph.edges[road].length-float(ends[1]))*.5
		var reach:=maxf(0,minf(320,(w.graph.edges[road].length-float(ends[0])-float(ends[1]))*.5))
		return Vector2(centre-reach,centre+reach)
	var midpoint: float=w.graph.edges[road].length*.5
	var half:=maxf(0,minf(320,midpoint-200))
	return Vector2(midpoint-half,midpoint+half)

static func limits(w, road: String, passenger: bool=true) -> Vector2:
	# Perf (exact): inside a dispatcher slice (RailWorld.dispatch_memo) each road's
	# answer is worked out once; it reads only the fixed layout.
	if not w._memo_on:return _limits(w,road,passenger)
	var memo: Dictionary=w._limits_memo if passenger else w._limits_memo_plain
	var kept=memo.get(road)
	if kept!=null:return kept
	var bounds:=_limits(w,road,passenger)
	memo[road]=bounds
	return bounds

static func _limits(w, road: String, passenger: bool) -> Vector2:
	var edge: Dictionary=w.graph.edges[road]
	var bounds:=Vector2(0,edge.length)
	if w.graph.switches.has(edge.a):bounds.x=w.graph.switches[edge.a].clearance+POINT_MARGIN
	if w.graph.switches.has(edge.b):bounds.y=edge.length-w.graph.switches[edge.b].clearance-POINT_MARGIN
	for direction in [-1,1]:
		for id in w._signals_on.get(w._key(road,direction),[]):
			var sig: Dictionary=w.signals[id]
			if direction==1:bounds.y=minf(bounds.y,sig.s-SIGNAL_MARGIN)
			else:bounds.x=maxf(bounds.x,sig.s+SIGNAL_MARGIN)
	if passenger and w.scenery.get("geographic",false):
		# The first station with this platform road, the one the walk over every
		# station stopped at, from the station index (perf; line_frames.gd).
		var station: Dictionary=preload("res://sim/line_frames.gd").platform_station(w,road)
		if not station.is_empty():
			if not station.get("passenger_open",true):return Vector2(1,0)
			if station.platform_details.get(road,{}).get("platform_width",0)<=0:return Vector2(1,0)
			var span:=platform_span(w,road)
			bounds.x=maxf(bounds.x,span.x+PLATFORM_MARGIN)
			bounds.y=minf(bounds.y,span.y-PLATFORM_MARGIN)
	return bounds

## The room a train running `direction` has on a road without a platform (a
## cabin's running road, docs/new-day.md): between the points at either end and
## its own stop signal; the other way's starter behind it does not bound it, as
## capacity() does for both ways. Ernakulam D cabin's roads have 516 m both ways
## but 732 m each way, so a 548 m express could never be admitted onto the single
## leg into it (5 Dec 2026). Used for cabins only, which only further lines build.
static func room_toward(w, road: String, direction: int) -> float:
	var edge: Dictionary=w.graph.edges[road]
	var bounds:=Vector2(0,edge.length)
	if w.graph.switches.has(edge.a):bounds.x=w.graph.switches[edge.a].clearance+POINT_MARGIN
	if w.graph.switches.has(edge.b):bounds.y=edge.length-w.graph.switches[edge.b].clearance-POINT_MARGIN
	for id in w._signals_on.get(w._key(road,direction),[]):
		var sig: Dictionary=w.signals[id]
		if direction==1:bounds.y=minf(bounds.y,sig.s-SIGNAL_MARGIN)
		else:bounds.x=maxf(bounds.x,sig.s+SIGNAL_MARGIN)
	return maxf(0,bounds.y-bounds.x)

static func capacity(w, road: String, passenger: bool=true) -> float:
	var bounds:=limits(w,road,passenger)
	return maxf(0,bounds.y-bounds.x)

static func marker(w, t: Train, road: String, direction: int, passenger: bool=true) -> float:
	var bounds:=limits(w,road,passenger)
	return (bounds.x+bounds.y)*.5+direction*t.length*.5

static func fits(w, t: Train, road: String, head: float, direction: int, passenger: bool=true) -> bool:
	var bounds:=limits(w,road,passenger)
	var tail:=head-direction*t.length
	return minf(head,tail)>=bounds.x-.001 and maxf(head,tail)<=bounds.y+.001

static func reason(w, t: Train, road: String, head: float, direction: int, passenger: bool=true) -> String:
	if fits(w,t,road,head,direction,passenger):return ""
	return "Full train (%.1f m) must fit within %.1f m clear of signals, points and platform ends on %s" % [t.length,capacity(w,road,passenger),road]
