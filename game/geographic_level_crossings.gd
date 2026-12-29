extends RefCounted
## Mapped level crossings: the places where a road in the tile data meets a
## mapped railway at grade. The export keeps no OSM crossing nodes, so the
## evidence is the geometry itself: a road way and a railway=rail way that
## intersect in plan with neither on a bridge, in a tunnel or on another layer.
## (About a fifth of real crossings lost their shared node in the export, e.g.
## Alappuzha's Beach Road, so a shared vertex is not required.) A road may cross
## the game's track at rail level only within RADIUS of such a point on that
## same road; everywhere else the track was rebuilt onto the street map and the
## crossing is a phantom. Rendering only; worker-local, neighbour tiles are
## read only when a query reaches them. RADIUS covers the rebuilt station
## yards, whose outer roads lie up to about 40 m from the mapped tracks, so a
## real crossing stays whole across the game's yard; the nearest phantom found
## by the audit (Kizhavana Road over the Ernakulam fan) is 100 m from its own.
const RADIUS:=60.0
const TILE:=512.0
var geo
var tiles:={}

func _init(data=null,key=null,features=null) -> void:
	geo=data
	if key!=null and features!=null:tiles[key]=scan(features,Vector2(key)*TILE)

static func road_at_grade(tags: Dictionary) -> bool:
	return tags.get("highway","") not in ["proposed","construction","steps",""] and tags.get("bridge","no")=="no" and tags.get("tunnel","no")=="no" and float(tags.get("layer","0"))==0

static func rail_at_grade(tags: Dictionary) -> bool:
	return tags.get("railway","")=="rail" and tags.get("bridge","no")=="no" and tags.get("tunnel","no")=="no" and float(tags.get("layer","0"))==0

static func _lines(geometry: Dictionary) -> Array:
	return geometry.coordinates if geometry.type=="MultiLineString" else ([geometry.coordinates] if geometry.type=="LineString" else [])

## Absolute crossing points {way, point} for one tile's features.
static func scan(features: Array,offset: Vector2) -> Array:
	var rails:=[]
	for f in features:
		if f.kind!="rail" or not rail_at_grade(f.tags):continue
		for line in _lines(f.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				rails.append([a,b,Rect2(a,Vector2.ZERO).expand(b)])
	var found:=[]
	if rails.is_empty():return found
	for f in features:
		if f.kind!="road" or not road_at_grade(f.tags):continue
		for line in _lines(f.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var bounds:=Rect2(a,Vector2.ZERO).expand(b)
				for r in rails:
					if not bounds.intersects(r[2],true):continue
					var hit=Geometry2D.segment_intersects_segment(a,b,r[0],r[1])
					if hit!=null:found.append({way=f.id,point=hit+offset})
	return found

## The gate sites the game builds (data/terrain/level_crossings.json), for the road
## pieces that lead to them: the map often splits a road into two ways at the railway,
## and only one of them then "crosses" it; the other must still reach the deck.
## Loaded once, shared by the worker threads that build road tiles.
const SITES_PATH:="res://data/terrain/level_crossings.json"
const SITE_CELL:=128.0
const GATE_ROAD:=60.0 # houses are looked at to this far from a gate (by_gate_road)
static var _sites:={}
static var _sites_from:="" # the file they are from: the railway without its mapped loops has its own
static var _sites_lock:=Mutex.new()

## Sites in cells: Vector2i -> [{point: Vector2, road: Vector2, half: float (road half width), row}].
static func site_cells() -> Dictionary:
	_sites_lock.lock()
	var path:=preload("res://game/level_crossing_view.gd").sites_path()
	if _sites_from!=path:
		_sites_from=path;_sites={}
		var data=JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if data is Dictionary:
			for row: Dictionary in data.get("crossings",[]):
				var p:=Vector2(row.point[0],row.point[2])
				var key:=Vector2i(floori(p.x/SITE_CELL),floori(p.y/SITE_CELL))
				if not _sites.has(key):_sites[key]=[]
				_sites[key].append({point=p,road=Vector2(row.road[0],row.road[1]).normalized(),half=float(row.width)*.5,row=row})
	var found:=_sites
	_sites_lock.unlock()
	return found

## Whether a gate stands within `reach` of this place (absolute), whatever road is meant.
static func site_within(at: Vector2,reach: float) -> bool:
	var cells:=site_cells()
	for x in range(floori((at.x-reach)/SITE_CELL),floori((at.x+reach)/SITE_CELL)+1):
		for z in range(floori((at.y-reach)/SITE_CELL),floori((at.y+reach)/SITE_CELL)+1):
			for site: Dictionary in cells.get(Vector2i(x,z),[]):
				if at.distance_to(site.point)<=reach:return true
	return false

## Whether this outline (absolute) comes nearer than `gap` to the drawn edge of a gate's own road, on the way up to
## the gate that its row holds (`approaches`: across and along the road, +z against its direction).
static func by_gate_road(ring: PackedVector2Array,gap: float) -> bool:
	var bounds:=Rect2(ring[0],Vector2.ZERO)
	for p in ring:bounds=bounds.expand(p)
	var at:=bounds.get_center()
	var cells:=site_cells()
	for x in range(floori((at.x-GATE_ROAD)/SITE_CELL),floori((at.x+GATE_ROAD)/SITE_CELL)+1):
		for z in range(floori((at.y-GATE_ROAD)/SITE_CELL),floori((at.y+GATE_ROAD)/SITE_CELL)+1):
			for site: Dictionary in cells.get(Vector2i(x,z),[]):
				if at.distance_to(site.point)>GATE_ROAD:continue
				var road: Vector2=site.road;var room: float=site.half+gap
				for side: Array in site.row.get("approaches",[]):
					var a: Vector2=site.point
					for q: Array in side:
						var b: Vector2=site.point-road*float(q[1])+Vector2(-road.y,road.x)*float(q[0])
						if bounds.grow(room).intersects(Rect2(a,Vector2.ZERO).expand(b),true) and _near_ring(a,b,ring,room):return true
						a=b
	return false

static func _near_ring(a: Vector2,b: Vector2,ring: PackedVector2Array,room: float) -> bool:
	if Geometry2D.is_point_in_polygon(a,ring):return true
	for i in ring.size():
		var pair:=Geometry2D.get_closest_points_between_segments(a,b,ring[i],ring[(i+1)%ring.size()])
		if pair[0].distance_to(pair[1])<room:return true
	return false

## A gate site whose road runs through `centre` (absolute) along `axis`: within `reach`
## of the site along the road, on its centre line (half the road plus `slack` across it),
## and within 25° of its direction (`min_dot`: the cosine). Roads that end at the railway
## elsewhere, or run beside it, are not such a road.
static func site_on_road(centre: Vector2,axis: Vector2,reach: float,slack: float=2.5,cells=null,min_dot: float=.906) -> bool:
	if axis.length_squared()<.000001:return false
	axis=axis.normalized()
	if cells==null:cells=site_cells()
	for x in range(floori((centre.x-reach)/SITE_CELL),floori((centre.x+reach)/SITE_CELL)+1):
		for z in range(floori((centre.y-reach)/SITE_CELL),floori((centre.y+reach)/SITE_CELL)+1):
			for site: Dictionary in cells.get(Vector2i(x,z),[]):
				if absf(axis.dot(site.road))<min_dot:continue
				var to: Vector2=centre-site.point
				if absf(to.dot(site.road))>reach:continue
				if absf(to.cross(site.road))>float(site.half)+slack:continue
				return true
	return false

## Bit 1: this way crosses a mapped railway near `area` (absolute metres).
## Bit 2: some road does.
func near(way: String,area: Rect2) -> int:
	var grown:=area.grow(RADIUS);var flags:=0
	for x in range(floori(grown.position.x/TILE),floori(grown.end.x/TILE)+1):
		for z in range(floori(grown.position.y/TILE),floori(grown.end.y/TILE)+1):
			var key:=Vector2i(x,z)
			if not tiles.has(key):
				var features: Array=[]
				if geo is Object and geo.has_method("tile"):features=geo.tile(key).get("features",[])
				tiles[key]=scan(features,Vector2(key)*TILE)
			for item in tiles[key]:
				if not grown.has_point(item.point):continue
				flags|=2
				if item.way==way:return 3
	return flags
