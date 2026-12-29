extends RefCounted
## Taro, ferns and screwpine grow where they do in Kerala (game/damp_plants.gd, docs/trees.md).
const Damp := preload("res://game/damp_plants.gd")
const Trees := preload("res://game/tree_models.gd")

func test_each_grows_where_it_does() -> Variant:
	var ditch:=Damp.liking(1.0,.4,.2,0.0,3.0,0.0);var garden:=Damp.liking(INF,.4,.2,0.0,20.0,0.0)
	var shade:=Damp.liking(INF,.4,.95,0.0,20.0,0.0);var bank:=Damp.liking(INF,.4,.2,.7,20.0,0.0)
	if ditch[Damp.TARO]<.9 or ditch[Damp.SCREWPINE]<.8:return "a ditch by the coast without taro or screwpine: %s" % ditch
	if garden[Damp.TARO]>.02 or garden[Damp.SCREWPINE]>.02 or garden[Damp.FERN]>.02:return "a dry, open garden has them: %s" % garden
	if shade[Damp.FERN]<.4 or shade[Damp.TARO]>.1:return "shade: %s" % shade
	if bank[Damp.FERN]<.5 or bank[Damp.TARO]>.1:return "a steep bank: %s" % bank
	var inland:=Damp.liking(1.0,.4,.2,0.0,60.0,0.0)
	if inland[Damp.SCREWPINE]>=ditch[Damp.SCREWPINE]:return "screwpine likes the coast no better"
	var tamil:=Damp.liking(1.0,.7,.9,.7,3.0,.45)
	for kind: String in Damp.KINDS:
		if tamil[kind]>.05:return "%s in the dry country: %.2f" % [kind,tamil[kind]]
	return true

class Ground: # what a tile gives (geographic_scenery_chunk.gd)
	var origin:=Vector3(5120,0,5120);var geo:=Rail.new();var open:={};var library:=Library.new();var taken:=[]
	var occupancy:=preload("res://game/geographic_scenery_occupancy.gd").new();var mapped_road_clearance:=preload("res://game/geographic_scenery_occupancy.gd").new()
	var water_levels:=[];var tile_features:=[]
	func _class_at(_x: float,_z: float) -> int:return 1
	func _ground(_x: float,_z: float) -> float:return 3.0
	func _near_mapped_rail(_p: Vector2,_r: float) -> bool:return false
	func _inside(_p: Vector2,_g: Dictionary) -> bool:return false
	func _lines(g: Dictionary) -> Array:return [g.coordinates]
class Rail: # a track along x at z 5320
	var vegetation_clearance=null;var station_sites:={}
	func rail_distance(_x: float,z: float) -> float:return absf(z-5320.0)
class Library:
	var placed:=[]
	func place(kind: String,p: Vector3,_a: float,scale: Vector3) -> void:placed.append([kind,p,scale.x])

func _tile() -> Ground:
	var c:=Ground.new()
	c.tile_features=[{kind="stream",id="d1",tags={waterway="ditch"},geometry={type="LineString",coordinates=[[5.0,230.0],[505.0,230.0]]}}]
	c.occupancy.add_road(Vector2(5,230),Vector2(505,230),3.0,"d1") # as _register_occupied does
	for road in [c.occupancy,c.mapped_road_clearance]:road.add_road(Vector2(250,0),Vector2(250,512),3.0,"r1")
	return c

func test_strips_stand_along_a_ditch_and_clear_of_line_and_road() -> Variant:
	if Damp.OFF:return true
	var c:=_tile()
	var n:=Damp.banks(c)
	if n<40:return "%d plants on 1000 m of bank" % n
	for one in c.library.placed:
		var p: Vector3=one[1];var reach: float=Damp.REACHES[one[0]]*one[2]
		if absf(p.z-230.0)<1.2:return "%s stands in the ditch" % one[0]
		if absf(p.z-230.0)>5.0:return "%s %.1f m from the ditch" % [one[0],absf(p.z-230.0)]
		if absf(p.x-250.0)<3.0+reach:return "%s in the road" % one[0]
	return true

func test_nothing_on_the_ballast_or_its_path() -> Variant:
	var c:=_tile()
	for i in 60:
		var p:=Vector2(20+i*3.1,200.0+i*.15)
		if Damp.fits(c,p,Damp.TARO,1.0) and c.geo.rail_distance(0,p.y+5120)<Damp.RAIL:return "a taro %.1f m from the track" % (p.y-200.0)
	if not Damp.fits(c,Vector2(60,212),Damp.TARO,1.0):return "nothing fits beside the line"
	return true

func test_the_small_plants_are_light() -> Variant:
	for kind: String in Trees.MODELS:
		if Trees.MODELS[kind].look!="damp":continue
		var n:=0;var mesh: ArrayMesh=load(Trees.ROOT+Trees.MODELS[kind].file+"_0.res")
		for s in mesh.get_surface_count():n+=mesh.surface_get_array_index_len(s)/3
		if n>4000:return "%s has %d triangles near by" % [kind,n]
		if Trees.shadow_end(kind)>100.0 or Trees.card_end(kind)>500.0:return "%s is drawn as far as a tree" % kind
	return true
