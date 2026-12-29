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
| Light rain | .25 | fine drizzle, small slow drops; deck bright grey; wet within two minutes; visibility 9 km |
| Medium rain | .50 | steady rain; puddles form over a few minutes; the view closes to 4 km |
| Heavy rain | .75 | big drops, rain curtain in sheets, dark deck with low scud, spray off trains; clear close by, a pale wall by 1.8 km; lightning now and then (one strike in three minutes) |
| Stormy | 1.0 | downpour on a 5.5 m/s wind gusting to about 9, dark as dusk by day, a white-grey wall by 900 m, lightning about once in 45 s |

**Sun under rain cloud (28 December 2026).** Rain cloud lets next to no direct sun through. Heavy
rain used to keep 8 % of it, enough for sharp shadows of people and roofs. Now light rain keeps 12 %
(a weak shadow while the sun finds a gap), medium 6 %, heavy 2.5 % and stormy 1 %. The light of the
grey sky is raised in turn, so a floor by day is within about 2 % of what it was (measured at
Kottayam and on the open line). Both move with the weather like every other value of a level.

**The ambient light does nothing near the camera.** With global illumination on (SDFGI, the normal
case) the engine puts that in place of the environment's ambient light within some 130 m of the eye.
SDFGI reads the sky, not `ambient_light_energy` or `ambient_light_color`. Shown at 22:00 on the open
line: a white ambient colour at .5 gave the ground 0 of 255 with GI on and about 45 with GI off. So
whoever wants to change the light on the land must change the sky, a lamp or `sdfgi_energy`
(`day_night.gd` raises that by day in rain with `weather.ambient`). The ambient part of a lightning
flash has the same limit; it was not looked at.

**Cloudy nights (28 December 2026).** The open line away from the headlight was black under cloud:
the night sky is so dark that dark wet ground makes less than one step of 255 of it, and the moon
does not come through. A closed deck now carries the light of the towns (`town_light()`: some of it
everywhere, more within a few kilometres of a station, by its platforms). The cloud glows faintly
grey-brown, and the lamp that is the moon on clear nights shines weakly straight down, without shadow
or shine. Open country comes to about 5 of 255, trees and sky can be told apart, station floors get
about 5 % brighter. All of it is set by eye, not measured on a real night.
| Monsoon (changing) | 0-1 | showers that build, hold and pass over 5-20 minutes, with dry lulls under the cloud and now and then a storm (see below) |

The old **monsoon** value (one heavy downpour, until 8 Dec 2026) loads as Heavy rain, in saved
preferences and on the development launcher (`--dev-weather=monsoon`).

Each preset scales the day-night lighting (`game/day_night.gd`): `cover`, `overcast` (grey deck,
sun disc, stars and moon hidden), `sun` (sunlight and moonlight), `ambient`, `fog` (distance
haze range; at night it closes in less, since only lamps show far off and they carry through
rain), `haze` (volumetric), `wet`, `rain`, `dark` (the deck's darkening), `wind`, `gusty`,
`strikes` (lightning a minute), `visibility` (metres, below). The sky shader (`game/shaders/day_night_sky.gdshader`) darkens
the deck with `darkness`, adds low ragged scud under it and paler rain shafts at the horizon,
and hides stars (and in rain the moon) behind cloud.

**Monsoon (changing)**, until the evening of 8 Dec 2026; since then the choice `changing` is the
Active monsoon preset of the weather over the whole map (below, "The weather field") and this
single-place monsoon (`Weather.shower_rain(clock)`) is kept only for its tests. It was a pure function of the railway clock, so
a save, a time skip or fast-forward meet the same showers. Every 13-minute cell may hold a
shower (four in five do): it builds over a minute or two, holds, and dies away; peaks are
mostly medium to heavy, a storm one in six, light one in five. Over two days it rains about
60-70 % of the time. The level (`WeatherState.level`) follows the rain with a little
hysteresis; the sky, light, haze and lightning follow the blend of the levels at that rate.
The sky darkens and the wind rises a couple of minutes before the rain, as a real shower's
cloud and outflow come ahead of it: `overcast`, `dark`, `sun`, `wind` and `gusty` take the
rain 150 s ahead at .85 of it when that is more than the rain now (`Weather.changing_look`);
the rain, haze, wetness and lightning stay with the rain now. Steady levels are unchanged.

**Visibility with distance** (8 Dec 2026). A monsoon downpour is clear close by and a pale
white-grey wall a few hundred metres off. Each rain level has a `visibility` (light 9 km,
medium 4 km, heavy 1.8 km, stormy 900 m; dry levels 60 km, no cap): in rain the depth haze
starts 30 m out and ends there (`Weather.haze_range_for`; 1.5 times further at night, where
only lamps show far off). The near greying is thin: the rain curtain fades in from 12 to 45 m
at .006 1/m (it was .011 from 3 m), and `haze` (volumetric) is heavy 2.3, stormy 2.7 (were
2.7, 3.3). At night the volumetric haze in rain is cut to the clear night's
(`weather_driver.night_haze`: x lerp(.4, 1, daylight), never below 1) and the curtain to a
third, so no grey domes stand round lamps. Before: a storm greyed the first 160 m and left
the distance 82 % clear at 700 m.

**Rain slant** (8 Dec 2026). The mean wind is light 1.5, medium 2.4, heavy 3.6, stormy 5.5 m/s
(were 3, 4.5, 6.5, 10; overcast 1.2, was 2.5, so the levels still rise in order), gusty .4,
.45, .5, .5: at a stand the rain falls about 13, 18, 23 and 30 degrees from the vertical,
gusts reaching about 42 in a storm (the drop shader's gust bands add a little on top). Real
south-west monsoon rain mostly falls within 10-30 degrees.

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
| `wetness` | 0..1, the film: wets within a minute or two of rain (faster in a downpour); dries over 15-25 minutes (slower at night) |
| `soil` | 0..1: how far the ground is soaked: an hour and more of rain, hours to dry (added 23 Dec) |
| `puddles` | 0..1, standing water: builds for an hour and more of rain and outlasts the film by an hour (since 23 Dec 2026; before, six minutes to its most, and never above `wetness`) |
| `darkness` | 0..1, the cloud's darkening |
| `lightning` | strikes: `{at, distance, direction, brightness, bolt}`; thunder is `distance / 343` s later; entries older than 30 s go |
| `flash` | the lightning flash lighting the scene now, 0..1 (added 8 Dec) |
| `shelter` | 0 in the open .. 1 inside a tunnel, eased over about a second (added 8 Dec) |
| `wiper_mode`, `wiper_phase` | written by the windscreen code |
| `revision` | grows when `level` changes |
| `field` | the run's `WeatherField` (a preset of the weather over the map), null with a fixed level (added 8 Dec) |
| `place` | the camera's map place the state was sampled at (the field's frame, below) |
| `cover` | cloud overhead 0..1 |
| `cloud` | the rain the cloud overhead would bring, 0..1: ahead of a shower it rises before `rain` |
| `storm` | lightning likelihood overhead, 0..1 (0 with a fixed level) |
| `cells`, `cells_clock` | the field's cells within 60 km of the camera, published twice a second from a worker; read these, do not sample the field again |

Showers, wetness and puddles follow the railway clock (fast-forward dries the platform faster, a
pause holds it); the rain's look, the wind and lightning follow the wall clock. With a
fixed level the ground at the camera is stepped by the ground water map's own model
(`weather_driver.gd` `_step_ground`); in changing weather it is the map's value there. A journey
starts with the rain falling and three minutes of it on the ground (`START_MINUTES`; a resumed save
twenty), so it is seen to build up; a time skip brings the rain of the time skipped. Later changes
ease in.

## The weather field (`game/weather_field.gd`)

Added 8 Dec 2026, the user: "a proper weather system over the whole map", "real sizes", "the
transition from a dry area into a storm should be believable". Presentation only, like
everything here. The fixed levels (Clear .. Stormy) are unchanged: one weather everywhere and
`WeatherState.field == null`.

**Frame.** Places are `Vector2(x, z)` metres in the railway graph's frame before the floating
origin: x east, z south, origin near Ernakulam South; close to an equirectangular projection
about 9.97 N 76.29 E (x = (lon - 76.29) x 109.7 km, z = (9.969 - lat) x 110.8 km). The railway
spans x -58 km (Kozhikode) .. +128 km (Nagercoil), z -147 km (Nilambur) .. +200 km; cells are
born over x -170..200 km, z -240..250 km, sea upwind included. With the Madurai line built, a
second strip to x 300 km has its own cells (numbered from 3000), so the showers of the older area
are the same with and without it.

**Cells.** Generated per 15 minutes of birth time from (preset, seed, bucket) by a hash, cached
behind a lock, so a field is a pure function of preset, seed, clock and place and safe on worker
threads. A shower is 5-20 km across and lives 20-60 minutes; a storm 14-30 km, 60-150 minutes,
with lightning likelihood .6-1. A cell forms over the first fifth of its life (its cloud a little
before the first rain), grows to full size by a third, dies over the last two-fifths (its cloud
lingers). It drifts with the preset's flow (the monsoon: towards the east-north-east at 4-12 m/s,
±20 degrees); one that crosses the crest of the ghats rains itself out within a quarter of its
life (the rain shadow: Coimbatore stays drier). A cell is not a disc: an ellipse drawn out
along its drift (1-1.9 times, storms 1.3-2.6, area kept), its rim warped by slow harmonics fixed
to the cell that change over its life, its heavy core towards the leading side; driving along
an edge, the rain comes and goes. Cells come in groups (`cluster` in the presets): lines along
the crest over the ghats and along the shore near the coast, squall lines across the flow
elsewhere, close ones merging into clumps; a member where cells form less readily is often
missing. Across a cell: heavy rain in the core, thinning outwards to a drizzle at the rim,
nothing beyond; the cloud reaches 1.9 radii, further downwind (where it is heading); the gust front (outflow from the core) reaches 1.8
radii, strongest on the leading side. Where cells form: weights for sea, coast (a band about the
shoreline), land, the windward ghats (a band west of the crest, more in the Palakkad gap and
above Nilambur) and the lee; land cells peak late afternoon, sea and coast cells before dawn.
The coast and the crest are polylines from real latitudes and longitudes (`COAST`, `CREST`).

**Presets** (`WeatherField.presets()`, menu order; ids are the Graphics weather values):
| id | Name | On the map |
|---|---|---|
| `break` | Break in the monsoon | mostly dry and humid; a few afternoon showers and the odd storm on the ghats |
| `scattered` | Scattered showers | small showers here and there, more over the hills; sunshine between |
| `changing` | Active monsoon | many showers off the sea and over the ghats (rain about a fifth of the hours), a few storms; grey between |
| `coast` | Heavy rain on the coast | big heavy showers crowding in along the coast, raining themselves out within about 22 km inland: rain 37-51 % of the day at Kozhikode, Ernakulam, Alappuzha, Kollam and Thiruvananthapuram (heavy 13-22 %), Kottayam 14-22 %, Palakkad 2-3 % (three days, two seeds) |
| `ghat_storms` | Storms over the ghats | storms build over the hills in the afternoon and drift west; the coast dry |
| `widespread` | Widespread rain | sheets of steady light to medium rain tens of km across (3-6 hours, slow; a second kind of cell, `sheet` in `cells_near`) with heavier showers embedded: rain 50-72 % of the day at Ernakulam, Alappuzha, Kollam, Thiruvananthapuram, Kozhikode, Kottayam and Palakkad, Coimbatore in the rain shadow 30-34 % |
| `stormy_night` | Stormy night | storms off the sea after dark and through the night; calmer by day |
| `severe` | Severe thunderstorms | pre-monsoon (April-May): a hot, hazy morning with a few leftover showers; cloud building from 09:00 (cover about .95 by noon, so the chips read overcast between storms); storms over the hills from about 10:00 (`window` [9.5, 13, 21.5, 26.5]), lines of them crossing the line from about 11:30, at their most 14:00-21:00, dying away after midnight; the darkest the field makes, much lightning (shown at 17:00) |

**The leading edge** (9 Dec 2026, `WeatherField.lead_edge`): a convective shower's leading edge
is abrupt. On a cell's leading side (the way it moves; full beyond about 45 degrees off its
axis) the rain rises from nothing to a third of the core's rate over 200 m (storms 170 m), then on
into the core as before; the trailing and lateral rims stay soft, sheets of steady rain and weak
showers (peak under .45) soft all round. The width is what the no-jump rule allows: driving at
110 km/h into a storm coming towards the train the raw rain moves at most .08 a second
(tests/test_weather_field.gd; the writer's largest change in a second driving into showers .064).
`LEAD` (the light ahead of a shower) went from .4 to .45, so the shelf of cloud ahead of the wall
is at least as dark as the wall itself and the sky still darkens before the first drops. The same
arithmetic is in `shape_rain`, `_rain_series` and `grid`, so the sky's cells, the veil, the
forecast, the ground water map and the overview all see the edge.

**Storm gloom** (8 Dec 2026, the user: "even a noon can become dark under a storm system at its
peak"). Direct noon sun is about 120 000 lux, an overcast noon 10 000-25 000, under the thickest
storm cloud under 200. A storm cell (cloud top 10 km or more; showers and sheets never) gives
`gloom` 0..1 by its top (11 to 15.5 km) and peak rain (.8 to 1) through the mature part of its
life, under its cloud base: in the cloud's frame, drawn downwind, so it comes over a few minutes
before the core's rain, deepens to the core and lifts behind. The look then goes from the rain's
level towards darkness .94, sun .005, ambient .30 (`WeatherField.GLOOM_*`, lerp by gloom;
`WeatherState.gloom`, `sample().gloom`, `cells_near()` `gloom`): ambient x (1 - darkness) falls
from Overcast's 1.15 and Stormy's .26 to .018, about 1.5 % of an overcast day. A peak storm at
110 km/h: darkness .3 a quarter of an hour out, .6 two minutes before rain .5, .94 at the core.
Standing as one passes: darkness over .6 six minutes before rain over .5, .94 for about forty
minutes under a squall line, lifting over the next twenty. Storm tops by preset: monsoon presets
10.5-13/14.5 km (deep gloom rare), storms over the ghats 12.5-16, stormy night 12-15.5, severe
13.5-16.5. Share of the time with darkness over .8 at nine places on the line (Nilambur,
Ernakulam, Alappuzha, Kollam, Thiruvananthapuram, Kozhikode, Kottayam, Palakkad, Coimbatore;
two days, two seeds; all day / 13-20 h / 20-06 h, spells, typical spell): break .04 / .15 / 0 %,
1 spell, 22 min; scattered 0; active monsoon .08 / .07 / .15 %, 2, 21 min; coast 0; storms over
the ghats .67 / .90 / .49 %, 12, 29 min; widespread 0; stormy night .62 / .04 / 1.45 %, 14,
23 min; severe 1.82 / 3.72 / .71 %, 35, 27 min. The fixed Stormy level is unchanged.

**Tuned 9 Dec 2026** (the user, on a K1 forecast on Severe thunderstorms: "only overcast in a
few places?"). At places on the line, 12:00-21:00, three seeds (before -> after): severe rain
18 -> 41 % of the time, darkness over .8 2.6 -> 10.2 %, median gap between storms 58 -> 58 min,
hazy or clear between storms 41 -> 0 % (cover .75 -> .98); storms over the ghats (Palakkad,
Nilambur, the Shoranur-Palakkad line, 13:00-20:00) rain 26 -> 35 %, darkness over .8 3.2 ->
4.9 %, hazy between storms 34 -> 1 %; stormy night (the line, 20:00-03:00) rain 16 -> 29 %,
darkness over .8 .9 -> 2.7 %. Journeys over 20 seeds each, storms passed under (rain .5 or
gloom .5; median, seeds with none, seeds with a storm-dark core): severe K1 2 -> 3, none 4 -> 1,
dark 10 -> 15; V001 (05:10-11:16, before the storms) 1 -> 1, none 6 -> 8; S009 4 -> 8, 1 -> 0,
10 -> 17; M134 3 -> 7, 0 -> 0, 13 -> 19; L002 3 -> 6, 0 -> 0, 9 -> 19; M012 4 -> 7, 0 -> 0,
15 -> 19. Storms over the ghats M132 1 -> 2 (none 2 -> 2), M146 1 -> 2 (5 -> 3), M127 2 -> 2
(2 -> 1), M134 1 -> 2 (9 -> 5); stormy night M019 2 -> 3 (4 -> 3), S020 2 -> 5 (5 -> 1), M065
1 -> 3 (5 -> 2), M013 2 -> 3 (4 -> 0). K1 on seed 193341266: 21 calls overcast, 14 hazy
(before 10:49), 11 in rain, storms from 12:25, 27 minutes storm-dark. Severe at 15:00: `grid`
120 x 200 10.5 ms, `sample` .26 ms, `ground` .54 ms (widespread 20.3 / .32 / .60).

Lightning: only an `electric` share of the storm cells carries it (storm .6-1; the rest .1-.3),
since the south-west monsoon has little. Cells with storm .35 or more over the whole map at once,
24 hours on two seeds, mean (most): break 0.7 (3), scattered 0.2 (2), active monsoon 0.6 (3),
coast 0.5 (5), widespread 0.2 (2), storms over the ghats 2.1 (8), stormy night 2.6 (10); before
this they were 1.3 (5), 4.5 (11), 14.9 (28), 23.1 (34), 6.2 (14), 3.6 (15), 23.1 (65).

`changing` kept its id, so old preferences ("Monsoon (changing)") load as the Active monsoon.
The Graphics menu's values (`Weather.NAMES`, `LABELS`): the fixed levels, then these presets in
this order with these names (a test keeps them in step).

**API** (all pure; any thread): `make(preset, seed)`, `to_save()` / `from_save(dict)`,
`presets()`, `sample(place, clock)` (rain, cover, cloud, darkness, wind, gust, storm, level),
`cells_near(place, clock, reach)` (id, centre, radius, core, rain, storm, top, velocity, age,
bearing, distance, cloud; `radius` and `core` are bounding circles; `length`, `width`,
`heading` and `core_centre` give the true shape roughly), `recent_rain(place, clock, seconds)`, `ground(place, clock)` (the
wetness and puddles the last three hours of rain there made, run through the writer's wetting
and drying), `grid(from, to, columns, rows, clock)` (rain for the overview map), plus
`favour`, `coast_distance`, `crest_distance`.

**Local weather** (`game/weather_driver.gd`). With a preset chosen, a worker
(`WorkerThreadPool`) samples the field at the camera four times a second, the cells near it
twice a second (published as `WeatherState.cells`) and the ground every two seconds; the main
thread only hands over the place and clock and eases towards what came back: rain over 1.5 s,
cloud, cover, wind and lightning likelihood over 2.5 s, wetness and puddles over 8 s of railway
time (arriving somewhere wetter or drier, the ground changes over seconds, not at once). The
look is the fixed level of the rain falling (darkness and sun exactly as the levels); ahead of a
shower the light fades as the cloud of the rain on its way comes over, as the light of .4 times
that rain (`WeatherField.lead_rain`), so at most about Light-to-Medium rain's light just before
a storm's first drops; between showers the preset's dry level under the cloud there, full cover
alone being Overcast. Measured (8 Dec 2026, rain / cover / cloud: darkness, sun, ambient):
open sky 0/0/0: 0, 1.0, 1.0 (Clear 0, 1.0, 1.0); full cover 0/1/0: .08, .30, 1.25 (Overcast
.08, .30, 1.25); cloud .3: .14, .25; cloud .63: .20, .20; cloud 1.0: .30, .16 (all ambient
1.25); rain .25 / .5 / .75 / 1.0: .20, .20, 1.15 / .36, .13, 1.05 / .54, .08, .95 / .70, .05,
.85, the levels Light, Medium, Heavy and Stormy exactly. The wind is the monsoon flow plus the cell's outflow, which keeps it up
between blows near a gust front. Driving at 110 km/h into a shower: the light fades, the wind
rises, the first drops, steady rain, the core, with nothing moving more than about .1 a
second (tests/test_weather_field.gd); out of it, the reverse. A standing train has showers pass.
A jump of the camera (another cab, a time skip) snaps to the new place's weather when its
sample is in. A journey's start asks a worker too (the cells are generated cold then, about
80 ms) and shows the preset's dry weather meanwhile; measured in a headless K1 start, the first
sample came in 84 ms, while the scenery was still loading (behind the loading screen), so no
frame of the journey shows the wait.

**Cost** (headless, this PC, 8 Dec 2026): a sample 0.07-0.12 ms, the ground 0.3-0.5 ms,
`cells_near` 0.2 ms, all on the worker; a new field's first sample 25-80 ms (cells generated
once, then cached), always on the worker. The writer's main thread with the field: about 0.03 ms
a frame on average against 0.013 with a fixed level, the one frame over 2 ms the journey's first
(the rain view is made then, while loading; since 28 Dec 2026 also on a fixed dry level, where
choosing rain in mid-journey used to build it in one frame of 69 ms at 4K). On the worker, 120 x 200 `grid` over the whole map / `ground` / `recent_rain` / `sample`
(9:00, seed 7, after the speed-up of 8 Dec 2026, before it in brackets): break 0.4 / 0.02 /
0.01 / 0.016 ms (0.6 / 0.02), scattered 1.9 / 0.32 / 0.13 / 0.16 (4.9 / 0.65), active monsoon
4.3 / 0.48 / 0.19 / 0.23 (15.3 / 1.21), coast 7.9 / 0.61 / 0.28 / 0.32 (31.8 / 1.79), storms
over the ghats 0.4 / 0.02 / 0.01 / 0.014 (0.6 / 0.02), widespread 17.7 / 0.65 / 0.25 / 0.33
(110.8 / 2.58), stormy night 0.5 / 0.13 / 0.02 / 0.02 (0.7 / 0.33). `grid` works cell by cell
over only the columns each row of its rim can reach (solved), fills the span inside the least
rim and round the core at once, and takes the rim's warp from the direction by the angle-sum
rule (no trigonometry per point); `ground` and `recent_rain` work each cell over only the time
its rim is over the place, its constants once; both equal the plain per-point arithmetic
(tests/test_weather_field.gd).

**Pictures of a preset**: `--dev-weather=<preset>[:<seed>]` (game/dev_launch.gd), for example
`--dev-weather=coast:777`, starts the run with that preset and, given a seed, those showers.

## Saves

**Seeds.** Every journey has a seed from its start, on a fixed level too
(`weather_driver.gd` `run_seed()`), so a preset chosen later, and the weather screen's preview of
it, meet the same showers. At a journey's start, in this order: the development launcher's
(`--dev-weather=<preset>:<seed>`; the settings' preset, no sliders), a loaded save's (its preset,
seed and sliders), a journey's own weather handed in (`hand_weather(preset, seed, tuning)`, taken
once by the next journey, ahead of the settings' choice), a handed-in seed (`hand_seed(seed)`;
a journey started from Explore by time takes `weather_map_rain.gd` `journey_seed`), else a new
random one with the settings' preset and no sliders. During a journey the run keeps its seed
and sliders (`run_tuning()`); `hand_seed()` on a run still on a fixed level replaces the seed
(the preview's), on a run with a field it does nothing. A journey's own preset stands while the
graphics options are applied unchanged; choosing another weather in the settings replaces it.
`hand_weather` never changes the saved preference: a screen that wants that sets the graphics
option itself (`graphics_options.set_option("weather", id)` and its commit).

**Changing the weather mid-journey** (9 Dec 2026): `set_run_weather(preset, seed, tuning)` (the
pause menu's weather screen). The running journey takes it from then on and `run_seed()`,
`run_tuning()` and the next save carry it; a fixed level sets that level and keeps the seed and
sliders for later; with no journey running it is handed to the next (`hand_weather`). The call
costs about 0.08 ms on the main thread: the new field's cells are made on the worker and the
weather shown stands until its first sample comes; then for 40 s rain, cloud, light and wind
ease in over about 8 s (1.5-2.5 s otherwise), and the ground keeps its wetness, wetting and
drying towards the new weather's at the usual rates (a shower to a break in the monsoon: rain
.79 to 0, the largest change in a second .09 rain, .07 darkness, .10 cover, wetness .92 to .77
after two minutes). Choosing another preset in the settings mid-journey eases in the same way.

The field's `{preset, seed, version, tuning}` is in the journey's user save (`game/save_load.gd`
`capture_session()`, key `weather`; `tuning` only when a slider is off 0), never in
`sim/world_snapshot.gd`'s own format. A new journey draws a new seed; a load takes the saved
preset, seed and sliders (the writer reads the session being resumed at its first choice, and
`restore_view` hands it over again), so the same showers stand at the same places at the same
clock. On a fixed level the save holds `{seed, version}` (and `tuning`) alone and the preset
follows the settings. A save from before 8 Dec 2026 (no `weather`) draws a fresh seed; one
without `tuning` has none.

**Sliders** (9 Dec 2026, `WeatherField.tuning_keys()`, each -1..1, 0 the preset exactly):
`rain` (fewer or more showers and rain areas: cells x 2^(1.4 t), sheets x 2^(.6 t), the cloud
between them a little thinner or thicker), `strength` (rain peaks of showers, sheets and storms
lower or higher), `lightning` (storm share x 2.5^t; the share of storms with lightning to none at
-1, three-quarters of the way to all at +1), `spread` (-1 the coast and sea, +1 the hills and the
Palakkad gap), `variety` (-1 sizes alike and groups small; +1 sizes far apart, big groups, and the
weather gathered into regions over about 110 km and five hours with long dry gaps between, the
mean kept), `speed` (drift x 2^t). Pictures: `.local/weather-map-shots/field/sliders.png`.

**A journey's forecast**: `forecast(places, clocks)` (at each stop: rain, level, cover, cloud,
gloom, lightning within 15 km, ground wetness on arrival), `forecast_run(places, clocks, step)`
(the train moving evenly between stops: worst rain and gloom, share of time with rain, minutes
under a storm's gloom over .5, the first, and spells of one level), `find_seed(preset, tuning,
places, clocks, want, tries, from_seed)` (want storm, rain, dry or mixed; the best of `tries`
seeds). A 60-stop, eight-hour journey (severe): `forecast` about 18 ms, `forecast_run` about
4 ms; `find_seed` with 24 tries about 0.9 s (each try generates its field's cells); all on a
worker. Costs with the sliders: they stay as the preset's (above) except `rain` +1, which has
2.6 times the showers: active monsoon `grid` 11.4 ms, `ground` 1.06, `sample` 0.55; widespread
37.7 / 1.33 / 0.63 (22.5 / 0.66 / 0.34 at 0).

## Choosing the weather

**The weather screen** (`game/weather_screen.gd`). Home: Settings → Light & shadow → Weather.
In a journey: pause → Graphics → Light & shadow → Weather (modal `graphics:weather`, shown by
`game/hud.gd`, opened and applied by `game/graphics_options.gd`). On the left the choices: the
presets over the whole map (`WeatherField.presets()`, in its order), then the fixed levels, one
weather everywhere (`Weather.NAMES` not already a preset). On the right the highlighted one's
name, its line of what to expect, and the overview. The one in use is marked.

- Controller: up / down choose (the map follows at once), left / right move the clock half an
  hour (it holds there five seconds, then plays on), A uses it, B back. Keyboard: arrows, Enter,
  Esc. Mouse: click a row to look at it, click it again or "Use this weather" to use it; the
  wheel moves down the list. One Control keeps the focus and its own highlight; the rows are
  buttons for the mouse only.
- Home saves the choice at once (`graphics.cfg`, a preset's id is a valid `weather` value). In a
  journey the choice is applied as any graphics change: the writer makes a field for the new
  preset with the run's seed, so the map shown is the map you get: the screen previews
  `weather_driver.run_seed()` (every journey has a seed from its start, fixed levels included).
  At Home the screen previews the session's seed (`WeatherMapRain.journey_seed`, the one Explore
  by time shows) and hands it to the next journey when a weather is used (`hand_seed`).
- The Graphics row's values are `Weather.NAMES` / `LABELS` themselves.

**The overview** (`game/weather_overview.gd`). The whole railway in plan, north up, on the
dispatcher's relief picture: the lines from the route's own files (`route.json`,
`lines/*.json`, the switched-on lines as `Kerala` builds them), thinned to a point every few
hundred metres, read once on a worker when Home or the HUD is made; the principal stations, the
dispatcher map's key stations named. The picture is `WeatherOverview.paint()` on the worker:
`grid()` over the whole control (sea to the west, plains to the east), 224 cells along its
longer side (about 1.4 km at 1600x900). Rain is a cool blue-teal from the palette (its
blue-grey towards its mint accent) that deepens and brightens with the rate from nothing, with
no step at any rate, so a shower's edge is soft; the heaviest cores are the brightest and
densest. Under it a faint grey veil of cloud: round each cell along its shape (its `cloud`,
out to 1.9 of its size) and the field's deck between cells (`background_cover`, only where it
is thick), so the map shows where it is overcast and where the sky is open. The picture is
smoothed there (twice the grid, cubic, mipmaps; drawn filtered) and each new one fades in over
the last in .35 s, so no cell shows and the rain moves smoothly as it plays. A cell with storm
.35 or more is marked with a gold bolt. Where a mature storm's deep cloud darkens the day (the
field's `gloom`) the rain's core turns a deep dark teal (`storm_dark()`, the palette's ink towards
its accent), so the darkest storms stand out from ordinary heavy rain; the legend has it as
"Storm-dark". A fixed level shades the whole map evenly at its rain.
Under the map one line says the weather at Kozhikode, Palakkad, Ernakulam, Kottayam and
Thiruvananthapuram at the picture's time in plain words ("Palakkad heavy rain", "Ernakulam
showers near", "Kottayam overcast", "severe storm" under gloom above .5), from `sample()` on the worker
(`WeatherOverview.words`). A preset's own `hour`, when it has one, is the hour it opens at.
The overview plays through the day at x900 (a new picture every two railway minutes), starting
at the preset's typical hour (`typical_hour`: 22:00 for a night preset, 15:00 for one whose
showers build by day, else 13:00) at Home, at the railway's clock in a journey, where the
camera's place is marked YOU. The clock of the picture is at its top left, a scrubber under it.

**The rain on the dispatcher's map and Explore by time** (`game/weather_map_rain.gd`, drawn by
`game/dispatch_plan_map.gd` over the ground, under the tracks). The desk draws the journey's own
field (`WeatherState.field`); Explore by time draws the field a journey started now would have:
the settings' preset with a seed drawn once a session (`WeatherMapRain.journey_seed`; a
journey started from Explore takes it). The picture is the overview's (`paint()`, the same
colours, veil and smoothing, on the overview's kind of worker thread) over the view and 15 %
round it, 160 cells along its longer side, made again when the railway clock has moved 30 s,
the view has left it or zoomed in past half of it (a finer one for the closer view), and it
fades in over the last in .6 s. Storms are marked as on the overview. **Rain: on / off** beside Turn (desk) and in
Explore's tools row, kept for the session (`DispatchPlanMap.show_rain`). Nothing is drawn or
asked for with a fixed level, or with the map hidden.

**The development console** (`` ` ``) adds the field's preset and seed and the camera's map
place and the gloom there, and the three nearest cells from `WeatherState.cells`: how far to where
it actually rains along each one's bearing, from its bounding circle outwards (stepped with
`sample()`, 500 m then 50 m, on a
worker twice a second; a cell's `distance` is to its bounding circle, kilometres short of the rain
of a long or ragged storm), compass point, approaching or moving away, rain, storm, gloom, size,
sheet, drift.

**Cost, measured** (8 Dec 2026, RTX 4090 Laptop; `tools/weather_overview_probe.gd` walks the
screen through every choice twice, `tools/capture_weather_map.gd` runs the desk at x16).
Everything that samples the field runs off the main thread; the main thread only hands over
the inputs, uploads a finished picture and draws.

| Part | Main thread | Worker |
|---|---|---|
| Opening the screen | 0.10 ms (the rows and their lines are made at load: 0.6 ms then) | |
| A step to the next choice | 0.41 ms mean, 0.70 ms worst (windowed) | |
| A new overview picture | pick-up 0.08 ms mean, 0.16 ms worst; draw 0.14 ms mean, 0.24 ms worst (windowed) | picture (grid, veil, smoothing, five samples) 44 ms median, 116 ms worst |
| Rain on the desk map, x16 | 0.002 ms a frame mean, 0.10 ms worst (windowed; a draw 0.005-0.011 ms with up to 40 storms) | picture 24-57 ms |
| Rain on the desk map, hidden | nothing | nothing |

The overview plays at x900 with a picture every 120 railway seconds: a picture is due every
133 ms. The worker's time a picture, median (worst), 8 Dec 2026 after the field's faster
`grid()`, measured with the game running on the same PC: break 30 (43), scattered 35 (85),
Active monsoon 40 (87), coast 50 (103), ghat storms 33 (41), widespread 77 (129), stormy night
41 (56), severe 38 (52) ms. Every preset keeps the rate; widespread's worst is at the edge, and a
late picture only shows the last one a little longer (the screen never waits on the worker).

Handing a job to the shared `WorkerThreadPool` took 0.2-1.6 ms of the main thread now and
then on the frame a preset was chosen (the pool busy), so the overview has a thread of its own
waiting on a semaphore (`WeatherOverview.Job`). Storm marks drawn as a disc and a polygon cost about 20 microseconds each (0.4 ms with 16
storms); they are one small picture each now (`WeatherOverview.storm_icon()`, made once).
Reading the railway for the overview parses about 6.7 MB of route JSON on a worker at start.


**Tests**: `tests/test_weather_overview.gd` (the list, grid to picture, shades, a fixed level,
controller choose and apply, settings keep a preset, the map's rain follows the clock, the desk
draws the journey's field, the console's lines, rain reads as blue-teal with no step). UI tour
steps: `tools/ui_tour_weather_home.txt` and `tools/ui_tour_weather_journey.txt` (copy them out of
`tools/` first: the tour saves its pictures beside the file).

## The weather for your journey

After **Drive this service**, **Ride as passenger** or **Start in the depot** in the service
browser (Home's journeys), and after **Pilot seat** / **Passenger seat** in Explore by time,
one step comes before the journey starts (`game/weather_prompt.gd`, opened by
`game/launch.gd` and `game/launch_timeline.gd`). It opens on the weather last used for a
journey this session, else the settings' weather, with the session's seed, so **A** at once
starts the journey as before with one press more; **B** goes back to the service.

- **The sentence on top** answers whether a storm crosses the journey: "Thunderstorm on your
  way: Kollam to Varkala, 17:05-17:35" (and how many more), "Thunderstorm at Kollam, 17:10",
  "Rain on the way, no storm: at worst heavy rain", "Dry all the way with this weather map",
  or, for a stormy preset with none on this journey, "No storm crosses this journey with this
  weather map: press Y for another, or X to find one". Under it: "Rain for about a third of
  the journey · about 25 minutes in a storm".
- **At each call, on its booked time**: the service's calls in order with a chip (dry,
  overcast, light rain, rain, heavy rain, downpour, thunderstorm, storm-dark), a bolt where
  lightning is near and "wet ground"; between two calls a line names the spells met on the
  way ("on the way: THUNDERSTORM 17:05-17:35, heavy rain 17:35-17:50"), sampled every minute
  of booked time along the line between them, so a storm met between stations is not missed.
  Calls are placed on the map by name (a boundary entry by the station code it names).
- **The map** beside it: the overview with the service's route lit along the railway's lines,
  its stops marked, and the train (its id) moving along it on its booked times while the map
  plays the journey in about 40 seconds; left / right move along it. The rain under it moves
  with the clock and follows the sliders.
- **Y** draws another weather map (a new seed, shown small as "weather map 123456").
  **X** looks for a weather map with what it says on this journey, cycling a storm, rain, a dry
  day, showers and sun: up to 24 maps tried one at a time on the worker, "7 of 24 weather maps
  tried · B to stop" shown, then "Found a storm on this journey: weather map ..." or "No weather
  map with a storm on this journey in 24 tries". **LB / RB** (or Tab) switch to the field's
  sliders (`tuning_keys()`: rain, strength, lightning, where, variety, speed; -1 .. 1, the
  words for each end under it), left / right move one, the last row resets them. A fixed level
  is the same at every call and hides the seed and the sliders.
- **A** hands exactly the preset, seed and sliders shown to the journey
  (`weather_driver.hand_weather`; the saved preference is not changed) and starts it.
- **In a journey**, pause → Graphics → Light & shadow → Weather on a service opens the same
  screen for the rest of the service, from now on by its booked times shifted by its lateness,
  with the run's own preset, seed and sliders; A uses the weather shown (the preset as the
  settings' weather; the seed and sliders where the writer takes them mid-journey, see below).
  On foot, or on no service, the weather screen of "Choosing the weather" opens as before.

**On the worker.** `game/weather_forecast.gd`: `stops()` places the calls, `compute()` gives
each call's weather (`forecast()`), the spells between them and the sentence, `find()` / the
Runner's search one map at a time, `calls_of(train)` reads a running train's booked calls.
The Runner is one thread waiting on a semaphore; only the newest request is worked out, a
newer one or B stops a search, and the last result stays shown meanwhile. The sliders ask at
most every 0.15 s. The route along the lines is worked out with the first forecast.

**Cost, measured** (`tools/weather_prompt_probe.gd`, headless, V001, 12 calls): opening 0.8 ms
on the main thread (the list, sliders and 64 call rows are made with the screen at load, their
words shaped then); a step (down the list, Y, a slider, LB / RB) 0.22-0.35 ms mean, 0.4-1.9 ms
worst; taking a forecast 0.02-0.09 ms and painting its rows two a frame, 0.8 ms worst a frame.
The worker: a forecast about 40 ms, a search of 24 maps up to about 1 s.

**Tests**: `tests/test_weather_prompt.gd` (the forecast is the field's at each booked call,
A hands exactly what was shown, Y changes the map and the forecast, a fixed level has no seed
and no sliders, the controller reaches every control, Drive and Ride ask and A alone starts).
UI tour steps: `tools/ui_tour_weather_prompt.txt` (copy it out of `tools/` first).

## Rain (`game/weather_rain.gd`)

- **Drops**: two boxes of GPU particles (`weather_rain_drops.gdshader`) that travel with the
  camera, set a little ahead of where it looks: a dense near box (26 m across, 32,000 drops at
  full rate) and a sparser far box (68 m, 30,000, centred 24 m ahead), hollow where the near
  one is. Drops live in
  world space (a moving train runs through them) and wrap round their box, so it never runs
  out ahead of a fast train. Bigger drops fall faster (5 m/s drizzle .. 9.6 storm); the wind
  slants them, gust bands 60-80 m apart sweep through downwind, and each sways a little.
  The share falling is the rate to the power 1.5 (`drop_share`), and the drops' width and their
  streaks' length grow with it, so light, medium, heavy and storm differ at a glance (in even steps
  medium, heavy and a storm looked alike). The more drops, the less lamplight each takes, or a storm
  under station lamps looks like snow. In heavy rain the drops come in sheets: denser curtains
  some ten metres across that travel downwind, plainer the harder it gusts. A train going past drags
  the drops beside it (`weather_passing.gdshaderinc`). A drop put back at the top keeps the way it
  had already fallen: a long frame used to put them all in one thin layer, and the rain then showed
  in some pictures and hardly in others.
- **Streaks** (`weather_rain_streak.gdshader`): each drop is drawn along its velocity *relative
  to the camera* over a 20 ms (drizzle) to 31 ms (storm) exposure: a short slanted dash from a standing train, long lines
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
  drifting on the wind to the volumetric haze in medium rain and heavier, from 12 m out (whole
  beyond 45 m), thin (.006 1/m by day, a third of that at night): the greying with distance
  is the depth haze's. Lit by the scene's lights through the volumetric fog.
- **Headlight beams** (`game/weather_beams.gd`, `weather_beam.gdshader`): for the four nearest lit
  headlights, a cone round the beam whose shader works out the light the rain scatters along
  each view ray (entry and exit exactly, the exit stopped by the depth buffer, the 1/r^2
  integral in closed form, so the glow is strongest in the first metres of the beam and fades
  ahead). The lit rain right in front of your lamps, the glare round an oncoming train. At
  night, in rain only.
- **Spray** (`game/weather_spray.gd`): the water a running train throws, its wake and what the station
  does about it: `docs/wet-weather.md`, "A train goes past in the rain".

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

- Bigger towns glow on the night sky, more in haze and under a closed low cloud: `docs/day-night.md` "Towns on the night sky".
- Fair-weather clouds, their drift and their shadows: `docs/day-night.md` "Clouds with bodies". They take
  their number from `cover`, are gone once `overcast` is over about .7 or it rains, and leave the
  sky to the deck and the cells below. The deck itself has moving lighter and darker patches.
- `darkness` darkens the deck (heavy: about half, stormy: about a third of an overcast sky's
  brightness) and everything it lights, with ragged scud under it overhead and paler rain
  shafts at the horizon; the distance haze takes the deck's grey. No stars or moon in rain.
- **Lightning** (`game/weather_lightning.gd`): Stormy about 1.3 strikes a minute (4 until
  8 Dec 2026; the south-west monsoon has little lightning), Heavy one in three minutes,
  changing weather by its storms. The rain between dims what the eye sees of a strike,
  `x exp(-distance x rain x .0004)` (`through_rain`: a bolt 8 km off in a storm at 4 %, one
  at 1 km at 67 %); the thunder keeps its full strength. Mostly far (two in three beyond 3 km, one in
  twenty within a kilometre); one in three shows a channel to the ground, the rest are sheet
  lightning in the cloud. A strike flickers: a faint leader, a bright first stroke, one to three
  more 40-120 ms apart, an afterglow. For those few frames: one shadowless DirectionalLight3D
  (kept out of global illumination) from the strike's side of the sky lights the land, trains,
  rain and haze; `day_night.set_flash()` lifts the ambient light (from inside a cab or coach
  both are turned down, since they reach the inside as if it had no roof); an additive dome just inside the far plane (`weather_lightning_sky.gdshader`)
  lights the cloud round the strike and draws the channel (jagged, two branches, never thinner
  than a pixel and a half). The sky's cached cubemap is not touched. Each strike is appended to
  `WeatherState.lightning` for the thunder.

### The weather map in the sky (8 Dec 2026, `game/weather_sky_cells.gd`)

With a preset of the weather field (`WeatherState.field`) the sky shows where the weather is.
With a fixed level nothing of this runs and the sky, light and lightning are as above.

- **Cells as cloud** (second look, 8 Dec 2026: the first, analytic towers, domes and discs,
  read as cartoons). The twelve nearest of the cells the writer publishes (`WeatherState.cells`,
  60 km round the camera) are drawn in their true bearing (`weather_sky_cells.gdshaderinc`,
  shared with the lightning dome), with no outline anywhere. Along each view ray, on a curved
  earth (radius 8 500 km with refraction: the ray's height at plan distance s is
  s tan(e) + s^2 / 2R), three layers are summed over all the cells before anything is shaded,
  so neighbouring cells and the field's lines and clumps merge into one mass:
  - *the mass*: per cell an ellipsoid along its long axis (the field's `length`, `width`,
    `heading`, widened 1.35 times and pushed .35 radii downwind as the field's cloud is, so it
    comes over minutes before the rain), widest at the 750 m base and thinning to a soft top
    that merges into the high cloud; the optical depth of a 1 - r^2 density along the ray is
    exact. It is then eroded by domain-warped 3-D noise fixed to the drifting air (lobes of
    about 8 km so no mass keeps its ellipse, billows of 2.3 km and smaller), from the edge in,
    the noise fading out before the ellipsoid's own edge. The texture is read on a sphere
    round the eye at the cell's distance, so it does not streak at grazing angles. Slate grey,
    darker low down and in deep, rainy, stormy cloud; sunlit (with a soft shadow from the
    mass a couple of kilometres towards the sun) only where the deck lets the sun through;
  - *the base*: the cloud's ellipse where the ray meets the base plane, textured by warped
    noise moving with the air: a dark, ragged underside overhead and near; edge-on (below
    10-25 degrees) it gives way to the mass's dark foot, whose plane texture would only streak;
  - *the rain*: curtains under the base over the rain's ellipse and, heavier, its core
    (`core_centre`), extinction 3/V for the rain's visibility, thinning up towards the base and
    out to the rim, streaked in columns a kilometre apart leaning downwind; paler than the base.
  Third look (8 Dec 2026): a deep cell's cloud also spreads high up into a thin layer twice
  its width (so it widens into the deck instead of ending in a lump), erosion only nibbles
  its edge (a 27 km storm 10 km off spans most of the view), rain curtains are darker grey;
  its greys are no darker than a fixed level's deck for the same rain, and the radiance
  cubemap (ambient light) takes the cells at half strength, so mid-afternoon rain on the map
  is not darker than Heavy rain was. The sky's cumulus dome fades out below about 15 degrees
  with cells shown (drawn out near the horizon it made S-shaped streaks). Lightning lights
  the struck cell's cloud and, softly round it, the deck (`deck_cover`), so the glow has no
  edge where the cell ends. `tools/weather_sky_scene.gd --strike-frames=<n>` saves each frame
  of a flash with its largest brightness step between neighbouring columns.
  Fourth look (8 Dec 2026): no warp and no stretched noise. The mass is billows: cellular
  noise (a smooth minimum over the 27 nearest feature points, so no creases) at 2.4 km, with
  puffy value noise at about 1 km, read in space at the cell's distance (the two most visible
  cells' distances blended where they meet, so no seam), each billow lit as a round lump
  (bright on its sun side, its top lit by the sky). Stratiform parts (sheets, the spreading
  layer, the shelf) take soft horizontal layers instead. The mass starts exactly at the base
  (a flat base, and from under the cloud it begins where the ray reaches the base). Deep
  storms are dark by direction: a cell's greys scale with its depth (rain, storm, top) down to
  about 7 % of the light at the darkest, with a blue-slate cast, sunlit only on the high
  towers; its rain curtain paler than its base but dim. A deep storm's leading edge carries a
  low layered shelf under the base. Gloom (`day_night.gd`): darkness above .62 takes the sun
  and the ambient light down (to 12 % under a peak storm, `GLOOM_AMBIENT`) and the deck's
  full darkening back; lamps (`state.night` = max(clock night, smoothstep(.60, .85, dark)))
  bring on everything that reads `state.night`: platform and station lamps, windows, train
  glow (`train_night_glow`, `NightLights.set_night`), drips, reflections; stars, the moon and
  the sky's night colours keep the clock (`state.clock_night`).
  Fifth look: the land's light under a storm is the weather field's (its gloom gives the look
  dark .94, sun .005, ambient .30); `day_night.gd` no longer darkens it again, and only gives
  the deck its full darkening back. Lamps by gloom have hysteresis (on above .72, off below
  .62, `lamp_level`). Each cell's own `gloom` reaches the shader (a fifth texture row) and takes
  its body to 6 % with a slate cast. Billows come in two lobe sizes whose mix wanders over the
  mass (only the sizes that show are worked out), with a ~400 m octave breaking edges and
  faces; the cellular noise looks at 8 lattice cells, not 27.
  A sheet of steady rain (the field's `sheet` cells, mostly Widespread rain; marked to the
  shader by a negative seed) is a flat deck instead: its mass a third as deep, hardly eroded,
  its noise flattened into layers; the horizon under it is lost in its rain. Showers in it are
  darker masses in the same grey.
  The rain is always in front of the base; the mass is in front of or behind them by distance,
  blended over 6 km. Haze: far layers take 70-85 % of `1 - exp(-d / 40 km)` of the sky behind
  and lose up to 45 % of their opacity, so a storm 40 km off is a soft, darker region low on
  the horizon. A cloud still forming or dying is thin (`cloud`).
  Pictures (`tools/weather_sky_look.gd`, a storm 27 km long with a 13 km top, 15:00):
  `.local/weather-map-shots/sky3/` 40 km off a faint grey mass on the horizon under a blue sky
  with fair-weather cumulus; 10 km a ragged dark grey mass under the grey deck; 5 km it fills
  the middle of the sky, darker below, paler rain under it; 2 km its dark underside overhead,
  lighter horizon either side; under it a dark, softly textured ceiling. Night with a strike:
  the struck cell's cloud lights up with ragged edges, a cell 30 km off as a glow on the
  horizon. In the real scenery: `tools/weather_sky_scene.gd` (Kottayam and the coast line).
- **Overhead and light.** The deck overhead (the writer's look from the camera's sample) keeps
  35 % of its darkening with cells shown (`DECK_DARK_SHARE`): the cells' own bases darken the
  sky where they are, so the sky beyond a storm stays lighter. Sun, moon, ambient energy and
  haze colour follow the camera's sample as before. Cells hide the sun, moon and stars.
- **Cost and cache.** The cells reach the shader as a 13 x 4 float texture
  (`storm_cells`; the last column the shared noise anchor and the curtains' lean): its
  contents change twenty times a second (`ImageTexture.update`), the
  material does not, so the sky's radiance cubemap is not re-rendered for them. The
  background shows them at once; the cubemap (ambient light, reflections, the distance haze's
  aerial perspective, raised by .25 with cells shown so the land under a storm's wall darkens)
  takes them at its next bounded update (every 5 s of railway clock, as before). A worker
  moves the published cells on by their drift, fades cells in and out over 4 s and packs them
  far to near relative to the camera; the main thread uploads the finished texture (mean
  3.6-4.1 µs a frame, worst 20-32 µs). The cells are drawn in the sky's half-resolution pass
  (`render_mode use_half_res_pass`) and laid over the full-resolution sky; each cell first
  rejects rays that pass beside, behind or over it; the self-shadow is skipped under a full
  deck. GPU at 1440p in the lab (RTX 4090 Laptop): fixed level, sky before 2.157 / 2.245 ms
  (clear / stormy), now 2.170 / 2.257 (the empty half-resolution pass); with cells (second
  look) 2.36-2.48 ms against 2.27-2.28 without: +.10 ms at 40 km, +.14 at 10 km, +.17 at
  2 km, +.19 under the core; third look +.13, +.17, +.18, +.21 (the first look was +.08 to +.16; drawn at full resolution
  +.39 to +.75). Main thread: the upload, mean 4.1-4.4 µs a frame, worst 20-43 µs.
  The lightning dome and its light are drawn dark for the first three frames of a journey's
  weather, so their pipelines exist before the first strike.
- **Lightning in the cells.** Strikes happen only inside cells with a storm, at
  `strikes_a_minute(storm)` = 1.4 x smoothstep(.3, 1, storm)^1.5 each (only the field's electric
  storms, storm .6-1; its other deep cells, .1-.3, almost never; rare: a full storm
  about one a minute), at a place round the cell's middle (`strike_point`, within .9 of the
  larger of its core and a third of its radius), so the flash stands in the storm's true
  bearing and distance. The dome then lights only that cell's cloud (its shape as the sky
  draws it) up to near its top; the channel runs from the cloud base down to the ground at
  that distance (below the horizon far off). What the eye gets: the bolt through the camera's
  own rain over its first 3 km and the storm's own from the strike out of the cell; the lit
  cloud only through the camera's rain, at `clamp((9 km / d)^.6, .3, 1)`, so a storm 30 km
  off at night lights up its whole cloud on the horizon. The land's light falls off faster
  (x `clamp(3 km / d, 0, 1)`). A strike's `brightness` floor is .05 (was .12; fixed levels
  never reach it).
- **Thunder** keeps `distance / 343` s and the strike's direction (`game/weather_audio.gd`).
  Beyond 12 km it fades (18 dB by `THUNDER_HEARD`, 22 km) and dulls to a low roll (cut to
  1.4 kHz); past 22 km a flash is silent. Fixed levels' strikes (all within 10 km) sound as
  before.
- **Pictures**: `tools/weather_sky_look.gd` (header: preset, seed, time, a run towards a
  storm or shower at km from its rim, views, a strike at the picture, GPU A/B, `--sky=` an
  older sky shader, `--debug` colours rain / base / side). Tests: `tests/test_weather_sky.gd`.

- **Storms from outside (9 Dec 2026).** A cell's low dark body and its base stand over its
  rain and a little beyond it (`SC_BODY_AHEAD` .3 of the cloud's lead, `SC_BODY_WIDE` .35 of its
  extra width); the high spreading layer (the anvil) carries the cloud far ahead, so an
  approaching storm is a dark wall low ahead under a paler high sheet, not a dark ceiling
  kilometres before its rain. The shelf on a deep storm's leading edge is shaded on its own: a
  paler, layered roll whose tiers wander in height, its underside darker. The air in front of a
  deep storm is in its shade: the haze it takes is darkened and blued (charcoal with a
  blue-slate cast), a peak storm's lower body a step further. Where no cell's cloud is over the
  place a low ray meets the base, the deck there is the field's background cover
  (`open_overcast`, `day_night.gd`): the bright slot under a storm's open side, which the
  cubemap turns into low light on the land from that side. The mass's floor fades in over the
  first ~250 m above the base, wandering with the cloud's noise and with scud lumps below it,
  and a deep storm's solid edge over the outer third: the "wedge" (a hard ruled edge where a ray
  grazed the flat floor, stepped by the half-resolution pass; seen at Kayamkulam-Ochira and the
  Vembanad bridge in R119) is gone. Where two cells' textures meet, the whole texture is read at
  both distances and blended half and half where they are equal (part of it used to jump); the
  shelf's tiers and the scud are read at the continuous depth-weighted distance. Every
  ellipsoid's depth fades in over its outer third by how close the ray passes to its middle (a
  long thin layer seen along its length was opaque up to its outline: a stepped edge under the
  anvil), and the order of the layers switches over the rain's opacity, not within a pixel.
  The deck's rain shafts round the horizon are read on a circle (atan's wrap drew a hard
  vertical seam). The open-side slot is worked out in the half-resolution pass only (the full
  pass draws the plain deck, the half pass adds the difference). Far shelves fade out (9-20 km).
  On the advancing side of a shower or storm the curtains have a front face (`sc_front`, the
  field's leading edge). Under a peak storm's gloom the cubemap takes all of the cells, not half
  (`cell_cubemap_share`), so wet platforms, roads and water mirror the dark wall.

- **The stepped line under a far storm wall (found 9 Dec 2026).** At the Vembanad bridge
  (severe seed 49, 16:54) a sloping line under the wall's lower edge was a staircase of
  half-resolution texels; at full resolution a hard 1-px line (`shots/wedge-full/`), so a real
  discontinuity: a ray passing just under a body's floor near its middle dropped from well
  inside the body (`nd`, the erosion's measure) to nothing. `sc_ellipsoid` now fades that
  measure with the floor as it does the depth (`shots/wedge-new14/`). The texture is also
  blended over the three best cells, continuous where they change places.

## The air over the land (9 Dec 2026, `game/weather_air.gd`)

What the weather does to the view of the land. One full-screen pass,
`game/shaders/weather_air_veil.gdshader` (with `weather_air.gdshaderinc`), a quad made by
`day_night.gd` and drawn among the transparent things at priority 0, stood 45 m ahead of the
camera so it sorts after far scenery (tree batches that fade by visibility range are drawn with
the transparent things) and before the near rain, splashes and glass. From the depth buffer it
works out, for every pixel of land (the sky is the sky's):
- **Rain on distant land**: the rain the view ray crosses from 140 m out (nearer, the particles
  and the curtain), for the first 3 km from the ground water map's rain now (four samples, the
  field's own shape: at a storm's edge one side of the view greys out, the other stays clear),
  beyond that from the sky's cells (the same chord integrals, extinction and core as the sky's
  curtains, so a veil over the land carries on into the curtain above it). Grey by the light
  under the deck, darker under deep storms; streaked in columns that lean downwind with finer
  falling streaks near; far rain fades into the sky over the horizon (`horizon_sky`) as the
  sky's curtains do, so a hill under a far shower goes into the same grey as the sky above it.
  Lit by the sun where it reaches the rain (a silver shaft at a storm's sunlit edge), by a
  lightning flash round its strike (`WeatherAir.strike`, written by `weather_lightning.gd`).
  At night it is unlit and only takes light away, half again thinner (lamps carry through rain).
- **Hand-over**: today the depth haze closes to the camera's rain visibility in every
  direction; with the hand-over (`WeatherAir.hand_over`, on since 9 Dec 2026 after picture pairs
  day and night) `owns_rain` asks the driver to leave the rain out of the haze
  (`haze_released`) and the veil carries all of it, place by place; `--weather-air-own=0` or
  `TRAIN_GAME_HAZE_HANDOVER=0` gives the old uniform haze (the veil then leaves out the
  camera's own rain's share of it).
- **Under a storm's body** land a few kilometres off lies in its shade (`air_cloud_dark`);
  **cloud shadows** on sunlit land in broken weather.
- **After rain** (the ground water map): mist over soaked land with the rain stopped, thicker in
  hollows (`land_gather`), in banks drifting with the air, thinned by a high sun; low cloud in
  drifting banks on hills above about 300 m while it rains there and after; steam in thin rising
  wisps off filmed ground near the camera when the sun comes back (`weather_sun`).
- **The rainbow** (`air_bow`): in sunlit rain with the sun behind the eye, primary 40.6-42.4
  degrees from the antisolar point (violet inside), secondary 50.4-53.6 (red inside) a little
  under half as bright, Alexander's band darker, the inside of the primary brighter; only where
  the rain is and the sun reaches it, in the veil (land), the sky's curtains and the camera's own
  rain. Faint: a factor on the rain's back-scattered sunlight.
- **On and off (9 Dec 2026, morning).** On: the veils (rain on distant land, the hand-over, the
  front face), the storm shade under a storm's body, cloud shadows, lightning lighting the rain
  round a strike (`shots/strike-near1/` against `strike-near0/`: a strike 1.5 km off at night
  lights the downpour over the kole fields as a pale wall). Off by one constant each in
  `weather_air.gdshaderinc` until a real picture shows them right: `AIR_RAINBOW` (in the tries the
  rain ahead never stood at the bow's 42 degrees), `AIR_STEAM` (the sun was never out on wet
  ground in the tries), `AIR_GROUND_MIST`, `AIR_HILL_CLOUD` (its banks read as pale lumps);
  with them off the pass is not drawn for wet ground alone (`AFTER_RAIN` in `weather_air.gd`).
- Hidden without weather over the map, with no rain within 15 km (cloud alone does not draw it),
  and at Performance
  (`weather_detail`); cloud shadows, the storm shade and steam from High up. Main thread: the
  shader's parameters five times a second, the flash each frame of a strike.
- Cost (2560x1440, RTX 4090 Laptop, High, alternating 12 rounds with `TRAIN_GAME_AIR_AB`; other
  windows were rendering, so take them to about +-0.15 ms): veil alone +0.50 ms looking at a
  storm 4 km off across land to the horizon (lab), +0.20 ms in its core; veil and the sky's
  cells together (`TRAIN_GAME_AIR_AB_SKY=1`) +0.65 ms at the Vembanad bridge in a storm and
  +1.03 ms under an open-country core (REVIEW's measure, before the core trims: in a downpour the
  far cells are skipped once the near rain hides the land, two near samples below Epic).
- Development: `TRAIN_GAME_AIR=0` / `--weather-air=0` off; `TRAIN_GAME_AIR_AB=<s>` GPU A/B;
  `--weather-air-debug=1|2|3` (opacity; depth; rain depth and cell data), `--weather-air-probe`
  (the rain along the forward bearing worked out on the CPU, printed); `tools/weather_sky_look.gd
  --plain=90 --hold=<s>` (a hilly plain to the horizon), `tools/weather_air_find.gd` (when a storm
  comes to a place; `--bow` the rain opposite the sun), `tools/weather_air_check.gd` (compile a
  shader from a working copy before it goes into the tree).

## Wind

`WeatherState.wind` and `gust` slant and swing the rain and drive the spray and the curtain.

### Wind in the vegetation

The driver's `_wind()` also sets the shader global `weather_wind` (`project.godot`): .x, .y the
wind's world x and z in m/s (the way it blows), .z the gust 0..1, .w a phase that advances at
`.82 + .12 x speed` rad/s (about 1 rad/s in clear weather, the old `TIME` rate; about 2 at
10 m/s), so motion never jumps when the speed changes. The phase wraps at 1000 turns; every
shader multiplies it by tenths only (1.1, 2.3, ...), so the wrap is a whole number of turns.
With no weather node (look tools, menus) the global is zero and the sways fall back to `TIME`.

- **Coconut fronds** (`scenery_frond.gdshader`, `frond_wind()`): downwind by
  (r / 4.5 m)^2 x (wind / 10)^2 x 0.4 m, r the distance from the crown axis (`frond_crown`,
  model space; capped at 1.2 x and 11.5 m/s), so about 0.4 m at a big frond's tip in a storm
  and 1 cm in clear weather; a slow flutter of 2.5-7 cm at the tips, more in gusts.
  Nothing more than 4.2 m below the crown moves. Each palm model has its own crown
  (`scenery_library.gd` `PALM_CROWNS`: Tall_A .99, 11.74, 0; Leaning_B 3.05, 8.70, 0;
  Juvenile_C .11, 2.28, 0). The midribs, nuts and crown parts (vertex-colour palette,
  `scenery_palette.gdshader`, `frond_wind_on`) run the same `frond_wind()`, so leaflets stay
  on their midribs; the bark (palette roughness above .9) never moves.
- **TF3 banana clumps and jackfruit trees** (`scenery_sway.gdshader`, `plant_sway()`): their
  StandardMaterial3D look (albedo x texture, roughness, specular, normal map) redrawn in a
  shader that sways every surface of the model by one smooth field, (height / top)^2: the top
  sways 6 cm (banana) / 7 cm (jackfruit) in a breeze, about twice that at 10 m/s, leans 10 /
  12 cm downwind and flaps with the gusts. The jackfruit's palette parts use the same function
  (`sway_on`). `scenery_banana.gdshader` (the older banana_leaf models) is kept.
- **Foliage, scanned leaves, old banana_leaf models**: the old sway unchanged up to 2.5 m/s,
  growing to about 2x (banana), 1.8x (foliage) and 2.4x (scanned leaves) by 10-11 m/s, plus a
  lean downwind of 0.1 m, 0.9 x `wind_strength` and 6 cm at the tip, and a gust flap.
- **Paddy** (`kerala_paddy.gdshader`, standing crop only): soft bright bands about 10 m apart
  running downwind in patches, at most +-5% at 10 m/s, faded out by 450 m.

Palm and jackfruit shadows come from the separate static shadow meshes (`*_shadow.res`) and
do not move; banana clumps cast their own shadows, which sway with them. The tree groups'
visibility bounds allow 0.6 m for wind (`scenery_lod.gd`).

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
