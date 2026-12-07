extends "res://tools/capture_station_surroundings.gd"
## Eye-level (1.7 m) and low aerial views along mapped roads near stations.
## Usage (windowed): <godot> --path . --script res://tools/capture_road_views.gd -- --tag=before [--codes=ALLP,KUMM]
func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1440,900)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	var folder:="res://.local/world-audit/roads"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for code: String in codes:
		var station: Dictionary=game.world.stations.filter(func(s):return s.code==code)[0]
		game._visit_station(game.world.stations.find(station));await settle(code)
		var centre: Vector3=station.origin
		var key:=Vector2i(floori(centre.x/512),floori(centre.z/512))
		var segments:=[]
		for dx in [-1,0,1]:
			for dz in [-1,0,1]:
				var k:=key+Vector2i(dx,dz)
				for feature in game.wv.geo.tile(k).get("features",[]):
					if feature.kind!="road" or not feature.tags.get("highway","") in ["primary","secondary","tertiary","residential","unclassified"]:continue
					if feature.tags.get("bridge","no")!="no":continue
					var lines: Array=feature.geometry.coordinates if feature.geometry.type=="MultiLineString" else [feature.geometry.coordinates]
					for line in lines:
						for i in range(1,line.size()):
							var a:=Vector2(line[i-1][0]+k.x*512,line[i-1][1]+k.y*512)
							var b:=Vector2(line[i][0]+k.x*512,line[i][1]+k.y*512)
							var d:=(a+b)*.5-Vector2(centre.x,centre.z)
							if a.distance_to(b)<25 or d.length()<60 or d.length()>260:continue
							segments.append({a=a,b=b,d=d.length(),kind=feature.tags.highway})
		segments.sort_custom(func(x,y):return x.d<y.d)
		var used:=[]
		var n:=0
		for seg in segments:
			if n>=3:break
			var mid: Vector2=(seg.a+seg.b)*.5
			var far:=false
			for u: Vector2 in used:
				if u.distance_to(mid)<70:far=true
			if far:continue
			used.append(mid);n+=1
			var dir: Vector2=(seg.b-seg.a).normalized()
			for view in ["eye","aerial"]:
				var e2: Vector2=seg.a+dir*2.0 if view=="eye" else mid-dir*30+Vector2(-dir.y,dir.x)*22
				var t2: Vector2=seg.b if view=="eye" else mid
				var eye:=Vector3(e2.x,game.wv.geo.ground_at(e2.x,e2.y)+(1.7 if view=="eye" else 14.0),e2.y)
				var target:=Vector3(t2.x,game.wv.geo.ground_at(t2.x,t2.y)+(1.2 if view=="eye" else 0.0),t2.y)
				game.cam.enter_free(eye-game.wv.coordinate_origin,(target-eye).normalized());game._set_cab_visuals(false);game.hud.hide()
				await settle(code)
				if DisplayServer.get_name()!="headless":
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(folder+"/"+tag+"-"+code.to_lower()+"-%d-%s-%s.png"%[n,seg.kind,view])
		print("ROAD_VIEWS ",tag," ",code," ",n)
	quit()
