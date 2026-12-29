extends RefCounted
## Read-only geographic data adapter. Each scenery worker owns its DEM cache.
const CrossingBanks := preload("res://game/crossing_banks.gd")
const Flyover := preload("res://game/flyover_works.gd")
const BridgeEnds := preload("res://game/bridge_end_banks.gd")
const ROOT := "res://data/routes/kerala_coast/"
const BRIDGE_TYPES := "res://data/terrain/bridge_types.json"
## Scenery for the second line (terrain and 512 m tiles). A tile here replaces
## the coast's tile of the same key: it holds both corridors' features.
const INLAND := "res://data/routes/kerala_inland/"
## Scenery beside the continuation north of Ernakulam (R73), when it is built.
const NORTH := "res://data/routes/kerala_north/"
const CELL := 256.0
const Earthworks := preload("res://game/geographic_earthworks.gd")
var route: Dictionary
var elevation := {}
var elevation_order: Array = []
var rail_bins := {}
var segments := []
var tile_keys := {}
var station_bins := {}
var formation_regions: Array = []
var formation_bins := {}:
	set(value):formation_bins=value;_ground=null
var station_sites := {}
var vegetation_clearance
var road_profiles
var road_reservations
var operating_ways := {}
var bridge_bins := {}:
	set(value):bridge_bins=value;_ground=null
var bridges: Array = []
var formation_support
var shore_context:=preload("res://game/geographic_shore_context.gd").new()
var inland_keys := {}
var line_start := 0 # first alignment sample of the second line; 0 when absent
## Scenery and elevation roots after ROOT, in order (a later root's tile of a key
## replaces an earlier one's): the Kottayam and Kozhikode lines', then each
## further line's own data/routes/kerala_<id>/ when that line is built.
var scenery_roots: Array = [INLAND,NORTH]
var axis_ranges: Array = [] # with further lines: [first, last] alignment index of each axis
## Roots whose elevation tiles are read; every scenery root unless set. Tests and
## TRAIN_GAME_PACKAGED_ELEVATION=1 (the R106/R107 packages, docs/map-edges.md) narrow it.
var elevation_roots = null

## The same questions answered by the native library (tools/native/railcore/src/rail_ground.cpp),
## bit for bit: nearest_rail() walked a cell's segments in script, 146 microseconds a call and
## tens of thousands of calls for one scenery tile. Made on the first question and again when
## the railway in here has changed; null without the library, and then the script answers.
const Native := preload("res://sim/native_core.gd")
var _ground: RefCounted
var _ground_segments := -1
func _native_ground() -> RefCounted:
	if _ground!=null and _ground_segments==segments.size():return _ground
	if not Native.scenery():return null
	var made: RefCounted=ClassDB.instantiate(&"RailGround")
	if _shared_ground!=null and _shared_count==segments.size():made.share(_shared_ground)
	else:
		var n:=segments.size()
		var a:=PackedVector3Array();var b:=PackedVector3Array();var from:=PackedFloat64Array();var to:=PackedFloat64Array();var flags:=PackedByteArray()
		a.resize(n);b.resize(n);from.resize(n);to.resize(n);flags.resize(n)
		if ground_rows.size()==5 and (ground_rows[0] as PackedVector3Array).size()==n:
			made.set_segments(ground_rows[0],ground_rows[1],ground_rows[2],ground_rows[3],ground_rows[4])
		else:
			for i in n:
				var segment: Dictionary=segments[i]
				a[i]=segment.a;b[i]=segment.b;from[i]=segment.s
				to[i]=segment.get("end_s",segment.s+Vector2(segment.a.x,segment.a.z).distance_to(Vector2(segment.b.x,segment.b.z)))
				flags[i]=(1 if segment.get("depot",false) else 0)|(2 if segment.get("yard",false) else 0)
			made.set_segments(a,b,from,to,flags)
			ground_rows=[a,b,from,to,flags]
		var starts:=PackedFloat64Array();var ends:=PackedFloat64Array()
		for span in bridges:starts.append(span.start);ends.append(span.end)
		made.set_spans(starts,ends)
		var rows:=PackedFloat64Array()
		for region: Dictionary in formation_regions:
			rows.append_array(PackedFloat64Array([region.start,region.end,region.width,region.get("outer",0.0),region.get("centre",0.0),1.0 if region.has("centre") else 0.0]))
		made.set_regions(rows)
		var bores:=PackedFloat64Array()
		for bore: Dictionary in Earthworks.Tunnels.all():bores.append_array(PackedFloat64Array([bore.start,bore.end,Earthworks.Tunnels.width(bore)]))
		made.set_tunnels(bores)
	for key: Vector2i in elevation:made.set_tile(key,elevation[key])
	for key: Vector2i in coarse:made.set_coarse(key,coarse[key])
	_ground=made;_ground_segments=segments.size()
	return made
## The segments as the library takes them, and where the tunnels' bores have been measured
## since (geographic_tunnels.gd build() widens them): ask again from here on.
var ground_rows: Array=[]
func tunnels_changed() -> void:_ground=null
## Another copy's native railway, to share rather than hand over again (share_railway).
var _shared_ground: RefCounted
var _shared_count := -1

## What _init and install_railway() work out: read-only from then on, so other copies
## (one for each builder thread) share it, and game/prepared_scenery.gd keeps it.
const FIXED := ["tile_keys","station_bins","formation_regions","formation_bins","operating_ways","bridge_bins","bridges",
	"segments","rail_bins","inland_keys","line_start","scenery_roots","axis_ranges"]

## `from`: another copy, or a Dictionary of its FIXED fields, taken as they are.
func _init(data: Dictionary = {},from=null) -> void:
	if from!=null:
		route=data
		for name: String in FIXED:set(name,from[name] if from is Dictionary else from.get(name))
		if OS.get_environment("TRAIN_GAME_PACKAGED_ELEVATION")=="1":elevation_roots=[INLAND,NORTH]
		return
	route = data if not data.is_empty() else preload("res://sim/layouts/kerala_coast.gd").source()
	for key in route.get("scenery_tiles",[]): tile_keys[Vector2i(key[0],key[1])] = true
	var operations: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"operations.json"))
	line_start=int(route.get("line_start",0))
	var extra_bridges:=[]
	if line_start>0:
		var lines: Dictionary=preload("res://sim/layouts/kerala_coast.gd").merged()
		operations.stations=lines.stations
		# Copies: each GeoData writes `style` onto its spans below, and several are made on
		# builder threads while others read (thread audit, 10 December 2026: signal 11).
		extra_bridges=lines.bridges.duplicate(true)
		for line: Dictionary in lines.get("extras",[]):scenery_roots.append("res://data/routes/kerala_%s/" % line.id)
		for root: String in scenery_roots:
			if not FileAccess.file_exists(root+"index.json"):continue
			var index: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(root+"index.json"))
			for key in index.get("scenery_tiles",[]):
				tile_keys[Vector2i(key[0],key[1])]=true;inland_keys[Vector2i(key[0],key[1])]=root
	formation_regions=Earthworks.regions(route,operations)
	formation_bins=Earthworks.index(formation_regions)
	for i in operations.stations.size():
		var width:=32.0
		for road in operations.stations[i].roads:
			width=maxf(width,absf(road.offset)+28)
			if road.get("osm_way")!=null:operating_ways["w"+str(int(road.osm_way))]=true
		var s: float=route.stations[i].s
		for key in range(floori((s-850)/500),ceili((s+850)/500)+1):
			station_bins[key]=maxf(station_bins.get(key,32),width)
	bridges=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"structures.json")).bridges+extra_bridges
	preload("res://game/water_levels.gd").bridges(bridges)
	# No bridge guessed from a mapped stream inside a tunnel: that stream runs over the hill, and
	# the room dug under the bridge left a trench across the tunnel's mouth (28 December 2026).
	bridges=bridges.filter(func(span: Dictionary) -> bool:return span.get("mapped_bridge",true) or not Earthworks.Tunnels.all().any(func(t: Dictionary) -> bool:return span.start<t.end and span.end>t.start))
	bridges=bridges.filter(func(span: Dictionary) -> bool:return not preload("res://game/rail_bridge_works.gd").dropped(span))
	# Researched types of the real bridges (bridge_types.json), keyed by OSM way id.
	# Rendering data: kept out of data/routes/kerala_coast, whose every file seals the prepared day.
	if FileAccess.file_exists(BRIDGE_TYPES):
		var types: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(BRIDGE_TYPES))
		var styles:={}
		for entry in types.bridges:styles[str(entry.source)]=entry
		for span in bridges:
			for source in span.get("sources",[]):
				if styles.has(str(source)):span.style=styles[str(source)];break
			# Not researched one by one: its line section's type, from 15 m up (shorter spans
			# are culverts and keep the generic slab).
			if span.has("style"):continue
			var mid: float=(float(span.start)+float(span.end))*.5
			for section in types.get("sections",[]):
				if float(span.end)-float(span.start)>=float(section.min_length) and mid>=float(section.from) and mid<float(section.to):
					span.style=section.duplicate();span.style.source="section:"+str(section.name);break
	for span in bridges:
		for key in range(floori(span.start/500),floori(span.end/500)+1):
			if not bridge_bins.has(key):bridge_bins[key]=[]
			bridge_bins[key].append(span)
	var points: Array = route.alignment

	# Never join the last sample of one line to the first of the next.
	var samples:=range(0,points.size()-1,5) if line_start==0 else range(0,line_start-1,5)+range(line_start,points.size()-1,5)
	var starts: Array=route.get("axis_starts",[])
	if not starts.is_empty():
		axis_ranges=[[0,int(starts[0][1])-1]]
		for k in starts.size():axis_ranges.append([int(starts[k][1]),(int(starts[k+1][1]) if k+1<starts.size() else points.size())-1])
		samples=[]
		for axis: Array in axis_ranges:samples+=range(axis[0],axis[1],5)
	for i in samples:
		var j := mini(i+5,points.size()-1 if line_start==0 or i>=line_start else line_start-1)
		for axis: Array in axis_ranges:
			if i>=axis[0] and i<=axis[1]:j=mini(i+5,axis[1])
		var a := Vector3(points[i][0],points[i][1],points[i][2])
		var b := Vector3(points[j][0],points[j][1],points[j][2])
		var chain: float = route.chainage[i]
		var bridge := false

		var index := segments.size()
		segments.append({a=a,b=b,s=chain,end_s=route.chainage[j],bridge=bridge})
		for x in range(floori(minf(a.x,b.x)/CELL)-1,floori(maxf(a.x,b.x)/CELL)+2):
			for z in range(floori(minf(a.z,b.z)/CELL)-1,floori(maxf(a.z,b.z)/CELL)+2):
				var key := Vector2i(x,z)
				if not rail_bins.has(key): rail_bins[key] = []
				rail_bins[key].append(index)
	preload("res://game/geographic_depot_ground.gd").install(self,route)
	if OS.get_environment("TRAIN_GAME_PACKAGED_ELEVATION")=="1":elevation_roots=[INLAND,NORTH]

## Ground outer platform roads and longer station ladders beyond the ordinary
## 32 m formation. Keep the inexpensive main-line/depot index, and share the
## additions with workers rather than rebuilding their immutable geometry.
const OTHER_LINE := 20000.0 # m of chainage apart: another line's axis (each line has its own 400 km)
const BESIDE := 4.0         # m of level ground a road needs beside its middle
func install_railway(world: RailWorld) -> void:
	formation_support=preload("res://game/geographic_formation_support.gd").new()
	formation_support.build(world,self)
	Earthworks.include_running_roads(formation_regions,world.graph.edges,world.graph.nodes)
	formation_bins=Earthworks.index(formation_regions)
	var asked:=[]
	for id: String in world.graph.edges:
		var edge: Dictionary=world.graph.edges[id]
		if "_DEPOT_" in id:continue # already installed from route.depot_alignment
		var lateral: float=maxf(absf(edge.lateral),maxf(absf(world.graph.nodes[edge.a].lateral),absf(world.graph.nodes[edge.b].lateral)))
		var terminal: bool=world.graph.nodes[edge.a].edges.size()==1 or world.graph.nodes[edge.b].edges.size()==1
		# Track beyond the mapped alignment (the boundary approaches past ERS and
		# NCJ) has no route segment, so the terrain would not be cut to it.
		var chain: Array=world.scenery.route.chainage
		var low: float=minf(edge.chainage_start,edge.chainage_end);var high: float=maxf(edge.chainage_start,edge.chainage_end)
		var beyond: bool=low<float(chain[0]) or high>float(chain[-1])
		if not axis_ranges.is_empty():
			# Each line has its own axis: beyond every axis's mapped samples.
			beyond=not axis_ranges.any(func(axis):return low>=float(chain[axis[0]]) and high<=float(chain[axis[1]]))
		elif line_start>0:
			# Each line has its own axis: beyond the coast's end, or before the
			# second line's first sample.
			beyond=low<float(chain[0]) or (high>float(chain[line_start-1]) and low<float(chain[line_start])) or high>float(chain[-1])
		var include_all:=lateral>24 or terminal or beyond
		var count:=maxi(1,ceili(edge.length/25.0))
		for i in count:
			var start: float=edge.length*i/float(count)
			var end: float=edge.length*(i+1)/float(count)
			var sa: float=lerpf(edge.chainage_start,edge.chainage_end,i/float(count))
			var sb: float=lerpf(edge.chainage_start,edge.chainage_end,(i+1)/float(count))
			# Near an abutment the decimated reference alignment can project an
			# outer road several metres back into the bridge. Index the actual
			# road there so its dry approach keeps the correct ground height.
			var a:=world.graph.position(id,start);var b:=world.graph.position(id,end)
			if not include_all and not _near_bridge_end(sa,sb):
				if lateral>6:asked.append([a,b,sa,sb])
				continue
			_index_segment(a,b,sa,sb,include_all)
	# Where the nearest track in the index belongs to another line (its axis begins or ends in this
	# station), that line's formation may stop short of this road and leave a ridge across it.
	var short:=asked.filter(func(row):return _outside_other_line(row[0],row[2]) or _outside_other_line(row[1],row[3]) or _outside_other_line((row[0]+row[1])*.5,(row[2]+row[3])*.5))
	for row: Array in short:_index_segment(row[0],row[1],row[2],row[3],false)

func _outside_other_line(p: Vector3,s: float) -> bool:
	var rail:=nearest_rail(p.x,p.z)
	if rail.is_empty() or not rail.has("s") or absf(rail.s-s)<OTHER_LINE or rail.get("depot",false) or rail.get("yard",false):return false
	return rail.distance+BESIDE>Earthworks.half_width(formation_bins,rail.s)

func _index_segment(a: Vector3,b: Vector3,sa: float,sb: float,yard: bool) -> void:
	var index:=segments.size()
	segments.append({a=a,b=b,s=sa,end_s=sb,bridge=false,depot=false,yard=yard})
	for x in range(floori(minf(a.x,b.x)/CELL)-1,floori(maxf(a.x,b.x)/CELL)+2):
		for z in range(floori(minf(a.z,b.z)/CELL)-1,floori(maxf(a.z,b.z)/CELL)+2):
			var key:=Vector2i(x,z)
			if not rail_bins.has(key):rail_bins[key]=[]
			rail_bins[key].append(index)

func _near_bridge_end(a: float,b: float) -> bool:
	var lo:=minf(a,b)-28;var hi:=maxf(a,b)+28
	for key in range(floori(lo/500),floori(hi/500)+1):
		for span in bridge_bins.get(key,[]):
			if (span.start>=lo and span.start<=hi) or (span.end>=lo and span.end<=hi):return true
	return false

func share_railway(source) -> void:
	segments=source.segments;rail_bins=source.rail_bins
	formation_regions=source.formation_regions;formation_bins=source.formation_bins
	formation_support=source.formation_support
	_shared_ground=source._native_ground();_shared_count=segments.size();_ground=null

func tile(key: Vector2i) -> Dictionary:
	if not tile_keys.has(key): return {}
	var file: String = str(inland_keys.get(key,ROOT))+"tiles/%d_%d.json" % [key.x,key.y]
	return preload("res://game/road_shifts.gd").apply(key,JSON.parse_string(FileAccess.get_file_as_string(file)))

func height_at(x: float, z: float) -> float:
	var native:=_native_ground()
	if native!=null:
		var h: float=native.height_at(x,z)
		if not is_nan(h):return h
		_tile_at(x,z)
		return native.height_at(x,z)
	return _script_height(x,z)

## Reads the elevation tile under a point (and the coarse one where there is none).
func _tile_at(x: float,z: float) -> PackedByteArray:
	var key := Vector2i(floori(x/4096),floori(z/4096))
	if not elevation.has(key):
		var path := ROOT+"elevation/%d_%d.bin" % [key.x,key.y]
		for root: String in (scenery_roots if elevation_roots==null else elevation_roots):
			if not FileAccess.file_exists(path): path = root+"elevation/%d_%d.bin" % [key.x,key.y]
		# No 32 m tile (outside every line's data, or a package without it): an empty
		# entry, remembered like a tile, sends the lookup to the coarse relief below.
		var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
		if bytes.size()!=4+129*129*2: bytes = PackedByteArray()
		elevation[key] = bytes
		elevation_order.append(key)
		if _ground!=null:_ground.set_tile(key,bytes)
		if elevation_order.size()>32:
			var oldest: Vector2i=elevation_order.pop_front()
			elevation.erase(oldest)
			if _ground!=null:_ground.drop_tile(oldest)
	if (elevation[key] as PackedByteArray).is_empty():_coarse_at(x,z)
	return elevation[key]

func _script_height(x: float,z: float) -> float:
	var key := Vector2i(floori(x/4096),floori(z/4096))
	var bytes := _tile_at(x,z)
	if bytes.is_empty(): return coarse_height(x,z)
	var local := Vector2(x-key.x*4096,z-key.y*4096)/32.0
	var col := clampi(floori(local.x),0,127)
	var row := clampi(floori(local.y),0,127)
	var a := _height(bytes,col,row)
	var b := _height(bytes,col+1,row)
	var c := _height(bytes,col,row+1)
	var d := _height(bytes,col+1,row+1)
	var h := lerpf(lerpf(a,b,local.x-col),lerpf(c,d,local.x-col),local.y-row)
	return h+relief(x,z,h)

## Ground where no 32 m elevation tile exists: the distant relief's own 128 m SRTM
## grid (data/terrain/horizon, docs/map-edges.md), so the near ground continues at
## the land's height and meets the distant hills, instead of dropping to sea level
## behind the railway's formation (R106/R107 shipped without the new lines'
## elevation tiles: a wall hundreds of metres high beside every new line). Sea, and
## land beyond the horizon data, is 0 m as the horizon draws it.
const HORIZON := "res://data/terrain/horizon/"
var coarse := {}
var coarse_order: Array = []
func _coarse_at(x: float,z: float) -> PackedByteArray:
	var key := Vector2i(floori(x/8192),floori(z/8192))
	if not coarse.has(key):
		var path := HORIZON+"%d_%d.bin" % [key.x,key.y]
		# (not a tile a switched-off further line brought: game/geographic_horizon.gd)
		var gated: bool=preload("res://game/geographic_horizon.gd").keys_switched_off().has(key)
		var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) and not gated else PackedByteArray()
		coarse[key] = bytes if bytes.size()==4+65*65*2 else PackedByteArray()
		coarse_order.append(key)
		if _ground!=null:_ground.set_coarse(key,coarse[key])
		if coarse_order.size()>8:
			var oldest: Vector2i=coarse_order.pop_front()
			coarse.erase(oldest)
			if _ground!=null:_ground.drop_coarse(oldest)
	return coarse[key]

func coarse_height(x: float,z: float) -> float:
	var key := Vector2i(floori(x/8192),floori(z/8192))
	var bytes := _coarse_at(x,z)
	if bytes.is_empty():return 0.0
	var local := Vector2(x-key.x*8192,z-key.y*8192)/128.0
	var col := clampi(floori(local.x),0,63)
	var row := clampi(floori(local.y),0,63)
	var a := _coarse(bytes,col,row);var b := _coarse(bytes,col+1,row)
	var c := _coarse(bytes,col,row+1);var d := _coarse(bytes,col+1,row+1)
	var h := lerpf(lerpf(a,b,local.x-col),lerpf(c,d,local.x-col),local.y-row)
	return h+relief(x,z,h)

static func _coarse(bytes: PackedByteArray,x: int,z: int) -> float:
	var value := bytes.decode_s16(4+(z*65+x)*2)
	return 0.0 if value==-32768 else value*.1

## Natural micro-relief below the 32 m SRTM grid: low rises, hollows and old
## field banks of about a metre. Deterministic in absolute metres, so tiles,
## workers and rebasing all agree. Fades out on low ground: the sea, backwaters
## and Kuttanad paddies stay level. Rendering only (game/), like all terrain.
static func relief(x: float,z: float,h: float) -> float:
	var weight:=smoothstep(1.5,6.0,h)
	if weight<=0.0:return 0.0
	var broad:=sin(x*.051+sin(z*.013)*2.1)*cos(z*.047+sin(x*.017)*1.9)
	var swell:=sin((x*.70+z*.71)*.11+sin(x*.031)*1.3)*cos((x*.69-z*.72)*.13+cos(z*.027)*1.1)
	var fine:=sin(x*.37+cos(z*.29)*1.7)*sin(z*.41+cos(x*.23)*1.5)
	return (broad*.85+swell*.4+fine*.12)*weight

func _height(bytes: PackedByteArray, x: int, z: int) -> float:
	var value := bytes.decode_u16(4+(z*129+x)*2)
	return (value-65536 if value>=32768 else value)*.1

func nearest_rail(x: float,z: float) -> Dictionary:
	var native:=_native_ground()
	return native.nearest_rail(x,z) if native!=null else _script_nearest_rail(x,z)

## Only how far: nothing is allocated for the answer.
func rail_distance(x: float,z: float) -> float:
	var native:=_native_ground()
	return native.rail_distance(x,z) if native!=null else _script_nearest_rail(x,z).distance

func _script_nearest_rail(x: float,z: float) -> Dictionary:
	var p := Vector2(x,z)
	var best := {distance=INF,height=0.0,s=0.0,bridge=false}
	for index in rail_bins.get(Vector2i(floori(x/CELL),floori(z/CELL)),[]):
		var segment: Dictionary = segments[index]
		var a := Vector2(segment.a.x,segment.a.z)
		var b := Vector2(segment.b.x,segment.b.z)
		var along := clampf((p-a).dot(b-a)/maxf(.001,(b-a).length_squared()),0,1)
		var d := p.distance_to(a.lerp(b,along))
		if d<best.distance:
			best={distance=d,height=lerpf(segment.a.y,segment.b.y,along),s=lerpf(segment.s,segment.get("end_s",segment.s+a.distance_to(b)),along),bridge=segment.bridge,depot=segment.get("depot",false),yard=segment.get("yard",false)}
	best.bridge=not best.get("depot",false) and not bridge_at(best.s).is_empty()
	return best

func bridge_at(s: float) -> Dictionary:
	for span in bridge_bins.get(floori(s/500),[]):
		if s>=span.start and s<=span.end:return span
	return {}

func ground_at(x: float,z: float) -> float:
	var native:=_native_ground()
	if native!=null:
		var h: float=native.ground_at(x,z)
		if is_nan(h):
			_tile_at(x,z)
			h=native.ground_at(x,z)
		if is_finite(h):
			return _made_ground(x,z,h)
	return _script_ground(x,z)

## The graded ground with what was built on it: a flyover's bank and walls, the banks at bridge ends, roads' banks up to raised crossings, station precincts.
func _made_ground(x: float,z: float,height: float) -> float:
	var key:=Vector2i(floori(x/512),floori(z/512))
	height=Flyover.ground(self,x,z,height)
	height=BridgeEnds.ground(self,x,z,height)
	var banks: Dictionary=CrossingBanks.bins()
	if banks.has(key):height=CrossingBanks.raise(banks[key],x,z,height)
	if not station_sites.has(key):return height
	return preload("res://game/coastal_station_sites.gd").ground(station_sites,x,z,height)

func _script_ground(x: float,z: float) -> float:
	var height := height_at(x,z)
	var rail := nearest_rail(x,z)
	var plain: bool=rail.get("depot",false) or rail.get("yard",false)
	var width: float=12.0 if plain else Earthworks.half_width(formation_bins,rail.s)
	height=Earthworks.grade(height,rail,width,-1.0 if plain else Earthworks.cut_half_width(formation_bins,rail.s))
	height=Earthworks.underpass(self,x,z,rail,height)
	return _made_ground(x,z,height)
