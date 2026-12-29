extends RefCounted
## The course of the roads near the line, as the game draws them (docs/road-shifts.md): curves instead of the map's
## corners, square crossings, clear of the overhead posts and the ballast. geographic_data.gd tile() passes every tile
## through here, so all who read a tile's roads (surface, junctions, traffic, houses, planting) see them in one place.
## Drawing only. TRAIN_GAME_NO_ROAD_SHIFTS=1 leaves the map's lines as they are (for pictures of before and after).
## tools/maps/road_course.py makes the file; tools/maps/shifted_roads.py is the same for the map tools.
const PATH := "res://assets/models/scenery/road-shifts.json"
const DECKS := "res://assets/models/scenery/road-decks.json"
const MORE := 128                # a line with this added to its number is one more piece of it (a street that ends at a ramp and goes on beyond)
static var _mutex := Mutex.new() # tiles are read on worker threads
static var _tiles := {}          # "x_z": [bytes, the tile's lines: zlib, base64]
static var _corners := {}        # "x_z": the same for the rounded corners where roads meet
static var _read := false
static var _decks := {}         # Vector2i(tile): the bridges that the map has not
static var _decks_read := false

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

## The bridges that the map has not (tools/maps/decks_over.py): Vector2i(tile) -> [{way, line}].
static func decks() -> Dictionary:
	_mutex.lock()
	if not _decks_read:
		_decks_read=true
		if FileAccess.file_exists(DECKS) and OS.get_environment("TRAIN_GAME_NO_ROAD_SHIFTS")!="1":
			for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(DECKS)).decks:
				var middle:=Vector2(row.line[0][0]+row.line[-1][0],row.line[0][1]+row.line[-1][1])*.5
				_decks.get_or_add(Vector2i(floori(middle.x/512.0),floori(middle.y/512.0)),[]).append(row)
	_mutex.unlock()
	return _decks

## A tile's roads with those bridges, as shifted_roads.py bridged(): the road is cut at a deck's ends and the piece
## between, named as the road with a "b", is a bridge. Before the lines are counted.
static func bridged(key: Vector2i,features: Array,table: Dictionary={}) -> Array:
	var rows: Array=(table if not table.is_empty() else decks()).get(key,[])
	if rows.is_empty():return features
	var out:=[]
	for f: Dictionary in features:
		var own:=rows.filter(func(r):return f.kind=="road" and r.way==str(f.get("id","")))
		if own.is_empty():out.append(f);continue
		var rest: Array=f.geometry.coordinates if f.geometry.type=="MultiLineString" else [f.geometry.coordinates]
		var over:=[]
		for deck: Dictionary in own:
			var left:=[]
			for line: Array in rest:
				var a:=_along(line,Vector2(deck.line[0][0]-key.x*512.0,deck.line[0][1]-key.y*512.0));var b:=_along(line,Vector2(deck.line[-1][0]-key.x*512.0,deck.line[-1][1]-key.y*512.0))
				if a.y>.5 or b.y>.5:left.append(line);continue
				var long: float=_stations(line)[-1];var lo:=minf(a.x,b.x);var hi:=maxf(a.x,b.x)
				if lo<3.0:lo=0.0
				if long-hi<3.0:hi=long
				over.append(_part(line,lo,hi))
				if lo>0.0:left.append(_part(line,0.0,lo))
				if hi<long:left.append(_part(line,hi,long))
			rest=left
		if over.is_empty():out.append(f);continue
		if not rest.is_empty():
			var part:=f.duplicate();part.geometry={type="LineString",coordinates=rest[0]} if rest.size()==1 else {type="MultiLineString",coordinates=rest}
			out.append(part)
		for line: Array in over:
			var deck:=f.duplicate(true);deck.id=str(f.id)+"b";deck.tags.bridge="yes";deck.tags.layer="1";deck.geometry={type="LineString",coordinates=line}
			out.append(deck)
	return out

static func _stations(line: Array) -> PackedFloat64Array:
	var out:=PackedFloat64Array([0.0])
	for i in range(1,line.size()):out.append(out[-1]+Vector2(line[i][0]-line[i-1][0],line[i][1]-line[i-1][1]).length())
	return out

## (metres along the line to its nearest place to p, how far that is).
static func _along(line: Array,p: Vector2) -> Vector2:
	var best:=Vector2(0,INF);var marks:=_stations(line)
	for i in range(1,line.size()):
		var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
		var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
		if q.distance_to(p)<best.y-1e-5:best=Vector2(marks[i-1]+a.distance_to(q),q.distance_to(p))
	return best

static func _part(line: Array,a: float,b: float) -> Array:
	var marks:=_stations(line)
	var at:=func(m: float) -> Array:
		var k:=1
		while k<marks.size()-1 and marks[k]<m:k+=1
		var t: float=(m-marks[k-1])/maxf(marks[k]-marks[k-1],.0001)
		return [snappedf(lerpf(line[k-1][0],line[k][0],t),.01),snappedf(lerpf(line[k-1][1],line[k][1],t),.01)]
	var out:=[at.call(a)]
	for i in line.size():
		if marks[i]>a+.05 and marks[i]<b-.05:out.append(line[i])
	out.append(at.call(b))
	return out

## The tile just read, its roads on their drawn lines. `table`: another set of roads, for tests.
static func apply(key: Vector2i,tile: Dictionary,table: Dictionary={}) -> Dictionary:
	var row=(table if not table.is_empty() else _table()).get("%d_%d" % [key.x,key.y])
	if not tile.has("features"):return tile
	preload("res://game/water_levels.gd").tile(tile.features)
	if table.is_empty():tile.features=bridged(key,tile.features)
	if row==null:return tile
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
