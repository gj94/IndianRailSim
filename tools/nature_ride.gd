extends SceneTree
## One event of chaos mode met in a real journey (docs/chaos-nature.md), with nobody at the PC: starts the game by its
## development launcher, puts the event ahead of the player's own train, fast-forwards until it is near, then runs at the
## railway's own pace, saving the game's picture on the way in, on it and past it, and what sounded.
##   <godot> --path . --resolution 1600x900 --script res://tools/nature_ride.gd -- --dev-service=K1 --dev-time=07:33
##     --dev-view=cab|headout --put=chaos_flood [--ahead=2500] [--at=900,300,100,on,on20,past: metres before it, when on it, so many seconds later, +240 so long after the last picture, past it] [--ff=8] --out=<folder>
##     [--watch=<s>: from there on prints the program's memory every ten seconds, without an end by marks; --put=none: a journey as it is]
##     [--other: it is put on the other track, and passed]
##     [--prove=<m>: that near it pauses the game two seconds and fast-forwards three, and says what sounded in and after it]
##     [--record=<file.wav>] [--minutes=<of railway time at most, 45>] [--from=700]
## Point APPDATA at a scratch folder: the game writes its user files.
const Disruptions := preload("res://disruptions/control.gd")
var args := {}
var game = null
var made := {}
var marks: Array = []
var stage := 0                  # 0 the game comes up, 1 fast to it, 2 past it at the railway's pace
var _calm := 0
var _said := 0
var _tap: AudioEffectCapture
var _pcm := PackedVector2Array()
var _peaks := {}
var _worst := 0.0
var _began := 0.0
var _on_at := -1.0
var _pictured := INF
var _busy := false
var _there := Vector3.INF        # (the place itself)
var _sounds = null
var _last := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var parts := a.trim_prefix("--").split("=", true, 1); args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	marks = Array(str(args.get("at", "900,300,100,30,on,past")).split(","))
	DirAccess.make_dir_recursive_absolute(str(args.out))
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))

func _process(delta: float) -> bool:
	if stage > 3: return true
	if game == null or not is_instance_valid(game):
		var scene := current_scene
		if scene != null and "audio_options" in scene and "world" in scene: game = scene
		return false
	if game.get("world") == null or game.get("train") == null or game.get("wv") == null or game.get("_geographic_loading") == true: _calm = 0; return false
	_calm += 1
	if stage == 0:
		# (Put on while the loading screen is about to go or just gone: a few frames later is a journey in play.)
		if _calm < 20: return false
		_put(); return false
	if game.paused and _proof != 1: game._toggle_pause()      # (The game pauses when its window is no longer in front.)
	if args.has("watch") and _watching(): return false
	if str(args.put) == "none": game.time_scale = int(args.get("ff", "8")) if game.world.clock_seconds() < _began + float(args.get("fast", "0")) else 1; return false
	if made.is_empty(): return false
	var view = game.wv.chaos_view
	var row: Dictionary = {}
	for r in view.rows(): if r.number == made.number: row = r
	if row.is_empty():
		if game.world.clock_seconds() > _began + 5.0: _end("the event has gone")      # (It is seen from the next step of the railway on.)
		return false
	if _sounds != null and view.get("sounds") == null: _sounds.show_rows([row])
	if _there != Vector3.INF:
		var t: Train = game.train; if t.path.is_empty(): return false
		var on: Dictionary = t.path[0]
		var d: float = game.world.graph.position(on.edge, t.head_s).distance_to(_there)
		row = row.duplicate(); row.near = d      # (the row's own is of whichever train is nearest)
		row.on = d < 25.0 or _said > 0 if args.has("other") else row.on and d < 700.0
	_last = row
	var clock: float = game.world.clock_seconds()
	if clock - _began > float(args.get("minutes", "45")) * 60.0: _end("time is up, near %.0f, stage %s" % [row.near, row.stage]); return false
	if stage == 1:
		game.time_scale = int(args.get("ff", "8"))
		if (row.near < float(args.get("from", "1100")) and game.train.speed > .5) or row.on:
			stage = 2; game.time_scale = 1; print("RIDE near %.0f m, stage %s, %.0f km/h" % [row.near, row.stage, game.train.speed * 3.6])
			if args.has("record"): _tap.clear_buffer()
		return false
	if args.has("prove") and _proof < 5 and _prove(row, delta): return false
	if delta > _worst and _calm > 30: _worst = delta
	if args.has("record"): _pcm.append_array(_tap.get_buffer(_tap.get_frames_available()))
	for bus in ["LifeOutside", "TrainOutput", "TrainHorn", "Traction"]:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0: _peaks[bus] = maxf(_peaks.get(bus, -120.0), maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)))
	if marks.is_empty(): _end("all taken"); return false
	var mark: String = marks[0]
	if row.on and _on_at < 0.0: _on_at = clock
	var now: bool = (row.on if mark == "on" else _on_at >= 0.0 and clock > _on_at + float(mark.trim_prefix("on"))) if mark.begins_with("on") else (_said > 0 and not row.on if mark == "past" else row.near < float(mark))
	if mark.begins_with("+"): now = clock > _pictured + float(mark)      # (so long after the last one)
	if row.on: _said += 1
	if now and not _busy: marks.pop_front(); _picture(mark, row)
	return false

## Paused: every player held and nothing begun. Fast forward: the same, and no burst in the second after it.
var _proof := 0
var _t := 0.0
var _count := 0
func _prove(row: Dictionary, delta: float) -> bool:
	_t += delta
	var held := func() -> bool: return (_sounds._shots + _sounds._loops).all(func(p): return not p.player.playing or p.player.stream_paused)
	match _proof:
		0:
			if row.near > float(args.prove) or _sounds.heard.is_empty() and _t < 25.0: return false
			game._toggle_pause(); _proof = 1; _t = 0.0; _count = _sounds.heard.size()
		1:
			if _t < 2.0: return true
			print("PROVE paused 2 s: begun %d, all players held %s" % [_sounds.heard.size() - _count, held.call()])
			game._toggle_pause(); game.time_scale = 8; _proof = 2; _t = 0.0; _count = _sounds.heard.size()
		2:
			if _t < 3.0: return true
			print("PROVE fast forward 3 s: begun %d, all players held %s" % [_sounds.heard.size() - _count, held.call()])
			game.time_scale = 1; _proof = 3; _t = 0.0; _count = _sounds.heard.size()
		3:
			if _t < 1.0: return true
			print("PROVE the second after it: begun %d" % (_sounds.heard.size() - _count)); _proof = 5
	return true

## Every ten seconds of the PC's clock: what the engine holds.
var _next_look := 0
var _until := 0
func _watching() -> bool:
	var now := Time.get_ticks_msec()
	if _until == 0: _until = now + int(args.watch) * 1000; _next_look = now
	if now >= _next_look:
		_next_look += 10000
		print("MEMORY %3d s: static %.0f MB, video %.0f MB (textures %.0f, buffers %.0f), objects %d, resources %d, nodes %d, orphans %d, railway %.0f s, %.0f km/h, at %s, pace %d, paused %s, near %.0f" % [(now - _until) / 1000 + int(args.watch), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), game.world.clock_seconds(), game.train.speed * 3.6, game.train.path[0].edge if not game.train.path.is_empty() else "-", game.time_scale, game.paused, float(_last.get("near", INF))])
	if now > _until: _end("watched"); return true
	return false

func _put() -> void:
	_began = game.world.clock_seconds()
	if str(args.put) == "none": stage = 1; return
	var w: RailWorld = game.world
	var id: String = game.train.id
	var chosen := Disruptions.choose(w, {mode = "chaos", level = "full", seed = int(args.get("seed", "1")), service = id, empty = true})
	if w.disruptions.chaos == null: _end("no chaos: %s" % chosen); return
	w.disruptions.chaos.events.clear()
	var ahead := float(args.get("ahead", "2500"))
	made = _beside(w, str(args.put), ahead) if args.has("other") else w.disruptions.chaos.put(str(args.put), "", ahead)
	print("RIDE put %s: %s" % [args.put, made])
	if not made.ok: _end(made.reason); return
	_there = w.graph.position(made.place.edge, made.place.s)
	var view = game.wv.chaos_view
	var t := Time.get_ticks_usec(); view.prepare(); print("RIDE prepare %.0f ms" % ((Time.get_ticks_usec() - t) * .001))
	if view.get("sounds") == null:
		t = Time.get_ticks_usec(); _sounds = load("res://game/chaos/sounds.gd").new(); _sounds.game = game; _sounds.setup(view); view.add_child(_sounds); print("RIDE sounds %.0f ms" % ((Time.get_ticks_usec() - t) * .001))
	else: _sounds = view.sounds
	if args.has("record"):
		_tap = AudioEffectCapture.new(); _tap.buffer_length = 2.0; AudioServer.add_bus_effect(0, _tap)
	_began = w.clock_seconds(); stage = 1

## The same on the other track of the double line, which this train passes: its own waits at a station until a shut one is
## free, so a gang at work is mostly met this way.
func _beside(w: RailWorld, kind_id: String, ahead: float) -> Dictionary:
	var chaos = w.disruptions.chaos; var script = chaos.get_script()
	var kind = preload("res://disruptions/registry.gd").kind(kind_id); var tt = game.train.timetable
	var legs: Array = script.way(w, tt); var here: float = script.calls_on(legs, tt)[tt.index]
	var left: float = preload("res://disruptions/places.gd").metres_to(w, game.train, tt.stops[tt.index])
	if not tt.at_stop and is_finite(left): here -= left
	for leg: Dictionary in legs:
		if leg.at < here + ahead or leg.at > here + ahead + 30000.0 or not script.fits(w, kind, leg): continue
		var middle: Vector3 = w.graph.position(leg.edge, w.graph.edges[leg.edge].length * .5)
		for edge: String in w.graph.edges:
			if edge == leg.edge or w.graph.edges[edge].allowed_dir != -int(leg.dir): continue
			var s: float = w.graph.edges[edge].length * .5
			if w.graph.position(edge, s).distance_to(middle) > 100.0 + .3 * (w.graph.edges[edge].length + w.graph.edges[leg.edge].length): continue
			var other := leg.duplicate(); other.edge = edge; other.dir = -int(leg.dir); other.from = w.graph.entry_s(edge, other.dir); other.length = w.graph.edges[edge].length
			var rng := RandomNumberGenerator.new(); rng.seed = int(args.get("seed", "1"))
			var place: Dictionary = kind.site(w, other, rng, {weather = {}, most = script.CAP, train = game.train.id})
			if place.is_empty() or not kind.hinders(w, place).is_empty(): continue
			var event: Dictionary = chaos._event(kind_id, place); script._put_at(event, other, place)
			event.at = INF; event.part = chaos.events.size(); chaos.events.append(event); chaos._start(w, event)
			return {ok = true, reason = "", number = event.number, place = place, metres = leg.at - here}
	return {ok = false, reason = "nothing on the other track within 30 km"}

func _picture(mark: String, row: Dictionary) -> void:
	_busy = true; _pictured = game.world.clock_seconds()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s-%s.jpg" % [args.out, str(args.put).trim_prefix("chaos_"), mark], .9)
	print("RIDE %s: stage %s, near %.0f, on %s, %.0f km/h, water %s, done %s" % [mark, row.stage, row.near, row.on, game.train.speed * 3.6, row.get("water", "-"), row.get("done", "-")])
	_busy = false

func _end(why: String) -> void:
	if stage > 3: return
	stage = 4
	print("RIDE end: %s; last row %s" % [why, _last])
	if _sounds != null:
		var count := {}
		for h in _sounds.heard: count[h[0]] = count.get(h[0], 0) + 1
		print("RIDE sounds %s, loops %s" % [count, _sounds._loops.map(func(l): return l.kind)])
	print("RIDE peaks dBFS %s, worst frame %.0f ms (pictures included)" % [_peaks, _worst * 1000.0])
	if args.has("record") and not _pcm.is_empty():
		var data := PackedByteArray(); data.resize(_pcm.size() * 4)
		for i in _pcm.size(): data.encode_s16(i * 4, roundi(clampf(_pcm[i].x, -1, 1) * 32767)); data.encode_s16(i * 4 + 2, roundi(clampf(_pcm[i].y, -1, 1) * 32767))
		var wav := AudioStreamWAV.new(); wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.stereo = true; wav.mix_rate = int(AudioServer.get_mix_rate()); wav.data = data; wav.save_to_wav(str(args.record))
	quit()
