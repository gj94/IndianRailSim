extends Node
## What a train sounds like on a bridge, over a level crossing, under a road bridge and beside
## a wall (24 December 2026, docs/structure-sounds.md). One node for the journey (main.gd).
##
## The deck: every bogie of the few trains in earshot is looked up on the structures it stands
## on (game/structure_field.gd), and the bogies that are on one feed a bed of its kind: an open
## steel girder's roar, a truss's, a ballasted concrete deck's rumble, a crossing's panels. The
## bed's level is the power of those bogies by their distance from the ear, on the same law as
## the rolling sound's, so a bridge comes in as the first bogie reaches it, is loudest while
## the wheels nearest you are on it and goes with the last coach: for the listener in the first
## coach, in the last, and beside the bridge alike. A wheel striking a rail joint on a deck also
## strikes the deck (strike(), called by platform_audio.gd as it starts the clack).
##
## The surroundings: a road bridge overhead, a platform's face and its roof, a cutting's sides and
## a train on the next track throw the train's own sound back at a listener aboard, or under
## them: reflect() works out by how much, and game/listening_space.gd adds it to the track and
## wind layers, as it does a tunnel's.
##
## The approved track sound is not changed anywhere: this adds to it on a structure only. The
## mixer's "Bridges & crossings" (audio_preferences.gd "structures") is its level and mute; none
## of it plays in the approved track reference. Off: TRAIN_GAME_NO_STRUCTURE_SOUND.
const Field := preload("res://game/structure_field.gd")
const Space := preload("res://game/listening_space.gd")
const Acoustics := preload("res://game/platform_acoustics.gd")
const Data := preload("res://game/body_v2_data.gd")
const Layers := preload("res://game/audio_layers.gd")
const SoundLoop := preload("res://game/sound_loop.gd")
const ROOT := "res://assets/sounds/structure/"
const BEDS := ["girder", "truss", "concrete", "panels"]
## Each deck's level (dB) on the rolling sound's law, in the open. Measured in
## docs/structure-sounds.md, "Levels": these make a girder about 5 dB(A) louder than the same
## train on ballast, a ballasted concrete deck 1 dB(A) (and 5 dB in the bass).
const DECK_DB := [9.0, 6.5, 7.0, 4.0]
## Behind a closed coach's or cab's shell the deck gains this much less over the rolling than in
## the open: what is left comes up through the floor.
const CLOSED_DB := -6.0
## The roar follows speed a little more slowly than the rolling sound (about v^1.4) does: a deck
## stands out slightly more under a slow train.
const SPEED_LAW := 1.3
const FULL_SPEED := 19.9          # m/s, where rolling_mix is 1
const STRIKE_DB := [4.0, 4.0, 3.0]     # the deck thud against its clack, by deck
const STRIKE_ABOARD_DB := -3.0         # (aboard, the clacks themselves are lifted: OPEN_COACH_IMPACT_DB)
const STRIKES := 64
const PANEL_POSTS := 5.0          # m between a truss's posts (geographic_bridge_styles.gd)
## What each surface throws back (dB) at an ear in the open: a road bridge overhead, a platform's
## face on the ear's side, its roof, a cutting's side (when it stands 5 m over the rail), a train
## on the next track. A tunnel's is 4.6 (listening_space.gd). Together never more than MOST_DB.
const BACK_DB := {over = 3.5, face = 1.5, roof = 1.5, cutting = 2.0, train = 3.0, post = 1.5}
const MOST_DB := 5.0
const CUTTING_FULL := 5.0
const CUTTING_OUT := 7.5
const ABREAST := 7.0              # m from the ear to a train's middle on the next track
static var enabled: bool = OS.get_environment("TRAIN_GAME_NO_STRUCTURE_SOUND").is_empty()

var game
var field = Field.new()          # the railway's own (Field.of) in a journey
var last_process_ms := 0.0
## Read by checks: each bed's level now (linear, left and right).
var levels: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var strikes := 0
var _beds: Array = []             # [[left player, right player], ...] by kind
var _idle := PackedFloat32Array([0, 0, 0, 0])
var _bus := {}
var _hits: AudioStreamPlayer
var _hits_until := 0.0
var _clock := 0.0
var _targets: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _paused := false
static var _streams := {}
## Tools: "beds" or "strikes" plays only those.
static var solo := ""

func _ready() -> void:
	_bus = Layers.filtered_bus(self, "structures", "TrainOutput")
	for kind in BEDS.size():
		var pair := []
		for side in 2: pair.append(_player(stream("%s-%s" % [BEDS[kind], ["left", "right"][side]], true)))
		_beds.append(pair)
	var poly := AudioStreamPolyphonic.new(); poly.polyphony = STRIKES
	_hits = _player(poly); _hits.volume_db = 0.0
	if game != null and game.get("world") != null and game.get("wv") != null and game.wv.get("geo") != null: field = Field.of(game.world, game.wv.geo.bridges)

func _exit_tree() -> void:
	field.finish()
	Field.release(field)
	Layers.remove_bus(_bus)
	_bus = {}

func _player(sound: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = sound; p.bus = _bus.name; p.volume_db = -80.0
	add_child(p)
	return p

## The bank, once for the process. The deck strikes get the impact kernels' own lead (Data.PAD of
## silence, then the attack), so that one offset starts a clack and its deck together.
static func stream(name: String, loop: bool = false) -> AudioStreamWAV:
	if not _streams.has(name):
		var sound: AudioStreamWAV = load(ROOT + name + ".wav").duplicate()
		if loop: SoundLoop.over(sound)
		else:
			var pad := PackedByteArray(); pad.resize(roundi((Data.PAD + Data.KERNEL_LEAD) * sound.mix_rate) * 4)
			sound.data = pad + sound.data
		_streams[name] = sound
	return _streams[name]

## The mixer's level for all of this, 0 in the reference mix.
func level() -> float:
	if not enabled or game == null or game.audio_options == null or game.audio_options.reference: return 0.0
	return float(game.audio_options.gain("structures")) if game.audio_options.has_method("gain") else 1.0

## After the trains' own sound in a frame: where their bogies are is then worked out already.
func _init() -> void: process_priority = 1

func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	_update(delta)
	last_process_ms = (Time.get_ticks_usec() - began) * .001

func _update(delta: float) -> void:
	_clock += delta
	for kind in 4: _targets[kind] = Vector2.ZERO
	var master := level()
	var quiet := false
	var cutoff := 0.0
	var power := 0.0
	if master > 0.0 and field.ready:
		for id in game.train_audio:
			var sound = game.train_audio[id]
			if sound == null or not is_instance_valid(sound): continue
			if sound._paused: quiet = quiet or sound.is_own(); continue
			sound.decks = self
			if sound._asleep or sound._ear.is_empty() or sound._bogies.is_empty() or absf(sound.train.speed) < .15: continue
			var heard: float = _of(id, sound, master)
			if heard > 0.0: power += heard; cutoff += heard * float(sound.received().y)
	if quiet != _paused:
		_paused = quiet
		for pair in _beds: for p in pair: p.stream_paused = quiet
		_hits.stream_paused = quiet
	if quiet: return
	if power > 0.0:
		var target := clampf(cutoff / power, 400.0, 20000.0)
		_bus.filter.cutoff_hz = lerpf(_bus.filter.cutoff_hz, target, 1.0 - exp(-delta / .1))
	var follow := 1.0 - exp(-delta / .025)
	for kind in 4: _drive(kind, _targets[kind] if solo != "strikes" else Vector2.ZERO, follow, delta)
	if _hits.playing and _clock > _hits_until: _hits.stop()

var _held := {}     # train id -> [frame, the beds' powers (4 Vector2), their sum]

## A train some way off is controlled every second frame (platform_audio.gd update_interval()); so are
## its decks, on the same frames: between them it keeps what it had.
func _of(id, sound, master: float) -> float:
	var frame := Engine.get_process_frames()
	var last: Array = _held.get(id, [])
	if not last.is_empty() and sound._pending_frames > 0 and frame - int(last[0]) < 3:
		for kind in 4: _targets[kind] += last[1][kind]
		return last[2]
	var before := [_targets[0], _targets[1], _targets[2], _targets[3]]
	var heard := _train(sound, master)
	var own := []
	for kind in 4: own.append(_targets[kind] - before[kind])
	_held[id] = [frame, own, heard]
	return heard

## Adds one train's bogies on structures to the beds' targets; the power added.
func _train(sound, master: float) -> float:
	var snap = sound._route_snap()
	if snap == null: return 0.0
	var under: Array = field.under(snap)
	if under.is_empty(): return 0.0
	var points: PackedVector3Array = sound._bogie_points()
	var ear: Vector3 = sound._ear.position
	var axes: Array = sound._ear_axes()
	var sums := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var all := 0.0
	var largest := 0.0
	var any := false
	for k in points.size():
		var at: Vector3 = points[k] + Vector3.UP * .7
		var near: float = Data.REF_DISTANCE / (Data.REF_DISTANCE + Data.ROLLOFF * (maxf(Data.REF_DISTANCE, at.distance_to(ear)) - Data.REF_DISTANCE))
		all += near * near
		largest = maxf(largest, near)
		var x: float = sound._bogies[k].x
		for u: Dictionary in under:
			if u.kind == Field.OVER or x < u.from or x >= u.to: continue
			var w := Field.weight(minf(x - float(u.lo), float(u.hi) - x), Field.PANEL_RAMP if u.kind == Field.PANELS else Field.RAMP)
			if w <= 0.0: continue
			var gains: Vector2 = sound._stereo(at, ear, axes[0], axes[1])
			sums[u.kind] += gains * gains * w
			any = true
	if not any: return 0.0
	# As the rolling sound: all the train's bogies together are as loud as the nearest alone.
	var gain: float = largest / sqrt(maxf(.000001, all)) * speed_gain(sound.train.speed) * Data.MASTER * sound.track_level * sound.received().x \
		* db_to_linear(sound.remote_balance().x) * sound.track_fade() * master
	var closed := closed_db(sound)
	var total := 0.0
	for kind in 4:
		if sums[kind] == Vector2.ZERO: continue
		var scale: float = pow(gain * db_to_linear(DECK_DB[kind] + closed), 2.0)
		_targets[kind] += sums[kind] * scale
		total += (sums[kind].x + sums[kind].y) * scale
	return total

## CLOSED_DB as far as the listener's own place is closed.
static func closed_db(sound) -> float:
	return CLOSED_DB * (1.0 - float(sound.listening.get("exposure", 1.0))) if bool(sound.listening.get("inside", false)) else 0.0

static func speed_gain(speed: float) -> float:
	return minf(1.4, pow(absf(speed) / FULL_SPEED, SPEED_LAW))

## Eases a bed to its target (a power), starting and stopping its players.
func _drive(kind: int, target: Vector2, follow: float, delta: float) -> void:
	var now: Vector2 = levels[kind]
	var want := Vector2(sqrt(target.x), sqrt(target.y))
	if now == Vector2.ZERO and want == Vector2.ZERO: return
	now = now.lerp(want, follow)
	if want == Vector2.ZERO and maxf(now.x, now.y) < .0001: now = Vector2.ZERO
	levels[kind] = now
	var pair: Array = _beds[kind]
	if now == Vector2.ZERO:
		for p in pair: p.stop()
		return
	for side in 2:
		pair[side].volume_db = linear_to_db(maxf(now[side], .000001))
		if not pair[side].playing: pair[side].play(randf() * pair[side].stream.get_length())

var _cut_at := Vector3.INF
var _cut := Vector2.ZERO           # the cutting's sides, left and right of the train, 0..1
var _cut_target := Vector2.ZERO
var _abreast := 0.0
var _roofed := 0.0

## Adds to the listening space what the surroundings throw back (`reflect`, dB on the track and
## wind layers of listening_space.gd response(), and the room under a platform's real roof).
## `eye` in absolute metres. Cheap: a few look-ups; the ground is asked once in 6 m of travel.
func surround(owner, space: Dictionary, delta: float, eye: Vector3) -> void:
	var by := level()
	if by <= 0.0 or not field.ready: return
	var back := {over = field.under_road(eye), face = 0.0, roof = 0.0, cutting = 0.0, train = 0.0, post = 0.0}
	var on_train: bool = space.has("car") and (space.inside or owner.cam.mode == 3) and not owner.cam.get_meta("on_platform", false)
	if on_train:
		var view = owner.train_views.get(owner.train.id)
		var car: int = clampi(int(space.car), 0, view.cars.size() - 1)
		var local: Vector3 = view.cars[car].to_local(owner.cam.global_position)
		var motion = view.motion
		var centre := float(view.formation[car].center)
		var origin: Vector3 = motion.coordinate_origin
		var away := absf(local.z)
		var here: float = centre - away if (motion.point(centre - away) + origin).distance_squared_to(eye) < (motion.point(centre + away) + origin).distance_squared_to(eye) else centre + away
		var loc: Dictionary = motion.locate(here)
		var forward: Vector3 = owner.world.graph.tangent(loc.edge, loc.s, 1)
		var right := forward.cross(Vector3.UP).normalized()
		var track: Vector3 = owner.world.graph.position(loc.edge, loc.s)
		var side := clampf((eye - track).dot(right) / 1.2, -1.0, 1.0)
		var near: Dictionary = field.beside(loc.edge, loc.s)
		back.face = maxf(_sided(near.left, near.right, side), 0.0)
		back.roof = near.roof
		_cutting(owner, track, right, delta)
		back.cutting = _sided(_cut.x, _cut.y, side)
		back.train = _alongside(owner, right, side, delta)
		var deck: Dictionary = field.deck_at(loc.edge, loc.s)
		if not deck.is_empty() and deck.kind == Field.TRUSS:
			# Each post of the truss goes by the window.
			back.post = pow(maxf(0.0, cos(TAU * (float(loc.s) - float(deck.from)) / PANEL_POSTS)), 2.0)
	elif owner.get("walker") != null and owner.walker.active and owner.walker.platform.outside:
		var platform = owner.walker.platform
		_roofed = _shed_over(platform.surface, platform.position)
		back.roof = _roofed
		space.room = .045 * _roofed
	var power := 1.0
	for key: String in back: power += (db_to_linear(BACK_DB[key] * 2.0) - 1.0) * float(back[key])
	var open: float = float(space.get("exposure", 1.0))
	# A bore is louder than any of these and has its own rule.
	space.reflect = (1.0 - float(space.get("tunnel", 0.0))) * minf(MOST_DB, 10.0 * log(power) / log(10.0)) * lerpf(.25, 1.0, open) * minf(by, 1.5)

## A surface on each side, heard by an ear `side` (-1 left .. 1 right) of the train's middle.
static func _sided(left: float, right: float, side: float) -> float:
	return maxf(left * lerpf(1.0, .35, clampf(side, 0.0, 1.0)), right * lerpf(1.0, .35, clampf(-side, 0.0, 1.0)))

## The ground beside the line, where it stands over the rail (a cutting, a rock face).
func _cutting(owner, track: Vector3, right: Vector3, delta: float) -> void:
	var geo = owner.wv.get("geo") if owner.get("wv") != null else null
	if geo == null: return
	if track.distance_squared_to(_cut_at) > 36.0:
		_cut_at = track
		var sides := []
		for out in [-CUTTING_OUT, CUTTING_OUT]:
			var p: Vector3 = track + right * out
			sides.append(clampf((float(geo.ground_at(p.x, p.z)) - track.y - .5) / CUTTING_FULL, 0.0, 1.0))
		_cut_target = Vector2(sides[0], sides[1])
	_cut = _cut.lerp(_cut_target, 1.0 - exp(-delta / .15))

## A train beside the listener's own on the next track (its side a wall 2 to 4 m from the ear):
## 0 at its coach ends' gaps, full along its coaches.
func _alongside(owner, right: Vector3, side: float, delta: float) -> float:
	var most := 0.0
	var eye: Vector3 = owner.cam.global_position
	for id in owner.train_audio:
		var other = owner.train_audio[id]
		if other == null or id == owner.train.id or other._asleep or float(other.nearest_distance) > 16.0: continue
		var view = owner.train_views.get(id)
		if view == null: continue
		for i in view.cars.size():
			var car: Node3D = view.cars[i]
			var half: float = float(view.formation[i].pitch) * .5
			if car.global_position.distance_squared_to(eye) > (half + ABREAST) * (half + ABREAST): continue
			var local: Vector3 = car.to_local(eye)
			if absf(local.x) > ABREAST: continue
			var w := smoothstep(-.4, .8, half - .5 - absf(local.z))
			var where := signf((car.global_position - eye).dot(right))
			most = maxf(most, w * (1.0 if where * side >= 0.0 else .35 + .65 * (1.0 - absf(side))))
	_abreast = lerpf(_abreast, most, 1.0 - exp(-delta / .03))
	return _abreast

## 0..1: a walker under a platform's shed as it is built (`at`: along the road, out from it).
func _shed_over(surface, at) -> float:
	var over := 0.0
	for face: Dictionary in field.platforms.get(surface.edge, []):
		if not is_equal_approx(float(face.side), signf(float(surface.side))) or float(face.shed_hi) <= float(face.shed_lo): continue
		over = maxf(over, Field._within(float(at.x), float(face.shed_lo), float(face.shed_hi), 6.0))
	return over

## A wheel strikes a joint on a deck: the deck's own thud with the clack. `offset`: into the
## kernels (platform_audio.gd _start_event); `gains`: the clack's, left and right. The voices, for
## the clack's owner to stop if it is called off: [playback, [ids]], or [].
func strike(sound, event: Dictionary, offset: float, gains: Vector2) -> Array:
	if not field.ready: return []
	var deck: Dictionary = field.deck_at(event.contact.edge, float(event.contact.s))
	if deck.is_empty() or deck.kind == Field.PANELS: return []
	var by := level()
	if by <= 0.0 or solo == "beds": return []
	var name := ("thud-%d" % posmod(int(event.variant), 3)) if deck.kind == Field.CONCRETE else ("boom-%d" % posmod(int(event.variant), 4))
	if not _hits.playing: _hits.play()
	var playback: AudioStreamPlaybackPolyphonic = _hits.get_stream_playback()
	if playback == null: return []
	_hits_until = _clock + 3.0
	strikes += 1
	var ids := []
	var trim: float = STRIKE_DB[deck.kind] + closed_db(sound) + (STRIKE_ABOARD_DB if sound._onboard() else 0.0) + linear_to_db(by)
	for side in 2:
		ids.append(playback.play_stream(stream(name + ["-left", "-right"][side]), offset, linear_to_db(maxf(.000001, gains[side])) + trim, 1.0))
	return [playback, ids]
