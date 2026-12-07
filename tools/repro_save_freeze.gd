extends SceneTree
## Resume a saved journey with the player's graphics settings and let it run,
## printing a breadcrumb every second. A watchdog thread reports a main-loop
## stall (the main thread stops beating) so a freeze is caught even when the
## game never returns. Never writes saves.
## Usage (windowed): <godot> --path . --script res://tools/repro_save_freeze.gd -- --dir=res://.local/freeze-r68/saves --slot=auto1 [--seconds=240]
const Snapshot := preload("res://sim/world_snapshot.gd")
const Store := preload("res://persistence/save_store.gd")
const Shift := preload("res://game/controller_camera_shift.gd")
const Camera := preload("res://game/controller_camera.gd")
const VIEWS := ["head_left","passenger","pilot","follow_close","head_right","head_left"]
var game
var seconds := 240.0
var beat := 0
var stage := "boot"
var _mutex := Mutex.new()
var _watch := Thread.new()
var _stop := false

func _initialize() -> void:
	var dir := "res://.local/freeze-r68/saves"; var slot := "auto1"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):dir=arg.trim_prefix("--dir=")
		if arg.begins_with("--slot="):slot=arg.trim_prefix("--slot=")
		if arg.begins_with("--seconds="):seconds=float(arg.trim_prefix("--seconds="))
	var read: Dictionary=Store.new(dir).read_slot(slot)
	if not read.ok:printerr("SAVE_READ ",read.reason);quit(1);return
	var result: Dictionary=Snapshot.restore(read.data.checkpoint)
	if not result.ok:printerr("SAVE_RESTORE ",result.reason);quit(1);return
	set_meta("resume_session",result)
	_watch.start(_watchdog)
	call_deferred("run")

func mark(value: String) -> void:
	_mutex.lock();stage=value;beat=Time.get_ticks_msec();_mutex.unlock()

func _watchdog() -> void:
	var reported:=0
	while true:
		OS.delay_msec(500)
		_mutex.lock();var last:=beat;var at:=stage;var stopping:=_stop;_mutex.unlock()
		if stopping:return
		var gap:=Time.get_ticks_msec()-last
		if last>0 and gap>3000 and gap/5000>reported:
			reported=gap/5000
			printerr("HANG main loop silent %d ms, last stage: %s" % [gap,at])

func run() -> void:
	mark("change_scene")
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene
	game.journey_tools.autosaves=false
	game.save_load.store.directory="res://.local/freeze-r68/scratch"
	game.journey_tools.save_directory="res://.local/freeze-r68/scratch/recovery"
	game.graphics_options.restore()
	while game.wv.loading:
		mark("loading");await process_frame
	for i in 30:
		mark("settle");await process_frame
	game._set_paused(false);game.hud.show_modal("")
	print("UNPAUSED clock ",game.world.clock_seconds())
	var began:=Time.get_ticks_msec()
	var next:=began
	while Time.get_ticks_msec()-began<seconds*1000:
		mark("frame")
		await process_frame
		var now:=Time.get_ticks_msec()
		if now>=next:
			next=now+1000
			var train=game.train
			var view=game.wv
			var row:={t=(now-began)/1000.0,fps=Engine.get_frames_per_second(),clock=game.world.clock_seconds(),
				edge=train.path[0].edge,s=snappedf(train.head_s,.1),kmh=snappedf(train.speed*3.6,.1),cam=game.cam.mode,
				origin=str(view.coordinate_origin),loading=view.loading,loaded=view.loaded.size(),pending=view.queue.size(),
				activating=view._activating.size()}
			print("BEAT ",JSON.stringify(row))
			if "--cycle" in OS.get_cmdline_user_args() and int(row.t)%25==0 and int(row.t)>0:
				var pick: String=VIEWS[(int(row.t)/25)%VIEWS.size()]
				mark("camera "+pick)
				if pick.begins_with("follow"):Camera.select(game,pick)
				else:Shift.select_inside(game,pick)
	print("REPRO_DONE no freeze in %d s" % seconds)
	_mutex.lock();_stop=true;_mutex.unlock()
	_watch.wait_to_finish()
	quit(0)
