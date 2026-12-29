extends RefCounted
## Render-only formation grading. Absolute chainage keeps tile borders identical;
## smooth station transitions avoid the old 500 m width steps. No track is moved.
const RUNNING_HALF_WIDTH := 14.0
const STATION_TAPER := 280.0
const CELL := 500.0

static func regions(route: Dictionary,operations: Dictionary) -> Array:
	var result:=[]
	for i in operations.stations.size():
		var width:=32.0
		for road in operations.stations[i].roads:width=maxf(width,absf(road.offset)+28)
		var s: float=route.stations[i].s
		# Retain the complete previously protected station/ladder envelope. Only
		# the outside transition changes; detailed precinct grading applies last.
		result.append({start=floorf((s-850)/CELL)*CELL,end=(ceili((s+850)/CELL)+1)*CELL,width=width,outer=width-28.0,centre=s})
	return result

## In a cutting the station's flat formation stops CUT_MARGIN beyond its
## outermost road, except along the platforms and building (PLATFORM_REACH
## either side of the station), where the full width is kept. Cutting the
## whole station envelope through a hill left a walled trench 28 m beyond the
## outer track, with mapped roads hanging over it (Kottayam south, Dec 2026).
const CUT_MARGIN := 9.0
const PLATFORM_REACH := 340.0
const PLATFORM_TAPER := 100.0

static func cut_half_width(bins: Dictionary,s: float) -> float:
	var width:=RUNNING_HALF_WIDTH
	for region in bins.get(floori(s/CELL),[]):
		var outside:=maxf(region.start-s,s-region.end)
		var weight:=1.0-smoothstep(0,STATION_TAPER,outside)
		var full: float=region.width
		if region.has("centre"):
			var away:=absf(s-float(region.centre))
			full=lerpf(full,float(region.outer)+CUT_MARGIN,smoothstep(PLATFORM_REACH,PLATFORM_REACH+PLATFORM_TAPER,away))
		width=maxf(width,lerpf(RUNNING_HALF_WIDTH,full,weight))
	return width

static func index(regions: Array) -> Dictionary:
	var bins:={}
	for region in regions:
		for key in range(floori((region.start-STATION_TAPER)/CELL),floori((region.end+STATION_TAPER)/CELL)+1):
			if not bins.has(key):bins[key]=[]
			bins[key].append(region)
	return bins

static func include_running_roads(regions: Array,edges: Dictionary,nodes: Dictionary) -> void:
	# Some mapped parallel lines are 16 m from the route reference. Retain the
	# terrain grid around their real position without broadening every rural bank.
	for id: String in edges:
		if "_DEPOT_" in id:continue
		var edge: Dictionary=edges[id]
		var lateral: float=maxf(absf(edge.lateral),maxf(absf(nodes[edge.a].lateral),absf(nodes[edge.b].lateral)))
		if lateral<=6:continue
		var start: float=minf(edge.chainage_start,edge.chainage_end)
		var end: float=maxf(edge.chainage_start,edge.chainage_end)
		var width:=lateral+12.0
		if regions.any(func(region):return region.start<=start and region.end>=end and region.width>=width):continue
		regions.append({start=start,end=end,width=width})

static func half_width(bins: Dictionary,s: float) -> float:
	var width:=RUNNING_HALF_WIDTH
	for region in bins.get(floori(s/CELL),[]):
		var outside:=maxf(region.start-s,s-region.end)
		var weight:=1.0-smoothstep(0,STATION_TAPER,outside)
		width=maxf(width,lerpf(RUNNING_HALF_WIDTH,region.width,weight))
	return width

const Tunnels := preload("res://game/geographic_tunnels.gd")

## A mapped road under a dry rail bridge: the ground is cut to give the road
## headroom. At a crossing C (the point of the road nearest a bridge span's
## centre line, within 6 m, with rail level y_C), the floor is
##   y_C - UNDERPASS_DEPTH + UNDERPASS_GRADE * max(0, |p - C| - UNDERPASS_FLAT)
##       + max(0, |p - C| - (UNDERPASS_REACH - UNDERPASS_END))
## across the road width plus UNDERPASS_VERGE each side, with 1:1 side walls
## (+1 m per metre beyond that), and never above the ground it replaces.
## |p - C| is straight-line distance from the crossing, so along the road the
## ramp is UNDERPASS_GRADE. Applied after grade(), within UNDERPASS_REACH of a
## bridge span's chainage.
const UNDERPASS_DEPTH := 6.4
const UNDERPASS_VERGE := 2.0
const UNDERPASS_GRADE := .075
const UNDERPASS_FLAT := 6.0
const UNDERPASS_REACH := 160.0
const UNDERPASS_END := 20.0
const UNDERPASS_SHORE := 15.0     # water this near a road under the railway would run into its trench: as tools/maps/road_surfaces.py
const UNDERPASS_DRY := .3
const UNDERPASS_GIRDERS := Vector2(1.12,2.0)
const UNDERPASS_LEAST := 2.5
const UNDERPASS_STEEP := .2
const UNBRIDGED_REACH := 4.0     # a road this near a track without a bridge crosses it
const UNDERPASS_TRACK_BED := 4.5 # half the width of track bed that a cutting may not take
const UNDERPASS_SKIP := ["footway","path","steps","cycleway","pedestrian","bridleway","corridor","platform"]
const ROAD_WIDTHS := {"motorway":10.0,"trunk":9.0,"primary":8.0,"secondary":6.5,"tertiary":5.5,"residential":4.5,"service":3.6,"track":2.8}

static func underpass(geo,x: float,z: float,rail: Dictionary,height: float) -> float:
	if rail.distance>UNDERPASS_REACH or height<=rail.height-UNDERPASS_DEPTH:return height
	# Never from under a track that is not on a bridge: the cutting's sloping
	# sides otherwise ran on past both ends of a short span and left the track
	# bed hanging (ten small bridges map-wide, up to 6 m). The bed ends in a
	# steep face at the abutment instead.
	# Loops and crossovers are not in the rail index: the whole flat formation
	# beside a track that is not on a bridge is kept, as wide as grade() made it.
	if not rail.get("bridge",false):
		var plain: bool=rail.get("depot",false) or rail.get("yard",false)
		var bed: float=12.0 if plain else half_width(geo.formation_bins,rail.s)
		if rail.distance<maxf(UNDERPASS_TRACK_BED,bed):return height
	if geo.bridge_at(rail.s-UNDERPASS_REACH).is_empty() and geo.bridge_at(rail.s).is_empty() and geo.bridge_at(rail.s+UNDERPASS_REACH).is_empty():
		var near:=false
		for span in geo.bridge_bins.get(floori(rail.s/500),[])+geo.bridge_bins.get(floori(rail.s/500)-1,[])+geo.bridge_bins.get(floori(rail.s/500)+1,[]):
			if rail.s>=span.start-UNDERPASS_REACH and rail.s<=span.end+UNDERPASS_REACH:near=true;break
		if not near:return height
	var p:=Vector2(x,z)
	var result:=height
	var tiles:={}
	for o in [Vector2(-UNDERPASS_REACH,-UNDERPASS_REACH),Vector2(UNDERPASS_REACH,-UNDERPASS_REACH),Vector2(-UNDERPASS_REACH,UNDERPASS_REACH),Vector2(UNDERPASS_REACH,UNDERPASS_REACH)]:
		tiles[Vector2i(floori((x+o.x)/512),floori((z+o.y)/512))]=true
	for key: Vector2i in tiles:
		for road in underpass_roads(geo,key):
			var to_c: float=p.distance_to(road.crossing)
			if to_c>UNDERPASS_REACH:continue
			# The last UNDERPASS_END metres rise 1:1, so the cut always closes.
			var floor_y:=floor_at(road,to_c)
			if floor_y>=result:continue
			var d:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,road.a,road.b))
			result=minf(result,floor_y+maxf(0.0,d-road.half-UNDERPASS_VERGE))
	return result

## Road segments (world xz, with half width) of the tile's ways that pass under
## a rail bridge (within 6 m of a bridge span's centre line somewhere along
## them). Cached per geo, so once per worker and tile.
## Whether a height asked for somewhere in this 512 m tile could need the tile's
## underpass roads: a rail within reach of it, itself within reach of a bridge
## (the tests underpass() makes before it reads any tile, widened a little).
static func tile_near_bridge(geo,key: Vector2i) -> bool:
	var reach:=UNDERPASS_REACH*2.0
	for cx in range(floori((key.x*512.0-reach)/geo.CELL),floori((key.x*512.0+512.0+reach)/geo.CELL)+1):
		for cz in range(floori((key.y*512.0-reach)/geo.CELL),floori((key.y*512.0+512.0+reach)/geo.CELL)+1):
			for index in geo.rail_bins.get(Vector2i(cx,cz),[]):
				var segment: Dictionary=geo.segments[index]
				var from: float=segment.s
				var to: float=segment.get("end_s",from+64.0)
				for bin in range(floori((minf(from,to)-reach)/500),floori((maxf(from,to)+reach)/500)+1):
					for span in geo.bridge_bins.get(bin,[]):
						if maxf(from,to)>=span.start-reach and minf(from,to)<=span.end+reach:return true
	return false

## Underpass roads another copy of the terrain data worked out (on a worker
## thread, ahead of the camera): kept as this copy's own.
static func adopt(geo,found: Dictionary) -> void:
	if not geo.has_meta("underpass_roads"):geo.set_meta("underpass_roads",{})
	var cache: Dictionary=geo.get_meta("underpass_roads")
	for key in found:
		if not cache.has(key):cache[key]=found[key]

static func underpass_roads(geo,key: Vector2i) -> Array:
	if not geo.has_meta("underpass_roads"):geo.set_meta("underpass_roads",{})
	var cache: Dictionary=geo.get_meta("underpass_roads")
	if cache.has(key):return cache[key]
	var found:=[]
	var tile_features: Array=geo.tile(key).get("features",[])
	for feature in tile_features:
		if feature.kind!="road":continue
		var tags: Dictionary=feature.get("tags",{})
		var kind: String=str(tags.get("highway",""))
		if kind in UNDERPASS_SKIP or str(tags.get("bridge","no"))!="no" or str(tags.get("tunnel","no"))!="no":continue
		for line in feature.geometry.coordinates if feature.geometry.type=="MultiLineString" else [feature.geometry.coordinates]:
			var points:=PackedVector2Array()
			for c in line:points.append(Vector2(c[0]+key.x*512,c[1]+key.y*512))
			var best:={distance=6.0}
			var unbridged:=PackedVector2Array() # where the road meets a track that has no bridge
			for i in range(1,points.size()):
				var a: Vector2=points[i-1];var b: Vector2=points[i]
				var mid:=(a+b)*.5
				# No point of the segment is nearer the rail than this allows.
				if geo.nearest_rail(mid.x,mid.y).distance>a.distance_to(b)*.5+6.0:continue
				var count:=maxi(1,ceili(a.distance_to(b)/2.0))
				for k in count+1:
					var q:=a.lerp(b,k/float(count))
					var r: Dictionary=geo.nearest_rail(q.x,q.y)
					if r.get("bridge",false):
						if r.distance<best.distance:best={distance=r.distance,crossing=q,rail_y=float(r.height),s=float(r.s)}
					elif r.distance<UNBRIDGED_REACH:unbridged.append(q)
			if not best.has("crossing"):continue
			if preload("res://game/crossing_banks.gd").sunk(str(feature.get("id","")),best.crossing):continue   # it has a cutting of its own
			# The bridge must carry every track the road passes under. Where a loop
			# laid beside the bridged line has no bridge of its own (Kollam roads 3
			# and 5, 19 and 29 m from the main line), a cutting for the road would
			# leave that track over a 6 m trench: no underpass there at all.
			var blocked:=false
			for q in unbridged:
				if q.distance_to(best.crossing)<=UNDERPASS_REACH:blocked=true;break
			if blocked:continue
			# A road along a river under a river bridge is in the water: no trench.
			if _in_water(tile_features,best.crossing-Vector2(key*512)):continue
			# Beside water the floor stays over it; with too little room left under the girders the road ends, and nothing is dug.
			var floor_y: float=water_near(geo,best.crossing)+UNDERPASS_DRY
			if floor_y>best.rail_y-_girders(geo,best.s)-UNDERPASS_LEAST:continue
			var low: bool=floor_y+UNDERPASS_DEPTH>best.rail_y     # less than the usual headroom: it gets a height bar and a wall to the water
			best.rail_y=maxf(best.rail_y,floor_y+UNDERPASS_DEPTH)
			var half: float=ROAD_WIDTHS.get(kind.trim_suffix("_link"),4.5)*.5
			for i in range(1,points.size()):found.append({a=points[i-1],b=points[i],half=half,crossing=best.crossing,rail_y=best.rail_y,low=low,s=best.s,way=str(feature.get("id","")),grade=UNDERPASS_STEEP if low else UNDERPASS_GRADE})
			if low:_next_roads(tile_features,key,points,found)
	cache[key]=found
	return found

## The floor of a road's cutting (a row of underpass_roads) so far from its place under the railway.
static func floor_at(road: Dictionary,to_c: float) -> float:
	return road.rail_y-UNDERPASS_DEPTH+road.grade*maxf(0.0,to_c-UNDERPASS_FLAT)+maxf(0.0,to_c-(UNDERPASS_REACH-UNDERPASS_END))

## A road just over the water climbs steeply, and its cutting goes on along the roads it leads into within 40 m (next_roads).
static func _next_roads(features: Array,key: Vector2i,points: PackedVector2Array,found: Array) -> void:
	var from: Dictionary=found[-1]
	var ends:=[points[0],points[-1]].filter(func(p: Vector2) -> bool: return p.distance_to(from.crossing)<40.0)
	for feature in features:
		if feature.kind!="road" or str(feature.get("id",""))==from.way:continue
		var tags: Dictionary=feature.get("tags",{})
		var kind: String=str(tags.get("highway",""))
		if kind in UNDERPASS_SKIP or str(tags.get("bridge","no"))!="no" or str(tags.get("tunnel","no"))!="no":continue
		for line in feature.geometry.coordinates if feature.geometry.type=="MultiLineString" else [feature.geometry.coordinates]:
			var own:=PackedVector2Array()
			for c in line:own.append(Vector2(c[0]+key.x*512,c[1]+key.y*512))
			if not ends.any(func(p: Vector2) -> bool: return p.distance_to(own[0])<.3 or p.distance_to(own[-1])<.3):continue
			for i in range(1,own.size()):
				var row: Dictionary=from.duplicate()
				row.a=own[i-1];row.b=own[i];row.half=ROAD_WIDTHS.get(kind.trim_suffix("_link"),4.5)*.5;row.way=str(feature.get("id",""));row.low=false
				found.append(row)

## How far the girders of the railway bridge at a chainage reach below the rails: the room tools/build_rail_bridges.gd left them.
static var rooms:={}     # (that tool makes the file anew: it notes the rooms of the former one here)
static func _girders(geo,s: float) -> float:
	var span: Dictionary=geo.bridge_at(s)
	return maxf(UNDERPASS_GIRDERS.x,float(rooms.get(roundi(span.get("start",0.0)),preload("res://game/rail_bridge_works.gd").row(span).get("room",UNDERPASS_GIRDERS.y))))

## The level of the highest water within `within` of a place, -INF with none.
static func water_near(geo,at: Vector2,within:=UNDERPASS_SHORE) -> float:
	return level_near(waters(geo,at,within),at,within)

## The water of the tiles within `within` of a place: [{corner, feature}]. (Read once: a tile is read from its file each time.)
static func waters(geo,at: Vector2,within: float) -> Array:
	var found:=[]
	var reach:=Vector2.ONE*within
	var from:=Vector2i(((at-reach)/512).floor());var to:=Vector2i(((at+reach)/512).floor())
	for tx in range(from.x,to.x+1):
		for tz in range(from.y,to.y+1):
			for feature in geo.tile(Vector2i(tx,tz)).get("features",[]):
				if feature.kind=="water":found.append({corner=Vector2(tx,tz)*512,feature=feature})
	return found

static func level_near(water: Array,at: Vector2,within: float) -> float:
	var highest:=-INF
	for w in water:
		var level:=float(w.feature.get("water_height",0.0))
		if level>highest and (_in_water([w.feature],at-w.corner) or _near_shore(w.feature.geometry,at-w.corner,within)):highest=level
	return highest

static func _near_shore(geometry: Dictionary,local: Vector2,within: float) -> bool:
	for polygon in geometry.coordinates if geometry.type=="MultiPolygon" else [geometry.coordinates]:
		for ring in polygon:
			for i in range(1,ring.size()):
				var a:=Vector2(ring[i-1][0],ring[i-1][1]);var b:=Vector2(ring[i][0],ring[i][1])
				if local.distance_squared_to(Geometry2D.get_closest_point_to_segment(local,a,b))<=within*within:return true
	return false

static func _in_water(features: Array,local: Vector2) -> bool:
	for feature in features:
		if feature.kind!="water":continue
		var geometry: Dictionary=feature.geometry
		var polygons: Array=geometry.coordinates if geometry.type=="MultiPolygon" else [geometry.coordinates]
		for polygon in polygons:
			if polygon.is_empty():continue
			var ring:=PackedVector2Array()
			for c in polygon[0]:ring.append(Vector2(c[0],c[1]))
			if Geometry2D.is_point_in_polygon(local,ring):return true
	return false

## `cut_width` (cut_half_width) narrows the flat formation where the ground
## stands above it; it blends in with the cut depth so the edge stays continuous.
static func grade(natural: float,rail: Dictionary,width: float,cut_width: float=-1.0) -> float:
	if cut_width>=0.0 and cut_width<width and not rail.get("bridge",false):
		width=lerpf(width,cut_width,smoothstep(.5,2.5,natural-(rail.height-.15)))
	var shaped_ground:=_grade(natural,rail,width)
	if rail.has("s") and not rail.get("bridge",false):
		return Tunnels.cover(shaped_ground,natural,rail.height-.15,rail.s,rail.distance)
	return shaped_ground

static func _grade(natural: float,rail: Dictionary,width: float) -> float:
	if rail.get("bridge",false):
		# Preserve open space beneath bridge decks, including noisy radar returns.
		return minf(natural,lerpf(rail.height-.8,natural,smoothstep(width,width+58,rail.distance)))
	var formation: float=rail.height-.15
	var d: float=rail.distance
	if d<=width:return formation
	# Gentle blend for low ground differences, depots and yards (pre-26 Nov 2026).
	var run:=clampf(12.0+absf(natural-formation)*2.5,18.0,90.0)
	if rail.get("depot",false) or rail.get("yard",false):run=58.0
	var gentle:=lerpf(formation,natural,smoothstep(width,width+run,d))
	if rail.get("depot",false) or rail.get("yard",false):return gentle
	var depth:=natural-formation
	if depth>0:
		# Cutting: a lined side drain, then a cut face. Shallow cuts are 1:1.5
		# earth slopes; deeper ones stand nearly vertical in laterite (2:1).
		var shaped:=cutting(formation,natural,d-width)
		return lerpf(gentle,shaped,smoothstep(1.0,2.5,depth))
	# Embankment: 1:2 side slopes with a lightly rounded top and toe.
	var t:=clampf((d-width)/(-depth*2.0),0.0,1.0)
	var bank:=lerpf(formation,natural,lerpf(t,smoothstep(0.0,1.0,t),.4))
	return lerpf(gentle,bank,smoothstep(.8,2.0,-depth))

const DRAIN_WIDTH := 1.6
const DRAIN_DEPTH := .55

## Lateral offset beyond the formation edge -> ground height in a cutting.
static func cutting(formation: float,natural: float,offset: float) -> float:
	var depth:=natural-formation
	if offset<DRAIN_WIDTH:return formation-DRAIN_DEPTH*sin(PI*offset/DRAIN_WIDTH)
	var slope:=lerpf(1.5,.5,smoothstep(3.0,8.0,depth)) # horizontal per vertical
	var t:=clampf((offset-DRAIN_WIDTH)/maxf(.01,depth*slope),0.0,1.0)
	# Slightly convex crest where the weathered top meets the land.
	return lerpf(formation,natural,lerpf(t,1.0-(1.0-t)*(1.0-t),.25))

## Ground-height difference worth refining to 2 m. Shallower cuts and banks
## read well enough on the 8 m terrain grid and are not worth the triangles.
static func shaped(natural: float,formation: float) -> bool:
	return natural-formation>3.0 or formation-natural>2.5

## Lateral reach of the shaped earthwork beyond the formation edge.
static func reach(natural: float,formation: float) -> float:
	var depth:=natural-formation
	if depth>0:return DRAIN_WIDTH+depth*lerpf(1.5,.5,smoothstep(3.0,8.0,depth))
	return -depth*2.0
