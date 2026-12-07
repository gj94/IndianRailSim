extends SceneTree
## Dispatcher desk views of the two-line railway (R71): Kottayam yard, the
## Ernakulam junction end and the whole-railway strip. Windowed, no 3D world.
## Writes .local/second-line/desk-*.png.
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	root.size=Vector2i(1600,900)
	DirAccess.make_dir_recursive_absolute("res://.local/second-line")
	var built: Dictionary=preload("res://sim/service_pack.gd").build(JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json")))
	var w: RailWorld=built.world
	# These checks are of the straightened diagram; the map in plan has its own (tools/capture_plan_map.gd).
	preload("res://game/dispatch_desk.gd").plan_view=false
	var desk=preload("res://game/dispatch_desk.gd").new()
	root.add_child(desk);desk.setup(w);desk.set_open(true)
	await process_frame;await process_frame
	var map=desk._map
	var codes: Array=w.stations.map(func(s):return s.code)
	for view in [["ktym",codes.find("KTYM"),3000.0],["ers",0,4200.0],["kyj",codes.find("KYJ"),4200.0],["line",codes.find("KTYM"),125000.0],["railway",-1,0.0]]:
		map.focus_station(view[1])
		if view[2]>0:map.span=view[2]
		map.queue_redraw()
		await process_frame;await process_frame
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.local/second-line/desk-%s.png" % view[0])
		print("DESK ",view[0]," center=",map.center_s," span=",map.span)
	quit()
