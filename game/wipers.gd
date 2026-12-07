extends RefCounted
## Windscreen wipers of the cab you are in: mode, motion and the automatic choice
## (presentation only; game/windshield_rain.gd drives it, WeatherState carries it to sound).
##
## Modes as the driver's switch has them: off, intermittent, slow, fast. One cycle is out
## and back; `phase` 0..1 goes through it (0 and 1 parked at the bottom), as
## WeatherState.wiper_phase. The blades move on a crank-like sine profile: slow at the ends,
## fastest in the middle of the sweep. Switched off mid-stroke they finish the cycle and park.
const MODES := ["off", "intermittent", "slow", "fast"]
const LABELS := {"off": "Off", "intermittent": "Intermittent", "slow": "Slow", "fast": "Fast"}
## Seconds for one full cycle (out and back). Loco wiper motors run about 40 and 65 cycles
## a minute on their two speeds; intermittent is one slow cycle, then a pause.
const PERIOD := {"intermittent": 1.6, "slow": 1.5, "fast": 0.92}
const PAUSE := 5.0

## The setting: "auto" or one of MODES. Auto follows the rain (and is what the AI driver uses).
var choice := "auto"
## The mode running now (auto resolved).
var mode := "off"
var phase := 0.0
## Seconds parked since the last cycle (intermittent pause).
var _rest := 0.0
## Cycles completed (each return to park adds one): for tests and the drops' stroke bookkeeping.
var cycles := 0

## Mode the automatic switch picks for a rain rate (0..1) and speed (m/s), with hysteresis
## around the current mode so it does not hunt in a shower that hovers at a threshold.
static func auto_mode(rain: float, speed: float, current: String = "off") -> String:
	# Water reaching the glass grows with speed (the train drives into the rain).
	var load := rain * (1.0 + speed / 25.0)
	var up := {"off": 0.04, "intermittent": 0.30, "slow": 0.90}
	var down := {"intermittent": 0.02, "slow": 0.22, "fast": 0.70}
	var level := MODES.find(current)
	if level < 0: level = 0
	# Step up while above the next threshold, down while below this mode's floor.
	while level < 3 and load > float(up[MODES[level]]): level += 1
	while level > 0 and load < float(down[MODES[level]]): level -= 1
	return MODES[level]

## Next setting in the switch order used by the key and pad: auto, off, intermittent, slow, fast.
static func next_choice(current: String, step: int = 1) -> String:
	var order := ["auto", "off", "intermittent", "slow", "fast"]
	var i := order.find(current)
	return order[posmod((i if i >= 0 else 0) + step, order.size())]

## Advances the wipers by `delta` seconds. `automatic`: the AI drives (auto choice applies).
func update(delta: float, rain: float, speed: float) -> void:
	var wanted: String = choice if choice != "auto" else auto_mode(rain, speed, mode)
	# A switch to intermittent wipes at once, then pauses.
	if wanted == "intermittent" and mode != "intermittent": _rest = PAUSE
	mode = wanted
	if mode == "off":
		# Finish the stroke and park.
		if phase > 0.0:
			phase += delta / PERIOD.slow
			if phase >= 1.0:
				phase = 0.0; cycles += 1
		_rest = 0.0
		return
	if phase == 0.0 and mode == "intermittent":
		_rest += delta
		if _rest < PAUSE: return
		_rest = 0.0
	phase += delta / float(PERIOD[mode])
	if phase >= 1.0:
		cycles += 1
		if mode == "intermittent": phase = 0.0
		else: phase = fmod(phase, 1.0)

## 0 parked .. 1 at the far end of the sweep (sine profile of a crank linkage).
static func sweep(p: float) -> float:
	return 0.5 - 0.5 * cos(TAU * p)

func label() -> String:
	if choice == "auto": return "Auto (%s)" % LABELS[mode].to_lower()
	return LABELS[choice]
