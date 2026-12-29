extends "res://tools/look.gd"
## Builds the scenery at some places and measures what grows wild beside the line there (docs/track-edges.md):
##   <godot> --headless --path . --script res://tools/check_track_edges.gd -- "--at=between:KYJ-OCR;signal:KTYM#0;lc#40"
## (places as tools/look.gd). For every tile round a place: how much stands there, what was refused and why. Then, apart
## from the planting's own rule, the driver's eye is walked back along the track graph from every signal, speed board and
## gate near by and looked from: SIGHT lines name what hides one. Ends with 1 if anything is in the way of a train, on a
## road, or hides something.
##   -- --all [--part=0/2]   the whole map (some minutes): only this planting is worked out, on the land without its houses,
## roads and walls. Those only ever leave plants out, so what is clear here is clear in the game.
const Edges := preload("res://game/track_edges.gd")
const Trees := preload("res://game/tree_models.gd")
const Walk := preload("res://game/level_crossing_boards.gd")
const EYE := 4.4 # over the track's reference: 3.9 m over the rail's top
var bad := 0
func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
	Edges.record=true
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var stand_in:=Train.new("LOOK",20.0);stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var places:=[]
	for text: String in str(args.get("at","between:KYJ-OCR")).split(";",false):
		var one:=_place(text)
		if one.is_empty():print("EDGES unknown place ",text)
		else:places.append(one)
	_put_train(stand_in,places[0])
	stage=Node3D.new();root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new();wv.selected_train=stand_in.id;wv.build(world,stage)
	cam=Fly.new();cam.far=Budget.VIEW_DISTANCE;stage.add_child(cam);cam.make_current()
	lamp_car=Node3D.new();stage.add_child(lamp_car);NightLights.headlight(lamp_car,0.0,false,[],preload("res://game/headlamp_places.gd").at("wap7",false,20.0)[0])
	var walker:=Walk.new();walker.graph=world.graph
	if "--all" in OS.get_cmdline_user_args():_all(walker);return
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	var first:=true
	for place: Dictionary in places:
		if not first:_put_train(stand_in,place)
		_frame(place,"cab");await _settle(first);first=false
		var placed:=[];var sums:={};var tiles:=0;var worst:=0
		for node in _tiles(stage,[]):
			var counts: Dictionary=node.get_meta("track_edges");tiles+=1
			for key in counts:sums[key]=int(sums.get(key,0))+int(counts[key])
			worst=maxi(worst,int(counts.get("usec",0)))
			placed.append_array(node.get_meta("track_edges_placed",[]))
		var kinds:={}
		for item in placed:kinds[str(item[0]).trim_prefix("tree_")]=int(kinds.get(str(item[0]).trim_prefix("tree_"),0))+1
		print("EDGES %s: %d tiles, %s, slowest tile %.1f ms, kinds %s" % [place.tag,tiles,sums,worst/1000.0,kinds])
		_check(place,placed,walker)
	print("EDGES %d faults" % bad)
	quit(1 if bad>0 else 0)

const Chunk := preload("res://game/geographic_scenery_chunk.gd")
class Shelf:
	var placements:={};var meshes:={};var catalog:={}
	func place(_kind,_at,_turn=0.0,_scale=Vector3.ONE) -> void:pass
	func _put(_kind,_at,_turn,_scale) -> void:pass

## Every tile with a line in it, then every target of the map.
func _all(walker) -> void:
	var part: PackedStringArray=str(args.get("part","0/1")).split("/");var began:=Time.get_ticks_msec()
	var tiles:={};var geo=wv.geo
	for seg: Dictionary in geo.segments:
		if seg.get("depot",false):continue
		for t in [0.0,.5,1.0]:
			var p: Vector3=seg.a.lerp(seg.b,t)
			for dx in [-28.0,28.0]:
				for dz in [-28.0,28.0]:tiles[Vector2i(floori((p.x+dx)/512),floori((p.z+dz)/512))]=true
	var keys:=tiles.keys();keys.sort()
	# Stretches of the map, so that a target's plants are all in the same part (but at the joins, where both have them).
	var from:=int(part[0])*keys.size()/int(part[1]);var to:=(int(part[0])+1)*keys.size()/int(part[1])
	var mine:={}
	for k in range(from,to):mine[keys[k]]=true
	var also:={}
	for key: Vector2i in mine:
		for x in range(-2,3):
			for z in range(-2,3):
				if tiles.has(key+Vector2i(x,z)):also[key+Vector2i(x,z)]=true
	var placed:=[];var n:=0;var slowest:=0
	for key: Vector2i in also:
		var c=Chunk.new(geo,wv.materials,wv.assets)
		c.origin=Vector3(key.x*512,0,key.y*512);c.root=Node3D.new();c.library=Shelf.new()
		var tile: Dictionary=geo.tile(key)
		c.tile_features=tile.get("features",[]);c.mask=Marshalls.base64_to_raw(tile.get("mask",""));c.flora=Chunk.Flora.field(c.origin)
		for feature in c.tile_features:
			if feature.kind=="water":c.water_levels.append({geometry=feature.geometry,height=feature.get("water_height",0.0)})
		c._index_shores()
		var counts: Dictionary=Edges.add(c);slowest=maxi(slowest,int(counts.get("usec",0)))
		if "--times" in OS.get_cmdline_user_args() and counts.has("usec"):print("EDGES time %s %.1f ms, its lines of sight %.1f ms, %d planted" % [key,counts.usec/1000.0,int(counts.get("sight_usec",0))/1000.0,counts.planted])
		placed.append_array(c.root.get_meta("track_edges_placed",[]));c.root.free();n+=1
		if n%200==0:print("EDGES ... %d of %d tiles, %d plants, %d s" % [n,also.size(),placed.size(),(Time.get_ticks_msec()-began)/1000])
	var feet:=0
	for eid: String in world.graph.edges:
		if "_DEPOT_" in eid:continue
		var long: float=world.graph.edges[eid].length;var s:=0.0
		var middle: Vector3=world.graph.position(eid,long*.5)
		while s<long:
			var o: Vector3=world.graph.position(eid,s)
			if also.has(Vector2i(floori(o.x/512),floori(o.z/512))):
				for plan: Dictionary in wv.ohe_layout.plans(eid,s,minf(s+256.0,long),Vector3.ZERO):
					plan.on_bridge=not geo.bridge_at(plan.chainage).is_empty()
					for foot: Array in Edges.mast_feet(geo,plan,Vector3.ZERO):
						var a:=Vector2(foot[0].x,foot[0].z);var model: Dictionary=Trees.MODELS[Edges.MAST]
						placed.append([Edges.MAST,a,geo.rail_distance(a.x,a.y),float(model.width)*.5*float(foot[2]),foot[0].y+float(model.height)*float(foot[3])]);feet+=1
						if feet%400==1:print("EDGES a mast's foot at xz:%.0f,%.0f" % [a.x,a.y])
			s+=256.0
	if "--times" in OS.get_cmdline_user_args():quit();return
	print("EDGES whole map, part %s: %d tiles, %d plants, %d masts, slowest tile %.1f ms, %d s" % [args.get("part","0/1"),also.size(),placed.size()-feet,feet,slowest/1000.0,(Time.get_ticks_msec()-began)/1000])
	_check({tag="whole map",point=Vector3.ZERO,tiles=mine},placed,walker)
	print("EDGES %d faults" % bad)
	quit(1 if bad>0 else 0)

## Whether a target is looked at for this place.
func _near(place: Dictionary,p: Vector3) -> bool:
	return place.tiles.has(Vector2i(floori(p.x/512),floori(p.z/512))) if place.has("tiles") else p.distance_to(place.point)<=900.0

func _tiles(node: Node,out: Array) -> Array:
	if node.has_meta("track_edges"):out.append(node)
	for child in node.get_children():_tiles(child,out)
	return out

func _check(place: Dictionary,placed: Array,walker) -> void:
	var cells:={}
	for item: Array in placed: # [kind, middle, metres from a track, half its width, its top]
		var p: Vector2=item[1]
		var r: float=wv.geo.rail_distance(p.x,p.y)
		var room:=4.2 if item[0]!=Edges.MAST else 2.2 # (creepers on a mast stand where the mast does)
		if r-float(item[3])<room:bad+=1;print("SIGHT %s: %s %.1f m from a track, %.1f m wide" % [place.tag,item[0],r,item[3]*2])
		var key:=Vector2i(floori(p.x/16),floori(p.y/16))
		if not cells.has(key):cells[key]=[]
		cells[key].append(item)
	var targets:=[]
	for sid: String in world.signals:
		var sig: Dictionary=world.signals[sid];if "_DEPOT_" in str(sig.edge):continue
		var at: Dictionary=wv._signal_place(sid);var p: Vector3=world.graph.position(sig.edge,sig.s)
		if not _near(place,p):continue
		var left:=Vector3.UP.cross(world.graph.tangent(sig.edge,sig.s,sig.get("dir",1))).normalized()
		targets.append(["signal "+sid,p+left*float(at.head.x)+Vector3.UP*3.6,sig.edge,sig.s,int(sig.get("dir",1)),450.0])
	for board: Dictionary in wv.speed_boards.jobs:
		if not _near(place,board.point):continue
		var plate: Dictionary=board.plates[0]
		targets.append(["board "+str(board.id),Vector3(board.point.x,board.rail_y+2.0,board.point.z),plate.edge,plate.s,int(plate.dir),280.0])
	for item: Dictionary in wv.lineside.jobs:
		if item.item!="level_crossing" or not _near(place,item.point):continue
		var near:=_nearest(item.point)
		for dir: int in [1,-1]:targets.append(["gate "+str(item.id),item.point+Vector3.UP*1.2,near.edge,near.s,dir,330.0])
	var looks:=0
	for t: Array in targets:
		var hidden:={}
		for back in range(20,int(t[5]),10):
			var at: Dictionary=walker.walk(t[2],float(t[3]),-int(t[4]),back)
			if at.is_empty():break
			var eye: Vector3=world.graph.position(at.edge,at.s)+Vector3.UP*EYE;var to: Vector3=t[1];looks+=1
			var a:=Vector2(eye.x,eye.z);var b:=Vector2(to.x,to.z);var long:=a.distance_to(b);var seen:={}
			for i in int(long/8.0)+1:
				var q:=a.lerp(b,minf(i*8.0/long,1.0));var home:=Vector2i(floori(q.x/16),floori(q.y/16))
				for x in range(home.x-1,home.x+2):
					for z in range(home.y-1,home.y+2):
						if seen.has(Vector2i(x,z)):continue
						seen[Vector2i(x,z)]=true
						for item: Array in cells.get(Vector2i(x,z),[]):
							var k:=clampf((item[1]-a).dot(b-a)/(long*long),0,1)
							if (item[1] as Vector2).distance_to(a.lerp(b,k))<float(item[3])*.9 and float(item[4])>lerpf(eye.y,to.y,k):hidden[item[1]]=[item[0],back]
		if not hidden.is_empty():
			bad+=1;print("SIGHT %s: %s hidden by %s" % [place.tag,t[0],hidden])
	print("EDGES %s: %d signals, boards and gates looked at from %d places, %d plants" % [place.tag,targets.size(),looks,placed.size()])
