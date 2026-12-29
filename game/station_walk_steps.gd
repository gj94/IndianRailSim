extends RefCounted
## The player's own footsteps on foot at a station (docs/walking.md): one short sound a pace, by
## what is underfoot. Concrete and stone take the step bank's platform step, the footbridge's
## treads its hollow floor step, deeper. The files are the journey bank's (docs/assets.md).
const PACE := .74            # metres from one step to the next, walking
const PACE_RUN := 1.05
const PACE_STAIR := .52
const PROFILE := {
	"platform": {wave = "step-platform", db = -17.0, pitch = 1.0},
	"stone": {wave = "step-platform", db = -18.0, pitch = .9},
	"steel": {wave = "step-floor", db = -15.0, pitch = .78},
}
static var waves := {}
var player: AudioStreamPlayer
var _walked := 0.0
var _left := false
var count := 0               # steps heard, for the tests

## On the thread that makes the station's surface: nothing is read from the disk in play.
static func read() -> void:
	for sound: String in PROFILE:
		var name: String = PROFILE[sound].wave
		if not waves.has(name): waves[name] = load("res://assets/sounds/journey/%s.wav" % name)

func walked(owner: Node, metres: float, sound: String, stair: bool, running: bool) -> void:
	if metres < .0005: _walked = minf(_walked, PACE * .5); return
	_walked += metres
	var pace := PACE_STAIR if stair else (PACE_RUN if running else PACE)
	if _walked < pace: return
	_walked = fmod(_walked, pace); _left = not _left; count += 1
	var profile: Dictionary = PROFILE.get(sound, PROFILE.stone)
	if not waves.has(profile.wave): return
	if player == null or not is_instance_valid(player):
		player = AudioStreamPlayer.new(); player.name = "Footsteps"; player.max_polyphony = 2
		player.bus = "LifeSound" if AudioServer.get_bus_index("LifeSound") >= 0 else ("TrainOutput" if AudioServer.get_bus_index("TrainOutput") >= 0 else "Master")
		owner.add_child(player)
	player.stream = waves[profile.wave]
	player.pitch_scale = float(profile.pitch) * (1.03 if _left else .97) * randf_range(.97, 1.03)
	player.volume_db = float(profile.db) + (2.5 if running else 0.0) + randf_range(-1.5, 0.0)
	player.play()
