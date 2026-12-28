extends RefCounted
## The course of the roads near the line, as the game draws them (docs/road-shifts.md): curves instead of the map's
## corners, square crossings, clear of the overhead posts and the ballast. geographic_data.gd tile() passes every tile
## through here, so all who read a tile's roads (surface, junctions, traffic, houses, planting) see them in one place.
## Drawing only. TRAIN_GAME_NO_ROAD_SHIFTS=1 leaves the map's lines as they are (for pictures of before and after).
## tools/maps/road_course.py makes the file; tools/maps/shifted_roads.py is the same for the map tools.
const PATH := "res://assets/models/scenery/road-shifts.json"
const MORE := 128                # a line with this added to its number is one more piece of it (a street that ends at a ramp and goes on beyond)
static var _mutex := Mutex.new() # tiles are read on worker threads
static var _tiles := {}          # "x_z": [bytes, the tile's lines: zlib, base64]
static var _corners := {}        # "x_z": the same for the rounded corners where roads meet
static var _read := false

static func _table() -> Dictionary:
	_mutex.lock()
	if not _read:
		_read=true
		if FileAccess.file_exists(PATH) and OS.get_environment("TRAIN_GAME_NO_ROAD_SHIFTS")!="1":
			var data=JSON.parse_string(FileAccess.get_file_as_string(PATH))
			if data is Dictionary:_tiles=data.get("tiles",{});_corners=data.get("corners",{})
	_mutex.unlock()
	return _tiles

## One tile's lines: {"road id|which one of that id in the tile|which line of it": [[x, z], ...]} (centimetres, 64 m
## of room round the tile).
static func unpack(row: Array) -> Dictionary:
	var out:={}
	var raw:=Marshalls.base64_to_raw(row[1]).decompress(int(row[0]),FileAccess.COMPRESSION_DEFLATE)
	if raw.size()<2:return out
	var at:=2
	for i in raw.decode_u16(0):
		var size:=raw[at]
		var way:=raw.slice(at+1,at+1+size).get_string_from_ascii()
		at+=1+size
		var count:=raw.decode_u16(at+3)
		var points:=[];points.resize(count)
		for k in count:points[k]=[raw.decode_u16(at+5+k*4)*.01-64.0,raw.decode_u16(at+7+k*4)*.01-64.0]
		if raw[at+2]>=MORE:
			var name:="%s|%d" % [way,raw.decode_u16(at)]
			if not out.has(name):out[name]=[]
			out[name].append(points)
		else:out["%s|%d|%d" % [way,raw.decode_u16(at),raw[at+2]]]=points
		at+=5+count*4
	return out

## The tile just read, its roads on their drawn lines. `table`: another set of roads, for tests.
static func apply(key: Vector2i,tile: Dictionary,table: Dictionary={}) -> Dictionary:
	var row=(table if not table.is_empty() else _table()).get("%d_%d" % [key.x,key.y])
	if row==null or not tile.has("features"):return tile
	var lines:=unpack(row)
	var seen:={}
	for feature: Dictionary in tile.features:
		if feature.kind!="road":continue
		var id: String=str(feature.get("id",""))
		var nth: int=seen.get(id,0)
		seen[id]=nth+1
		var several: bool=feature.geometry.type=="MultiLineString"
		for part in (feature.geometry.coordinates.size() if several else 1):
			var points=lines.get("%s|%d|%d" % [id,nth,part])
			if points==null:continue
			if several:feature.geometry.coordinates[part]=points
			else:feature.geometry.coordinates=points
		var more=lines.get("%s|%d" % [id,nth])
		if more!=null:
			feature.geometry={type="MultiLineString",coordinates=(feature.geometry.coordinates if several else [feature.geometry.coordinates])+more}
		# A piece that lies under a ramp for all its length has no points left.
		if feature.geometry.type=="MultiLineString":feature.geometry.coordinates=feature.geometry.coordinates.filter(func(q):return q.size()>1)
	tile.features=tile.features.filter(func(f):return f.kind!="road" or not f.geometry.coordinates.is_empty())
	return tile

## The rounded corners of a tile: [{a, b (the two roads' ids), points: PackedVector2Array}] (metres in the tile): the
## place where the roads' edges cross, then an arc from the edge of `a` to the edge of `b`.
static func corners(key: Vector2i) -> Array:
	_table()
	var row=_corners.get("%d_%d" % [key.x,key.y])
	if row==null:return []
	var out:=[]
	var raw:=Marshalls.base64_to_raw(row[1]).decompress(int(row[0]),FileAccess.COMPRESSION_DEFLATE)
	if raw.size()<2:return out
	var at:=2
	for i in raw.decode_u16(0):
		var names:=[]
		for side in 2:
			names.append(raw.slice(at+1,at+1+raw[at]).get_string_from_ascii());at+=1+raw[at]
		var points:=PackedVector2Array()
		for k in raw[at]:points.append(Vector2(raw.decode_u16(at+1+k*4)*.01-64.0,raw.decode_u16(at+3+k*4)*.01-64.0))
		at+=1+raw[at]*4
		out.append({a=names[0],b=names[1],points=points})
	return out
