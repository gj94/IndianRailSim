extends SceneTree
## Records what the player hears of the inhabited world in the real game (docs/life-sound.md),
## started by the development launcher: the master bus, the train's layer buses, the station's
## announcements, the weather's night and rain, and the three life buses to WAVs; ten times a
## second what the train and game/life_sound.gd were doing to JSON. For sound work with nobody
## at the PC. As tools/record_dev_sound.gd:
##   Godot --path . --audio-driver Dummy --fixed-fps 30 --write-movie <scratch>/m.avi --resolution 480x270
##     --script res://tools/record_life_sound.gd -- --dev-service=K1 --dev-time=07:14
##     "--dev-view=platform:Ernakulam Junction:1" --dev-shot=<scratch>/shot.png --dev-shot-after=<s>
##     --record=<file.wav> [--record-seconds=60] [--trackside-ahead=<m>] [--life-mute]
## --trackside-ahead=<m> stands the free camera 3.5 m beside the track <m> ahead of the train.
## --life-mute mutes the three life levels: the same scene without them, to compare.
## Then: C:\TrainGameTTS\venv\Scripts\python.exe tools/life-sound/levels.py <file.wav>
## Point APPDATA at a scratch folder: the game writes its user files.
var out := ""
var seconds := 60.0
var trackside := -1.0
var mute := false
var game = null
var taps := {}
var pcm := {}
var rows := []
var recording := false
var elapsed := 0.0
var last_clock := -1.0
var moving := 0
var next_row := 0.0
var saved := false
var beside := false
var seen := -1.0
var ms_total := 0.0
var ms_worst := 0.0
var ms_frames := 0
var most := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--record="): out = a.trim_prefix("--record=")
		if a.begins_with("--record-seconds="): seconds = a.trim_prefix("--record-seconds=").to_float()
		if a.begins_with("--trackside-ahead="): trackside = a.trim_prefix("--trackside-ahead=").to_float()
		if a == "--life-mute": mute = true
	if out.is_empty():
		printerr("RECORD needs --record=<file.wav>"); quit(2); return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))

func _find_game() -> Node:
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if "train_audio" in node and "audio_options" in node and "world" in node: return node
		stack.append_array(node.get_children())
	return null

func _process(delta: float) -> bool:
	if game == null or not is_instance_valid(game):
		game = _find_game()
		return false
	var w = game.get("world")
	if w == null or game.get("train") == null: return false
	if mute:
		for key in ["life", "life_line", "life_coach"]: game.audio_options.muted[key] = true
	var clock: float = w.clock_seconds()
	if not recording:
		moving = moving + 1 if last_clock >= 0.0 and clock > last_clock else 0
		last_clock = clock
		if moving >= 3:
			if trackside > 0.0 and not beside: _stand_beside()
			_start()
		return false
	elapsed += delta
	for key in taps: pcm[key].append_array(taps[key].get_buffer(taps[key].get_frames_available()))
	var life = game.get_node_or_null("LifeSound")
	if life != null:
		ms_total += life.last_process_ms; ms_worst = maxf(ms_worst, life.last_process_ms); ms_frames += 1
	if elapsed >= next_row:
		next_row += .1
		var t = game.train
		var row := {t = snappedf(elapsed, .01), clock = snappedf(clock, .1), kmh = snappedf(t.speed * 3.6, .01), service = t.id}
		if life != null:
			var c: Dictionary = life.ctx
			row.station = str(c.station.get("code", "")); row.standing = (c.standing as Array).size(); row.arriving = c.arriving
			row.crossing = int(c.crossing.get("state", -1)) if not (c.crossing as Dictionary).is_empty() else -1
			row.coach = "" if (c.coach as Dictionary).is_empty() else ("open" if c.coach.open else "ac")
			row.shell = snappedf((c.shell as Vector2).x, .01); row.announcing = c.announcing
			row.gains = {}
			for key in life.gains: row.gains[key] = snappedf(float(life.gains[key]), .01)
			row.voices = life.most_voices; row.ms = snappedf(life.last_process_ms, .0001); most = maxi(most, int(life.most_voices))
			row.sellers = (c.sellers as Array).size(); row.has_sellers = c.has_sellers
			var now: Array = life.log
			var started := []
			for item: Dictionary in now:
				if float(item.at) > float(seen): started.append("%s:%s" % [item.kind, item.name])
			if not now.is_empty(): seen = float(now[-1].at)
			if not started.is_empty(): row.started = started
		rows.append(row)
	if elapsed >= seconds: _save(); quit(0)
	return false

func _finalize() -> void:
	if recording and not saved: _save()

func _stand_beside() -> void:
	beside = true
	var t = game.train
	var head: Dictionary = t.path[0]
	var g = game.world.graph
	var edge: String = head.edge
	var dir := 1 if int(head.dir) >= 0 else -1
	var s := float(t.head_s)
	var left := trackside
	for guard in 50:
		var room: float = (g.edges[edge].length - s) if dir > 0 else s
		if left <= room: s += dir * left; break
		left -= room
		var next: Dictionary = g.next(edge, dir)
		if next.is_empty(): s = g.exit_s(edge, dir); break
		edge = next.edge; dir = int(next.dir); s = g.entry_s(edge, dir)
	var at: Vector3 = g.position(edge, s)
	var along: Vector3 = g.tangent(edge, s, dir); along.y = 0.0; along = along.normalized()
	var right := along.cross(Vector3.UP)
	game._trackside({eye = at + right * 3.5 + Vector3.UP * 1.7, forward = (-along * 30.0 + Vector3.DOWN * 1.2 - right * 3.0).normalized()}, false)
	print("RECORD beside the track ahead of %s (edge %s at %.0f m)" % [t.id, edge, s])

func _start() -> void:
	recording = true
	var buses := ["Master", "RailImpacts", "RailRolling", "RailSqueal", "Traction", "TrainBrakeAir", "TrainWind", "TrainHorn",
		"StationPA", "WeatherNight", "WeatherRain", "LifeSound", "LifeOutside", "LifeInside"]
	for bus in buses:
		var index := AudioServer.get_bus_index(bus)
		if index < 0: continue
		var tap := AudioEffectCapture.new(); tap.buffer_length = 4.0
		AudioServer.add_bus_effect(index, tap)
		taps[bus] = tap; pcm[bus] = PackedVector2Array()
	print("RECORD started at %s on %s, %d buses" % [game.world.clock_text(), game.train.id, taps.size()])

func _save() -> void:
	saved = true
	var rate := int(AudioServer.get_mix_rate())
	var base := ProjectSettings.globalize_path(out).get_basename()
	# The train's layers summed: what the life sounds must stay under.
	var train := PackedVector2Array()
	for key in ["RailImpacts", "RailRolling", "RailSqueal", "Traction", "TrainBrakeAir", "TrainWind", "TrainHorn"]:
		if not pcm.has(key): continue
		if train.is_empty(): train = pcm[key].duplicate()
		else:
			for i in mini(train.size(), pcm[key].size()): train[i] += pcm[key][i]
		pcm.erase(key)
	pcm["Train"] = train
	for key in pcm:
		var name: String = "master" if key == "Master" else str(key).to_lower()
		_write(base + ("" if name == "master" else "-" + name) + ".wav", pcm[key], rate)
	var life = game.get_node_or_null("LifeSound") if is_instance_valid(game) else null
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify({args = OS.get_cmdline_user_args(), rate = rate, seconds = elapsed, buses = pcm.keys(),
		life_ms = {average = ms_total / maxi(1, ms_frames), worst = ms_worst, frames = ms_frames}, most_voices = most,
		timeline = rows}, " ")); f.close()
	print("RECORD wrote %s (%.1f s, %d buses); life sound %.4f ms a frame, worst %.3f ms" % [base, pcm.Master.size() / float(rate) if pcm.has("Master") else 0.0, pcm.size(), ms_total / maxi(1, ms_frames), ms_worst])

func _write(path: String, frames: PackedVector2Array, rate: int) -> void:
	var data := PackedByteArray(); data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data.size()); f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16); f.store_16(1); f.store_16(2); f.store_32(rate); f.store_32(rate * 4); f.store_16(4); f.store_16(16)
	f.store_buffer("data".to_ascii_buffer()); f.store_32(data.size()); f.store_buffer(data); f.close()
