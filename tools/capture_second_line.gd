extends SceneTree
## Source-rendered views of the Ernakulam–Kottayam–Kayamkulam line (R71):
## both junctions, the Ernakulam link curve, bridges, the Kottayam cutting and
## plain line. Windowed: <godot> --path . --script res://tools/capture_second_line.gd [-- --only=name,name]
## Writes .local/second-line/<name>.png and prints draw calls per view.
const OUT := "res://.local/second-line/"
var game
var only: Array = []

func _initialize() -> void:
	set_meta("route","kerala_coast");set_meta("traffic_seed",0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):only=Array(arg.trim_prefix("--only=").split(","))
	call_deferred("run")

func settle(seconds: float=45.0) -> void:
	var started:=Time.get_ticks_msec()
	for i in 20:await process_frame
	while game.wv.loading and Time.get_ticks_msec()-started<seconds*1000.0:await process_frame
	for i in 40:await process_frame

## Edge of a lane ("D", "U" or "") whose chainage span holds s.
func edge_at(s: float,lane: String) -> Array:
	for id: String in game.world.graph.edges:
		var e: Dictionary=game.world.graph.edges[id]
		if "_DEPOT_" in id or not e.has("chainage_start"):continue
		if s<minf(e.chainage_start,e.chainage_end) or s>maxf(e.chainage_start,e.chainage_end):continue
		if not lane.is_empty() and e.allowed_dir!=(1 if lane=="D" else -1):continue
		return [id,(s-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length]
	return []

func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	DirAccess.make_dir_recursive_absolute(OUT)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle(120.0)
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	var base: float=game.world.scenery.frames[0].base
	var length: float=game.world.scenery.frames[0].length
	# [name, chainage, lane, back (m along), side (m right of travel), height, look ahead (m), look height]
	var views:=[
		["ers_junction",-380.0,"",-260.0,-40.0,55.0,-200.0,0.0],
		["ers_link_curve",base+450.0,"D",-420.0,-120.0,160.0,150.0,0.0],
		["ers_link_cab",base+250.0,"D",0.0,0.0,3.0,120.0,2.5],
		["tripunithura_approach",base+8200.0,"D",-150.0,-45.0,30.0,120.0,0.0],
		["bridge_piravom",base+27390.0,"",-220.0,-70.0,28.0,60.0,0.0],
		["plain_line_cab",base+45000.0,"D",0.0,0.0,3.0,150.0,2.5],
		["kottayam_bridge",base+57415.0,"D",-190.0,-60.0,26.0,40.0,0.0],
		["kottayam_cutting",base+59900.0,"D",-260.0,-50.0,45.0,60.0,0.0],
		["kottayam_cutting_cab",base+59800.0,"D",0.0,0.0,3.0,150.0,2.5],
		["bridge_pamba",base+91815.0,"D",-240.0,-80.0,30.0,60.0,0.0],
		["kayamkulam_junction",base+length-250.0,"D",-320.0,-60.0,60.0,200.0,0.0],
		["kayamkulam_junction_cab",base+length-420.0,"D",0.0,0.0,3.0,150.0,2.5]]
	if "--north" in OS.get_cmdline_user_args():
		# The line continued north of Ernakulam (R73): coast chainage below zero.
		views=[
			["north_ers_join",-1000.0,"",-380.0,-70.0,90.0,-300.0,0.0],
			["north_ernakulam_town",-1811.0,"D",-220.0,-45.0,30.0,60.0,0.0],
			["north_link_curve",-2900.0,"D",-420.0,-140.0,170.0,150.0,0.0],
			["north_aluva",-18161.0,"",-260.0,-55.0,40.0,60.0,0.0],
			["north_periyar",-19570.0,"D",-240.0,-80.0,30.0,60.0,0.0],
			["north_thrissur",-73309.0,"",-320.0,-70.0,60.0,80.0,0.0],
			["north_plain_cab",-90000.0,"D",0.0,0.0,3.0,150.0,2.5],
			["north_shoranur",-106033.0,"",-380.0,-90.0,80.0,100.0,0.0],
			["north_kozhikode",-192005.0,"",-320.0,-70.0,60.0,80.0,0.0],
			["north_kozhikode_cab",-191200.0,"D",0.0,0.0,3.0,150.0,2.5],
			["north_thrissur_platform",-73309.0,"",-60.0,-6.5,2.6,40.0,2.2],
			["north_shoranur_platform",-106033.0,"",-60.0,-6.5,2.6,40.0,2.2],
			["north_ernakulam_town_platform",-1811.0,"",-50.0,-5.0,2.6,40.0,2.2],
			["north_bharathapuzha",-104800.0,"D",-260.0,-90.0,30.0,60.0,0.0]]
	if "--north" in OS.get_cmdline_user_args() and "sweep" in only:
		# A driver's-eye frame every eight kilometres from Ernakulam to Kozhikode.
		views.clear();only.clear()
		for metres in range(3000,190000,8000):
			views.append(["north_sweep_%03d" % int(metres/1000),-float(metres),"D",0.0,0.0,3.2,160.0,2.4])
	if "sweep" in only:
		# A driver's-eye frame every few kilometres, to spot gaps and glitches.
		views.clear();only.clear()
		for metres in range(1500,int(length)-1000,6000):
			views.append(["sweep_%03d" % int(metres/1000),base+float(metres),"D",0.0,0.0,3.2,160.0,2.4])
	for view: Array in views:
		if not only.is_empty() and view[0] not in only:continue
		var found:=edge_at(view[1],view[2])
		if found.is_empty():
			printerr("SECOND_LINE no track at ",view[1]);continue
		var graph: TrackGraph=game.world.graph
		# Stream the nearest station first: a far jump otherwise shows bare ground.
		var absolute: Vector3=graph.position(found[0],found[1])
		var nearest:=0;var best:=INF
		for i in game.world.stations.size():
			var d: float=game.world.stations[i].origin.distance_to(absolute)
			if d<best:best=d;nearest=i
		game._visit_station(nearest);await settle()
		var p: Vector3=graph.position_relative(found[0],found[1],game.wv.coordinate_origin)
		var f: Vector3=graph.tangent(found[0],found[1],1);var r: Vector3=f.cross(Vector3.UP)
		var eye: Vector3=p+f*view[3]+r*view[4]+Vector3.UP*view[5]
		var target: Vector3=p+f*view[6]+Vector3.UP*view[7]
		game.cam.enter_free(eye,(target-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
		await settle()
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OUT+view[0]+".png")
		print("SECOND_LINE ",view[0]," draw_calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," fps=",Performance.get_monitor(Performance.TIME_FPS))
	quit()
