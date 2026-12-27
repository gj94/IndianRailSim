extends SceneTree
## Records what the player hears in the real game, started by the development launcher
## (docs/dev-launcher.md): the master bus and the train sound's layer buses to WAVs, and what
## the player's train did ten times a second to JSON. For sound work with nobody at the PC.
##   Godot --path . --audio-driver Dummy --fixed-fps 30 --write-movie <scratch>/m.avi --resolution 480x270
##     --script res://tools/record_dev_sound.gd -- --dev-service=K1 --dev-time=07:33 --dev-view=passenger:middle
##     --dev-shot=<scratch>/shot.png --dev-shot-after=<s> --record=<file.wav> [--record-seconds=60]
## With --write-movie the sound is mixed frame by frame in step with the railway (Movie Maker
## mode), so the recording has the game's own timing; without a sound device nothing plays
## aloud. --dev-shot holds the railway until the scenery has loaded and ends the run; the
## recording starts when the railway moves and stops --record-seconds of railway time later
## (set --dev-shot-after well over it: it counts the PC clock's seconds, and the railway runs
## slower than that while every frame is rendered and mixed).
## Point APPDATA at a scratch folder: the game writes its user files.
var out := ""
var seconds := 60.0
var game = null
var taps := {}
var pcm := {}
var rows := []
var recording := false
var elapsed := 0.0
var last_clock := -1.0
var moving := 0
var next_row := 0.0
var start_clock := 0.0
var saved := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--record="): out = a.trim_prefix("--record=")
		if a.begins_with("--record-seconds="): seconds = a.trim_prefix("--record-seconds=").to_float()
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
	var clock: float = w.clock_seconds()
	if not recording:
		# The railway moving: the dev launcher's hold (or its pause) is over.
		moving = moving + 1 if last_clock >= 0.0 and clock > last_clock else 0
		last_clock = clock
		if moving >= 3: _start()
		return false
	for key in taps: pcm[key].append_array(taps[key].get_buffer(taps[key].get_frames_available()))
	elapsed = clock - start_clock
	if elapsed >= next_row:
		next_row += .1
		var t = game.train
		var row := {t = snappedf(elapsed, .01), clock = snappedf(clock, .1), kmh = snappedf(t.speed * 3.6, .01), controller = snappedf(t.controller, .01), service = t.id}
		var sound = game.train_audio.get(t.id)
		if sound != null:
			for node in sound.companions:
				if is_instance_valid(node) and "squeal_level" in node: row.squeal = snappedf(node.squeal_level, .001); row.knocks = node.events.clank
		# Bridges, crossings and what stands beside the line (game/structure_audio.gd).
		var decks = game.get("structure_audio")
		if decks != null:
			row.decks = Array(decks.levels).map(func(v): return snappedf(v.length(), .001))
			row.reflect = snappedf(float(game.audio_space.get("reflect", 0.0)), .01)
			row.strikes = decks.strikes; row.decks_ms = snappedf(decks.last_process_ms, .001)
			var loc: Dictionary = game.train_motions[t.id].locate(0)
			var e: Dictionary = game.world.graph.edges[loc.edge]
			row.edge = loc.edge
			if e.has("chainage_start"): row.km = snappedf(lerpf(e.chainage_start, e.chainage_end, loc.s / e.length) * .001, .001)
		rows.append(row)
	if elapsed >= seconds: _save(); quit(0)
	return false

## The run ended another way (the dev launcher's picture): keep what was recorded.
func _finalize() -> void:
	if recording and not saved: _save()

func _start() -> void:
	recording = true
	start_clock = game.world.clock_seconds()
	var buses := ["Master", "RailImpacts", "RailRolling", "RailSqueal", "Traction", "TrainBrakeAir", "TrainWind", "TrainHorn"]
	for bus in buses:
		var index := AudioServer.get_bus_index(bus)
		if index < 0: continue
		var tap := AudioEffectCapture.new(); tap.buffer_length = 4.0
		AudioServer.add_bus_effect(index, tap)
		taps[bus] = tap; pcm[bus] = PackedVector2Array()
	# The player's own train's brake squeal and buffer buses (stopping_audio.gd), by name.
	for i in AudioServer.bus_count:
		var name := AudioServer.get_bus_name(i)
		if name.ends_with("-brakesqueal") or name.ends_with("-bufferclank") or name.ends_with("-structures"):
			var tap := AudioEffectCapture.new(); tap.buffer_length = 4.0
			AudioServer.add_bus_effect(i, tap)
			taps[name] = tap; pcm[name] = PackedVector2Array()
	print("RECORD started at %s on %s, %d buses" % [game.world.clock_text(), game.train.id, taps.size()])

func _save() -> void:
	saved = true
	var rate := int(AudioServer.get_mix_rate())
	var base := ProjectSettings.globalize_path(out).get_basename()
	# Per-train buses summed by kind: the brake squeal and buffer knocks of every train.
	var sums := {}
	for key in pcm:
		var name: String = "master" if key == "Master" else (str(key).get_slice("-", 1) if str(key).begins_with("Journey") else str(key).to_lower())
		if not sums.has(name): sums[name] = pcm[key].duplicate()
		else:
			var into: PackedVector2Array = sums[name]
			for i in mini(into.size(), pcm[key].size()): into[i] += pcm[key][i]
	for name in sums:
		var path: String = base + ("" if name == "master" else "-" + name) + ".wav"
		_write(path, sums[name], rate)
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify({args = OS.get_cmdline_user_args(), rate = rate, seconds = elapsed, buses = sums.keys(), timeline = rows}, " ")); f.close()
	print("RECORD wrote %s (%.1f s, %d buses)" % [base, sums.master.size() / float(rate) if sums.has("master") else 0.0, sums.size()])

func _write(path: String, frames: PackedVector2Array, rate: int) -> void:
	var data := PackedByteArray(); data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data.size()); f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16); f.store_16(1); f.store_16(2); f.store_32(rate); f.store_32(rate * 4); f.store_16(4); f.store_16(16)
	f.store_buffer("data".to_ascii_buffer()); f.store_32(data.size()); f.store_buffer(data); f.close()
