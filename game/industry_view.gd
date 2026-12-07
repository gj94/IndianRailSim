extends RefCounted
## The big works beside the Palakkad line, from ghat.json's `industry` list
## (docs/tamil-nadu-look.md): the cement works at Walayar (Malabar Cements) and
## Madukkarai (ACC) with their preheater tower, kiln, silos, conveyor galleries and
## stack; the steel-portal sheds of the Kanjikode industrial area, the Kinfra
## textile park and the rest. Silhouettes to read from the train, cheap at distance:
## everything goes into the tile's architecture batch (near tiles) or one mesh per
## 512 m far-terrain patch, each element drawn by the tile its centre falls in.
## Reconstruction: the data give a point, an area and a kind of look, not outlines.
const Tamil := preload("res://game/tamil_towns.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const GHAT := "res://data/routes/kerala_palakkad/ghat.json"
const WALL := 1.0/15.0
const METAL := 3.0/15.0
const GLASS := 4.0/15.0
const PLAIN := 8.0/15.0
const CEMENT := Color(.70,.69,.65)
const DUST := Color(.62,.60,.56)

static var _lock := Mutex.new()
static var _sites: Array = []      # {name, kind ("cement"/"sheds"), point: Vector2, area}
static var _loaded := false
static var _layouts := {}          # site index -> Array of elements (absolute)

static func _load() -> void:
	if _loaded:return
	_loaded=true
	if not FileAccess.file_exists(GHAT):return
	var data=JSON.parse_string(FileAccess.get_file_as_string(GHAT))
	if not data is Dictionary:return
	var plants: Array=[]
	var rest: Array=[]
	for item: Dictionary in data.get("industry",[]):
		var name: String=str(item.get("name",""))
		if name.ends_with(" R F") or str(item.get("landuse",""))=="quarry":continue
		var point:=Vector2(float(item.point[0]),float(item.point[1]))
		var area: float=float(item.get("area_m2",0))
		var cement: bool=str(item.get("look","")).begins_with("grey: tall preheater")
		if cement and area>=100000:plants.append({name=name,kind="cement",point=point,area=area})
		else:rest.append({name=name,kind="sheds",point=point,area=area,cement=cement})
	_sites=plants
	for item: Dictionary in rest:
		# Small cement-company parts beside a plant are that plant.
		var near_plant:=false
		for plant: Dictionary in plants:
			if item.cement and plant.point.distance_to(item.point)<1500:near_plant=true
		if near_plant or item.area<1500:continue
		_sites.append(item)

static func sites() -> Array:
	_lock.lock();_load();_lock.unlock()
	return _sites

static func _h(a: float,b: float,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(a*4.0),roundi(b*4.0),salt)),100000))/100000.0

## Elements of one site in absolute metres: {kind, at: Vector2, along: Vector2,
## size: Vector3, base: float}. Laid out once (the railway clearance needs geo).
static func layout(geo,index: int) -> Array:
	_lock.lock()
	if _layouts.has(index):
		var cached: Array=_layouts[index];_lock.unlock();return cached
	_lock.unlock()
	var site: Dictionary=sites()[index]
	var out: Array=_cement(geo,site) if site.kind=="cement" else _sheds(geo,site)
	_lock.lock();_layouts[index]=out;_lock.unlock()
	return out

## Unit vector away from the railway at p, and the distance.
static func _away(geo,p: Vector2) -> Vector3:
	var d: float=geo.nearest_rail(p.x,p.y).distance
	var g:=Vector2(geo.nearest_rail(p.x+4,p.y).distance-geo.nearest_rail(p.x-4,p.y).distance,
		geo.nearest_rail(p.x,p.y+4).distance-geo.nearest_rail(p.x,p.y-4).distance)
	if not g.is_finite() or g.length()<.001:g=Vector2.RIGHT
	g=g.normalized()
	return Vector3(g.x,g.y,d)

static func _clear(geo,at: Vector2,radius: float) -> bool:
	if geo.nearest_rail(at.x,at.y).distance<radius+18.0:return false
	var stations=geo.get("station_sites")
	if stations!=null and StationSites.contains(stations,at.x,at.y,radius+10):return false
	return true

static func _cement(geo,site: Dictionary) -> Array:
	var p: Vector2=site.point
	# Keep the works back from the railway (the data's point is the site's middle).
	for k in 40:
		var a:=_away(geo,p)
		if a.z>=150.0:break
		p+=Vector2(a.x,a.y)*maxf(5.0,150.0-a.z)
	var a:=_away(geo,p)
	var away:=Vector2(a.x,a.y)
	var along:=Vector2(-away.y,away.x)
	var out: Array=[]
	var add:=func(kind: String,offset: Vector2,size: Vector3,dir: Vector2=along) -> void:
		var at: Vector2=p+along*offset.x+away*offset.y
		if _clear(geo,at,maxf(size.x,size.z)*.5):out.append({kind=kind,at=at,along=dir,size=size})
	# Preheater tower with its cyclone stacks, the kiln running from its foot, the
	# clinker cooler, raw mill, a row of silos, the packing plant, the stack.
	add.call("tower",Vector2(0,0),Vector3(16,78,16))
	add.call("kiln",Vector2(36,4),Vector3(62,4.6,4.6))
	add.call("block",Vector2(74,4),Vector3(18,14,16))
	add.call("block",Vector2(-30,-6),Vector3(26,30,22))
	for k in 5:add.call("silo",Vector2(-24+k*17.0,48),Vector3(15,42,15))
	add.call("block",Vector2(30,80),Vector3(46,12,22))
	add.call("stack",Vector2(14,-20),Vector3(5,90,5))
	add.call("gallery",Vector2(-24,48),Vector3(0,40,0))
	add.call("gallery",Vector2(40,80),Vector3(0,12,0))
	return out

static func _sheds(geo,site: Dictionary) -> Array:
	var p: Vector2=site.point
	var a:=_away(geo,p)
	var away:=Vector2(a.x,a.y)
	var along:=Vector2(-away.y,away.x)
	var side: float=clampf(sqrt(float(site.area))*.8,30.0,700.0)
	var count:=clampi(int(float(site.area)/9000.0),1,9)
	var cols:=ceili(sqrt(count))
	var out: Array=[]
	for k in count:
		var u:=(k%cols+.5)/cols-.5;var v:=(k/cols+.5)/cols-.5
		var at:=p+along*u*side+away*v*side
		var roll:=_h(at.x,at.y,7)
		var size:=Vector3(lerpf(28,64,roll),lerpf(8,13,_h(at.y,at.x,11)),lerpf(18,34,fmod(roll*7.3,1.0)))
		size.x=minf(size.x,side/cols*.9+12);size.z=minf(size.z,side/cols*.8+10)
		if _clear(geo,at,maxf(size.x,size.z)*.5):out.append({kind="shed",at=at,along=along,size=size})
	if float(site.area)>60000:
		var at:=p+away*side*.3
		if _clear(geo,at,3):out.append({kind="stack",at=at,along=along,size=Vector3(3,34,3)})
	return out

# --- the hooks -------------------------------------------------------------------

## A 512 m tile (detailed or landscape): register the works' footprints (so homes
## keep out) and draw the elements whose centre is in this tile. Cheap where none.
static func add(c) -> int:
	if Tamil.OFF:return 0
	var origin:=Vector2(c.origin.x,c.origin.z)
	var rect:=Rect2(origin-Vector2(150,150),Vector2(812,812))
	var drawn:=0
	var all:=sites()
	for i in all.size():
		var site: Dictionary=all[i]
		if not rect.grow(900).has_point(site.point):continue
		for e: Dictionary in layout(c.geo,i):
			if not rect.has_point(e.at):continue
			var local: Vector2=e.at-origin
			var reach: float=maxf(e.size.x,e.size.z)*.5+4.0
			if e.kind!="gallery":
				c.occupancy.add_polygon(_square(local,e.along,Vector2(e.size.x+8,e.size.z+8)),1.0,"industry")
			if local.x<0 or local.y<0 or local.x>=512 or local.y>=512:continue
			if _on_road(c,local,reach):continue
			_draw(c.batch,c.geo,e,Vector3(origin.x,0,origin.y),false)
			drawn+=1
	return drawn

## A far-terrain patch: the same elements, simplified, into one mesh on the patch.
static func add_far(c,patch: Node3D) -> int:
	if Tamil.OFF:return 0
	var origin:=Vector2(c.origin.x,c.origin.z)
	var rect:=Rect2(origin,Vector2(512,512))
	var builder:=MeshBuilder.new()
	var drawn:=0
	var all:=sites()
	for i in all.size():
		if not rect.grow(900).has_point(all[i].point):continue
		for e: Dictionary in layout(c.geo,i):
			if not rect.has_point(e.at) or e.kind=="gallery":continue
			_draw(builder,c.geo,e,Vector3(origin.x,0,origin.y),true)
			drawn+=1
	if drawn>0:builder.finish(patch,c.materials,"Industry")
	return drawn

static func _square(centre: Vector2,along: Vector2,size: Vector2) -> PackedVector2Array:
	var across:=Vector2(-along.y,along.x)
	var ring:=PackedVector2Array()
	for k in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
		ring.append(centre+along*k.x*size.x+across*k.y*size.y)
	return ring

static func _on_road(c,p: Vector2,reach: float) -> bool:
	for feature in c.tile_features:
		if feature.kind!="road":continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				if Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)<reach:return true
	return false

static func _c(colour: Color,category: float) -> Color:
	return Color(colour.r,colour.g,colour.b,category)

## One element into a builder, in coordinates relative to `origin`.
static func _draw(batch,geo,e: Dictionary,origin: Vector3,far: bool) -> void:
	var at: Vector2=e.at
	var along: Vector2=e.along
	var across:=Vector2(-along.y,along.x)
	var size: Vector3=e.size
	var low:=INF
	for k in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5),Vector2.ZERO]:
		var q: Vector2=at+along*k.x*size.x+across*k.y*size.z
		low=minf(low,geo.ground_at(q.x,q.y))
	if not is_finite(low):return
	var base:=Vector3(at.x,low-1.0,at.y)-origin
	var x:=Vector3(along.x,0,along.y);var z:=Vector3(across.x,0,across.y)
	if x.cross(Vector3.UP).dot(z)<0:z=-z
	var basis:=Basis(x,Vector3.UP,x.cross(Vector3.UP))
	var grey:=_c(CEMENT,WALL)
	match e.kind:
		"tower":
			# Concrete core, steel frame floors and cyclone drums up its side.
			batch.box("architecture",base+Vector3.UP*size.y*.5,Vector3(size.x*.7,size.y,size.z*.7),grey,basis)
			for k in 6:
				var y:=10.0+k*11.0
				batch.box("architecture",base+Vector3.UP*y,Vector3(size.x,1.2,size.z),_c(Color(.48,.47,.45),METAL),basis)
			batch.box("architecture",base+Vector3.UP*(size.y+3.0),Vector3(size.x*.8,6.0,size.z*.8),_c(DUST,WALL),basis)
			if not far:
				for s in [-1.0,1.0]:
					Tamil.cylinder(batch,"architecture",base+basis.z*s*size.z*.52+Vector3.UP*20.0,2.6,size.y-24.0,_c(Color(.58,.57,.54),METAL),8,true)
		"kiln":
			# The rotary kiln: a long drum on piers, rising gently to the tower.
			var a:=base+Vector3.UP*5.0-x*size.x*.5;var b:=base+Vector3.UP*9.0+x*size.x*.5
			batch.beam("architecture",a,b,size.y,_c(Color(.42,.40,.38),METAL),size.z)
			for k in 4:
				var p:=a.lerp(b,(k+.5)/4.0)
				batch.box("architecture",Vector3(p.x,(base.y+p.y)*.5,p.z),Vector3(3.0,p.y-base.y,4.0),grey,basis)
		"silo":
			Tamil.cylinder(batch,"architecture",base,size.x*.5,size.y,_c(CEMENT.lightened(.06),WALL),8 if far else 12,true)
			if not far:batch.box("architecture",base+Vector3.UP*(size.y+1.6),Vector3(size.x*.5,3.2,size.x*.5),_c(DUST,WALL),basis)
		"stack":
			Tamil.cylinder(batch,"architecture",base,size.x*.5,size.y,_c(Color(.74,.72,.68),WALL),8,false)
			if not far:Tamil.cylinder(batch,"architecture",base+Vector3.UP*(size.y-6.0),size.x*.5+.15,1.4,_c(Color(.70,.16,.12),PLAIN),8,false)
		"gallery":
			# An inclined conveyor gallery up to the top of a silo row or the tower.
			var a:=base+Vector3.UP*2.0-z*6.0+x*20.0
			var b:=base+Vector3.UP*size.y-z*40.0
			batch.beam("architecture",a,b,2.6,_c(Color(.55,.55,.53),METAL),2.6)
		"block":
			batch.box("architecture",base+Vector3.UP*size.y*.5,Vector3(size.x,size.y,size.z),_c(DUST,WALL),basis)
			if not far:batch.box("architecture",base+Vector3.UP*(size.y*.62),Vector3(size.x+.1,2.0,size.z+.1),Color(.12,.16,.18,GLASS),basis)
		"shed":
			_shed(batch,base,basis,size,far,_h(at.x,at.y,17))

## A steel-portal shed: cladding walls on a brick dado, a shallow gable roof,
## a band of glazing and roller doors on the long side.
static func _shed(batch,base: Vector3,basis: Basis,size: Vector3,far: bool,roll: float) -> void:
	var x:=basis.x;var z:=basis.z
	var h:=size.y
	var clad: Color=[Color(.70,.72,.72),Color(.58,.64,.70),Color(.78,.76,.70),Color(.60,.66,.60)][int(roll*4.0)%4]
	batch.box("architecture",base+Vector3.UP*(h*.5+.5),Vector3(size.x,h+1.0,size.z),_c(clad,METAL),basis)
	var top:=base+Vector3.UP*(h+1.0)
	var ridge:=top+Vector3.UP*size.z*.12
	var roof:=_c(Color(.62,.63,.62) if roll>.3 else Color(.30,.42,.56),METAL)
	for s in [-1.0,1.0]:
		var e0: Vector3=top-x*(size.x*.5+.4)+z*s*(size.z*.5+.5);var e1: Vector3=top+x*(size.x*.5+.4)+z*s*(size.z*.5+.5)
		var r0:=ridge-x*(size.x*.5+.4);var r1:=ridge+x*(size.x*.5+.4)
		var n: Vector3=(e1-e0).cross(r0-e0).normalized()
		if n.y<0:n=-n
		batch.quad("architecture",e0,e1,r1,r0,n,roof)
		batch.triangle("architecture",top+x*s*size.x*.5-z*size.z*.5,top+x*s*size.x*.5+z*size.z*.5,ridge+x*s*size.x*.5,x*s,_c(clad,METAL))
	# Brick dado and the glazing band: kept in the far patches too, so a distant
	# shed reads as a factory and not as a plain grey block.
	batch.box("architecture",base+Vector3.UP*1.4,Vector3(size.x+.1,1.8,size.z+.1),_c(Color(.55,.30,.22),PLAIN),basis)
	batch.box("architecture",base+Vector3.UP*(h-.8),Vector3(size.x+.06,1.1,size.z+.06),Color(.14,.18,.20,GLASS),basis)
	if far:return
	for k in maxi(1,int(size.x/18.0)):
		var dx:=((k+.5)/maxi(1,int(size.x/18.0))-.5)*size.x
		batch.box("architecture",base+x*dx-z*(size.z*.5)+Vector3.UP*3.0,Vector3(4.5,5.0,.12),_c(Color(.42,.44,.45),METAL),basis)
