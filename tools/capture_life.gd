extends SceneTree
## Close-up captures of placed lineside life and places of worship near route
## chainages, for visual checks of game/geographic_life.gd and geographic_landmarks.gd.
## Usage: <godot> --path . --script res://tools/capture_life.gd -- --km=165.2 [--output=res://.local/life/run]
var game
var points:=[165.2]
var output:="res://.local/life/run"
const GROUPS:={cattle="cow_",egret="egret_",goat="goat_",people="villager_",church="kerala_church",temple="kerala_temple",mosque="kerala_mosque"}
func _initialize() -> void:
	set_meta("route","kerala_coast");set_meta("traffic_seed",0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--km="):points=Array(arg.trim_prefix("--km=").split(",")).map(func(v):return float(v))
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	call_deferred("run")
func settle() -> bool:
	var started:=Time.get_ticks_msec()
	for i in 8:await process_frame
	while game.wv.loading or game.wv.has_pending_work():
		if Time.get_ticks_msec()-started>180000:printerr("LIFE_CAPTURE loading timeout");return false
		await process_frame
	for i in 35:await process_frame
	return true
func instances(prefix: String) -> Array:
	var found:=[]
	for node in root.find_children("District_*","MultiMeshInstance3D",true,false):
		var kind: String=node.get_meta("scenery_kind","")
		if not kind.begins_with(prefix):continue
		var mm: MultiMesh=node.multimesh
		for i in mm.instance_count:
			var t: Transform3D=node.global_transform*mm.get_instance_transform(i)
			found.append({kind=kind,transform=t})
	return found
func line_point(s: float) -> Vector3:
	var best:="";var lateral:=INF
	for id: String in game.world.graph.edges:
		if "_DEPOT_" in id:continue
		var e: Dictionary=game.world.graph.edges[id]
		if not e.has("chainage_start") or s<minf(e.chainage_start,e.chainage_end) or s>maxf(e.chainage_start,e.chainage_end):continue
		if absf(e.lateral)<lateral:lateral=absf(e.lateral);best=id
	if best.is_empty():return Vector3.INF
	var e: Dictionary=game.world.graph.edges[best]
	return game.world.graph.position_relative(best,(s-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length,game.wv.coordinate_origin)
func shot(label: String,eye: Vector3,look: Vector3) -> void:
	game.cam.enter_free(eye,(look-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
	await settle()
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output+"-"+label+".png")
	print("LIFE_CAPTURE ",label)
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	change_scene_to_file("res://game/main.tscn");await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false);game._set_paused(true);game.hud.hide()
	if not await settle():quit(1);return
	for km in points:
		var nearest:=0
		for i in game.world.stations.size():
			if absf(game.world.scenery.route.stations[i].s-km*1000)<absf(game.world.scenery.route.stations[nearest].s-km*1000):nearest=i
		game._visit_station(nearest)
		if not await settle():quit(1);return
		var focus: Vector3=game.cam.global_position
		var line:=line_point(km*1000.0)
		if line.is_finite():
			focus=line
			game.cam.enter_free(line+Vector3.UP*40,Vector3.FORWARD)
			if not await settle():quit(1);return
		for group in GROUPS:
			var all:=instances(GROUPS[group])
			all.sort_custom(func(a,b):return a.transform.origin.distance_squared_to(focus)<b.transform.origin.distance_squared_to(focus))
			print("LIFE_CAPTURE km%.1f %s: %d placed" % [km,group,all.size()])
			if all.is_empty():continue
			var t: Transform3D=all[0].transform
			var big: bool=group in ["church","temple","mosque"]
			var front: Vector3=-t.basis.z.normalized()
			var side:=front.cross(Vector3.UP).normalized()
			var distance:=42.0 if big else (5.5 if group in ["egret","goat"] else 8.0)
			var eye:=t.origin+(front*.8+side*.6).normalized()*distance+Vector3.UP*(16.0 if big else 1.6)
			await shot("km%.1f-%s" % [km,group],eye,t.origin+Vector3.UP*(5.0 if big else .6))
	print("LIFE_CAPTURE_COMPLETE");quit()
