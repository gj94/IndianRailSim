extends RefCounted
## Rain water on a train's body seen from outside (docs/wet-weather.md, 7 December 2026): the
## numbers the body shaders (game/shaders/train_wet.gdshaderinc, fleet_surface.gdshader), the
## drips and the spray share. Presentation only; pure sums, tested in tests/test_train_water.gd.
##
## A film of rain on a coach side runs down at a few tenths of a metre a second. The air a
## moving train drives through drags it back along the side: a rivulet slants about 15 degrees
## from the vertical at 60 km/h and about 45 at 130. Beads sit on the paint at a stand and in
## light rain, stretch from about 40 km/h and are gone by 90.

## The air speed (m/s) at which a rivulet runs at 45 degrees.
const SLANT_SPEED := 36.0
const SLANT_POWER := 1.7
const SLANT_MAX := 2.5
## Beads thin out between these air speeds (m/s).
const BEADS_FROM := 11.0
const BEADS_GONE := 25.0
## Roof draining to one corner spout of a 23 m coach (m^2).
const CORNER_ROOF := 18.8

## Tangent of a rivulet's slant from the vertical, signed as the air along the side (m/s).
## (The shaders hold the same sum: keep them alike.)
static func slant(air: float) -> float:
	return signf(air) * minf(pow(absf(air) / SLANT_SPEED, SLANT_POWER), SLANT_MAX)

## How much of a side carries running water, 0..1, by the rain (WeatherState.rain): scattered
## thin rivulets in light rain, a film with ridges in a downpour.
static func coverage(rain: float) -> float:
	return clampf(.12 + .88 * smoothstep(.1, .85, rain), 0.0, 1.0)

## What is left of the beads at an air speed (m/s).
static func beads(air: float) -> float:
	return 1.0 - smoothstep(BEADS_FROM, BEADS_GONE, absf(air))

## Rainfall (mm an hour) for a rain level 0..1: .25 light 2.5, .5 medium 10, .75 heavy 25,
## 1 a Kerala cloudburst 60.
static func mm_per_hour(rain: float) -> float:
	var levels := [0.0, 2.5, 10.0, 25.0, 60.0]
	var at := clampf(rain, 0.0, 1.0) * 4.0
	var i := mini(int(at), 3)
	return lerpf(levels[i], levels[i + 1], at - i)

## Water leaving one corner spout (litres a second): 1 mm on 1 m^2 is a litre.
static func corner_flow(rain: float) -> float:
	return mm_per_hour(rain) * CORNER_ROOF / 3600.0
