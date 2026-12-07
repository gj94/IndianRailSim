extends SceneTree
## The horn practice in the game itself (game/traffic_presentation.gd): rides a
## service from a prepared state with the AI driving and prints every blast the
## game sounded (HORNLOG), which trains were near enough to be heard, and what the
## polls cost on the main thread. Point APPDATA at a scratch folder first: the
## journey writes a recovery checkpoint.
##   <godot> --headless --path . --script res://tools/check_horn_practice.gd -- [--service=K1] [--seconds=300] [--snapshot=res://.../T028800.bin] [--manual]
## --manual: the player drives (automatic off); the own train must then sound nothing.
const Snapshot:=preload("res://sim/world_snapshot.gd")
var source:="res://data/timetables/round_the_clock/times/T028800.bin"
var duration:=300.0
var service:="K1"
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var manual:=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--snapshot="):source=arg.trim_prefix("--snapshot=")
		elif arg.begins_with("--seconds="):duration=float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--service="):service=arg.trim_prefix("--service=")
		elif arg=="--manual":manual=true
	var file:=FileAccess.open_compressed(source,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var restored:=Snapshot.restore(file.get_var());file.close()
	if not restored.ok:printerr(restored.reason);quit(1);return
	var w: RailWorld=restored.world
	set_meta("benchmark",true)
	set_meta("prepared_start",{world=w,service=service,mode="ride",timetable_id="round_the_clock",passenger_start=false})
	root.size=Vector2i(1280,720);Engine.max_fps=60
	change_scene_to_file("res://game/main.tscn")
	for i in 5:await process_frame
	var game=current_scene
	var began:=Time.get_ticks_msec()
	while game.wv.loading and Time.get_ticks_msec()-began<240000:await process_frame
	game.hud.show_modal("");game._set_paused(false)
	game.cam.set_mode(1)
	if manual:game.train.automatic=false
	var traffic=game.traffic_presentation
	traffic.horn_cost_us=0;traffic.horn_polls=0;traffic.horn_worst_us=0;traffic.horns.walk_worst_us=0
	var seen:=0
	var start_clock:=w.clock_seconds();began=Time.get_ticks_msec()
	var frames:=0
	while w.clock_seconds()-start_clock<duration and Time.get_ticks_msec()-began<duration*3000.0:
		await process_frame
		frames+=1
		if manual:game.train.automatic=false
		var log: Array=traffic.horn_log
		while seen<log.size():
			var row: Dictionary=log[seen];seen+=1
			var t: Train=w.trains[row.train]
			print("HORNLOG ",row.clock," ",row.train," own=",row.train==game.train.id," auto=",t.automatic," ",row.kind," ",row.place," ",snappedf(t.speed*3.6,.1),"km/h dist=",snappedf(traffic.distance_to(row.train),1))
		if log.size()>=32:
			# The log keeps the last 32: carry on from its end.
			traffic.horn_log=[];seen=0
		if frames%600==0:
			var heard: int=traffic._heard.values().filter(func(v):return v).size()
			print("HORNSTAT ",w.clock_text()," audio_trains=",game.train_audio.size()," heard=",heard," polls=",traffic.horn_polls," mean_us=",traffic.horn_cost_us/maxi(1,traffic.horn_polls)," worst_us=",traffic.horn_worst_us)
	var heard: int=traffic._heard.values().filter(func(v):return v).size()
	print("HORNEND frames=",frames," polls=",traffic.horn_polls," mean_us=",traffic.horn_cost_us/maxi(1,traffic.horn_polls)," worst_us=",traffic.horn_worst_us," horn_calls=",traffic.horn_calls," horn_call_worst_us=",traffic.horn_call_worst_us," walk_worst_us=",traffic.horns.walk_worst_us," horn_call_us=",traffic.horn_call_us," per_frame_us=",traffic.horn_cost_us/maxi(1,frames)," audio_trains=",game.train_audio.size()," heard=",heard)
	quit(0)
