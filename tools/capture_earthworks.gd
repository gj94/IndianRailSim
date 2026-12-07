extends SceneTree
## Capture cuttings/embankments at route chainages (km), for visual checks.
## Usage: <godot> --path . --script res://tools/capture_earthworks.gd -- --km=236.9,217.7 [--output=res://.local/earthworks/run]
## Views per point: "cab" (4.5 m above rail, looking along the line) and
## "side" (35 m up, 70 m off the line, looking back at the cut).
var game
var points:=[236.9,217.7]
var output:="res://.local/earthworks/run"
var unclamped:=false # --inside: let the free camera go below ground (tunnel interiors)
func _initialize() -> void:
	set_meta("route","kerala_coast");set_meta("traffic_seed",0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--km="):points=Array(arg.trim_prefix("--km=").split(",")).map(func(v):return float(v))
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
		if arg=="--inside":unclamped=true
	call_deferred("run")
func settle() -> bool:
	var started:=Time.get_ticks_msec()
	for i in 8:await process_frame
	while game.wv.loading or game.wv.has_pending_work():
		if Time.get_ticks_msec()-started>180000:printerr("EARTHWORKS_CAPTURE loading timeout");return false
		await process_frame
	for i in 35:await process_frame
	return true
func main_edge(s: float) -> String:
	var best:="";var lateral:=INF
	for id: String in game.world.graph.edges:
		if "_DEPOT_" in id:continue
		var e: Dictionary=game.world.graph.edges[id]
		if s<minf(e.chainage_start,e.chainage_end) or s>maxf(e.chainage_start,e.chainage_end):continue
		if absf(e.lateral)<lateral:lateral=absf(e.lateral);best=id
	return best
func shot(label: String,eye: Vector3,look: Vector3) -> bool:
	game.cam.enter_free(eye,(look-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
	if not await settle():return false
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output+"-"+label+".png")
	print("EARTHWORKS_CAPTURE ",label)
	return true
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	change_scene_to_file("res://game/main.tscn");await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false);game._set_paused(true);game.hud.hide()
	if not await settle():quit(1);return
	if unclamped:game.cam.ground_height=Callable()
	var support=game.wv.geo.formation_support
	print("EARTHWORKS_CAPTURE marking %.0f ms, %d earth cells" % [support.earthworks_ms,support.earth_cells.size()])
	for km in points:
		var s: float=km*1000.0
		var nearest:=0
		for i in game.world.stations.size():
			if absf(game.world.scenery.route.stations[i].s-s)<absf(game.world.scenery.route.stations[nearest].s-s):nearest=i
		game._visit_station(nearest)
		if not await settle():quit(1);return
		var id:=main_edge(s)
		if id.is_empty():printerr("No running edge at km ",km);continue
		var e: Dictionary=game.world.graph.edges[id]
		var along: float=(s-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length
		var p: Vector3=game.world.graph.position_relative(id,along,game.wv.coordinate_origin)
		var ahead: Vector3=game.world.graph.position_relative(id,clampf(along+60,0,e.length),game.wv.coordinate_origin)
		var f:=(ahead-p).normalized();var side:=f.cross(Vector3.UP).normalized()
		var tag:="km%.1f" % km
		if not await shot(tag+"-cab",p-f*40+Vector3.UP*4.5,p+f*120+Vector3.UP*3):quit(1);return
		if not await shot(tag+"-side",p+side*70+Vector3.UP*35-f*30,p+f*20):quit(1);return
	print("EARTHWORKS_CAPTURE_COMPLETE");quit()
