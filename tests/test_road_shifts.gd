extends RefCounted
## Roads beside the line moved off the overhead posts (game/road_shifts.gd, docs/road-shifts.md).
const Shifts := preload("res://game/road_shifts.gd")

func _road(id: String,points: Array) -> Dictionary:
	return {kind="road",id=id,tags={highway="residential"},geometry={type="LineString",coordinates=points}}

## One tile's lines as tools/maps/road_course.py packs them: [[road id, which one, which line, [[x, z], ...]], ...].
func _packed(rows: Array) -> Array:
	var b:=StreamPeerBuffer.new()
	b.put_u16(rows.size())
	for row: Array in rows:
		b.put_u8(row[0].length());b.put_data(row[0].to_ascii_buffer())
		b.put_u16(row[1]);b.put_u8(row[2]);b.put_u16(row[3].size())
		for p: Array in row[3]:b.put_u16(roundi((p[0]+64)*100));b.put_u16(roundi((p[1]+64)*100))
	return [b.data_array.size(),Marshalls.raw_to_base64(b.data_array.compress(FileAccess.COMPRESSION_DEFLATE))]

func _same(a: Array,b: Array) -> bool:
	if a.size()!=b.size():return false
	for i in a.size():
		if absf(a[i][0]-b[i][0])>.006 or absf(a[i][1]-b[i][1])>.006:return false
	return true

func test_the_right_piece_of_a_road_moves_and_nothing_else():
	var many:={kind="road",id="w3",tags={},geometry={type="MultiLineString",coordinates=[[[0,0],[1,1]],[[2,2],[3,3]]]}}
	var tile:={features=[_road("w1",[[0,0],[9,0]]),_road("w2",[[0,5],[9,5]]),_road("w1",[[0,8],[9,8]]),many,{kind="water",id="w1",geometry={}}]}
	var table:={"3_-4":_packed([["w1",1,0,[[0,8],[5,10],[9,8]]],["w3",0,1,[[2,4],[3,5]]]])}
	Shifts.apply(Vector2i(3,-4),tile,table)
	var f: Array=tile.features
	if f[0].geometry.coordinates!=[[0,0],[9,0]] or f[1].geometry.coordinates!=[[0,5],[9,5]]:return "A road moved that is not in the file"
	if not _same(f[2].geometry.coordinates,[[0,8],[5,10],[9,8]]):return "The second piece of the road did not move: %s" % [f[2].geometry]
	if many.geometry.coordinates[0]!=[[0,0],[1,1]] or not _same(many.geometry.coordinates[1],[[2,4],[3,5]]):return "A line of several went wrong: %s" % [many.geometry]
	return true

func test_a_street_that_ends_at_a_ramp_goes_on_beyond_it():
	var tile:={features=[_road("w1",[[0,0],[90,0]])]}
	Shifts.apply(Vector2i.ZERO,tile,{"0_0":_packed([["w1",0,0,[[0,0],[30,0]]],["w1",0,Shifts.MORE,[[50,0],[90,0]]]])})
	var g: Dictionary=tile.features[0].geometry
	if g.type!="MultiLineString" or g.coordinates.size()!=2 or not _same(g.coordinates[1],[[50,0],[90,0]]):return "%s" % [g]
	return true

## The shipped file fits the shipped map: the roads it names are there and stay near the map's line.
func test_every_drawn_road_is_in_the_map():
	var data=JSON.parse_string(FileAccess.get_file_as_string(Shifts.PATH))
	if not data is Dictionary or data.tiles.is_empty():return "No road-shifts.json"
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var geo:=preload("res://game/geographic_data.gd").new(preload("res://sim/layouts/kerala_coast.gd").build(true).scenery.route)
	var names: Array=data.tiles.keys();var count:=0
	for n in range(0,names.size(),23):
		var name: String=names[n]
		var key:=Vector2i(name.get_slice("_",0).to_int(),name.get_slice("_",1).to_int())
		if not geo.tile_keys.has(key):return "No tile "+name
		var lines:=Shifts.unpack(data.tiles[name])
		var file: String=str(geo.inland_keys.get(key,geo.ROOT))+"tiles/%s.json" % name
		var before: Array=Shifts.bridged(key,JSON.parse_string(FileAccess.get_file_as_string(file)).features)
		var after: Array=geo.tile(key).features
		var found:={};var seen:={};var mapped:={}
		for f: Dictionary in before:
			if f.kind!="road":continue
			var nth: int=seen.get(f.id,0);seen[f.id]=nth+1
			var parts: Array=f.geometry.coordinates if f.geometry.type=="MultiLineString" else [f.geometry.coordinates]
			found["%s|%d" % [f.id,nth]]=true
			for part in parts.size():found["%s|%d|%d" % [f.id,nth,part]]=true
			if not mapped.has(f.id):mapped[f.id]=[]
			mapped[f.id].append_array(parts)
		for f: Dictionary in after:
			if f.kind!="road":continue
			for line: Array in (f.geometry.coordinates if f.geometry.type=="MultiLineString" else [f.geometry.coordinates]):
				if line.size()<2:return "%s in %s has an empty line" % [f.id,name]
				for p: Array in line:
					var least:=INF
					for part: Array in mapped[f.id]:
						for k in range(1,part.size()):
							least=minf(least,Geometry2D.get_closest_point_to_segment(Vector2(p[0],p[1]),Vector2(part[k-1][0],part[k-1][1]),Vector2(part[k][0],part[k][1])).distance_to(Vector2(p[0],p[1])))
					# (a crossing whose road the map leaves in two pieces is joined over the tracks)
					if least>20.0:return "%s in %s is %.1f m off the map" % [f.id,name,least]
				count+=1
		for id in lines:
			if not found.has(id):return "%s in %s: no such road" % [id,name]
	print("Roads as drawn: ",count," lines in every 23rd of ",data.tiles.size()," tiles")
	return true

func test_corners_touch_the_roads_they_join():
	var data=JSON.parse_string(FileAccess.get_file_as_string(Shifts.PATH))
	if not data is Dictionary or data.get("corners",{}).size()<500:return "No rounded corners"
	var names: Array=data.corners.keys()
	for n in range(0,names.size(),97):
		var key:=Vector2i(names[n].get_slice("_",0).to_int(),names[n].get_slice("_",1).to_int())
		for corner: Dictionary in Shifts.corners(key):
			if corner.points.size()<4 or corner.a.is_empty():return "%s: %s" % [names[n],corner]
			for p: Vector2 in corner.points:
				if p.distance_to(corner.points[0])>16:return "A corner %.1f m long in %s" % [p.distance_to(corner.points[0]),names[n]]
	return true

## As tools/maps/test_decks_over.py has it: both readers must cut the same.
func test_a_road_is_cut_where_its_added_bridge_ends():
	var table:={Vector2i(1,0):[{way="w1",line=[[552.0,10.0],[592.0,10.0]]}]}
	var out: Array=Shifts.bridged(Vector2i(1,0),[_road("w1",[[0,10],[60,10],[100,10]]),{kind="stream",id="w1"}],table)
	if out.map(func(f):return f.id)!=["w1","w1b","w1"]:return "%s" % [out]
	if out[0].geometry.type!="MultiLineString" or not _same(out[0].geometry.coordinates[0],[[0,10],[40,10]]) or not _same(out[0].geometry.coordinates[1],[[80,10],[100,10]]):return "the road beside the deck: %s" % [out[0].geometry]
	if not _same(out[1].geometry.coordinates,[[40,10],[60,10],[80,10]]) or out[1].tags.bridge!="yes" or out[0].tags.has("bridge"):return "the deck: %s" % [out[1]]
	out=Shifts.bridged(Vector2i(1,0),[_road("w1",[[82,10],[38,10]]),_road("w1",[[0,90],[100,90]])],table)
	return true if out.map(func(f):return f.id)==["w1b","w1"] else "a stump of 2 m stayed: %s" % [out]
