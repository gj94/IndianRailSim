extends RefCounted
## Underpass roads worked out ahead of the camera on a worker thread
## (game/geographic_world.gd _warm_underpasses, game/geographic_earthworks.gd).
const Earthworks:=preload("res://game/geographic_earthworks.gd")

class Land extends RefCounted:
	const CELL := 256.0
	var rail_bins := {}
	var segments := []
	var bridge_bins := {}
	func rail(a: Vector2,b: Vector2,s: float) -> void:
		segments.append({a=Vector3(a.x,0,a.y),b=Vector3(b.x,0,b.y),s=s,end_s=s+a.distance_to(b)})
		var cell:=Vector2i(floori(a.x/CELL),floori(a.y/CELL))
		if not rail_bins.has(cell):rail_bins[cell]=[]
		rail_bins[cell].append(segments.size()-1)
	func bridge(start: float,end: float) -> void:
		for key in range(floori(start/500),floori(end/500)+1):
			if not bridge_bins.has(key):bridge_bins[key]=[]
			bridge_bins[key].append({start=start,end=end})

func _land() -> Land:
	var land:=Land.new()
	# A straight line along x through tiles (0,0) to (9,0), a bridge at 1000-1040 m.
	for i in 80:land.rail(Vector2(i*64.0,100),Vector2(i*64.0+64.0,100),i*64.0)
	land.bridge(1000,1040)
	return land

func test_only_tiles_within_reach_of_a_bridged_rail_are_worked_out():
	var land:=_land()
	# The bridge stands in tile (1,0) (512-1024 m) and (2,0); reach is twice 160 m.
	var ok: bool=Earthworks.tile_near_bridge(land,Vector2i(1,0)) and Earthworks.tile_near_bridge(land,Vector2i(2,0))
	ok=ok and Earthworks.tile_near_bridge(land,Vector2i(1,-1)) # 100 m north of the tile's edge
	ok=ok and not Earthworks.tile_near_bridge(land,Vector2i(6,0)) # 2 km down the line
	ok=ok and not Earthworks.tile_near_bridge(land,Vector2i(1,3)) # 1.4 km off the line
	return ok

func test_every_tile_a_height_near_a_bridge_can_read_counts_as_near():
	# underpass() reads the tiles under the corners of a 320 m square round a point
	# whose nearest rail is within 160 m of it and within 160 m of a bridge along the line.
	var land:=_land()
	for s in [840.0,1000.0,1200.0]:
		for across in [-160.0,0.0,160.0]:
			for corner in [Vector2(-160,-160),Vector2(160,-160),Vector2(-160,160),Vector2(160,160)]:
				var p: Vector2=Vector2(float(s),100.0+float(across))+Vector2(corner)
				var key:=Vector2i(floori(p.x/512),floori(p.y/512))
				if not Earthworks.tile_near_bridge(land,key):return "Tile %s missed for a point at %s" % [key,p]
	return true

func test_handed_over_roads_are_kept_and_never_replace_the_main_copy():
	var land:=_land()
	land.set_meta("underpass_roads",{Vector2i(1,0):["mine"]})
	Earthworks.adopt(land,{Vector2i(1,0):["theirs"],Vector2i(2,0):["new"]})
	var cache: Dictionary=land.get_meta("underpass_roads")
	return cache[Vector2i(1,0)]==["mine"] and cache[Vector2i(2,0)]==["new"] and Earthworks.underpass_roads(land,Vector2i(2,0))==["new"]
