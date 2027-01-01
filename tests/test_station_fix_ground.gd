extends RefCounted
## Station fix (ground): mapped roads at rail level only cross the railway where
## the map has a level crossing; elsewhere they end at the railway boundary.
const Reserve:=preload("res://game/geographic_road_reservations.gd")
const Level:=preload("res://game/geographic_level_crossings.gd")
class FakeLevel:
	var flags:=0
	func near(_way,_area):return flags
func rectangle(a: Vector2,b: Vector2):return PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])
func contains(parts,p):return parts.any(func(ring):return Geometry2D.is_point_in_polygon(p,ring))
## One rail strip along x (centre z=0) with the boundary ring reaching `left`
## and `right` metres (a neighbouring track's centre, else the boundary), as
## _init builds it; roads along the line see the formation edge outside it.
func strip(left:=INF,right:=INF):
	var reserve=Reserve.new()
	var grade=rectangle(Vector2(0,-Reserve._side(left,Reserve.BOUNDARY)),Vector2(30,Reserve._side(right,Reserve.BOUNDARY)))
	var corridor=rectangle(Vector2(0,-Reserve._side(left,Reserve.FORMATION)),Vector2(30,Reserve._side(right,Reserve.FORMATION)))
	reserve.add(rectangle(Vector2(0,-3.15),Vector2(30,3.15)),9.05,.52,Vector2.RIGHT,grade,-.6,corridor)
	return reserve
func road(id: String,a: Vector2,b: Vector2,tags: Dictionary={}):
	return {id=id,kind="road",tags={highway="residential"}.merged(tags,true),geometry={type="LineString",coordinates=[[a.x,a.y],[b.x,b.y]]}}
func rail(id: String,a: Vector2,b: Vector2,tags: Dictionary={}):
	return {id=id,kind="rail",tags={railway="rail"}.merged(tags,true),geometry={type="LineString",coordinates=[[a.x,a.y],[b.x,b.y]]}}

func test_phantom_crossing_ends_at_the_railway_boundary_on_both_sides():
	var parts=strip().clip(rectangle(Vector2(12,-20),Vector2(16,20)),Vector3.ZERO,-.53,-.06,Vector2.UP,[],null,"street")
	var edge: float=Reserve.BOUNDARY
	for z in [-edge+.2,-2.0,0.0,2.0,edge-.2]:
		if contains(parts,Vector2(14,z)):return "Road left inside the railway boundary at %.1f m" % z
	return contains(parts,Vector2(14,-edge-.3)) and contains(parts,Vector2(14,edge+.3))

func test_mapped_level_crossing_keeps_the_road_across_the_track():
	var level=FakeLevel.new();level.flags=3
	var parts=strip().clip(rectangle(Vector2(12,-20),Vector2(16,20)),Vector3.ZERO,-.53,-.06,Vector2.UP,[],level,"street")
	return contains(parts,Vector2(14,0)) and contains(parts,Vector2(14,4))

func test_another_roads_crossing_does_not_excuse_a_phantom_one():
	var level=FakeLevel.new();level.flags=2
	return not contains(strip().clip(rectangle(Vector2(12,-20),Vector2(16,20)),Vector3.ZERO,-.53,-.06,Vector2.UP,[],level,"street"),Vector2(14,0))

func test_underpass_overbridge_and_mid_height_rules_are_unchanged():
	var ring=rectangle(Vector2(12,-20),Vector2(16,20))
	# A road 0.8 m under a rail bridge (Kayamkulam SH5) is not a crossing at grade.
	if not contains(strip().clip(ring,Vector3.ZERO,-1.25,-.78,Vector2.UP,[],null,"sh5"),Vector2(14,0)):return "Low underpass clipped"
	if not contains(strip().clip(ring,Vector3.ZERO,9.6,10.05,Vector2.UP,[],null,"rob"),Vector2(14,0)):return "Overbridge clipped"
	var mid=strip().clip(ring,Vector3.ZERO,4,4.5,Vector2.UP,[],null,"ramp")
	return not contains(mid,Vector2(14,0)) and contains(mid,Vector2(14,4))

func test_road_between_close_tracks_is_removed_and_one_beyond_kept():
	# Two tracks 10 m apart: the strip of road between them (Ernakulam's
	# Parambithara Road strip) goes; a road outside the boundary stays.
	var reserve=strip(INF,10.0)
	var between=reserve.clip(rectangle(Vector2(5,3.8),Vector2(25,7.6)),Vector3.ZERO,-.53,-.06,Vector2.RIGHT,[],null,"strip")
	if contains(between,Vector2(15,5.5)):return "Road strip left between tracks"
	var outside=reserve.clip(rectangle(Vector2(5,-6.5),Vector2(25,-3.3)),Vector3.ZERO,-.53,-.06,Vector2.RIGHT,[],null,"lane")
	return contains(outside,Vector2(15,-5))

func test_boundary_reaches_a_neighbouring_track_within_the_corridor_gap():
	var chords=Reserve.Chords.new()
	chords.add(Vector3(0,0,0),Vector3(100,0,0));chords.add(Vector3(0,0,10),Vector3(100,0,10));chords.add(Vector3(0,0,-30),Vector3(100,0,-30))
	var reach=Reserve._reach(chords,Vector3(50,0,0),Vector3(0,0,1))
	return is_equal_approx(reach.x,10.0) and reach.y==INF

func test_only_a_lone_track_end_is_a_dead_end():
	var chords=Reserve.Chords.new()
	for p in [Vector3(0,0,0),Vector3(100,0,0),Vector3(100.2,0,0),Vector3(200,0,0)]:chords.end(p)
	return chords.dead_end(Vector3(0,0,0)) and not chords.dead_end(Vector3(100,0,0)) and chords.dead_end(Vector3(200,0,0))

func test_plain_reservations_without_boundary_keep_old_level_crossing_rule():
	var reserve=Reserve.new();reserve.add(rectangle(Vector2(0,-2.8),Vector2(30,2.8)),9.05,.52,Vector2.RIGHT)
	return contains(reserve.clip(rectangle(Vector2(10,-4),Vector2(14,4)),Vector3.ZERO,-.55,-.08,Vector2.UP,[],null,"x"),Vector2(12,0))

func test_level_crossing_scan_needs_both_ways_at_grade_but_no_shared_node():
	var features=[road("lc",Vector2(10,0),Vector2(10,40)),rail("line",Vector2(0,20),Vector2(30,21)),
		road("rob",Vector2(20,0),Vector2(20,40),{bridge="yes",layer="1"}),road("under",Vector2(25,0),Vector2(25,40),{tunnel="yes"}),
		road("far",Vector2(100,0),Vector2(100,40)),rail("old",Vector2(90,20),Vector2(95,20),{railway="abandoned"})]
	var found=Level.scan(features,Vector2(512,0))
	if found.size()!=1 or found[0].way!="lc":return "Found %s" % [found]
	var level=Level.new(null,Vector2i(1,0),features)
	if level.near("lc",Rect2(Vector2(512+10,20+25),Vector2.ONE))!=3:return "Own crossing not near"
	if level.near("other",Rect2(Vector2(512+10,20+25),Vector2.ONE))!=2:return "Other crossing not reported"
	return level.near("lc",Rect2(Vector2(512+10,20+Level.RADIUS+5),Vector2.ONE))==0

func _tile(name: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/routes/kerala_coast/tiles/%s.json" % name)).features

func test_real_crossings_on_the_map_are_found_and_phantoms_are_not():
	# Kochuveli Road at Thiruvananthapuram North crosses the mapped yard.
	var kochuveli=Level.scan(_tile("129_313"),Vector2(129,313)*512).filter(func(i):return i.way=="w1218503341")
	if kochuveli.size()<3:return "Kochuveli Road crossing lost"
	# Alappuzha's Beach Road crossing has no shared node in the export.
	var beach=Level.scan(_tile("6_104"),Vector2(6,104)*512).filter(func(i):return i.way=="w97246710")
	if beach.is_empty():return "Beach Road crossing lost"
	# Kaloor-Kadavanthra Road meets only the rebuilt Kottayam-line curve.
	var kaloor=Level.scan(_tile("0_-4"),Vector2(0,-4)*512).filter(func(i):return i.way=="w1214704144")
	return kaloor.is_empty()

## The map splits a road into two ways at the railway and only one of them "crosses" it:
## the other piece still reaches the crossing the game builds there (a gate site on its
## centre line, running its way), and a road that ends at the railway elsewhere, or
## meets the site from the side, still stops at the boundary.
class SiteLevel:
	var cells:={}
	func _init(site: Vector2,road: Vector2):
		cells[Vector2i(floori(site.x/Level.SITE_CELL),floori(site.y/Level.SITE_CELL))]=[{point=site,road=road.normalized(),half=2.25}]
	func near(_way,_area):return 2
	func site_on_road(centre: Vector2,axis: Vector2,reach: float) -> bool:
		return Level.site_on_road(centre,axis,reach,2.5,cells)

func test_split_road_piece_reaches_a_known_crossing():
	var parts=strip().clip(rectangle(Vector2(12,-20),Vector2(16,20)),Vector3.ZERO,-.53,-.06,Vector2.UP,[],SiteLevel.new(Vector2(14,0),Vector2.UP),"far_piece")
	return true if (contains(parts,Vector2(14,0)) and contains(parts,Vector2(14,-5))) else "The far piece of a split road stops short of its crossing"

func test_road_ending_at_the_railway_away_from_a_site_still_stops():
	var level=SiteLevel.new(Vector2(40,0),Vector2.UP)
	if contains(strip().clip(rectangle(Vector2(12,-20),Vector2(16,20)),Vector3.ZERO,-.53,-.06,Vector2.UP,[],level,"lane"),Vector2(14,0)):return "A road 26 m from the crossing was let across"
	level=SiteLevel.new(Vector2(14,0),Vector2.RIGHT)
	if contains(strip().clip(rectangle(Vector2(12,-20),Vector2(16,20)),Vector3.ZERO,-.53,-.06,Vector2.UP,[],level,"lane"),Vector2(14,0)):return "A road meeting the site from the side was let across"
	return true

func test_site_lookup_wants_the_road_line_and_direction():
	var cells:={Vector2i(0,0):[{point=Vector2(50,50),road=Vector2(0,1),half=3.0}]}
	if not Level.site_on_road(Vector2(51,20),Vector2(0,-1),40.0,2.5,cells):return "Piece on the centre line, 30 m out, not matched"
	if Level.site_on_road(Vector2(57,20),Vector2(0,1),40.0,2.5,cells):return "Piece 7 m off the line matched"
	if Level.site_on_road(Vector2(50,5),Vector2(0,1),40.0,2.5,cells):return "Piece 45 m out matched"
	return true if not Level.site_on_road(Vector2(50,40),Vector2(1,1),40.0,2.5,cells) else "Piece at 45° matched"
