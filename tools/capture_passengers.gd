extends SceneTree
## Screenshots of seated and boarding passengers for judging figure quality.
## Usage: <godot> --path . --script res://tools/capture_passengers.gd -- --output=res://.local/pax --car=1
var game
var coach:=1
var output:="res://.local/pax"
const Pax:=preload("res://sim/passenger_service.gd")
func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--car="):coach=int(arg.trim_prefix("--car="))
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	set_meta("route","kerala_coast");set_meta("traffic_seed",0);call_deferred("run")
func shot(name: String, eye: Vector3, target: Vector3, car: int, fov:=70.0) -> void:
	var pose: Transform3D=game.tv.cars[car].global_transform
	game.cam.fov=fov
	game.cam.global_transform=Transform3D(Basis.looking_at((pose*target-pose*eye).normalized()),pose*eye)
	for i in 40:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+"-"+name+".png")
	print("PAX_SHOT ",name," visible=",game.passenger_crowd.visible_count)
func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output).get_base_dir())
	game=load("res://game/main.tscn").instantiate();root.add_child(game);current_scene=game;game.paused=true
	var start:=Time.get_ticks_msec()
	while game.wv.loading and Time.get_ticks_msec()-start<120000:await process_frame
	game.cam.set_process(false)
	var t: Train=game.train;Pax.update(game.world,t,0)
	if t.passengers.phase=="riding":Pax._begin(t,0,t.timetable.stops.size(),Pax.platform_at(game.world,t.path[0].edge))
	Pax.update(game.world,t,11);game.world.time+=11
	var car:=coach;var side: int=t.passengers.side*t.path[0].dir*int(game.tv._direction(car))
	var portal=game.tv.passenger_portals[car]
	var door_z: float=portal.positions[portal.indices(side)[0]].point[1]
	await shot("boarding",Vector3(side*4.5,2.5,door_z+3.5),Vector3(side*1.4,1.9,door_z),car)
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
