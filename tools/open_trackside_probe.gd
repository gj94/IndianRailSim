extends SceneTree
## Headless: builds real tiles with and without the open trackside data (docs/open-trackside-data.md)
## and prints, for each, the build time, houses, trees, village things and merged triangles.
##   <godot> --headless --path . --script res://tools/open_trackside_probe.gd -- --at=54_194,51_177 [--off]
## --hash: also a hash over every merged surface's arrays, to show that a change altered nothing.
## Without --at: --count=<n> tiles spread over the data (default 6).
const SceneryChunk := preload("res://game/geographic_scenery_chunk.gd")
const Open := preload("res://game/open_trackside.gd")
var args := {}

func _initialize() -> void:call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1) if "=" in a else "1"
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES","1")
	var world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var stand_in:=Train.new("PROBE",20.0)
	stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var edge:="";var least:=INF
	for id: String in world.graph.edges:
		var d: float=absf(float(world.graph.edges[id].chainage_start)-120000.0)
		if d<least:least=d;edge=id
	world.place_train(stand_in,edge,10.0,1)
	var stage:=Node3D.new();root.add_child(stage)
	var wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=stand_in.id
	wv.build(world,stage)
	Open.prepare()
	var keys:=[]
	if args.has("at"):
		for text: String in str(args.at).split(","):keys.append(Vector2i(text.get_slice("_",0).to_int(),text.get_slice("_",1).to_int()))
	else:
		var full:=Open.full_tiles().filter(func(k):return wv.corridor_tiles.has(k))
		var n:=int(args.get("count","6"))
		for i in n:keys.append(full[(i*full.size()+full.size()/2)/n])
	for key: Vector2i in keys:
		for on in ([false] if args.has("off") else [false,true]):
			Open.enabled=on
			var c:=SceneryChunk.new(wv.geo,wv.materials,wv.assets)
			var began:=Time.get_ticks_usec()
			var built: Dictionary=c.build(key)
			var ms:=(Time.get_ticks_usec()-began)*.001
			var merged:={};var kinds:={};var nodes:=0;var sums:=[]
			for node in built.node.get_children():
				nodes+=1
				if node is MeshInstance3D and node.mesh is ArrayMesh:
					var t:=0
					for s in node.mesh.get_surface_count():
						var arrays: Array=node.mesh.surface_get_arrays(s)
						if args.has("hash"):sums.append("%s:%d" % [node.name,hash(arrays)])
						t+=(arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size())/3
					merged[str(node.name).trim_prefix("Geography_")]=t
				elif node is MultiMeshInstance3D:
					var kind:=str(node.get_meta("scenery_kind",node.name.left(18)))
					if "Shadow" in node.name or (node.has_meta("house_lod_role") and int(node.get_meta("house_lod_role"))>0):continue
					if node.name.begins_with("FarCanopy"):kind="far:"+kind
					elif node.get_meta("impostor",false):continue
					elif "LOD" in kind:continue
					kinds[kind]=kinds.get(kind,0)+node.multimesh.instance_count
			print("PROBE %s %s %.0f ms, %d nodes, houses %d, open %s %s" % [key,"on " if on else "off",ms,nodes,c.rendered_buildings.size(),built.node.get_meta("open_trackside",{}),built.node.get_meta("open_trees",{})])
			print("   far houses ",built.node.get_meta("open_far",0))
			print("   merged ",{"architecture":merged.get("architecture",0),"detail":merged.get("architecture_detail",0),"forecourt":merged.get("forecourt",0)})
			if args.has("hash"):
				sums.sort();print("HASH %s %s %d surfaces %d" % [key,on,sums.size(),hash(sums)])
			var top:=kinds.keys();top.sort_custom(func(a,b):return kinds[a]>kinds[b])
			var text:=""
			for k in top.slice(0,34):text+="%s %d  " % [k,kinds[k]]
			print("   ",text)
			built.node.free()
	quit()
