extends SceneTree
## Headless check of the village scenery on real tiles (docs/village-scenery.md): builds
## the railway and the scenery builders as the game does, then builds the detailed tiles
## round the given stations and prints what game/village_scenery.gd placed in each, its
## build time, and the nearest any footprint comes to a running line.
##   <godot> --headless --path . --script res://tools/village_probe.gd -- --at=TUVR,KYJ [--radius=900]
const SceneryChunk := preload("res://game/geographic_scenery_chunk.gd")
const Village := preload("res://game/village_scenery.gd")
var args := {}

func _initialize() -> void:call_deferred("run")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES","1")
	var world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	# A stand-in train: the scenery streams round a train (as tools/survey_lineside_clearance.gd).
	var stand_in:=Train.new("PROBE",20.0)
	stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var first: Vector3=world.stations[0].origin
	for st in world.stations:
		if str(st.code)==str(args.get("at","TUVR")).to_upper().split(",")[0]:first=st.origin
	var best:="";var gap:=INF
	for id: String in world.graph.edges:
		var q: Vector3=world.graph.position(id,world.graph.edges[id].length*.5)
		var d:=Vector2(q.x-first.x,q.z-first.z).length()
		if d<gap:gap=d;best=id
	world.place_train(stand_in,best,world.graph.edges[best].length*.5,1)
	var stage:=Node3D.new();root.add_child(stage)
	var wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=stand_in.id
	wv.build(world,stage)
	var radius:=float(args.get("radius","900"))
	var totals:={}
	var worst:=INF
	var tiles:=0
	for code: String in str(args.get("at","TUVR")).to_upper().split(",",false):
		var centre:=Vector3.ZERO
		for st in world.stations:
			if str(st.code)==code:centre=st.origin
		var keys:={}
		for i in wv.geo.segments.size():
			var seg: Dictionary=wv.geo.segments[i]
			if Vector2(seg.a.x-centre.x,seg.a.z-centre.z).length()<radius:keys[Vector2i(floori(seg.a.x/512),floori(seg.a.z/512))]=true
		for key: Vector2i in keys:
			var c:=SceneryChunk.new(wv.geo,wv.materials,wv.assets)
			var began:=Time.get_ticks_msec()
			var built: Dictionary=c.build(key)
			var counts: Dictionary=built.node.get_meta("village",{});counts.drawn=built.node.get_meta("village_drawn",-1)
			var kinds:={}
			for node in built.node.get_children():
				if node is MultiMeshInstance3D and str(node.name).begins_with("Village_"):
					var k:=str(node.get_meta("scenery_kind",""))
					kinds[k]=kinds.get(k,0)+node.multimesh.instance_count
					for i in node.multimesh.instance_count:
						var p: Vector3=node.position+node.multimesh.get_instance_transform(i).origin+c.origin
						worst=minf(worst,wv.geo.nearest_rail(p.x,p.z).distance)
			for k in kinds:totals[k]=totals.get(k,0)+kinds[k]
			var sample: Dictionary=built.node.get_meta("village_sample",{})
			for k in sample:print("VILLAGE_AT %s xz:%d,%d" % [k,sample[k].x,sample[k].y])
			tiles+=1
			print("VILLAGE %s tile %s: %s  %s  (tile %d ms)" % [code,key,counts,kinds,Time.get_ticks_msec()-began])
			built.node.free()
	print("VILLAGE TOTAL %d tiles: %s  nearest model origin to a line %.1f m" % [tiles,totals,worst])
	quit()
