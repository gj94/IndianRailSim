extends RefCounted
## Manned level crossings at the crossings the map records (data/terrain/level_crossings.json,
## tools/maps/build_level_crossings.gd), built as Indian Railways builds them:
## - the road over the railway at rail level: precast RCC panels between and outside the
##   running rails of each track (laid along that track, so they cross a skewed road at its
##   angle), a check rail inside each running rail with the dark 65 mm flangeway between,
##   asphalt between the tracks, the deck ending parallel to the rails, and asphalt ramps
##   down to the road on the ground each side;
## - on each side of the railway a red-and-white lifting barrier with its counterweight and
##   red target disc, twin red road lamps on the post that flash while the barriers are
##   down, then (going away from the line) a STOP line, a steel height gauge (4.67 m, the
##   line is electrified), a speed breaker, rumble strips and the "guarded level crossing"
##   warning sign;
## - the gatekeeper's lodge by one corner (plastered walls, tiled roof, verandah, LC number
##   board) with a lamp post that lights the crossing at night.
## The barriers come down while a train is near and go up once it has passed; road traffic
## (game/geographic_road_traffic.gd) stops for them from the warning (crossing_state()).
## Render only: nothing here changes how trains run.
## (data/terrain/level_crossings.json with the roads as they are drawn: build_level_crossings.gd --course)
const Words := preload("res://game/label_words.gd")
const PATH := "res://assets/models/scenery/level-crossings.json"
const WITHOUT_LOOPS := "res://data/terrain/level_crossings_without_loops.json"
const Batch := preload("res://game/geographic_mesh.gd")
const Dressing := preload("res://game/crossing_dressing.gd")
const CLEAR := 4.2           # barrier this far beyond the outermost track centre (map span only)
## fit(): every post and the closed boom keep this far from any track centre (the
## loading gauge's half width, 1.6 m, and room to stand), and no track lies beyond them.
const GATE_CLEAR := 3.2
const FIT_REACH := 45.0      # search this far along the road for a clear gate line
const FIT_STEP := .25
const PIVOT_HEIGHT := 1.05
const OPEN := deg_to_rad(82.0)
const NEAR := 700.0          # a train approaching within this distance closes the gates
const SPEED := deg_to_rad(9.0)   # radians each refresh (about ten a second)
## Deck top over the assembly origin: rail top (graph height + .5) less 3 cm, and the
## assembly stands .2 below the graph height (lineside_furniture_view.gd).
const DECK_TOP := .67
## Across one track, metres from its centre line (1676 mm gauge: gauge faces at .838,
## rail heads to .910; the rails are the track's own): RCC panel to the check rail, the
## check rail, the flangeway (65 mm) and the rail, then the outer panel.
const CHECK_INNER := .70
const CHECK_OUTER := .773
const RAIL_OUTER := .925
const PANEL_OUTER := 1.95
const PANEL_LENGTH := 1.5
const CHECK_TOP := .69       # 1 cm under the rail top: nothing rises into the wheels' path
const GROOVE := .60          # flangeway floor
const MARGIN := 1.2          # asphalt beyond the outer panels before the ramp
const HEIGHT_GAUGE := 4.67   # clear height under the gauge's bar (electrified line)
## Approach furniture, metres beyond the barrier, away from the railway.
const STOP_LINE := 1.4
const GAUGE_AT := 9.0
const BREAKER_AT := 15.0
const RUMBLE_AT := 20.0
const SIGN_AT := 27.0

## The sites file; TRAIN_GAME_LEVEL_CROSSINGS (a res:// path) stands in for it, for
## before/after pictures with tools/look.gd without touching the shared file.
## The railway without the mapped loops has a file of its own: its gates, decks and heights are
## fitted to other tracks (as they were up to R130).
static func sites_path() -> String:
	var other:=OS.get_environment("TRAIN_GAME_LEVEL_CROSSINGS")
	if other!="":return other
	return PATH if preload("res://sim/layouts/kerala_coast.gd").mapped_loops else WITHOUT_LOOPS

## Gate sites as lineside jobs. Called on the main thread before the builders start
## (lineside_furniture_view.gd), so it also makes the materials the builders share.
## `world`: the railway they are for (its lines decide which further lines' gates are built;
## without it, the switches as they are now).
static func jobs(world = null) -> Array:
	prepare()
	var out:=[]
	var path:=sites_path()
	if not FileAccess.file_exists(path):return out
	var number:=0
	# Not the gates of a further line switched off (the file is written with every line on).
	var built:=[]
	if world!=null:built=world.scenery.get("lines",[]).map(func(l):return str(l.id))
	var off: Dictionary=preload("res://sim/layouts/kerala_coast.gd").slots_switched_off(built)
	for row: Dictionary in preload("res://game/scenery_tables.gd").gates(path):
		number+=1
		var s: float=float(row.km)*1000.0
		if s>=380000.0 and off.has(floori((s+20000.0)/400000.0)):continue
		out.append({id=str(row.id),kind="lineside",item="level_crossing",point=Vector3(row.point[0],row.point[1],row.point[2]),
			road=Vector2(row.road[0],row.road[1]),track=Vector2(row.track[0],row.track[1]),span=float(row.span),number=int(row.get("number",number)),
			width=float(row.width),lodge=row.get("lodge",[]),forward=Vector3(row.road[0],0,row.road[1]),rail_y=float(row.point[1]),rails=row.get("rails",[]),approaches=row.get("approaches",[]),
			highway=str(row.get("highway",""))})
		# Gate lines fitted to the tracks by fit_row() when the file was written.
		if row.has("gates"):
			out[-1].gates=(row.gates as Array).map(func(g):return {z=float(g[0]),x=float(g[1]),swing=float(g[2])})
			out[-1].deck=row.deck
		var n:=0
		for board: Dictionary in row.get("boards",[]):
			out.append({id="%s:wl%d" % [row.id,n],kind="lineside",item="whistle_board",point=Vector3(board.point[0],board.point[1],board.point[2]),
				forward=Vector3(board.forward[0],0,board.forward[1]),rail_y=float(board.point[1])})
			n+=1
	return out

## The W/L board ("whistle, level crossing ahead"): black letters on yellow, facing the
## driver, on a post beside the line.
static func build_whistle_board(assembly: Node3D, batch) -> void:
	batch.box("black",Vector3(0,1.1,0),Vector3(.09,2.2,.09))
	# The assembly's -Z runs with the traffic; the driver approaches from +Z.
	batch.box("black",Vector3(0,2.45,.045),Vector3(.66,.66,.02))
	batch.box("lc_yellow",Vector3(0,2.45,.06),Vector3(.62,.62,.03))
	var label:=Label3D.new()
	Words.put(label,&"text","W/L");Words.put(label,&"font_size",72);Words.put(label,&"pixel_size",.0052)
	Words.put(label,&"modulate",Color("121212"));Words.put(label,&"outline_size",0);Words.put(label,&"double_sided",false);Words.put(label,&"shaded",true)
	label.position=Vector3(0,2.45,.08)
	label.visibility_range_end=320
	assembly.add_child(label)

## Fits the gates to the tracks really there, not only those the map tool saw when it
## measured `span` (it misses tracks the mapped road stops short of, and measures along a
## skewed road, where a barrier at span/2 + CLEAR swings its boom over the rails).
## `clearance`: game/scenery_clearance.gd over the whole railway. Adds to the job:
## `gates` (gate_spots' places), `deck` ([from, to] along the road), `rails` (track_crossings)
## and moves `lodge` clear of the tracks if it stood on them.
static func fit(job: Dictionary, clearance) -> void:
	var basis:=Basis.looking_at(job.forward,Vector3.UP)
	var origin: Vector3=job.point
	var at:=func(x: float,z: float)->Vector3:return origin+basis*Vector3(x,0,z)
	var half: float=float(job.width)*.5+.7
	# A track crosses the road at z (either edge or the middle within 1.2 m of a centre line).
	var crossed:=func(z: float)->bool:
		for x in [-half+.7,0.0,half-.7]:
			if not clearance.clear_point(at.call(x,z),1.2):return true
		return false
	var gates:=[]
	var extent:=[INF,-INF]
	for side in [-1.0,1.0]:
		var found:=-1.0
		var d:=1.0
		while d<=FIT_REACH:
			var z: float=side*d
			var clear:=true
			# The post with its housing, the receiving post, and the closed boom between.
			for i in 13:
				var x: float=lerpf(-half-.25,half+.25,i/12.0)
				if not clearance.clear_point(at.call(x,z),GATE_CLEAR):clear=false;break
			if clear:
				# No track further out along the road: the gate must close the road off from all of them.
				var beyond:=d+.5
				while beyond<=d+14.0:
					if crossed.call(side*beyond):clear=false;break
					beyond+=.5
			if clear:found=d;break
			d+=FIT_STEP
		if found<0.0:found=float(job.span)*.5+CLEAR   # nothing clear nearby: as the map measured
		gates.append({z=side*found,x=side*half,swing=-side})
		var z:=0.0
		while z<found:
			if crossed.call(side*z):extent[0]=minf(extent[0],side*z);extent[1]=maxf(extent[1],side*z)
			z+=.5
	var lo: float=minf(float(job.span)*-.5,extent[0] if extent[0]<INF else 0.0)
	var hi: float=maxf(float(job.span)*.5,extent[1] if extent[1]>-INF else 0.0)
	job.gates=gates
	job.deck=[maxf(lo-2.2,gates[0].z+.6),minf(hi+2.2,gates[1].z-.6)]
	job.rails=track_crossings(job,clearance,maxf(absf(gates[0].z),absf(gates[1].z)))
	if (job.get("lodge",[]) as Array).size()>=2:
		# The lodge (with its verandah, roof and lamp post) stands off the road's edge and
		# clear of every track: moved away from the railway along the road until it is.
		var lodge: Vector2=Vector2(job.lodge[0],job.lodge[1])
		var across:=signf(lodge.x) if not is_zero_approx(lodge.x) else 1.0
		lodge.x=across*maxf(absf(lodge.x),float(job.width)*.5+LODGE_OFF_ROAD)
		var along:=signf(lodge.y) if not is_zero_approx(lodge.y) else 1.0
		var g: Dictionary=gates[1 if along>0 else 0]
		lodge.y=along*maxf(absf(lodge.y),absf(float(g.z))+1.0)
		var steps:=0
		while not clearance.clear_point(at.call(lodge.x,lodge.y),LODGE_CLEAR) and steps<80:
			lodge.y+=along*.5;steps+=1
		job.lodge=[lodge.x,lodge.y]
## The lodge's centre keeps this far from every track centre (3.2 m clear of its corners),
## and this far from the road's centre line (its verandah 1 m off the road's edge).
const LODGE_CLEAR := 6.2
const LODGE_OFF_ROAD := 3.55

## Where each track's centre line crosses the road's centre line within `reach` of the
## site, and which way it runs, in the crossing's frame (-Z along the road, +X across):
## [[z, x, z], ...] (position, then the track's direction with x >= 0), nearest -Z first.
static func track_crossings(job: Dictionary, clearance, reach: float) -> Array:
	var basis:=Basis.looking_at(job.forward,Vector3.UP)
	var origin: Vector3=job.point
	var a3:=origin+basis*Vector3(0,0,-reach);var b3:=origin+basis*Vector3(0,0,reach)
	var a:=Vector2(a3.x,a3.z);var b:=Vector2(b3.x,b3.z)
	var inverse:=basis.inverse()
	var out:=[]
	for index in clearance.candidates(Rect2(a,Vector2.ZERO).expand(b).grow(1.0)):
		var s: Array=clearance.segment(index)
		var hit=Geometry2D.segment_intersects_segment(a,b,s[0],s[1])
		if hit==null:continue
		var local:=inverse*(Vector3(hit.x,origin.y,hit.y)-origin)
		var along: Vector2=(s[1]-s[0]).normalized()
		var d:=inverse*Vector3(along.x,0,along.y)
		if d.x<0:d=-d
		if out.any(func(r):return absf(float(r[0])-local.z)<.5):continue
		out.append([local.z,d.x,d.z])
	out.sort_custom(func(p,q):return p[0]<q[0])
	return out

## fit() for a row of the data file, written back into it (tools/maps/build_level_crossings.gd):
## gates [[z, x, swing], ...], deck [from, to], rails [[z, x, z], ...], lodge.
static func fit_row(row: Dictionary, clearance) -> void:
	var job:={point=Vector3(row.point[0],row.point[1],row.point[2]),forward=Vector3(row.road[0],0,row.road[1]),
		width=float(row.width),span=float(row.span),lodge=row.get("lodge",[])}
	fit(job,clearance)
	row.gates=job.gates.map(func(g):return [snappedf(g.z,.01),snappedf(g.x,.01),g.swing])
	row.deck=[snappedf(job.deck[0],.01),snappedf(job.deck[1],.01)]
	row.rails=job.rails.map(func(r):return [snappedf(r[0],.01),snappedf(r[1],.0001),snappedf(r[2],.0001)])
	if not (job.lodge as Array).is_empty():row.lodge=[snappedf(job.lodge[0],.01),snappedf(job.lodge[1],.01)]

## Places along the road (local -Z) and across it (local +X) for one gate.
static func gate_spots(job: Dictionary) -> Array:
	if job.has("gates"):return job.gates
	var reach: float=float(job.span)*.5+CLEAR
	var half: float=float(job.width)*.5+.7
	# Diagonally opposite posts, as at most Indian gates: each barrier on its traffic's left.
	return [{z=-reach,x=-half,swing=1.0},{z=reach,x=half,swing=-1.0}]

## The road surface over and beside the railway in the crossing's frame: where it is,
## how high (from the ground under it, `ground`: local x, z -> local height), and the
## absolute plan coordinates its asphalt and panels are textured in.
class Deck:
	var corner:=Vector2.ZERO     # absolute plan position of the local origin
	var ex:=Vector2.RIGHT        # local +X in absolute plan
	var ez:=Vector2.DOWN         # local +Z in absolute plan
	var ground: Callable
	var cache:={}
	var grooves:=[]              # the flangeway beds (local plan), for the water in them
	var half:=3.0                # across the road, to the deck's edges
	var road:=2.25               # the road's own half width
	var tracks:=[]               # [{p, a, n}] local plan (x, z): a point, along, across
	var p0:=Vector2.ZERO
	var a0:=Vector2.RIGHT
	var n0:=Vector2.DOWN
	var lo:=-3.0                 # deck edges, across track 0 from p0 (u)
	var hi:=3.0
	var ramps:={}                # side (+1: +Z) -> {length, edge}
	var finish:="concrete"       # "concrete" panels or "brick" pavers (game/crossing_dressing.gd)
	var paths:={}                # side -> [Vector2] the road's centre line outwards (local plan), from the map
	var profiles:={}             # side -> [float] the ground's height (local) at each of those points

	## Height of the ground under the road at q, from the profile the map tool sampled along
	## the road (ground_at() costs about 50 µs a call on the main thread); the live ground
	## where the file has none.
	func road_ground(q: Vector2) -> float:
		var side:=1 if q.y>=0.0 else -1
		var heights: Array=profiles.get(side,[])
		if heights.is_empty():return ground_y(q)
		var path: Array=paths[side]
		var best:=INF;var value:=0.0
		var last: Vector2=path[0];var last_h: float=heights[0]
		if q.distance_squared_to(last)<best:best=q.distance_squared_to(last);value=last_h
		for i in range(1,path.size()):
			var p: Vector2=path[i];var h: float=heights[i]
			var d:=p-last;var t:=clampf((q-last).dot(d)/maxf(.0001,d.length_squared()),0.0,1.0)
			var e:=q.distance_squared_to(last+d*t)
			if e<best:best=e;value=lerpf(last_h,h,t)
			last=p;last_h=h
		# Nearer the deck than the first sample: hold its height.
		return value

	## Where an item `distance` along the road from the crossing's middle stands, square to
	## the road there: {at, across, outwards (local plan; _at() places by them), turn (its basis:
	## +X across, +Z outwards for side +1), side}; {} past the end of the mapped road.
	func frame(side: int,distance: float) -> Dictionary:
		var path: Array=paths.get(side,[])
		var at:=Vector2(0,side*distance);var t:=Vector2(0,side)
		if paths.has(side):
			var travelled:=0.0;var last:=Vector2.ZERO;var found:=false
			for p: Vector2 in path:
				var step:=last.distance_to(p)
				if step>.001 and travelled+step>=distance:
					t=(p-last)/step;at=last+t*(distance-travelled);found=true;break
				travelled+=step;last=p
			if not found:return {}
		var across:=Vector2(t.y,-t.x)*side
		var outwards:=t
		var turn:=Basis(Vector3(across.x,0,across.y),Vector3.UP,Vector3(outwards.x,0,outwards.y)*side)
		return {at=at,across=across,outwards=outwards,turn=turn,side=side}

	## Whether the road leaves the straight before the foot of this ramp: such a ramp is laid along it.
	func bends(side: int) -> bool:
		if not ramps[side].has("bent"):
			var foot:=frame(side,absf(on(0,float(ramps[side].edge)).y)+float(ramps[side].length))
			ramps[side].bent=not foot.is_empty() and absf(foot.at.x)>.3
		return ramps[side].bent
	## The point of a ramp at x across the road, at `part` (0..1) of its length from the deck's edge to its foot.
	func ramp_at(side: int,x: float,part: float) -> Vector2:
		var ramp: Dictionary=ramps[side]
		if not bends(side):return on(x,float(ramp.edge)+side*float(ramp.length)*n0.y*part)
		var start:=on(0,float(ramp.edge)).y
		var here:=frame(side,absf(start)+float(ramp.length)*part)
		# (the deck's edge lies with the rails: that slant is gone at the foot)
		return here.at+here.across*x+(on(x,float(ramp.edge))-Vector2(x,start))*(1.0-part)
	## How far q lies from the middle of the road over the crossing: on the deck from its axis, beyond it from the road.
	func off_road(q: Vector2) -> float:
		var u:=(q-p0).dot(n0);var side:=1 if u>hi else (-1 if u<lo else 0)
		if side==0 or not bends(side):return absf(q.x)
		var best:=INF;var last:=Vector2(0,on(0,float(ramps[side].edge)).y)
		for p: Vector2 in paths[side]:
			if absf(p.y)<absf(last.y) and last.x==0.0:continue
			best=minf(best,Geometry2D.get_closest_point_to_segment(q,last,p).distance_to(q));last=p
		return minf(best,q.distance_to(last))
	## Metres along the road from the deck's edge to the place on it nearest to q.
	func beyond_edge(side: int,q: Vector2) -> float:
		var best:=INF;var value:=0.0;var travelled:=0.0;var last:=Vector2.ZERO
		for p: Vector2 in paths[side]:
			var step:=p-last;var long:=step.length()
			if long<.001:continue
			var t:=clampf((q-last).dot(step)/(long*long),0.0,1.0)
			var e:=q.distance_squared_to(last+step*t)
			if e<best:best=e;value=travelled+long*t
			travelled+=long;last=p
		return value-absf(on(0,float(ramps[side].edge)).y)

	## The point on the road edge line x at u across the track frame (p, a, n).
	func on(x: float,u: float) -> Vector2:
		var s:=(x-p0.x-n0.x*u)/a0.x
		return p0+a0*s+n0*u
	func at(p: Vector2,a: Vector2,n: Vector2,s: float,u: float) -> Vector2:
		return p+a*s+n*u
	func uv(q: Vector2) -> Vector2:
		return corner+ex*q.x+ez*q.y
	func ground_y(q: Vector2) -> float:
		var key:=Vector2i(roundi(q.x*2),roundi(q.y*2))
		if cache.has(key):return cache[key]
		var y: float=float(ground.call(q.x,q.y)) if ground.is_valid() else -.4
		cache[key]=y
		return y
	## Height of the road surface at q (local plan).
	func surface(q: Vector2) -> float:
		var u:=(q-p0).dot(n0)
		if u>=lo and u<=hi:return DECK_TOP
		var side:=1 if u>hi else -1
		var ramp: Dictionary=ramps[side]
		var beyond: float=(u-hi if side>0 else lo-u)/n0.y
		if bends(side):beyond=maxf(0.0,beyond_edge(side,q))
		var g:=road_ground(q)+.07
		if beyond>=float(ramp.length):return g
		var foot:=road_ground(ramp_at(side,q.x if not bends(side) else 0.0,1.0))+.08
		return maxf(lerpf(DECK_TOP,foot,smoothstep(0.0,1.0,beyond/float(ramp.length))),g+.01)
	## A flat polygon (local plan) at height y, textured in absolute metres.
	func flat(batch,kind: String,polygon: PackedVector2Array,y: float,colour: Color=Color.WHITE,scale: float=1.0,road_uv: bool=false) -> void:
		var indices:=Geometry2D.triangulate_polygon(polygon)
		for i in range(0,indices.size(),3):
			var v:=[polygon[indices[i]],polygon[indices[i+1]],polygon[indices[i+2]]]
			var uvs:=v.map(func(q):return uv(q)/scale)
			batch.triangle(kind,Vector3(v[0].x,y,v[0].y),Vector3(v[1].x,y,v[1].y),Vector3(v[2].x,y,v[2].y),Vector3.UP,colour,uvs,[Vector2(.5,0),Vector2(.5,0),Vector2(.5,0)] if road_uv else [])
	## A triangle of 3D points, textured in absolute metres.
	func tri(batch,kind: String,a: Vector3,b: Vector3,c: Vector3,colour: Color=Color.WHITE,scale: float=1.0,road_uv: bool=false) -> void:
		var normal:=(b-a).cross(c-a).normalized()
		if normal.y<0:normal=-normal
		var uvs:=[a,b,c].map(func(p):return uv(Vector2(p.x,p.z))/scale)
		batch.triangle(kind,a,b,c,normal,colour,uvs,[Vector2(.5,0),Vector2(.5,0),Vector2(.5,0)] if road_uv else [])
	## A vertical skirt from the edge a-b down to the ground under it.
	func skirt(batch,kind: String,a: Vector3,b: Vector3,outward: Vector3) -> void:
		var ga:=minf(a.y-.05,road_ground(Vector2(a.x,a.z))-.15);var gb:=minf(b.y-.05,road_ground(Vector2(b.x,b.z))-.15)
		batch.quad(kind,a,b,Vector3(b.x,gb,b.z),Vector3(a.x,ga,a.z),outward)

## Builds the crossing into `assembly` (its basis faces along the road). `ground` (optional):
## local x, z -> local height of the ground there. Returns the barrier pivots, to be swung
## by refresh(); the road lamps and the lamp post's light are left in the assembly's
## metadata ("lamps", "lights") for refresh() too. Nodes with a "batch" meta still need
## that batch finished into them (lineside_furniture_view.gd), and the "later" pieces are
## built by finish_later().
static func build(assembly: Node3D, batch, job: Dictionary, ground: Callable=Callable()) -> Array:
	var width: float=float(job.width)
	var deck:=_deck(job,ground)
	_lay_deck(batch,deck)
	_groove_water(assembly,deck)
	var pivots:=[]
	var later:=[]
	var lamps:=[Node3D.new(),Node3D.new()]
	for i in 2:
		lamps[i].name="RoadLamps%d" % i;lamps[i].set_meta("batch",Batch.new());assembly.add_child(lamps[i])
	for spot: Dictionary in gate_spots(job):
		var side:=signf(float(spot.z)) if not is_zero_approx(float(spot.z)) else 1.0
		# Everything of the gate stands on the far side of its fitted line from the tracks.
		var z: float=float(spot.z)+side*.15
		var road_y:=deck.surface(Vector2(0,z))
		var post:=Vector3(spot.x,deck.surface(Vector2(spot.x,z)),z)
		# Post on its plinth, the winch housing, the twin red road lamps on a black
		# backboard facing the traffic coming up to this barrier.
		var foot:=minf(post.y,deck.ground_y(Vector2(post.x,post.z)))-.3
		batch.box("concrete",Vector3(post.x,(foot+post.y+.02)*.5,post.z),Vector3(.44,post.y+.02-foot,.44))
		var base:=Vector3(post.x,road_y,post.z)
		batch.box("lc_white",Vector3(post.x,(post.y+road_y+1.2)*.5,post.z),Vector3(.22,road_y+1.2-post.y,.22))
		for y in [.25,.75]:batch.box("black",base+Vector3(0,y,0),Vector3(.23,.12,.23))
		batch.box("lc_shade",base+Vector3(-signf(spot.x)*.28,.75,0),Vector3(.32,.45,.28))
		batch.box("lc_shade",base+Vector3(0,PIVOT_HEIGHT,0),Vector3(.3,.2,.3))
		batch.box("lc_shade",base+Vector3(0,1.75,0),Vector3(.08,1.3,.08))
		var board:=base+Vector3(0,2.25,side*.06)
		batch.box("black",board,Vector3(.78,.36,.03))
		batch.box("lc_white",board-Vector3(0,0,side*.006),Vector3(.84,.42,.02))
		for k in 2:
			var lamp:=board+Vector3((k-.5)*.4,0,side*.03)
			_disc(lamps[k].get_meta("batch"),"lc_lamp",lamp,.085,side,.03)
			batch.box("black",lamp+Vector3(0,.1,side*.07),Vector3(.2,.02,.14))
		# A receiving post where the boom rests, across the road.
		var rest:=Vector3(-spot.x,deck.surface(Vector2(-spot.x,z)),z)
		batch.box("lc_white",rest+Vector3(0,.42,0),Vector3(.16,.98,.16))
		batch.box("lc_red",rest+Vector3(0,.9,0),Vector3(.22,.08,.22))
		# The boom: its own node, pivoting at the post; red and white bands, the red
		# target disc at its middle facing both ways, the counterweight behind the pivot.
		var pivot:=Node3D.new()
		pivot.position=base+Vector3(0,PIVOT_HEIGHT,0)
		pivot.rotation.z=OPEN*spot.swing
		pivot.set_meta("open",OPEN*spot.swing)
		assembly.add_child(pivot)
		var length:=width+1.4
		var boom:=Batch.new()
		var bands:=maxi(4,roundi(length/.9))
		var paint:=Dressing.boom_paint(job)
		for i in bands:
			var x0:=length*i/bands;var x1:=length*(i+1)/bands
			boom.box(paint.a if i%2==0 else paint.b,Vector3((x0+x1)*.5*spot.swing,0,0),Vector3(x1-x0,.11,.09),paint.ca if i%2==0 else paint.cb)
		for face in [-1.0,1.0]:
			_disc(boom,"lc_white",Vector3(length*.5*spot.swing,0,face*.05),.2,face,.01)
			_disc(boom,"lc_disc",Vector3(length*.5*spot.swing,0,face*.058),.16,face,.01)
		boom.box("lc_shade",Vector3(-spot.swing*.35,0,0),Vector3(.7,.08,.08))
		if Dressing.enabled():
			# A cast counterweight box on the short arm, as heavy as it looks.
			boom.box("lc_shade",Vector3(-spot.swing*.72,-.04,0),Vector3(.5,.42,.3))
			boom.box("black",Vector3(-spot.swing*.72,.19,0),Vector3(.52,.04,.32))
			Dressing.skirt(pivot,length,spot.swing,paint.skirt)
		else:boom.box("concrete",Vector3(-spot.swing*.62,0,0),Vector3(.34,.3,.24))
		pivot.set_meta("batch",boom)
		pivots.append(pivot)
		later.append(func(b):_approach(assembly,b,deck,z,side))
		if Dressing.enabled():
			var post_at:=post
			later.append(func(b):
				Dressing.winch(b,deck,post_at,side)
				Dressing.stop_look(assembly,b,deck,deck.frame(int(side),absf(z)+5.5),side))
	assembly.set_meta("lamps",lamps)
	later.append(func(b):_lodge(assembly,b,deck,job))
	if Dressing.enabled():
		var avoid:=[]
		if Dressing.busy(job) and (job.get("lodge",[]) as Array).size()>=2:
			avoid.append(Rect2(Vector2(float(job.lodge[0]),float(job.lodge[1]))-Vector2(2.6,2.3),Vector2(5.2,4.6)))
		later.append(func(b):Dressing.fences(b,deck,gate_spots(job),str(job.get("id","")),avoid))
	# The road furniture and the lodge follow a refresh or two later, a piece at a time
	# (finish_later()), so a crossing streaming in costs the frame only its deck and gates.
	assembly.set_meta("later",later)
	return pivots

## Rain standing in the flangeways (docs/wet-weather.md "Roads"): a sheet under the panels that
## game/shaders/crossing_water.gdshader raises with the water at the crossing (hidden when dry).
static var _groove_material: ShaderMaterial
static var _prepare_lock:=Mutex.new()
static func _groove_water(assembly: Node3D,deck: Deck) -> void:
	if deck.grooves.is_empty():return
	prepare()   # made already by jobs() on the main thread; this only reads it under the lock
	var water:=Batch.new()
	var drawn:=0
	for part: PackedVector2Array in deck.grooves:
		var area:=0.0
		for i in part.size():area+=part[i].cross(part[(i+1)%part.size()])
		if absf(area)<.0001 or Geometry2D.triangulate_polygon(part).is_empty():continue
		deck.flat(water,"groove_water",part,GROOVE-.015);drawn+=1
	# (No groove drawn: no mesh, no node. An empty one logged a surface error.)
	if drawn==0 or not water.surfaces.has("groove_water"):return
	water.finish(assembly,{groove_water=_groove_material},"LevelCrossingWater")
	for child in assembly.get_children():
		if child is GeometryInstance3D and child.name.begins_with("LevelCrossingWater"):
			child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;child.visibility_range_end=250

## A flat disc of `radius` facing `facing` (+1: +Z) at `centre`, `depth` thick.
static func _disc(batch,kind: String,centre: Vector3,radius: float,facing: float,depth: float) -> void:
	var front:=centre+Vector3(0,0,facing*depth*.5)
	var sides:=8
	for i in sides:
		var a:=TAU*i/sides;var b:=TAU*(i+1)/sides
		var p:=front+Vector3(cos(a)*radius,sin(a)*radius,0);var q:=front+Vector3(cos(b)*radius,sin(b)*radius,0)
		batch.triangle(kind,front,p,q,Vector3(0,0,facing))
		batch.quad(kind,p,q,q-Vector3(0,0,facing*depth),p-Vector3(0,0,facing*depth),Vector3(cos((a+b)*.5),sin((a+b)*.5),0))

## The deck's frame: the tracks it crosses (fit()'s rails, or one square across the middle
## for an old file), its edges parallel to the first track, and the ramps each side.
static func _deck(job: Dictionary,ground: Callable) -> Deck:
	var deck:=Deck.new()
	var forward: Vector3=job.get("forward",Vector3.FORWARD)
	var basis:=Basis.looking_at(forward,Vector3.UP)
	var point: Vector3=job.get("point",Vector3.ZERO)
	deck.corner=Vector2(point.x,point.z);deck.ex=Vector2(basis.x.x,basis.x.z);deck.ez=Vector2(basis.z.x,basis.z.z)
	deck.ground=ground
	deck.road=float(job.width)*.5;deck.half=deck.road+.35
	deck.finish=Dressing.finish(job)
	var rails: Array=job.get("rails",[])
	if rails.is_empty():
		var t: Vector2=job.get("track",Vector2.ZERO)
		var d:=basis.inverse()*Vector3(t.x,0,t.y)
		if d.length_squared()<.01 or absf(d.x)<.3:d=Vector3(1,0,0)
		var middle: Array=job.get("deck",[0.0,0.0])
		rails=[[(float(middle[0])+float(middle[1]))*.5,absf(d.x),d.z*signf(d.x)]]
	for r in rails:
		var a:=Vector2(float(r[1]),float(r[2])).normalized()
		if a.x<.3:continue    # a track along the road (a siding's end): no panels for it
		deck.tracks.append({p=Vector2(0,float(r[0])),a=a,n=Vector2(-a.y,a.x)})
	if deck.tracks.is_empty():deck.tracks.append({p=Vector2.ZERO,a=Vector2.RIGHT,n=Vector2(0,1)})
	deck.p0=deck.tracks[0].p;deck.a0=deck.tracks[0].a;deck.n0=deck.tracks[0].n
	var approaches: Array=job.get("approaches",[])
	if approaches.size()==2:
		for i in 2:
			var side:=-1 if i==0 else 1
			var path:=[];var heights:=[]
			for p in approaches[i]:
				path.append(Vector2(float(p[0]),float(p[1])))
				if p.size()>=3:heights.append(float(p[2]))
			deck.paths[side]=path   # empty: the map has no road this side
			if heights.size()==path.size() and not path.is_empty():deck.profiles[side]=heights
	var lo:=INF;var hi:=-INF
	for t: Dictionary in deck.tracks:
		var u: float=(t.p-deck.p0).dot(deck.n0)
		lo=minf(lo,u);hi=maxf(hi,u)
	deck.lo=lo-PANEL_OUTER-MARGIN;deck.hi=hi+PANEL_OUTER+MARGIN
	# Each ramp is as long as its fall needs (1 in 10, 3 to 14 m).
	for side in [-1,1]:
		var edge: float=deck.hi if side>0 else deck.lo
		var estimate:=deck.road_ground(deck.on(0,edge+side*8.0*deck.n0.y))+.08
		deck.ramps[side]={edge=edge,length=clampf(absf(DECK_TOP-estimate)*10.0,3.0,14.0)}
	return deck

## Panels, check rails and flangeways over each track, asphalt between, ramps either side.
static func _lay_deck(batch,deck: Deck) -> void:
	var h:=deck.half
	var band:=PackedVector2Array([Vector2(-h,-400),Vector2(h,-400),Vector2(h,400),Vector2(-h,400)])
	var zones:=[]
	var number:=0
	for t: Dictionary in deck.tracks:
		var p: Vector2=t.p;var a: Vector2=t.a;var n: Vector2=t.n
		var strip:=func(u0: float,u1: float,s0: float=-200.0,s1: float=200.0)->PackedVector2Array:
			return PackedVector2Array([deck.at(p,a,n,s0,u0),deck.at(p,a,n,s1,u0),deck.at(p,a,n,s1,u1),deck.at(p,a,n,s0,u1)])
		zones.append(strip.call(-PANEL_OUTER,PANEL_OUTER))
		# The dark bed under the panels shows in the flangeways and at the panel joints.
		for part in Geometry2D.intersect_polygons(strip.call(-PANEL_OUTER,PANEL_OUTER),band):
			deck.flat(batch,"lc_groove",part,GROOVE);deck.grooves.append(part)
		# How far along the track the road reaches.
		var s_lo:=INF;var s_hi:=-INF
		for x in [-h,h]:
			for u in [-PANEL_OUTER,PANEL_OUTER]:
				var s: float=(x-p.x-n.x*u)/a.x
				s_lo=minf(s_lo,s);s_hi=maxf(s_hi,s)
		var brick:=deck.finish=="brick"
		# Paver blocks (frame 27): 0.5 m along the track, two or three rows across each band.
		var length:=.5 if brick else PANEL_LENGTH
		var gap:=.02 if brick else .012
		for range_u in [[-CHECK_INNER,CHECK_INNER],[RAIL_OUTER,PANEL_OUTER],[-PANEL_OUTER,-RAIL_OUTER]]:
			var rows:=1
			if brick:rows=3 if range_u[0]<0 and range_u[1]>0 else 2
			for row in rows:
				var u0: float=lerpf(range_u[0],range_u[1],float(row)/rows);var u1: float=lerpf(range_u[0],range_u[1],float(row+1)/rows)
				if brick and row>0:u0+=gap*.5
				if brick and row<rows-1:u1-=gap*.5
				# Stretcher bond: each row starts half a block on.
				var s:=floorf(s_lo/length)*length-(length*.5 if row%2==1 else 0.0)
				while s<s_hi:
					number+=1
					var tone:=.9+.12*fposmod(sin(number*12.9898)*43758.5453,1.0)
					var colour:=Dressing.paver_tone(number) if brick else Color(tone,tone,tone)
					for part in Geometry2D.intersect_polygons(strip.call(u0,u1,s+gap,s+length-gap),band):
						deck.flat(batch,"lc_panel",part,DECK_TOP,colour,2.0)
					s+=length
		# A worn, tar-filled line where the road's asphalt meets the deck's outer edges.
		if Dressing.enabled():
			for sign in [-1.0,1.0]:
				for part in Geometry2D.intersect_polygons(strip.call(sign*PANEL_OUTER-.05,sign*PANEL_OUTER+.07),band):
					deck.flat(batch,"lc_groove",part,DECK_TOP+.004,Color(.75,.75,.75))
		# Check rails (their flangeway face too), and the panels' faces down into the flangeways.
		for sign in [-1.0,1.0]:
			for part in Geometry2D.intersect_polygons(strip.call(sign*CHECK_INNER,sign*CHECK_OUTER),band):deck.flat(batch,"lc_steel",part,CHECK_TOP)
			for face in [[CHECK_OUTER,CHECK_TOP,"lc_steel"],[RAIL_OUTER,DECK_TOP,"lc_panel"]]:
				var s0: float=(-h-p.x-n.x*sign*float(face[0]))/a.x;var s1: float=(h-p.x-n.x*sign*float(face[0]))/a.x
				var q0:=deck.at(p,a,n,s0,sign*float(face[0]));var q1:=deck.at(p,a,n,s1,sign*float(face[0]))
				var outward: Vector3=Vector3(n.x,0,n.y)*sign*(1.0 if face[2]=="lc_steel" else -1.0)
				batch.quad(face[2],Vector3(q0.x,float(face[1]),q0.y),Vector3(q1.x,float(face[1]),q1.y),Vector3(q1.x,GROOVE,q1.y),Vector3(q0.x,GROOVE,q0.y),outward)
	# Asphalt over the rest of the deck: between the tracks and out to its edges.
	var fill:=[PackedVector2Array([deck.on(-h,deck.lo),deck.on(h,deck.lo),deck.on(h,deck.hi),deck.on(-h,deck.hi)])]
	for zone in zones:
		var next:=[]
		for part in fill:
			for piece in Geometry2D.clip_polygons(part,zone):
				if not Geometry2D.is_polygon_clockwise(piece):next.append(piece)
		fill=next
	for part in fill:deck.flat(batch,"lc_asphalt",part,DECK_TOP,Color.WHITE,1.0,true)
	# The deck's sides down to the ground, and a ramp each way down to the road.
	for x in [-h,h]:
		var steps:=4
		for i in steps:
			var q0:=deck.on(x,lerpf(deck.lo,deck.hi,float(i)/steps));var q1:=deck.on(x,lerpf(deck.lo,deck.hi,float(i+1)/steps))
			deck.skirt(batch,"concrete",Vector3(q0.x,DECK_TOP,q0.y),Vector3(q1.x,DECK_TOP,q1.y),Vector3(signf(x),0,0))
	for side in [-1,1]:
		var rows:=6;var columns:=[-h,0.0,h]
		var grid:=[]
		for i in rows+1:
			var row:=[]
			for x in columns:
				var q:=deck.ramp_at(side,x,float(i)/rows)
				row.append(Vector3(q.x,DECK_TOP if i==0 else deck.surface(q)+(.01 if i==rows else 0.0),q.y))
			grid.append(row)
		for i in rows:
			for j in columns.size()-1:
				var a: Vector3=grid[i][j];var b: Vector3=grid[i][j+1];var c: Vector3=grid[i+1][j+1];var d: Vector3=grid[i+1][j]
				deck.tri(batch,"lc_asphalt",a,b,c,Color.WHITE,1.0,true);deck.tri(batch,"lc_asphalt",a,c,d,Color.WHITE,1.0,true)
			for j in [0,columns.size()-1]:
				deck.skirt(batch,"concrete",grid[i][j],grid[i+1][j],Vector3(signf(columns[j]),0,0))

## Road furniture on one approach (`side`: +1 the +Z side), beyond its barrier at `gate`,
## each piece square to the road where it stands (the map's road may bend away).
static func _approach(assembly: Node3D,batch,deck: Deck,gate: float,side: float) -> void:
	var r:=deck.road;var h:=deck.half
	var start:=absf(gate)
	var s:=int(side)
	# STOP line across the approaching lane, and STOP painted before it. Traffic coming up to
	# this barrier keeps left: its lane is at -side across (x) in the item's frame.
	var item:=deck.frame(s,start+STOP_LINE)
	var lane:=Vector2(-r,0) if side>0 else Vector2(0,r)
	if not item.is_empty():
		_paint(batch,item,_level(deck,item,r),r,lane.x,lane.y,-.15,.15,Color(.93,.92,.86))
	item=deck.frame(s,start+STOP_LINE+2.4)
	if not item.is_empty():
		var word:=Label3D.new()
		Words.put(word,&"text","STOP");Words.put(word,&"font_size",64);Words.put(word,&"pixel_size",clampf(r*.0042,.006,.012))
		Words.put(word,&"modulate",Color(.9,.89,.82));Words.put(word,&"outline_size",0);Words.put(word,&"shaded",true);Words.put(word,&"double_sided",false)
		var mid_lane:=(lane.x+lane.y)*.5
		var at: Vector2=_at(item,mid_lane,0.0)
		word.position=Vector3(at.x,_height(_level(deck,item,r),r,mid_lane)+.03,at.y)
		word.basis=(item.turn as Basis)*Basis.from_euler(Vector3(-PI*.5,0.0 if side>0 else PI,0))*Basis.from_scale(Vector3(1,2.4,1))
		word.visibility_range_end=140
		assembly.add_child(word)
	# Height gauge: a steel portal over the road, its bar 4.67 m clear, red and white bands.
	item=deck.frame(s,start+GAUGE_AT)
	if not item.is_empty():
		var level:=_level(deck,item,r)
		var bar:=maxf(level.x,maxf(level.y,level.z))+HEIGHT_GAUGE
		var turn: Basis=item.turn
		for x in [-h-.45,h+.45]:
			var at: Vector2=_at(item,x,0.0)
			var foot:=deck.ground_y(at)-.2
			var top:=bar+.36
			batch.box("lc_yellow",Vector3(at.x,(foot+top)*.5,at.y),Vector3(.2,top-foot,.2),Color.WHITE,turn)
			var y:=foot+.5
			while y<top-.4:
				batch.box("black",Vector3(at.x,y+.2,at.y),Vector3(.21,.4,.21),Color.WHITE,turn);y+=.8
		var span:=(h+.55)*2.0;var bands:=maxi(6,roundi(span/.6))
		for i in bands:
			var x0:=-h-.55+span*i/bands;var x1:=-h-.55+span*(i+1)/bands
			var at: Vector2=_at(item,(x0+x1)*.5,0.0)
			batch.box("lc_red" if i%2==0 else "lc_white",Vector3(at.x,bar+.18,at.y),Vector3(x1-x0,.32,.14),Color.WHITE,turn)
	# Speed breaker: a low hump painted in black and white stripes.
	item=deck.frame(s,start+BREAKER_AT)
	if not item.is_empty():
		var level:=_level(deck,item,r)
		var profile:=[[-1.6,0.0],[-.8,.06],[0.0,.09],[.8,.06],[1.6,0.0]]
		var stripes:=maxi(4,roundi(r*2.0/.6))
		for i in stripes:
			var x0:=-r+r*2.0*i/stripes;var x1:=-r+r*2.0*(i+1)/stripes
			var colour:=Color(.86,.84,.76) if i%2==0 else Color(.09,.09,.09)
			for k in profile.size()-1:
				var za:=float(profile[k][0]);var zb:=float(profile[k+1][0])
				var ya:=float(profile[k][1])+.012;var yb:=float(profile[k+1][1])+.012
				batch.quad("lc_paint",_point(item,level,r,x0,za,ya),_point(item,level,r,x1,za,ya),_point(item,level,r,x1,zb,yb),_point(item,level,r,x0,zb,yb),Vector3.UP,colour)
	# Rumble strips: three raised white bars.
	for k in 3:
		item=deck.frame(s,start+RUMBLE_AT+k*.8)
		if item.is_empty():break
		_paint(batch,item,_level(deck,item,r),r,-r,r,-.12,.12,Color(.86,.85,.8),.025)
	# "Guarded level crossing" sign on the traffic's left: a red-bordered triangle with a gate.
	item=deck.frame(s,start+SIGN_AT)
	if item.is_empty():return
	var turn: Basis=item.turn
	var at: Vector2=_at(item,-side*(r+1.3),0.0)
	var foot:=deck.ground_y(at)
	batch.box("lc_shade",Vector3(at.x,foot+1.15,at.y),Vector3(.07,2.3,.07),Color.WHITE,turn)
	var out: Vector3=turn*Vector3(0,0,side)     # towards the traffic it warns
	var across: Vector3=turn*Vector3(1,0,0)
	var centre:=Vector3(at.x,foot+2.55,at.y)+out*.05
	for layer in [[.55,"lc_red",0.0],[.4,"lc_white",.01]]:
		var size: float=layer[0];var c: Vector3=centre+out*float(layer[2])
		var top:=c+Vector3(0,size,0);var left:=c-across*size*.866-Vector3(0,size*.5,0);var right:=c+across*size*.866-Vector3(0,size*.5,0)
		batch.triangle(layer[1],top,left,right,out)
		batch.triangle(layer[1],top,right,left,-out)
	for x in [-.13,0.0,.13]:batch.box("black",centre+across*x+out*.02-Vector3(0,.02,0),Vector3(.035,.2,.01),Color.WHITE,turn)
	batch.box("black",centre+out*.02+Vector3(0,.04,0),Vector3(.34,.04,.01),Color.WHITE,turn)

## A painted (or raised by `raise`) strip across x0..x1, a0..a1 outwards, on the road.
static func _paint(batch,item: Dictionary,level: Vector3,r: float,x0: float,x1: float,a0: float,a1: float,colour: Color,raise: float=0.0) -> void:
	var lift:=.02+raise
	batch.quad("lc_paint",_point(item,level,r,x0,a0,lift),_point(item,level,r,x1,a0,lift),_point(item,level,r,x1,a1,lift),_point(item,level,r,x0,a1,lift),Vector3.UP,colour)
	if raise>0:
		for a in [a0,a1]:
			var out: Vector3=(item.turn as Basis)*Vector3(0,0,signf(a-(a0+a1)*.5)*float(item.side))
			batch.quad("lc_paint",_point(item,level,r,x0,a,lift),_point(item,level,r,x1,a,lift),_point(item,level,r,x1,a,-.02),_point(item,level,r,x0,a,-.02),out,colour)

## The point x across and `along` outwards from an item's centre (local plan).
static func _at(item: Dictionary,x: float,along: float) -> Vector2:
	return (item.at as Vector2)+(item.across as Vector2)*x+(item.outwards as Vector2)*along

## The road's height across an item (its left edge, middle and right edge), from the deck.
static func _level(deck: Deck,item: Dictionary,r: float) -> Vector3:
	return Vector3(deck.surface(_at(item,-r,0.0)),deck.surface(_at(item,0.0,0.0)),deck.surface(_at(item,r,0.0)))

## Height at x across the road between the three levels of _level().
static func _height(level: Vector3,r: float,x: float) -> float:
	var t:=clampf(x/r,-1.0,1.0)
	return lerpf(level.y,level.x,-t) if t<0 else lerpf(level.y,level.z,t)

## A point x across and `along` outwards from an item's centre, `raise` over the road.
static func _point(item: Dictionary,level: Vector3,r: float,x: float,along: float,raise: float) -> Vector3:
	var at: Vector2=_at(item,x,along)
	return Vector3(at.x,_height(level,r,x)+raise,at.y)

## The gatekeeper's lodge by a corner clear of the tracks (found by the map tool): a small
## Kerala lodge with plastered walls, a tiled gable roof over a verandah that faces the
## road, door, windows (one watching the line), its LC number board and porch lamp; and the
## lamp post that lights the crossing.
static func _lodge(assembly: Node3D,batch,deck: Deck,job: Dictionary) -> void:
	var at: Vector2
	if (job.get("lodge",[]) as Array).size()>=2:at=Vector2(job.lodge[0],job.lodge[1])
	else:
		var spots: Array=gate_spots(job)
		at=Vector2(-float(spots[0].x)-signf(float(spots[0].x))*2.6,float(spots[0].z)-6.0)
	var across:=signf(at.x) if not is_zero_approx(at.x) else 1.0   # away from the road
	var along:=signf(at.y) if not is_zero_approx(at.y) else 1.0    # away from the tracks
	if not Dressing.busy(job):
		# A quiet gate (game/crossing_dressing.gd): no lodge, only the crossing's lamp posts.
		_lamp_posts(assembly,batch,deck,job,at,across,along)
		return
	var y:=deck.ground_y(at)
	var front:=at.x-across*1.2           # the body's road face
	var back:=at.x+across*1.2
	var length:=3.0
	# Plinth, walls, verandah floor and pillars.
	batch.box("concrete",Vector3(at.x-across*.5,y+.05,at.y),Vector3(3.5,.5,length+.3))
	batch.box("lc_lodge",Vector3(at.x,y+1.5,at.y),Vector3(2.4,2.4,length))
	var porch:=front-across*1.0
	for z in [-length*.5+.15,length*.5-.15]:batch.box("lc_white",Vector3(porch+across*.1,y+1.55,at.y+z),Vector3(.18,2.5,.18))
	# Door and window to the road, a window watching the line, the LC board over the door.
	batch.box("lc_wood",Vector3(front-across*.02,y+1.3,at.y+along*.55),Vector3(.06,2.0,.85))
	batch.box("lc_glow",Vector3(front-across*.02,y+1.65,at.y-along*.75),Vector3(.06,.75,.8))
	batch.box("lc_wood",Vector3(front-across*.03,y+1.65,at.y-along*.75),Vector3(.04,.85,.08))
	batch.box("lc_glow",Vector3(at.x,y+1.65,at.y-along*(length*.5+.02)),Vector3(.9,.75,.06))
	batch.box("lc_wood",Vector3(at.x,y+1.65,at.y-along*(length*.5+.03)),Vector3(.08,.85,.04))
	batch.box("lc_yellow",Vector3(front-across*.03,y+2.48,at.y),Vector3(.04,.36,1.3))
	var board:=Label3D.new()
	Words.put(board,&"text","L.C. No. %d" % int(job.get("number",0)));Words.put(board,&"font_size",48);Words.put(board,&"pixel_size",.0042)
	Words.put(board,&"modulate",Color("141414"));Words.put(board,&"outline_size",0);Words.put(board,&"shaded",true);Words.put(board,&"double_sided",false)
	board.position=Vector3(front-across*.06,y+2.48,at.y);board.rotation.y=-across*PI*.5
	board.visibility_range_end=90
	assembly.add_child(board)
	# The roof: tiled gable over body and verandah, ridge along the road, eaves overhanging.
	var eave:=y+2.75;var ridge:=y+3.55
	var x_front:=porch-across*.25;var x_back:=back+across*.35
	var mid:=(x_front+x_back)*.5
	var z0:=at.y-length*.5-.35;var z1:=at.y+length*.5+.35
	for pair in [[x_front,mid],[x_back,mid]]:
		var a:=Vector3(pair[0],eave,z0);var b:=Vector3(pair[0],eave,z1);var c:=Vector3(pair[1],ridge,z1);var d:=Vector3(pair[1],ridge,z0)
		var normal:=(b-a).cross(d-a).normalized()
		if normal.y<0:normal=-normal
		batch.quad("lc_roof",a,b,c,d,normal,Color.WHITE,[Vector2(a.z,0),Vector2(b.z,0),Vector2(c.z,1.3),Vector2(d.z,1.3)])
		batch.quad("lc_wood",a-Vector3(0,.04,0),b-Vector3(0,.04,0),c-Vector3(0,.04,0),d-Vector3(0,.04,0),-normal)
	for z in [at.y-length*.5,at.y+length*.5]:
		var out:=signf(z-at.y)
		batch.triangle("lc_lodge",Vector3(front,eave,z),Vector3(back,eave,z),Vector3(mid,ridge-.08,z),Vector3(0,0,out))
		batch.box("lc_lodge",Vector3(at.x,eave-.1,z),Vector3(2.4,.22,.02))
	batch.box("lc_glow",Vector3(porch+across*.5,eave-.15,at.y),Vector3(.12,.1,.3))
	_lamp_posts(assembly,batch,deck,job,at,across,along)

## Lamp posts at the road's edge, one beyond the lodge's corner and one diagonally opposite
## beyond the other barrier, each with its arm and lamp over the road.
static func _lamp_posts(assembly: Node3D,batch,deck: Deck,job: Dictionary,at: Vector2,across: float,along: float) -> void:
	var spots: Array=gate_spots(job)
	var other: float=absf(float(spots[0 if along>0 else 1].z))
	var posts:=[Vector2(across*(deck.half+.55),at.y+along*2.4),Vector2(-across*(deck.half+.55),-along*(other+3.5))]
	if Dressing.enabled():
		# Off the mapped road where it bends or widens past the gates (game/crossing_dressing.gd).
		posts=[Dressing.off_road(deck,posts[0],Vector2(across,0),deck.road+.6),Dressing.off_road(deck,posts[1],Vector2(-across,0),deck.road+.6)]
	var lights:=[_lamp_post(assembly,batch,deck,posts[0],across),
		_lamp_post(assembly,batch,deck,posts[1],-across)]
	assembly.set_meta("light",lights[0]);assembly.set_meta("lights",lights)

## A lamp post at `post` (local plan) on the road's edge, its arm reaching over the road
## (`across`: the side it stands, away from the road). Returns its light.
static func _lamp_post(assembly: Node3D,batch,deck: Deck,post: Vector2,across: float) -> OmniLight3D:
	var base:=deck.ground_y(post)
	var top:=base+6.2
	batch.box("concrete",Vector3(post.x,base+.25,post.y),Vector3(.3,.5,.3))
	batch.box("lc_shade",Vector3(post.x,(base+top)*.5,post.y),Vector3(.12,top-base,.12))
	batch.box("lc_shade",Vector3(post.x-across*.7,top-.1,post.y),Vector3(1.5,.07,.07))
	var head:=Vector3(post.x-across*1.35,top-.22,post.y)
	batch.box("lc_shade",head+Vector3(0,.06,0),Vector3(.55,.08,.26))
	batch.box("lc_glow",head,Vector3(.48,.04,.2))
	var light:=OmniLight3D.new()
	light.name="CrossingLamp";light.position=head-Vector3(0,.4,0)
	light.light_color=Color(1.0,.9,.74);light.omni_range=20.0;light.omni_attenuation=1.2
	light.shadow_enabled=false;light.light_energy=0.0;light.visible=false
	light.distance_fade_enabled=true;light.distance_fade_begin=220.0;light.distance_fade_length=60.0
	assembly.add_child(light)
	return light

## A crossing's state for its road (crossing_state()): STATE_OPEN, STATE_WARNING (a train is coming:
## the road lamps flash and the gateman stops the road before the barriers come down,
## so traffic already on the crossing clears it), STATE_CLOSED (barriers coming down or down).
const STATE_OPEN := 0
const STATE_WARNING := 1
const STATE_CLOSED := 2
## The warning starts this many seconds of the train's running before NEAR (at least
## WARN_MIN metres before it).
const WARN_SECONDS := 10.0
const WARN_MIN := 120.0
const HOLD_SECONDS := 6.0

## The active trains' heads as the crossings read them: [{head, heading, length, speed,
## moving}] (plan, absolute). Kept for game/geographic_road_traffic.gd, which asks between
## refreshes (last_trains, read at last_trains_msec). Read only: never changes a train.
static var last_trains:=[]
static var last_trains_msec:=-1000000
static func trains_of(world: RailWorld) -> Array:
	var trains:=[]
	for t: Train in world.trains.values():
		if t.lifecycle!="active" or t.path.is_empty():continue
		var head: Vector3=world.graph.position(t.path[0].edge,t.head_s)
		var heading: Vector3=world.graph.tangent(t.path[0].edge,t.head_s,t.path[0].dir)
		trains.append({head=Vector2(head.x,head.z),heading=Vector2(heading.x,heading.z).normalized(),length=t.length,speed=t.speed,moving=t.speed>.3})
	last_trains=trains;last_trains_msec=Time.get_ticks_msec()
	return trains

## STATE_OPEN, STATE_WARNING or STATE_CLOSED for a crossing at `point` (absolute plan) whose track runs along
## `track`, from trains_of().
static func crossing_state(point: Vector2, track: Vector2, trains: Array) -> int:
	var result:=STATE_OPEN
	for t: Dictionary in trains:
		var to: Vector2=point-(t.head as Vector2)
		var warn: float=maxf(WARN_MIN,float(t.get("speed",0.0))*WARN_SECONDS)
		if to.length()>NEAR+warn+float(t.length):continue
		# On this railway: running along the crossing's track, not a line nearby.
		if absf(t.heading.dot(track))<.8:continue
		if absf(t.heading.x*to.y-t.heading.y*to.x)>25.0:continue
		var ahead: float=t.heading.dot(to)
		if (ahead>0 and ahead<NEAR and t.moving) or (ahead<=0 and -ahead<t.length+15.0):return STATE_CLOSED
		if ahead>0 and ahead<NEAR+warn and t.moving:result=STATE_WARNING
	return result

## Swings each loaded crossing's barriers towards closed while a train is near, flashes
## its road lamps from the warning until they are up again, and lights its lamp post at
## night. `crossings`: id -> {pivots, point (absolute), track (Vector2), lamps, lights};
## each entry also gets `state` (crossing_state()) and `down` (0 barriers up .. 1 down).
static func refresh(crossings: Dictionary, world: RailWorld) -> void:
	if crossings.is_empty():return
	var trains:=trains_of(world)
	var night: float=_night(world)
	var phase:=int(Time.get_ticks_msec()/500)%2
	for id: String in crossings.keys():
		var entry: Dictionary=crossings[id]
		if entry.pivots.is_empty() or not is_instance_valid(entry.pivots[0]):crossings.erase(id);continue
		var state:=crossing_state(entry.point,entry.track,trains)
		var closed:=state==STATE_CLOSED
		entry.state=state
		# A road vehicle still between the barriers (game/geographic_road_traffic.gd sets
		# held_until, railway clock) keeps them up until it is off the crossing, for HOLD_SECONDS at most.
		if not closed:entry.erase("closing_since")
		elif float(entry.get("held_until",-1.0))>world.time:
			if not entry.has("closing_since"):entry.closing_since=world.time
			if world.time-float(entry.closing_since)<HOLD_SECONDS:closed=false
		if not (entry.get("later",[]) as Array).is_empty():finish_later(entry)
		var down:=0.0
		# First sight of a crossing (just built or taken from a builder): the barriers stand
		# where the trains put them, not swinging there from open.
		var first:=not entry.has("down")
		for pivot: Node3D in entry.pivots:
			var open: float=float(pivot.get_meta("open"))
			var target: float=0.0 if closed else open
			pivot.rotation.z=target if first else move_toward(pivot.rotation.z,target,SPEED)
			Dressing.follow(pivot)
			if not is_zero_approx(open):down=maxf(down,1.0-pivot.rotation.z/open)
		entry.down=down
		# The twin road lamps flash alternately from the warning until the barriers are up.
		var lamps: Array=entry.get("lamps",[])
		for k in lamps.size():
			var lamp=lamps[k]
			if not is_instance_valid(lamp):continue
			var on:=1.0 if (state!=STATE_OPEN or down>.02) and k==phase else 0.0
			if float(lamp.get_meta("on",-1.0))!=on:
				lamp.set_meta("on",on);lamp.set_instance_shader_parameter("lamp_on",on)
		for light in entry.get("lights",[entry.get("light")]):
			if light!=null and is_instance_valid(light):
				light.visible=night>.05
				light.light_energy=4.0*night

## Builds the next of a crossing's deferred pieces (build()'s "later") into its own mesh
## under the assembly: `entry` needs assembly, later and materials (the lineside's).
static func finish_later(entry: Dictionary) -> void:
	var assembly=entry.get("assembly")
	if assembly==null or not is_instance_valid(assembly) or not entry.has("materials"):entry.later=[];return
	var batch:=Batch.new()
	(entry.later.pop_front() as Callable).call(batch)
	var holder:=Node3D.new();holder.name="Furniture"
	assembly.add_child(holder)
	batch.finish(holder,entry.materials,"LevelCrossing")
	for child in holder.get_children():
		if child is GeometryInstance3D:
			child.visibility_range_end=700
			# Small props (game/crossing_dressing.gd: fences, winches, boards) cast no shadow.
			if batch.has_meta("no_shadow") and not child is Label3D:child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	entry.lights=assembly.get_meta("lights",entry.get("lights",[]))

## --- Built on a builder thread (lcbuild, 10 Dec 2026) -----------------------------------
## A crossing cost the main thread 21-28 ms as it streamed in (V011, .local/night/perf), most
## of it ~300 terrain samples (geo.ground_at, ~50 µs each) under its ramps and furniture, the
## rest GDScript mesh building. It is now built whole by one of the world's builders on that
## builder's own map data (game/geographic_world.gd _worker), deferred pieces included, and
## put in the world by the staged activation like any tile; the main thread only registers
## it (arrive()). TRAIN_GAME_LC_MAIN_THREAD=1 builds it on the main thread as before (to
## measure against). Thread rules (docs/thread-audit.md): the builder writes only to the
## nodes and dictionaries it made; every material it uses exists before the builders start
## (prepare(), from jobs()); the label font is made under its own lock.
static func off_thread(job: Dictionary) -> bool:
	return job.get("item","")=="level_crossing" and OS.get_environment("TRAIN_GAME_LC_MAIN_THREAD")!="1"

## Materials, the skirt's box template and the label font, made once on the main thread
## before any builder asks (jobs() calls it); later calls only read them.
static func prepare() -> void:
	_prepare_lock.lock()
	if _groove_material==null:
		var m:=ShaderMaterial.new();m.shader=preload("res://game/shaders/crossing_water.gdshader")
		_groove_material=m
	_prepare_lock.unlock()
	Dressing.skirt_material()
	Dressing._box_template()
	preload("res://game/geographic_railway_chunk.gd").label_font()

## A builder thread: the whole crossing (lineside_furniture_view.gd build()) and then every
## deferred piece (finish_later()), so nothing of it is left for the main thread to build.
## `lineside`: the world's lineside view (its materials are only read); `data`: this
## builder's own map data (its terrain samples are its own).
static func build_on_worker(lineside, job: Dictionary, data) -> Dictionary:
	var result: Dictionary=lineside.build(job,data)
	if result.has("crossing"):
		var entry: Dictionary=result.crossing
		while not (entry.get("later",[]) as Array).is_empty():finish_later(entry)
		entry.built_off_thread=true
	return result

## Main thread, when a builder's crossing is taken: the barriers, lamps and lamp posts set
## to the trains now (no swing from open while hidden), before it is first drawn.
static func arrive(entry: Dictionary, world: RailWorld) -> void:
	if world==null:return
	refresh({arriving=entry},world)

## How dark it is (0 day, 1 night) at the railway's clock, as the lighting has it
## (sim/daylight.gd, game/day_night.gd), worked out once a second.
static var _night_value:=0.0
static var _night_read:=-1000000
static func _night(world: RailWorld) -> float:
	var now:=Time.get_ticks_msec()
	if now-_night_read>1000:
		_night_read=now
		_night_value=clampf(float(preload("res://sim/daylight.gd").sample(world.clock_seconds()).get("night",0.0)),0.0,1.0)
		# Under a storm dark enough for lamps (game/day_night.gd lamp_level), the crossing's lamps too.
		_night_value=maxf(_night_value,clampf(preload("res://game/train_night_lights.gd")._night,0.0,1.0))
	return _night_value
