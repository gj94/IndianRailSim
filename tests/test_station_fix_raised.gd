extends RefCounted
## Station fixes of 1 December 2026, group "raised": decks and stairs that must
## connect to the ground. Numbers only; pictures are in .local/station-fix/raised.
const Profiles:=preload("res://game/geographic_road_profiles.gd")
const Steps:=preload("res://game/geographic_road_steps.gd")
const Road:=preload("res://game/geographic_road_surface.gd")
class StairChunk:
	extends RefCounted
	var geo: Dictionary
	var road_water
	var road_supports
	var road_barrier_widths: Dictionary={}
	var tile_features: Array=[]
	var origin:=Vector3.ZERO
	var batch=preload("res://game/geographic_mesh.gd").new()
	func _corridor(_x: float,_z: float) -> bool:return true
	func _ground(_x: float,_z: float) -> float:return 0.0
	func _lines(geometry: Dictionary) -> Array:return [geometry.coordinates]

func _deck_chunk() -> StairChunk:
	var c:=StairChunk.new()
	# A footway overbridge 10 m up from x=0 to x=30, as the profile file has it.
	c.geo={road_profiles=Profiles.new({segments=[["deck",0,0,10,30,0,10,1]]}),road_reservations=null}
	return c

func _steps(points: Array) -> Dictionary:
	return {id="stairs",kind="road",tags={highway="steps"},geometry={type="LineString",coordinates=points}}

func _span(c) -> Array[float]:
	var low:=INF;var high:=-INF
	for kind in c.batch.surfaces:
		var arrays: Array=c.batch.surfaces[kind].commit_to_arrays()
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:low=minf(low,v.y);high=maxf(high,v.y)
	return [low,high]

func test_deck_height_is_found_at_a_shared_end_node():
	var c:=_deck_chunk()
	var h: float=Steps.deck_height(c.geo.road_profiles,Vector2(30,0))
	return true if is_equal_approx(h,10.0) else "deck end height %s" % h

func test_mapped_steps_reach_from_deck_to_ground():
	# 15 m of mapped steps off the deck end: one flight from 10 m to the ground.
	var c:=_deck_chunk()
	Road.draw(c,_steps([[30,0],[45,0]]))
	if c.batch.surfaces.is_empty():return "Steps to a raised deck were not drawn"
	var span:=_span(c)
	# The top tread meets the deck and the waist/column reaches the ground.
	if span[1]<10.8 or span[1]>11.2:return "Top of flight at %s (handrail over 10 m deck expected)" % span[1]
	if span[0]>.2:return "Flight stops %s m above the ground" % span[0]
	return true

func test_short_steps_fold_into_doglegs_that_still_reach_ground():
	# A 4 m stub of steps under a 10 m deck (Thiruvananthapuram Central west).
	var line: Array[Vector3]=[Vector3(30,0,0),Vector3(34,0,0)]
	var parts: Array=Steps.flights(line,10.0,0.0)
	if parts.size()<2:return "Expected doglegs, got %d flight(s)" % parts.size()
	var first: Vector3=parts[0][0];var last: Vector3=parts[-1][1]
	if not is_equal_approx(first.y,10.0) or not is_equal_approx(last.y,0.0):return "Flights run %s to %s" % [first.y,last.y]
	for p in parts:
		var a: Vector3=p[0];var b: Vector3=p[1]
		var pitch:=atan2(a.y-b.y,Vector2(b.x-a.x,b.z-a.z).length())
		if pitch>deg_to_rad(37):return "Flight pitch %.1f deg" % rad_to_deg(pitch)
	return true

func test_ground_level_steps_are_still_left_to_the_terrain():
	var c:=_deck_chunk()
	Road.draw(c,_steps([[100,0],[110,0]]))
	return true if c.batch.surfaces.is_empty() else "Ground steps drawn as a stair"
