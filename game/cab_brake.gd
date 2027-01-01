extends RefCounted
## The brake of a train driven by hand: it builds up and comes off over seconds, longer for a
## long train, instead of at once (docs/disruptions/brakes.md). Arithmetic only; what is kept
## between two steps lies in the train's own `cab` (sim/train.gd) and is saved with it.
##
## The force is counted in full service brakes: 0 none, 1 full service, and the emergency brake
## as much more as the train's emergency deceleration is over its service one. How hard a full
## brake is stays the train's own (service_decel, emergency_decel): only the time is new.
## The times are assumed, from general knowledge of the kinds of brake; see the notes.

## Air brake (a locomotive and its coaches): the order runs down the brake pipe, and a longer
## train has more air to let out and to fill again.
const AIR := "air"
## Electro-pneumatic (MEMU, EMU, DEMU): the order reaches every car at once by wire.
const WIRED := "wired"
## Electric braking blended with electro-pneumatic (Vande Bharat): quick, and quick to release.
const ELECTRIC := "electric"
const NAMES := {air = "Air brake", wired = "Electro-pneumatic brake", electric = "Electric brake"}

const SERVICE_WAVE := 200.0        # m/s along the brake pipe
const EMERGENCY_WAVE := 270.0

static func kind(t: Train) -> String:
	var choice := t.stock_kind.trim_prefix("ported:")
	if choice in ["vb8", "vb16", "vb8o", "vb16o"]: return ELECTRIC
	if choice in ["memu", "memu3", "emu", "emu_chn", "demu"]: return WIRED
	return AIR

## {lag: seconds until the order has reached the middle of the train, fill: from nothing to
## full service, release: from full service to nothing, em_lag, em_fill: the emergency brake}
static func times(t: Train) -> Dictionary:
	match kind(t):
		ELECTRIC: return {lag = .2, fill = 1.5, release = 2.0, em_lag = .2, em_fill = 1.2}
		WIRED: return {lag = .3, fill = 2.5, release = 4.0, em_lag = .3, em_fill = 1.5}
	return {lag = t.length * .5 / SERVICE_WAVE, fill = 3.0 + t.length / 150.0, release = 5.0 + t.length / 80.0,
		em_lag = t.length * .5 / EMERGENCY_WAVE, em_fill = 3.0 + t.length / 300.0}

## The emergency brake, in full service brakes.
static func emergency_force(t: Train) -> float:
	return t.emergency_decel / t.service_decel

## Moves the force towards `wanted` for one step. `cab.reach` is the share of the train the
## latest change has reached: a new application, or a release, starts again from the front.
static func move(t: Train, cab: Dictionary, wanted: float, emergency: bool, dt: float) -> void:
	var force: float = cab.force
	var way := 0 if absf(wanted - force) < .0001 else (1 if wanted > force else -1)
	if way == 0: cab.force = wanted; cab.reach = 0.0; cab.way = 0; return
	if way != int(cab.way): cab.way = way; cab.reach = 0.0
	var time := times(t)
	var lag: float = time.em_lag if emergency else time.lag
	cab.reach = minf(1.0, cab.reach + dt / maxf(.001, 2.0 * lag))
	var rate: float
	if way < 0: rate = 1.0 / time.release
	elif emergency: rate = emergency_force(t) / time.em_fill
	else: rate = 1.0 / time.fill
	cab.force = move_toward(force, wanted, rate * cab.reach * dt)

## Metres to a stand on level track from speed `v` with the brake at `force` now and the full
## service (or emergency) brake ordered this moment. Running resistance is left out, so the
## answer is a little long, never short (tests/test_cab_brake.gd).
static func stop_distance(t: Train, v: float, force: float, emergency: bool) -> float:
	if v <= 0.0: return 0.0
	var time := times(t)
	var full := emergency_force(t) if emergency else 1.0
	var a: float = t.service_decel
	if force >= full: return v * v / (2.0 * a * full)
	# Nothing new for `lag` seconds, then a straight build-up.
	var lag: float = time.em_lag if emergency else time.lag
	var held := a * force
	if held * lag >= v: return v * v / (2.0 * held)
	var d := v * lag - .5 * held * lag * lag
	v -= held * lag
	var rate: float = a * (full / time.em_fill if emergency else 1.0 / time.fill) # m/s³
	var build := (a * full - held) / rate
	var stopping := (sqrt(held * held + 2.0 * rate * v) - held) / rate
	var span := minf(build, stopping)
	d += v * span - held * span * span * .5 - rate * span * span * span / 6.0
	if stopping <= build: return d
	v -= held * span + .5 * rate * span * span
	return d + v * v / (2.0 * a * full)

## Whether the train's brake is this one (driven by hand, or being brought to order after it).
static func real(t: Train) -> bool:
	return t.cab.has("force") and (not t.automatic or t.cab.has("incident") or t.cab.get("tripped", false))

## How hard the train really brakes, 0..1 of full service: for the gauges, the sparks and the
## sounds. A train the computer drives answers its handle at once, as it always has.
static func effort(t: Train) -> float:
	if real(t): return clampf(float(t.cab.force), 0.0, 1.0)
	return 1.0 if t.emergency else clampf(-t.controller, 0.0, 1.0)

## The power the motors really get, 0..1: none while the emergency brake, or the protection's,
## is on, or the engine has none to give (a dead overhead line, an engine that failed), wherever the handle is.
static func power(t: Train) -> float:
	if t.max_power <= 0.0 or t.emergency or (real(t) and not t.cab.penalty.is_empty()): return 0.0
	return maxf(t.controller, 0.0)

## What the motors work at, for their sound: power as above, below 0 the brake.
static func drive(t: Train) -> float:
	if not real(t): return t.controller if t.max_power > 0.0 else minf(t.controller, 0.0)
	var given := power(t)
	return given if given > 0.0 else -effort(t)
