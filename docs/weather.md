# Weather (presentation only)

Settings → Graphics → LIGHT & SHADOW → **Weather**. Never changes the railway, timetable,
adhesion, braking or saves: the simulation never reads any of it (the day's replays are
unchanged). Night of 7-8 December 2026 (the monsoon pass): the levels, the shared weather
state, rain you can believe at night from the cab, sky and light, lightning, wind.
Surfaces, puddles and drips are in `docs/wet-weather.md`, windscreens and wipers in
`docs/windshield-rain.md`, sound in `docs/weather-sounds.md`.

## The levels (`game/weather.gd`)

| Level | Rain | Look |
|---|---|---|
| Clear | none | as before the monsoon work (nothing new costs anything) |
| Humid haze | none | milky distance, softer sun |
| Overcast | none | grey deck, no sun disc, ground damp |
| Light rain | .25 | fine drizzle, small slow drops; deck bright grey; wet within two minutes |
| Medium rain | .50 | steady rain; puddles form over a few minutes; the view closes in |
| Heavy rain | .75 | big drops, rain curtain in sheets, dark deck with low scud, spray off trains; lightning now and then (one strike in three minutes) |
| Stormy | 1.0 | downpour driven by 10 m/s wind gusting to 20, dark as dusk by day, the view to 600-800 m, lightning every 15 s or so |
| Monsoon (changing) | 0-1 | showers that build, hold and pass over 5-20 minutes, with dry lulls under the cloud and now and then a storm (see below) |

The old **monsoon** value (one heavy downpour, until 8 Dec 2026) loads as Heavy rain, in saved
preferences and on the development launcher (`--dev-weather=monsoon`).

Each preset scales the day-night lighting (`game/day_night.gd`): `cover`, `overcast` (grey deck,
sun disc, stars and moon hidden), `sun` (sunlight and moonlight), `ambient`, `fog` (distance
haze range; at night it closes in less, since only lamps show far off and they carry through
rain), `haze` (volumetric), `wet`, `rain`, `dark` (the deck's darkening), `wind`, `gusty`,
`strikes` (lightning a minute). The sky shader (`game/shaders/day_night_sky.gdshader`) darkens
the deck with `darkness`, adds low ragged scud under it and paler rain shafts at the horizon,
and hides stars (and in rain the moon) behind cloud.

**Monsoon (changing)** (`Weather.shower_rain(clock)`): a pure function of the railway clock, so
a save, a time skip or fast-forward meet the same showers. Every 13-minute cell may hold a
shower (four in five do): it builds over a minute or two, holds, and dies away; peaks are
mostly medium to heavy, a storm one in six, light one in five. Over two days it rains about
60-70 % of the time. The level (`WeatherState.level`) follows the rain with a little
hysteresis; the sky, light, haze and lightning follow the blend of the levels at that rate.

## The shared weather state (`game/weather_state.gd`)

Static fields any script reads (`const WeatherState := preload("res://game/weather_state.gd")`).
The writer is `game/weather_driver.gd` ("Weather" under the game, made by `weather.gd` when the
graphics options are applied); it runs before the readers each frame.

| Field | Meaning |
|---|---|
| `level` | the level the weather reads as now (the choice, or the shower's band in changing weather) |
| `choice` | the player's choice: a level or `changing` (added 8 Dec) |
| `rain` | 0..1; a level change builds or eases off over about half a minute |
| `wind`, `gust` | m/s world x/z (from the west-south-west, wandering 25 degrees); gust 0..1 over seconds |
| `wetness` | 0..1: wets within a minute or two of rain (faster in a downpour); dries over 15-25 minutes (slower at night) |
| `puddles` | 0..1: a few minutes of medium rain or more to form, about half an hour to go; never above `wetness` |
| `darkness` | 0..1, the cloud's darkening |
| `lightning` | strikes: `{at, distance, direction, brightness, bolt}`; thunder is `distance / 343` s later; entries older than 30 s go |
| `flash` | the lightning flash lighting the scene now, 0..1 (added 8 Dec) |
| `shelter` | 0 in the open .. 1 inside a tunnel, eased over about a second (added 8 Dec) |
| `wiper_mode`, `wiper_phase` | written by the windscreen code |
| `revision` | grows when `level` changes |

Showers, wetness and puddles follow the railway clock (fast-forward dries the platform faster, a
pause holds it); the rain's look, the wind and lightning follow the wall clock. A journey starts
in its weather's stride (wet ground, puddles formed); later changes ease in.

## Rain (`game/weather_rain.gd`)

- **Drops**: two boxes of GPU particles (`weather_rain_drops.gdshader`) that travel with the
  camera, set a little ahead of where it looks: a dense near box (26 m across, 26,000 drops at
  full rate) and a sparser far box (68 m, 22,000, centred 24 m ahead), hollow where the near
  one is. Drops live in
  world space (a moving train runs through them) and wrap round their box, so it never runs
  out ahead of a fast train. Bigger drops fall faster (5 m/s drizzle .. 9.6 storm); the wind
  slants them, gust bands 60-80 m apart sweep through downwind, and each sways a little.
- **Streaks** (`weather_rain_streak.gdshader`): each drop is drawn along its velocity *relative
  to the camera* over a 26 ms exposure: a short slanted dash from a standing train, long lines
  rushing at the windscreen from a fast one. Never thinner than a pixel and a fifth (thinner
  drops are drawn that wide and fainter), longer streaks fainter per pixel, so thin rain does
  not shimmer.
- **Lit, not glowing**: Forward+ clusters every omni and spot light into the streaks' pass, and
  the streak's own `light()` scatters it as a drop does, strongest looking into the light,
  again with the light behind you (the glint down a headlight beam). The sky's light is passed
  in by day. So at night only lit rain shows: the headlight's cone, platform and street lamps,
  another train's lamps, a lightning flash. Unlit drops against a black sky add almost nothing.
- **Under roofs**: a heightfield collider (`GPUParticlesCollisionHeightField3D`, 84 m square,
  512 texels, re-taken when the camera is 14 m from its middle) stops drops on the ground,
  platforms, canopies, roofs and the hill over a tunnel. Inside a cab or coach the rain also
  stops at the vehicle's own outline (from its meshes), so it shows through the windscreen and
  windows right up to the glass and never falls through the cab.
- **Splashes** (`weather_rain_splash.gdshader`, `weather_splash_draw.gdshader`): probes start
  under everything at the bottom of the collider; on their first step the collider says how far
  below the top surface they are and they move up onto it (ground, ballast, a platform, a
  canopy, a train's roof) and splash there for 0.3 s: a thin crown and droplets on parabolas.
  Up-facing surfaces only, within 13 m, never under a roof.
- **Rain curtain** (`weather_rain_curtain.gdshader`): a world fog volume adds tall sheets of rain
  drifting on the wind to the volumetric haze in medium rain and heavier. Lit by the scene's
  lights through the volumetric fog.
- **Headlight beams** (`game/weather_beams.gd`, `weather_beam.gdshader`): for the four nearest lit
  headlights, a cone round the beam whose shader works out the light the rain scatters along
  each view ray (entry and exit exactly, the exit stopped by the depth buffer, the 1/r^2
  integral in closed form, so the glow is strongest in the first metres of the beam and fades
  ahead). The lit rain right in front of your lamps, the glare round an oncoming train. At
  night, in rain only.
- **Spray** (`game/weather_spray.gd`, `weather_spray.gdshader`, `weather_spray_draw.gdshader`):
  for the three trains nearest the camera at speed in medium rain or heavier, mist off the
  bogies of the cars nearest the camera, dragged along behind the train for a moment, spreading
  and drifting off on the wind.

### Rain and temporal anti-aliasing (`game/weather_rain_taa.gd`)

Godot's TAA (taa_resolve, after Spartan Engine) blends a sixteenth of the new frame into the
history and less where they differ much ("reduce flickering"); transparent things write no
motion. A raindrop is somewhere else every frame, so under the game's default TAA rain showed
at about 1 % of its brightness: invisible. The rain's shaders therefore mark their pixels:
subtractive blending of negated light with an alpha of 1.5 adds the same light and drives the
colour buffer's alpha below zero (nothing else does: opaque surfaces leave 1, the sky 0, additive
things more). A post-transparent compositor effect on the camera gives those pixels a motion
vector that reprojects off the screen, so TAA takes this frame's colour there and works as
before everywhere else. Only while it rains and TAA or FSR 2 is on. The lightning channel is
drawn the same way. Any other effect can opt in: `render_mode blend_sub,
ambient_light_disabled`, ALPHA 1.5 where it should be seen, ALBEDO and EMISSION scaled by
-value/1.5, `DIFFUSE_LIGHT -=` in `light()`.

### Findings worth knowing (Godot 4.7.2, Direct3D 12)

- `smoothstep(e0, e1, x)` with `e0 > e1` returns garbage, including negative values (the
  rain's first streaks drew black). Write `1.0 - smoothstep(e1, e0, x)`.
- `PROJECTION_MATRIX[1][1]` is negative here: take `abs()` before working out a pixel's size.
  (`game/shaders/scenery_frond.gdshader` does not.)
- A custom particle shader gets heightfield collisions (`COLLIDED`, `COLLISION_NORMAL`,
  `COLLISION_DEPTH`); move out with `TRANSFORM[3].xyz += COLLISION_NORMAL * COLLISION_DEPTH`
  (the normal comes out pointing down for a floor, the depth negative).

## Sky, light and lightning

- `darkness` darkens the deck (heavy: about half, stormy: about a third of an overcast sky's
  brightness) and everything it lights, with ragged scud under it overhead and paler rain
  shafts at the horizon; the distance haze takes the deck's grey. No stars or moon in rain.
- **Lightning** (`game/weather_lightning.gd`): Stormy about 4 strikes a minute, Heavy one in
  three minutes, changing weather by its storms. Mostly far (two in three beyond 3 km, one in
  twenty within a kilometre); one in three shows a channel to the ground, the rest are sheet
  lightning in the cloud. A strike flickers: a faint leader, a bright first stroke, one to three
  more 40-120 ms apart, an afterglow. For those few frames: one shadowless DirectionalLight3D
  (kept out of global illumination) from the strike's side of the sky lights the land, trains,
  rain and haze; `day_night.set_flash()` lifts the ambient light (from inside a cab or coach
  both are turned down, since they reach the inside as if it had no roof); an additive dome just inside the far plane (`weather_lightning_sky.gdshader`)
  lights the cloud round the strike and draws the channel (jagged, two branches, never thinner
  than a pixel and a half). The sky's cached cubemap is not touched. Each strike is appended to
  `WeatherState.lightning` for the thunder.

## Wind

`WeatherState.wind` and `gust` slant and swing the rain and drive the spray and the curtain.
Vegetation does not sway with it yet: `scenery_foliage.gdshader` and the scanned-leaf shader
take a per-material `wind_strength`, not a global; a `global uniform vec4 weather_wind` in
`project.godot` and a line in each would do it (not done: scenery files belong to others).

## Cost (RTX 4090 Laptop, 1440p, High with TAA, 8 Dec 2026)

In the game, WAP-7 cab at night (L056 at 21:10, the railway held, each level measured for 3 s),
everything of the monsoon work together (rain, wet surfaces, glass, sound): clear 9.74 ms GPU,
light 9.70, medium 10.63 (+9 %), heavy 11.01 (+13 %), stormy about +4-15 % (noisy runs; other
windows were rendering). 18 more draw calls, 0.5 M more primitives. Main thread: 0.14-0.31 ms
a frame for the weather's nodes while it rains; in clear weather the driver alone (wetness
drying, wind), with lightning idle. Lab (`tools/weather_look.gd --gpu`) at Ernakulam Junction
at 22:00: clear 6.13 ms, stormy 6.97 ms. The heightfield collider is re-taken only when the
camera has moved 14 m from its middle (about twice a second at 100 km/h).

## Development

- `tools/weather_look.gd`: the weather at one place without a journey (as `tools/look.gd`),
  levels in turn, cab / head-out / platform / sky views, a cab film at a speed, a forced strike,
  `--gpu` per level.
- Game flags (with the development launcher, `docs/dev-launcher.md`):
  `--weather-capture=<folder>` (`-after`, `-frames`, `-every`), `--weather-strike=<s>`,
  `--weather-ab=clear,stormy` (GPU A/B, prints `WEATHERAB`), `--weather-tune=key=value,...`
  (streak and splash shader parameters), `--weather-parts=near,far,splash,curtain,spray,beams`,
  `--weather-taa-debug` (marked pixels magenta), `--weather-log` (strikes).
- Tests: `tests/test_weather.gd`, `tests/test_weather_levels.gd`.
