extends RefCounted
## Road bridges, flyovers and their ramps as they are built in India (docs/road-bridges.md):
## a deck wider than its road, with footpaths, kerbs and concrete barriers, deep girders under it, piers with cap beams that
## stand along the TRACK where a bridge crosses at an angle, abutments, and ramps between walls of concrete panels.
## What stands where comes from assets/open_trackside/works/road_bridges.json (tools/maps/road_bridges.py), the heights from
## the road profiles. Drawn piece by piece from geographic_road_surface.gd _bridge() into the tile's own batch. Render only.
const PATH := "res://assets/open_trackside/works/road_bridges.json"
const Support := preload("res://game/geographic_road_support.gd")
const Over := preload("res://game/crossing_dressing_over.gd")
enum Kind { DECK, RAMP }
enum Style { CONCRETE, STEEL, TRUSS, SLAB }
enum Stand { TWIN, HAMMER, WALL, ABUTMENT, TRESTLE }
const CONCRETE := "bridge_concrete"
const LAMP_LIGHT := "bridge_lamp_light"
const SLAB := .30        # deck slab, its underside under the road surface
const FASCIA := .42      # the slab's edge beam
const BARRIER := 1.05    # top of the concrete barrier over the road
const BARRIER_FOOT := .45
const PATH_UP := .20     # footpath over the road
const BEARING := .24     # room for bearings between cap beam and girders
const PANEL := 1.5       # facing panels of a ramp's walls
const STEEP := .2        # a foot way steeper than this has stairs
const TONES := [Color(.93,.91,.86),Color(.84,.83,.79),Color(.76,.75,.70),Color(.88,.85,.78)]
const PAINTS := [Color(.40,.46,.48),Color(.33,.38,.36),Color(.46,.22,.16),Color(.52,.54,.53)]

static func lamp_light() -> ShaderMaterial:
	var made:=ShaderMaterial.new()
	made.shader=load("res://game/shaders/bridge_lamp_light.gdshader")
	return made

## Made on the main thread with the world's other materials (geographic_world.gd).
static func material(albedo: Texture2D,normal: Texture2D) -> ShaderMaterial:
	var made:=ShaderMaterial.new()
	made.shader=load("res://game/shaders/bridge_concrete.gdshader")
	made.set_shader_parameter("albedo_tex",albedo)
	made.set_shader_parameter("normal_tex",normal)
	return made

static var _lock := Mutex.new()
static var _ways := {}
static var _tiles := {}
static var _arches := {}
static var _feet := {}
static var _near := {}
static var _read := false

static func _load() -> void:
	_lock.lock()
	if not _read:
		if FileAccess.file_exists(PATH):
			var data=JSON.parse_string(FileAccess.get_file_as_string(PATH))
			if data is Dictionary:
				var more: Dictionary=preload("res://game/scenery_tables.gd").more(PATH)
				# (A way or a tile that both files have, where the lines meet, is that railway's.)
				for kind: String in ["ways","supports","arches","foot","near"]:
					if more.has(kind):data.get_or_add(kind,{}).merge(more[kind],true)
				var ways:={}
				for way: String in data.ways:
					var runs:=[]
					for run: Array in data.ways[way]:
						var points:=PackedFloat64Array(run[4])
						var bounds:=Rect2(Vector2(points[0],points[1]),Vector2.ZERO)
						for i in range(4,points.size(),4):bounds=bounds.expand(Vector2(points[i],points[i+1]))
						runs.append({kind=int(run[0]),style=int(run[1]),depth=float(run[2]),look=int(run[3]),points=points,bounds=bounds.grow(1.0)})
					ways[way]=runs
				_ways=ways;_tiles=data.supports;_arches=data.get("arches",{});_feet=data.get("foot",{});_near=data.get("near",{})
		_read=true
	_lock.unlock()

## What the file says about a road at a place (absolute metres), for a piece running along `dir`:
## {kind, style, depth, look, left, right} (`look`: bit 0 an old barrier, then the concrete's tone and the steel's paint), left towards (-dir.z, dir.x). {} where it says nothing.
static func at(c,way: String,p: Vector2,dir: Vector2) -> Dictionary:
	var held: Dictionary=c.get_meta("bridge_pieces") if c.has_meta("bridge_pieces") else {}
	if held.is_empty() and not c.has_meta("bridge_pieces"):c.set_meta("bridge_pieces",held)
	if not held.has(way):
		# The way's pieces in this tile: a long flyover has hundreds.
		var here:=[]
		var area:=Rect2(c.origin.x-8,c.origin.z-8,528,528)
		for run: Dictionary in _ways.get(way,[]):
			if not area.intersects(run.bounds):continue
			var v: PackedFloat64Array=run.points
			for i in range(4,v.size(),4):
				var a:=Vector2(v[i-4],v[i-3]);var b:=Vector2(v[i],v[i+1])
				if area.intersects(Rect2(a,Vector2.ZERO).expand(b).grow(.5)):here.append([run,a,b,v[i-2],v[i-1],v[i+2],v[i+3]])
		held[way]=here
	var best:=1.0;var found: Array=[];var t:=0.0
	for item: Array in held[way]:
		var a: Vector2=item[1];var axis: Vector2=item[2]-a
		var u:=clampf((p-a).dot(axis)/maxf(.000001,axis.length_squared()),0,1)
		var d:=p.distance_squared_to(a+axis*u)
		if d<best:best=d;found=item;t=u
	if found.is_empty():return {}
	var run: Dictionary=found[0]
	var l:=lerpf(found[3],found[5],t);var r:=lerpf(found[4],found[6],t)
	var with: bool=(found[2]-found[1]).dot(dir)>=0
	return {kind=run.kind,style=run.style,depth=run.depth,look=run.look,left=l if with else r,right=r if with else l}

static func tone(look: int) -> Color:
	var colour: Color=TONES[look>>1&3]
	return colour.darkened(.13) if look&1 else colour

static func _foot(feature: Dictionary) -> bool:
	return feature.tags.get("highway","") in ["footway","path","steps","cycleway","pedestrian","bridleway"]

## One piece p-q of a raised road (tile-local), `left`/`right` the half-width vectors of its asphalt at p and q.
static func piece(c,feature: Dictionary,p: Vector3,q: Vector3,left: Vector3,right: Vector3,phase: float,length: float,width: float,open_span: bool) -> void:
	if not _read:_load()
	if not c.has_meta("bridge_stands"):
		c.set_meta("bridge_stands",true)
		stands(c)
	var way: String=str(feature.id)
	var dir:=Vector2(q.x-p.x,q.z-p.z)
	var o:=Vector2(c.origin.x,c.origin.z)
	var mid:=p.lerp(q,.5)
	var info:=at(c,way,Vector2(mid.x,mid.z)+o,dir)
	var sure:=not info.is_empty()
	if not sure:info={kind=Kind.DECK if open_span else Kind.RAMP,style=Style.SLAB,depth=.6,look=0,left=width*.5+BARRIER_FOOT,right=width*.5+BARRIER_FOOT}
	var start:=at(c,way,Vector2(p.x,p.z)+o,dir);var stop:=at(c,way,Vector2(q.x,q.z)+o,dir)
	if start.is_empty():start=info
	if stop.is_empty():stop=info
	var road:=width*.5
	var u:=left/road;var v:=right/road      # one metre to the left at p and at q
	var foot:=_foot(feature)
	var colour:=tone(info.look)
	var steep:=absf(q.y-p.y)>length*STEEP
	var tops: Array[Vector3]=[p-u*start.right,q-v*stop.right,q+v*stop.left,p+u*start.left]
	for side: float in [-1.0,1.0]:
		var h0: float=start.left if side>0 else start.right
		var h1: float=stop.left if side>0 else stop.right
		if foot:_foot_side(c,p,q,u*side,v*side,h0,h1,road,phase,length,info,steep)
		else:side_with_openings(c,way,p,q,u*side,v*side,h0,h1,road,phase,length,info,colour)
	if not foot:_lamps(c,feature,p,q,u,v,start,stop,road,phase,length,info)
	var taken=c.get("occupancy")
	if taken!=null:taken.add_polygon(Support._ring(tops),.3)
	if info.kind==Kind.RAMP:
		if c.road_supports==null:c.road_supports=Support.new(c.tile_features,preload("res://game/geographic_road_surface.gd").WIDTHS)
		var under: Array[Vector3]=[]
		for t in tops:under.append(t+Vector3.DOWN*.02)
		var plan: Dictionary=c.road_supports.plan(c,way,under,p,q,sure)
		if not plan.is_empty():
			plan.colour=colour
			c.road_supports.pending.append(plan)
			return
		info=info.duplicate();info.style=Style.SLAB;info.depth=.6
	if foot:_stairs_or_floor(c,p,q,u,v,start,stop,length,steep);return
	_underside(c,p,q,u,v,start,stop,road,phase,length,info,colour)
	Over.rob(c,feature,p,q,u*start.left,v*stop.left,u*start.right,v*stop.right,info.look&1==1,phase)

const LAMPS := 28.0      # m from one lamp to the next, about: a stretch of road has them evenly, half a gap from either end
## Street lamps on the barrier, all along one side: a steel post, its arm and a flat head that is lit at night. The heads are the
## bridge's own concrete material with a vertex alpha of 0 (bridge_concrete.gdshader), so they cost no draw of their own.
static func _lamps(c,feature: Dictionary,p: Vector3,q: Vector3,u: Vector3,v: Vector3,start: Dictionary,stop: Dictionary,road: float,phase: float,length: float,info: Dictionary) -> void:
	if (info.look>>1&3)==3 or not feature.tags.get("highway","").trim_suffix("_link") in ["motorway","trunk","primary","secondary","tertiary"]:return
	var side:=1.0 if info.look>>3&1 else -1.0
	var whole: float=c.get_meta("road_length",0.0) if c.has_method("get_meta") else 0.0
	var gap:=LAMPS if whole<LAMPS*.5 else whole/roundf(whole/LAMPS)
	# Their light on the road: a strip that is there only at night (bridge_lamp_light.gdshader).
	if (start.left if side>0 else start.right)-road>=BARRIER_FOOT-.03:
		var parts:=maxi(1,ceili(length/3.5))
		var ups:=PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP]);var flat:=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
		for n in parts:
			for half: float in [-1.0,0.0]:
				var points:=PackedVector3Array();var light:=PackedColorArray()
				for corner: Vector2 in [Vector2(0,half),Vector2(1,half),Vector2(1,half+1.0),Vector2(0,half+1.0)]:
					var at_:=(n+corner.x)/parts
					points.append(p.lerp(q,at_)+u.lerp(v,at_)*road*corner.y+Vector3.UP*.05)
					var falls:=_light(phase+length*at_,road*(1.0-corner.y*side),gap)
					light.append(Color(falls,falls,falls))
				c.batch.quad_colours(LAMP_LIGHT,points,ups,light,flat)
	var k:=ceili((phase-gap*.5)/gap)
	while k*gap+gap*.5<phase+length:
		var t:=(k*gap+gap*.5-phase)/length;k+=1
		var h:=lerpf(start.left if side>0 else start.right,stop.left if side>0 else stop.right,t)
		if h-road<BARRIER_FOOT-.03:continue
		var out:=(u.lerp(v,t)*side).normalized()
		var foot:=p.lerp(q,t)+out*(h-.13)+Vector3.UP*BARRIER
		var steel:=Color(.56,.58,.58)
		c.batch.box("span_paint",foot+Vector3.UP*.1,Vector3(.24,.24,.24),steel)
		c.batch.beam("span_paint",foot,foot+Vector3.UP*7.2,.13,steel)
		var top:=foot+Vector3.UP*7.15;var tip:=top-out*1.7+Vector3.UP*.35
		c.batch.beam("span_paint",top,tip,.08,steel)
		var basis:=Basis.looking_at(-out)
		c.batch.box("span_paint",tip-out*.3+Vector3.UP*.02,Vector3(.26,.1,.7),steel.darkened(.25),basis)
		var a:=tip-out*.3+Vector3.DOWN*.035;var w:=basis.x*.11;var l:=out*.31
		c.batch.quad(CONCRETE,a-w-l,a+w-l,a+w+l,a-w+l,Vector3.DOWN,Color(1.0,.93,.80,0.0))

## How much light of the row of lamps falls at a place: metres along the road, metres from the lamps' side. 1 under a lamp.
static func _light(along: float,across: float,gap: float) -> float:
	var sum:=0.0;var from:=fposmod(along,gap)-gap*.5
	for k: float in [-1.0,0.0,1.0]:sum+=pow(1.0+Vector2(from+k*gap,across-1.6).length_squared()/49.0,-1.5)
	return minf(1.0,sum)

static func _pt(at_: Vector3,unit: Vector3,out: float,up: float) -> Vector3:
	return at_+unit*out+Vector3.UP*up

## Whether another road at this level runs through the edge a-b: no barrier there. A road that only begins or ends near
## the edge, as the other carriageway where one road becomes two, does not count: its line must pass the edge itself.
static func _joins(c,way: String,a: Vector3,b: Vector3) -> bool:
	var profiles=c.geo.road_profiles
	if profiles==null or not preload("res://game/geographic_road_surface.gd")._bridge_edge_joins_road(c,way,a,b):return false
	var offset:=Vector2(c.origin.x,c.origin.z)
	var pa:=Vector2(a.x,a.z)+offset;var pb:=Vector2(b.x,b.z)+offset
	var bounds:=Rect2(pa,Vector2.ZERO).expand(pb).grow(5.3)
	for x in range(floori(bounds.position.x/profiles.CELL),floori(bounds.end.x/profiles.CELL)+1):
		for z in range(floori(bounds.position.y/profiles.CELL),floori(bounds.end.y/profiles.CELL)+1):
			for item in profiles.cells.get(Vector2i(x,z),[]):
				if item.way==way or not c.road_barrier_widths.has(item.way):continue
				var radius: float=c.road_barrier_widths[item.way]+.2
				for fraction: float in [0.0,.25,.5,.75,1.0]:
					var point:=pa.lerp(pb,fraction)
					var t: float=(point-item.a).dot(item.b-item.a)/maxf(.000001,item.a.distance_squared_to(item.b))
					if t<=.001 or t>=.999 or point.distance_squared_to(item.a.lerp(item.b,t))>radius*radius:continue
					if absf(lerpf(a.y,b.y,fraction)-lerpf(item.ya,item.yb,t))<.6:return true
	return false

## One side of the deck, without what a rounded corner takes of it (road_corners.gd).
static func side_with_openings(c,way: String,p: Vector3,q: Vector3,u: Vector3,v: Vector3,h0: float,h1: float,road: float,phase: float,length: float,info: Dictionary,colour: Color) -> void:
	var from:=1.0;var to:=0.0
	var a3:=_pt(p,u,road,0);var b3:=_pt(q,v,road,0);var a:=Vector2(a3.x,a3.z);var b:=Vector2(b3.x,b3.z)
	for o: Dictionary in preload("res://game/road_corners.gd").openings(c).get(way,[]):
		var x: float=(a-o.at).dot(o.on);var y: float=(b-o.at).dot(o.on)
		if absf(x-y)<.5*a.distance_to(b) or maxf(x,y)<=0.0 or minf(x,y)>=o.length:continue
		var t0:=clampf(inverse_lerp(x,y,0.0),0,1);var t1:=clampf(inverse_lerp(x,y,o.length),0,1)
		var middle:=a.lerp(b,(t0+t1)*.5)-(o.at as Vector2)
		if absf(middle.cross(o.on))>1.0:continue
		from=minf(from,minf(t0,t1));to=maxf(to,maxf(t0,t1))
	if to-from<.001:
		edge(c,way,p,q,u,v,h0,h1,road,phase,length,info,colour);return
	for part: Array in [[0.0,from,false],[from,to,true],[to,1.0,false]]:
		var s: float=part[0];var e: float=part[1]
		if (e-s)*length<.03:continue
		edge(c,way,p.lerp(q,s),p.lerp(q,e),u.lerp(v,s),u.lerp(v,e),lerpf(h0,h1,s),lerpf(h0,h1,e),road,phase+length*s,length*(e-s),info,colour,part[2])

## One side of the deck: kerb, footpath, barrier and the slab's edge. `taken`: a corner has it.
static func edge(c,way: String,p: Vector3,q: Vector3,u: Vector3,v: Vector3,h0: float,h1: float,road: float,phase: float,length: float,info: Dictionary,colour: Color,taken: bool=false) -> void:
	var Road:=preload("res://game/geographic_road_surface.gd")
	var out:=u.normalized()
	var a:=_pt(p,u,h0,0);var b:=_pt(q,v,h1,0)
	var room:=minf(h0,h1)-road
	var open_edge: bool=room<BARRIER_FOOT-.03 or _joins(c,way,a,b) or Road.on_a_track(c.geo,a+c.origin,b+c.origin)
	var fascia: float=-FASCIA if info.kind==Kind.DECK else -.30
	if taken:return
	if open_edge:
		if maxf(h0,h1)-road>.02:c.batch.quad(CONCRETE,_pt(p,u,road,-.012),_pt(q,v,road,-.012),_pt(q,v,h1,-.012),_pt(p,u,h0,-.012),Vector3.UP,colour)
		c.batch.quad(CONCRETE,_pt(p,u,h0,fascia),_pt(q,v,h1,fascia),_pt(q,v,h1,-.012),_pt(p,u,h0,-.012),out,colour)
		return
	var i0:=h0-BARRIER_FOOT;var i1:=h1-BARRIER_FOOT
	var base:=0.0
	if minf(i0,i1)-road>.55:
		base=PATH_UP
		c.batch.quad(CONCRETE,_pt(p,u,road,base),_pt(q,v,road,base),_pt(q,v,i1,base),_pt(p,u,i0,base),Vector3.UP,colour*Color(.93,.93,.93))
		# The kerb in black and white, a metre each, as painted on every Indian bridge.
		var steps:=maxi(1,roundi(length))
		for k in steps:
			var t0:=float(k)/steps;var t1:=float(k+1)/steps
			var k0:=_pt(p,u,road,0).lerp(_pt(q,v,road,0),t0);var k1:=_pt(p,u,road,0).lerp(_pt(q,v,road,0),t1)
			c.batch.quad(CONCRETE,k0,k1,k1+Vector3.UP*base,k0+Vector3.UP*base,-out,Color(.86,.85,.80) if posmod(floori(phase+t0*length+.5),2)==0 else Color(.13,.13,.13))
	elif minf(i0,i1)-road>.02:
		c.batch.quad(CONCRETE,_pt(p,u,road,-.01),_pt(q,v,road,-.01),_pt(q,v,i1,-.01),_pt(p,u,i0,-.01),Vector3.UP,colour*Color(.9,.9,.9))
	if info.look&1:
		# Older bridges: concrete posts and rails on a low upstand.
		var up:=base+.22
		c.batch.quad(CONCRETE,_pt(p,u,h0,fascia),_pt(q,v,h1,fascia),_pt(q,v,h1,up),_pt(p,u,h0,up),out,colour)
		c.batch.quad(CONCRETE,_pt(p,u,h0-.3,up),_pt(q,v,h1-.3,up),_pt(q,v,h1,up),_pt(p,u,h0,up),Vector3.UP,colour)
		c.batch.quad(CONCRETE,_pt(p,u,i0,base),_pt(q,v,i1,base),_pt(q,v,h1-.3,up),_pt(p,u,h0-.3,up),-out,colour)
		for y: float in [.52,.82,1.12]:
			c.batch.beam(CONCRETE,_pt(p,u,h0-.15,base+y-.2),_pt(q,v,h1-.15,base+y-.2),.12,colour,.15)
		var first:=ceili(phase/2.0)
		while first*2.0<phase+length:
			var t:=(first*2.0-phase)/length
			var post:=_pt(p,u,h0-.15,0).lerp(_pt(q,v,h1-.15,0),t)
			c.batch.box(CONCRETE,post+Vector3.UP*(base+.6),Vector3(.24,1.0,.24),colour,Basis.looking_at((q-p).slide(Vector3.UP).normalized()))
			first+=1
	else:
		# Newer ones: the solid crash barrier, thick at its foot.
		c.batch.quad(CONCRETE,_pt(p,u,h0,fascia),_pt(q,v,h1,fascia),_pt(q,v,h1,BARRIER),_pt(p,u,h0,BARRIER),out,colour)
		c.batch.quad(CONCRETE,_pt(p,u,h0-.22,BARRIER),_pt(q,v,h1-.22,BARRIER),_pt(q,v,h1,BARRIER),_pt(p,u,h0,BARRIER),Vector3.UP,colour)
		c.batch.quad(CONCRETE,_pt(p,u,h0-.30,base+.3),_pt(q,v,h1-.30,base+.3),_pt(q,v,h1-.22,BARRIER),_pt(p,u,h0-.22,BARRIER),-out,colour)
		c.batch.quad(CONCRETE,_pt(p,u,i0,base),_pt(q,v,i1,base),_pt(q,v,h1-.30,base+.3),_pt(p,u,h0-.30,base+.3),(-out+Vector3.UP).normalized(),colour)

## Girders and slab from below.
static func _underside(c,p: Vector3,q: Vector3,u: Vector3,v: Vector3,start: Dictionary,stop: Dictionary,road: float,phase: float,length: float,info: Dictionary,colour: Color) -> void:
	var depth: float=info.depth
	var dark:=colour*Color(.80,.79,.77)
	var out:=u.normalized()
	if info.style==Style.SLAB or depth<1.0:
		# A solid slab, its sides drawn in below the edge beam.
		var inset:=minf(.8,road*.5)
		c.batch.quad(CONCRETE,_pt(p,u,-(start.right-inset),-depth),_pt(q,v,-(stop.right-inset),-depth),_pt(q,v,stop.left-inset,-depth),_pt(p,u,start.left-inset,-depth),Vector3.DOWN,dark)
		for side: float in [-1.0,1.0]:
			var h0: float=(start.left if side>0 else start.right);var h1: float=(stop.left if side>0 else stop.right)
			c.batch.quad(CONCRETE,_pt(p,u,side*(h0-inset),-depth),_pt(q,v,side*(h1-inset),-depth),_pt(q,v,side*h1,-FASCIA),_pt(p,u,side*h0,-FASCIA),(out*side+Vector3.DOWN*.7).normalized(),dark)
		return
	c.batch.quad(CONCRETE,_pt(p,u,-start.right,-SLAB),_pt(q,v,-stop.right,-SLAB),_pt(q,v,stop.left,-SLAB),_pt(p,u,start.left,-SLAB),Vector3.DOWN,dark)
	for side: float in [-1.0,1.0]:
		# The edge beam's own underside.
		var e0: float=side*(start.left if side>0 else start.right);var e1: float=side*(stop.left if side>0 else stop.right)
		c.batch.quad(CONCRETE,_pt(p,u,e0-side*.35,-FASCIA),_pt(q,v,e1-side*.35,-FASCIA),_pt(q,v,e1,-FASCIA),_pt(p,u,e0,-FASCIA),Vector3.DOWN,dark)
		c.batch.quad(CONCRETE,_pt(p,u,e0-side*.35,-FASCIA),_pt(q,v,e1-side*.35,-FASCIA),_pt(q,v,e1-side*.35,-SLAB),_pt(p,u,e0-side*.35,-SLAB),-out*side,dark)
	var steel: bool=info.style==Style.STEEL
	var paint: Color=PAINTS[info.look>>3&3]
	var count:=girders(start.left+start.right)
	for k in count:
		var t:=float(k)/(count-1)
		var a:=lerpf(-(start.right-1.15),start.left-1.15,t);var b:=lerpf(-(stop.right-1.15),stop.left-1.15,t)
		var kind:="span_paint" if steel else CONCRETE
		var shade:=paint if steel else (colour if k==0 or k==count-1 else dark)
		var web:=.05 if steel else .16
		var flange:=.28 if steel else .34
		var lip:=.06 if steel else .30
		for side: float in [-1.0,1.0]:
			# Web, flange edge and the slope between them.
			c.batch.quad(kind,_pt(p,u,a+side*web,-depth+lip+(0.0 if steel else .16)),_pt(q,v,b+side*web,-depth+lip+(0.0 if steel else .16)),_pt(q,v,b+side*web,-SLAB),_pt(p,u,a+side*web,-SLAB),out*side,shade)
			c.batch.quad(kind,_pt(p,u,a+side*flange,-depth),_pt(q,v,b+side*flange,-depth),_pt(q,v,b+side*flange,-depth+lip),_pt(p,u,a+side*flange,-depth+lip),out*side,shade)
			c.batch.quad(kind,_pt(p,u,a+side*web,-depth+lip+(0.0 if steel else .16)),_pt(q,v,b+side*web,-depth+lip+(0.0 if steel else .16)),_pt(q,v,b+side*flange,-depth+lip),_pt(p,u,a+side*flange,-depth+lip),(out*side+Vector3.UP).normalized(),shade)
		c.batch.quad(kind,_pt(p,u,a-flange,-depth),_pt(q,v,b-flange,-depth),_pt(q,v,b+flange,-depth),_pt(p,u,a+flange,-depth),Vector3.DOWN,shade*Color(.85,.85,.85))
	# Cross beams every 6 m, and stiffeners on the outer faces of plate girders.
	var first:=ceili(phase/6.0)
	while first*6.0<phase+length:
		var t:=(first*6.0-phase)/length
		var l:=_pt(p,u,start.left-1.15,0).lerp(_pt(q,v,stop.left-1.15,0),t);var r:=_pt(p,u,-(start.right-1.15),0).lerp(_pt(q,v,-(stop.right-1.15),0),t)
		var tall:=depth-SLAB-.45
		c.batch.beam("span_paint" if steel else CONCRETE,l+Vector3.DOWN*(SLAB+tall*.5),r+Vector3.DOWN*(SLAB+tall*.5),.22,paint if steel else dark,tall)
		first+=1
	if steel:
		var rib:=ceili(phase/1.5)
		while rib*1.5<phase+length:
			var t:=(rib*1.5-phase)/length
			for side: float in [-1.0,1.0]:
				var e0: float=side*((start.left if side>0 else start.right)-1.15);var e1: float=side*((stop.left if side>0 else stop.right)-1.15)
				var at_:=_pt(p,u,e0,0).lerp(_pt(q,v,e1,0),t)+out*side*.15
				c.batch.box("span_paint",at_+Vector3.DOWN*(SLAB+(depth-SLAB)*.5),Vector3(.2,depth-SLAB-.1,.03),paint,Basis.looking_at((q-p).slide(Vector3.UP).normalized()))
			rib+=1

static func girders(width: float) -> int:
	return clampi(roundi((width-2.3)/2.2)+1,2,6)

# --- Footbridges ------------------------------------------------------------------------

const TRUSS := 2.1
static func _foot_paint(info: Dictionary) -> Color:
	return Color(.42,.49,.52) if info.look&1 else Color(.66,.70,.71)

## A side of a footbridge: a steel truss with mesh behind it, or a stair's stringer and rails.
static func _foot_side(c,p: Vector3,q: Vector3,u: Vector3,v: Vector3,h0: float,h1: float,road: float,phase: float,length: float,info: Dictionary,steep: bool) -> void:
	var paint:=_foot_paint(info)
	var a:=_pt(p,u,h0,0);var b:=_pt(q,v,h1,0)
	if info.kind==Kind.RAMP and not steep:
		for y: float in [.55,1.05]:c.batch.beam("span_paint",a+Vector3.UP*y,b+Vector3.UP*y,.06,paint)
		c.batch.beam("span_paint",a,a+Vector3.UP*1.05,.06,paint)
		return
	if steep:
		c.batch.beam("span_paint",a+Vector3.DOWN*.12,b+Vector3.DOWN*.12,.10,paint,.36)
		for y: float in [.55,1.05]:c.batch.beam("span_paint",a+Vector3.UP*y,b+Vector3.UP*y,.05,paint)
		c.batch.beam("span_paint",a,a+Vector3.UP*1.05,.05,paint)
		return
	for y: float in [-.28,TRUSS]:c.batch.beam("span_paint",a+Vector3.UP*y,b+Vector3.UP*y,.16,paint,.2)
	var out:=u.normalized()
	c.batch.quad("span_mesh",a-out*.06,b-out*.06,b-out*.06+Vector3.UP*TRUSS,a-out*.06+Vector3.UP*TRUSS,out)
	var bay:=ceili(phase/2.0)
	while bay*2.0<phase+length:
		var t:=(bay*2.0-phase)/length
		var foot:=a.lerp(b,t)
		c.batch.beam("span_paint",foot+Vector3.DOWN*.28,foot+Vector3.UP*TRUSS,.1,paint)
		bay+=1
	# Diagonals: one a piece, falling and rising in turn.
	if length>1.0:
		if posmod(floori(phase/4.0),2)==0:c.batch.beam("span_paint",a+Vector3.DOWN*.2,b+Vector3.UP*TRUSS,.09,paint)
		else:c.batch.beam("span_paint",a+Vector3.UP*TRUSS,b+Vector3.DOWN*.2,.09,paint)

## The footbridges over the tracks of this tile, whole (tools/maps/road_bridges.py footbridges()). Once a tile, from the chunk.
static func footbridges(c) -> void:
	if not _read:_load()
	for row: Array in _feet.get("%d_%d" % [roundi(c.origin.x/512.0),roundi(c.origin.z/512.0)],[]):footbridge(c,row)

const HOUSE_GAP := .3     # between a deck's barrier or a ramp's wall and a house
## Keeps houses off the whole width of the decks, ramps and stairs in and just outside a tile: they are wider than the road on them.
static func reserve(c) -> void:
	if not _read:_load()
	var here:=Vector2(c.origin.x,c.origin.z);var area:=Rect2(here,Vector2(512,512)).grow(16)
	for way: String in _near.get("%d_%d" % [roundi(here.x/512.0),roundi(here.y/512.0)],[]):
		for run: Dictionary in _ways.get(way,[]):
			if not area.intersects(run.bounds):continue
			var v: PackedFloat64Array=run.points
			for i in range(4,v.size(),4):
				var a:=Vector2(v[i-4],v[i-3]);var b:=Vector2(v[i],v[i+1])
				if a.distance_squared_to(b)<.01 or not area.intersects(Rect2(a,Vector2.ZERO).expand(b).grow(.5)):continue
				# The two sides can differ: a strip round the middle of the deck.
				var side:=(b-a).normalized().orthogonal()
				var shift: float=(v[i-1]-v[i-2]+v[i+3]-v[i+2])*.25
				var half: float=maxf(v[i-2]+v[i-1],v[i+2]+v[i+3])*.5
				c.mapped_road_clearance.add_road(a-here+side*shift,b-here+side*shift,half+HOUSE_GAP)

## Its floors as [a, b, height], for whatever keeps clear of decks (geographic_ohe_layout.gd).
static func foot_decks() -> Array:
	if not _read:_load()
	var out:=[]
	for tile in _feet.values():
		for row: Array in tile:out.append([Vector2(row[0],row[1]),Vector2(row[2],row[3]),float(row[4])])
	return out

const FOOT_HALF := 1.6
const FOOT_DEEP := .54    # floor to the underside of its beams
const LANDING := 1.7      # half of the square landing at either end
## One footbridge: trusses straight over the tracks, a landing at each end and from it a stair in two flights beside the line.
static func footbridge(c,row: Array) -> void:
	var a:=Vector3(row[0]-c.origin.x,row[4],row[1]-c.origin.z);var b:=Vector3(row[2]-c.origin.x,row[4],row[3]-c.origin.z)
	var axis:=(b-a).normalized();var across:=axis.cross(Vector3.UP)
	var look:=int(row[9]);var info:={kind=Kind.DECK,look=look&1}
	var paint:=_foot_paint(info)
	var length:=a.distance_to(b)
	var open:=length-LANDING*2.0
	var pieces:=maxi(1,roundi(open/4.0))
	for k in pieces:
		var p:=a+axis*(LANDING+open*k/pieces);var q:=a+axis*(LANDING+open*(k+1)/pieces)
		for side: float in [-1.0,1.0]:_foot_side(c,p,q,across*side,across*side,FOOT_HALF,FOOT_HALF,FOOT_HALF,k*4.0,p.distance_to(q),info,false)
		_stairs_or_floor(c,p,q,across,across,{left=FOOT_HALF,right=FOOT_HALF},{left=FOOT_HALF,right=FOOT_HALF},p.distance_to(q),false)
	for t in row[10]:_trestle(c,a+axis*float(t),across,axis,FOOT_HALF,FOOT_HALF,FOOT_DEEP)
	for end in 2:
		var at_:=a if end==0 else b
		var down:=Vector3(row[5+end*2],0,row[6+end*2]).normalized()
		_landing(c,at_,axis*(1.0 if end==0 else -1.0),down,paint)
		_trestle(c,at_,across,axis,LANDING-.1,LANDING-.1,FOOT_DEEP)
		_stair(c,at_+down*LANDING,down,info,paint)
	if look&2:_foot_roof(c,a,b,axis,across,paint)
	var taken=c.get("occupancy")
	if taken!=null:
		for end in 2:
			var at_:=a if end==0 else b
			var down:=Vector3(row[5+end*2],0,row[6+end*2]).normalized();var side:=down.cross(Vector3.UP)
			var ring:=PackedVector2Array()
			for v: Vector3 in [at_-down*2.0-side*2.0,at_+down*21.0-side*2.0,at_+down*21.0+side*2.0,at_-down*2.0+side*2.0]:ring.append(Vector2(v.x,v.z))
			taken.add_polygon(ring,.3)
			c.mapped_road_clearance.add_road(Vector2(at_.x,at_.z),Vector2(at_.x,at_.z)+Vector2(down.x,down.z)*18.0,1.6)

## A square floor with rails where neither the bridge (`inward`) nor the stair (`down`) leads on.
static func _landing(c,at_: Vector3,inward: Vector3,down: Vector3,paint: Color) -> void:
	var side:=inward.cross(Vector3.UP);var h:=LANDING
	for face: Array in [[-.015,Vector3.UP,1.0],[-.2,Vector3.DOWN,.7]]:
		var o: Vector3=at_+Vector3.UP*float(face[0])
		c.batch.quad(CONCRETE,o-inward*h-side*h,o+inward*h-side*h,o+inward*h+side*h,o-inward*h+side*h,face[1],Color(.78,.77,.73)*float(face[2]))
	for n: Vector3 in [inward,-inward,side,-side]:
		var t:=n.cross(Vector3.UP)
		var e:=at_+n*h
		c.batch.beam("span_paint",e-t*h+Vector3.DOWN*.2,e+t*h+Vector3.DOWN*.2,.12,paint,.34)
		if n.dot(inward)>.9 or n.dot(down)>.9:continue
		for y: float in [.4,.75,1.15]:c.batch.beam("span_paint",e-t*h+Vector3.UP*y,e+t*h+Vector3.UP*y,.05,paint)
		for k in 4:
			var post:=e+t*h*(k/1.5-1.0)
			c.batch.beam("span_paint",post,post+Vector3.UP*1.15,.06,paint)

## A stair of two flights with a landing between them, from the edge `top` down to the ground.
static func _stair(c,top: Vector3,down: Vector3,info: Dictionary,paint: Color) -> void:
	const HALF := 1.25
	const GO := .30
	const RISE := .165
	var side:=down.cross(Vector3.UP)
	var end:=top+down*18.0
	var ground: float=c._ground(end.x,end.z)
	for k in 3:
		# The land under the foot decides how far the stair goes.
		end=top+down*((top.y-ground)/RISE*GO+1.7);ground=c._ground(end.x,end.z)
	var steps:=maxi(2,roundi((top.y-ground-.05)/RISE))
	var first:=steps/2
	var at_:=top
	var wide:={left=HALF,right=HALF}
	for flight in 2:
		var n:=first if flight==0 else steps-first
		var next:=at_+down*(n*GO)+Vector3.DOWN*(n*RISE)
		for s: float in [-1.0,1.0]:
			_foot_side(c,at_,next,side*s,side*s,HALF,HALF,HALF,0.0,n*GO,info,true)
			var parts:=maxi(1,roundi(n*GO/1.6))
			for k in range(1,parts+1):
				var post:=at_.lerp(next,float(k)/parts)+side*s*HALF
				c.batch.beam("span_paint",post,post+Vector3.UP*1.05,.045,paint)
		_stairs_or_floor(c,at_,next,side,side,wide,wide,n*GO,true)
		at_=next
		if flight==1:break
		var over:=at_+down*1.6
		_stairs_or_floor(c,at_,over,side,side,wide,wide,1.6,false)
		for s: float in [-1.0,1.0]:
			var p:=at_+side*s*HALF;var q:=over+side*s*HALF
			c.batch.beam("span_paint",p+Vector3.DOWN*.15,q+Vector3.DOWN*.15,.10,paint,.36)
			for y: float in [.55,1.05]:c.batch.beam("span_paint",p+Vector3.UP*y,q+Vector3.UP*y,.05,paint)
		_trestle(c,at_+down*.8,side,down,HALF,HALF,.3)
		at_=over
	# A concrete pad at its foot.
	var pad:=_level(at_+down*.6,ground+.02)
	c.batch.box(CONCRETE,pad,Vector3(3.2,.2,2.4),Color(.74,.73,.69),Basis.looking_at(down))

## Corrugated sheets on bent posts over the whole walk.
static func _foot_roof(c,a: Vector3,b: Vector3,axis: Vector3,across: Vector3,paint: Color) -> void:
	var up:=Vector3.UP
	var p:=a-axis*(LANDING+.3);var q:=b+axis*(LANDING+.3)
	var tint:=Color(.36,.47,.56)
	for s: float in [-1.0,1.0]:
		var eave:=across*s*(FOOT_HALF+.45)+up*2.75;var ridge:=up*3.25
		c.batch.quad("span_paint",p+eave,q+eave,q+ridge,p+ridge,(up+across*s*.25).normalized(),tint)
		c.batch.quad("span_paint",p+eave-up*.03,q+eave-up*.03,q+ridge-up*.03,p+ridge-up*.03,(-up-across*s*.25).normalized(),tint*Color(.7,.7,.7))
		var n:=maxi(2,roundi(p.distance_to(q)/4.0))
		for k in n+1:
			var foot:=(p+axis*.3).lerp(q-axis*.3,float(k)/n)+across*s*FOOT_HALF
			c.batch.beam("span_paint",foot,foot+up*2.85,.09,paint)
			c.batch.beam("span_paint",foot+up*2.85,foot-across*s*FOOT_HALF+up*3.18,.07,paint)

static func _stairs_or_floor(c,p: Vector3,q: Vector3,u: Vector3,v: Vector3,start: Dictionary,stop: Dictionary,length: float,steep: bool) -> void:
	var tread:=Color(.78,.77,.73)
	var flat:=(q-p).slide(Vector3.UP).normalized()
	if steep:
		var low:=p if p.y<q.y else q;var high:=q if p.y<q.y else p
		var steps:=maxi(1,roundi((high.y-low.y)/.17))
		var climb:=(high-low).slide(Vector3.UP).normalized()
		var half: float=start.left
		var side:=climb.cross(Vector3.UP)
		for k in steps:
			var a:=low.lerp(high,float(k)/steps);var b:=low.lerp(high,float(k+1)/steps)
			var up:=Vector3.UP*(b.y-a.y+.03)
			c.batch.quad(CONCRETE,a-side*half+Vector3.UP*.03,a+side*half+Vector3.UP*.03,a+side*half+up,a-side*half+up,-climb,tread*Color(.8,.8,.8))
			var t0:=a+up;var t1:=Vector3(b.x,a.y,b.z)+up
			c.batch.quad(CONCRETE,t0-side*half,t0+side*half,t1+side*half,t1-side*half,Vector3.UP,tread)
		c.batch.quad(CONCRETE,low-side*half+Vector3.DOWN*.22,low+side*half+Vector3.DOWN*.22,high+side*half+Vector3.DOWN*.22,high-side*half+Vector3.DOWN*.22,(Vector3.DOWN+climb*.5).normalized(),tread*Color(.7,.7,.7))
		return
	c.batch.quad(CONCRETE,_pt(p,u,-start.right,-.015),_pt(q,v,-stop.right,-.015),_pt(q,v,stop.left,-.015),_pt(p,u,start.left,-.015),Vector3.UP,tread)
	c.batch.quad(CONCRETE,_pt(p,u,-start.right,-.2),_pt(q,v,-stop.right,-.2),_pt(q,v,stop.left,-.2),_pt(p,u,start.left,-.2),Vector3.DOWN,tread*Color(.7,.7,.7))
	c.batch.beam("span_paint",_pt(p,u,-start.right,-.3),_pt(p,u,start.left,-.3),.14,Color(.4,.44,.46),.24)

# --- What it stands on --------------------------------------------------------------------

## Every pier and abutment of this tile.
static func stands(c) -> void:
	var key:="%d_%d" % [roundi(c.origin.x/512.0),roundi(c.origin.z/512.0)]
	for row: Array in _arches.get(key,[]):arch(c,row)
	for row: Array in _tiles.get(key,[]):
		var at_:=Vector3(row[0]-c.origin.x,0,row[1]-c.origin.z)
		if not c._corridor(at_.x,at_.z):continue
		var sample: Dictionary=c.geo.road_profiles.sample(row[8],Vector2(row[0],row[1])) if c.geo.road_profiles!=null else {}
		if sample.is_empty():continue
		at_.y=sample.height
		stand(c,at_,Vector3(row[2],0,row[3]),row[4],row[5],int(row[6]),row[7],row[8],int(row[9]),row.slice(10))

## One pier: `cap` the way its cap beam runs, `left`/`right` how far the deck reaches along it, `depth` road to soffit, `more` an
## abutment's way into the bridge or the places of a portal's two columns along the cap.
static func stand(c,at_: Vector3,cap: Vector3,left: float,right: float,kind: int,depth: float,way: String,look: int,more: Array=[]) -> void:
	var inward:=float(more[0]) if kind==Stand.ABUTMENT and not more.is_empty() else 0.0
	var colour:=tone(look)
	var across:=cap.cross(Vector3.UP).normalized()
	var basis:=Basis(across,Vector3.UP,cap)     # x along the road, z along the cap
	if basis.determinant()<0:basis=Basis(-across,Vector3.UP,cap)
	var middle:=at_+cap*(left-right)*.5
	var wide:=left+right
	var top: float=at_.y-depth-BEARING
	if kind==Stand.TRESTLE:_trestle(c,at_,cap,across,left,right,depth);return
	var ground: float=c._ground(middle.x,middle.z)
	# The joint in the road over it, and the end beams between the girders.
	c.batch.box("span_grime",at_+Vector3.UP*.006,Vector3(.16,.012,wide-1.6),Color(.35,.35,.35),basis)
	if kind==Stand.ABUTMENT:
		var bottom:=minf(ground,minf(c._ground(middle.x+cap.x*wide*.5,middle.z+cap.z*wide*.5),c._ground(middle.x-cap.x*wide*.5,middle.z-cap.z*wide*.5)))-.4
		if top-bottom>.3:
			c.batch.box(CONCRETE,_level(middle,(top+bottom)*.5),Vector3(1.1,top-bottom,wide+.1),colour,basis)
			_weeps(c,middle,cap,across*(1.0 if inward==0.0 else inward),wide,top,ground,.56)
		# The dirt wall behind the girders' ends, and a pilaster on either side that takes up the ramp's wall.
		var back:=middle-across*inward*.38
		c.batch.box(CONCRETE,_level(back,(at_.y-.05+top)*.5),Vector3(.34,at_.y-.05-top,wide-.06),colour*Color(.8,.8,.8),basis)
		for side: float in [-1.0,1.0]:
			var post:=middle+cap*side*(wide*.5+.02)-across*inward*.2
			var low: float=c._ground(post.x,post.z)-.4
			c.batch.box(CONCRETE,_level(post,(at_.y+BARRIER+.12+low)*.5),Vector3(1.5,at_.y+BARRIER+.12-low,.42),colour,basis)
		return
	if depth>1.0:c.batch.box(CONCRETE,_level(middle,at_.y-SLAB-(depth-SLAB-.1)*.5),Vector3(.5,depth-SLAB-.1,wide-2.2),colour*Color(.8,.79,.77),basis)
	for k in girders(wide):
		var t:=float(k)/(girders(wide)-1)-.5
		c.batch.box(CONCRETE,_level(middle+cap*t*(wide-2.3),top+BEARING*.5),Vector3(.8,BEARING,.55),colour*Color(.6,.6,.6),basis)
	var room: float=top-ground
	if room<.4:return
	match kind:
		Stand.HAMMER:
			var deep:=minf(1.7,room*.4)
			_hammer(c,middle,cap,across,wide-.5,top,deep,colour)
			_shaft(c,middle,top-deep,ground,1.05 if wide>9.5 else .85,colour)
			_footing(c,middle,ground,basis,Vector3(3.2,.5,3.2),colour)
		Stand.WALL:
			var deep:=minf(.9,room*.3)
			c.batch.box(CONCRETE,_level(middle,top-deep*.5),Vector3(1.7,deep,wide-.4),colour,basis)
			c.batch.box(CONCRETE,_level(middle,(top-deep+ground-.4)*.5),Vector3(1.1,top-deep-ground+.4,wide*.74),colour,basis)
			for side: float in [-1.0,1.0]:_shaft(c,middle+cap*side*wide*.37,top-deep,ground,.55,colour)
			_footing(c,middle,ground,basis,Vector3(2.2,.4,wide*.74+2.2),colour)
		_:
			var deep:=minf(1.25,room*.35)
			if more.size()==2:
				# A portal: its columns stand beside the road or the track under the deck.
				var from:=minf(float(more[0])-1.0,-right+.2);var to:=maxf(float(more[1])+1.0,left-.2)
				deep=minf(1.5,room*.35)
				c.batch.box(CONCRETE,_level(at_+cap*(from+to)*.5,top-deep*.5),Vector3(1.7,deep,to-from),colour,basis)
				for o in more:
					var foot:=at_+cap*float(o)
					var g: float=c._ground(foot.x,foot.z)
					_shaft(c,foot,top-deep,g,.7,colour)
					_footing(c,foot,g,basis,Vector3(1.9,.35,1.9),colour)
				_streaks(c,middle,cap,across,wide,top,.86,way)
				return
			c.batch.box(CONCRETE,_level(middle,top-deep*.5),Vector3(1.6,deep,wide-.4),colour,basis)
			var columns:=2 if wide<13.0 else (3 if wide<20.0 else 4)
			var reach:=wide*(.27 if columns==2 else .36)
			for k in columns:
				var foot:=middle+cap*lerpf(-reach,reach,float(k)/(columns-1))
				var g: float=c._ground(foot.x,foot.z)
				_shaft(c,foot,top-deep,g,.62,colour)
				_footing(c,foot,g,basis,Vector3(1.9,.35,1.9),colour)
	_streaks(c,middle,cap,across,wide,top,.86,way)

static func _level(p: Vector3,y: float) -> Vector3:
	return Vector3(p.x,y,p.z)

static func _footing(c,p: Vector3,ground: float,basis: Basis,size: Vector3,colour: Color) -> void:
	c.batch.box(CONCRETE,_level(p,ground+.15-size.y*.5+.1),size,colour*Color(.85,.84,.80),basis)

## A round column, sixteen sides, smooth.
static func _shaft(c,p: Vector3,top: float,ground: float,radius: float,colour: Color) -> void:
	var low:=ground-.6
	if top-low<.3:return
	const SIDES:=14
	for i in SIDES:
		var a:=TAU*i/SIDES;var b:=TAU*(i+1)/SIDES
		var n0:=Vector3(cos(a),0,sin(a));var n1:=Vector3(cos(b),0,sin(b))
		var p0:=p+n0*radius;var p1:=p+n1*radius
		var w0:=a*radius;var w1:=b*radius
		var points:=PackedVector3Array([_level(p0,low),_level(p1,low),_level(p1,top),_level(p0,top)])
		var normals:=PackedVector3Array([n0,n1,n1,n0])
		if (points[1]-points[0]).cross(points[2]-points[0]).dot(n0)>0:
			points=PackedVector3Array([points[1],points[0],points[3],points[2]]);normals=PackedVector3Array([n1,n0,n0,n1])
			var w:=w0;w0=w1;w1=w
		c.batch.quad_normals(CONCRETE,points,normals,colour,[Vector2(w0,low),Vector2(w1,low),Vector2(w1,top),Vector2(w0,top)])

## A crosshead: deep over the column, thinner towards its ends.
static func _hammer(c,p: Vector3,cap: Vector3,across: Vector3,wide: float,top: float,deep: float,colour: Color) -> void:
	var half:=wide*.5;var tip:=deep*.45;var core:=1.25
	var outline:=[Vector2(-half,0),Vector2(half,0),Vector2(half,-tip),Vector2(core,-deep),Vector2(-core,-deep),Vector2(-half,-tip)]
	var at_:=func(v: Vector2,side: float)->Vector3:return _level(p,top+v.y)+cap*v.x+across*side*.95
	for side: float in [-1.0,1.0]:
		var n:=across*side
		c.batch.quad(CONCRETE,at_.call(outline[0],side),at_.call(outline[1],side),at_.call(outline[2],side),at_.call(outline[5],side),n,colour)
		c.batch.quad(CONCRETE,at_.call(outline[5],side),at_.call(outline[2],side),at_.call(outline[3],side),at_.call(outline[4],side),n,colour)
	for i in 6:
		var a: Vector2=outline[i];var b: Vector2=outline[(i+1)%6]
		var d:=b-a;var n:=(cap*d.y-Vector3.UP*d.x).normalized()
		if n.dot(cap*(a.x+b.x)*.5+Vector3.UP*((a.y+b.y)*.5+deep*.5))<0:n=-n
		c.batch.quad(CONCRETE,at_.call(a,-1.0),at_.call(b,-1.0),at_.call(b,1.0),at_.call(a,1.0),n,colour*(Color(.8,.8,.8) if n.y<-.2 else Color.WHITE))

## Rain runs down the cap beam's faces from the joint over it.
static func _streaks(c,p: Vector3,cap: Vector3,across: Vector3,wide: float,top: float,out: float,way: String) -> void:
	for side: float in [-1.0,1.0]:
		var face:=Basis.looking_at(-across*side,Vector3.UP)
		for k in 5:
			var r:=fposmod(float(absi(hash(way+str(roundi(p.x*3+p.z))+str(k)+str(side)))%1000)*.001,1.0)
			var run:=.35+.6*r
			c.batch.box("span_grime",_level(p+cap*(r-.5)*(wide-1.2)*(1.0 if k%2==0 else -1.0)+across*side*out,top-run*.5),Vector3(.12+.35*fposmod(r*7.3,1.0),run,.012),Color(.62,.61,.58),face)

## Drain holes in a wall's face with the stains under them.
static func _weeps(c,p: Vector3,cap: Vector3,out: Vector3,wide: float,top: float,ground: float,off: float) -> void:
	var face:=Basis.looking_at(-out,Vector3.UP)
	for row in 2:
		var y:=ground+1.0+row*1.6
		if y>top-.6:break
		var n:=maxi(2,floori(wide/2.5))
		for k in n:
			var at_:=_level(p+cap*((k+.5)/n-.5)*wide+out*off,y)
			c.batch.box("span_grime",at_,Vector3(.11,.11,.02),Color(.12,.12,.12),face)
			c.batch.box("span_grime",at_+Vector3.DOWN*.45,Vector3(.13,.8,.012),Color(.66,.65,.62),face)

static func _trestle(c,at_: Vector3,cap: Vector3,across: Vector3,left: float,right: float,depth: float) -> void:
	var paint:=Color(.52,.57,.59)
	var top:=at_.y-.4
	var feet:=[]
	for side: float in [-left,right]:
		for along: float in [-.7,.7]:
			var head:=_level(at_-cap*side+across*along*.6,top)
			var foot:=at_-cap*side*1.12+across*along
			foot.y=c._ground(foot.x,foot.z)
			if top-foot.y<.6:return
			c.batch.beam("span_paint",foot,head,.18,paint)
			c.batch.box(CONCRETE,foot+Vector3.UP*.1,Vector3(.7,.5,.7),Color(.8,.79,.75))
			feet.append([foot,head])
	c.batch.beam("span_paint",feet[0][1],feet[2][1],.2,paint);c.batch.beam("span_paint",feet[1][1],feet[3][1],.2,paint)
	for pair: Array in [[0,1],[2,3],[0,2],[1,3]]:
		var a: Array=feet[pair[0]];var b: Array=feet[pair[1]]
		var levels:=maxi(1,roundi((top-a[0].y)/2.6))
		for k in levels:
			var t0:=float(k)/levels;var t1:=float(k+1)/levels
			c.batch.beam("span_paint",a[0].lerp(a[1],t0),b[0].lerp(b[1],t1),.07,paint)
			c.batch.beam("span_paint",a[0].lerp(a[1],t1),b[0].lerp(b[1],t1),.07,paint)

## A span hung from two arches: ribs over the barriers, hangers, the ties along the deck and cross braces overhead.
static func arch(c,row: Array) -> void:
	var points:=[];var v: Array=row[2]
	for i in range(0,v.size(),4):
		var sample: Dictionary=c.geo.road_profiles.sample(row[0],Vector2(v[i],v[i+1])) if c.geo.road_profiles!=null else {}
		if sample.is_empty():return
		points.append(Vector3(v[i]-c.origin.x,sample.height,v[i+1]-c.origin.z))
	var steel: bool=int(row[1])&32!=0
	var n:=points.size()-1
	var length: float=points[0].distance_to(points[n])
	if n<4 or not c._corridor(points[0].x,points[0].z):return
	var kind:="span_paint" if steel else CONCRETE
	var colour: Color=Color(.55,.58,.60) if steel else tone(int(row[1])&~1)
	var rise:=maxf(6.8,length*.19)
	var ribs:=[[],[]]
	for side in 2:
		var deck:=[]
		for i in n+1:
			var along: Vector3=points[mini(n,i+1)]-points[maxi(0,i-1)];along.y=0
			var out:=along.normalized().cross(Vector3.UP)*(1.0 if side==0 else -1.0)
			var edge: Vector3=points[i]+out*(float(v[i*4+2+side])+.32)
			var t:=float(i)/n
			deck.append(edge);ribs[side].append(edge+Vector3.UP*(rise*4.0*t*(1.0-t)-.3))
		for i in n:
			c.batch.beam(kind,ribs[side][i],ribs[side][i+1],.6 if steel else .75,colour,.8 if steel else 1.0)
			c.batch.beam(kind,deck[i]+Vector3.DOWN*.75,deck[i+1]+Vector3.DOWN*.75,.55,colour,1.5)
			if i>0:c.batch.beam("span_paint",deck[i],ribs[side][i],.12,Color(.5,.53,.55) if steel else Color(.74,.74,.72))
	for i in range(1,n):
		# Overhead braces where a lorry or a bus passes under them.
		if ribs[0][i].y-points[i].y<5.9:continue
		c.batch.beam(kind,ribs[0][i],ribs[1][i],.35 if steel else .45,colour,.45)
		if i+1<n and ribs[0][i+1].y-points[i+1].y>=5.9:
			c.batch.beam(kind,ribs[0][i],ribs[1][i+1],.2,colour,.25);c.batch.beam(kind,ribs[1][i],ribs[0][i+1],.2,colour,.25)

# --- Ramps ----------------------------------------------------------------------------------

## A ramp's wall between low and high edges: facing panels 1.5 m square in level rows, a joint round each, no two quite alike.
static func panels(c,low_a: Vector3,low_b: Vector3,high_b: Vector3,high_a: Vector3,colour: Color) -> void:
	var run:=(low_b-low_a).slide(Vector3.UP)
	var length:=run.length()
	if length<.05:return
	var out:=run.normalized().cross(Vector3.UP)
	# Outwards: the way the wall's corners go round (Support.plan() rings are clockwise or not).
	var normal: Vector3=(high_b-low_a).cross(low_b-low_a)
	if normal.length_squared()>.000001 and normal.dot(out)<0:out=-out
	c.batch.quad(CONCRETE,low_a,low_b,high_b,high_a,out,colour*Color(.42,.41,.39))
	var columns:=maxi(1,roundi(length/PANEL))
	const GAP:=.022
	for k in columns:
		var t0:=(k+GAP/PANEL)/columns;var t1:=(k+1-GAP/PANEL)/columns
		var a:=low_a.lerp(low_b,t0);var b:=low_a.lerp(low_b,t1)
		var ta:=lerpf(high_a.y,high_b.y,t0);var tb:=lerpf(high_a.y,high_b.y,t1)
		var y:=floorf(minf(a.y,b.y)/PANEL)*PANEL
		while y<maxf(ta,tb)-.03:
			var bottom:=y+GAP;var head:=y+PANEL-GAP
			var a0:=maxf(bottom,a.y);var b0:=maxf(bottom,b.y);var a1:=minf(head,ta-.02);var b1:=minf(head,tb-.02)
			if a1>a0+.01 or b1>b0+.01:
				a1=maxf(a1,a0);b1=maxf(b1,b0)
				var seed_:=absi(hash(Vector3i(roundi(a.x*2+c.origin.x*2),roundi(y*2),roundi(a.z*2+c.origin.z*2))))%1000
				var shade:=.90+.12*seed_*.001
				# Damp at the foot, washed at the top.
				if y<minf(a.y,b.y)+.4:shade*=.84
				c.batch.quad(CONCRETE,_level(a,a0)+out*.035,_level(b,b0)+out*.035,_level(b,b1)+out*.035,_level(a,a1)+out*.035,out,Color(colour.r*shade,colour.g*shade,colour.b*shade*.99))
			y+=PANEL
