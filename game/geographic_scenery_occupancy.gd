extends RefCounted
## Tile-local broad phase prevents reconstructed planting from covering mapped
## houses, roads and water. Immutable after build; each streaming worker owns it.
## The native library keeps the items and answers (tools/native/railcore/src/rail_ground.cpp
## RailClear, the same tests in the same arithmetic); `cells` is the script's own store,
## used only without it.
const Native:=preload("res://sim/native_core.gd")
var cells:={}
var _next_item:=0
var _native: RefCounted=ClassDB.instantiate(&"RailClear") if Native.scenery() else null
func add_polygon(ring: PackedVector2Array,margin: float=0.0,owner: String="") -> void:
	if _native!=null:_native.add_polygon(ring,margin,owner);return
	if ring.size()<3:return
	var bounds:=Rect2(ring[0],Vector2.ZERO)
	for p in ring:bounds=bounds.expand(p)
	var item:={ring=ring,bounds=bounds,margin=margin,owner=owner}
	_insert(item,bounds.grow(margin+6))
## Everything in it, and one filled from that (game/prepared_scenery.gd): native only.
func state() -> Array:return _native.state()
func restore(saved: Array) -> void:_native.set_state(saved)
func add_road(a: Vector2,b: Vector2,half_width: float,owner: String="") -> void:
	if _native!=null:_native.add_road(a,b,half_width,owner);return
	_insert({a=a,b=b,width=half_width,owner=owner},Rect2(a,Vector2.ZERO).expand(b).grow(half_width+6))
## Every piece between consecutive points of a track.
func add_line(points: PackedVector3Array,half_width: float) -> void:
	if _native!=null:_native.add_line(points,half_width);return
	for i in range(1,points.size()):
		add_road(Vector2(points[i-1].x,points[i-1].z),Vector2(points[i].x,points[i].z),half_width)
func _insert(item: Dictionary,bounds: Rect2) -> void:
	item.query_id=_next_item;_next_item+=1
	item.query_bounds=bounds
	for x in range(floori(bounds.position.x/32),floori(bounds.end.x/32)+1):
		for z in range(floori(bounds.position.y/32),floori(bounds.end.y/32)+1):
			var key:=Vector2i(x,z)
			if not cells.has(key):cells[key]=[]
			cells[key].append(item)
func clear(p: Vector2,radius: float) -> bool:
	# Radius <=6 is registered in each item's broad phase.
	assert(radius<=6)
	return clear_wide(p,radius)
## The same for a radius beyond the broad phase's 6 m (the elephant trench's 8 m search,
## game/ghat_works.gd): only what is registered near the point is seen. No assertion: in a
## build from source each failed one printed a backtrace, 1280 of them in one ghat tile.
func clear_wide(p: Vector2,radius: float) -> bool:
	if _native!=null:return _native.clear(p,radius)
	for item in cells.get(Vector2i(floori(p.x/32),floori(p.y/32)),[]):
		if item.has("ring"):
			var near: Rect2=item.bounds.grow(radius+item.margin)
			# (A negative radius asks for a point well inside: a small footprint has none.)
			if near.size.x<0 or near.size.y<0 or not near.has_point(p):continue
			if Geometry2D.is_point_in_polygon(p,item.ring):return false
			for i in item.ring.size():
				if distance(p,item.ring[i],item.ring[(i+1)%item.ring.size()])<radius+item.margin:return false
		elif distance(p,item.a,item.b)<radius+item.width:return false
	return true
static func distance(p: Vector2,a: Vector2,b: Vector2) -> float:
	return p.distance_to(a.lerp(b,clampf((p-a).dot(b-a)/maxf(.000001,(b-a).length_squared()),0,1)))

## Test the complete footprint, including edges passing over a track with all
## vertices far away. The immutable cell index is shared by streaming workers.
func clear_polygon(ring: PackedVector2Array,margin: float=0.0,ignore: Array=[]) -> bool:
	if ring.size()<3:return false
	assert(margin>=0)
	if _native!=null:return _native.clear_polygon(ring,margin,ignore)
	var bounds:=Rect2(ring[0],Vector2.ZERO)
	for p in ring:bounds=bounds.expand(p)
	bounds=bounds.grow(margin)
	var visited:={}
	for x in range(floori(bounds.position.x/32),floori(bounds.end.x/32)+1):
		for z in range(floori(bounds.position.y/32),floori(bounds.end.y/32)+1):
			for item in cells.get(Vector2i(x,z),[]):
				if visited.has(item.query_id):continue
				visited[item.query_id]=true
				if not item.get("owner", "").is_empty() and ignore.has(item.owner):continue
				if not bounds.intersects(item.query_bounds,true):continue
				if item.has("ring"):
					if Geometry2D.is_point_in_polygon(ring[0],item.ring) or Geometry2D.is_point_in_polygon(item.ring[0],ring):return false
					for i in item.ring.size():
						if _segment_touches_polygon(item.ring[i],item.ring[(i+1)%item.ring.size()],ring,margin+item.margin):return false
				elif _segment_touches_polygon(item.a,item.b,ring,margin+item.width):return false
	return true

static func _segment_touches_polygon(a: Vector2,b: Vector2,ring: PackedVector2Array,radius: float) -> bool:
	if Geometry2D.is_point_in_polygon(a,ring) or Geometry2D.is_point_in_polygon(b,ring):return true
	for i in ring.size():
		var p: Vector2=ring[i];var q: Vector2=ring[(i+1)%ring.size()]
		if Geometry2D.segment_intersects_segment(a,b,p,q)!=null:return true
		if minf(minf(distance(a,p,q),distance(b,p,q)),minf(distance(p,a,b),distance(q,a,b)))<=radius:return true
	return false
