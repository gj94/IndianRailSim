extends SceneTree
## Native stop/start sound check: rides K1 from a recorded state through a
## station stop and logs the brake-release events with speed, plus the TrainBrakeAir
## bus peak. (Clanks, brake-apply air and grind were removed on 2 December 2026.)
## Usage (windowed): <godot> --path . --script res://tools/check_stopping_audio.gd -- [--seconds=420] [--view=cab] [--scale=8 fast-forward]
##   [--snapshot=res://data/timetables/round_the_clock/times/T041400.bin]
const Snapshot:=preload("res://sim/world_snapshot.gd")
var source:="res://data/timetables/round_the_clock/times/T041400.bin"
var duration:=420.0
var view_mode:="passenger"
var scale:=1
func _initialize() -> void:call_deferred("run")
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--snapshot="):source=arg.trim_prefix("--snapshot=")
		elif arg.begins_with("--seconds="):duration=float(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--view="):view_mode=arg.trim_prefix("--view=")
		elif arg.begins_with("--scale="):scale=int(arg.trim_prefix("--scale="))
	var file:=FileAccess.open_compressed(source,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var restored:=Snapshot.restore(file.get_var());file.close()
	if not restored.ok:printerr(restored.reason);quit(1);return
	var w: RailWorld=restored.world
	set_meta("benchmark",true)
	set_meta("prepared_start",{world=w,service="K1",mode="ride",timetable_id="round_the_clock",passenger_start=view_mode!="cab"})
	root.size=Vector2i(1280,720);Engine.max_fps=60
	change_scene_to_file("res://game/main.tscn")
	for i in 5:await process_frame
	var game=current_scene
	var began:=Time.get_ticks_msec()
	while game.wv.loading and Time.get_ticks_msec()-began<150000:await process_frame
	game.audio_options.reference=false;game.audio_options.apply()
	if view_mode=="cab":game.cam.set_mode(1)
	game.hud.show_modal("");game._set_paused(false)
	if scale>1:game._set_time_scale(scale);game.hud.show_modal("")
	var node=null
	for n in game.find_children("StoppingAudio","Node3D",true,false):
		if n.view.train.id=="K1":node=n
	if node==null:printerr("No StoppingAudio on K1");quit(1);return
	print("STOP_CHECK couplings=",node.couplings.size(),"")
	var last: Dictionary=node.events.duplicate()
	var start_clock:=w.clock_seconds();began=Time.get_ticks_msec()
	var peaks:={}
	var report:=[]
	while w.clock_seconds()-start_clock<duration and Time.get_ticks_msec()-began<900000:
		await process_frame
		for bus in ["TrainBrakeAir"]:
			var index:=AudioServer.get_bus_index(bus)
			if index>=0:peaks[bus]=maxf(peaks.get(bus,-200.0),maxf(AudioServer.get_bus_peak_volume_left_db(index,0),AudioServer.get_bus_peak_volume_right_db(index,0)))
		for key in node.events:
			if node.events[key]>last[key]:
				var row:={clock=w.clock_text(),event=key,speed_kmh=snappedf(absf(node.view.train.speed)*3.6,.1),controller=snappedf(node.view.train.controller,.01),queued=node.queue.size()}
				report.append(row);print("STOP_EVENT ",JSON.stringify(row))
		last=node.events.duplicate()
		if int(w.clock_seconds())%30==0 and Engine.get_process_frames()%60==0:
			print("STOP_PEAKS ",w.clock_text()," ",JSON.stringify(peaks));peaks.clear()
	print("STOP_END events=",JSON.stringify(node.events))
	quit(0)
