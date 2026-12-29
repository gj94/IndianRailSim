# Clock-driven daylight and night

The sky, sun, ambient illumination and fog now follow the railway's local clock.
Dawn and dusk blend continuously; the sun moves from east to west, and night
has a dim sky, stars and moonlight. Pausing freezes the lighting. Fast forward,
saved games and time skips use the same simulation clock.

This is a representative tropical equinox at 9.6° N, with solar noon at 12:20,
sunrise around 06:20 and sunset around 18:20. Each day repeats. It does not model
calendar dates, seasonal variation, weather or real lunar phases.

## Lighting and performance

- `sim/daylight.gd` calculates a pure lighting sample; it has no scene or clock
  mutation. `game/day_night.gd` applies that sample on the presentation thread.
- The sky is worked out in its shader; the Poly Haven sky photograph is no longer drawn. The
  custom sky adds twilight and night without animated noise. Its 256-pixel
  lighting cubemap uses incremental updates. Ordinary updates require five
  simulated seconds and are capped at twice per real second; a paused sky stays
  cached. Large clock jumps and time-skip completion refresh immediately.
- Canopy lamps follow existing platform datums, including the footbridge gaps.
  Forecourt lamps use existing station lamp-column positions. Two instanced
  draws show at most 96 fixtures within 280 m. A pool of at most 24 shadow-free
  lights illuminates nearby platforms and forecourts at night, fading by 130 m.
  Unloaded/hidden station chunks have no fixtures or lights. Floating-origin
  rebasing keeps these aligned with the station geometry.
- VRLR's separately authored open shelters are excluded from the generic canopy
  placement until their individual roof datums are surveyed.
- Domestic windows now emit warm or cool light, with a deterministic occupancy
  rhythm that decreases overnight. Existing authored glass and closed wooden
  shutters retain their daytime PBR inputs. Geometry-derived eight-view masks
  keep distant impostor windows lit too; mapped buildings carry per-window
  occupancy seeds. Shop glassware is excluded from emission.
- Porch fixtures are instanced (up to 224 nearby), with eight persistent,
  shadow-free local lights. Slots fade before retirement and retain their house
  identity as distance ordering changes. Scenery streaming/origin shifts update
  the fixtures; hidden chunks cannot leave orphan lights. Remote buildings use
  material emission without one dynamic light per home. These are artistic
  residential lighting patterns, not surveyed electrical/window inventories.
- Moonlight never adds a directional shadow pass. Graphics shadow preferences
  remain respected. Leading train headlights reach 180 m; reversed formations
  retain the existing leading-end selection. Existing local cab/coach lights
  keep onboard views readable without lighting every simulated passenger.
- The time-skip worker does no lighting work. After joining it, the main thread
  restores destination lighting before the next rendered frame.

The Godot references explain [sky invalidation and cubemap passes](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/sky_shader.html),
[incremental radiance updates](https://docs.godotengine.org/en/4.7/classes/class_sky.html)
and [light distance fading](https://docs.godotengine.org/en/4.7/classes/class_light3d.html).

## Clouds with bodies (28 December 2026)

Fair-weather clouds are bodies now: flat grey bases about 900 m up, lit tops, high thin ice cloud far above.
They drift with the wind, grow, stand and dissolve, and their shadows pass over fields, track and train. The
old sky had a fixed dome of noise that never moved.

**One map says it all** (`assets/sky/cloud_map.res`, 20 km square, repeating; made by
`tools/sky/make_cloud_noise.mjs` and `tools/sky/pack_cloud_noise.gd`). It holds the ground each cloud stands
on, when its life begins and how tall it gets. A cloud lives 25 minutes of railway clock: it grows for a
third, stands, then goes in shreds. The sky, the dimmed sun and the shadows on the land all read this map
(`game/sky_clouds.gd`, `game/shaders/sky_cloud_shape.gdshaderinc`), so they agree.

- **How much**: from the weather's `cover` and the hour (`amounts`). Few at dawn, built up by noon, most in
  mid-afternoon, flat again towards evening. More cover first gives more and bigger clouds, then a broken
  sheet that closes over them. Under a closed deck (overcast, all rain) there are none, no shadow is cast and
  nothing is computed: no sunshine comes out of a closed sky.
- **Wind**: with showers on the map the clouds move as the showers do; else with the weather's wind, a little
  faster than on the ground. A pause holds them. A skip of the clock puts them at once where they belong.
  In fast-forward the pictures of them are made sooner, down to one in .4 s, so that they do not shear. A cut to
  another view makes a new one in six frames.
- **The picture** (`game/shaders/sky_cloud_bake.gdshader`): the whole sky is walked through once, as a
  4096 x 512 picture, a strip or two of 16 pixels a frame, a new picture every three seconds. The sky shader shows the last two,
  each moved on by how far the air and the eye went since, and fades between them. The picture holds light
  shares, not colours, so dawn and dusk need no new one. At any window size a pixel costs the same few reads.
- **Shape**: heads of three sizes (about 650, 300 and 130 m) are in the map; noise in the walk tears their edges.
  Clouds go on into the haze to 60 km and are lost there. From high up the sky shader also carries the land on,
  sinking into the haze, from where the drawn land ends to the horizon.
- **Colour**: worked out in the sky shader. A low sun lights them deep orange to red, also from below once it is on the
  horizon; what it does not reach keeps the blue-violet of the sky.
- **Light** (`sunlit`): the sun at the camera dims to as little as 15 % and returns over some seconds. The
  sky's light on the world stays: a cloud's shadow is blue-grey, not black.
- **Shadows on the land** (`game/shaders/sky_cloud_shade.gdshader`): Godot has no pattern for a sun lamp, so a
  full-screen pass multiplies the land away from the camera by the light there over the light here (1 at the
  camera). It leaves out the signals' lenses (they mark themselves in the stencil) and fades with the haze.
  Not drawn with no sun, at night or under a closed sky. A sun under about 4 degrees casts no single shadows.
- **Nothing dirties the sky's own material**: what moves goes in shader globals (`sky_cloud_*`). A changed
  sky material would make the engine draw the light of the sky anew. The cubemap that lights the world shows
  the clouds of its last ordinary update, so the light does not pump.

Cost (RTX 4090 Laptop, 4K, High with TAA, cab on the open line at 12:30, one run, clouds on and off in turn):
clear 11.63 against 11.28 ms (+.35), out of a coach +.38, scattered showers 13.62 against 13.36 (+.26), heavy rain
12.34 against 12.32 (+.02; measured before the last work on the shapes, which rain never draws).
On the main thread .1 to .3 ms a frame.

What falls short: a cloud's body is one height over each place, so there are no overhanging towers; edges
right overhead are softer than real ones; the shade pass darkens lamps and windows with the land (by day only).

`TRAIN_GAME_CLOUDS=0` turns them off. `tools/sky_lab.gd` shows the sky over a plain in seconds;
`tools/sky_scene.gd` shows it over the real land, films it and measures it.

## Eyes that adapt (28 December 2026)

The exposure of the picture was fixed. Now it follows where the eye is (`game/eye_light.gd`), from what the game
knows. The picture is never read back from the graphics card.

| Where, by day | Stops up |
| --- | --- |
| In the open | 0 (as before) |
| Under a passing cloud | up to .10 |
| The half hour round sunrise and sunset | up to .42 (a real eye still sees verge and ballast then) |
| In a cab or coach | .18 |
| In a tunnel | .50, the most there is |
| At night, anywhere | 0 (as before: nights are not lifted) |

Into the light it settles within about a second, into the dark over some four. So the far mouth of a tunnel is
bright from inside, the first second outside is too bright, and then it settles. A jump of the eye (another
cab, a load) takes the new value at once. Trees, bridges, station roofs and passing trains do not count, so nothing pumps. `TRAIN_GAME_EYES=0` turns it off.

What falls short: with half a stop at most, and the soft shoulder of the picture's tone curve, the tunnel mouth is
brighter but does not dazzle. A tunnel by day without a headlight is still black.

## Towns on the night sky (28 December 2026)

A low warm dome stands over each bigger town at night (`game/town_glow.gd`, `game/shaders/town_glow.gdshaderinc`).
The towns are the ones the game knows: the stations, by their platforms. Halts and villages show none.

- In the open air the dome is low and wide, half gone a few degrees up. Haze makes it stronger.
- Under a closed, low cloud there is also a patch of light on the cloud's underside over the town. Rain between
  dims both.
- It thins with distance and is gone at 32 km. After midnight it is about half as strong.
- From high up it goes on down to the edge of the drawn land, with the haze.
- It is only drawn on the sky. The land gets no more light from it, so nights are not lifted.

Where the towns are from here goes in a small texture, renewed a few times a second. The sky's material is not touched.

What falls short: a town's size is guessed from its platforms, and it is one round spot, not the streets it has.

Cost of the three together (clouds, eyes, this), all on against all off in one run, RTX 4090 Laptop, 4K, High with TAA,
between AMPA and TZH, milliseconds of graphics time (median):

| | 12:30 | 21:00 |
| --- | --- | --- |
| Clear, cab | 11.62 / 11.26 | 10.20 / 10.04 |
| Clear, out of a coach | 9.14 / 8.76 | 8.10 / 7.95 |
| Scattered, cab | 13.47 / 13.26 | 11.81 / 11.60 |
| Overcast, cab | 11.90 / 11.86 | 10.79 / 10.70 |
| Heavy rain, cab | 12.68 / 12.68 | 11.86 / 11.75 |

## Validation and development-PC observations

`tests/test_day_night.gd` covers sunrise/sunset direction, midnight rollover,
saved-clock restoration, continuous bounded transitions, paused-sky caching,
clock jumps, graphics presets, light budgets, streaming and origin shifts.
The full suite passes **558 tests, zero failures**. `tools/check_time_skip.gd`
passes **33 native checks with four simulation workers**, including that the
live game's destination sky is ready before rendering resumes. Both test runs
have empty stderr.

`tools/check_day_night.gd` captures eight native views of the paused five-train
fixture: 91 vehicles and 5,580 passengers. It passed 23 checks with empty stderr.
The images were inspected for readable platforms, cab instruments and passenger
interiors. Raw results and selected captures are in
`art/performance/day-night-2026-10-11/`.

Godot 4.7.2, Ryzen 7 7840HS / Radeon 780M, High, actual 1600×900, uncapped:

| View | Median frame time | p95 | Median GPU time | Active station lights |
| --- | ---: | ---: | ---: | ---: |
| Platform, 12:00 | 34.04 ms | 34.64 ms | 32.81 ms | 0 |
| Platform, 18:15 | 43.07 ms | 44.81 ms | 41.83 ms | 24 |
| Platform, 22:00 | 25.66 ms | 27.19 ms | 24.41 ms | 24 |
| Platform, 06:12 | 25.51 ms | 26.56 ms | 24.53 ms | 24 |
| Cab, 22:00 | 40.46 ms | 42.19 ms | 39.12 ms | 0 |
| Passenger, 22:00 | 44.54 ms | 45.92 ms | 43.16 ms | 0 |
| Five-train overview, 22:00 | 35.83 ms | 37.38 ms | 34.79 ms | 0 |
| Five-train overview, 12:00 | 46.06 ms | 48.13 ms | 44.69 ms | 0 |

These are short paused visual/performance observations, not timetable audits or
a controlled historical A/B. Window focus was not recorded. Night was cheaper
than midday in these views with the sun's shadow pass inactive; sunset was
more expensive with both grazing sun shadows and local lighting. The overview
is beyond the platform light pool. Do not infer performance on the target
i9-13980HX / RTX 4090 Laptop or assume all night scenes are cheaper.

To reproduce from source (Dummy audio checks state only):

```powershell
& .local/godot/Godot_v4.7.2-stable_win64_console.exe --path . --windowed --resolution 1600x900 --audio-driver Dummy --script res://tools/check_day_night.gd
```

## Playtest

1. Use Menu → Skip forward to time, choose 18:15, then resume with AI driving.
   Inspect the warm sunset, changing shadows and platform lamps.
2. Skip to 22:00. Check the pilot, passenger and nearest-platform free cameras.
   Signals, headlights, cab instruments and nearby platform paving should be
   visible while the unlit landscape is dark. If your service has finished,
   skip returns you to a platform; select an active evening service in Dispatch
   to inspect its onboard views.
3. Pause for a minute: lighting must remain still. Resume at ×32 and watch dawn
   after skipping to the following morning around 06:20.
4. Save at night, skip to daylight, then load that save. Night should return
   immediately along with the saved clock and camera.
5. Turn shadows off in Graphics settings, skip between day/night, and verify
   that the preference remains off. Walk/reposition along a station and check
   that lamps stay attached to roofs and posts through camera/origin changes.

R30 introduced the day/night cycle. R31 adds residential window emission,
distant window masks and the bounded porch-light pool. The overnight native
house checks passed 30 assertions; the complete regression suite passed 590.
See [performance.md](performance.md) for the new development-PC measurements
and their limits.

## Stationary shadow stepping — 20 October 2026

Direct sunlight previously shared the sky's five-simulation-second refresh gate.
This moved its shadow map in discrete steps even with a stationary train and
camera. Direct sun/moon transforms now follow every changed simulation clock;
paused clocks do no work. Sky radiance and window materials retain the existing
bounded refresh, and skip/load changes still apply immediately.

The fixed-camera WAP-7 fixture (`tools/check_stationary_shadows.gd`) isolates
external overhead casters from streaming, vehicle motion and wind. Across 81
samples over 20 simulated seconds, the old light moved only four times; the
new light moves on all 80 changed clocks. Its largest sampled direction step
falls from 0.000364 to 0.0000182. Peak frame difference in the body crop falls
from 0.193 to 0.120 on an 8-bit scale, but mean difference rises from 0.009 to
0.106 because shadows now change continuously. Fine raster shimmer remains;
this is evidence for removing periodic jumps, not proof of eliminating every
shadow artifact. Disabling contact-hardening gave no meaningful improvement
and is not adopted. Paused light transforms remain exact. Tests used the
Radeon 780M development PC, not the target RTX 4090 Laptop.

Godot documents incremental sky radiance updates across multiple frames:
[Sky process modes](https://docs.godotengine.org/en/stable/classes/class_sky.html).
We keep that expensive path separate from direct illumination.
