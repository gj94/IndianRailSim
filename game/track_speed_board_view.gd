extends RefCounted
## Physical Indian-style permanent speed indicators. Numbers are track km/h.
## Static shared geometry/materials; bounded by the geographic streamer.
const Words := preload("res://game/label_words.gd")
const Plan := preload("res://sim/track_speed_boards.gd")
const Clearance := preload("res://game/scenery_clearance.gd")
const Batch := preload("res://game/geographic_mesh.gd")
const PlateShader := preload("res://game/shaders/speed_board_plate.gdshader")
## Station roads at this speed or more are the main road through (see running_road).
const MAIN_ROAD_SPEED := 65.0/3.6
var jobs := []
var materials := {}

## `saved`: the jobs worked out before (game/prepared_scenery.gd).
func _init(world: RailWorld, exclusion=null, saved=null) -> void:
	if saved!=null:jobs=saved
	else:_place(world,exclusion)
	for pair in [["yellow",Color("eac327")],["black",Color("171b18")],["white",Color("d5d3c6")],["steel",Color("4e544e")]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color=pair[1];mat.roughness=.68
		mat.vertex_color_use_as_albedo=true
		if pair[0]=="steel":mat.metallic=.65
		materials[pair[0]]=preload("res://game/weather_soak.gd").add(mat,.5 if pair[0]=="steel" else .2)
	# The plate faces: retro-reflective sheeting, read in the headlight at night.
	var plate := ShaderMaterial.new()
	plate.shader=PlateShader
	plate.set_shader_parameter("plate_color",Color("eac327"))
	materials["plate"]=plate

func _place(world: RailWorld, exclusion) -> void:
	var clearance = Clearance.of(world.graph)
	var groups := {}
	# Every board by the one rule shared with the driver's readout (posted(), unposted()):
	# the running line's own restrictions and the main road through stations. Points,
	# loops and depots are governed by the signals and the rules, as on Indian Railways.
	var boards: Array=posted(world).values()
	for board: Dictionary in boards:
		var key := "%s:%d:%d" % [board.edge,board.dir,roundi(board.s)]
		if not groups.has(key):groups[key]=[]
		groups[key].append(board)
	for key: String in groups:
		var plates: Array=groups[key]
		var board: Dictionary=plates[0]
		var p := world.graph.position(board.edge,board.s)
		var f := world.graph.tangent(board.edge,board.s,board.dir)
		var left := Vector3.UP.cross(f).normalized()
		var offset := 3.4
		while offset<100:
			var candidate: Vector3=p+left*offset
			if clearance.clear_point(candidate,3.05) and (exclusion==null or exclusion.clear(Vector2(candidate.x,candidate.z),.8)):break
			offset+=.5
		var point := p+left*offset
		# Numbers only: no road plaques (the driver knows the road from the route set).
		var route := ""
		jobs.append({id="speed-board:"+key,kind="speed_board",point=point,forward=f,plates=plates,road=route,rail_y=p.y})
	jobs=consolidate(jobs)

## Station codes, for running_line().
static func station_codes(world: RailWorld) -> Dictionary:
	var codes := {}
	for station in world.stations:codes[str(station.code)]=true
	return codes

## A running-line edge between two stations (CODE_CODE_...), not a road inside a
## station's limits (platform roads, ladders, crossovers, loops, depot leads).
static func running_line(edge: String, codes: Dictionary) -> bool:
	var parts:=edge.split("_")
	return parts.size()>=2 and codes.has(parts[0]) and codes.has(parts[1]) and not "DEPOT" in edge

static func depot_branch(edge: String) -> bool:
	# ACCESS is a through-running segment at the junction, despite its prefix.
	return "_DEPOT_" in edge and not edge.ends_with("_ACCESS")

## Turnout roads by name: crossovers, platform ladders, junction leads and turns.
static func points_road(edge: String) -> bool:
	return "_XOVER_" in edge or "_LADDER_" in edge or "_KLEAD" in edge or "_KTURN" in edge

## A road trains run along at speed: the running line between stations, or the
## main road straight through a station (main platform roads, the plain line
## through the crossover ladders, a depot's shared access, the straight lead at a
## single-line station), at MAIN_ROAD_SPEED or more. Not points, loops or depots.
static func running_road(g: TrackGraph, edge: String, codes: Dictionary) -> bool:
	if running_line(edge,codes):return true
	if depot_branch(edge) or points_road(edge):return false
	return g.edges[edge].speed_limit>=MAIN_ROAD_SPEED-.001

## THE rule shared by the yellow boards and the driver's "next limit" readout
## (route_ahead.gd), so the two cannot drift apart. A change of limit from road
## `from_edge` onto road `to_edge` (in the direction of travel) has a board when both
## are running roads. Otherwise, as on Indian Railways, the speed through points,
## loops and depots is governed by the signals and the rules, not by lineside boards
## (boarding every turnout put six masts a kilometre along the route).
## Returns "" for a boarded change, else what the slower road is: "points", "loop"
## or "depot".
static func unposted(g: TrackGraph, from_edge: String, to_edge: String, codes: Dictionary) -> String:
	if running_road(g,from_edge,codes) and running_road(g,to_edge,codes):return ""
	var slow:=to_edge if g.edges[to_edge].speed_limit<g.edges[from_edge].speed_limit else from_edge
	if running_road(g,slow,codes):slow=from_edge if slow==to_edge else to_edge
	if depot_branch(slow):return "depot"
	if "_P" in slow and slow.get_slice("_P",1).is_valid_int():return "loop"
	return "points"

## The boards drawn, by kind:edge:dir:s:limit (see _key) to the restricted road
## they post (the road entered, for a T/P the faster road): a speed board at each
## posted reduction, cautions only back along running roads (never fanned onto loops,
## crossovers or the other line through a crossover), and the T/P release only
## forward along running roads, released once the tail clears the running roads.
## Plan.build() places the same boards; the view takes its own and adds the T/Ps it
## withheld at station throats. Values are boards in the plan's form.
static func posted(world: RailWorld) -> Dictionary:
	var g := world.graph
	var codes := station_codes(world)
	var clearance := Plan.clearance_length(world)
	var keys := {}
	for eid: String in g.edges:
		var limit: float=g.edges[eid].speed_limit
		if not running_road(g,eid,codes):continue
		for dir in [1,-1]:
			if not g.allows(eid,dir):continue
			for prev: Dictionary in Plan.adjacent(g,eid,dir,false):
				var before: float=g.edges[prev.edge].speed_limit
				if absf(before-limit)<=.001 or not unposted(g,prev.edge,eid,codes).is_empty():continue
				if before>limit:
					var boundary: float=g.exit_s(prev.edge,prev.dir)
					_post(keys,"speed",prev.edge,boundary,prev.dir,limit,eid)
					for point: Dictionary in road_walk(g,codes,prev.edge,boundary,prev.dir,Plan.CAUTION_DISTANCE,false):
						_post(keys,"caution",point.edge,point.s,point.dir,0,eid)
				else:
					for point: Dictionary in road_walk(g,codes,eid,g.entry_s(eid,dir),dir,clearance,true,limit):
						if not road_tail_clear(g,codes,point.edge,point.s,point.dir,clearance,limit):continue
						_post(keys,"termination",point.edge,point.s,point.dir,limit,eid).clearance=clearance
	return keys

static func _post(keys: Dictionary,kind: String,edge: String,s: float,dir: int,limit: float,source: String) -> Dictionary:
	var k := _key(kind,edge,dir,s,limit)
	if not keys.has(k):keys[k]={kind=kind,edge=edge,s=s,dir=dir,limit=limit,route="",source=source,id=k}
	return keys[k]

## Plan.tail_clear() over running roads: no slower running road within `distance`
## behind the point (points and loops behind it are left to their own rule).
static func road_tail_clear(g: TrackGraph,codes: Dictionary,edge: String,s: float,dir: int,distance: float,limit: float) -> bool:
	var pending := [{edge=edge,s=s,dir=dir,left=distance,seen={}}]
	while not pending.is_empty():
		var p: Dictionary=pending.pop_back()
		if p.left<=.001 or not running_road(g,p.edge,codes):continue
		if g.edges[p.edge].speed_limit<limit-.001:return false
		var key := "%s:%d" % [p.edge,p.dir]
		if p.seen.has(key):return false
		var available: float=absf(g.entry_s(p.edge,p.dir)-p.s)
		if p.left<=available+.001:continue
		var visited: Dictionary=p.seen.duplicate();visited[key]=true
		for prev: Dictionary in Plan.adjacent(g,p.edge,p.dir,false):
			pending.append({edge=prev.edge,dir=prev.dir,s=g.exit_s(prev.edge,prev.dir),left=p.left-available,seen=visited})
	return true

static func _key(kind: String,edge: String,dir: int,s: float,limit: float) -> String:
	return "%s:%s:%d:%d:%d" % [kind,edge,dir,roundi(s),roundi(limit*3.6)]

## Plan.walk() along running roads only.
static func road_walk(g: TrackGraph,codes: Dictionary,edge: String,s: float,dir: int,distance: float,forward: bool,minimum: float=0.0) -> Array:
	var pending := [{edge=edge,s=s,dir=dir,left=distance,seen={}}]
	var result := []
	while not pending.is_empty():
		var p: Dictionary=pending.pop_back()
		var key := "%s:%d" % [p.edge,p.dir]
		if p.seen.has(key) or g.edges[p.edge].speed_limit<minimum-.001 or not running_road(g,p.edge,codes):continue
		var travel: int=p.dir*(1 if forward else -1)
		var available: float=absf(g.exit_s(p.edge,travel)-p.s)
		if p.left<=available+.001:
			result.append({edge=p.edge,s=clampf(p.s+travel*p.left,0,g.edges[p.edge].length),dir=p.dir})
			continue
		var visited: Dictionary=p.seen.duplicate();visited[key]=true
		for next: Dictionary in Plan.adjacent(g,p.edge,p.dir,forward):
			pending.append({edge=next.edge,dir=next.dir,s=g.entry_s(next.edge,next.dir) if forward else g.exit_s(next.edge,next.dir),left=p.left-available,seen=visited})
	return result

## Boards this close share one mast, as on Indian Railways, where every plate may
## stand at the shared place: a speed or caution board may move earlier, never later
## (it must stand at or before what it warns of), a T/P only later (never before the
## tail clears). Plain caution boards (no number) for different restrictions are one
## board within CAUTION_ALONG. Opposite directions never share: each board stands on
## its driver's left, across the track from the other direction's.
const SHARE_ALONG := 15.0
const SHARE_ACROSS := 8.0
const CAUTION_ALONG := 60.0

## Shared verge positions must produce shared signs, not a forest of overlapping
## masts. Start/caution anchors move earlier; release anchors move later, never earlier.
static func consolidate(source: Array) -> Array:
	var result:=[]
	for item: Dictionary in source:
		var job: Dictionary=item.duplicate(true)
		var releasing: bool=job.plates.any(func(p):return p.kind=="termination")
		var warning: bool=job.plates.any(func(p):return p.kind!="termination")
		job.members=[{point=job.point,id=job.id,rail_y=job.rail_y,forward=job.forward,later=releasing,earlier=warning,
			caution=job.plates.all(func(p):return p.kind=="caution")}]
		for plate: Dictionary in job.plates:
			plate.roads=[plate.route if not plate.route.is_empty() else Plan.label(plate.edge)]
		var target: Dictionary={}
		var at: Dictionary={}
		for candidate: Dictionary in result:
			if job.forward.dot(candidate.forward)<.995:continue
			at=_shared_place(candidate.members+job.members,candidate.forward)
			if not at.is_empty():target=candidate;break
		if target.is_empty():result.append(job);continue
		target.point=at.point;target.rail_y=at.rail_y;target.forward=at.forward
		target.members.append_array(job.members)
		for plate: Dictionary in job.plates:
			var existing: Array=target.plates.filter(func(p):return p.kind==plate.kind and is_equal_approx(p.limit,plate.limit))
			if existing.is_empty():target.plates.append(plate)
			else:
				for road: String in plate.roads:
					if road not in existing[0].roads:existing[0].roads.append(road)
	for job: Dictionary in result:
		# Even one original mast can contain equivalent route-qualified plates.
		var plates:=[]
		for plate: Dictionary in job.plates:
			var same: Array=plates.filter(func(p):return p.kind==plate.kind and is_equal_approx(p.limit,plate.limit))
			if same.is_empty():plates.append(plate)
			else:
				for road: String in plate.roads:
					if road not in same[0].roads:same[0].roads.append(road)
		job.plates=plates
		for plate: Dictionary in job.plates:
			plate.roads.sort()
			# Numbers only: shared masts no longer carry road plaques.
			plate.route=""
	return result

## The member place where every member's plates may stand, or {}: no later than
## any warning member, no earlier than any releasing member, all within reach.
static func _shared_place(members: Array,forward: Vector3) -> Dictionary:
	var lo:=-INF;var hi:=INF
	var cautions: bool=members.all(func(m):return m.caution)
	var reach:=CAUTION_ALONG if cautions else SHARE_ALONG
	for m: Dictionary in members:
		var along: float=m.point.dot(forward)
		if m.later:lo=maxf(lo,along)
		if m.earlier:hi=minf(hi,along)
		for other: Dictionary in members:
			var d: Vector3=other.point-m.point
			if absf(d.dot(forward))>reach or Vector2(d.x,d.z).length_squared()-pow(d.dot(forward),2)>SHARE_ACROSS*SHARE_ACROSS:return {}
	if lo>hi+.01:return {}
	var best: Dictionary={}
	for m: Dictionary in members:
		var along: float=m.point.dot(forward)
		if along<lo-.01 or along>hi+.01:continue
		if best.is_empty() or along<best.point.dot(forward):best=m
	return best

static func road_label(roads: Array) -> String:
	var station: String=roads[0].get_slice(" ",0)+" "
	if roads.all(func(r):return r.begins_with(station+"P") and r.trim_prefix(station+"P").is_valid_int()):
		var numbers: Array=roads.map(func(r):return r.trim_prefix(station+"P").to_int());numbers.sort()
		var ranges:=[];var first: int=numbers[0];var last:=first
		for number: int in numbers.slice(1):
			if number==last+1:last=number;continue
			ranges.append("P%d"%first if first==last else "P%d–P%d"%[first,last]);first=number;last=number
		ranges.append("P%d"%first if first==last else "P%d–P%d"%[first,last])
		return station+" / ".join(ranges)
	var result: String=station+" / ".join(roads.map(func(r):return r.trim_prefix(station))) if roads.all(func(r):return r.begins_with(station)) else " / ".join(roads)
	return result if result.length()<=26 else "\n".join(roads)

func build(job: Dictionary, geo=null) -> Dictionary:
	var origin := Vector3(floorf(job.point.x/256)*256,0,floorf(job.point.z/256)*256)
	var node := Node3D.new();node.name="SpeedIndicators"
	var assembly := Node3D.new();node.add_child(assembly)
	var ground: float=job.rail_y
	if geo!=null:ground=geo.ground_at(job.point.x,job.point.z)
	var base_height: float=maxf(ground,job.rail_y-.15)
	assembly.position=job.point-origin;assembly.position.y=base_height
	# Local +Z faces the approaching driver; labels and front faces agree.
	assembly.basis=Basis.looking_at(job.forward,Vector3.UP)
	var batch := Batch.new()
	var plates: Array=job.plates
	var slots:=[]
	var height:=2.7
	for plate: Dictionary in plates:
		var route: String=""
		var slot:=1.22
		slots.append(slot);height+=slot
	height-=1.22
	batch.box("white",Vector3(0,-(base_height-ground)*.5+.09,0),Vector3(.52,base_height-ground+.34,.52))
	for i in ceili(height/.3):
		var h := minf(.3,height-i*.3)
		batch.box("black" if i%2 else "white",Vector3(0,i*.3+h*.5,0),Vector3(.085,h,.085))
	var y:=height
	for i in plates.size():
		var plate: Dictionary=plates[i]
		_face(batch,plate.kind,y)
		if plate.kind=="speed":_text(assembly,str(roundi(plate.limit*3.6)),Vector3(0,y-.055,.067),.0046,72)
		elif plate.kind=="termination":
			_text(assembly,"T/P",Vector3(0,y,.067),.0043,72)

		if plate.kind=="caution" and plate.limit>0:_text(assembly,str(roundi(plate.limit*3.6)),Vector3(0,y,.067),.0040,72)

		y-=slots[i]
	batch.finish(assembly,materials,"Indicator")
	return {node=node,origin=origin}

func _face(batch,kind: String,y: float) -> void:
	var polygon := PackedVector2Array()
	if kind=="speed":polygon=PackedVector2Array([Vector2(-.5,-.289),Vector2(.5,-.289),Vector2(0,.577)])
	elif kind=="caution":polygon=PackedVector2Array([Vector2(-.7,-.2),Vector2(.5,-.2),Vector2(.7,0),Vector2(.5,.2),Vector2(-.7,.2),Vector2(-.5,0)])
	else:
		for i in 48:
			var a:=TAU*i/48.0
			polygon.append(Vector2(cos(a),sin(a))*.5)
	var triangles := Geometry2D.triangulate_polygon(polygon)
	for j in range(0,triangles.size(),3):
		var v := []
		var uv := []
		for k in 3:
			v.append(Vector3(polygon[triangles[j+k]].x,y+polygon[triangles[j+k]].y,.052))
			uv.append(polygon[triangles[j+k]])
		# UV = offset from the plate's centre: the sheeting shader scales about it.
		batch.triangle("plate",v[0],v[1],v[2],Vector3.BACK,Color.WHITE,uv)
		batch.triangle("steel",v[0]-Vector3.BACK*.025,v[1]-Vector3.BACK*.025,v[2]-Vector3.BACK*.025,Vector3.FORWARD)
	for j in polygon.size():
		var a := Vector3(polygon[j].x,y+polygon[j].y,.052)
		var b := Vector3(polygon[(j+1)%polygon.size()].x,y+polygon[(j+1)%polygon.size()].y,.052)
		batch.beam("black",a,b,.012)
	for x in [-.17,.17]:batch.box("steel",Vector3(x,y,.060),Vector3(.013,.013,.007))

func _plaque(batch,root: Node3D,text: String,y: float) -> void:
	var lines:=text.split("\n")
	var longest:=1
	for line in lines:longest=maxi(longest,line.length())
	batch.box("yellow",Vector3(0,y,.045),Vector3(1.6,.24*lines.size(),.028))
	_text(root,text,Vector3(0,y,.066),minf(.0028,1.45/(longest*36.0)),64)

func _text(root: Node3D,value: String,p: Vector3,pixel: float,size: int) -> void:
	var label := Label3D.new()
	Words.put(label,&"text",value);label.position=p;Words.put(label,&"font_size",size);Words.put(label,&"pixel_size",pixel)
	Words.put(label,&"modulate",Color("101512"));Words.put(label,&"outline_size",0);Words.put(label,&"double_sided",false)
	Words.put(label,&"no_depth_test",false);Words.put(label,&"shaded",true)
	# Read as far as the plate does; fade rather than pop (day and night).
	label.visibility_range_end=1000
	label.visibility_range_end_margin=150
	label.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(label)
