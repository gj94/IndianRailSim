extends RefCounted
## The swept yards and the paths to them (game/yard_ground.gd, docs/ground-as-it-is.md).
const Yards := preload("res://game/yard_ground.gd")
const Occupancy := preload("res://game/geographic_scenery_occupancy.gd")

class Rails:
	func nearest_rail(x: float,_z: float) -> Dictionary:return {distance=absf(x-1000.0)}

class Tile:
	var origin := Vector3(1024,0,512)
	var root := Node3D.new()
	var geo := Rails.new()
	var open := {}
	var occupancy := Occupancy.new()
	var tile_features := []
	var rendered_buildings := []
	func _lines(geometry: Dictionary) -> Array:return geometry.coordinates
	func house(x: float,y: float,front: Vector2,kind: String="open_house") -> void:
		var ring:=PackedVector2Array([Vector2(x-4,y-5),Vector2(x+4,y-5),Vector2(x+4,y+5),Vector2(x-4,y+5)])
		var id:="h%d" % rendered_buildings.size()
		rendered_buildings.append({id=id,ring=ring,detail={kind=kind,front=front}})
		occupancy.add_polygon(ring,.0,id)

func _tile() -> Tile:
	var c:=Tile.new()
	c.tile_features=[{kind="road",id="r",tags={highway="residential"},geometry={coordinates=[[[60,0],[60,500]]]}}]
	return c

func test_yard_lies_before_the_house():
	var c:=_tile();c.house(30,100,Vector2.RIGHT)
	var y=Yards.plan(c);c.root.free()
	if y==null:return "no yard"
	if y.inside(Vector2(36.5,100))<=0:return "the ground before the door is not swept"
	if y.inside(Vector2(22,100))>0:return "swept too far behind the house"
	if y.inside(Vector2(30,115))>-2:return "swept far beside the house"
	return true

func test_path_reaches_the_road():
	var c:=_tile();c.house(30,100,Vector2.RIGHT)
	var y=Yards.plan(c);c.root.free()
	if y.counts.paths!=1:return "no path"
	for x in range(36,60):
		var best:=-9.0
		for z in range(88,113):best=maxf(best,y.inside(Vector2(x+.5,z+.5)))
		if best<0:return "the path breaks off at %d" % x
	return true

func test_no_path_through_another_house():
	var c:=_tile();c.house(20,100,Vector2.RIGHT);c.house(38,100,Vector2.RIGHT)
	var y=Yards.plan(c);c.root.free()
	return true if y.counts.paths==1 else "%d paths, not one" % y.counts.paths

func test_shops_and_far_houses_have_none():
	var c:=_tile();c.house(30,100,Vector2.RIGHT,"open_shop");c.house(400,100,Vector2.RIGHT)
	var y=Yards.plan(c);c.root.free()
	return true if y==null else "a yard where none belongs"

func test_same_every_time():
	var a:=_tile();a.house(30,100,Vector2.RIGHT);var b:=_tile();b.house(30,100,Vector2.RIGHT)
	var p: PackedByteArray=Yards.plan(a).yards;var q: PackedByteArray=Yards.plan(b).yards
	a.root.free();b.root.free()
	return true if p==q else "a tile built again has other yards"
