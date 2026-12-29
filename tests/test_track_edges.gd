extends RefCounted
## What grows wild beside the line and on still water (game/track_edges.gd, sight_lines.gd, water_mat.gd,
## docs/track-edges.md) on a straight line across some tiles. The same over the whole real map, from every signal, board
## and gate: tools/check_track_edges.gd -- --all (some minutes).
const Edges := preload("res://game/track_edges.gd")
const Sight := preload("res://game/sight_lines.gd")
const Mats := preload("res://game/water_mat.gd")
const Trees := preload("res://game/tree_models.gd")
const Chunk := preload("res://game/geographic_scenery_chunk.gd")
const Occupancy := preload("res://game/geographic_scenery_occupancy.gd")
const RAIL_Z := 200.0
const ROAD_X := 300.0        # a road across the first tile
const STATION_X := 1300.0    # a station's site in the third

class Land:
	var station_sites := {}
	var vegetation_clearance
	var segments := []
	var rail_bins := {}
	func _init() -> void:
		vegetation_clearance=Occupancy.new();vegetation_clearance.add_road(Vector2(-600,RAIL_Z),Vector2(3000,RAIL_Z),3.15)
		for i in 144:
			var x:=-600.0+i*25.0
			segments.append({a=Vector3(x,4,RAIL_Z),b=Vector3(x+25,4,RAIL_Z),s=20000.0+x,end_s=20025.0+x,bridge=false})
			for cx in range(floori(x/256.0),floori((x+25)/256.0)+1):
				var key:=Vector2i(cx,0)
				if not rail_bins.has(key):rail_bins[key]=[]
				rail_bins[key].append(i)
		station_sites[Vector2i(2,0)]=[{id="TST",code="TST",centre=Vector3(STATION_X,4,RAIL_Z),basis=Basis.IDENTITY,extent=Vector2(200,60),solid_centre=Vector3(STATION_X,4,RAIL_Z),solid_extent=Vector2(200,60)}]
	func ground_at(_x: float,_z: float) -> float:return 3.4
	func height_at(_x: float,_z: float) -> float:return 3.4
	func rail_distance(_x: float,z: float) -> float:return absf(z-RAIL_Z)
	func nearest_rail(x: float,z: float) -> Dictionary:return {distance=absf(z-RAIL_Z),s=20000.0+x,height=4.0,bridge=false}
	func bridge_at(_s: float) -> Dictionary:return {}

class Shelf:
	var placements := {}
	var catalog := {}
	func place(_kind,_at,_turn=0.0,_scale=Vector3.ONE) -> void:pass
	func _put(_kind,_at,_turn,_scale) -> void:pass

func _chunk(land: Land,x: int) -> Chunk:
	var c:=Chunk.new(land,{},null)
	c.origin=Vector3(x*512,0,0);c.mask.resize(4096);c.mask.fill(1);c.root=Node3D.new();c.library=Shelf.new()
	return c

func _plants(land: Land,x: int,road:=false) -> Array:
	var c:=_chunk(land,x)
	if road:c.mapped_road_clearance.add_road(Vector2(ROAD_X,0),Vector2(ROAD_X,512),3.5)
	Edges.record=true;Edges.add(c);Edges.record=false
	var out: Array=c.root.get_meta("track_edges_placed",[])
	c.root.free();return out

func test_edges_keep_their_distance() -> Variant:
	Sight.clear()
	var land:=Land.new();var all:=0
	for x in 4:
		var plants:=_plants(land,x,x==0);all+=plants.size()
		for item: Array in plants:
			var p: Vector2=item[1];var half: float=item[3]
			if absf(p.y-RAIL_Z)-half<4.7:return "%s %.1f m from the track, %.1f m to a side" % [item[0],absf(p.y-RAIL_Z),half]
			if x==0 and absf(p.x-ROAD_X)-half<3.5:return "%s on the road at %s" % [item[0],p]
			if absf(p.x-STATION_X)<100 and absf(p.y-RAIL_Z)<60:return "%s in the station at %s" % [item[0],p]
			if absf(p.y-RAIL_Z)<6.5 and float(item[4])>3.4+2.2:return "%s stands %.1f m high beside the path" % [item[0],float(item[4])-3.4]
	return true if all>300 else "only %d plants along 2 km" % all

func test_edges_are_the_same_again_and_uneven() -> Variant:
	Sight.clear()
	var land:=Land.new();var a:=_plants(land,1);var b:=_plants(land,1)
	if a!=b:return "a tile built twice differs: %d and %d plants" % [a.size(),b.size()]
	var by:={};for x in [0,1,3]:
		for item: Array in _plants(land,x):by[floori(item[1].x/32.0)]=int(by.get(floori(item[1].x/32.0),0))+1
	var counts:=[];for k in 64:
		if k<32 or k>=48:counts.append(int(by.get(k,0)))
	counts.sort()
	return true if counts[4]*4<=counts[-5] else "the growth is even: from %d to %d plants in 32 m" % [counts[4],counts[-5]]

func test_nothing_hides_a_gate_from_the_cab() -> Variant:
	var land:=Land.new();Sight.clear()
	var free:=_plants(land,1).size()
	var target:=Vector3(800,3,RAIL_Z+9.0) # (its line low over the bushes)
	Sight.add("gate",target,Vector2(1,0))
	var plants:=_plants(land,1);Sight.clear()
	if plants.size()>=free:return "the gate changed nothing (%d plants)" % free
	var to:=Vector2(target.x,target.z)
	for back in range(12,300,3): # eyes between the ones the rule itself looks from, too
		var eye:=Vector2(target.x-back,RAIL_Z);var long:=eye.distance_to(to)
		for item: Array in plants:
			var t: float=clampf((item[1]-eye).dot(to-eye)/(long*long),0,1)
			if (item[1] as Vector2).distance_to(eye.lerp(to,t))<float(item[3]) and float(item[4])>lerpf(4.0+4.4,target.y+1.2,t):return "%s at %s hides the gate from %d m" % [item[0],item[1],back]
	return true

func test_every_plant_named_has_its_dress() -> Variant:
	for list: Array in [Edges.WET,Edges.DRY]:
		for one: Array in list:
			if not Trees.MODELS.has(one[0]):return "no model %s" % one[0]
			var dresses: Array=Trees.weeds(one[0]).get("dresses",[])
			if int(one[1])>=0 and int(one[1])>=dresses.size():return "%s has no dress %d" % [one[0],one[1]]
			if int(one[1])<0 and not dresses.is_empty():return "%s has dresses and names none" % one[0]
			if float(one[2])>float(one[3]) or float(one[7])>=float(one[8]):return "%s %d: a range the wrong way round" % [one[0],one[1]]
	return true if Trees.weeds(Edges.LITTER).dresses.size()==3 and Trees.weeds(Edges.MAST).dresses.size()==4 else "the litter's or the creepers' dresses have changed"

## A stand is a few kinds, and another is another few; a wet hollow has others than a dry bank.
func test_stands_are_few_kinds_and_change_along_the_line() -> Variant:
	var changed:=0;var mixed:=0;var tops:=[]
	for k in 60:
		var who:=Edges.company(k*200.0,RAIL_Z,.5,.4,false);var shares:=[];var last:=0.0
		for i in who.size():shares.append([(who[i]-last)/who[-1],i]);last=who[i]
		shares.sort_custom(func(a,b):return a[0]>b[0])
		var six:=0.0;for i in 6:six+=shares[i][0]
		if six<.45:mixed+=1
		if not tops.is_empty() and tops[-1]!=shares[0][1]:changed+=1
		tops.append(shares[0][1])
	if mixed>18:return "%d of 60 places have a bit of everything" % mixed
	if changed<35:return "the first plant changes at %d of 59 places 200 m apart" % changed
	var share:=func(wet: float,want: Callable) -> float:
		var sum:=0.0
		for k in 60:
			var who:=Edges.company(k*211.0,RAIL_Z,wet,.3,false);var last:=0.0
			for i in who.size():
				if want.call(Edges.WET[i]):sum+=(who[i]-last)/who[-1]
				last=who[i]
		return sum/60.0
	var taro:=func(one: Array) -> bool:return one[0]=="tree_Taro_A" or one[0]=="tree_Weed_Cane" and one[1] in [1,6]
	return true if share.call(.8,taro)>3.0*share.call(.2,taro) else "taro, elephant grass and reeds do not keep to the wet"

func test_masts_foot_leaves_the_train_its_room() -> Variant:
	var land:=Land.new();Sight.clear();var n:=0
	for i in 60:
		for foot: Array in Edges.mast_feet(land,{posts=[Vector3(i*50.0-500.0,3.4,RAIL_Z+2.75)],chainage=20000.0},Vector3.ZERO):
			n+=1
			if 2.75-float(Trees.MODELS[Edges.MAST].width)*.5*float(foot[2])<2.24:return "a mast's creepers reach the train"
			if float(Trees.MODELS[Edges.MAST].height)*float(foot[3])>2.4:return "a mast's creepers cover its number"
	return true if n>3 else "hardly a mast is grown over: %d of 60" % n

func _water(c: Chunk,ring: Array,tags: Dictionary) -> void:
	var tris:=[];var points:=PackedVector2Array();for v in ring.slice(0,-1):points.append(Vector2(v[0],v[1]))
	var order:=Geometry2D.triangulate_polygon(points)
	for i in range(0,order.size(),3):tris.append([ring[order[i]],ring[order[i+1]],ring[order[i+2]]])
	var feature:={kind="water",id="w",tags=tags,water_height=3.0,geometry={type="Polygon",coordinates=[ring]},triangles=tris}
	c.tile_features.append(feature);c.water_levels.append({geometry=feature.geometry,height=3.0})

func _mats(ring: Array,tags: Dictionary,tiles:=[0,1,2,3]) -> Array:
	Mats.prepare(NoiseTexture2D.new())
	var placed:=[]
	for x: int in tiles:
		var c:=_chunk(Land.new(),x);c.geo.station_sites={};_water(c,ring,tags)
		Mats.record=true;Mats.add(c);Mats.record=false
		placed.append_array(c.root.get_meta("water_mats_placed",[]))
		c.root.free()
	return placed

func test_hyacinth_floats_on_canals_and_not_under_a_bridge() -> Variant:
	var ring:=[[200.0,0.0],[230.0,0.0],[230.0,512.0],[200.0,512.0],[200.0,0.0]] # a canal the line crosses
	var placed:=_mats(ring,{water="canal"})
	if placed.size()<100:return "hardly any hyacinth on 2 km of canal: %d squares" % placed.size()
	for item: Array in placed:
		var p: Vector2=item[0];var x:=fposmod(p.x,512.0)
		if x+2.0<=200.0 or x>230.1:return "hyacinth beside the canal at %s" % p
		if absf(p.y+1.0-RAIL_Z)<Mats.UNDER-1.5:return "hyacinth under the bridge at %s" % p
	return true

func test_no_hyacinth_on_the_open_water() -> Variant:
	var wide:=[[20.0,20.0],[500.0,20.0],[500.0,500.0],[20.0,500.0],[20.0,20.0]]
	if not _mats(wide,{water="sea"},[0]).is_empty():return "hyacinth on the sea"
	for tags: Dictionary in [{water="river"},{water="lagoon"}]:
		for item: Array in _mats(wide,tags):
			var p:=Vector2(fposmod(item[0].x,512.0),item[0].y)
			if minf(minf(p.x-20,500-p.x),minf(p.y-20,500-p.y))>16.0:return "a mat in the middle of a %s at %s" % [tags.water,p]
	return true
