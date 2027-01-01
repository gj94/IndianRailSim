extends RefCounted
## Immutable 25 kV overhead-line layout shared by scenery workers. Wires remain
## per track; supports stand on one route-wide row grid, shared by every road in
## the cross-section of a yard.
##
## Span lengths follow Indian Railways practice: multiples of 4.5 m, 72 m on
## straight track and progressively shorter on curves, chosen so the track
## centre never strays more than MAX_SAG from the straight chord of a span. The
## contact wire is staggered at each support (+-200 mm zigzag on straight track,
## pulled towards the outside of a curve up to 300 mm), so it stays over the
## pantograph everywhere. About every 1.5 km a three-span overlap ends one
## tension length and starts the next: the two wires run side by side for one
## span and each rises to an anchor mast carrying a balance-weight stack.
## Supports never stand under a road overbridge or a station footbridge.
const SPACING := 55.0 # tunnel crown hangers keep this grid (geographic_tunnels.gd)
const SPANS := [72.0,67.5,63.0,58.5,54.0,49.5,45.0,40.5,36.0,31.5,27.0]
const MAX_SAG := .45 # track centre from the chord of a span
const MIN_SPAN := 13.5 # a support moved off a structure never leaves a shorter span
const CLEARANCE := 3.1 # includes the concrete footing, beyond the train envelope
const MAX_CANTILEVER_REACH := 6.5 # beyond this visual span, use a supported portal
const CONTACT := 6.1 # contact wire over the track
const SYSTEM := 1.0 # catenary over the contact wire at a support
const STAGGER := .2
const MAX_STAGGER := .3
const LIFT := .3 # out-of-running wire at an overlap support
const TENSION_LENGTH := 1500.0
const MAST := 8.0 # cantilever mast height
const ANCHOR_MAST := 8.9
const REACH := 14.0 # a raised road this close to a track has its deck checked against supports
const DECK_HALF := 6.4 # half the widest road deck with its barriers (road_bridge_works.gd); supports keep outside
const UNDER := 3.5 # a track this close to a deck centreline runs under the carriageway
const HANG := 3.8 # a drop tube hangs from a deck whose centreline passes this close
const DROP_OFFSET := 1.45 # drop tube beside the contact wire it registers
const GIRDER := 2.2 # road surface to girder soffit over the railway (tools/maps/road_bridges.py DEPTH)
const SOFFIT_OVER_WIRE := .3 # a drop tube's deck soffit at least this far over the contact wire
const BOOM_REACH := 15.0 # a two-track cantilever boom reaches at most this far from its mast
const DECK_ROOM := 2.6 # a footbridge's deck (1.6 m each way) and a mast's own width beside it
const STAIR_ROOM := 5.8 # and down its stairs, until a gantry's boom (8.6 m up) passes over their roof
const HEADROOM := .6 # a mast under a high deck: soffit over the mast top
const Clearance := preload("res://game/scenery_clearance.gd")
const Tunnels := preload("res://game/geographic_tunnels.gd")
var graph: TrackGraph
var stations: Array
var bins := {}
var clearance
var rows := PackedFloat64Array() # support chainages, ascending
var blocks: Array[Vector2] = [] # chainage intervals where no support may stand (footbridges)
var overlaps := {} # row -> first row of its overlap (four rows, three spans)
var soffit := {} # rows under a wide or skewed overbridge: wire hung from the deck
var decks := {} # 64 m cell -> overbridge deck centrelines [a, b, ya, yb] near the railway
var rail_bridges: Array = [] # where a track passes over another (game/rail_over_rail.gd)
var lines: Array = [] # world.scenery.lines: each line's chainage base and its own kilometre datum
var axes: Array = []  # LineKm.axes(lines)
const LineKm := preload("res://game/line_kilometres.gd")
var numbers := PackedInt32Array() # each row's place in its route kilometre, counted outwards
var _clear_cache := {} # while the rows are laid out: chainage (quarter metres) -> row clear of decks
var _unheld_cache := {} # ... -> registrations a hung row there leaves without support

## `road_bridges`: false lays the supports out without regard to the road overbridges.
## The road-surface context (tools/export_scenery_context.gd) needs that: the road tool lifts
## overbridges clear of these supports, so supports placed around the overbridges would make
## each depend on the other and never settle. Supports as laid out without overbridges are the
## conservative case for the roads (more of them, where a bridge might be).
## `saved`: a layout worked out before (state(), game/prepared_scenery.gd).
func _init(world: RailWorld, road_bridges: bool=true, saved: Dictionary={}) -> void:
	graph=world.graph
	stations=world.stations
	lines=world.scenery.get("lines",[])
	clearance=Clearance.of(graph)
	if not saved.is_empty():
		for name: String in STATE:
			if name=="blocks":blocks.assign(saved.blocks)
			else:set(name,saved[name])
		return
	for eid in graph.edges:
		var e: Dictionary=graph.edges[eid]
		for k in range(floori(e.chainage_start/250),floori(e.chainage_end/250)+1):
			if not bins.has(k):bins[k]=[]
			bins[k].append(eid)
	for st in stations:
		# The passenger footbridge of a station with platforms.
		# None beside a halt's foot crossing either.
		for side: Dictionary in preload("res://game/station_walk_crossing.gd").plan(world,st).get("sides",[]):
			var e: Dictionary=graph.edges[side.edge]
			var a: float=lerpf(e.chainage_start,e.chainage_end,clampf(float(side.foot)/e.length,0,1));var b: float=lerpf(e.chainage_start,e.chainage_end,clampf((float(side.s)+float(side.dir)*2.0)/e.length,0,1))
			blocks.append(Vector2(minf(a,b),maxf(a,b)))
		if st.get("through_halt",true) and not (st.has("through_halt") and preload("res://game/station_walk_links.gd").kind(st)=="bridge"):continue
		var usual:=Vector2(st.s+54.5,st.s+65.5)
		blocks.append(usual)
		# A bridge that found no room there stands elsewhere along the platforms: a mast came up
		# through its floor at Thrissur, Shoranur, Ollur, Kollam and Walayar.
		if world.scenery.get("geographic",false):
			var Civil:=preload("res://game/station_platform_civil.gd")
			var bridge: Dictionary=Civil.bridge_plan(graph,st) if Civil.has_bridge(st) else {}
			var under:=[] # [road, metres along it] at each stair, and where each platform road passes
			for landing in bridge.get("landings",{}).values():under.append([landing.edge,float(landing.s)])
			if not bridge.is_empty():
				for road: String in st.platform_tracks:
					var at: float=preload("res://game/station_platform_bands.gd").closest_s(graph,road,bridge.p)
					for i in 3: # to where the bridge's own line crosses it
						at=clampf(at-(graph.position(road,at)-bridge.p).dot(bridge.f)/graph.tangent(road,at,1).dot(bridge.f),0.0,graph.edges[road].length)
					under.append([road,at])
			for place: Array in under:
				var e: Dictionary=graph.edges[place[0]]
				var c: float=lerpf(e.chainage_start,e.chainage_end,place[1]/e.length)
				var way:=1.0 if graph.tangent(place[0],place[1],1).dot(bridge.f)>=0 else -1.0
				var room:=Vector2(minf(c-way*DECK_ROOM,c+way*STAIR_ROOM),maxf(c-way*DECK_ROOM,c+way*STAIR_ROOM))
				if room.x<usual.x or room.y>usual.y:blocks.append(room)
	if world.scenery.get("geographic",false):
		if road_bridges:
			_structure_zones()
			# The footbridges are not among the roads' heights: they stand by themselves.
			const Works:=preload("res://game/road_bridge_works.gd")
			for deck: Array in Works.foot_decks():
				var level: float=deck[2]-Works.FOOT_DEEP+GIRDER
				_index_deck(deck[0],deck[1],level,level)
		_rail_bridges()
	blocks=_merged(blocks)
	_build_rows()
	_clear_cache.clear();_unheld_cache.clear()
	_choose_overlaps()
	_number_rows()

const STATE := ["bins","rows","blocks","overlaps","soffit","decks","axes","numbers","rail_bridges"]
func state() -> Dictionary:
	if axes.is_empty() and not lines.is_empty():axes=LineKm.axes(lines)
	var out:={}
	for name: String in STATE:out[name]=Array(blocks) if name=="blocks" else get(name)
	return out

# --- Mast numbers -------------------------------------------------------------

## Route metres along the line from its own datum (game/line_kilometres.gd): the coast
## and Kottayam lines from Ernakulam (north of it the coast axis runs below zero and
## counts outwards), the Palakkad line from Shoranur, a branch from its junction, a
## ghat leg on from where it leaves line A.
func route_metres(chain: float) -> float:
	if axes.is_empty() and not lines.is_empty():axes=LineKm.axes(lines)
	return LineKm.route_metres(axes,chain)

## The line (and ghat leg) a chainage is on: rows are numbered within one line only.
func _branch(chain: float) -> int:
	if axes.is_empty() and not lines.is_empty():axes=LineKm.axes(lines)
	return LineKm.group(axes,chain)

## Each row's place within its route kilometre, from the kilometre's start.
func _number_rows() -> void:
	numbers.resize(rows.size())
	var k:=0
	while k<rows.size():
		var km:=floori(route_metres(rows[k])/1000.0)
		var j:=k
		while j+1<rows.size() and floori(route_metres(rows[j+1])/1000.0)==km and (rows[j+1]<0.0)==(rows[k]<0.0) and _branch(rows[j+1])==_branch(rows[k]):
			j+=1
		var outwards:=route_metres(rows[j])>=route_metres(rows[k])
		for i in range(k,j+1):numbers[i]=(i-k+1) if outwards else (j-i+1)
		k=j+1

## The plate on a mast, as on Indian Railways: "km/n", n the structure's place
## in that kilometre. Where two or more tracks run, masts on the Up side (the
## right of rising chainage: Up trains run north, on the left in their own
## direction) take odd numbers and the Down side even ones.
func mast_number(plan: Dictionary,post: Vector3) -> String:
	var chain: float=plan.chainage
	var k:=row_at(chain)
	var n:=numbers[k] if k<numbers.size() and absf(rows[k]-chain)<.01 else 1
	if _edges_between(chain-.01,chain+.01).size()>1:
		var centre:=Vector3.ZERO
		for p: Vector3 in plan.points:centre+=p
		centre/=plan.points.size()
		n=n*2-1 if (post-centre).dot(plan.right)>0.0 else n*2
	return "%d/%d" % [floori(route_metres(chain)/1000.0),n]

# --- Row grid ---------------------------------------------------------------

func _build_rows() -> void:
	var lo:=INF;var hi:=-INF
	for e: Dictionary in graph.edges.values():
		lo=minf(lo,e.chainage_start);hi=maxf(hi,e.chainage_end)
	if lo>hi:return
	var c:=lo
	var bi:=0
	rows.append(c)
	while c<hi:
		var span:=_span_from(c)
		var next:=c+span
		# Inside a bore the wire hangs from crown hangers on the 55 m grid
		# (geographic_tunnels.gd); keep the rows there.
		var bore: Dictionary=Tunnels.at(next,SPACING)
		if not bore.is_empty():
			next=(floorf(c/SPACING)+1.0)*SPACING
			if next-c<MIN_SPAN:next+=SPACING
		while bi<blocks.size() and blocks[bi].y<=c:bi+=1
		if bi<blocks.size() and blocks[bi].x<next:
			# Stop short of a footbridge, or step clean across it.
			if blocks[bi].x-c>=MIN_SPAN:next=blocks[bi].x
			else:next=maxf(next,blocks[bi].y)
		elif not _clear_at(next):
			var placed:=_around_deck(c,next)
			next=placed.x
			if placed.y>0:soffit[rows.size()]=true
		rows.append(next)
		c=next

## Whether an ordinary support row can stand here (no road deck in the way).
func _clear_at(chain: float) -> bool:
	var key:=roundi(chain*4.0)
	if _clear_cache.has(key):return _clear_cache[key]
	var clear:=not _near_deck(chain) or _row_clear(chain)
	_clear_cache[key]=clear
	return clear

## Whether one span can run from a to b: at most the longest IR span, the track
## near enough the chord.
func _fits(a: float,b: float) -> bool:
	return b-a<=SPANS[0]+.01 and _sag(_edges_between(a,b),a,b)<=MAX_SAG+.1

## Near a road overbridge, where no mast, cantilever or portal girder may enter
## the deck or stand under it: the stretch of track where an ordinary row cannot
## stand is found, and the wire steps across it in one span, from this row or
## from a row stopped short of it, as on IR (masts either side of the bridge).
## A stretch longer than a span (a long skewed deck) gets rows hung from the
## deck, where the most wires find a support (see _hung). Returns (chainage,
## 1 for a hung row).
func _around_deck(c: float,next: float) -> Vector2:
	# Places on a fixed 3 m grid, so the rows of a long deck share their checks.
	const STEP := 3.0
	var before:=floorf(next/STEP)*STEP
	while before>c and not _clear_at(before):before-=STEP
	# Only a stretch that ends within a span of here can be stepped across.
	var reach:=maxf(c,before)+SPANS[0]
	var after:=ceilf(next/STEP)*STEP
	while after<=reach and not _clear_at(after):after+=STEP
	if after<=reach:
		if _fits(c,after):return Vector2(after,0)
		if before-c>=MIN_SPAN and _fits(before,after):return Vector2(before,0)
	# A stretch no span crosses: the best hung row within this span.
	var best:=next;var fewest:=1<<30
	var x:=floorf((c+_span_from(c))/4.5)*4.5
	while x>=c+MIN_SPAN:
		if _clear_at(x):return Vector2(x,0)
		var bare:=_unheld(x)
		if bare<fewest:fewest=bare;best=x
		if bare==0:break
		x-=4.5
	return Vector2(best,1)

## Registrations a hung row at this chainage would leave without a support.
func _unheld(chain: float) -> int:
	var key:=roundi(chain*4.0)
	if _unheld_cache.has(key):return _unheld_cache[key]
	var count:=0
	var done:={}
	for eid: String in _edges_between(chain-.01,chain+.01):
		if done.has(eid):continue
		var plan:=_plan(eid,chain,Vector3.ZERO,false,true)
		if plan.is_empty():continue
		for anchor in plan.anchors:
			done[anchor.road]=true
			if not anchor.get("held",true):count+=1
	_unheld_cache[key]=count
	return count

func _merged(list: Array[Vector2]) -> Array[Vector2]:
	list.sort_custom(func(a,b):return a.x<b.x)
	var merged: Array[Vector2]=[]
	for z in list:
		if not merged.is_empty() and z.x<=merged[-1].y:merged[-1].y=maxf(merged[-1].y,z.y)
		else:merged.append(z)
	return merged

## Whether a raised road passes within REACH of a track at this chainage.
func _near_deck(chain: float) -> bool:
	if decks.is_empty():return false
	for eid: String in _edges_between(chain-.01,chain+.01):
		var p:=at_chainage(eid,chain,Vector3.ZERO)
		if not is_nan(deck_over(Vector2(p.x,p.z),p.y,REACH)):return true
	return false

## Whether every support at this chainage stays out of the road decks.
func _row_clear(chain: float) -> bool:
	var done:={}
	for eid: String in _edges_between(chain-.01,chain+.01):
		if done.has(eid):continue
		var plan:=_support(eid,chain,Vector3.ZERO,false)
		if plan.is_empty():continue
		for anchor in plan.anchors:done[anchor.road]=true
		if not _clear_of_decks(plan,Vector3.ZERO):return false
	return true

func _edges_between(a: float,b: float) -> Array:
	var found:=[]
	for k in range(floori(a/250),floori(b/250)+1):
		for eid: String in bins.get(k,[]):
			var e: Dictionary=graph.edges[eid]
			if e.chainage_end<=a or e.chainage_start>=b or found.has(eid):continue
			found.append(eid)
	return found

func _span_from(c: float) -> float:
	var edges:=_edges_between(c,c+SPANS[0])
	if edges.is_empty():return SPANS[0]
	var sag:=_sag(edges,c,c+SPANS[0])
	if sag<=MAX_SAG:return SPANS[0]
	# A curve's chord offset grows with the square of the span: start near the answer.
	var estimate:=SPANS[0]*sqrt(MAX_SAG/sag)+4.5
	for length: float in SPANS:
		if length>estimate:continue
		if _sag(edges,c,c+length)<=MAX_SAG:return length
	return SPANS[-1]

## Largest offset of any track centre from the chord of its part of [a, b].
func _sag(edges: Array,a: float,b: float) -> float:
	var worst:=0.0
	for eid: String in edges:
		var e: Dictionary=graph.edges[eid]
		var lo:=maxf(a,e.chainage_start);var hi:=minf(b,e.chainage_end)
		if hi-lo<2.0:continue
		var pa:=_local(e,lo);var pb:=_local(e,hi)
		var chord:=Vector2(pb.x-pa.x,pb.z-pa.z)
		if chord.length()<1.0:continue
		var normal:=Vector2(-chord.y,chord.x).normalized()
		for f in [.25,.5,.75]:
			var p:=_local(e,lerpf(lo,hi,f))
			worst=maxf(worst,absf(Vector2(p.x-pa.x,p.z-pa.z).dot(normal)))
	return worst

## Edge-local position at a chainage (double-precision origin removed).
func _local(e: Dictionary,chain: float) -> Vector3:
	var along: float=(chain-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length
	var points: PackedVector3Array=e.get("local_points",e.points)
	var cum: PackedFloat32Array=e.cum
	var i:=clampi(cum.bsearch(clampf(along,0,e.length))-1,0,cum.size()-2)
	var span: float=cum[i+1]-cum[i]
	return points[i].lerp(points[i+1],clampf((along-cum[i])/span,0,1) if span>0 else 0.0)

func row_chain(k: int) -> float:
	return rows[clampi(k,0,rows.size()-1)]

## Index of the row nearest a chainage.
func row_at(chain: float) -> int:
	var i:=clampi(rows.bsearch(chain),0,rows.size()-1)
	if i>0 and absf(rows[i-1]-chain)<absf(rows[i]-chain):i-=1
	return i

# --- Structures -------------------------------------------------------------

## Road overbridges (any raised road within REACH of a track): their decks are
## indexed and the chainages nearby marked, where a support is only placed if
## no mast, cantilever or portal girder enters the deck or stands under it with
## its piers. The wire passes underneath on a longer span.
func _structure_zones() -> void:
	if preload("res://game/geographic_road_profiles.gd").files().is_empty():return
	var roads:=[]
	for path: String in preload("res://game/geographic_road_profiles.gd").files():
		var data=JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:roads.append_array(data.get("segments",[]))
	roads.append_array(preload("res://game/scenery_tables.gd").more(preload("res://game/scenery_tables.gd").SURFACES).get("segments",[]))
	if roads.is_empty():return
	var owners:=PackedInt32Array();var names:=[]
	var count:=0
	for eid in graph.edges:
		owners.append(count);names.append(eid)
		count+=graph.edges[eid].points.size()-1
	for row: Array in roads:
		var a:=Vector2(row[1],row[2]);var b:=Vector2(row[4],row[5])
		var area:=Rect2(a,Vector2.ZERO).expand(b).grow(REACH)
		var sample:=-1
		for x in range(floori(area.position.x/Clearance.CELL),floori(area.end.x/Clearance.CELL)+1):
			for z in range(floori(area.position.y/Clearance.CELL),floori(area.end.y/Clearance.CELL)+1):
				var cell: Array=clearance.cell(Vector2i(x,z))
				if not cell.is_empty():sample=cell[0]
		if sample<0:continue
		# Roads at grade beside the railway (nearly all of them) are no overbridge.
		var owner_of:=owners.bsearch(sample,false)-1
		var level: float=graph.edges[names[owner_of]].points[sample-owners[owner_of]].y
		if maxf(row[3],row[6])-level<1.5 or minf(row[3],row[6])-level>16.0:continue
		for index: int in clearance.candidates(area):
			var s: Array=clearance.segment(index)
			var pair:=Geometry2D.get_closest_points_between_segments(a,b,s[0],s[1])
			if pair[0].distance_to(pair[1])>REACH:continue
			var owner:=owners.bsearch(index,false)-1
			var e: Dictionary=graph.edges[names[owner]]
			var i: int=index-owners[owner]
			var t: float=clampf(s[0].distance_to(pair[1])/maxf(.001,s[0].distance_to(s[1])),0,1)
			var deck: float=lerpf(row[3],row[6],clampf(a.distance_to(pair[0])/maxf(.001,a.distance_to(b)),0,1))
			var rail: float=lerpf(e.points[i].y,e.points[i+1].y,t)
			if deck-rail>=2.5 and deck-rail<=14.0:_index_deck(a,b,row[3],row[6])
			break

## A railway bridge over the tracks (game/rail_over_rail.gd) is a deck like a road's: no support in
## it or under it. Its slab hangs deeper under the rail than a road's girders under the road.
func _rail_bridges() -> void:
	const Over:=preload("res://game/rail_over_rail.gd")
	const DEEPER: float=preload("res://game/geographic_bridge_deck.gd").DEPTH+.02-GIRDER
	rail_bridges=Over.find(graph)
	for place: Dictionary in rail_bridges:
		var length: float=graph.edges[place.over].length
		var before:=INF
		for k in range(-3,4):
			var s:=clampf(place.s+k*10.0,0,length)
			if before<s:
				var a:=graph.position(place.over,before);var b:=graph.position(place.over,s)
				_index_deck(Vector2(a.x,a.z),Vector2(b.x,b.z),a.y-DEEPER,b.y-DEEPER)
			before=s

func _index_deck(a: Vector2,b: Vector2,ya: float,yb: float) -> void:
	var item:=[a,b,ya,yb]
	var bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(8.0)
	for x in range(floori(bounds.position.x/64),floori(bounds.end.x/64)+1):
		for z in range(floori(bounds.position.y/64),floori(bounds.end.y/64)+1):
			var key:=Vector2i(x,z)
			if not decks.has(key):decks[key]=[]
			if not decks[key].has(item):decks[key].append(item)

## Height of an overbridge deck over an absolute point, or NAN.
func deck_over(p: Vector2,rail: float,reach: float=UNDER) -> float:
	var best:=NAN;var nearest:=reach
	for item: Array in decks.get(Vector2i(floori(p.x/64),floori(p.y/64)),[]):
		var a: Vector2=item[0];var b: Vector2=item[1]
		var closest:=Geometry2D.get_closest_point_to_segment(p,a,b)
		var d:=p.distance_to(closest)
		if d>=nearest:continue
		var y: float=lerpf(item[2],item[3],clampf(a.distance_to(closest)/maxf(.001,a.distance_to(b)),0,1))
		if y-rail<2.5 or y-rail>14.0:continue
		nearest=d;best=y
	return best

# --- Tension lengths ----------------------------------------------------------

## Overlaps on plain line only: every road through the four rows is continuous,
## nearly straight, away from stations and bores, on cantilever masts.
func _choose_overlaps() -> void:
	var since:=-INF
	var k:=0
	while k<rows.size()-4:
		var edges:=_edges_between(rows[k],rows[k+1])
		if edges.is_empty():
			since=-INF;k+=1;continue
		if since==-INF:since=rows[k]
		if rows[k]-since>=TENSION_LENGTH and _plain(k):
			for i in 4:overlaps[k+i]=k
			since=rows[k+3]
			k+=4;continue
		k+=1

func _plain(k: int) -> bool:
	var a:=rows[k]-2.0;var b:=rows[k+3]+2.0
	var edges:=_edges_between(a,b)
	if edges.is_empty() or edges.size()>3:return false
	for eid: String in edges:
		var e: Dictionary=graph.edges[eid]
		if e.chainage_start>a or e.chainage_end<b:return false
	for i in 3:
		if _sag(edges,rows[k+i],rows[k+i+1])>.15:return false
	for st in stations:
		if st.s>a-500 and st.s<b+500:return false
	if not Tunnels.at(a,80).is_empty() or not Tunnels.at(b,80).is_empty():return false
	for i in 4:
		if soffit.has(k+i):return false
		var done:={}
		for eid: String in edges:
			if done.has(eid):continue
			var plan:=_support(eid,rows[k+i],Vector3.ZERO,false)
			if plan.is_empty() or plan.portal or plan.posts.is_empty():return false
			for anchor in plan.anchors:done[anchor.road]=true
	return true

# --- Wires ------------------------------------------------------------------

## Signed stagger at row k: alternating zigzag, shifted towards the outside of a curve.
func _stagger(eid: String,k: int) -> float:
	var e: Dictionary=graph.edges[eid]
	var chain:=rows[k]
	var p:=_local(e,chain)
	var right:=_right(e,chain)
	var sum:=0.0;var n:=0
	for other in [k-1,k+1]:
		if other<0 or other>=rows.size():continue
		var o:=clampf(rows[other],e.chainage_start,e.chainage_end)
		if absf(o-chain)<8.0:continue
		var q:=_local(e,o);var mid:=_local(e,(chain+o)*.5)
		sum+=(mid-(p+q)*.5).dot(right);n+=1
	var curve:=sum/n if n>0 else 0.0
	return clampf((STAGGER if k%2==0 else -STAGGER)+curve,-MAX_STAGGER,MAX_STAGGER)

func _right(e: Dictionary,chain: float) -> Vector3:
	var along: float=(chain-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length
	return graph.tangent(e.id,along,1).cross(Vector3.UP).normalized()

func at_chainage(eid: String,chain: float,origin: Vector3) -> Vector3:
	var e: Dictionary=graph.edges[eid]
	return graph.position_relative(eid,(chain-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length,origin)

## Contact wire registration at a support. `mirror` gives the second wire of an
## overlap, on the other side of the track, lifted by `lift`.
func attachment(eid: String,chain: float,k: int,origin: Vector3,mirror: bool=false,lift: float=0.0) -> Vector3:
	var e: Dictionary=graph.edges[eid]
	# All diverging/converging wires meet exactly over the shared rail node.
	var stagger:=0.0
	if absf(chain-e.chainage_start)>=.001 and absf(chain-e.chainage_end)>=.001:
		stagger=_stagger(eid,clampi(k,0,rows.size()-1))
	if mirror:stagger=-stagger
	return at_chainage(eid,chain,origin)+Vector3.UP*(CONTACT+lift)+_right(e,chain)*stagger

## The first row of the overlap holding span (k, k+1) on this edge, or -1.
func _overlap(e: Dictionary,k: int) -> int:
	var first: int=overlaps.get(k,-1)
	if first<0 or k==first+3:return -1
	if e.chainage_start>rows[first]-1.0 or e.chainage_end<rows[first+3]+1.0:return -1
	return first

func wire_spans(eid: String,start: float,end: float,origin: Vector3) -> Array:
	var e: Dictionary=graph.edges[eid]
	var lo: float=lerpf(e.chainage_start,e.chainage_end,start/e.length)
	var hi: float=lerpf(e.chainage_start,e.chainage_end,end/e.length)
	var result:=[]
	var k0:=maxi(0,rows.bsearch(lo)-1)
	if k0>0 and _skipped(eid,k0):k0-=1
	for k in range(k0,rows.size()-1):
		if k>k0 and _skipped(eid,k):continue
		var row_a:=rows[k];var row_b:=rows[k+1]
		if row_a>=hi:break
		# A road beside an overbridge with no support at the next row spans on.
		var m:=k+1
		if m<rows.size()-1 and _skipped(eid,m):m+=1
		row_b=rows[m]
		var a: float=maxf(row_a,e.chainage_start);var b: float=minf(row_b,e.chainage_end)
		if b<=a or hi<=a or lo>=b:continue
		var left:=attachment(eid,a,k,origin);var right:=attachment(eid,b,m,origin)
		var up:=Vector3.UP*SYSTEM
		var first:=_overlap(e,k)
		if first<0 or k==first:
			result.append(_wire(row_a,row_b,a,b,lo,hi,left,left+up,right,right+up,"run"))
		if first<0:continue
		# Overlap: wire A runs in to its anchor at the fourth row, wire B starts
		# from its anchor at the first row. One span carries both.
		var lifted_b:=attachment(eid,b,k+1,origin,true,LIFT)
		if k==first:
			var anchor: Dictionary=_termination(eid,row_a,origin)
			if not anchor.is_empty():
				result.append(_wire(row_a,row_b,a,b,lo,hi,anchor.contact,anchor.messenger,lifted_b,lifted_b+up,"out"))
		elif k==first+1:
			var lifted_a:=attachment(eid,a,k,origin,true,LIFT)
			result.append(_wire(row_a,row_b,a,b,lo,hi,left,left+up,lifted_b,lifted_b+up,"run"))
			result.append(_wire(row_a,row_b,a,b,lo,hi,lifted_a,lifted_a+up,right,right+up,"run"))
		else:
			result.append(_wire(row_a,row_b,a,b,lo,hi,left,left+up,right,right+up,"run"))
			var lifted_a:=attachment(eid,a,k,origin,true,LIFT)
			var anchor: Dictionary=_termination(eid,row_b,origin)
			if not anchor.is_empty():
				result.append(_wire(row_a,row_b,a,b,lo,hi,lifted_a,lifted_a+up,anchor.contact,anchor.messenger,"out"))
	return result

## Whether this road has no registration at a soffit row (beside the deck, no clear mast).
func _bare(eid: String,k: int) -> bool:
	if not soffit.has(k):return false
	var plan:=_support(eid,rows[k],Vector3.ZERO,false)
	if not plan.get("soffit",false):return false
	for anchor: Dictionary in plan.anchors:
		if anchor.road==eid:return not anchor.held
	return false

## A lone unsupported soffit row that the wire spans across, where the
## longer span still keeps the wire over this road.
func _skipped(eid: String,k: int) -> bool:
	if k<=0 or k>=rows.size()-1 or not _bare(eid,k):return false
	if _bare(eid,k-1) or _bare(eid,k+1) or rows[k+1]-rows[k-1]>90.0:return false
	return _sag([eid],rows[k-1],rows[k+1])<=MAX_SAG+.1

## One wire over [a, b] of the span between rows row_a and row_b, clipped to a
## chunk [lo, hi]. Cuts and droppers keep the span's phase, so chunk size never
## alters the wire, its sag or its dropper positions.
func _wire(row_a: float,row_b: float,a: float,b: float,lo: float,hi: float,lc: Vector3,lm: Vector3,rc: Vector3,rm: Vector3,kind: String) -> Dictionary:
	var first:=maxf(a,lo);var last:=minf(b,hi)
	var length:=row_b-row_a
	var sag:=.3+.3*clampf((length-27.0)/45.0,0,1)
	# Shorter spans on curves need fewer pieces for the same smooth sag.
	var pieces:=clampi(roundi(length/9.0),4,8)
	var cuts: Array[float]=[first]
	for j in range(1,pieces):
		var c:=lerpf(row_a,row_b,float(j)/pieces)
		if c>first and c<last:cuts.append(c)
	cuts.append(last)
	var contacts:=[];var messengers:=[];var droppers:=[]
	for c in cuts:
		var t: float=(c-a)/(b-a)
		contacts.append(lc.lerp(rc,t))
		messengers.append(lm.lerp(rm,t)-Vector3.UP*sag*sin(PI*(c-row_a)/length))
	# Droppers 4.5 m from each support and at most 9 m apart.
	var count:=maxi(1,ceili((length-9.0)/9.0)+1)
	for j in count:
		var c:=row_a+length*.5 if count==1 else row_a+4.5+(length-9.0)*j/(count-1)
		if c<first or c>=last:continue
		var t: float=(c-a)/(b-a)
		droppers.append([lc.lerp(rc,t),lm.lerp(rm,t)-Vector3.UP*sag*sin(PI*(c-row_a)/length)])
	return {start=cuts[0],end=cuts[-1],chains=cuts,contacts=contacts,messengers=messengers,droppers=droppers,kind=kind}

## Where a tension length ends at the support of row chainage `chain`.
func _termination(eid: String,chain: float,origin: Vector3) -> Dictionary:
	var plan:=_support(eid,chain,origin,false)
	if plan.is_empty():return {}
	for anchor in plan.anchors:
		if anchor.road==eid and anchor.has("terminate"):return anchor.terminate
	return {}

# --- Supports ---------------------------------------------------------------

func plans(eid: String,start: float,end: float,origin: Vector3) -> Array:
	var e: Dictionary=graph.edges[eid]
	var lo: float=lerpf(e.chainage_start,e.chainage_end,start/e.length)
	var hi: float=lerpf(e.chainage_start,e.chainage_end,end/e.length)
	var result:=[]
	for k in range(maxi(0,rows.bsearch(lo)-1),rows.size()):
		var chain:=rows[k]
		if chain>=hi:break
		if chain<lo:continue
		var plan:=section(eid,chain,origin)
		if not plan.is_empty():result.append(plan)
	return result

func section(eid: String,chain: float,origin: Vector3) -> Dictionary:
	return _support(eid,chain,origin,true)

## The support of the roads grouped with eid at a chainage. With `owned`, only
## the group's first road returns it (exactly one owner, also across chunks).
func _support(eid: String,chain: float,origin: Vector3,owned: bool) -> Dictionary:
	var row:=row_at(chain)
	return _plan(eid,chain,origin,owned,soffit.has(row) and absf(rows[row]-chain)<.001)

## A support at a chainage; `under`: a row that may hang from an overbridge deck.
func _plan(eid: String,chain: float,origin: Vector3,owned: bool,under: bool) -> Dictionary:
	# Inside a bore the wire hangs from the crown (geographic_tunnels.gd).
	if not Tunnels.at(chain,4.0).is_empty():return {}
	var roads: Array=[]
	for candidate: String in bins.get(floori(chain/250),[]):
		var e: Dictionary=graph.edges[candidate]
		if chain>=e.chainage_start and chain<e.chainage_end:roads.append(candidate)
	if not roads.has(eid):return {}
	var p:=at_chainage(eid,chain,origin)
	var e: Dictionary=graph.edges[eid]
	var along: float=(chain-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length
	var forward:=graph.tangent(eid,along,1)
	forward.y=0;forward=forward.normalized()
	var right:=forward.cross(Vector3.UP)
	# Only the group of roads around this one shares a support. Depot leads and
	# diverging approaches tens of metres away get their own masts, instead of
	# one portal girder (or bridge deck) spanning the open ground between them.
	roads=group(roads,p,right,chain,origin,eid)
	roads.sort()
	if roads.is_empty() or (owned and roads[0]!=eid):return {}
	var points: Array=[]
	var anchors: Array=[]
	var row:=row_at(chain)
	for road in roads:
		var centre:=at_chainage(road,chain,origin)
		points.append(centre)
		anchors.append({road=road,centre=centre,contact=attachment(road,chain,row,origin)})
	points.sort_custom(func(a,b):return a.dot(right)<b.dot(right))
	anchors.sort_custom(func(a,b):return a.centre.dot(right)<b.centre.dot(right))
	var left: float=(points[0]-p).dot(right)-3.6
	var rightmost: float=(points[-1]-p).dot(right)+3.6
	# Place yard foundations outside the passenger platforms as well.
	for st in stations:
		if absf(chain-st.s)>330:continue
		for road in st.platform_tracks:
			if not roads.has(road):continue
			var detail: Dictionary=st.platform_details[road]
			if detail.platform_width<=0:continue
			var offset: float=(at_chainage(road,chain,origin)-p).dot(right)
			var far: float=offset+detail.platform_side*(2.02+detail.platform_width+.9)
			left=minf(left,far);rightmost=maxf(rightmost,far)
	var posts: Array=[]
	var standing:=true
	for side in [-1,1]:
		if points.size()==1 and side==-1:continue
		var offset: float=left if side==-1 else rightmost
		var base:=p+right*offset
		# Check the actual curved/switch segments, not just nominal track spacing.
		for attempt in 80:
			if clearance.clear_point(base+origin,CLEARANCE):break
			offset+=side*.5;base=p+right*offset
		if not clearance.clear_point(base+origin,CLEARANCE):standing=false;break
		posts.append(base)
	var portal:=points.size()>2
	for i in posts.size():
		var delta: Vector3=anchors[0 if i==0 else -1].contact-posts[i]
		delta.y=0
		if delta.length()>MAX_CANTILEVER_REACH:portal=true
	if standing and portal and posts.size()==1:
		# A single road beside a wide platform also needs a real second leg;
		# do not substitute an implausibly long unsupported station cantilever.
		var offset:=left
		var base:=p+right*offset
		for attempt in 80:
			if clearance.clear_point(base+origin,CLEARANCE):break
			offset-=.5;base=p+right*offset
		if not clearance.clear_point(base+origin,CLEARANCE):standing=false
		else:posts.push_front(base)
	var plan:={chainage=chain,points=points,anchors=anchors,posts=posts,right=right,forward=forward,
		portal=portal}
	if under and not (standing and _clear_of_decks(plan,origin)):
		return _hung(plan,origin)
	if not standing:return {}
	if overlaps.has(row) and absf(rows[row]-chain)<.001 and not portal:_overlap_fittings(plan,row,origin)
	return plan

## A row by an overbridge where the ordinary support would enter the deck. Every
## registration finds the nearest real support, in this order: a drop tube from
## the deck soffit over it; its own cantilever mast where that stands clear; a
## two-track cantilever (IR "TTC": one mast, a boom over the tracks, a drop tube
## to each wire) from a mast that stands clear; a mast under a deck high enough
## to clear it. Fixtures: {kind: "mast" | "boom" | "drop", post, anchor, end}.
## Anchors still without one have held=false: wire_spans spans across them.
func _hung(plan: Dictionary,origin: Vector3) -> Dictionary:
	var anchors: Array=plan.anchors
	var right: Vector3=plan.right
	var hung:={chainage=plan.chainage,points=plan.points,anchors=anchors,posts=[],right=right,
		forward=plan.forward,portal=false,soffit=true,fixtures=[]}
	var need:=[]
	for i in anchors.size():
		var anchor: Dictionary=anchors[i]
		anchor.held=true
		var at: Vector3=anchor.contact+origin
		var rail: float=anchor.centre.y+origin.y
		for side in [-1.0,1.0]:
			var q: Vector3=at+right*side*DROP_OFFSET
			var deck:=deck_over(Vector2(q.x,q.z),rail,HANG)
			if is_nan(deck):continue
			# A drop tube hangs from a soffit above the wire. A deck lower than that is a road
			# beside the track (an overbridge's approach), not over it: its tube's base plate
			# hung 4.3 m over rail 1.05 m from the track at Chengannur (docs/lineside-clearance.md).
			if deck-GIRDER<at.y+SOFFIT_OVER_WIRE:continue
			anchor.deck=deck-origin.y;anchor.drop_side=side
			hung.fixtures.append({kind="drop",anchor=i})
			break
		if not anchor.has("deck"):need.append(i)
	# The outer posts the ordinary support would have used, each facing its road.
	var bases:=[]
	for i in plan.posts.size():bases.append({post=plan.posts[i],anchor=0 if i==0 else anchors.size()-1})
	for base: Dictionary in bases:
		var a: int=base.anchor
		if not need.has(a) or _flat(anchors[a].contact-base.post).length()>MAX_CANTILEVER_REACH:continue
		if _clear_of_decks({posts=[base.post],anchors=[anchors[a]],portal=false},origin):
			hung.fixtures.append({kind="mast",post=base.post,anchor=a});need.erase(a)
	for base: Dictionary in bases:
		if need.is_empty():break
		if not _line_clear(base.post,base.post,origin):continue
		for a: int in need.duplicate():
			var toward:=signf((anchors[a].contact-base.post).dot(right))
			var end: Vector3=anchors[a].contact-right*toward*DROP_OFFSET
			if _flat(end-base.post).length()>BOOM_REACH or not _line_clear(base.post,end,origin):continue
			hung.fixtures.append({kind="boom",post=base.post,anchor=a,end=end});need.erase(a)
	for base: Dictionary in bases:
		var a: int=base.anchor
		if need.has(a) and _flat(anchors[a].contact-base.post).length()<=MAX_CANTILEVER_REACH and _under_high_deck(base.post,anchors[a].contact,origin):
			hung.fixtures.append({kind="mast",post=base.post,anchor=a});need.erase(a)
	# A mast of its own nearer the track, on a platform or between wider-spaced
	# roads, as in IR yards, where the outer posts cannot serve it.
	for a: int in need.duplicate():
		var centre: Vector3=anchors[a].centre
		var found:=false
		for d in range(0,9):
			for side in [-1.0,1.0]:
				var post: Vector3=centre+right*side*(CLEARANCE+.4*d)
				if not clearance.clear_point(post+origin,CLEARANCE):continue
				if _line_clear(post,anchors[a].contact,origin) or _under_high_deck(post,anchors[a].contact,origin):
					hung.fixtures.append({kind="mast",post=post,anchor=a});need.erase(a);found=true;break
			if found:break
	for a: int in need:anchors[a].held=false
	for fixture: Dictionary in hung.fixtures:
		if fixture.has("post") and not hung.posts.has(fixture.post):hung.posts.append(fixture.post)
	return hung

## Whether a mast at a and a boom or cantilever from a to b stay out of every deck.
func _line_clear(a: Vector3,b: Vector3,origin: Vector3) -> bool:
	var p:=a+origin;var q:=b+origin
	var steps:=maxi(1,ceili(p.distance_to(q)/2.0))
	for j in steps+1:
		var x:=p.lerp(q,float(j)/steps)
		if not is_nan(deck_over(Vector2(x.x,x.z),p.y,DECK_HALF)):return false
	return true

## A mast and its cantilever under a deck whose girders pass at least HEADROOM
## over the mast top (the road tool lifts decks clear of the supports, so a long
## elevated road beside the railway can have masts beneath it).
func _under_high_deck(post: Vector3,contact: Vector3,origin: Vector3) -> bool:
	var p:=post+origin;var q:=contact+origin
	var top:=p.y+MAST
	var flat_q:=Vector3(q.x,p.y,q.z)
	var steps:=maxi(1,ceili(p.distance_to(flat_q)/2.0))
	for j in steps+1:
		var x:=p.lerp(flat_q,float(j)/steps)
		for item: Array in decks.get(Vector2i(floori(x.x/64),floori(x.z/64)),[]):
			var a: Vector2=item[0];var b: Vector2=item[1]
			var closest:=Geometry2D.get_closest_point_to_segment(Vector2(x.x,x.z),a,b)
			if closest.distance_to(Vector2(x.x,x.z))>DECK_HALF+1.0:continue
			var y: float=lerpf(item[2],item[3],clampf(a.distance_to(closest)/maxf(.001,a.distance_to(b)),0,1))
			if y-GIRDER-top<HEADROOM:return false
	return true

## Second registrations and wire terminations of an overlap at this support.
func _overlap_fittings(plan: Dictionary,row: int,origin: Vector3) -> void:
	var step: int=row-int(overlaps[row])
	for anchor: Dictionary in plan.anchors:
		var e: Dictionary=graph.edges[anchor.road]
		if _overlap(e,int(overlaps[row]))<0:continue
		if step==1 or step==2:
			anchor.extra=attachment(anchor.road,plan.chainage,row,origin,true,LIFT)
			continue
		# The anchor mast is the post nearest this road; the yoke stands off it
		# towards the track, a little along the overlap so it clears the cantilever.
		var best:=0
		for i in plan.posts.size():
			if _flat(plan.posts[i]-anchor.centre).length()<_flat(plan.posts[best]-anchor.centre).length():best=i
		var post: Vector3=plan.posts[best]
		var toward:=_flat(anchor.centre-post).normalized()
		var along: Vector3=plan.forward*(1.0 if step==0 else -1.0)
		var yoke:=post+toward*1.5+along*.7
		yoke.y=anchor.centre.y+CONTACT+SYSTEM+.75
		anchor.terminate={post=best,yoke=yoke,along=along,toward=toward,
			contact=yoke-Vector3.UP*.18,messenger=yoke+Vector3.UP*.18}

## Whether masts, cantilevers or a portal girder of this support stay out of every deck.
func _clear_of_decks(plan: Dictionary,origin: Vector3) -> bool:
	var lines:=[]
	if plan.portal:lines.append([plan.posts[0],plan.posts[-1]])
	else:
		for i in plan.posts.size():lines.append([plan.posts[i],plan.anchors[0 if i==0 else -1].contact])
	for line: Array in lines:
		var a: Vector3=line[0]+origin;var b: Vector3=line[1]+origin
		var steps:=maxi(2,ceili(a.distance_to(b)/2.0))
		for j in steps+1:
			var p:=a.lerp(b,float(j)/steps)
			if not is_nan(deck_over(Vector2(p.x,p.z),a.y,DECK_HALF)):return false
	return true

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

const GROUP_GAP := 20.0 # wider than an island platform between two roads

func group(roads: Array,p: Vector3,right: Vector3,chain: float,origin: Vector3,eid: String) -> Array:
	var placed:=[]
	for road in roads:placed.append({road=road,offset=(at_chainage(road,chain,origin)-p).dot(right)})
	placed.sort_custom(func(a,b):return a.offset<b.offset)
	var clusters:=[[placed[0]]]
	for i in range(1,placed.size()):
		if placed[i].offset-placed[i-1].offset>GROUP_GAP:clusters.append([])
		clusters[-1].append(placed[i])
	for cluster in clusters:
		var names: Array=cluster.map(func(entry):return entry.road)
		if names.has(eid):return names
	return []

# --- Drawing ----------------------------------------------------------------
# Galvanised steel ("ohe_steel"), glazed porcelain ("insulator"), copper ("wire").

const BRACKET_MOST := 3.0   # m from a mast on a bridge to its girder
static func _bracket(plan: Dictionary,post: Vector3) -> float:
	if not plan.get("on_bridge",false):return -1.0
	var near:=INF
	for p: Vector3 in plan.points:near=minf(near,_flat(post-p).length())
	return maxf(.4,near-1.8)

## A mast at its place in the plan. Where it stands too far out from the deck for a bracket (a flyover's portal, clear
## of the tracks below), it goes on down to a foundation in the ground.
static func _stand(batch,plan: Dictionary,post: Vector3,toward: Vector3,forward: Vector3,height: float) -> void:
	var bracket:=_bracket(plan,post)
	var foot: float=plan.get("feet",{}).get(post,NAN)
	if bracket>BRACKET_MOST and is_finite(foot):
		_mast(batch,Vector3(post.x,foot,post.z),toward,forward,height+post.y-foot)
	else:_mast(batch,post,toward,forward,height,bracket)

static func draw(batch,plan: Dictionary) -> void:
	var points: Array=plan.points
	var posts: Array=plan.posts
	var right: Vector3=plan.right
	var forward: Vector3=plan.forward
	if plan.get("soffit",false):
		var top: float=points.map(func(p):return p.y).max()+8.6
		var booms:={} # post -> farthest boom end
		for fixture: Dictionary in plan.fixtures:
			var anchor: Dictionary=plan.anchors[fixture.anchor]
			var contact: Vector3=anchor.contact
			match fixture.kind:
				"drop":
					# A drop tube on a base plate bolted under the deck girders.
					var side: float=anchor.get("drop_side",-1.0)
					var drop:=_flat(contact)+right*side*DROP_OFFSET
					drop.y=anchor.deck-GIRDER
					var foot:=drop;foot.y=contact.y-.3
					batch.box("ohe_steel",drop-Vector3.UP*.03,Vector3(.36,.06,.36),Color.WHITE,Basis.looking_at(forward))
					# The channel it is bolted to, from girder to girder.
					batch.box("ohe_steel",drop+Vector3.UP*.06,Vector3(.2,.12,3.0),Color.WHITE,Basis.looking_at(forward))
					_tube(batch,"ohe_steel",drop,foot,.045)
					_cantilever(batch,foot+Vector3.UP*.3-right*side*.05,contact,anchor.centre,forward,3)
				"mast":
					var toward:=_flat(contact-fixture.post).normalized()
					if not booms.has(fixture.post):booms[fixture.post]=null
					_cantilever(batch,fixture.post+toward*.11,contact,anchor.centre,forward)
				"boom":
					var post: Vector3=fixture.post
					var end: Vector3=fixture.end
					var far: Variant=booms.get(post)
					if far==null or _flat(end-post).length()>_flat(far-post).length():booms[post]=end
					var drop:=_flat(end);drop.y=top
					var foot:=drop;foot.y=contact.y-.3
					_tube(batch,"ohe_steel",drop,foot,.045)
					var toward:=_flat(contact-end).normalized()
					_cantilever(batch,foot+Vector3.UP*.3-toward*.05,contact,anchor.centre,forward,3)
		for post: Vector3 in booms:
			var end: Variant=booms[post]
			var nearest: Vector3=plan.anchors[0].contact
			for anchor: Dictionary in plan.anchors:
				if _flat(anchor.contact-post).length()<_flat(nearest-post).length():nearest=anchor.contact
			var toward:=_flat(nearest-post).normalized()
			if end==null:
				_stand(batch,plan,post,toward,forward,MAST);continue
			# A two-track cantilever: a taller mast and a laced boom over the tracks.
			_stand(batch,plan,post,toward,forward,top-post.y+.85)
			var a: Vector3=post;a.y=top
			var b: Vector3=_flat(end)+_flat(end-post).normalized()*.3;b.y=top
			for offset in [-.2,.2]:
				var depth: Vector3=forward*offset
				batch.beam("ohe_steel",a+depth,b+depth,.09)
				batch.beam("ohe_steel",a+depth+Vector3.UP*.6,b+depth+Vector3.UP*.6,.07)
				var bays:=ceili(a.distance_to(b)/2.0)
				for j in bays:
					batch.beam("ohe_steel",a.lerp(b,float(j)/bays)+depth,a.lerp(b,float(j+1)/bays)+depth+Vector3.UP*.6,.04)
			# Tie rod from the mast top to the boom's outer third.
			batch.beam("ohe_steel",a+Vector3.UP*.85,a.lerp(b,.66)+Vector3.UP*.6,.035)
		return
	if not plan.portal:
		for i in posts.size():
			var anchor: Dictionary=plan.anchors[0 if i==0 else -1]
			var base: Vector3=posts[i]
			var terminating: bool=false
			for other: Dictionary in plan.anchors:
				if other.has("terminate") and other.terminate.post==i:terminating=true
			var toward:=_flat(anchor.contact-base).normalized()
			_stand(batch,plan,base,toward,forward,ANCHOR_MAST if terminating else MAST)
			var face:=base+toward*.11
			if anchor.has("extra"):
				_cantilever(batch,face-forward*.22,anchor.contact,anchor.centre,forward)
				_cantilever(batch,face+forward*.22,anchor.extra,anchor.centre,forward)
			else:
				_cantilever(batch,face,anchor.contact,anchor.centre,forward)
		for anchor: Dictionary in plan.anchors:
			if anchor.has("terminate"):_weights(batch,posts[anchor.terminate.post],anchor.terminate)
		return
	var top: float=points.map(func(p):return p.y).max()+8.6
	for base in posts:
		var toward:=right if (base-points[0]).dot(right)<0 else -right
		_stand(batch,plan,base,toward,forward,top-base.y+.85)
	var a: Vector3=posts[0];a.y=top
	var b: Vector3=posts[-1];b.y=top
	# Laced boom girder between the two uprights.
	for end in [a,b]:
		batch.beam("ohe_steel",end-forward*.3,end+forward*.3,.15)
		batch.beam("ohe_steel",end+Vector3.UP*.8-forward*.3,end+Vector3.UP*.8+forward*.3,.15)
	for offset in [-.25,.25]:
		var depth: Vector3=forward*offset
		batch.beam("ohe_steel",a+depth,b+depth,.1)
		batch.beam("ohe_steel",a+depth+Vector3.UP*.8,b+depth+Vector3.UP*.8,.1)
		var bays:=ceili(a.distance_to(b)/2.0)
		for j in bays:
			var lo:=a.lerp(b,float(j)/bays)+depth
			var hi:=a.lerp(b,float(j+1)/bays)+depth
			batch.beam("ohe_steel",lo,hi+Vector3.UP*.8,.045)
	# Each road hangs from a drop tube with its own small cantilever.
	for anchor: Dictionary in plan.anchors:
		var contact: Vector3=anchor.contact
		var side:=-1.0 if (contact-a).dot(right)<(b-contact).dot(right) else 1.0
		var drop:=_flat(contact)+right*side*1.45
		drop.y=top
		var foot:=drop;foot.y=contact.y-.3
		batch.beam("ohe_steel",drop-forward*.25,drop+forward*.25,.08)
		_tube(batch,"ohe_steel",drop,foot,.045)
		_cantilever(batch,foot+Vector3.UP*.3-right*side*.05,contact,anchor.centre,forward,3)

## IR bracket assembly: a stay tube and an inclined bracket tube, each on a
## porcelain insulator at the mast, the catenary in a saddle on the bracket
## tube, a register arm and a steady arm holding the staggered contact wire.
static func _cantilever(batch,face: Vector3,contact: Vector3,centre: Vector3,forward: Vector3,sheds: int=4) -> void:
	var u:=_flat(contact-face)
	var reach:=u.length()
	if reach<.8:return
	u/=reach
	var up:=Vector3.UP
	var catenary:=contact+up*SYSTEM
	var upper:=face;upper.y=catenary.y+.42
	var lower:=face;lower.y=contact.y-.12
	var saddle:=catenary-up*.07
	var bracket:=(saddle-lower).normalized()
	var upper_end:=upper+u*.55
	var lower_end:=lower+bracket*.55
	var tip:=saddle+bracket*.38
	batch.box("ohe_steel",upper-u*.02,Vector3(.12,.14,.12),Color.WHITE,Basis.looking_at(forward))
	batch.box("ohe_steel",lower-u*.02,Vector3(.12,.14,.12),Color.WHITE,Basis.looking_at(forward))
	_insulator(batch,upper,upper_end,sheds)
	_insulator(batch,lower,lower_end,sheds)
	_tube(batch,"ohe_steel",lower_end,tip,.03)
	_tube(batch,"ohe_steel",upper_end,tip-bracket*.12,.024)
	batch.box("ohe_steel",saddle+up*.02,Vector3(.07,.06,.16),Color.WHITE,Basis.looking_at(forward))
	# Register arm from the bracket tube; the steady arm pulls the wire towards
	# the side it is staggered to, so it always hangs in tension.
	var height:=contact.y+.3
	var t:=clampf((height-lower_end.y)/maxf(.01,tip.y-lower_end.y),0,.7)
	var start:=lower_end.lerp(tip,t)
	var flat:=contact;flat.y=height
	var offset:=_flat(contact-centre).dot(u)
	var hinge:=flat-u*.9 if offset<0.0 else flat+u*.9
	if (hinge-face).dot(u)<(start-face).dot(u)+.2:hinge=flat+u*.9
	_tube(batch,"ohe_steel",start,hinge,.022)
	_tube(batch,"ohe_steel",hinge,contact+up*.04,.016)
	batch.box("ohe_steel",contact+up*.03,Vector3(.05,.06,.12),Color.WHITE,Basis.looking_at(forward))

## A glazed porcelain insulator: core with alternating large and small sheds.
static func _insulator(batch,a: Vector3,b: Vector3,sheds: int=4) -> void:
	var axis:=b-a
	var length:=axis.length()
	if length<.05:return
	axis/=length
	_tube(batch,"insulator",a,b,.03)
	for j in sheds:
		var centre:=a.lerp(b,(.2+.6*j/(sheds-1.0)))
		_disc(batch,"insulator",centre,axis,.085 if j%2==0 else .068,.02,6)

## Balance-weight anchor: yoke and insulator, rope over a pulley at the mast
## top and a stack of weights hanging beside the mast.
static func _weights(batch,post: Vector3,end: Dictionary) -> void:
	var toward: Vector3=end.toward
	var along: Vector3=end.along
	var yoke: Vector3=end.yoke
	var axis:=toward.cross(Vector3.UP).normalized()
	batch.box("ohe_steel",yoke,Vector3(.05,.42,.08),Color.WHITE,Basis.looking_at(along))
	var wheel:=post+toward*.3+along*.3;wheel.y=post.y+ANCHOR_MAST-.35
	var insulated:=yoke.lerp(wheel+Vector3.UP*.25,.42)
	_insulator(batch,yoke,insulated)
	batch.beam("wire",insulated,wheel+Vector3.UP*.25,.016)
	_disc(batch,"ohe_steel",wheel,axis,.25,.05,10)
	batch.beam("ohe_steel",Vector3(post.x,wheel.y,post.z)+along*.1,wheel,.06)
	var drop:=wheel-toward*.25
	var stack_top:=post.y+4.4
	batch.beam("wire",drop,Vector3(drop.x,stack_top+.03,drop.z),.016)
	var weight:=Color(.45,.45,.43)
	for j in 15:
		_disc(batch,"ohe_steel",Vector3(drop.x,stack_top-j*.07,drop.z),Vector3.UP,.2,.06,8,weight)
	# Guide tube the stack slides on.
	var guide:=Vector3(drop.x,0,drop.z)-toward*.24
	_tube(batch,"ohe_steel",guide+Vector3.UP*(post.y+2.6),guide+Vector3.UP*(stack_top+.4),.02)

## A broad-flange H-beam mast (flanges face the track) on a small footing.
## `bracket`: on a bridge there is no ground for a foundation. The mast stands on two channels that reach this far in
## to the girder, with a strut below (-1: a concrete block in the ground).
static func _mast(batch,base: Vector3,toward: Vector3,forward: Vector3,height: float,bracket: float=-1.0) -> void:
	var z:=_flat(toward).normalized()
	if z.length_squared()<.5:z=forward.cross(Vector3.UP).normalized()
	var basis:=Basis(Vector3.UP.cross(z).normalized(),Vector3.UP,z)
	var low:=.3
	if bracket<0.0:batch.box("concrete",base-Vector3.UP*.35,Vector3(.6,1.3,.6),Color.WHITE,basis)
	else:
		low=-.06
		var across:=basis.x*.17
		for side in [-1.0,1.0]:
			var outer: Vector3=base-z*.25+across*side-Vector3.UP*.2
			batch.beam("ohe_steel",outer,outer+z*(bracket+.25),.08,Color.WHITE,.22)
			batch.beam("ohe_steel",base+across*side-Vector3.UP*.28,base+across*side+z*bracket-Vector3.UP*1.0,.08,Color.WHITE,.1)
	var tall:=height-low
	var mid:=base+Vector3.UP*(low+tall*.5)
	if tall>2.0 and preload("res://game/track_wear.gd").on():
		# Track wear (docs/track-wear.md): the galvanising has gone to rust-brown over the
		# foot, where rain splashes off the ballast and the cess, and dull grey above it.
		var foot:=.45+.45*fposmod(base.x*.37+base.z*.91,1.0)
		var sections:=[[low,foot,Color(.95,.62,.42)],[low+foot,.45,Color(.86,.80,.74)],[low+.45+foot,tall-foot-.45,Color.WHITE]]
		for part: Array in sections:
			var centre:=base+Vector3.UP*(float(part[0])+float(part[1])*.5)
			for side in [-1,1]:batch.box("ohe_steel",centre+z*side*.1,Vector3(.2,part[1],.02),part[2],basis)
			batch.box("ohe_steel",centre,Vector3(.012,part[1],.2),part[2],basis)
	else:
		for side in [-1,1]:batch.box("ohe_steel",mid+z*side*.1,Vector3(.2,tall,.02),Color.WHITE,basis)
		batch.box("ohe_steel",mid,Vector3(.012,tall,.2),Color.WHITE,basis)
	batch.box("ohe_steel",base+Vector3.UP*(low+.03),Vector3(.32,.06,.32) if bracket<0.0 else Vector3(.5,.05,.42),Color.WHITE,basis)
	batch.box("ohe_steel",base+Vector3.UP*(height+.02),Vector3(.24,.04,.24),Color.WHITE,basis)

## Hexagonal tube without end caps.
static func _tube(batch,kind: String,a: Vector3,b: Vector3,radius: float) -> void:
	var axis:=b-a
	if axis.length_squared()<.000001:return
	var n:=axis.normalized()
	var side:=n.cross(Vector3.UP) if absf(n.y)<.95 else n.cross(Vector3.RIGHT)
	side=side.normalized()
	var other:=n.cross(side)
	var ring:=[]
	for i in 6:
		var angle:=TAU*i/6.0
		ring.append((side*cos(angle)+other*sin(angle))*radius)
	for i in 6:
		var p: Vector3=ring[i];var q: Vector3=ring[(i+1)%6]
		batch.quad(kind,a+p,b+p,b+q,a+q,((p+q)*.5).normalized())

## A short round disc (insulator shed, pulley, weight) about an axis.
static func _disc(batch,kind: String,centre: Vector3,axis: Vector3,radius: float,thickness: float,sides: int=8,color: Color=Color.WHITE) -> void:
	var n:=axis.normalized()
	var side:=n.cross(Vector3.UP) if absf(n.y)<.95 else n.cross(Vector3.RIGHT)
	side=side.normalized()
	var other:=n.cross(side)
	var top:=centre+n*thickness*.5;var bottom:=centre-n*thickness*.5
	var ring:=[]
	for i in sides:
		var angle:=TAU*i/float(sides)
		ring.append((side*cos(angle)+other*sin(angle))*radius)
	for i in sides:
		var p: Vector3=ring[i];var q: Vector3=ring[(i+1)%sides]
		batch.quad(kind,bottom+p,top+p,top+q,bottom+q,((p+q)*.5).normalized(),color)
		batch.triangle(kind,top,top+p,top+q,n,color)
		batch.triangle(kind,bottom,bottom+q,bottom+p,-n,color)
