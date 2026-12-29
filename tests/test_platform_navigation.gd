extends RefCounted
const Surface:=preload("res://game/platform_navigation.gd")
const EngineSound:=preload("res://game/engine_audio.gd")

func test_only_passenger_platforms_provide_walking_surface():
	var w:=preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	return Surface.new(w,"KUMM_P1").edge.is_empty() and Surface.new(w,"KUMM_P2").edge.is_empty() and Surface.new(w,"KUMM_P3").edge=="KUMM_P3"

func test_platform_sweeps_stop_at_edges_and_obstacles():
	var w:=preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	var nav=Surface.new(w,"ERS_P1")
	var landing: Dictionary=nav.landing((nav.start+nav.end)*.5)
	if landing.is_empty():return "No accessible mid-platform landing"
	for delta in [Vector2(1000,0),Vector2(-1000,0),Vector2(0,100),Vector2(0,-100)]:
		if not nav.allowed(nav.move(landing.point,delta)):return "Movement left the platform"
	for obstacle in nav.obstacles:
		if nav.allowed(obstacle.get_center()):return "Platform furnishing is permeable"
	return true

func test_obstacles_looked_up_by_place_are_the_same_obstacles():
	var w:=preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	var rng:=RandomNumberGenerator.new();rng.seed=7
	for road in ["ERS_P1","ERS_P3","KUMM_P3","TVC_P1"]:
		var nav=Surface.new(w,road)
		if nav.edge.is_empty():continue
		# One more is seen as soon as it is there.
		nav.obstacles.append(Rect2(nav.start+31.3,2.4,6.1,.9))
		for i in 6000:
			var p:=Vector2(rng.randf_range(nav.start-1,nav.end+1),rng.randf_range(1.9,2.3+nav.width))
			if i<nav.obstacles.size()*2:p=nav.obstacles[i/2].position if i%2==0 else nav.obstacles[i/2].end
			var plain: bool=p.x>=nav.start+Surface.RADIUS and p.x<=nav.end-Surface.RADIUS and p.y>=2.02+Surface.RADIUS and p.y<=2.02+nav.width-Surface.RADIUS+nav.behind(p.x) and not nav.obstacles.any(func(r):return r.has_point(p))
			if nav.allowed(p)!=plain:return "%s: another answer at %s" % [road,p]
	return true

func test_all_detailed_models_have_bilateral_source_doors():
	var doors: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))
	if doors.size()!=44:return "Expected all 44 detailed masters"
	for model in doors:
		var row: Dictionary=doors[model]
		# One entrance a side is enough: the Vistadome, and a single-cab diesel.
		if row.doors.size()<(2 if model.begins_with("ir_") else 4) or row.source_sha256.length()!=64:return "Missing model door provenance: "+model
		if not row.doors.any(func(d):return d.point[0]<-1.5) or not row.doors.any(func(d):return d.point[0]>1.5):return "Missing one side: "+model
	return true

func test_tea_kiosk_collision_covers_its_full_authored_body():
	var w:=preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	# Drawn only where the platform is 4.4 m wide (geographic_railway_chunk.gd), and only there in
	# the way: elsewhere it closed the platform from edge to edge with nothing to be seen.
	var wide:=0;var narrow:=0
	for station in w.stations:
		if station.get("through_halt",false):continue
		for road: String in station.platform_tracks:
			var nominal: float=station.platform_details[road].platform_width
			if nominal<3 or (nominal>=4.4 and wide>3) or (nominal<4.4 and narrow>3):continue
			var nav=Surface.new(w,road)
			if nav.edge.is_empty():continue
			var middle: float=preload("res://game/station_furniture.gd").middle_of(w.graph.edges[road])
			var centre:=Vector2(middle-110,2.02+nominal*.6)
			# The source body is 3.7 m wide and 2.4 m deep, not a small post.
			var kiosk: Array=nav.obstacles.filter(func(r):return r.has_point(centre+Vector2(1.1,1.6)) and r.has_point(centre+Vector2(-.9,-1.6)))
			if nominal>=4.4:
				wide+=1
				if kiosk.is_empty():return "%s: one walks through the kiosk" % road
			else:
				narrow+=1
				if not kiosk.is_empty():return "%s: a kiosk nobody sees is in the way" % road
	return narrow>0

func test_stationary_brake_does_not_make_traction_whine():
	var state:=EngineSound.parameters(0,-1,50)
	return state.level.x>0 and state.level.y==0 and state.level.z==0

func test_engine_pitch_follows_speed_and_level_follows_load():
	var slow:=EngineSound.parameters(5,1,50)
	var fast:=EngineSound.parameters(25,1,50)
	var coast:=EngineSound.parameters(25,0,50)
	return fast.pitch>slow.pitch and fast.level.y>coast.level.y*3 and slow.level.z>fast.level.z
