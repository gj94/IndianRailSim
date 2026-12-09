extends SceneTree
## Screenshots of seated and boarding passengers for judging figure quality.
## Usage: <godot> --path . --script res://tools/capture_passengers.gd -- --output=res://.local/pax --car=1 [--gpu] [--no-people]
var game
var coach:=1
var output:="res://.local/pax"
var gpu:=false
var people:=true
const Pax:=preload("res://sim/passenger_service.gd")
func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--car="):coach=int(arg.trim_prefix("--car="))
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
		if arg=="--gpu":gpu=true
		# The same views with nobody drawn: the difference is what the people cost.
		if arg=="--no-people":people=false
	set_meta("route","kerala_coast");set_meta("traffic_seed",0);call_deferred("run")
func shot(name: String, eye: Vector3, target: Vector3, car: int, fov:=70.0) -> void:
	var pose: Transform3D=game.tv.cars[car].global_transform
	game.cam.fov=fov
	game.cam.global_transform=Transform3D(Basis.looking_at((pose*target-pose*eye).normalized()),pose*eye)
	for i in 40:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+"-"+name+".png")
	print("PAX_SHOT ",name," visible=",game.passenger_crowd.visible_count)
	if gpu and not name.begins_with("stride"):await measure(name)
## Renders 120 frames where the picture was taken and prints what they cost (as tools/look.gd --gpu).
func measure(label: String) -> void:
	var rid:=root.get_viewport_rid()
	var g:=[];var calls:=0;var prims:=0
	for i in 140:
		await RenderingServer.frame_post_draw
		if i<20:continue
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		calls=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	g.sort()
	print("PAXGPU %s  gpu %.2f / p95 %.2f ms  draws %d  primitives %d  texture %.0f MB  buffers %.0f MB" % [label,g[g.size()/2],g[int(g.size()*.95)],calls,prims,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.0,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)/1048576.0])
func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output).get_base_dir())
	if not people:preload("res://game/platform_crowd_view.gd").enabled=false
	game=load("res://game/main.tscn").instantiate();root.add_child(game);current_scene=game;game.paused=true
	if gpu:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var start:=Time.get_ticks_msec()
	while game.wv.loading and Time.get_ticks_msec()-start<120000:await process_frame
	game.cam.set_process(false)
	if not people:game.passenger_crowd.visible=false
	var t: Train=game.train;Pax.update(game.world,t,0)
	if t.passengers.phase=="riding":Pax._begin(t,0,t.timetable.stops.size(),Pax.platform_at(game.world,t.path[0].edge))
	Pax.update(game.world,t,11);game.world.time+=11
	var car:=coach;var side: int=t.passengers.side*t.path[0].dir*int(game.tv._direction(car))
	var portal=game.tv.passenger_portals[car]
	var door_z: float=portal.positions[portal.indices(side)[0]].point[1]
	await shot("boarding",Vector3(side*4.5,2.5,door_z+3.5),Vector3(side*1.4,1.9,door_z),car)
	# The same door a quarter of a second apart: knees, feet and cloth through a stride.
	for k in 4:
		Pax.update(game.world,t,.25);game.world.time+=.25
		await shot("stride%d" % k,Vector3(side*5.2,1.9,door_z+1.2),Vector3(side*2.6,1.75,door_z),car,42.0)
	Pax.update(game.world,t,150);game.world.time+=150
	for seat in t.passengers.cars[car].seats.size():
		if t.passengers.cars[car].seats[seat]<0:t.passengers.cars[car].seats[seat]=1
	game.tv.passenger_on=true;game.tv.passenger_coach=car;game.tv._apply_glass();game.cam.mode=2
	await shot("seated",Vector3(0,2.7,6),Vector3(0,2.3,-5),car)
	# Close look across a bay, about where a seated passenger sees a neighbour.
	var seats: Array=game.tv.specs[car].passengers
	var s: Dictionary=seats[mini(12,seats.size()-1)]
	var p:=Vector3(s.position[0],s.position[1],s.position[2]);var f:=Vector3(s.forward[0],0,s.forward[2]).normalized()
	await shot("closeup",p+f*1.5+Vector3(0,1.25,0),p+Vector3(0,1.0,0),car,55.0)
	await shot("side",p+f*.7+Vector3(1.2,1.3,0),p+Vector3(0,.9,0),car,60.0)
	quit()
