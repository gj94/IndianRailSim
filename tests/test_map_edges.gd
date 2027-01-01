extends RefCounted
## Ground where the 32 m elevation is missing (docs/map-edges.md).
const Data := preload("res://game/geographic_data.gd")
const CBE := Vector2(72865,-114404)
const PODANUR_APPROACH := Vector2(71640,-117500)

static var _full
static var _packaged
static func _pair() -> Array:
	if _full==null:
		_full=Data.new()
		# The coast route alone; the further lines' roots as a full build adds them.
		for id in ["palakkad","nilambur","guruvayur"]:_full.scenery_roots.append("res://data/routes/kerala_%s/" % id)
		_packaged=Data.new()
		_packaged.elevation_roots=[Data.INLAND,Data.NORTH] # as R106/R107 shipped
	return [_full,_packaged]

func test_ground_without_elevation_tiles_keeps_the_land_height():
	var pair:=_pair()
	for p: Vector2 in [CBE,PODANUR_APPROACH]:
		var full: float=pair[0].height_at(p.x,p.y)
		var fallback: float=pair[1].height_at(p.x,p.y)
		if full<300:return "the surveyed height at %s should be Coimbatore's 400 m plateau, got %.1f" % [p,full]
		if absf(fallback-full)>15:return "fallback %.1f m against %.1f m at %s" % [fallback,full,p]
	return true

func test_fallback_ground_has_no_step_inside_a_square():
	var data=_pair()[1]
	var last: float=data.height_at(CBE.x-1000,CBE.y)
	for i in range(1,201):
		var h: float=data.height_at(CBE.x-1000+i*10,CBE.y)
		if absf(h-last)>4:return "a %.1f m step at %d m" % [h-last,i*10]
		last=h
	return true

func test_where_elevation_exists_the_ground_is_unchanged():
	var pair:=_pair()
	# The coast (its own data) and the Coimbatore plateau have their tiles in the source.
	var coast: Array=pair[0].route.alignment[1000]
	var c:=Vector2(coast[0],coast[2])
	for p: Vector2 in [c,CBE]:
		var key:=Vector2i(floori(p.x/4096),floori(p.y/4096))
		pair[0].height_at(p.x,p.y)
		if (pair[0].elevation[key] as PackedByteArray).is_empty():return "no elevation tile at %s" % p
	var a: float=pair[0].height_at(c.x,c.y);var b: float=pair[1].height_at(c.x,c.y)
	return true if a==b else "coast height changed: %.3f vs %.3f" % [a,b]

func test_beyond_every_data_the_ground_is_sea_level():
	var data=_pair()[0]
	return data.height_at(9.0e6,9.0e6)==0.0 and data.coarse_height(9.0e6,9.0e6)==0.0
