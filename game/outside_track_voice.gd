extends RefCounted
## The voice of the track heard from outside a train (a platform, the free camera),
## matched to a recording of an ICF train passing a rail joint at 90 km/h, 2 m away
## (the user's clip, 1 December 2026; docs/enhanced-audio.md). The approved impact
## bank and rolling loops are unchanged: this shapes them on the shared RailImpacts
## and RailRolling buses, and only while the listener is outside, so every onboard
## perspective sounds as before.
##
## Against that recording the game's clack was a short, dull thump: 10 to 17 dB too
## little above 6 kHz and too much below 300 Hz; its rolling lacked the hiss above
## 8 kHz. With these two EQs both match the recording within about 3.5 dB per third
## octave, and the clack's 10 dB fall went from 7 ms to 26 (the recording: 34).
## A compressor and a reverb ring were tried for the rest and dropped: they smeared
## a passing train's clacks into one another and lost its rhythm.

## EQ21 bands (Hz): 22 32 44 63 90 125 175 250 350 500 700 1k 1.4k 2k 2.8k 4k 5.6k 8k 11k 16k 22k
const IMPACT_EQ := [-6.0, -6.0, -6.0, -6.0, -6.0, -7.0, -12.0, -15.0, -9.0, -3.0, -1.5, 0.0, 0.5, 2.0, 4.5, 7.5, 9.5, 12.0, 19.0, 21.0, 0.0]
const ROLLING_EQ := [-10.0, -10.0, -10.0, -10.0, -10.0, -10.0, -10.0, -10.0, -7.0, -4.0, -1.5, 0.0, -1.0, -2.0, -4.0, -7.0, -7.0, -6.0, -1.0, 11.0, 0.0]
## Aboard, the clack keeps that EQ's shaping up to 3 kHz but not its treble lift: the lift
## is the crack heard 2 m from the rail, and the coach's closure filter is too gentle to
## take it out again (with it, a sealed AC coach's clacks rose 6 dB, a sleeper's 11).
const IMPACT_EQ_ABOARD := [-6.0, -6.0, -6.0, -6.0, -6.0, -7.0, -12.0, -15.0, -9.0, -3.0, -1.5, 0.0, 0.5, 2.0, 4.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
const TAG := "outside_track_voice"
static var _outside := -1

## Switches the voicing; cheap when nothing changes. The clack EQ is the clack's own
## character, so it applies wherever the listener is (`source`; aboard, the coach's
## closure filters it further as before). The rolling EQ only outside: aboard, the
## rolling sound is mostly what comes up through the floor.
static func apply(outside: bool, source: bool = true) -> void:
	var want := (1 if outside else 0) + (2 if source else 0)
	if want == _outside and _ready():return
	_outside = want
	_bus("RailImpacts", IMPACT_EQ, source and outside)
	_bus("RailImpacts", IMPACT_EQ_ABOARD, source and not outside, "eq_aboard")
	_bus("RailRolling", ROLLING_EQ, outside)

static func _ready() -> bool:
	for name in ["RailImpacts", "RailRolling"]:
		var index := AudioServer.get_bus_index(name)
		if index >= 0 and _find(index, "eq") < 0:return false
	return true

static func _find(index: int, kind: String) -> int:
	for i in AudioServer.get_bus_effect_count(index):
		var effect := AudioServer.get_bus_effect(index, i)
		if effect.resource_name == TAG + ":" + kind:return i
	return -1

static func _bus(name: String, gains: Array, on: bool, kind: String = "eq") -> void:
	var index := AudioServer.get_bus_index(name)
	if index < 0:return
	var eq := _find(index, kind)
	if eq < 0:
		var effect := AudioEffectEQ21.new();effect.resource_name = TAG + ":" + kind
		for band in gains.size():effect.set_band_gain_db(band, gains[band])
		AudioServer.add_bus_effect(index, effect);eq = AudioServer.get_bus_effect_count(index) - 1
	AudioServer.set_bus_effect_enabled(index, eq, on)
