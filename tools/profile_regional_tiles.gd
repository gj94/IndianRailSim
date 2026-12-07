extends SceneTree
## Times the scenery builders' work around one place, headless (docs/regional-loading.md):
## builds the railway and the world view as a journey does, takes the scenery jobs the
## loading screen would wait for (nearest first) and builds them here, first one at a
## time on this thread, then on several threads at once as the builders do.
##
##   <godot console> --headless --path . --script res://tools/profile_regional_tiles.gd -- [options]
##
##   --at=x,z|CODE     absolute map position or a station code (default 71640,-117500: V016's
##                     start beyond Coimbatore)
##   --serial=N        jobs built one at a time first (default 6), each timed
##   --parallel=N      further jobs built on --threads threads at once (default 0)
##   --threads=K       (default 8)
##   --kinds=tile,landscape,far,station,ohe,track   which job kinds (default all of these)
##   --frame-ms=N      the main thread sleeps N ms a frame while the threads build (a loading
##                     screen's long frames: shows a builder that waits on the main thread)
##   --tiles=x:z;x:z   these tiles only (corridor tiles), instead of the queue
##   --stages          print the chunk's stage timings (geographic_scenery_chunk.gd's
##                     `stage_times` when present)
## Switches the regional agents left for paired measurements: TRAIN_GAME_OLD_FLORA=1,
## TAMIL_LOOK_OFF=1, TRAIN_GAME_NO_GHAT_WORKS=1.
##   --geo-script=<file>   swap game/geographic_data.gd for this source before anything
##                     loads it (e.g. a copy that hides the new lines' elevation, as the
##                     R106/R107 packages did; docs/regional-loading.md)
var Regions
var SceneryChunk

var args := {}
var world: RailWorld
var wv

func _initialize() -> void:call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	if args.has("geo-script"):
		var swapped:=GDScript.new()
		swapped.source_code=FileAccess.get_file_as_string(str(args["geo-script"]))
		if swapped.reload()!=OK:printerr("PROFILE geo-script does not compile");quit(2);return
		swapped.take_over_path("res://game/geographic_data.gd")
		print("PROFILE geographic_data.gd replaced by %s: %s" % [args["geo-script"],load("res://game/geographic_data.gd")==swapped])
	Regions=load("res://game/scenery_regions.gd")
	SceneryChunk=load("res://game/geographic_scenery_chunk.gd")
	var began:=Time.get_ticks_msec()
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	print("PROFILE railway built in %d ms" % (Time.get_ticks_msec()-began))
	var at_text: PackedStringArray=str(args.get("at","71640,-117500")).split(",")
	var at:=Vector3(at_text[0].to_float(),0,at_text[1].to_float()) if at_text.size()==2 else Vector3.ZERO
	if at_text.size()==1:
		for st in world.stations:
			if str(st.code)==at_text[0].to_upper():at=st.origin
		print("PROFILE at %s: %s" % [at_text[0],at])
	var t0:=Time.get_ticks_usec()
	Regions.tamil_nadu(at.x,at.z)
	print("PROFILE Regions first use (load) %.1f ms; again %.3f ms" % [(Time.get_ticks_usec()-t0)/1000.0,_us(func():Regions.tamil_nadu(at.x+5,at.z))/1000.0])
	var stand_in:=Train.new("PROFILE",20.0)
	stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var near:=_nearest(at)
	world.place_train(stand_in,near.edge,near.s,1)
	var stage:=Node3D.new();root.add_child(stage)
	wv=load("res://game/geographic_world.gd").new() # load(), not preload: after --geo-script
	wv.selected_train=stand_in.id
	var b:=Time.get_ticks_msec()
	wv.build(world,stage)
	print("PROFILE world view built in %d ms (origin %s, %d queued)" % [Time.get_ticks_msec()-b,wv.coordinate_origin,wv.queue.size()])
	var kinds: PackedStringArray=str(args.get("kinds","tile,landscape,far,station,ohe,track")).split(",")
	var jobs:=[]
	for job: Dictionary in wv.queue:
		if str(job.kind) in kinds and not job.get("prefetch",false) and (job.priority<=850000 or args.has("all")):jobs.append(job)
	if args.has("tiles"):
		# Given tiles only (x:z;x:z), built as corridor tiles.
		jobs=[]
		for text: String in str(args.tiles).split(";",false):
			var key:=Vector2i(text.get_slice(":",0).to_int(),text.get_slice(":",1).to_int())
			jobs.append({id="tile:"+str(key),kind="tile",key=key,priority=0.0})
	print("PROFILE %d scenery jobs of %s nearby" % [jobs.size(),kinds])
	var serial:=int(args.get("serial","6"))
	var parallel:=int(args.get("parallel","0"))
	var threads:=int(args.get("threads","8"))
	var data=wv._worker_data()
	var totals:={}
	for i in mini(serial,jobs.size()):
		var job: Dictionary=jobs[i]
		var r:=_build(job,data)
		print("PROFILE serial %-24s %-9s %8.1f ms  %s" % [job.id,job.kind,r.ms,r.summary])
		if args.has("stages"):print("PROFILE   stages ",r.stages)
		totals[job.kind]=totals.get(job.kind,0.0)+r.ms
	if parallel>0:
		var rest:=jobs.slice(serial,serial+parallel)
		var lock:=Mutex.new()
		var state:={next=0,results=[],current={}}
		var pool:=[]
		var p0:=Time.get_ticks_usec()
		for k in threads:
			var th:=Thread.new()
			var slot:=k
			th.start(func():
				var mine=wv._worker_data()
				while true:
					lock.lock()
					var n: int=state.next;state.next+=1
					lock.unlock()
					if n>=rest.size():return
					lock.lock()
					state.current[slot]=rest[n].id
					lock.unlock()
					var res:=_build(rest[n],mine,slot)
					res.id=rest[n].id;res.kind=rest[n].kind;res.done=(Time.get_ticks_usec()-p0)/1000.0
					lock.lock();state.results.append(res);lock.unlock())
			pool.append(th)
		# The main thread keeps turning frames meanwhile, as the game's does (a builder
		# that needs the main or render thread would otherwise hang here).
		var frames:=0
		var last_report:=Time.get_ticks_msec()
		while true:
			lock.lock();var done: int=state.results.size();lock.unlock()
			if done>=rest.size():break
			await process_frame
			if args.has("frame-ms"):OS.delay_msec(int(args["frame-ms"]))
			frames+=1
			if Time.get_ticks_msec()-last_report>10000:
				last_report=Time.get_ticks_msec()
				print("PROFILE ... %d of %d done after %.1f s, %d frames; building: %s" % [done,rest.size(),(Time.get_ticks_usec()-p0)/1e6,frames,state.current])
		for th: Thread in pool:th.wait_to_finish()
		var results: Array=state.results
		results.sort_custom(func(x,y):return x.done<y.done)
		for res in results:print("PROFILE parallel %-24s %-9s %8.1f ms  done at %8.1f ms" % [res.id,res.kind,res.ms,res.done])
		print("PROFILE parallel: %d jobs on %d threads in %.1f ms" % [rest.size(),threads,(Time.get_ticks_usec()-p0)/1000.0])
	for kind in totals:print("PROFILE serial total %s %.1f ms" % [kind,totals[kind]])
	quit()

func _build(job: Dictionary,data,worker:=0) -> Dictionary:
	if not str(job.kind) in ["tile","landscape","far"]:
		var t0:=Time.get_ticks_usec()
		if job.kind=="station":wv._prepare_station(job)
		var prep:=(Time.get_ticks_usec()-t0)/1000.0
		var r: Dictionary=wv._worker(job,worker)
		var total:=(Time.get_ticks_usec()-t0)/1000.0
		if r.has("node") and r.node!=null:r.node.free()
		return {ms=total,summary="prepare %.1f ms" % prep if job.kind=="station" else "",stages={}}
	var c=SceneryChunk.new(data,wv.materials,wv.assets)
	var t:=Time.get_ticks_usec()
	var result: Dictionary=c.build(job.key,job.kind=="far",job.get("holes",[]),job.kind!="landscape")
	var ms:=(Time.get_ticks_usec()-t)/1000.0
	var summary:=_summary(result.node) if args.has("summary") else ""
	var stages={}
	if c.get("stage_times")!=null:stages=c.stage_times
	result.node.free()
	return {ms=ms,summary=summary,stages=stages}

## Instances per scenery kind and a hash of their positions: tile contents to compare.
func _summary(node: Node) -> String:
	var counts:={}
	var h:=0
	var stack:=[node]
	while not stack.is_empty():
		var n: Node=stack.pop_back()
		for child in n.get_children():stack.append(child)
		if n is MultiMeshInstance3D and n.multimesh!=null:
			var kind:=str(n.get_meta("scenery_kind",n.name))
			counts[kind]=counts.get(kind,0)+n.multimesh.instance_count
			for i in n.multimesh.instance_count:
				var o: Vector3=n.multimesh.get_instance_transform(i).origin+n.position
				h=hash([h,roundi(o.x*10),roundi(o.y*10),roundi(o.z*10)])
		elif n is MeshInstance3D and n.mesh!=null:
			counts["mesh:"+n.name]=counts.get("mesh:"+n.name,0)+1
			for s in n.mesh.get_surface_count():
				var arr: Array=n.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
				h=hash([h,verts.size(),hash(verts)])
	var keys:=counts.keys();keys.sort()
	var parts:=[]
	for k in keys:parts.append("%s=%d" % [k,counts[k]])
	return "hash %d  %s" % [h,", ".join(parts)]

func _us(f: Callable) -> int:
	var t:=Time.get_ticks_usec();f.call();return Time.get_ticks_usec()-t

func _nearest(p: Vector3) -> Dictionary:
	var g: TrackGraph=world.graph
	var best:=INF;var edge:="";var s:=0.0
	var q:=Vector2(p.x,p.z)
	for id: String in g.edges:
		var e: Dictionary=g.edges[id]
		var pts: PackedVector3Array=e.points
		for i in range(1,pts.size()):
			var a:=Vector2(pts[i-1].x,pts[i-1].z);var b:=Vector2(pts[i].x,pts[i].z)
			var c:=Geometry2D.get_closest_point_to_segment(q,a,b)
			var d:=q.distance_squared_to(c)
			if d<best:
				best=d;edge=id
				var t:=0.0 if a.distance_squared_to(b)<.0001 else a.distance_to(c)/a.distance_to(b)
				s=lerpf(e.cum[i-1],e.cum[i],t)
	return {edge=edge,s=s}
