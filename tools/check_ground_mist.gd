extends "res://tools/check_track_edges.gd"
## Whether mist ever hides a signal, a board or a gate (docs/ground-mist.md): the mist of every tile of the map is worked out
## (or of a part), at its thickest, and each target is looked at from the driver's eye every 20 m as far back as it is read:
##   <godot> --headless --path . --script res://tools/check_ground_mist.gd -- --all [--part=0/2]
## Less than Mist.SEEN of its light coming through anywhere is a fault (exit code 1). Also lists some places where the train dives in.
const Mist := preload("res://game/ground_mist.gd")

func _all(walker) -> void:
	var part: PackedStringArray=str(args.get("part","0/1")).split("/");var tiles:={};var geo=wv.geo;var began:=Time.get_ticks_msec()
	for seg: Dictionary in geo.segments:
		if not seg.get("depot",false):tiles[Vector2i(floori(seg.a.x/512),floori(seg.a.z/512))]=true
	var keys:=tiles.keys();keys.sort()
	var from:=int(part[0])*keys.size()/int(part[1]);var to:=(int(part[0])+1)*keys.size()/int(part[1]);var mine:={};var also:={}
	for k in range(from,to):
		mine[keys[k]]=true
		for x in range(-1,2):
			for z in range(-1,2):also[keys[k]+Vector2i(x,z)]=true
	var usec:=0;var share:=0.0
	for key: Vector2i in also:
		var c=Chunk.new(geo,wv.materials,wv.assets);c.origin=Vector3(key.x*512,0,key.y*512);c.root=Node3D.new()
		c.mask=Marshalls.base64_to_raw(geo.tile(key).get("mask",""));c.flora=Chunk.Flora.field(c.origin)
		if c.mask.size()>0:Mist.tile(c);usec+=int(c.root.get_meta("ground_mist_usec",0))
		c.root.free()
	print("MIST %d tiles, %.1f ms each, %d s" % [also.size(),usec*.001/also.size(),(Time.get_ticks_msec()-began)/1000])
	var now:=Mist.amount(5.9,0.0,.5,0.0,1.0);var worst:={};var names:={};var looks:=0;var count:=0
	var targets:=[]
	for sid: String in world.signals:
		var sig: Dictionary=world.signals[sid]
		if "_DEPOT_" in str(sig.edge):continue
		var p: Vector3=world.graph.position(sig.edge,sig.s);if not mine.has(Vector2i(floori(p.x/512),floori(p.z/512))):continue
		var left:=Vector3.UP.cross(world.graph.tangent(sig.edge,sig.s,sig.get("dir",1))).normalized()
		targets.append(["signal "+sid,p+left*float(wv._signal_place(sid).head.x)+Vector3.UP*3.6,sig.edge,sig.s,int(sig.get("dir",1)),520])
	for board: Dictionary in wv.speed_boards.jobs:
		if mine.has(Vector2i(floori(board.point.x/512),floori(board.point.z/512))):
			var plate: Dictionary=board.plates[0];targets.append(["board "+str(board.id),Vector3(board.point.x,board.rail_y+2.0,board.point.z),plate.edge,plate.s,int(plate.dir),320])
	for item: Dictionary in wv.lineside.jobs:
		if item.item!="level_crossing" or not mine.has(Vector2i(floori(item.point.x/512),floori(item.point.z/512))):continue
		var near:=_nearest(item.point)
		for dir: int in [1,-1]:targets.append(["gate "+str(item.id),item.point+Vector3.UP*1.2,near.edge,near.s,dir,380])
	for t: Array in targets:
		var least:=1.0;var where:=0
		for back in range(20,int(t[5])+1,20):
			var at: Dictionary=walker.walk(t[2],float(t[3]),-int(t[4]),back)
			if at.is_empty():break
			looks+=1
			var seen:=Mist.through(world.graph.position(at.edge,at.s)+Vector3.UP*4.0,t[1],now)
			if seen<least:least=seen;where=back
		var kind: String=t[0].get_slice(" ",0)
		if least<float(worst.get(kind,1.0)):worst[kind]=least;names[kind]="%s from %d m" % [t[0],where]
		if least<Mist.SEEN:
			bad+=1
			if bad<=25:print("MIST %s: %.2f of it comes through from %d m, xz:%.0f,%.0f" % [t[0],least,where,t[1].x,t[1].z])
	var dives:=0;var line:=0.0;var inside:=0.0
	for eid: String in world.graph.edges:
		if "_DEPOT_" in eid:continue
		var long: float=world.graph.edges[eid].length;var s:=0.0;var was:=false
		while s<long:
			var p: Vector3=world.graph.position(eid,s)
			if mine.has(Vector2i(floori(p.x/512),floori(p.z/512))):
				line+=10.0;var isin:=Mist.density(p.y+4.0,Mist.at(Vector2(p.x,p.z)),now)>.006
				if isin:inside+=10.0
				if isin and not was:
					dives+=1
					if dives%40==1:print("MIST a dive at xz:%.0f,%.0f (%s at %.0f)" % [p.x,p.z,eid,s])
				was=isin
			s+=10.0
	print("MIST %d signals, boards and gates from %d places; the least that comes through: %s; %d dives, %.1f of %.0f km in it" % [targets.size(),looks,worst,dives,inside*.001,line*.001])
	print("MIST least at: %s" % names)
	print("MIST %d faults" % bad);quit(1 if bad>0 else 0)
