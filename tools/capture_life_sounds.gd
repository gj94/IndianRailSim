extends SceneTree
## Records the life sounds alone (game/life_sound.gd run by hand: no railway, no train) for a
## level table: the master bus to a WAV a scene. docs/life-sound.md, "Levels".
##   Godot --headless --audio-driver Dummy --path . --script res://tools/capture_life_sounds.gd
##     -- --out=<folder> [--only=<prefix>]
## Scenes: platform-train (a train standing 4 m away at nine in the morning), platform-empty,
## platform-night, platform-announcing, crossing-standing (15 m from shut gates), crossing-pass
## (riding past at 90 km/h, 6 m from the gate), coach-open, coach-open-running, coach-ac,
## coach-night, lineside-day and lineside-night (riding at 90 km/h), lineside-ac (the same from
## a sealed coach). Free-running: the mixer runs in real time with the Dummy driver.
## Then: C:\TrainGameTTS\venv\Scripts\python.exe tools/life-sound/levels.py <folder>/<scene>.wav
const Life := preload("res://game/life_sound.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const Gates := preload("res://game/level_crossing_view.gd")

var out := "res://.local/life/soundlife/capture"
var only := ""
var clips := []
var index := -1
var node: Node
var ear: Camera3D
var car: Node3D
var tap: AudioEffectCapture
var pcm := PackedVector2Array()
var elapsed := 0.0
var clip := {}
var rows := []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var station := {code = "TST", tamil = false, platforms = 4, sites = [Vector3(4, 3, 0), Vector3(4, 3, 60), Vector3(4, 3, -60)]}
	var train := [{id = "T1", at = Vector3(-4, -1.6, 10), axis = Vector3(0, 0, 1), across = Vector3(1, 0, 0), side = 1.0, distance = 4.0, hauled = true}]
	var gate := {point = Vector3(6, -1, 0), road = Vector3(1, 0, 0), state = Gates.STATE_CLOSED, traffic = 1.0}
	var sealed := Life.shell_of({inside = true, exposure = .04, model = "lhb_3a", position = Vector3.ZERO})
	var window := Life.shell_of({inside = true, exposure = .74, model = "icf_sl", position = Vector3.ZERO})
	clips = [
		{name = "platform-train", seconds = 40.0, hour = 9.0, station = station, standing = train},
		{name = "platform-empty", seconds = 20.0, hour = 9.0, station = station},
		{name = "platform-night", seconds = 30.0, hour = 2.0, station = station, standing = train},
		{name = "platform-announcing", seconds = 15.0, hour = 9.0, station = station, standing = train, announcing = true},
		{name = "crossing-standing", seconds = 30.0, hour = 10.0, crossing = gate, at = Vector3(-9, 0, 0)},
		{name = "crossing-pass", seconds = 14.0, hour = 10.0, crossing = gate, speed = 25.0, from = -175.0},
		{name = "coach-open", seconds = 30.0, hour = 11.0, coach = true, open = true},
		{name = "coach-open-running", seconds = 15.0, hour = 11.0, coach = true, open = true, coach_speed = 25.0},
		{name = "coach-ac", seconds = 15.0, hour = 11.0, coach = true, open = false},
		{name = "coach-night", seconds = 20.0, hour = 1.5, coach = true, open = true},
		{name = "lineside-day", seconds = 60.0, hour = 8.0, speed = 25.0, from = 0.0},
		{name = "lineside-night", seconds = 40.0, hour = 22.5, speed = 25.0, from = 0.0},
		{name = "lineside-ac", seconds = 40.0, hour = 8.0, speed = 25.0, from = 0.0, shell = sealed},
		{name = "lineside-window", seconds = 40.0, hour = 8.0, speed = 25.0, from = 0.0, shell = window},
	]
	if not only.is_empty(): clips = clips.filter(func(c): return str(c.name).begins_with(only))
	Prefs.new("user://capture_life_audio.cfg")
	ear = Camera3D.new(); root.add_child(ear); ear.make_current()
	car = Node3D.new(); root.add_child(car)
	tap = AudioEffectCapture.new(); tap.buffer_length = 2.0
	AudioServer.add_bus_effect(0, tap)

func _next() -> void:
	index += 1
	if node != null: node.queue_free(); node = null
	if index >= clips.size():
		quit(0); return
	clip = clips[index]
	node = Life.new(); node.manual = true; root.add_child(node)
	var c: Dictionary = node.ctx
	c.hour = float(clip.hour); c.tunnel = 0.0
	c.station = (clip.get("station", {}) as Dictionary).duplicate(true)
	c.standing = (clip.get("standing", []) as Array).duplicate(true)
	c.crossing = (clip.get("crossing", {}) as Dictionary).duplicate(true)
	c.announcing = bool(clip.get("announcing", false))
	c.shell = clip.get("shell", Vector2(1.0, 20000.0))
	if clip.has("coach"):
		c.coach = {car = car, local = Vector3(.9, 1.2, 2.0), open = bool(clip.open), speed = float(clip.get("coach_speed", 0.0))}
		c.tunnel = 1.0     # the coach alone
		for key in ["cough", "phone", "aisle"]: node._due[key] = 4.0 + 3.0 * node._due.keys().find(key) * .2
	if clip.has("station"): c.tunnel = 0.0
	if not clip.has("speed") and not clip.has("crossing") and not clip.has("station"): pass
	elif not clip.has("speed"): node._due.cell = 1.0e9
	ear.global_position = clip.get("at", Vector3.ZERO)
	c.ear = ear.global_position
	elapsed = 0.0; pcm = PackedVector2Array(); tap.clear_buffer(); rows = []
	print("CAPTURE ", clip.name)

func _process(delta: float) -> bool:
	if index < 0 or node == null or not is_instance_valid(node):
		_next(); return false
	elapsed += delta
	if clip.has("speed"):
		var speed: float = clip.speed
		ear.global_position = Vector3(0, 0, float(clip.from) + speed * elapsed)
		node.ctx.ear = ear.global_position
		node.ctx.velocity = Vector3(0, 0, speed)
	pcm.append_array(tap.get_buffer(tap.get_frames_available()))
	if elapsed >= float(clip.seconds):
		_save(); _next()
	return false

func _save() -> void:
	var rate := int(AudioServer.get_mix_rate())
	var base := ProjectSettings.globalize_path(out).path_join(str(clip.name))
	var data := PackedByteArray(); data.resize(pcm.size() * 4)
	for i in pcm.size():
		data.encode_s16(i * 4, clampi(roundi(pcm[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(pcm[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(base + ".wav", FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data.size()); f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16); f.store_16(1); f.store_16(2); f.store_32(rate); f.store_32(rate * 4); f.store_16(4); f.store_16(16)
	f.store_buffer("data".to_ascii_buffer()); f.store_32(data.size()); f.store_buffer(data); f.close()
	var started := []
	for item: Dictionary in node.log: started.append({t = snappedf(float(item.at), .1), started = ["%s:%s" % [item.kind, item.name]], kmh = 0.0})
	var j := FileAccess.open(base + ".json", FileAccess.WRITE)
	j.store_string(JSON.stringify({scene = clip.name, seconds = elapsed, most_voices = node.most_voices, gains = node.gains, timeline = started}, " ")); j.close()
