extends RefCounted
## Detect the START of a physical side-by-side pass, so the warning precedes the
## first coach rather than waiting for two long rakes' centres/tails to clear.
## Birth/depot/reversal and an already-overlapping pair never fabricate a pass.
const MapState := preload("res://sim/skip_map_state.gd")
## A train's chainage span may exceed its length by this much (curves, turnouts)
## before it is taken to be straddling two axes.
const STRADDLE_MARGIN := 500.0
## Slack on the ground when checking that two trains are alongside.
const BESIDE_MARGIN := 400.0
var previous := {}

func sample(w: RailWorld, service: String) -> Array:
	var result:=[];var present:={}
	if not w.trains.has(service):previous.clear();return result
	var own: Train=w.trains[service]
	if own.lifecycle!="active" or own.service_complete:previous.clear();return result
	var a:=row(w,own)
	# Each line has its own chainage axis (coast 0-280 km, the second line from
	# 400 km). A train crossing a junction has its head on one axis and its tail on
	# the other, so its span would cover everything between them: R78 announced an
	# Antyodaya entering Ernakulam from the Kottayam line as overtaking a Vande
	# Bharat 197 km away. Such a train is not compared until it is on one axis again.
	if a.straddles:previous.clear();return result
	for other: Train in w.active_trains():
		if other.id==service or other.service_complete or not other.depot.is_empty():continue
		var b:=row(w,other);var key:=other.id
		if b.straddles:continue # dropped from `previous` below: no pass is made up when it returns
		present[key]=true
		var gap:=separation(a,b)
		var old: Dictionary=previous.get(key,{})
		if not old.is_empty() and old.a.direction==a.direction and old.b.direction==b.direction and old.gap>0 and gap<=0:
			# Crossing the same longitudinal point on unrelated branches is not a
			# visible encounter. Our corridor/yard has nearby parallel roads.
			if absf(a.lateral-b.lateral)<=90 and not own.path.any(func(seg):return other.path.any(func(s):return s.edge==seg.edge)) and beside(w,own,other):
				var fraction:=clampf(old.gap/(old.gap-gap),0,1)
				var at:=lerpf(old.clock,w.clock_seconds(),fraction)
				var kind: String="crossing" if a.direction!=b.direction else ("overtaking" if (old.a.head-old.b.head)*a.direction<0 else "overtaken")
				result.append({kind=kind,other=other.id,name=other.service_name,time=at})
		previous[key]={a=a,b=b,gap=gap,clock=w.clock_seconds()}
	for key in previous.keys():
		if not present.has(key):previous.erase(key)
	return result

static func row(w: RailWorld, t: Train) -> Dictionary:
	var head:=MapState.point(w,t.path[0].edge,t.head_s)
	var tail: Dictionary=t.locate_behind(w.graph,t.length)
	var rear:=MapState.point(w,tail.edge,tail.s)
	var direction:=signf(head.x-rear.x)
	if direction==0:direction=t.path[0].dir
	return {head=head.x,tail=rear.x,lateral=head.y,direction=direction,lo=minf(head.x,rear.x),hi=maxf(head.x,rear.x),
		straddles=absf(head.x-rear.x)>t.length+STRADDLE_MARGIN}

## The two trains really are alongside: some end of one is within reach of some
## end of the other on the ground, whatever their chainages say.
static func beside(w: RailWorld, a: Train, b: Train) -> bool:
	var reach:=maxf(a.length,b.length)+BESIDE_MARGIN
	var ends_a:=ends(w,a);var ends_b:=ends(w,b)
	for p: Vector3 in ends_a:
		for q: Vector3 in ends_b:
			if p.distance_to(q)<=reach:return true
	return false

static func ends(w: RailWorld, t: Train) -> Array:
	var tail: Dictionary=t.locate_behind(w.graph,t.length)
	return [w.graph.position(t.path[0].edge,t.head_s),w.graph.position(tail.edge,tail.s)]

static func separation(a: Dictionary,b: Dictionary) -> float:
	return maxf(b.lo-a.hi,a.lo-b.hi)
