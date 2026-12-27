extends RefCounted
## What the instruments of a cab can show, read from the train once a frame (docs/cabs/system.md,
## "The values"). It only reads. What the game does not know is not here, and is never made up.
const Brake := preload("res://game/cab_brake.gd")
const NightLights := preload("res://game/train_night_lights.gd")
const WeatherState := preload("res://game/weather_state.gd")
const Passengers := preload("res://sim/passenger_service.gd")
const WIPERS := {off = 0.0, intermittent = 1.0, slow = 2.0, fast = 3.0}

var speed_kmh := 0.0
var order := 0.0          # the handle, -1..1
var handle := 0.0         # the same for a handle with a notch of its own for the emergency brake: -2 there
var power_order := 0.0
var grip := 0.0           # 1 while the driver holds the dead man's grip: the train moves, or power is asked for
var brake_order := 0.0    # 1 in an emergency
var brake_handle := 0.0   # 0 released, 1 full service, 2 the emergency brake
var notch := 0.0          # a tap changer or notched throttle: the notch it stands at (`notches` of the description)
var notch_way := 0.0      # 1 while it runs up, -1 down, 0 at the notch asked for
var notch_handle := 0.0   # for a wheel or handle that is not left at the notch: 0 off, 1 running down, 2 held, 3 running up
var _notch_wait := 0.0
var power := 0.0          # really given
var pull := 0.0           # now, over the greatest at a stand
var pull_kn := 0.0        # the force the simulation uses, kilonewtons
var pull_full_kn := 0.0   # with the handle right over, at this speed
var pull_max_kn := 0.0    # the greatest, at a stand
var brake := 0.0          # really on
var holding := 0.0        # 1 while a brake is on, or the train stands: for a train that holds itself at a stand
var emergency := 0.0
var horn := 0.0
var cab_lamp := 0.0
var warn := 0.0           # the cab's protection asks for attention, or brakes
var reverser := 0.0       # 1 forward, 0 middle, -1 back
var headlight := 0.0      # 0 off, 1 dim, 2 full
var wipers := 0.0         # 0 off, 1 now and then, 2 slow, 3 fast
var door_left := 0.0      # the driver's left
var door_right := 0.0
var doors_closed := 1.0
var clock := 0.0          # seconds of the day
var night := 0.0
var cars := 0.0
var cab := 1.0            # the vehicle's own cab this is: 1 front, 2 rear
var panto := 0.0          # pantographs up
var _panto_view = null
var _panto_revision := -1
var service := ""         # train number

## The names a description may use for needles, handles and lamps.
const NAMES := ["speed_kmh", "order", "handle", "power_order", "grip", "brake_order", "brake_handle", "notch", "notch_way", "notch_handle", "power", "pull", "pull_kn", "pull_full_kn", "pull_max_kn", "brake", "holding", "emergency", "horn", "cab_lamp", "warn",
	"reverser", "headlight", "wipers", "door_left", "door_right", "doors_closed", "clock", "night", "cars", "panto", "cab"]

## The notch after `delta` seconds: whole steps towards the one asked for, one each `time`. `notches`:
## {steps = 32, time = .4}. Any order for power is at least the first; the emergency brake drops them all.
func follow_notch(notches: Dictionary, delta: float, at_once: bool = false) -> void:
	if notches.is_empty(): return
	var wanted := maxi(1, roundi(power_order * int(notches.steps))) if power_order > 0.0 and emergency == 0.0 else 0
	var time := float(notches.get("time", 0.0))
	if at_once or emergency > 0.0 or time <= 0.0: notch = wanted
	_notch_wait += delta
	while notch != wanted and _notch_wait >= time:
		notch = move_toward(notch, wanted, 1.0); _notch_wait -= time
	if notch == wanted: _notch_wait = minf(_notch_wait, time)   # (the first step comes at once)
	notch_way = signf(wanted - notch)
	notch_handle = 2.0 + notch_way if wanted > 0 else 0.0

## `in_use`: this is the cab the train is driven from. In another one the handles are at rest.
## `view`, `world`, `sound`: the train's view, the railway and its sound; null when there is none.
func read(t: Train, in_use: bool = true, view = null, world = null, sound = null) -> void:
	speed_kmh = absf(t.speed) * 3.6
	emergency = 1.0 if t.emergency else 0.0
	order = clampf(t.controller, -1.0, 1.0) if in_use else 0.0
	handle = (-2.0 if t.emergency else order) if in_use else 0.0
	power_order = maxf(order, 0.0)
	grip = 1.0 if in_use and (speed_kmh > .2 or power_order > 0.0) else 0.0
	brake_order = maxf(emergency, -order) if in_use else 0.0
	brake_handle = (2.0 if t.emergency else maxf(-order, 0.0)) if in_use else 0.0
	power = Brake.power(t)
	brake = Brake.effort(t)
	holding = 1.0 if brake > .02 or speed_kmh < .2 else 0.0
	# The motors pull as hard as the wheels hold until their power is reached, less above it.
	pull_max_kn = minf(t.mass * t.max_accel, t.max_power) / 1000.0
	pull_full_kn = t.traction_acceleration() * t.mass / 1000.0 if t.speed < t.max_speed else 0.0
	pull_kn = power * pull_full_kn
	pull = pull_kn / pull_max_kn if pull_kn > 0.0 else 0.0
	warn = 0.0
	if in_use and Brake.real(t) and not (t.cab.get("warn", {}).is_empty() and t.cab.get("penalty", {}).is_empty()): warn = 1.0
	reverser = 0.0 if not in_use or t.lifecycle != "active" else 1.0
	service = t.id
	night = NightLights._night
	clock = world.clock_seconds() if world != null else 0.0
	headlight = 0.0; cab_lamp = 0.0; cars = 0.0
	if view == null: panto = 0.0; _panto_view = null
	if view != null:
		cars = view.cars.size()
		if view != _panto_view or view.panto_revision != _panto_revision:
			_panto_view = view; _panto_revision = view.panto_revision
			panto = 0.0
			for contacts: PackedVector3Array in view.panto_contacts: panto += contacts.size()
		cab_lamp = 1.0 if view.cab_lamp else 0.0
		if in_use:
			headlight = view.headlight_mode
			# A locomotive easing back onto its rake after it has run round.
			if view._run != null and view._run_eased > 0.0 and view._run_eased < 1.0: reverser = -1.0
	wipers = WIPERS.get(WeatherState.wiper_mode, 0.0) if in_use else 0.0
	horn = 0.0
	if in_use and sound != null:
		var engine = sound.get("engine")
		if is_instance_valid(engine) and is_instance_valid(engine.horn_player) and engine.horn_player.playing: horn = 1.0
	_doors(t)

## The doors as the passenger exchange has them: open on one side while it lasts.
func _doors(t: Train) -> void:
	door_left = 0.0; door_right = 0.0; doors_closed = 1.0
	if t.passengers.is_empty() or t.path.is_empty(): return
	if not t.passengers.get("phase", "") in Passengers.DOOR_PHASES: return
	doors_closed = 0.0
	# (As sim/passenger_service.gd door_state() names the side for the driver.)
	if int(t.passengers.get("side", 0)) * int(t.path[0].dir) > 0: door_right = 1.0
	else: door_left = 1.0
