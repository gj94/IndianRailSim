extends "res://tools/capture_station_surroundings.gd"
## Graphics fidelity review: cab-height approaches to stations from several
## distances, at several hours, plus a close platform view. Never writes saves.
## Usage (windowed): <godot> --path . --script res://tools/capture_fidelity.gd -- --tag=before [--codes=KYJ,QLN] [--hours=22,12] [--distances=250,700,1300]
var hours:=[22.0,12.0]
var distances:=[250.0,700.0,1300.0]
var out:="res://.local/fidelity"

func _initialize() -> void:
	codes=["KYJ","QLN","TVC"]
	super._initialize()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hours="):hours=Array(arg.trim_prefix("--hours=").split(",")).map(func(h):return float(h))
		if arg.begins_with("--distances="):distances=Array(arg.trim_prefix("--distances=").split(",")).map(func(h):return float(h))
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")

## Walk back along the track from (edge, s) against `dir` for `distance` metres,
## taking the first continuing edge at each node (switches are passed straight).
func walk_back(g: TrackGraph,edge: String,s: float,dir: int,distance: float) -> Dictionary:
	var left:=distance
	while true:
		var room: float=s if dir>0 else float(g.edges[edge].length)-s
		if room>=left:return {edge=edge,s=s-left*dir,dir=dir}
		left-=room
		var n:String=g.edges[edge].a if dir>0 else g.edges[edge].b
		var nxt:=""
		if g.switches.has(n):
			var sw: Dictionary=g.switches[n]
			nxt=sw.trunk if edge!=sw.trunk else sw.normal
		else:
			for e in g.nodes[n].edges:
				if e!=edge:nxt=e;break
		if nxt=="":return {edge=edge,s=g.entry_s(edge,dir),dir=dir}
		dir=1 if g.edges[nxt].b==n else -1
		s=g.edges[nxt].length if dir>0 else 0.0
		edge=nxt
	return {}

func run() -> void:
	Engine.max_fps=0;root.size=Vector2i(1920,1080)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var wh:=arg.trim_prefix("--size=").split("x");root.size=Vector2i(int(wh[0]),int(wh[1]))
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	game.journey_tools.autosaves=false
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var g: TrackGraph=game.world.graph
	for code: String in codes:
		var station: Dictionary=game.world.stations.filter(func(s):return s.code==code)[0]
		game._visit_station(game.world.stations.find(station));await settle(code)
		var road: String=station.platform_tracks[0]
		var mid: float=g.edges[road].length*.5
		for hour in hours:
			game.world.time=hour*3600-game.world.clock_start
			game.wv.update_environment(true)
			for distance in distances:
				var at:=walk_back(g,road,mid,1,distance)
				var eye: Vector3=g.position_relative(at.edge,at.s,game.wv.coordinate_origin)+Vector3.UP*3.6
				var target: Vector3=g.position_relative(road,mid,game.wv.coordinate_origin)+Vector3.UP*3.0
				game.cam.enter_free(eye,(target-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
				for f in 30:await process_frame
				await settle(code)
				await _shot("%s-%s-h%02d-d%04d" % [tag,code.to_lower(),int(hour),int(distance)])
			var p: Vector3=g.position_relative(road,mid-70,game.wv.coordinate_origin)
			var face: Dictionary=station.platform_details.get(road,{})
			var r: Vector3=g.tangent(road,mid,1).cross(Vector3.UP)
			var side: float=face.get("platform_side",1)
			var eye2: Vector3=p+r*side*(2.02+face.get("platform_width",6.0)*.5)+Vector3.UP*1.7
			var tgt: Vector3=g.position_relative(road,mid+20,game.wv.coordinate_origin)+r*side*3+Vector3.UP*2.0
			game.cam.enter_free(eye2,(tgt-eye2).normalized());game._set_cab_visuals(false);game.hud.hide()
			await settle(code)
			await _shot("%s-%s-h%02d-platform" % [tag,code.to_lower(),int(hour)])
			if "--probe-shadow" in OS.get_cmdline_user_args():
				var hidden:=[]
				for n in game.wv.root.find_children("*","MeshInstance3D",true,false):
					if n.get_meta("ohe_shadow",false):n.visible=false;hidden.append(n)
				await _shot("%s-%s-h%02d-platform-nowireshadow" % [tag,code.to_lower(),int(hour)])
				for n in hidden:n.visible=true
				var sun: DirectionalLight3D=game.wv.root.find_child("Sunlight",true,false)
				print("SUN split ",sun.directional_shadow_split_1," max ",sun.directional_shadow_max_distance," angular ",sun.light_angular_distance," atlas ",RenderingServer.get_rendering_device()!=null)
			if "--boards" in OS.get_cmdline_user_args():
				var boards=game.station_boards
				var sites: Array=boards.sites(code)
				if not sites.is_empty():
					var site: Dictionary=sites[0]
					boards._live="";boards._refresh=0;boards._process(0.0)
					for facing in [1.0,-1.0]:
						var e4: Vector3=site.p+site.basis.z*facing*4.5-Vector3.UP*1.4+site.basis.x*.8
						game.cam.enter_free(e4,(site.p-e4).normalized());game._set_cab_visuals(false);game.hud.hide()
						await settle(code);boards._refresh=0;boards._process(0.0)
						await _shot("%s-%s-h%02d-board%s" % [tag,code.to_lower(),int(hour),"dep" if facing>0 else "arr"])
					boards.open_panel(code)
					await _shot("%s-%s-h%02d-boardpanel" % [tag,code.to_lower(),int(hour)])
					boards.close_panel()
			# Station frontage from the approach road, and an elevated overview.
			var fp: Vector3=g.position_relative(road,mid,game.wv.coordinate_origin)
			var ff: Vector3=g.tangent(road,mid,1);var fr: Vector3=ff.cross(Vector3.UP)
			if preload("res://game/coastal_station_placement.gd").available(code):
				var site:=preload("res://game/coastal_station_placement.gd").site(game.world,station,game.wv.coordinate_origin)
				fp=site.position;ff=site.forward;fr=site.right
			else:
				var extent:=0.0
				for detail in station.operating_roads:extent=minf(extent,detail.offset)
				fp+=fr*(extent-26)
			for view in [["forecourt",fr*-70+ff*25+Vector3.UP*2.0,fr*-5+Vector3.UP*4],["overview",fr*-260+ff*180+Vector3.UP*70,fr*30+Vector3.UP*2]]:
				var e3: Vector3=fp+view[1];var t3: Vector3=fp+view[2]
				game.cam.enter_free(e3,(t3-e3).normalized());game._set_cab_visuals(false);game.hud.hide()
				await settle(code)
				await _shot("%s-%s-h%02d-%s" % [tag,code.to_lower(),int(hour),view[0]])
	print("FIDELITY_DONE")
	quit()

func _shot(label: String) -> void:
	for i in 12:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out+"/"+label+".png")
	if "--gpu" in OS.get_cmdline_user_args():
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		for taa in [true,false]:
			root.use_taa=taa
			var gpu:=[]
			for i in 50:
				await process_frame
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			gpu.sort()
			print("GPU ",label," taa=",taa," median_ms=",snappedf(gpu[25],.01)," p90=",snappedf(gpu[45],.01))
		root.use_taa=true
	print("FIDELITY_SHOT ",label," draw_calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," primitives_m=",snappedf(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)/1e6,.1)," fps=",Performance.get_monitor(Performance.TIME_FPS))
