extends "res://tools/soak_coastal_streaming.gd"
## Side and bank views of the longest railway bridges (frozen railway).
## Usage (windowed): <godot> --path . --script res://tools/capture_rail_bridges.gd -- --output=res://.local/world-audit/rail-bridges-before
func run() -> void:
	root.size=Vector2i(1440,900);started=Time.get_ticks_msec()
	if not await load_service("B012"):printerr("RAIL_BRIDGE initial load timeout");quit(2);return
	game.journey_tools.save_directory=output+"/fixture-saves"
	game._set_paused(true);game.set_physics_process(false)
	var frozen: float=game.world.time
	game.world.clock_start=15*3600-frozen
	game._set_cab_visuals(false);game.dispatcher.set_open(false);game.hud.hide()
	Engine.max_fps=30
	var spans: Array=game.wv.geo.bridges.duplicate()
	spans.sort_custom(func(a,b):return a.end-a.start>b.end-b.start)
	var graph: TrackGraph=game.world.graph
	for span in spans.slice(0,5):
		var chain: float=(span.start+span.end)*.5
		var eid:=""
		for id in graph.edges:
			var e: Dictionary=graph.edges[id]
			if e.get("chainage_start",INF)<=chain and e.get("chainage_end",-INF)>=chain and (eid.is_empty() or e.length>graph.edges[eid].length):eid=id
		if eid.is_empty():continue
		var e: Dictionary=graph.edges[eid]
		var s: float=(chain-e.chainage_start)/(e.chainage_end-e.chainage_start)*e.length
		var p: Vector3=graph.position(eid,s)
		var f: Vector3=graph.tangent(eid,s,1);f.y=0;f=f.normalized()
		var r: Vector3=f.cross(Vector3.UP)
		for view in ["side","bank"]:
			var eye: Vector3=p+r*(48 if view=="side" else 22)-f*(30 if view=="side" else 12)
			eye.y=game.wv.geo.ground_at(eye.x,eye.z)+(9.0 if view=="side" else 1.7)
			eye.y=maxf(eye.y,p.y-6.0+(9.0 if view=="side" else 1.7))
			game.cam.enter_free(eye-game.wv.coordinate_origin,(p-Vector3.UP*2-eye).normalized())
			var now:=Time.get_ticks_msec()
			for i in 20:await process_frame
			while game.wv.loading or game.wv.has_pending_work():
				await process_frame
				if Time.get_ticks_msec()-now>180000:printerr("RAIL_BRIDGE streaming timeout");quit(2);return
			for i in 45:await process_frame
			await RenderingServer.frame_post_draw
			var label:="km%05.1f-%s" % [chain/1000.0,view]
			root.get_texture().get_image().save_png(output+"/"+label+".png")
			print("RAIL_BRIDGE ",label," ",eid)
	await close_service()
	print("RAIL_BRIDGE_COMPLETE");quit(0)
