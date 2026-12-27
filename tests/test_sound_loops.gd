extends RefCounted
## Every looped sound plays its whole recording and joins up (game/sound_loop.gd,
## docs/sound-loops.md). Until 22 December 2026 the loop's end was worked out from the packed
## size of the data, and the QOA sounds (rain, wind, fans) looped their first fifth.
## The sounds are played here by the engine's own mixer, one frame of output a frame of sound.
const SoundLoop := preload("res://game/sound_loop.gd")
const Layers := preload("res://game/audio_layers.gd")
const Weather := preload("res://game/weather_audio.gd")
const Stopping := preload("res://game/stopping_audio.gd")
const Engines := preload("res://game/engine_audio.gd")
const Body := preload("res://game/body_v2_audio.gd")
const Life := preload("res://game/life_sound.gd")
const Platform := preload("res://game/platform_audio.gd")
const Structures := preload("res://game/structure_audio.gd")
const STRUCTURE := ["girder", "truss", "concrete", "panels"]
const LEAD := 2                  # the resampler gives two empty frames before the first

const JOURNEY := ["fan-vb", "fan-wap", "rush", "wake"]
const WEATHER := ["rain-hiss", "rain-drops", "rain-puddles", "rain-drips", "canopy-drum", "canopy-drops", "canopy-runoff", "eave-drips",
	"cab-roof", "cab-glass", "cab-glass-dense", "coach-roof", "wind-roar", "wind-rustle", "night-chorus", "wiper-motor", "wiper-swish", "wheel-hiss", "spray-wash"]

## A WAV file of `n` frames in memory; `fn(frame, channel)` gives -1..1.
static func _file(channels: int, n: int, fn: Callable) -> PackedByteArray:
	var b := PackedByteArray(); b.resize(44 + n * channels * 2)
	b.encode_u32(0, 0x46464952); b.encode_u32(4, 36 + n * channels * 2); b.encode_u32(8, 0x45564157); b.encode_u32(12, 0x20746d66)
	b.encode_u32(16, 16); b.encode_u16(20, 1); b.encode_u16(22, channels); b.encode_u32(24, 48000); b.encode_u32(28, 48000 * channels * 2)
	b.encode_u16(32, channels * 2); b.encode_u16(34, 16); b.encode_u32(36, 0x61746164); b.encode_u32(40, n * channels * 2)
	for i in n:
		for c in channels: b.encode_s16(44 + (i * channels + c) * 2, roundi(32767.0 * fn.call(i, c)))
	return b

static func _made(channels: int, n: int, mode: int, fn: Callable) -> AudioStreamWAV:
	return AudioStreamWAV.load_from_buffer(_file(channels, n, fn), {"compress/mode": mode, "edit/trim": false, "edit/normalize": false, "edit/loop_mode": 1})

## `count` frames of the sound as the engine plays it from `from`, at its own rate.
static func _play(sound: AudioStreamWAV, count: int, from: int = 0) -> PackedVector2Array:
	var playback := sound.instantiate_playback()
	playback.start(float(from) / sound.mix_rate)
	return playback.mix_audio(AudioServer.get_mix_rate() / sound.mix_rate, count + LEAD).slice(LEAD)

## Every looped sound of the game, by the code that makes it: {name: stream}.
static func _all() -> Dictionary:
	var out := {}
	for name in JOURNEY: out["journey/" + name] = Layers.wave(name, true)
	for name in WEATHER: out["weather/" + name] = Weather.wave(name, true)
	var squeals := Stopping.squeal_waves()
	for name in squeals: out["brake_squeal/" + name] = squeals[name]
	var rolling: Array = Body.shared_waves().rolling
	for i in rolling.size(): out["body_v2/rolling-%d" % i] = rolling[i]
	Engines._make_loops()
	for i in Engines._loops.size(): out["engine/%d" % i] = Engines._loops[i]
	for kind in STRUCTURE: for side in 2: out["structure/%s-%s" % [kind, ["left", "right"][side]]] = Structures.stream("%s-%s" % [kind, ["left", "right"][side]], true)
	var life := Life.new()
	var files: Dictionary = Life.bank().files
	for name: String in files:
		if bool(files[name].get("loop", false)) and not name.begins_with("sparrows"):
			life._take(name, load(Life.ROOT + name + ".wav"))
			out["life/" + name] = life._streams[name]
	life.free()
	return out

## What the engine does with a loop's end, which sound_loop.gd rests on: any frame will do in
## any format; the end is played, then the frame after the beginning. If Godot changes it,
## this says so.
func test_the_engine_plays_the_end_and_goes_on_after_the_beginning() -> Variant:
	var n := 12345               # not a whole number of QOA's 5,120-frame blocks
	var wave := func(i: int, c: int) -> float: return (.6 if c == 0 else -.4) * sin(TAU * 40.0 * i / n)
	for mode in [0, 2]:
		for channels in [1, 2]:
			var sound := _made(channels, n, mode, wave)
			var name := "%s, %d channel(s)" % ["QOA" if mode == 2 else "PCM", channels]
			if (sound.format == AudioStreamWAV.FORMAT_QOA) != (mode == 2): return name + ": made in the wrong format"
			if SoundLoop.frames(sound) != n: return "%s: %d frames, not %d" % [name, SoundLoop.frames(sound), n]
			var plain := _play(sound, n - 8)
			for points in [[0, n - 1], [777, 11111], [5120, 10239]]:
				sound.loop_mode = AudioStreamWAV.LOOP_FORWARD; sound.loop_begin = points[0]; sound.loop_end = points[1]
				var heard := _play(sound, points[1] + 1 + 3000)
				var length: int = points[1] + 1
				if heard.slice(0, mini(length, n - 8)) != plain.slice(0, mini(length, n - 8)): return "%s %s: the first pass is not the sound" % [name, points]
				if heard.slice(length) != plain.slice(points[0] + 1, points[0] + 3001): return "%s %s: the second pass does not go on from the frame after the loop's beginning" % [name, points]
	return true

func test_over_takes_the_whole_sound_in_every_format() -> Variant:
	var wave := func(i: int, c: int) -> float: return .5 * sin(TAU * i / 100.0)
	for mode in [0, 1, 2]:
		for channels in [1, 2]:
			var sound := _made(channels, 20000, mode, wave)
			var frames := SoundLoop.frames(sound)          # ADPCM comes a few frames longer
			if frames != 20000 and mode != 1: return "Format %d: %d frames" % [mode, frames]
			var cut := SoundLoop.over(sound.duplicate(), 500)
			if cut.loop_end != frames - 500: return "Format %d: a blended end is left out" % mode
			SoundLoop.over(sound)
			var want := frames if mode == 0 else frames - 1
			if sound.loop_mode != AudioStreamWAV.LOOP_FORWARD or sound.loop_begin != 0 or sound.loop_end != want: return "Format %d, %d channel(s): loops %d..%d of %d" % [mode, channels, sound.loop_begin, sound.loop_end, frames]
			if mode == 0:
				# Its first frame stands at its end as well: the loop is exact.
				if _play(sound, frames + 500).slice(frames) != _play(sound, 500): return "PCM, %d channel(s): the join is not exact" % channels
			var bytes := sound.data.size()
			if SoundLoop.over(sound).loop_end != want or sound.data.size() != bytes: return "Format %d: looped twice it is the same" % mode
	return true

## The game's sounds, played: the first pass runs to the loop's end as the recording does, then
## comes back to the start; and the loop is the whole recording but for a known overlap (and,
## packed, one frame).
func test_every_looped_sound_plays_to_its_end() -> Variant:
	var all := _all()
	if all.size() != JOURNEY.size() + WEATHER.size() + STRUCTURE.size() * 2 + 6 + 2 + 3 + 14: return "%d looped sounds" % all.size()
	var bad := PackedStringArray()
	for name: String in all:
		var sound: AudioStreamWAV = all[name]
		var recording := _recording(name, sound)
		var frames := SoundLoop.frames(recording)
		var period := frames - (Layers.OVERLAP if name.begins_with("journey/") else (0 if sound.format == AudioStreamWAV.FORMAT_16_BITS else 1))
		if sound.loop_mode != AudioStreamWAV.LOOP_FORWARD or sound.loop_begin != 0 or sound.loop_end != period:
			bad.append("%s loops frames %d..%d of %d" % [name, sound.loop_begin, sound.loop_end, frames]); continue
		var plain := _play(recording, frames - 8)
		var heard := _play(sound, period + 4800)
		if heard.slice(0, mini(period, frames - 8)) != plain.slice(0, mini(period, frames - 8)): bad.append(name + " leaves its recording before the end")
		elif heard.slice(period + 1) != plain.slice(1, 4800): bad.append(name + " does not come back to its start after its last frame")
	return true if bad.is_empty() else "; ".join(bad)

## The sound as its file has it, not looped (the engine's own tones have no file).
static func _recording(name: String, sound: AudioStreamWAV) -> AudioStreamWAV:
	var path := "res://assets/sounds/%s.wav" % name.replace("rolling-0", "rolling-bed-left").replace("rolling-1", "rolling-bed-right")
	var out: AudioStreamWAV = (sound if name.begins_with("engine/") else load(path)).duplicate()
	out.loop_mode = AudioStreamWAV.LOOP_DISABLED
	if name.begins_with("engine/"): out.data = out.data.slice(0, Engines.RATE * 2)
	return out

## The join itself: no more of a step than the sound makes anyway in the tenth of a second
## each side. (Half as much again allowed: a packed sound's join leaves one frame out, so its
## step is that of two frames; a tone's, twice the slope at most.)
func test_no_loop_steps_at_its_join() -> Variant:
	var bad := PackedStringArray()
	var all := _all()
	for name: String in all:
		var sound: AudioStreamWAV = all[name]
		var around := sound.mix_rate / 10
		var period := sound.loop_end - sound.loop_begin + 1
		var heard := _play(sound, 2 * around, period - around)
		var step := (heard[around] - heard[around - 1]).abs()
		var biggest := Vector2.ZERO
		for i in range(1, heard.size()):
			if i != around: biggest = biggest.max((heard[i] - heard[i - 1]).abs())
		if step.x > biggest.x * 1.5 + .0005 or step.y > biggest.y * 1.5 + .0005: bad.append("%s steps %.4f at its join, %.4f at most around it" % [name, maxf(step.x, step.y), maxf(biggest.x, biggest.y)])
	return true if bad.is_empty() else "; ".join(bad)

## The curve squeals, of the approved track reference: each file as it is, bit for bit, pass after
## pass. (Until 22 December 2026 their end lay one frame past the sound: a frame of silence every 5.5 s.)
func test_the_curve_squeals_loop_whole() -> Variant:
	var pairs: Array = Platform.shared_squeal_waves()
	for i in pairs.size():
		for side in 2:
			var name := "squeal-%d-%s" % [i, ["left", "right"][side]]
			var sound: AudioStreamWAV = pairs[i][side]
			var file: AudioStreamWAV = load(Platform.EnhancedData.ROOT + name + ".wav")
			var frames := SoundLoop.frames(file)
			if file.format != AudioStreamWAV.FORMAT_16_BITS or file.loop_mode != AudioStreamWAV.LOOP_DISABLED: return name + ": the file's import changed"
			if sound.data.slice(0, file.data.size()) != file.data: return name + ": the squeal itself changed"
			if sound.loop_mode != AudioStreamWAV.LOOP_FORWARD or sound.loop_begin != 0 or sound.loop_end != frames: return "%s loops to %d of %d" % [name, sound.loop_end, frames]
			var heard := _play(sound, frames * 2 + 100)
			var once := _play(file, frames - 8)
			if heard.slice(0, frames - 8) != once: return name + ": the first pass is not the file"
			if heard.slice(frames, frames * 2) != heard.slice(0, frames): return name + ": the second pass is not the first"
	return true

## Nothing else in the game sets a loop point, and no import file does: a new looped sound
## goes through sound_loop.gd. A name looped in the code but not listed above fails too.
func test_every_loop_goes_through_sound_loop() -> Variant:
	var setting := RegEx.create_from_string("\\.loop_(end|begin|mode)\\s*=[^=]")
	var named := RegEx.create_from_string("wave\\(([^)]*),\\s*true\\)")
	var quoted := RegEx.create_from_string("\"([a-z0-9-]+)\"")
	for file in _files("res://game", ".gd"):
		var text := FileAccess.get_file_as_string(file)
		if file.get_file() != "sound_loop.gd" and setting.search(text) != null: return file + " sets a loop point itself"
		for call in named.search_all(text):
			for name in quoted.search_all(call.get_string(1)):
				if not name.get_string(1) in JOURNEY and not name.get_string(1) in WEATHER: return "%s loops %s: add it to this test" % [file, name.get_string(1)]
	for file in _files("res://assets", ".import"):
		var text := FileAccess.get_file_as_string(file)
		if text.contains("edit/loop_mode=") and not text.contains("edit/loop_mode=0") and not text.contains("edit/loop_mode=1"): return file + " loops by its import"
	return true

static func _files(folder: String, ending: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(ending): out.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder): out.append_array(_files(folder.path_join(name), ending))
	return out
