extends RefCounted
## What a driver must see from the cab, as lines of sight that nothing planted may rise into (docs/track-edges.md):
## each signal, speed board, whistle board, gradient and kilometre post and the gates of each level crossing, from the
## driver's eye all along the line before it. The targets are collected once (prepare, main thread, before the tile
## builders start) and only read after; a tile works out the lines that pass over it (lines, builder threads).
const CELL := 512.0
const BIN := 32.0
const STEP := 24.0           # m between the places of the eye
const EYE := 4.0             # the lowest driver's eye over the track's reference (3.5 m over the rail's top)
const UNDER := .4            # m under a line that stay free
## How far back each is looked for (m), its lowest part that is read over the track (m), half its width (m).
const KINDS := {"signal":[520.0,2.9,.75],"speed_board":[320.0,1.6,.65],"whistle_board":[260.0,1.6,.6],"gradient_post":[130.0,.8,.5],"km_post":[130.0,.7,.4],"gate":[380.0,.9,.8]}
static var _targets := {}    # CELL square -> [{kind, at: Vector2, y, way: Vector2 (the train's, nought: both), back, half}]
static var _reach := 0.0
static var _tracks := {}     # TRACK square -> [[a, b]]: every running track, loops and crossovers too, in pieces of STEP
const TRACK := 256.0

static func clear() -> void:_targets={};_reach=0.0;_tracks={}

static func add(kind: String,at: Vector3,way: Vector2) -> void:
	var k: Array=KINDS[kind];var p:=Vector2(at.x,at.z)
	var key:=Vector2i(floori(p.x/CELL),floori(p.y/CELL))
	if not _targets.has(key):_targets[key]=[]
	_targets[key].append({kind=kind,at=p,y=at.y+float(k[1]),way=way.normalized(),back=float(k[0]),half=float(k[2])})
	_reach=maxf(_reach,float(k[0]))

## `places`: each signal's siting (signal_post_place.gd), where it is known already; else both sides of its road are kept.
static func prepare(world: RailWorld,places: Dictionary,boards: Array,lineside: Array) -> void:
	clear()
	# (The land's own list of rails, geo.segments, leaves out some loops and crossovers: from there too the driver looks.)
	for eid: String in world.graph.edges:
		if "_DEPOT_" in eid and not eid.ends_with("_LEAD"):continue # (a depot's lead runs beside the line and over its crossings)
		var long: float=world.graph.edges[eid].length;var n:=maxi(1,ceili(long/STEP));var a: Vector3=world.graph.position(eid,0.0)
		for i in n:
			var b: Vector3=world.graph.position(eid,long*(i+1)/n);var m:=(a+b)*.5
			var key:=Vector2i(floori(m.x/TRACK),floori(m.z/TRACK))
			if not _tracks.has(key):_tracks[key]=[]
			_tracks[key].append([a,b]);a=b
	for sid: String in world.signals:
		var sig: Dictionary=world.signals[sid]
		if "_DEPOT_" in str(sig.edge):continue
		var f:=world.graph.tangent(sig.edge,sig.s,sig.get("dir",1));var p:=world.graph.position(sig.edge,sig.s)
		var left:=Vector3.UP.cross(f).normalized()
		for lateral: float in ([places[sid].head.x] if places.has(sid) else [2.9,-2.9]):add("signal",p+left*lateral,Vector2(f.x,f.z))
	for board: Dictionary in boards:
		add("speed_board",Vector3(board.point.x,board.rail_y,board.point.z),Vector2(board.forward.x,board.forward.z))
	for item: Dictionary in lineside:
		if item.item=="level_crossing":
			var out: float=float(item.span)*.5+3.6
			for side: float in [-1.0,0.0,1.0]:
				add("gate",Vector3(item.point.x+item.road.x*side*out,item.rail_y,item.point.z+item.road.y*side*out),Vector2.ZERO)
		elif KINDS.has(item.item):
			var way:=Vector2.ZERO if item.item!="whistle_board" else Vector2(item.forward.x,item.forward.z) # (the posts read both ways)
			add(item.item,Vector3(item.point.x,item.rail_y,item.point.z),way)

## The lines of sight over an area (absolute metres), in BIN squares: {Vector2i: [[eye, target, eye y, target y, half, wider at the eye]]}.
## The eye is on every track that lies before the target: also the next line's, which costs little and is safe.
## Of `kinds` only, where any are named.
static func lines(geo,area: Rect2,kinds:=[]) -> Dictionary:
	var bins:={}
	var wide:=area.grow(_reach)
	for x in range(floori(wide.position.x/CELL),floori(wide.end.x/CELL)+1):
		for z in range(floori(wide.position.y/CELL),floori(wide.end.y/CELL)+1):
			for target: Dictionary in _targets.get(Vector2i(x,z),[]):
				if (kinds.is_empty() or target.kind in kinds) and area.grow(target.back).has_point(target.at):_fan(bins,geo,area,target)
	return bins

static func _fan(bins: Dictionary,geo,area: Rect2,target: Dictionary) -> void:
	var at: Vector2=target.at;var back: float=target.back;var seen:={}
	for x in range(floori((at.x-back)/TRACK),floori((at.x+back)/TRACK)+1):
		for z in range(floori((at.y-back)/TRACK),floori((at.y+back)/TRACK)+1):
			if not _tracks.is_empty():
				for piece: Array in _tracks.get(Vector2i(x,z),[]):_from(bins,area,target,piece[0],piece[1])
				continue
			for index in geo.rail_bins.get(Vector2i(x,z),[]):
				if seen.has(index):continue
				seen[index]=true
				var seg: Dictionary=geo.segments[index]
				if not seg.has("yard") and not seg.get("depot",false):_from(bins,area,target,seg.a,seg.b)

## The lines from a piece of track.
static func _from(bins: Dictionary,area: Rect2,target: Dictionary,a: Vector3,b: Vector3) -> void:
	var at: Vector2=target.at
	var long:=Vector2(a.x-b.x,a.z-b.z).length()
	var n:=maxi(1,ceili(long/STEP-.01))
	for i in n:
		var e:=a.lerp(b,(i+.5)/n);var eye:=Vector2(e.x,e.z);var to:=at-eye
		var away:=to.length()
		if away>float(target.back) or away<10.0 or (target.way!=Vector2.ZERO and to.dot(target.way)<away*.25):continue
		# (On a curve the eye moves sideways between two of its places: as much wider is the line at its foot.)
		var sweep:=absf(Vector2(b.x-a.x,b.z-a.z).cross(to))/maxf(long*away,.01)*long/n*.5
		_keep(bins,area,[eye,at,e.y+EYE,target.y,target.half,sweep])

static func _keep(bins: Dictionary,area: Rect2,line: Array) -> void:
	var a: Vector2=line[0];var b: Vector2=line[1]
	var n:=maxi(1,ceili(a.distance_to(b)/(BIN*.5)));var last:=Vector2i(1<<30,0)
	for i in n+1:
		var p:=a.lerp(b,float(i)/n)
		if not area.grow(BIN).has_point(p):continue
		var key:=Vector2i(floori(p.x/BIN),floori(p.y/BIN))
		if key==last:continue
		last=key
		if not bins.has(key):bins[key]=[]
		bins[key].append(line)

## Whether something at `p` (absolute), `radius` wide each way, whose top is at height `top`, stands in one of them.
static func blocks(bins: Dictionary,p: Vector2,radius: float,top: float) -> bool:
	var home:=Vector2i(floori(p.x/BIN),floori(p.y/BIN))
	for x in range(home.x-1,home.x+2):
		for z in range(home.y-1,home.y+2):
			for line: Array in bins.get(Vector2i(x,z),[]):
				var a: Vector2=line[0];var d: Vector2=line[1]-a
				var t:=(p-a).dot(d)/d.length_squared()
				if t<=0.0:continue
				var over:=(t-1.0)*d.length()-radius # (behind the board nothing is in the way)
				if over>0.0:continue
				t=minf(t,1.0)
				var room:=radius+float(line[4])+float(line[5])*(1.0-t)
				if absf((p-a).cross(d))/d.length()>=room and p.distance_to(line[1])>=room:continue
				if top>lerpf(line[2],line[3],t)-UNDER:return true
	return false

## Whether one of the targets stands within `reach` of a place.
static func near(p: Vector2,reach: float) -> bool:
	for x in range(floori((p.x-reach)/CELL),floori((p.x+reach)/CELL)+1):
		for z in range(floori((p.y-reach)/CELL),floori((p.y+reach)/CELL)+1):
			for target: Dictionary in _targets.get(Vector2i(x,z),[]):
				if p.distance_to(target.at)<reach:return true
	return false
