extends Node
## Water hyacinth adrift (docs/track-edges.md "Rafts adrift"): groups of one to five rafts that go slowly to and fro on a
## straight beat between two places where something stops them: a bend or the bank, the moored mats, a pier of the railway's
## bridge. In midstream a group opens, where it lies it is close together, and all the time it swings round slowly.
## Where a raft is follows from the hour of the day alone (place(); water_drift.gdshaderinc has the same sums), so nothing
## jumps when a tile streams in or a saved game loads. A beat is laid only where all of it, as wide as the group ever
## gets, is clear of banks, boats, nets, roads, stations and the other beats (add(), builder threads): nothing is asked later.
const Surface := preload("res://game/geographic_water_surface.gd")
const Sites := preload("res://game/coastal_station_sites.gd")
const Verge := preload("res://game/verge_growth.gd")
const Works := preload("res://game/rail_bridge_works.gd")
const SEEDS := 22.0          # m: the lattice (absolute) on which beats are tried
const FROM_RAIL := 240.0     # no beats farther from the line
const LONG := 34.0           # m to either side of its seed a beat runs at most
const LEAST := 7.0           # and in all at least
const MOST := 14             # beats a tile
const PIER := 4.7            # m from a track's centre to the nose of a pier under it
const LEAVES := 52.0
static var OFF := OS.get_environment("TRAIN_GAME_NO_WATER_DRIFT")=="1"
static var _disc: ArrayMesh
static var _mat: ShaderMaterial
static var _leaf: ShaderMaterial
var world_view

## Main thread, before the builders start (water_mat.gd prepare).
static func prepare(noise: Texture2D,force: Vector4) -> void:
	if _mat==null:
		_mat=ShaderMaterial.new();_mat.shader=preload("res://game/shaders/water_raft.gdshader")
		_mat.set_shader_parameter("leaves",preload("res://assets/textures/water_plants/hyacinth_col.png"))
		_mat.set_shader_parameter("leaves_n",preload("res://assets/textures/water_plants/hyacinth_nor.png"))
		_leaf=ShaderMaterial.new();_leaf.shader=preload("res://game/shaders/water_raft_leaf.gdshader")
		_disc=_disc_mesh()
	for m: ShaderMaterial in [_mat,_leaf]:m.set_shader_parameter("macro_noise",noise);m.set_shader_parameter("water_force",force)

static func attach(root: Node,view) -> void:
	if OFF:return
	var node: Node=(load("res://game/water_drift.gd") as GDScript).new();node.name="WaterDrift";node.world_view=view;root.add_child(node)

func _process(_delta: float) -> void:
	if world_view==null or world_view.day_night==null or world_view.day_night.state.is_empty() or _mat==null:return
	var h:=float(world_view.day_night.state.get("hour",8.0))
	_mat.set_shader_parameter("drift_clock",h);_leaf.set_shader_parameter("drift_clock",h)

static func _disc_mesh() -> ArrayMesh:
	var v:=PackedVector3Array([Vector3.ZERO]);var n:=PackedVector3Array([Vector3.UP]);const AROUND:=24;const RINGS:=6
	for ring in RINGS:
		for k in AROUND:v.append(Vector3(cos(TAU*k/AROUND),0,sin(TAU*k/AROUND))*float(ring+1)/RINGS);n.append(Vector3.UP)
	var levels:=[]
	for step in [1,2,4]:
		var out:=PackedInt32Array();var rings: Array=[[0,1,2,3,4,5],[1,3,5],[2,5]][levels.size()]
		for k in range(0,AROUND,step):
			var l: int=(k+step)%AROUND;var r0: int=rings[0]*AROUND+1
			out.append_array([0,r0+k,r0+l])
			for i in range(1,rings.size()):
				var a: int=rings[i-1]*AROUND+1;var b: int=rings[i]*AROUND+1
				out.append_array([a+k,b+k,b+l,a+k,b+l,a+l])
		levels.append(out)
	return preload("res://game/water_mat.gd")._mesh(v,n,PackedColorArray(),levels[0],{.05:levels[1],.14:levels[2]},AABB(Vector3(-1,-1,-1),Vector3(2,3,2)))

# --- where a raft is (as water_drift.gdshaderinc) -------------------------------------------

static func _part(x: float) -> float:return x-floorf(x)

## How far along its beat a group is, 0..1. `tide` 1: canals, rivers; 0: the breeze's, off the sea by day and off the land by night.
static func along(group: float,tide: float,h: float) -> float:
	var day:=TAU/24.0
	var slow:=.50*sin(day*2.0*h+1.3) if tide>.5 else .55*cos(day*(h-15.0))
	return .5-.5*cos(PI*clampf(.5+slow+.30*sin(day*floorf(9.0+_part(group*7.3)*6.0)*h+group*TAU),0.0,1.0))

## `raft`: {from, beat, radius, off, opens, group, tide, own}; tile-local metres. [middle, turn].
static func place(raft: Dictionary,h: float) -> Array:
	var day:=TAU/24.0;var group: float=raft.group;var own: float=raft.own
	var u:=along(group,raft.tide,h)
	var swing:=group*40.0+1.1*sin(day*floorf(4.0+_part(group*13.7)*5.0)*h+group*20.0)
	var o: Vector2=(raft.off*(1.0+float(raft.opens)*4.0*u*(1.0-u))).rotated(swing)
	return [raft.from+raft.beat*u+o,own*TAU+swing+.9*sin(day*floorf(3.0+_part(own*5.1)*6.0)*h+own*30.0)]

# --- laying the beats (builder threads) -----------------------------------------------------

## What one water of a tile needs: its shore's edges, what else is on it, the beats laid so far.
class Water:
	var c
	var edges:=[]            # [a, b] in tile metres; the tile's own border is none
	var others:=[]           # [a, b, radius]: boats on their beats, nets, barges, other beats
	var cover: PackedFloat32Array
	## How much room a place has: metres to the nearest thing, less what must stay free.
	func room(p: Vector2,rail_least: float,most: float) -> float:
		var o:=Vector2(c.origin.x,c.origin.z)
		var d:=minf(minf(p.x,p.y),minf(512.0-p.x,512.0-p.y))-.6
		d=minf(d,c.geo.rail_distance(p.x+o.x,p.y+o.y)-rail_least)
		if d<=0.0:return d
		for e: Array in edges:
			var a: Vector2=e[0];var b: Vector2=e[1]
			if minf(a.x,b.x)-p.x>d or p.x-maxf(a.x,b.x)>d or minf(a.y,b.y)-p.y>d or p.y-maxf(a.y,b.y)>d:continue
			d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))-.15)
		for t: Array in others:
			d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,t[0],t[1]))-float(t[2])-.2)
		if d<=0.0:return d
		# The moored mats: it comes to lie against them.
		var reach:=minf(d,most);var from_x:=maxi(ceili((p.x-reach)*.5),0);var from_y:=maxi(ceili((p.y-reach)*.5),0)
		for iz in range(from_y,mini(floori((p.y+reach)*.5),256)+1):
			for ix in range(from_x,mini(floori((p.x+reach)*.5),256)+1):
				if cover[iz*257+ix]>.22:d=minf(d,p.distance_to(Vector2(ix,iz)*2.0)-.3)
		return d
	func clear(p: Vector2,r: float,rail_least: float) -> bool:return room(p,rail_least,r+.4)>=r and dry(p,r,rail_least)
	## No road, siding or station over it.
	func dry(p: Vector2,r: float,rail_least: float) -> bool:
		if c._near_mapped_rail(p,rail_least+r-.3) or Sites.contains(c.geo.station_sites,p.x+c.origin.x,p.y+c.origin.z,r+4.0):return false
		var wide:=r+1.5
		if not c.mapped_road_clearance.clear(p,minf(wide,6.0)):return false
		if wide>6.0: # (the list of roads answers to 6 m only)
			for k in 10:
				if not c.mapped_road_clearance.clear(p+Vector2.from_angle(k*TAU/10.0)*(wide-4.0),5.0):return false
		return true
	## How far one can go from `p` along `d` (to `most`) before something stops a circle of `r`. Where there is room to spare the steps are long.
	func free_way(p: Vector2,d: Vector2,r: float,most: float,rail_least: float) -> float:
		var s:=0.0
		while s<most:
			var spare:=room(p+d*s,rail_least,r+6.0)-r
			var step:=clampf(spare,.5,5.0) if spare>.5 else .5
			if spare<=.5 and room(p+d*(s+step),rail_least,r+.4)<r:break
			if not dry(p+d*(s+step),r+(step*.5 if step>1.0 else 0.0),rail_least):
				if step<=.5 or not dry(p+d*(s+.5),r,rail_least):break
				step=.5
			s+=step
		return minf(s,most)

## Whether a circle `r` at the ends and `open` times wider between is free all the way.
static func free_all(water: Water,from: Vector2,way: Vector2,rafts: Array,opens: float,rail_least: float) -> bool:
	var long:=way.length();var s:=0.0
	while true:
		var u:=s/long;var r:=reach_of(rafts,1.0+opens*4.0*u*(1.0-u));var p:=from+way*u
		var spare:=water.room(p,rail_least,r+4.0)-r
		if spare<-.001 or not water.dry(p,r,rail_least):return false
		if s>=long:return true
		s=minf(s+clampf(spare*.4,.5,3.0),long)
	return true

## The group's rafts: [[off, radius], ...], close together about their middle, none over another.
static func group_of(at: Vector2,narrow: bool) -> Array:
	var n:=1+floori(Verge.hash01(roundi(at.x),roundi(at.y),761)*(3.0 if narrow else 5.0));var out:=[]
	for i in n:
		var r:=lerpf(.7,1.5,Verge.hash01(roundi(at.x),roundi(at.y),763+i)) if narrow else lerpf(.9,2.6,pow(Verge.hash01(roundi(at.x),roundi(at.y),763+i),1.4))
		var best:=Vector2.ZERO;var least:=INF
		for j in out.size():
			for k in 14:
				var p: Vector2=out[j][0]+Vector2.from_angle(k*TAU/14.0+i)*(float(out[j][1])+r)
				if p.length()+r*.5>=least:continue
				var free:=true
				for q: Array in out:
					if p.distance_to(q[0])<float(q[1])+r-.02:free=false;break
				if free:best=p;least=p.length()+r*.5
		out.append([best,r])
	var middle:=Vector2.ZERO;for q: Array in out:middle+=q[0]/n
	for q: Array in out:q[0]-=middle
	return out

static func reach_of(rafts: Array,open: float) -> float:
	var most:=0.0
	for q: Array in rafts:most=maxf(most,(q[0] as Vector2).length()*open+float(q[1]))
	return most

## The beats of one water of the tile, and their rafts. `how`: water_mat.gd style().
static func add(c,feature: Dictionary,how: String,kind: int,level: float,cap: int,rings: Array,inside: PackedByteArray,cover: PackedFloat32Array) -> int:
	if OFF or _mat==null or how not in ["canal","fringe","raft"]:return 0
	var o:=Vector2(c.origin.x,c.origin.z);var seeds:=[];var tide:=0.0 if how=="fringe" else 1.0
	# Up to the piers of the railway's bridge over it: the nose of one to each side of the tracks.
	for pier: Array in _piers(c,inside):seeds.append([pier[0],pier[1],true])
	for z in range(ceili(o.y/SEEDS),floori((o.y+512.0)/SEEDS)+1):
		for x in range(ceili(o.x/SEEDS),floori((o.x+512.0)/SEEDS)+1):
			if Verge.hash01(x,z,751)>(.55 if how=="canal" else .42):continue
			var p:=Vector2(x+Verge.hash01(x,z,752)-.5,z+Verge.hash01(x,z,753)-.5)*SEEDS-o
			if p.x<4 or p.y<4 or p.x>508 or p.y>508 or inside[roundi(p.y*.5)*257+roundi(p.x*.5)]==0:continue
			var rail: float=c.geo.rail_distance(p.x+o.x,p.y+o.y)
			if rail<12.0 or rail>FROM_RAIL:continue
			if Verge.dryness_at(p.x+o.x,p.y+o.y)>.45:continue
			seeds.append([p,Vector2.ZERO,false])
	if seeds.is_empty():return 0
	var water:=Water.new();water.c=c;water.cover=cover
	# The banks of every water of the tile: the map draws some canals as pieces that touch or lie over one another.
	for ring: Array in _all_rings(c,rings):
		for i in range(1,ring.size()):
			var a:=Vector2(ring[i-1][0],ring[i-1][1]);var b:=Vector2(ring[i][0],ring[i][1])
			if (absf(a.x-b.x)<.01 and (a.x<.5 or a.x>511.5)) or (absf(a.y-b.y)<.01 and (a.y<.5 or a.y>511.5)):continue
			water.edges.append([a,b])
	for t: Vector3 in c.root.get_meta("water_things",[]):water.others.append([Vector2(t.x,t.y),Vector2(t.x,t.y),t.z])
	water.others.append_array(c.root.get_meta("drift_beats",[])) # (those of the tile's other waters)
	water.others.append_array(c.root.get_meta("water_beats",[])) # (sky_water_life.gd: the boats under way and at work)
	if c.library!=null:
		for boat in ["country_canoe","fishing_skiff","land_kettuvallam"]:
			for t: Transform3D in c.library.placements.get(boat,[]):
				var ahead:=Vector2(t.basis.z.x,t.basis.z.z).normalized()*(3.0 if boat!="land_kettuvallam" else 9.0);var m:=Vector2(t.origin.x,t.origin.z)
				water.others.append([m-ahead,m+ahead,1.8 if boat!="land_kettuvallam" else 3.2])
	var beats:=[];var began:=Time.get_ticks_usec()
	for seed: Array in seeds:
		if beats.size()>=MOST:break
		var beat:=_beat(water,seed,how)
		if beat.is_empty():continue
		beats.append(beat);water.others.append([beat.from,beat.from+beat.beat,beat.wide])
	c.root.set_meta("water_drift_usec",int(c.root.get_meta("water_drift_usec",0))+Time.get_ticks_usec()-began)
	if beats.is_empty():return 0
	var laid: Array=c.root.get_meta("drift_beats",[])
	for beat: Dictionary in beats:laid.append([beat.from,beat.from+beat.beat,beat.wide])
	c.root.set_meta("drift_beats",laid)
	_flush(c,beats,kind,level,cap,tide)
	return beats.size()

static func _all_rings(c,own: Array) -> Array:
	var out:=own.duplicate()
	for feature: Dictionary in c.tile_features:
		if feature.get("kind","")!="water":continue
		for poly: Array in (feature.geometry.coordinates if feature.geometry.type=="MultiPolygon" else [feature.geometry.coordinates]):
			for ring: Array in poly:
				if not is_same(ring,own[0]):out.append(ring)
	return out

## The noses of the piers in this water: [where, the way out from the tracks].
static func _piers(c,inside: PackedByteArray) -> Array:
	var out:=[];var o:=Vector2(c.origin.x,c.origin.z);var seen:={}
	for x in range(floori(o.x/256.0),floori(o.x/256.0)+2):
		for z in range(floori(o.y/256.0),floori(o.y/256.0)+2):
			for index in c.geo.rail_bins.get(Vector2i(x,z),[]):
				if seen.has(index):continue
				seen[index]=true
				var seg: Dictionary=c.geo.segments[index]
				if seg.has("yard") or seg.get("depot",false):continue
				var span: Dictionary=c.geo.bridge_at(seg.s)
				if span.is_empty():continue
				for at: float in Works.row(span).get("joints",[]):
					if at<minf(seg.s,seg.end_s) or at>=maxf(seg.s,seg.end_s) or seg.end_s==seg.s:continue
					var p3: Vector3=seg.a.lerp(seg.b,(at-seg.s)/(seg.end_s-seg.s));var p:=Vector2(p3.x,p3.z)-o
					var side:=Vector2(seg.b.x-seg.a.x,seg.b.z-seg.a.z).normalized().orthogonal()
					for way: Vector2 in [side,-side]:
						var q:=p+way*(PIER+1.2)
						if q.x<4 or q.y<4 or q.x>508 or q.y>508 or inside[roundi(q.y*.5)*257+roundi(q.x*.5)]==0:continue
						if c.geo.rail_distance(q.x+o.x,q.y+o.y)<PIER+1.0 or Verge.hash01(roundi(q.x+o.x),roundi(q.y+o.y),755)>.6:continue # (another track there; not every pier has one)
						out.append([p+way*PIER,way])
	return out

static func _beat(water: Water,seed: Array,how: String) -> Dictionary:
	var p: Vector2=seed[0];var o:=Vector2(water.c.origin.x,water.c.origin.z);var a:=p+o
	var roll:=Verge.hash01(roundi(a.x),roundi(a.y),757);var rafts:=group_of(a,how=="canal")
	var least:=9.0;var d:=Vector2.ZERO;var close:=reach_of(rafts,1.0)
	if seed[2]:
		least=PIER-.1;d=(seed[1] as Vector2).rotated((roll-.5)*.7)
		p+=seed[1]*(close+.15)
	else:
		if how=="fringe":d=Vector2(1,-.12).rotated((roll-.5)*1.3).normalized()
		else: # along the stream, a little across it: so it ends at a bank
			var near:=INF
			for e: Array in water.edges:
				var q: Vector2=Geometry2D.get_closest_point_to_segment(p,e[0],e[1])
				if q.distance_to(p)<near:near=q.distance_to(p);d=(e[1]-e[0])
			if d.length()<.01 or near>90.0:return {}
			d=d.normalized().rotated((.12+.22*roll)*(1.0 if roll*7.0-floorf(roll*7.0)<.5 else -1.0))
	while not rafts.is_empty() and not water.clear(p,close,least):
		if rafts.size()==1:return {}
		rafts=rafts.slice(0,rafts.size()-1);close=reach_of(rafts,1.0)
	# To both sides until something stops it.
	var ends:=[]
	for way in 2:
		var s:=0.0;var dir:=d if way==0 else -d
		if not (seed[2] and way==1):
			s=water.free_way(p,dir,close,LONG*(2.0 if seed[2] else 1.0),least)
		ends.append(p+dir*s)
	var from: Vector2=ends[1];var beat: Vector2=ends[0]-ends[1]
	if beat.length()<LEAST:return {}
	if how=="fringe" and beat.x<0.0:from=ends[0];beat=-beat
	# In midstream it opens as far as there is room for all of it.
	for opens in [1.1,.6,.25,0.0]:
		if rafts.size()==1 and opens>0.0:continue
		if free_all(water,from,beat,rafts,opens,least):return {from=from,beat=beat,rafts=rafts,opens=opens,group=roll,wide=reach_of(rafts,1.0+opens),pier=seed[2]}
	return {}

static func _flush(c,beats: Array,kind: int,level: float,cap: int,tide: float) -> void:
	var data:=PackedFloat32Array();var n:=0;var o:=Vector2(c.origin.x,c.origin.z);var kept: Array=c.root.get_meta("water_rafts",[])
	var box:=Rect2(beats[0].from,Vector2.ZERO);var most:=0.0
	for beat: Dictionary in beats:box=box.expand(beat.from).expand(beat.from+beat.beat);most=maxf(most,beat.wide)
	box=box.grow(most+.5);var middle:=Vector3(box.get_center().x,level,box.get_center().y)
	for beat: Dictionary in beats:
		var stands:=PackedFloat32Array();var leaves:=0;var from:=Vector2(beat.from.x-middle.x,beat.from.y-middle.z);var i:=0
		var half:=Vector3(absf(beat.beat.x)*.5+beat.wide+1.0,4.0,absf(beat.beat.y)*.5+beat.wide+1.0);var at:=Vector3(beat.from.x+beat.beat.x*.5,level,beat.from.y+beat.beat.y*.5)
		for raft: Array in beat.rafts:
			var own:=Verge.hash01(roundi((beat.from.x+o.x)*4.0),roundi((beat.from.y+o.y)*4.0)+i*31,771);i+=1
			var full:=lerpf(.80,1.0,_part(own*9.0));var brown:=roundi(63.0*maxf(0.0,_part(own*17.0)-.72)*2.4)
			_matrix(data,from,0.0,beat,raft,own,tide);data.append_array([kind,cap,brown,full])
			var one:={from=beat.from+o,beat=beat.beat,radius=raft[1],off=raft[0],opens=beat.opens,group=beat.group,tide=tide,own=own,pier=beat.pier}
			if preload("res://game/water_mat.gd").record:kept.append(one)
			if c.geo.rail_distance(at.x+o.x,at.z+o.y)>85.0:continue
			for k in ceili(float(raft[1])*float(raft[1])*2.6): # real leaves in it, where a train passes near
				var u:=_part(own*311.0+k*.754877);var w:=_part(own*173.0+k*.569840)
				var stand:=Vector2.from_angle(u*TAU)*sqrt(w)*(float(raft[1])-.45)*.86
				if float(raft[1])<.8:continue
				_matrix(stands,Vector2(beat.from.x-at.x,beat.from.y-at.z),0.0,beat,raft,own,tide)
				stands.append_array([floorf((stand.x+5.0)*100.0)+lerpf(.40,.72,_part(u*7.0)),floorf((stand.y+5.0)*100.0)+_part(w*11.0)*.99,kind+(.75 if _part(u*13.0)<.18 else .25),cap+full*.99]);leaves+=1
		n+=i
		if leaves>0:_node(c,"WaterRaftLeaves",preload("res://game/water_mat.gd")._clump,_leaf,stands,leaves,at,AABB(-half,half*2.0),LEAVES+beat.beat.length()*.5+beat.wide)
	var size:=Vector3(box.size.x,8.0,box.size.y)
	_node(c,"WaterRafts",_disc,_mat,data,n,middle,AABB(-size*.5,size),430.0+box.size.length()*.5)
	if not kept.is_empty():c.root.set_meta("water_rafts",kept)

## A raft's twelve numbers as the shader reads them (rows of a transform).
static func _matrix(data: PackedFloat32Array,from: Vector2,y: float,beat: Dictionary,raft: Array,own: float,tide: float) -> void:
	data.append_array([beat.beat.x,raft[0].x,beat.group,from.x,raft[1],beat.opens,tide,y,beat.beat.y,raft[0].y,own,from.y])

static func _node(c,name: String,mesh: ArrayMesh,material: ShaderMaterial,data: PackedFloat32Array,count: int,at: Vector3,box: AABB,range: float) -> void:
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true;mm.mesh=mesh;mm.instance_count=count
	mm.custom_aabb=box;mm.buffer=data
	var node:=MultiMeshInstance3D.new();node.name=name;node.set_meta("scenery_kind","water_mat" if name=="WaterRafts" else "water_leaves")
	node.multimesh=mm;node.material_override=material;node.position=at;node.custom_aabb=box;node.visibility_range_end=range
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	c.root.add_child(node)
