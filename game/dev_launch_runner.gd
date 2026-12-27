extends Node
## The journey's end of the development launcher (game/dev_launch.gd, docs/dev-launcher.md):
## main.gd adds it when the launcher started the journey. A frame after the journey is
## built (the train's models then stand where they are drawn) it applies the view, who
## drives, the speed and the HUD; then, when asked, it waits for the scenery and saves the
## game's own picture.
const Launch := preload("res://game/dev_launch.gd")
const Coaches := preload("res://game/coach_directory.gd")
const OutsideCamera := preload("res://game/controller_camera.gd")
var game
var request := {}
var _frames := 0
var _ready_at := -1
var _began := 0
var _shooting := false

func _ready() -> void:
	name = "DevLaunch"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_began = Time.get_ticks_msec()
	# A picture is taken whether the window is in front or not.
	if not str(request.get("shot", "")).is_empty(): game.benchmarking = true

func _process(_delta: float) -> void:
	_frames += 1
	if _frames == 2:
		_apply()
		# For a picture the railway waits, without the pause menu, until everything around
		# has loaded: the picture then shows the railway `shot_after` seconds on from the start.
		if _shot(): game._set_paused(true)
		else: set_process(false) # nothing more to do each frame
	if _frames < 2 or not _shot() or _shooting: return
	var now := Time.get_ticks_msec()
	if _ready_at < 0:
		var waiting: bool = game.wv.loading or (game.wv.has_method("has_pending_work") and game.wv.has_pending_work()) or not game.traffic_presentation.builds.pending.is_empty()
		if waiting and now - _began < 240000: return
		if waiting: Launch.report("the scenery was still loading after 240 s; taking the picture anyway", true)
		_ready_at = now
		Launch.report("ready after %.1f s" % ((now - _began) * .001))
		if not request.paused: game._set_paused(false)
		return
	if now - _ready_at < float(request.shot_after) * 1000.0: return
	# The ground water map for this place and clock (game/weather_ground.gd), a minute at most.
	if not preload("res://game/weather_ground.gd").map_ready:
		if now - _ready_at < float(request.shot_after) * 1000.0 + 60000.0: return
		Launch.report("the ground water map was not ready after 60 s; taking the picture anyway", true)
	_shooting = true
	_shoot()

func _shoot() -> void:
	await RenderingServer.frame_post_draw
	if preload("res://game/render_thread.gd").separate(): await get_tree().process_frame # back on the main thread (thread audit, 10 Dec 2026)
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(str(request.shot))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error := image.save_png(path)
	if error == OK: Launch.report("picture saved: %s (%s, %s)" % [path, game.world.clock_text(), game.train.id])
	else: Launch.report("could not save the picture to %s: %s" % [path, error_string(error)], true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--note-resources="): preload("res://game/read_ahead.gd").note(arg.trim_prefix("--note-resources="))
		if arg.begins_with("--note-pipelines="): preload("res://game/pipelines_ahead.gd").note(get_tree().root, arg.trim_prefix("--note-pipelines="))
	get_tree().quit(0 if error == OK else 1)

func _shot() -> bool:
	return not str(request.get("shot", "")).is_empty()

## Something asked for that this train cannot give, and what was done instead: a toast and
## a "DEVLAUNCH note:" line.
func _note(text: String) -> void:
	print("DEVLAUNCH note: ", text)
	push_warning("Developer start: " + text)
	game.hud.toast("Developer start: " + text, true)

func _apply() -> void:
	var view: Dictionary = request.get("view", {kind = ""}).duplicate()
	var kind := str(view.get("kind", ""))
	var saved: bool = not str(request.get("save", "")).is_empty()
	var train: Train = game.train
	if kind.is_empty() and not saved: kind = "cab"
	match kind:
		"cab":
			if request.driver == "drive": game._enter_cab()
			else: game._pilot_camera()
		"headout":
			game._pilot_camera()
			game._head_out_camera(int(view.side), false)
			# Turned outwards and round, to look back past the train's side (as the benchmark's arrival).
			if view.back: game.cam._look = Vector2(-float(view.side) * 3.0, 0.0)
		"passenger":
			if not game._has_passengers(): _note("%s has no passenger coaches to ride in; the cab instead" % train.id); game._pilot_camera()
			else: game._passenger_preset(["first", "middle", "last"].find(str(view.which)))
		"seat": _seat(view)
		"platform", "track":
			# Prepared starts were placed by main.gd ("station" / "track"); a save is placed here.
			if saved and request.has("spot"):
				if kind == "platform": game._prepared_platform(request.spot)
				else: game._trackside(request.spot)
		"free", "tied":
			var place := _free_place()
			if kind == "free":
				game._trackside(place, false) # the free camera over this train, still tied to it
			else:
				game.cam.global_transform = Transform3D(Basis.looking_at(place.forward, Vector3.UP), place.eye - _origin())
				game._attached_camera()
		"outside":
			# The controller's outside cameras: chase, far chase, rear.
			OutsideCamera.select(game, {close = "follow_close", far = "follow_far", tail = "follow_tail"}.get(str(view.get("preset", "close")), "follow_close"))
		"desk":
			OutsideCamera.select(game, "follow_far")
			game._restore_ui()
			game.dispatcher.set_open(true)
			game.dispatcher.inspect_train(train.id, true)
	# Who drives. A start for a service or a time is the AI's unless --dev-drive; a save
	# keeps its own driver unless one is asked for.
	var seated: bool = game._passenger_seated()
	if not game.player_tied:
		# On foot on a platform or beside the track: on no train, every train the AI's.
		if request.driver == "drive": _note("on foot you drive no train; take one from Dispatch")
	elif request.driver == "drive" and not seated:
		train.automatic = false
		game.world.dispatcher().manual_service = train.id
	elif request.driver == "ai" or (not saved and request.driver != "drive"):
		train.automatic = true
		# As a passenger ride or Explore by time starts: the railway as the AI ran it.
		if not saved and game.world.dispatcher().manual_service == train.id: game.world.dispatcher().manual_service = ""
	if int(request.speed) > 0: game._set_time_scale(int(request.speed))
	if request.clean and not game.hud.clean_view: game._toggle_clean()
	if request.paused:
		game._set_paused(true)
		game.hud.show_modal("pause", game.labels_enabled)
	else:
		game.hud.show_modal("")
		game._set_paused(false)
	var said := "%s · %s · %s · %s" % [train.id if game.player_tied else "on foot", game.world.clock_text(), Launch.view_text(view) if not str(view.get("kind", "")).is_empty() else ("as saved" if saved else "cab"), ("AI driving" if train.automatic else "you drive") if game.player_tied else "on no train"]
	if int(request.speed) > 1: said += " · ×%d" % request.speed
	if request.get("chosen", false): said += " (the train was chosen for you)"
	Launch.report("started: " + said)
	game.hud.toast("DEVELOPER START · " + said)

func _origin() -> Vector3:
	return game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO

## Over the track ahead of the train's head, looking back down along it (world coordinates).
func _free_place() -> Dictionary:
	var t: Train = game.train
	var head: Dictionary = t.path[0]
	var at: Vector3 = game.world.graph.position(head.edge, t.head_s)
	var ahead: Vector3 = game.world.graph.tangent(head.edge, t.head_s, int(head.dir))
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > .001 else Vector3.FORWARD
	var eye := at + ahead * Launch.FREE_AHEAD + Vector3.UP * Launch.FREE_UP
	var target := at - ahead * Launch.FREE_LOOK_BACK
	return {eye = eye, forward = (target - eye).normalized(), station = ""}

## A seat by the seat map's numbers: the coach's number in its name, the seat's from 1.
func _seat(view: Dictionary) -> void:
	var train: Train = game.train
	if not game._has_passengers():
		_note("%s has no passenger coaches; the cab instead" % train.id); game._pilot_camera(); return
	var tv = game.tv
	var found := -1
	var numbers := []
	for index: int in tv.passenger_coaches():
		var number := Launch.coach_number(tv, index)
		numbers.append(number)
		if number == int(view.coach): found = index
	if found < 0:
		numbers.sort()
		_note("%s has no passenger coach %d: its coaches are %s; the first instead" % [train.id, view.coach, ", ".join(numbers.map(func(n): return str(n)))])
		found = tv.passenger_coaches()[0]
	var free: Array = Coaches.available(tv, train, found)
	var seats: int = tv.specs[found].passengers.size()
	var seat := int(view.seat) - 1
	if seat >= seats:
		_note("coach %d has %d seats, not %d" % [Launch.coach_number(tv, found), seats, view.seat]); seat = -1
	if free.is_empty():
		_note("every seat in coach %d is taken; standing in its aisle" % Launch.coach_number(tv, found))
		game._ui_action("aisle:%d" % found)
		view.coach = Launch.coach_number(tv, found); view.seat = 0
		return
	if seat < 0 or seat not in free:
		var wanted := maxi(seat, 0)
		var nearest: int = free[0]
		for s: int in free:
			if absi(s - wanted) < absi(nearest - wanted): nearest = s
		if seat >= 0: _note("seat %d of coach %d is taken; seat %d instead" % [seat + 1, Launch.coach_number(tv, found), nearest + 1])
		seat = nearest
	game._ui_action("sit:%d:%d" % [found, seat])
	# Where you sat, for the "started" line.
	view.coach = Launch.coach_number(tv, found)
	view.seat = seat + 1
