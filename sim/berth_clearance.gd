extends RefCounted
const Frames := preload("res://sim/line_frames.gd")
## A stopped train must fit between signals, fouling limits and platform ends.
## Shared by timetable validation, route admission, platform changes and walking.
const POINT_MARGIN := 5.0
const SIGNAL_MARGIN := 6.0
const PLATFORM_MARGIN := 5.0
## How far before a buffer stop the driver stops (rail_world.gd), and how near its mark a train counts as stopped there.
const BUFFER_MARGIN := 7.0
const AT_MARK := 1.1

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

## The middle of a station's life on one of its roads, in metres along it: where the
## building stands and most people wait. The middle of the road, but for a station laid
## from its mapped turnouts (kerala_coast.gd _real_road), whose roads are not laid about
## the station point.
static func heart(edge: Dictionary) -> float:
	return float(edge.get("station_heart",edge.length*.5))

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
	if w.graph.switches.has(edge.a):bounds.x=short_of(w.graph.switches[edge.a],road)+POINT_MARGIN
	if w.graph.switches.has(edge.b):bounds.y=edge.length-short_of(w.graph.switches[edge.b],road)-POINT_MARGIN
	# A yard road with `buffer_stop` ends where the driver stops: a rake that would need the last metres is not sent
	# there, and its mark is never nearer. (Without it, as on the older yards, a rake that leaves less than 11.8 m free
	# has its mark where no driver goes, and never counts as put away.)
	if edge.get("buffer_stop",false):
		if w.graph.nodes[edge.a].edges.size()==1:bounds.x=BUFFER_MARGIN
		if w.graph.nodes[edge.b].edges.size()==1:bounds.y=edge.length-BUFFER_MARGIN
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

## How far from points a train on `road` keeps when it stands: their fouling distance, or
## `standing` on the track they are entered from, where the layout gives one (a loop that leads
## to both mains: its two leads part slowly, but no train passes one that stands on the loop).
static func short_of(points: Dictionary, road: String) -> float:
	return float(points.standing) if points.has("standing") and points.trunk==road else float(points.clearance)

## The room a train running `direction` has on a road without a platform (a
## cabin's running road, docs/new-day.md): between the points at either end and
## its own stop signal; the other way's starter behind it does not bound it, as
## capacity() does for both ways. Ernakulam D cabin's roads have 516 m both ways
## but 732 m each way, so a 548 m express could never be admitted onto the single
## leg into it (5 Dec 2026). Used for cabins only, which only further lines build.
static func room_toward(w, road: String, direction: int) -> float:
	var edge: Dictionary=w.graph.edges[road]
	var bounds:=Vector2(0,edge.length)
	if w.graph.switches.has(edge.a):bounds.x=short_of(w.graph.switches[edge.a],road)+POINT_MARGIN
	if w.graph.switches.has(edge.b):bounds.y=edge.length-short_of(w.graph.switches[edge.b],road)-POINT_MARGIN
	for id in w._signals_on.get(w._key(road,direction),[]):
		var sig: Dictionary=w.signals[id]
		if direction==1:bounds.y=minf(bounds.y,sig.s-SIGNAL_MARGIN)
		else:bounds.x=maxf(bounds.x,sig.s+SIGNAL_MARGIN)
	return maxf(0,bounds.y-bounds.x)

## Rule short_main (dispatch_engine.gd): a train that does not call here may take its own
## running line though it is longer than the line's clear part between the loop's points,
## as long as its tail, with the head at the starter, is short of the next points behind
## (the crossover): it runs through, and held at the starter it covers only the points of
## its own approach, which nobody else can use while it stands there. Ollur's Up loop is
## 655 m between its turnouts, so its main had no room for a 548 m express and the express
## was sent round over the Down main at 30 km/h.
## A main with a platform is left out unless its station's file says `stands_back` of the road (Singaperumal Koil:
## an EMU platform on a main that has 439 m between its loop's points; trains that call are held to capacity() as ever).
static func passes(w, st: Dictionary, road: String, direction: int, length: float) -> bool:
	if not w.dispatcher().rules.get("short_main",false):return false
	var here: Dictionary=st.get("platform_details",{}).get(road,{})
	if float(here.get("platform_width",1.0))>0.0 and not here.get("stands_back",false):return false # only a line without a platform
	var own:="D" if direction==1 else "U"
	var number: int=int(st.get("platform_details",{}).get(road,{}).get("road",99))
	if str(st.get("platform_details",{}).get(road,{}).get("lane",""))!=own:return false
	for r: String in st.platform_tracks:
		var other: Dictionary=st.platform_details.get(r,{})
		if str(other.get("lane",""))==own and int(other.get("road",99))<number:return false
	# Off a single line the points of its approach are also the way out for a train the other
	# way, which would stand beside it and shut it in.
	if Frames.tracks_beyond(w,st,-direction)<2:return false
	var g: TrackGraph=w.graph
	var edge: Dictionary=g.edges[road]
	var room: float=edge.length
	if g.switches.has(edge.b if direction==1 else edge.a):room-=float(g.switches[edge.b if direction==1 else edge.a].clearance)+POINT_MARGIN
	for id in w._signals_on.get(w._key(road,direction),[]):
		var s: float=w.signals[id].s
		room=minf(room,(s if direction==1 else edge.length-s)-SIGNAL_MARGIN)
	# Back over its own points and on to the next set.
	var node: String=edge.a if direction==1 else edge.b
	var at:=road
	while room<length:
		var behind:=""
		if g.switches.has(node):
			if at==g.switches[node].trunk or at!=road:return false
			behind=g.switches[node].trunk
		else:
			for e: String in g.nodes[node].edges:
				if e!=at:behind=e
		if behind.is_empty():return false
		at=behind
		var next: Dictionary=g.edges[at]
		node=next.b if next.a==node else next.a
		room+=float(next.length)
		if g.switches.has(node):room-=POINT_MARGIN+(0.0 if at==g.switches[node].trunk else float(g.switches[node].clearance))
	return true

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

## Whether a rake put away on a yard road stands clear of its points. On a road with `buffer_stop` it may have stopped as
## far short of its mark as counts as arrived, which leaves most of the margin to the points.
static func stands_clear(w, t: Train, road: String, head: float, direction: int) -> bool:
	if fits(w,t,road,head,direction,false):return true
	if not w.graph.edges[road].get("buffer_stop",false):return false
	var bounds:=limits(w,road,false)
	var behind: float=(bounds.x-(head-t.length)) if direction==1 else (head+t.length-bounds.y)
	return behind<=AT_MARK and head>=bounds.x-.001 and head<=bounds.y+.001

static func reason(w, t: Train, road: String, head: float, direction: int, passenger: bool=true) -> String:
	if fits(w,t,road,head,direction,passenger):return ""
	return "Full train (%.1f m) must fit within %.1f m clear of signals, points and platform ends on %s" % [t.length,capacity(w,road,passenger),road]
