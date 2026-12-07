extends "res://tools/capture_station_surroundings.gd"
## Tree LOD shimmer metric: walks the camera steadily toward lineside trees and
## scores frame-to-frame change in the image. Dithered LOD fades sparkle, which
## raises the high-frequency part of the difference. Lower is calmer.
## Usage (windowed): <godot> --path . --script res://tools/check_tree_flicker.gd -- --tag=before [--codes=KUMM,ALLP]
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1280,720)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	var results:={}
	for code: String in codes:
		var station: Dictionary=game.world.stations.filter(func(s):return s.code==code)[0]
		game._visit_station(game.world.stations.find(station));await settle(code)
		var road: String=station.platform_tracks[0]
		var graph: TrackGraph=game.world.graph
		var length: float=graph.edges[road].length
		var start: float=minf(length-20,length*.5+150)
		var right: Vector3=graph.tangent(road,start,1).cross(Vector3.UP)
		var total:=0.0;var hf:=0.0;var samples:=0
		var previous: Image=null
		# 0.4 m per frame ~ 43 km/h at 30 fps; looks along the line over the verge.
		for i in 120:
			var s: float=minf(length-1,start+i*.4)
			var p: Vector3=graph.position_relative(road,s,game.wv.coordinate_origin)
			var f: Vector3=graph.tangent(road,s,1)
			var eye: Vector3=p-right*9+Vector3.UP*3.0
			game.cam.enter_free(eye,(f*60-right*25+Vector3.UP*2).normalized());game.hud.hide()
			if i==0:await settle(code)
			await process_frame
			await RenderingServer.frame_post_draw
			var image: Image=root.get_texture().get_image()
			image.convert(Image.FORMAT_L8)
			image.resize(640,360,Image.INTERPOLATE_BILINEAR)
			if previous!=null and i>4:
				var a:=image.get_data();var b:=previous.get_data()
				var d:=0.0;var h:=0.0
				for k in range(641,a.size()-641,3):
					var delta:=float(a[k])-float(b[k])
					d+=absf(delta)
					# Local high-pass: difference minus its neighbours' average.
					var around:=(float(a[k-1])-float(b[k-1])+float(a[k+1])-float(b[k+1])+float(a[k-640])-float(b[k-640])+float(a[k+640])-float(b[k+640]))*.25
					h+=absf(delta-around)
				total+=d;hf+=h;samples+=1
			previous=image
			if i==60:image.save_png("res://.local/world-audit/flicker-"+tag+"-"+code.to_lower()+".png")
		results[code]={mean_change=total/maxf(1,samples)/(a_count()),high_frequency=hf/maxf(1,samples)/(a_count())}
		print("TREE_FLICKER ",tag," ",code," ",JSON.stringify(results[code]))
	quit()
func a_count() -> float:return 640.0*360.0/3.0
