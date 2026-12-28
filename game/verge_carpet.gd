extends RefCounted
## The raised carpet of weeds beside the line (docs/ground-as-it-is.md): what grows from the ballast's
## edge outwards, on the tile's own 2 m lattice, so it lies on the drawn ground exactly, on the flat
## and on a cutting. One MultiMesh of 2 m squares per 32 m cell; the shader
## (game/shaders/verge_carpet.gdshader) lifts them by the growth's height.
## Everything is worked out at the lattice's points and joined between them: a square meets its
## neighbours, in the next tile too (a point's values depend on its absolute place only).
const Details := preload("res://game/trackside_details.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Flora := preload("res://game/regional_flora.gd")
const Shore := preload("res://game/geographic_shore_cells.gd")
const CELL := 2.0
const N := 257               # lattice points along a tile's side
const NODE := 32.0           # MultiMesh cells (m)
const REACH := 24.0          # m beyond the outer track's centre
const FACES := 40.0          # a cutting's face carries plants this far out
const RANGE := 150.0         # the shader has sunk it by 145 m
const STRIP_DATA := 1000.0   # geographic_scenery_chunk.gd

static var _mesh: ArrayMesh

## A flat 2 m square at 25 cm, with 50 cm and 1 m index sets for farther off.
static func mesh() -> ArrayMesh:
	if _mesh!=null:return _mesh
	var side:=8
	var vertices:=PackedVector3Array();var normals:=PackedVector3Array()
	for z in side+1:
		for x in side+1:
			vertices.append(Vector3(x,0,z)*(CELL/side));normals.append(Vector3.UP)
	var levels:=[]
	for step in [1,2,4]:
		var out:=PackedInt32Array()
		for z in range(0,side,step):
			for x in range(0,side,step):
				var i:=z*(side+1)+x
				var a: int=i;var b: int=i+step;var e: int=i+step+step*(side+1);var d: int=i+step*(side+1)
				out.append_array([a,b,e,a,e,d])
		levels.append(out)
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_INDEX]=levels[0]
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{.02:levels[1],.05:levels[2]})
	m.custom_aabb=AABB(Vector3(-.4,-7,-.4),Vector3(2.8,14.5,2.8)) # a cutting's face within one square
	_mesh=m
	return m

## What is known of one lattice point: how high it grows (m), what (0 creepers, .5 grass, 1 straw),
## metres beyond the outer track's centre, and the ground's height there.
var cover:=PackedFloat32Array()
var kind:=PackedFloat32Array()
var reach:=PackedFloat32Array()
var ground:=PackedFloat32Array()
var steep:=PackedFloat32Array()
var _known:=PackedByteArray()
var _clear:=PackedByteArray() # nothing stands there and no track is near
var c
var geo
var origin2:=Vector2.ZERO
var busy:=[]
var flat:=false   # tests: a synthetic land has no rendered terrain
var Growth
var _regional:=false

func _init(chunk,discs: Array,growth,synthetic: bool) -> void:
	c=chunk;geo=c.geo;busy=discs;Growth=growth;flat=synthetic
	origin2=Vector2(c.origin.x,c.origin.z)

	cover.resize(N*N);kind.resize(N*N);reach.resize(N*N);ground.resize(N*N);steep.resize(N*N)
	_clear.resize(N*N);_known.resize(N*N);_heights.resize(N*N);_heights_known.resize(N*N)
	_regional=not c.flora.is_empty()
	_walls()
	yards=c.root.get_meta("yard_ground") if c.root.has_meta("yard_ground") else null

## Behind a boundary wall that stands before a real house (game/railway_walls.gd leaves its panels in
## `railway_walls`: a, b its top, out towards the track) the land is the house's: nothing of the
## railway's growth there.
var walled:=PackedByteArray()
var yards # game/yard_ground.gd: nothing grows in a swept yard
func _walls() -> void:
	walled.resize(N*N)
	for w: Dictionary in c.root.get_meta("railway_walls",[]):
		var a:=Vector2(w.a.x,w.a.z);var b:=Vector2(w.b.x,w.b.z)
		var out:=Vector2(w.out.x,w.out.z).normalized();var along:=b-a;var long:=along.length_squared()
		if long<.01:continue
		var box:=Rect2(a+out*.3,Vector2.ZERO).expand(b+out*.3).expand(a-out*FACES).expand(b-out*FACES)
		for iz in range(maxi(ceili(box.position.y/CELL),0),mini(floori(box.end.y/CELL),N-1)+1):
			for ix in range(maxi(ceili(box.position.x/CELL),0),mini(floori(box.end.x/CELL),N-1)+1):
				var p:=Vector2(ix,iz)*CELL-a
				var t:=p.dot(along)/long
				if t>=-.05 and t<=1.05 and p.dot(out)<.3:walled[iz*N+ix]=1
func behind_wall(p: Vector2) -> bool:
	return walled[clampi(roundi(p.y/CELL),0,N-1)*N+clampi(roundi(p.x/CELL),0,N-1)]==1

## Growth.noise with the lattice's hashes kept: the same values, a quarter of the time.
var _lattices:={}
func _noise(x: float,z: float,scale: float,salt: int) -> float:
	var kept=_lattices.get(salt)
	if kept==null:
		var side:=int(520.0/scale)+4
		var values:=[];values.resize(side*side);values.fill(-1.0) # (an Array: written in place)
		kept=[floori((origin2.x-2.0)/scale),floori((origin2.y-2.0)/scale),side,values]
		_lattices[salt]=kept
	var u:=x/scale;var v:=z/scale
	var i:=floori(u);var j:=floori(v)
	var side: int=kept[2]
	var at: int=(j-kept[1])*side+i-kept[0]
	if i<kept[0] or j<kept[1] or i-kept[0]>side-2 or j-kept[1]>side-2:return Growth.noise(x,z,scale,salt)
	var values: Array=kept[3]
	if values[at]<0.0 or values[at+1]<0.0 or values[at+side]<0.0 or values[at+side+1]<0.0:
		for dj in 2:
			for di in 2:values[at+dj*side+di]=Growth.hash01(i+di,j+dj,salt)
	var fu:=u-i;var fv:=v-j
	fu=fu*fu*(3.0-2.0*fu);fv=fv*fv*(3.0-2.0*fv)
	return lerpf(lerpf(values[at],values[at+1],fu),lerpf(values[at+side],values[at+side+1],fu),fv)

## verge_growth.gd fields, path_width, gap_at and kind_at through the kept lattices.
func fields(x: float,z: float) -> Vector4:
	return Vector4(_noise(x,z,58.0,11)*.7+_noise(x,z,17.0,12)*.3,_noise(x,z,93.0,21)*.75+_noise(x,z,23.0,22)*.25,
		_noise(x,z,37.0,31)*.65+_noise(x,z,11.0,32)*.35,_noise(x,z,29.0,41))
func path_width(x: float,z: float) -> float:
	return lerpf(.10,1.7,smoothstep(.48,.78,_noise(x,z,31.0,51)*.75+_noise(x,z,7.0,52)*.25))
func gap_at(x: float,z: float) -> float:return smoothstep(.62,.80,_noise(x,z,6.5,71))
func kind_at(x: float,z: float,f: Vector4,dry: float) -> float:return Growth.kind_of(_noise(x,z,19.0,81),f,dry)
## The fields at the middle of a 4 m square of the tile, once each.
var _square_fields:={}
func square_fields(p: Vector2) -> Vector4:
	var key:=int(p.y*.25)*128+int(p.x*.25)
	var f=_square_fields.get(key)
	if f==null:
		f=fields(floorf(p.x*.25)*4.0+2.0+origin2.x,floorf(p.y*.25)*4.0+2.0+origin2.y)
		_square_fields[key]=f
	return f

func _strip(p: Vector2) -> Vector2:
	return c._strip_uv2_at(p) if c.strip_uv2.size()==65*65 else c._strip_at(p)

## The drawn ground at a lattice point (geographic_scenery_chunk.gd _terrain and _shore_cell).
var _heights:=PackedFloat32Array()
var _heights_known:=PackedByteArray()
func _height(ix: int,iz: int) -> float:
	var i:=iz*N+ix
	if _heights_known[i]==0:
		_heights_known[i]=1;_heights[i]=_height_of(ix,iz)
	return _heights[i]

func _height_of(ix: int,iz: int) -> float:
	var p:=Vector2(ix*CELL,iz*CELL)
	if flat:return Details._h(c,p.x,p.y)
	var cx:=mini(ix>>2,63);var cz:=mini(iz>>2,63)
	var u:=ix/4.0-cx;var v:=iz/4.0-cz
	if (u==0.0 or u==1.0) and (v==0.0 or v==1.0):return c._ground(p.x,p.y)
	# A fine square on every side of the point: its own sample. Else the coarse triangle.
	var fine:=true
	for s: Vector2i in ([Vector2i(cx,cz)] if u>0 and v>0 else ([Vector2i(cx,cz),Vector2i(cx-1,cz)] if v>0 else [Vector2i(cx,cz),Vector2i(cx,cz-1)])):
		if s.x<0 or s.y<0 or not Shore.refined(c,Vector2(s.x*8,s.y*8)):fine=false;break
	if fine:return c._ground(p.x,p.y)
	var a: float=c._ground(cx*8,cz*8);var d: float=c._ground(cx*8+8,cz*8+8)
	if u>=v:
		var b: float=c._ground(cx*8+8,cz*8)
		return a+(b-a)*u+(d-b)*v
	var e: float=c._ground(cx*8,cz*8+8)
	return a+(e-a)*v+(d-e)*u

func _at(ix: int,iz: int) -> int:
	var i:=iz*N+ix
	if _known[i]:return i
	_known[i]=1
	var p:=Vector2(ix*CELL,iz*CELL)
	ground[i]=_height(ix,iz)
	var strip:=_strip(p)
	if strip.y<900.0:return i
	var r:=absf(strip.x)-maxf(strip.y-STRIP_DATA,0.0)
	reach[i]=clampf(r,0.0,40.0)
	if r>FACES+3.0:return i
	# What grows here is known also where nothing does: the squares and plants beside it read it
	# (left at nought, every edge of the dry growth was bright green creepers).
	var q:=p+origin2
	var dry:=0.0;var forest:=0.0
	if _regional:
		var w: Dictionary=Flora.at(c.flora,minf(p.x,511.9),minf(p.y,511.9))
		dry=clampf(float(w.dry)*.5+float(w.tn)*.45,0,1);forest=float(w.forest)
	var f: Vector4=fields(q.x,q.y)
	var plain:=kind_at(q.x,q.y,f,dry)
	kind[i]=lerpf(plain,1.0,dry*.8)
	if r<3.2 or r>FACES or walled[i]==1:return i
	if yards!=null and yards.inside(p)>-.6:return i
	# Steep faces: laterite shows between patches of growth, more near the foot and the crest.
	var hx:=_height(mini(ix+1,N-1),iz)-_height(maxi(ix-1,0),iz)
	var hz:=_height(ix,mini(iz+1,N-1))-_height(ix,maxi(iz-1,0))
	var s:=sqrt(hx*hx+hz*hz)/(4.0*CELL*.5)
	steep[i]=s
	var out:=lerpf(REACH,FACES,smoothstep(.22,.45,s))
	if r>out:return i
	if forest>.3:return i
	var land: int=c._class_at(minf(p.x,511.9),minf(p.y,511.9))
	if land in [4,5]:return i # water and sand (roads and houses keep their own room, below)
	var edge: float=3.3+path_width(q.x,q.y)
	var grown:=smoothstep(edge-.35,edge+1.3,r)*(1.0-smoothstep(out-7.0,out,r))
	if land==2: # beyond the bank's foot a crop stays open; the rough edge of a field is grown over
		var qx:=floorf(p.x/8.0)*8.0;var qz:=floorf(p.y/8.0)*8.0
		if c._class_at(qx,qz)==2 and c._class_at(minf(qx+8,511),qz)==2 and c._class_at(qx,minf(qz+8,511))==2 and c._class_at(minf(qx+8,511),minf(qz+8,511))==2:
			grown*=1.0-smoothstep(edge+4.0,edge+8.0,r)
	grown*=1.0-smoothstep(.66,.80,f.z)*.82                   # cleared by houses and lanes, cut or grazed
	grown*=1.0-gap_at(q.x,q.y)*.75
	# Dry country: thin, in patches, the soil between.
	grown*=lerpf(1.0,smoothstep(.36,.66,_noise(q.x,q.y,5.0,83))*.75,smoothstep(.15,.8,dry))
	if grown<=.02:return i
	# The rows' and drifts' height.
	var tall:=lerpf(.24,.80,_noise(q.x,q.y,11.0,61)*.6+f.w*.4)
	# Between the drifts of taller plants (verge_growth.gd _plant) a low mat, not empty cushions.
	tall*=lerpf(.34,1.15,smoothstep(.34,.66,_noise(q.x,q.y,3.7,87)))
	if s>.45 and s<.9:grown*=lerpf(1.0,smoothstep(.44,.62,_noise(q.x,q.y,4.2,85)),smoothstep(.45,.85,s))
	if grown<=.02:return i
	if not Details._track_clear(geo,Vector3(q.x,0,q.y),.35):return i
	# Beside a road, a wall or a house: low enough not to come up through them (the squares join points
	# 2 m apart), the plants stand there all the same.
	var beside:=false
	if not c.occupancy.clear(p,2.05):
		if not c.occupancy.clear(p,1.05):return i
		beside=true
	if StationSites.contains(geo.station_sites,q.x,q.y,2.0):return i
	for b: Vector3 in busy:
		if Vector2(b.x,b.y).distance_squared_to(p)<(b.z+1.0)*(b.z+1.0):return i
	if not is_finite(ground[i]):return i
	tall*=lerpf(1.0,.6,smoothstep(12.0,18.0,r)*(1.0-smoothstep(.10,.25,s))) # lower under the gardens' trees
	_clear[i]=1
	# On a slope a skin of creepers, not a cushion; steeper than 45 degrees plants only (verge_growth.gd _face).
	tall*=lerpf(1.0,.32,smoothstep(.4,.85,s))
	grown*=1.0-smoothstep(.80,1.05,s)
	if grown<=.02:return i
	cover[i]=minf(tall*grown,.10) if beside else tall*grown
	kind[i]=lerpf(plain,1.0,dry*(1.0-smoothstep(.15,.7,grown))*.8) # yellow before it is bare
	return i

## The points of the faces steeper than about 45 degrees: [ix, iz, downhill (x, z), how much grows there].
## The growth keeps to gullies: they run from top to foot, some 5 m apart along the face.
func faces() -> Array:
	var out:=[]
	for iz in range(1,N-1):
		for ix in range(1,N-1):
			var i:=iz*N+ix
			if steep[i]<.85 or reach[i]<4.5 or not _clear[i]:continue
			var down:=Vector2(_height(ix-1,iz)-_height(ix+1,iz),_height(ix,iz-1)-_height(ix,iz+1))
			if down.length_squared()<.01:continue
			var x:=ix*CELL+origin2.x;var z:=iz*CELL+origin2.y
			var g:=smoothstep(.58,.72,_noise(floorf(x/16.0)*16.0,z,5.2,85) if absf(down.x)>absf(down.y) else _noise(x,floorf(z/16.0)*16.0,5.2,85))
			out.append([ix,iz,down.normalized(),g])
	return out

## The upper edges of steep faces, for what hangs over them: [ix, iz, downhill (x, z)].
func crests() -> Array:
	var out:=[]
	for iz in range(1,N-1):
		for ix in range(1,N-1):
			var i:=iz*N+ix
			if steep[i]<.75 or reach[i]<4.5:continue
			var down:=Vector2(ground[i-1]-ground[i+1],ground[i-N]-ground[i+N])
			if down.length_squared()<.01 or ground[i-1]==0.0 or ground[i+1]==0.0 or ground[i-N]==0.0 or ground[i+N]==0.0:continue
			down=down.normalized()
			var above:=i-roundi(down.x)-roundi(down.y)*N
			if not _known[above] or steep[above]>.5*steep[i]+.12:continue
			out.append([ix,iz,down])
	return out

## The slope of an 8 m square, roughly.
func _slope8(x8: int,z8: int) -> float:
	var a:=_height(x8*4,z8*4);var b:=_height(x8*4+4,z8*4);var d:=_height(x8*4,z8*4+4);var e:=_height(x8*4+4,z8*4+4)
	return maxf(maxf(absf(a-b),absf(d-e)),maxf(absf(a-d),absf(b-e)))/8.0

## The ground at a tile-local place, as the carpet has it.
func height(p: Vector2) -> float:
	var u:=clampf(p.x/CELL,0,N-1.001);var v:=clampf(p.y/CELL,0,N-1.001)
	var ix:=int(u);var iz:=int(v);u-=ix;v-=iz
	var a:=_height(ix,iz);var b:=_height(ix+1,iz);var d:=_height(ix,iz+1);var e:=_height(ix+1,iz+1)
	return lerpf(lerpf(a,b,u),lerpf(d,e,u),v)

## Fills the tile. Returns the squares with something growing in them: [ix, iz].
func build() -> Array:
	var out:=[]
	# How far beyond the outer track each 8 m point is; far from any line at once out.
	var far:=PackedFloat32Array();far.resize(65*65)
	var given: bool=c.strip_uv2.size()==65*65
	for k in 65*65:
		var s: Vector2=c.strip_uv2[k] if given else _strip(Vector2(k%65,k/65)*8.0)
		far[k]=absf(s.x)-maxf(s.y-STRIP_DATA,0.0) if s.y>=900.0 else INF
	for z8 in 64:
		for x8 in 64:
			var k8:=z8*65+x8
			var r:=minf(minf(far[k8],far[k8+1]),minf(far[k8+65],far[k8+66]))
			if r>FACES or (r>REACH and _slope8(x8,z8)<=.22):continue
			for iz in range(z8*4,z8*4+4):
				for ix in range(x8*4,x8*4+4):
					var most:=maxf(maxf(cover[_at(ix,iz)],cover[_at(ix+1,iz)]),maxf(cover[_at(ix,iz+1)],cover[_at(ix+1,iz+1)]))
					if most>.015:out.append(Vector2i(ix,iz))
	return out

static func pack(height: float,what: float,r: float) -> float:
	return float(clampi(roundi(height*100.0),0,127)+128*clampi(roundi(what*63.0),0,63)+8192*clampi(roundi(r*20.0),0,1023))

func flush(squares: Array,material: Material) -> int:
	var cells:={}
	for q: Vector2i in squares:
		var key:=Vector2i(q.x>>4,q.y>>4)
		if not cells.has(key):cells[key]=[]
		cells[key].append(q)
	for key: Vector2i in cells:
		var items: Array=cells[key]
		var data:=PackedFloat32Array();data.resize(items.size()*20)
		var centre:=Vector3(key.x*NODE+NODE*.5,0,key.y*NODE+NODE*.5)
		var i0: Vector2i=items[0]
		centre.y=ground[i0.y*N+i0.x]
		var n:=0
		for q: Vector2i in items:
			var a:=q.y*N+q.x;var b:=a+1;var d:=a+N;var e:=d+1
			var y:=ground[a]
			data[n]=1.0;data[n+5]=1.0;data[n+10]=1.0
			data[n+3]=q.x*CELL-centre.x;data[n+7]=y-centre.y;data[n+11]=q.y*CELL-centre.z
			var k:=n+13
			for i: int in [b,e,d]:data[k]=ground[i]-y;k+=1
			for i: int in [a,b,e,d]:data[k]=pack(cover[i],kind[i],reach[i]);k+=1
			n+=20
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.use_custom_data=true
		mm.mesh=mesh();mm.instance_count=items.size();mm.buffer=data
		var node:=MultiMeshInstance3D.new()
		node.name="VergeCarpet_%d_%d" % [key.x,key.y]
		node.set_meta("scenery_kind","verge_carpet")
		node.multimesh=mm;node.material_override=material;node.position=centre
		node.visibility_range_end=RANGE+NODE*.75
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		c.root.add_child(node)
	return cells.size()
