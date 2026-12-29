extends RefCounted
## Water hyacinth on still water (docs/track-edges.md): canals grown over from bank to bank in stretches with open water
## between, small ponds closed, a fringe along the banks of larger ponds and backwaters, a few loose rafts by a river's.
## On a 2 m lattice, as verge_carpet.gd: how closed the growth is belongs to the points and is joined between them, so
## squares meet, in the next tile too. Near the line only loose rafts, under a bridge nothing: a train's bridge crosses
## open water. The squares rise with the water (game/shaders/water_mat.gdshader); real leaves stand in them close by.
## Called by the tile builders (threads): nothing here outlives the tile but the shared meshes and materials.
const Verge := preload("res://game/verge_growth.gd")
const Sites := preload("res://game/coastal_station_sites.gd")
const Surface := preload("res://game/geographic_water_surface.gd")
const CELL := 2.0
const N := 257
const NODE := 32             # squares along a batch's side
const LEAF_NODE := 16
const UNDER := 9.0           # m from a track's centre: nothing
const REACH := 330.0         # from the railway
const RANGE := 430.0         # the shader has opened it wholly by here
const LEAVES := 52.0         # real leaves to here, and only this near the line do they stand at all
const LEAF_RAIL := 75.0
## TRAIN_GAME_NO_WATER_MATS=1: the older mats (land_scenery.gd), for comparing.
static var OFF := OS.get_environment("TRAIN_GAME_NO_WATER_MATS")=="1"
static var record := false   # tests: the places, in the tile's meta "water_mats_placed"
static var _lock := Mutex.new()
static var _square: ArrayMesh
static var _clump: ArrayMesh
static var _mat: ShaderMaterial
static var _leaf: ShaderMaterial

## Main thread, before the builders start (geographic_world.gd).
static func prepare(noise: Texture2D) -> void:
	_lock.lock()
	if _mat==null:
		_mat=ShaderMaterial.new();_mat.shader=preload("res://game/shaders/water_mat.gdshader")
		_mat.set_shader_parameter("leaves",preload("res://assets/textures/water_plants/hyacinth_col.png"))
		_mat.set_shader_parameter("leaves_n",preload("res://assets/textures/water_plants/hyacinth_nor.png"))
		_leaf=ShaderMaterial.new();_leaf.shader=preload("res://game/shaders/water_leaf.gdshader")
		_square=_square_mesh();_clump=_clump_mesh()
		var forced:=OS.get_environment("TRAIN_GAME_WATER") # (as game/weather_water.gd)
		if not forced.is_empty():
			var parts:=forced.split(",")
			for m: ShaderMaterial in [_mat,_leaf]:m.set_shader_parameter("water_force",Vector4(parts[0].to_float(),parts[mini(1,parts.size()-1)].to_float(),-1.0,0.0))
	for m: ShaderMaterial in [_mat,_leaf]:m.set_shader_parameter("macro_noise",noise)
	var held=_mat.get_shader_parameter("water_force")
	(load("res://game/water_drift.gd") as GDScript).prepare(noise,held if held!=null else Vector4(-1,-1,-1,-1)) # rafts adrift
	_lock.unlock()

static func _square_mesh() -> ArrayMesh:
	var side:=8;var v:=PackedVector3Array();var n:=PackedVector3Array();var levels:=[]
	for z in side+1:
		for x in side+1:v.append(Vector3(x,0,z)*(CELL/side));n.append(Vector3.UP)
	for step in [1,2,4,8]:
		var out:=PackedInt32Array()
		for z in range(0,side,step):
			for x in range(0,side,step):
				var i:=z*(side+1)+x
				out.append_array([i,i+step,i+step+step*(side+1),i,i+step+step*(side+1),i+step*(side+1)])
		levels.append(out)
	return _mesh(v,n,PackedColorArray(),levels[0],{.04:levels[1],.09:levels[2],.2:levels[3]},AABB(Vector3(-.2,-3,-.2),Vector3(2.4,7,2.4)))

static func _mesh(v: PackedVector3Array,n: PackedVector3Array,c: PackedColorArray,index: PackedInt32Array,lods: Dictionary,box: AABB) -> ArrayMesh:
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v;arrays[Mesh.ARRAY_NORMAL]=n;arrays[Mesh.ARRAY_INDEX]=index
	if not c.is_empty():arrays[Mesh.ARRAY_COLOR]=c
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods);m.custom_aabb=box
	return m

## A handful of plants, 1.1 m across: round leaves standing on short stalks, and a spike of mauve flowers
## (COLOR.a 0: the shader keeps it for one clump in some).
static func _clump_mesh() -> ArrayMesh:
	var rng:=RandomNumberGenerator.new();rng.seed=4471
	var v:=PackedVector3Array();var n:=PackedVector3Array();var c:=PackedColorArray();var near:=PackedInt32Array();var far:=PackedInt32Array()
	for i in 26:
		var at:=Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*.52
		var way:=Vector2.from_angle(at.angle()+rng.randfn(0.0,.9));var out:=Vector3(way.x,0,way.y)
		var lean:=rng.randf_range(.35,1.15);var up:=(Vector3.UP*sin(lean)+out*cos(lean)).normalized();var side:=up.cross(out.cross(Vector3.UP)).normalized()
		var across:=out.cross(Vector3.UP).normalized();var face:=across.cross(up).normalized()
		if face.y<0.0:face=-face
		var long:=rng.randf_range(.075,.125);var half:=long*rng.randf_range(.42,.50)
		var foot:=Vector3(at.x,rng.randf_range(.05,.20)*(1.15-at.length()),at.y)
		var green:=Color(.036,.082,.020).lerp(Color(.078,.128,.034),rng.randf())
		if rng.randf()<.12:green=Color(.20,.16,.045)
		var first:=v.size()
		for p: Vector2 in [Vector2(0,0),Vector2(-.86,.30),Vector2(-.80,.72),Vector2(0,1),Vector2(.80,.72),Vector2(.86,.30)]:
			v.append(foot+up*(p.y*long)+across*(p.x*half)+face*(absf(p.x)*long*.10));n.append((face+Vector3.UP*.6).normalized());c.append(green.darkened(.25*(1.0-p.y)))
		for k in 4:near.append_array([first,first+k+1,first+k+2])
		far.append_array([first,first+2,first+3,first,first+3,first+4])
	var foot:=Vector3(.12,.10,-.08);var top:=foot+Vector3(.02,.24,.01)
	for k in 9: # the flowers: small upright petals round the spike's upper half
		var a:=k*2.4;var y:=lerpf(.42,1.0,k/9.0);var at:=foot.lerp(top,y);var out:=Vector3(cos(a),.25,sin(a));var first:=v.size()
		var mauve:=Color(.25,.16,.42,0.0).lerp(Color(.38,.28,.55,0.0),fposmod(k*.37,1.0))
		for p: Vector3 in [at,at+out*.045+Vector3(-sin(a),.5,cos(a))*.022,at+out*.045-Vector3(-sin(a),-.5,cos(a))*.022]:v.append(p);n.append((out+Vector3.UP*.5).normalized());c.append(mauve)
		near.append_array([first,first+1,first+2]);far.append_array([first,first+1,first+2])
	return _mesh(v,n,c,near,{.012:far},AABB(Vector3(-.8,-.5,-.8),Vector3(1.6,4.0,1.6)))

## Inside a water's rings (even and odd, as the drawn triangles), at the lattice's points; and its shore's edges.
static func _fill(rings: Array) -> PackedByteArray:
	var inside:=PackedByteArray();inside.resize(N*N)
	var rows:=[];rows.resize(N)
	for ring: Array in rings:
		for i in range(1,ring.size()):
			var ax: float=ring[i-1][0];var ay: float=ring[i-1][1];var bx: float=ring[i][0];var by: float=ring[i][1]
			if ay==by:continue
			for iz in range(maxi(ceili(minf(ay,by)/CELL),0),mini(ceili(maxf(ay,by)/CELL)-1,N-1)+1):
				if rows[iz]==null:rows[iz]=[]
				rows[iz].append(ax+(bx-ax)*(iz*CELL-ay)/(by-ay))
	for iz in N:
		if rows[iz]==null:continue
		var xs: Array=rows[iz];xs.sort()
		for k in range(0,xs.size()-1,2):
			for ix in range(maxi(ceili(xs[k]/CELL),0),mini(floori(xs[k+1]/CELL),N-1)+1):inside[iz*N+ix]=1
	return inside

## Metres to the shore at the points within `most` of it, below nought outside the water (INF beyond). A tile's own edge
## is no shore. The shader cuts the mat along it: most banks have a wall (geographic_water_bank.gd).
static func _shore(rings: Array,inside: PackedByteArray,most: float) -> PackedFloat32Array:
	var out:=PackedFloat32Array();out.resize(N*N)
	for i in N*N:out[i]=INF if inside[i]==1 else -INF
	for ring: Array in rings:
		for i in range(1,ring.size()):
			var a:=Vector2(ring[i-1][0],ring[i-1][1]);var b:=Vector2(ring[i][0],ring[i][1])
			if (absf(a.x-b.x)<.01 and (a.x<.5 or a.x>511.5)) or (absf(a.y-b.y)<.01 and (a.y<.5 or a.y>511.5)):continue
			var box:=Rect2(a,Vector2.ZERO).expand(b).grow(most)
			for iz in range(maxi(ceili(box.position.y/CELL),0),mini(floori(box.end.y/CELL),N-1)+1):
				for ix in range(maxi(ceili(box.position.x/CELL),0),mini(floori(box.end.x/CELL),N-1)+1):
					var p:=Vector2(ix,iz)*CELL
					var d:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
					if d<absf(out[iz*N+ix]):out[iz*N+ix]=d if inside[iz*N+ix]==1 else -d
	return out

## What style a water has: "closed", "canal", "fringe", "raft" or "".
static func style(c,feature: Dictionary,kind: int) -> String:
	if kind==Surface.KIND_CANAL:return "canal"
	if kind==Surface.KIND_RIVER:return "raft"
	if kind==Surface.KIND_SEA:return ""
	if kind==Surface.KIND_POND and Surface._area(feature)<2500.0:
		var polys: Array=feature.geometry.coordinates if feature.geometry.type=="MultiPolygon" else [feature.geometry.coordinates]
		if polys.is_empty() or polys[0].is_empty():return ""
		# (The roll sky_water_life.gd leaves its lilies out by.)
		var key:=Vector2(polys[0][0][0][0],polys[0][0][0][1])+Vector2(c.origin.x,c.origin.z)
		return "closed" if preload("res://game/land_scenery.gd")._h(key,173)<.45 else ""
	return "fringe"

## How closed the growth is at a place of the world, 0..1: `shore` metres from the bank, `rail` from a track.
static func closure(kind: String,x: float,z: float,shore: float,rail: float,dry: float) -> float:
	if rail<UNDER or rail>REACH:return 0.0
	var n:=Verge.noise(x,z,19.0,701)*.45+Verge.noise(x,z,6.5,702)*.35+Verge.noise(x,z,3.1,707)*.20
	var line:=.15
	match kind:
		"canal":line=lerpf(.86,.17,smoothstep(.33,.62,Verge.noise(x,z,120.0,703)*.65+Verge.noise(x,z,37.0,704)*.35)) # bare .. nearly closed
		"fringe","raft":
			var drift:=smoothstep(.44,.66,Verge.noise(x,z,64.0,705))*(1.0 if kind=="fringe" else .45)
			if drift<=.02:return 0.0
			var reach:=drift*9.0
			if shore>reach*1.5:return 0.0
			line=lerpf(.24,.72,clampf(shore/reach,0.0,1.0))+(0.0 if kind=="fringe" else .14)
	# Beside the railway it is kept open but for loose rafts.
	line=maxf(line,lerpf(.70,line,smoothstep(10.0,12.0+20.0*Verge.noise(x,z,17.0,706),rail)))
	line+=.45*smoothstep(.25,.7,dry)
	return smoothstep(line-.05,line+.13,n)

static func add(c) -> Dictionary:
	var counts:={squares=0,strips=0,leaves=0}
	c.root.set_meta("water_mats",counts)
	if OFF or c.library==null or _mat==null:return counts
	var began:=Time.get_ticks_usec();var placed:=[]
	for feature: Dictionary in c.tile_features:
		if feature.kind=="water":_water(c,feature,counts,placed)
		elif feature.kind=="stream":_line(c,feature,counts,placed)
	if record:c.root.set_meta("water_mats_placed",placed)
	counts.usec=Time.get_ticks_usec()-began
	return counts

static func _dry(c,p: Vector2) -> float:
	if c.flora.is_empty():return 0.0
	var w: Dictionary=preload("res://game/regional_flora.gd").at(c.flora,clampf(p.x,0,511.9),clampf(p.y,0,511.9))
	return clampf(float(w.dry)*.5+float(w.tn)*.45,0,1)

## Nothing of it where something else has the water: a road's bridge, a net, a barge, a station.
static func _free(c,p: Vector2,things: Array) -> bool:
	if Sites.contains(c.geo.station_sites,p.x+c.origin.x,p.y+c.origin.z,8.0) or not c.mapped_road_clearance.clear(p,2.2):return false
	for t: Vector3 in things:
		if Vector2(t.x,t.y).distance_squared_to(p)<t.z*t.z:return false
	return not c._near_mapped_rail(p,UNDER)

static func _water(c,feature: Dictionary,counts: Dictionary,placed: Array) -> void:
	var kind:=Surface.kind_of(feature);var how:=style(c,feature,kind)
	if how.is_empty():return
	var rings:=[]
	for poly: Array in (feature.geometry.coordinates if feature.geometry.type=="MultiPolygon" else [feature.geometry.coordinates]):rings.append_array(poly)
	var inside:=_fill(rings)
	var by_shore:=how in ["fringe","raft"];var shore:=_shore(rings,inside,14.0 if by_shore else 3.0)
	var cover:=PackedFloat32Array();cover.resize(N*N)
	var things: Array=c.root.get_meta("water_things",[]);var o:=Vector2(c.origin.x,c.origin.z)
	var dries:={};var any:=false
	for bz in 32: # blocks of 16 m: those far from any line first out
		for bx in 32:
			var m:=Vector2(bx*16+8,bz*16+8)
			if c.geo.rail_distance(m.x+o.x,m.y+o.y)>REACH+12.0:continue
			for iz in range(bz*8,bz*8+(9 if bz==31 else 8)):
				for ix in range(bx*8,bx*8+(9 if bx==31 else 8)):
					var i:=iz*N+ix;var bank:=inside[i]==0
					# One step beyond the shore too, so that the mat reaches it.
					if bank and not ((ix>0 and inside[i-1]==1) or (ix<N-1 and inside[i+1]==1) or (iz>0 and inside[i-N]==1) or (iz<N-1 and inside[i+N]==1)):continue
					var p:=Vector2(ix,iz)*CELL;var a:=p+o
					var from_shore:=0.0
					if by_shore:
						from_shore=maxf(shore[i],0.0)
						if from_shore>13.5:continue
					if not dries.has(m):dries[m]=_dry(c,m)
					var g:=closure(how,a.x,a.y,from_shore,c.geo.rail_distance(a.x,a.y),dries[m])
					if g<=.02 or not _free(c,p,things):continue
					cover[i]=g;any=true
	var level: float=feature.get("water_height",0.0)+Surface.LIFT+.012
	var cap:=clampi(roundi(Surface.rise_cap(c,feature,feature.get("water_height",0.0))*20.0),0,63)
	counts.beats=int(counts.get("beats",0))+int((load("res://game/water_drift.gd") as GDScript).add(c,feature,how,kind,level,cap,rings,inside,cover))
	if not any:return
	var cells:={}
	for iz in N-1:
		for ix in N-1:
			var i:=iz*N+ix;var most:=maxf(maxf(cover[i],cover[i+1]),maxf(cover[i+N],cover[i+N+1]))
			if most<=.04 or maxf(maxf(shore[i],shore[i+1]),maxf(shore[i+N],shore[i+N+1]))<.1:continue # (on the bank: the shader would cut all of it)
			_square_at(cells,Transform3D(Basis.IDENTITY,Vector3(ix*CELL,level,iz*CELL)),[clampf(shore[i],-9,9),clampf(shore[i+1],-9,9),clampf(shore[i+N+1],-9,9),clampf(shore[i+N],-9,9)],[cover[i],cover[i+1],cover[i+N+1],cover[i+N]],kind,cap)
			counts.squares+=1
			if record:placed.append([Vector2(ix,iz)*CELL+o,most,kind,how])
	_flush(c,cells,counts)

## Drains and canals mapped as a line are 2.4 m wide ribbons on the ground (geographic_stream_surface.gd): a strip along them.
static func _line(c,feature: Dictionary,counts: Dictionary,placed: Array) -> void:
	if str(feature.tags.get("waterway","")) not in ["canal","drain","ditch"]:return
	if feature.tags.get("tunnel","no")!="no" or feature.tags.get("covered","no")=="yes":return
	var kind:=Surface.line_kind(feature);var o:=Vector2(c.origin.x,c.origin.z);var cells:={}
	var things: Array=c.root.get_meta("water_things",[])
	for line in c._lines(feature.geometry):
		for i in range(1,line.size()):
			var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1]);var long:=a.distance_to(b)
			if long<.5:continue
			var way:=(b-a)/long;var side:=way.orthogonal()*1.2;var n:=ceili(long/2.0);var step:=long/n
			for k in n:
				var p:=a+way*(k*step);var q:=a+way*((k+1)*step);var m:=(p+q)*.5
				if m.x<2 or m.y<2 or m.x>510 or m.y>510:continue
				var rail: float=c.geo.rail_distance(m.x+o.x,m.y+o.y)
				if rail<14.0 or rail>260.0:continue
				var dry:=_dry(c,m)
				var g0:=closure("canal",p.x+o.x,p.y+o.y,0.0,rail,dry);var g1:=closure("canal",q.x+o.x,q.y+o.y,0.0,rail,dry)
				if maxf(g0,g1)<=.05 or not _free(c,m,things):continue
				var wet:=false # (a line through its own mapped water: that has its mat already)
				for water in c.water_levels:
					if c._inside(m,water.geometry):wet=true;break
				if wet:continue
				# x along the line, z across it, up stays up.
				var corners:=[p-side,q-side,q+side,p+side];var lie:=[];var finite:=true
				for r: Vector2 in corners:lie.append(float(c._ground(r.x,r.y)));finite=finite and is_finite(lie[-1])
				if not finite:continue
				var y: float=lie[0]
				for r in 4:lie[r]-=y
				_square_at(cells,Transform3D(Basis(Vector3(way.x*step*.5,0,way.y*step*.5),Vector3.UP,Vector3(side.x,0,side.y)),Vector3(corners[0].x,y+.055,corners[0].y)),lie,[g0*.8,g1*.8,g1*.8,g0*.8],kind,0)
				counts.strips+=1
				if record:placed.append([m+o,maxf(g0,g1),kind,"strip"])
	_flush(c,cells,counts)

static func _square_at(cells: Dictionary,at: Transform3D,lie: Array,cover: Array,kind: int,cap: int) -> void:
	var key:=Vector2i(floori(at.origin.x/(NODE*CELL)),floori(at.origin.z/(NODE*CELL)))
	if not cells.has(key):cells[key]=[]
	cells[key].append([at,lie,cover,kind,cap])

static func _pack(cover: float,more: int) -> float:return float(clampi(roundi(cover*100.0),0,100)+128*more)

static func _flush(c,cells: Dictionary,counts: Dictionary) -> void:
	var o:=Vector2(c.origin.x,c.origin.z);var stands:={}
	for key: Vector2i in cells:
		var items: Array=cells[key];var data:=PackedFloat32Array();data.resize(items.size()*20)
		var centre:=Vector3((key.x+.5)*NODE*CELL,items[0][0].origin.y,(key.y+.5)*NODE*CELL);var n:=0
		for item: Array in items:
			var t: Transform3D=item[0];var at:=t.origin-centre
			for row in 3:
				data[n+row*4]=t.basis.x[row];data[n+row*4+1]=t.basis.y[row];data[n+row*4+2]=t.basis.z[row];data[n+row*4+3]=at[row]
			for k in 4:data[n+12+k]=item[1][k]
			data[n+16]=_pack(item[2][0],item[3]);data[n+17]=_pack(item[2][1],item[4]);data[n+18]=_pack(item[2][2],0);data[n+19]=_pack(item[2][3],0)
			n+=20
			# Real leaves in it, where a train passes near.
			var mid:=t*Vector3(1,0,1);var a:=Vector2(mid.x,mid.z)+o;var rail: float=c.geo.rail_distance(a.x,a.y)
			if rail>LEAF_RAIL:continue
			for k in 2:
				var u:=Verge.hash01(roundi(a.x*2.0),roundi(a.y*2.0),721+k*4);var w:=Verge.hash01(roundi(a.x*2.0),roundi(a.y*2.0),722+k*4)
				var g:=lerpf(lerpf(item[2][0],item[2][1],u),lerpf(item[2][3],item[2][2],u),w)
				var lies:=lerpf(lerpf(item[1][0],item[1][1],u),lerpf(item[1][3],item[1][2],u),w)
				var size:=lerpf(.95,1.6,u)*smoothstep(.0,.5,g) # (it reaches .6 of that to a side: not over the wall at the shore)
				if g<.18 or (int(item[3])<4 and lies<size*.6+.25) or Verge.hash01(roundi(a.x*2.0),roundi(a.y*2.0),723+k*4)>.8:continue
				var p: Vector3=t*Vector3(u*2.0,0,w*2.0)
				if int(item[3])>3:p.y+=lies
				var cell:=Vector2i(floori(p.x/(LEAF_NODE*CELL)),floori(p.z/(LEAF_NODE*CELL)))
				if not stands.has(cell):stands[cell]=[]
				var turn:=Verge.hash01(roundi(a.x*2.0),roundi(a.y*2.0),724+k*4)
				var flowers:=1.0 if turn<.55*smoothstep(.52,.66,Verge.noise(a.x,a.y,26.0,731)) else 0.0
				stands[cell].append([p,turn*TAU*7.0,size,Color(item[3]/15.0,item[4]/63.0,flowers,g)])
		_node(c,"WaterMat",_square,_mat,data,items.size(),true,centre,RANGE+NODE*CELL*.75)
	for cell: Vector2i in stands:
		var items: Array=stands[cell];var data:=PackedFloat32Array();data.resize(items.size()*16);var n:=0
		var centre:=Vector3((cell.x+.5)*LEAF_NODE*CELL,items[0][0].y,(cell.y+.5)*LEAF_NODE*CELL)
		for item: Array in items:
			var b:=Basis(Vector3.UP,item[1]).scaled(Vector3.ONE*float(item[2]));var at: Vector3=item[0]-centre;var custom: Color=item[3]
			for row in 3:
				data[n+row*4]=b.x[row];data[n+row*4+1]=b.y[row];data[n+row*4+2]=b.z[row];data[n+row*4+3]=at[row]
			for k in 4:data[n+12+k]=custom[k]
			n+=16
		counts.leaves+=items.size()
		_node(c,"WaterLeaves",_clump,_leaf,data,items.size(),false,centre,LEAVES+LEAF_NODE*CELL*.75)

static func _node(c,name: String,mesh: ArrayMesh,material: ShaderMaterial,data: PackedFloat32Array,count: int,colours: bool,at: Vector3,range: float) -> void:
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=colours;mm.use_custom_data=true
	mm.mesh=mesh;mm.instance_count=count;mm.buffer=data
	var node:=MultiMeshInstance3D.new();node.name=name;node.set_meta("scenery_kind","water_mat" if colours else "water_leaves")
	node.multimesh=mm;node.material_override=material;node.position=at;node.visibility_range_end=range
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	c.root.add_child(node)
