extends SceneTree
## Records the weather sounds alone (game/weather_audio.gd in its hand-driven mode: no railway,
## no train) for a level table by place and rain, thunder by distance, and the wipers: the
## master bus and the six weather buses to WAVs. docs/weather-sounds.md, "Measured".
##   Godot --headless --audio-driver Dummy --path . --script res://tools/capture_weather_sounds.gd
##     -- --out=<folder> [--seconds=8] [--only=<prefix>]
## Clips (each --seconds long unless said):
##   <place>-<level>          outside, canopy, cab, coach, coach-window, head-out; light .. stormy;
##                            the cab and head out at 25 m/s, the coach at 25 m/s
##   cab-<level>-standing     the cab at a stand
##   gust-stormy              outside, the stormy wind gusting (10 -> 21.5 m/s)
##   thunder-<metres>         a strike that far, heard outside (its own length: 20 s)
##   wipers-<mode>-<dry|wet>  in the cab at a stand, the wipers on a dry screen or in heavy rain
## Free-running: the mixer runs in real time with the Dummy driver; levels and spectra are
## right, the thunder's delay is within a frame.
const Weather := preload("res://game/weather_audio.gd")
const State := preload("res://game/weather_state.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const Wipers := preload("res://game/wipers.gd")

var out := "res://.local/agents-1208/sound/capture"
var seconds := 8.0
var only := ""
var clips := []
var index := -1
var node: Node
var ear: Camera3D
var taps := {}
var pcm := {}
var elapsed := 0.0
var clip := {}
var wipers := Wipers.new()
var striking := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--seconds="): seconds = a.trim_prefix("--seconds=").to_float()
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for level in ["light", "medium", "heavy", "stormy"]:
		for place in ["outside", "canopy", "cab", "coach", "coach-window", "head-out"]:
			clips.append({name = "%s-%s" % [place, level], place = place, level = level, speed = 25.0 if place in ["cab", "coach", "coach-window", "head-out"] else 0.0})
		clips.append({name = "cab-%s-standing" % level, place = "cab", level = level, speed = 0.0})
	clips.append({name = "gust-stormy", place = "outside", level = "stormy", speed = 0.0, wind = 21.5, gust = 1.0, rainless = true})
	for d in [400, 900, 1800, 3500, 6000, 10000]:
		clips.append({name = "thunder-%d" % d, place = "outside", level = "clear", speed = 0.0, strike = float(d), length = 20.0})
	for mode in ["intermittent", "slow", "fast"]:
		clips.append({name = "wipers-%s-dry" % mode, place = "cab", level = "clear", speed = 0.0, wipers = mode, length = 9.0})
		clips.append({name = "wipers-%s-wet" % mode, place = "cab", level = "heavy", speed = 0.0, wipers = mode, length = 9.0})
	if not only.is_empty(): clips = clips.filter(func(c): return str(c.name).begins_with(only))
	Prefs.new("user://capture_weather_audio.cfg")   # the buses, at 0 dB
	ear = Camera3D.new(); root.add_child(ear); ear.make_current()
	node = Weather.new(); node.manual = true; root.add_child(node)
	for bus in ["Master"] + Prefs.WEATHER.values():
		var tap := AudioEffectCapture.new(); tap.buffer_length = 2.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), tap)
		taps[bus] = tap
	_next()

func _next() -> void:
	if index >= 0: _save()
	index += 1
	if index >= clips.size():
		print("CAPTURE done: %d clips in %s" % [clips.size(), out]); quit(0); return
	clip = clips[index]
	State.rain = 0.0 if clip.get("rainless", false) else State.rain_for(clip.level)
	State.wetness = 1.0 if State.rain > 0.0 else 0.0
	State.puddles = State.rain
	State.wind = Vector2(float(clip.get("wind", {"light": 3.0, "medium": 4.5, "heavy": 6.5, "stormy": 10.0}.get(clip.level, 0.0))), 0.0)
	State.gust = float(clip.get("gust", 0.0))
	State.lightning = []
	State.wiper_mode = "off"; State.wiper_phase = 0.0
	wipers = Wipers.new(); wipers.choice = str(clip.get("wipers", "off"))
	node.manual_place = "head_out" if clip.place == "head-out" else ("coach" if clip.place == "coach-window" else clip.place)
	node.manual_exposure = .45 if clip.place == "coach-window" else 0.0
	node.manual_speed = float(clip.speed)
	node.film = 0.0 if clip.level == "clear" else 1.0
	striking = clip.has("strike")
	# Settle the levels (they ease in) before recording.
	for i in 60: node._update(1.0 / 60.0)
	for bus in taps: taps[bus].clear_buffer(); pcm[bus] = PackedVector2Array()
	elapsed = 0.0
	if striking: State.lightning.append({at = Time.get_ticks_msec(), distance = clip.strike, direction = Vector2(1, 0), brightness = 1.0})

func _process(delta: float) -> bool:
	if clip.is_empty(): return false
	elapsed += delta
	if clip.has("wipers"):
		wipers.update(delta, State.rain, node.manual_speed)
		State.wiper_mode = wipers.mode; State.wiper_phase = wipers.phase
	for bus in taps: pcm[bus].append_array(taps[bus].get_buffer(taps[bus].get_frames_available()))
	var length: float = float(clip.get("length", seconds))
	if clip.has("strike"): length = float(clip.strike) / 343.0 + 18.0
	if elapsed >= length: _next()
	return false

func _save() -> void:
	var rate := int(AudioServer.get_mix_rate())
	var base := ProjectSettings.globalize_path(out).path_join(str(clip.name))
	for bus in pcm:
		var frames: PackedVector2Array = pcm[bus]
		# Thunder: from 1 s before the sound arrives.
		if clip.has("strike"):
			var skip := maxi(0, int((float(clip.strike) / 343.0 - 1.0) * rate))
			frames = frames.slice(mini(skip, frames.size()))
		var peak := 0.0
		for f in frames: peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
		if bus != "Master" and peak < .00003: continue
		_write(base + ("" if bus == "Master" else "-" + str(bus).to_lower()) + ".wav", frames, rate)
	print("CAPTURE %s %s" % [clip.name, JSON.stringify(node.events)])

func _write(path: String, frames: PackedVector2Array, rate: int) -> void:
	var data := PackedByteArray(); data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data.size()); f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16); f.store_16(1); f.store_16(2); f.store_32(rate); f.store_32(rate * 4); f.store_16(4); f.store_16(16)
	f.store_buffer("data".to_ascii_buffer()); f.store_32(data.size()); f.store_buffer(data); f.close()
