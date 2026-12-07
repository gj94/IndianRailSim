extends SceneTree
## Records what the player hears in the real game in the weather (docs/weather-sounds.md),
## started by the development launcher: the master bus, the train's layer buses and the six
## weather buses to WAVs, and ten times a second what the train, the weather and the weather
## sound were doing to JSON. For sound work with nobody at the PC. As tools/record_dev_sound.gd:
##   Godot --path . --audio-driver Dummy --fixed-fps 30 --write-movie <scratch>/m.avi --resolution 480x270
##     --script res://tools/record_weather_sound.gd -- --dev-service=V011 --dev-time=21:30 --dev-view=cab
##     --dev-weather=heavy --dev-shot=<scratch>/shot.png --dev-shot-after=<s> --record=<file.wav>
##     [--record-seconds=40] [--wipers=fast|slow|intermittent|off] [--strike=near@4,far@20]
##     [--under-shed] [--weather-hold=<level>] [--trackside-ahead=<m>]
## --wipers drives WeatherState's wiper mode and phase itself (fast: a stroke a second, slow:
## 1.6 s, intermittent: one slow stroke every 6 s), for runs before the windscreen code does.
## --strike puts lightning into WeatherState at those seconds of the recording: near is 600 m
## off to the right, far 5 km ahead-left (or near:<metres>, far:<metres>).
## --under-shed stands the person on foot under the middle of the platform's shed.
## --trackside-ahead=<m> stands the free camera 3.5 m beside the track, eye height, <m> ahead
## of the train (on its head's road), looking along the track at it: a pass-by.
## --weather-hold=<level> keeps WeatherState at that level's rain, wetness and puddles (the
## writer may still be easing in): rain_for(level), wetness 1, puddles = rain.
## Point APPDATA at a scratch folder: the game writes its user files.
const State := preload("res://game/weather_state.gd")
var out := ""
var seconds := 40.0
var wipers := ""
var strikes := []
var under_shed := false
var hold := ""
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
var wiper_t := 0.0
var real := 0.0
var placed := false
var trackside := -1.0
var beside := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--record="): out = a.trim_prefix("--record=")
		if a.begins_with("--record-seconds="): seconds = a.trim_prefix("--record-seconds=").to_float()
		if a.begins_with("--wipers="): wipers = a.trim_prefix("--wipers=")
		if a == "--under-shed": under_shed = true
		if a.begins_with("--weather-hold="): hold = a.trim_prefix("--weather-hold=")
		if a.begins_with("--trackside-ahead="): trackside = a.trim_prefix("--trackside-ahead=").to_float()
		if a.begins_with("--strike="):
			for item in a.trim_prefix("--strike=").split(",", false):
				var parts := item.split("@")
				var kind := parts[0].split(":")
				var distance := 600.0 if kind[0] == "near" else 5000.0
				if kind.size() > 1: distance = kind[1].to_float()
				strikes.append({at = parts[1].to_float() if parts.size() > 1 else 5.0, distance = distance, near = kind[0] == "near", done = false})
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
	_hold_weather()
	_drive_wipers(delta)
	if under_shed and not placed: _stand_under_shed()
	var clock: float = w.clock_seconds()
	if not recording:
		moving = moving + 1 if last_clock >= 0.0 and clock > last_clock else 0
		last_clock = clock
		if moving >= 3:
			if trackside > 0.0 and not beside: _stand_beside()
			_start()
		return false
	real += delta
	for key in taps: pcm[key].append_array(taps[key].get_buffer(taps[key].get_frames_available()))
	elapsed = real
	for s in strikes:
		if not s.done and elapsed >= float(s.at):
			s.done = true
			var right: Vector3 = game.cam.global_basis.x
			var ahead: Vector3 = -game.cam.global_basis.z
			var dir := Vector2(right.x, right.z) if s.near else Vector2(ahead.x - right.x, ahead.z - right.z)
			State.lightning.append({at = Time.get_ticks_msec(), distance = float(s.distance), direction = dir.normalized(), brightness = 1.0, bolt = s.near})
			print("RECORD strike %s %.0f m at %.1f s" % ["near" if s.near else "far", s.distance, elapsed])
	if elapsed >= next_row:
		next_row += .1
		var t = game.train
		var row := {t = snappedf(elapsed, .01), clock = snappedf(clock, .1), kmh = snappedf(t.speed * 3.6, .01), service = t.id,
			rain = snappedf(State.rain, .001), level = State.level, wind = snappedf(State.wind.length(), .01), gust = snappedf(State.gust, .01),
			wetness = snappedf(State.wetness, .01), puddles = snappedf(State.puddles, .01), wiper = State.wiper_mode, phase = snappedf(State.wiper_phase, .001)}
		var weather = game.get_node_or_null("WeatherAudio")
		if weather != null:
			for key in weather.place: row["at_" + key] = snappedf(float(weather.place[key]), .01)
			row.gains = {}
			for key in weather.gains: row.gains[key] = snappedf(linear_to_db(maxf(float(weather.gains[key]), 1e-6)), .1)
			row.events = weather.events.duplicate()
			row.film = snappedf(weather.film, .01)
			row.ms = snappedf(weather.last_process_ms, .001)
		rows.append(row)
	if elapsed >= seconds: _save(); quit(0)
	return false

func _finalize() -> void:
	if recording and not saved: _save()

func _hold_weather() -> void:
	if hold.is_empty(): return
	State.rain = State.rain_for(hold)
	State.wetness = 1.0 if State.rain > 0.0 else 0.0
	State.puddles = State.rain

## A stroke: phase 0 -> 1 over `period`; intermittent waits at rest between strokes.
func _drive_wipers(delta: float) -> void:
	if wipers.is_empty(): return
	State.wiper_mode = wipers
	if wipers == "off": State.wiper_phase = 0.0; return
	wiper_t += delta
	var period: float = {"fast": 1.0, "slow": 1.6, "intermittent": 1.6}.get(wipers, 1.0)
	var cycle := 6.0 if wipers == "intermittent" else period
	var t := fmod(wiper_t, cycle)
	State.wiper_phase = clampf(t / period, 0.0, 1.0) if t < period else 0.0

func _stand_under_shed() -> void:
	var walker = game.get("walker")
	var weather = game.get_node_or_null("WeatherAudio")
	if walker == null or not walker.active or walker.platform == null or not walker.platform.outside or weather == null: return
	var roof: Dictionary = weather._roof(walker.platform.surface)
	if roof.is_empty() or float(roof.half) <= 0.0:
		print("RECORD no shed on this platform face"); placed = true; return
	walker.platform.position = Vector2(float(roof.middle), float(roof.centre))
	placed = true
	print("RECORD standing under the shed at %.1f m along, %.1f m out" % [roof.middle, roof.centre])

func _stand_beside() -> void:
	beside = true
	var t = game.train
	var head: Dictionary = t.path[0]
	var g = game.world.graph
	# Walk the road ahead (the switches as they lie now) for `trackside` metres.
	var edge: String = head.edge
	var dir := 1 if int(head.dir) >= 0 else -1
	var s := float(t.head_s)
	var left := trackside
	var walked := 0.0
	for guard in 50:
		var room: float = (g.edges[edge].length - s) if dir > 0 else s
		if left <= room: s += dir * left; walked += left; break
		left -= room; walked += room
		var next: Dictionary = g.next(edge, dir)
		if next.is_empty(): s = g.exit_s(edge, dir); break
		edge = next.edge; dir = int(next.dir); s = g.entry_s(edge, dir)
	var at: Vector3 = g.position(edge, s)
	var along: Vector3 = g.tangent(edge, s, dir); along.y = 0.0; along = along.normalized()
	var right := along.cross(Vector3.UP)
	var eye := at + right * 3.5 + Vector3.UP * 1.7
	game._trackside({eye = eye, forward = (-along * 30.0 + Vector3.DOWN * 1.2 - right * 3.0).normalized()}, false)
	print("RECORD beside the track %.0f m ahead of %s (edge %s at %.0f m)" % [walked, t.id, edge, s])

func _start() -> void:
	recording = true
	start_clock = game.world.clock_seconds()
	var buses := ["Master", "RailImpacts", "RailRolling", "RailSqueal", "Traction", "TrainBrakeAir", "TrainWind", "TrainHorn"]
	for key in preload("res://game/audio_preferences.gd").WEATHER: buses.append(preload("res://game/audio_preferences.gd").WEATHER[key])
	for bus in buses:
		var index := AudioServer.get_bus_index(bus)
		if index < 0: continue
		var tap := AudioEffectCapture.new(); tap.buffer_length = 4.0
		AudioServer.add_bus_effect(index, tap)
		taps[bus] = tap; pcm[bus] = PackedVector2Array()
	print("RECORD started at %s on %s, %d buses, weather %s rain %.2f" % [game.world.clock_text(), game.train.id, taps.size(), State.level, State.rain])

func _save() -> void:
	saved = true
	var rate := int(AudioServer.get_mix_rate())
	var base := ProjectSettings.globalize_path(out).get_basename()
	for key in pcm:
		var name: String = "master" if key == "Master" else str(key).to_lower()
		_write(base + ("" if name == "master" else "-" + name) + ".wav", pcm[key], rate)
	var weather = game.get_node_or_null("WeatherAudio") if is_instance_valid(game) else null
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify({args = OS.get_cmdline_user_args(), rate = rate, seconds = elapsed, buses = pcm.keys(),
		thunder = weather.thunder_log if weather != null else [], timeline = rows}, " ")); f.close()
	print("RECORD wrote %s (%.1f s, %d buses)" % [base, pcm.Master.size() / float(rate) if pcm.has("Master") else 0.0, pcm.size()])

func _write(path: String, frames: PackedVector2Array, rate: int) -> void:
	var data := PackedByteArray(); data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767), -32768, 32767))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer()); f.store_32(36 + data.size()); f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16); f.store_16(1); f.store_16(2); f.store_32(rate); f.store_32(rate * 4); f.store_16(4); f.store_16(16)
	f.store_buffer("data".to_ascii_buffer()); f.store_32(data.size()); f.store_buffer(data); f.close()
