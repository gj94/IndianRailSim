extends SceneTree
## Load a saved journey (its camera view included) and capture the same frame
## with each screen-wide lighting effect switched off in turn, to find which
## one draws light where there is none. Never writes saves.
## Usage (windowed): <godot> --path . --script res://tools/capture_save_lighting.gd -- --dir=res://.local/save-backup --slot=auto3 [--output=res://.local/lighting/save]
const Snapshot := preload("res://sim/world_snapshot.gd")
const Store := preload("res://persistence/save_store.gd")
var game
var output := "res://.local/lighting/save"

func _initialize() -> void:
	var dir := "res://.local/save-backup"; var slot := "auto3"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):dir=arg.trim_prefix("--dir=")
		if arg.begins_with("--slot="):slot=arg.trim_prefix("--slot=")
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	var read: Dictionary=Store.new(dir).read_slot(slot)
	if not read.ok:printerr("SAVE_READ ",read.reason);quit(1);return
	var result: Dictionary=Snapshot.restore(read.data.checkpoint)
	if not result.ok:printerr("SAVE_RESTORE ",result.reason);quit(1);return
	set_meta("resume_session",result)
	call_deferred("run")

func settle() -> void:
	for i in 8:await process_frame
	var began:=Time.get_ticks_msec()
	while game.wv.loading or game.wv.has_pending_work() or not game.traffic_presentation.builds.pending.is_empty():
		await process_frame
		if Time.get_ticks_msec()-began>180000:return
	for i in 40:await process_frame

func shot(label: String) -> void:
	for i in 20:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+"/"+label+".png")
	print("SAVE_SHOT ",label)

func run() -> void:
	Engine.max_fps=30;root.size=Vector2i(1920,1080)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene
	game.journey_tools.autosaves=false
	game.save_load.store.directory="res://.local/save-lighting"
	game.journey_tools.save_directory="res://.local/save-lighting/recovery"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	await settle()
	game._set_paused(true);game.hud.show_modal("");game.hud.hide()
	await settle()
	var env: Environment=game.wv.day_night.environment
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hour="):
			game.world.time=float(arg.trim_prefix("--hour="))*3600-game.world.clock_start
			game.wv.update_environment(true);await settle()
	await shot("0-baseline")
	if "--baseline-only" in OS.get_cmdline_user_args():
		# Also a few hours either side, for a quick lighting review of this view.
		var hours:=[19.0,23.0,5.6]
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--hours="):hours=Array(arg.trim_prefix("--hours=").split(",")).map(func(h):return float(h))
		for hour in hours:
			game.world.time=hour*3600-game.world.clock_start
			game.wv.update_environment(true)
			await settle()
			await shot("h%02d" % int(hour*10))
		print("SAVE_LIGHTING_DONE");quit();return
	var cases:=[["1-no-volfog","volumetric_fog_enabled"],["2-no-ssil","ssil_enabled"],["3-no-sdfgi","sdfgi_enabled"],["4-no-ssao","ssao_enabled"],["5-no-glow","glow_enabled"],["6-no-fog","fog_enabled"]]
	cases.append_array([["9-glow-threshold-6","glow_hdr_threshold",6.0]])
	for c in cases:
		var before=env.get(c[1])
		env.set(c[1],c[2] if c.size()>2 else false)
		await shot(c[0])
		env.set(c[1],before)
	var dn=game.wv.day_night
	var spec: float=dn.moon.light_specular
	dn.moon.light_specular=0.0
	await shot("11-moon-no-specular")
	dn.moon.light_specular=spec
	env.sdfgi_read_sky_light=false
	await shot("12-sdfgi-no-sky")
	env.sdfgi_read_sky_light=true
	var amb: float=env.ambient_light_energy
	print("MOON energy=",dn.moon.light_energy," specular=",spec," ambient=",amb," sky_contrib=",env.ambient_light_sky_contribution)
	print("SAVE_LIGHTING_DONE")
	quit()
