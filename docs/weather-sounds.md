# Weather sounds (night of 7-8 December 2026)

The user asked for convincing monsoon weather, "Light/Medium/Heavy/Stormy", to "feel realistic
driving in a stormy weather at night". This is its sound: rain by its rate and by where you
are, thunder after the lightning, the wind's gusts, the cab's wipers, and trains in the wet.
All presentation: `game/weather_audio.gd` reads `game/weather_state.gd` (written by the
weather, `game/weather_driver.gd`, and the windscreen, `game/windshield_rain.gd`), the
listening space (`game/listening_space.gd`) and where the trains are; it changes nothing the
railway does, and the day's replays are unchanged.

**Nobody has listened to any of it.** Every judgement here is from numbers: levels against the
game's own mix, spectra, event rates, clipping. Constants to adjust by ear are listed at the
end.

## What you hear, by place

| Where | Rain | Also |
|---|---|---|
| Outside (free camera, beside the track, on a platform in the open) | hiss of the rain, drops on leaves, ballast and earth, drops into puddles (as they form) | the shed nearby drumming; gusts; trains' wet wheels and spray |
| Under a platform shed (on foot) | the corrugated sheets drumming overhead (single pings in light rain), the open rain beyond the roof 6 dB down | water pouring off the shed's edge, placed on the drip line nearest you; after the rain the edge drips |
| In the cab | the steel roof drumming (muffled by the insulation and ceiling); drops ticking on the windscreen, many more at speed, a spatter driving into heavy rain; the outside rain through the shell (barely) | wipers; a passing train's spray hitting the screen; thunder through the shell; your own wheels' spray under you |
| In a coach | the roof's patter, muffled; at a sealed window drops ticking on the glass; through an open (non-AC) window the rain outside | thunder; gusts muffled |
| Head out | the rain as outside, and drops pelting you and the cab side at speed | gusts loudest here (with your train's own wind); the windscreen's spatter beside you (from the cab) |
| In a tunnel | the rain fades out over the first metres (the bore, or the weather's `shelter`) | thunder 85 % down |

Places ease into each other over about 80 ms (`place` in the node: outside, canopy, cab,
coach, head_out). Inside or outside comes from the listening space; a locomotive's
compartment (or the cab view) is the cab. Under a shed is worked out from the walker's
platform position against the face's shed (`station_platform_civil.gd shed_span`, the roof's
width as `shelters()` draws it), with soft edges (1.5 m along, 1 m across).

## Rain by its rate

The weather gives `rain` 0..1; the sound turns it into a rain rate: light 2.5 mm/h, medium
7.9, heavy 25, stormy 80 (`rate_mm_h`: 2.5 x 32^((rain - .25)/.75); drizzle below light).
Rain's sound power grows about as the rate to the 1.2 (more drops, and bigger ones), so the
hiss's amplitude goes as (rate/80)^0.6: 12 dB a decade, light rain 18 dB under a storm.
Drops you can count reach their full number by moderate rain (sqrt(rate/6)); after that the
hiss of the rest covers them, and a second copy of the drops at another pitch doubles them
in heavier rain. Gusts lash the surfaces: rain layers up to +3.5 dB in a full gust.

Opinionated calls:
- **Light rain is drops, not hiss**: in light rain the drops sit about 4 dB over the hiss in
  level and their peaks 25 dB over it; in a storm the hiss is 7 dB over the drops.
- **The windscreen takes rain by speed**: the drops striking it go as (3 + speed + 0.4 wind)
  (m/s; the 3 is the rain falling onto the raked glass), so at 90 km/h about 9 times as many
  as at a stand in still air; at a stand you hear the roof, at speed the screen.
- **Wet rails squeal less** (water lowers the wheel-rail friction): curve and flange squeal
  -6 dB at full wetness; the rolling's hiss above 900 Hz -2.5 dB and the clacks' top 25 %
  lower, "a touch duller". `platform_audio.gd` `wet_rail` (set from `wetness`); 0 when dry,
  where the factors are exactly 1, so the sound-sameness digest is unchanged.

## Thunder

Each strike in `WeatherState.lightning` ({at, distance, direction, brightness}) is heard
`distance` / 343 m/s after its flash (scheduled on the sound's own clock, held while paused;
strikes more than 2 s past their sound when first seen are not played). Under 2.2 km it is
a near strike: a crack, the ripping of the low channel, a rolling rumble; farther, a long,
low, dull roll. The file nearest in distance is played, never the one played last in its
bank or overall; pitch varies (near 0.93-1.06, far 0.86-1.04). Each of three voices has its
own low-pass for the air past the file's own distance (a near file dulls fast beyond 900 m)
and sits 40 m away in the strike's direction (panning 0.7: diffuse but placed). Inside the
cab or a coach the shell takes the crack's top and keeps most of the low roll (0-2 dB down):
a 600 m strike lifts a running cab's sound by 8 dB for half a second.

The bank's thunder is made by a physical model (below): the farther a file's strike, the
less crack it has for the same peak, so the level law on top is gentler than the inverse
square: 0 dB at 600 m and 12 dB a decade near; -10.8 dB at 5 km and 8 dB a decade far;
brightness +-2 dB. Fitted so the A-weighted level falls steadily through the banks' meeting.

## Wind gusts

`wind` (m/s, gusts included: stormy 10 rising to 21.5) and `gust` 0..1. Two beds: the low
roar of the air (amplitude (wind/12)^1.5: wind noise's power grows about as its speed cubed)
and the thrash of palm fronds and leaves ((wind/12)^2, more in a gust). Silent under about
3 m/s (clear and hazy weather). Two voices of each at different pitches, so that the beds' own swell never repeats
(docs/sound-loops.md). A gust also opens a low-pass (1.2 -> 12 kHz). Outside 1,
under a shed 1.15, head out 1.6, inside through the shell.

## Wipers

From the windscreen code's `wiper_mode` and `wiper_phase` (`game/wipers.gd`: a cycle out and
back, the blade on a crank-like sine profile, 0.92 s fast, 1.5 s slow, intermittent a 1.6 s
cycle and 5 s at rest): in the cab only (a quarter as loud leaning out of the cab window).
- the geared motor's whine while it runs (pitch by speed, a little lower and louder on a dry
  screen: the load);
- the blade's swish, as loud as the blade is fast (sin of the phase), wetter on a wet screen;
- the rubber lip flipping over at each end of a stroke (the far end, and the bottom when it
  runs on; not when it parks);
- squeaks and judder at the ends of the stroke on a drying screen: the sound keeps its own
  water film (rain on the glass, more at speed; each pass of the blade clears most; it dries
  without rain); squeak chance (0.3 - film)/0.3;
- the thunk as the arm parks.
Never the same flip, squeak or park sample twice running.

## Trains in the wet

For the three nearest moving trains within 80 m (yours included): the hiss of wheels on wet
rail (wetness x (speed/25)^1.5) and the spray thrown off the wheels and out of the four-foot
(heavier with the rain and the puddles, x (speed/22)^2), at the point of the train nearest
you, at rail height. Your own train's from inside is through the floor, about 17 dB down; head
out, 4 dB down. A train passing within 8 m of your cab at over 12 m/s throws its spray on
your windscreen (a burst of spatter, by its speed squared).

## After the rain

Two water stores: the shed's sheets (fill in 10 s, drain in 45 s) and the trees (30 s, 150 s).
The runoff follows the sheets' water; when the rain is light or has stopped, the edge drips
instead (eight points, each at its own pace), and the trees drip on (big drops on leaves,
water and earth). In changing weather the station keeps dripping between showers.

## Frogs and crickets (an opinionated extra)

A Kerala monsoon night is loud with frogs and crickets in the paddies, ditches and trees by
the line, through the rain and after it; without them a wet night sounded empty. One stereo
bed (`night-chorus`): Indian bullfrogs' deep pulsed croaks in bouts (formants 330-480 and
900-1300 Hz, 60-90 pulses a second), a chorus of smaller frogs croaking at 0.6-0.8 kHz in
bouts (the commonest call in a recording of frogs after rain in Kerala), tree frogs' tonal
"tak" in short runs (1.8-2.6 kHz), a few narrow-mouthed frogs' rasp (2.5-3.2 kHz pulsed at
100-150 Hz), crickets' chirped trills
(4.5-5.5 kHz) over a far katydid hiss, each caller at its own distance and pace. Heard at
night by the railway's clock (rising 18:30-19:15, falling 05:30-06:15; a little by day), on
wet ground (wetness), drowned by a downpour (half at 60 mm/h), half as loud at a station,
through the shell inside. Its own channel, Frogs & crickets: mute it if it is not wanted.

## The mixer

Seven channels after the detail sounds, each with its own bus (sending to the train output, its
limiter), level and mute (`audio_preferences.gd WEATHER`, `audio_menu.gd WEATHER_ORDER`;
Home's mixer lists them too): Rain (`rain`, WeatherRain), Rain on roofs & glass
(`rain_roof`, WeatherRoof), Thunder (`thunder`, WeatherThunder), Wind gusts (`gusts`,
WeatherGusts), Wipers (`wipers`, WeatherWipers), Wet wheels & spray (`spray`, WeatherSpray),
Frogs & crickets (`night`, WeatherNight).
The Quiet / night preset sets thunder -4 dB and roofs -2 dB. In the Approved track reference
none of them plays; paused or loading, all hold.

Under each rain group, each of its layers has its own level and mute too (the user, 7 December
2026; `audio_preferences.gd RAIN_LAYERS`, listed right after their group): under Rain the hiss
(`rain_hiss`), drops & pelting (`rain_drops`: the drops beds and the pelt head out), puddle
splashes (`rain_puddles`) and drips from trees (`rain_drips`); under Rain on roofs & glass the
shed drumming (`shed_drum`: canopy drum and drops), water off shed edges (`shed_runoff`: the
runoff and eave drips, placed where they fall), the cab roof (`cab_roof`), the windscreen
(`windscreen`: both glass beds and the spatter) and a coach's roof and windows (`coach_roof`).
They have no bus of their own: `weather_audio.gd` multiplies each layer by its level as it sets
it (`MIX`), so the group's bus level and filter still apply over them; the Approved track
reference ignores them.

Also in the mixer: **Your train's automatic horn** (on by default). Off, the horn the AI sounds on
your own train when it drives (departure calls, `engine_audio.gd`; whistle-board and crossing
blasts, `traffic_presentation.gd`) stays silent; other trains keep theirs and H always sounds.

## The sounds (assets/sounds/weather/)

All synthesised by `tools/audio-source/weather_bank.mjs` (Node, no dependencies, seeded;
`node tools/audio-source/weather_bank.mjs assets/sounds/weather [name ...]`), 48 kHz PCM16,
seamless loops where looped. `provenance.json` has every file's level, peak, centroid and
hash. No recordings, no downloads.

- **Rain** is built from single drop impacts laid down as a Poisson process, drop sizes from
  the Marshall-Palmer distribution for the bed's rain rate, each drop's loudness from its
  kinetic energy (D^3 v^2, terminal speed after Atlas 1973). Each surface is a small model:
  a leaf (a click, the leaf's flexing modes 0.7-2.6 kHz, lower for broad banana and coconut
  leaves), ballast or earth (a splat of spray, a little thump, a few droplets landing), water
  (the impact, and for many drops the entrained bubble's rising Minnaert "plink", 1-12 kHz by
  size), a corrugated sheet (six panel types, nine ringing modes each from 280 Hz to 7 kHz and
  a faint boom), the steel cab roof under its ceiling (low, damped modes, with four or five
  larger drops a second ticking through clearly, 1.2-4.2 kHz), the laminated windscreen (short
  bright modes and a splat, sixteen patches of glass with their own modes so the drops do not all ring alike, many small drops,
  over a 0.6-7 kHz wash), a coach roof under a false ceiling (fewer, softer ticks). Thousands
  of drops a second on a fixed surface are laid down as impulse trains through each panel
  mode's resonator (one filter per mode). Under the drops, band-shaped noise for the ones too
  many and too far to tell apart.
- **Thunder** is a tortuous-channel model (Few 1969; Ribner and Roy 1982): a lightning channel
  of 8 m random-walk segments (about 16 degrees between neighbours) from the cloud to the
  ground point, with branches and the cloud's own horizontal discharges; each segment sends an
  N-wave mostly at right angles to itself, lengthening with distance; the low channel's
  metre-scale kinks add short N-waves (the ripping and crackle of a near strike). Arrivals at
  343 m/s are laid down by distance band and each band takes the air's absorption for its
  distance (ISO 9613-1 at 25 C and 85 % humidity: a monsoon night), then a slow tail of
  echoes off the hills and the cloud base. Near: 380-1040 m (first arrival), 11-12 s, 32 kHz;
  far: 3.5-11 km, 15-16 s, 16 kHz. Since 7 December 2026 the N-waves are shorter, the near
  low channel crackles more and the echo tails are less muffled, so more of the energy sits in
  the crack and upper roll (200 Hz-2 kHz), as recordings show; each file is levelled to the
  A-weighted level it had before (`aDb` in the generator), so the level law above still holds.
- **Wind**: a low roar with two faint wandering whistles; the rustle and thrash of fronds.
- **Wipers**: a geared motor (commutator whine at 432 Hz, worm gear at 144 Hz, brush noise),
  the wet blade's swish, three lip flips, two stick-slip squeaks and two judders, two parks.
- **Wet wheels**: a fine sizzle (2-9 kHz); spray: a splashing wash.
- Sparse beds (drops, drips, the frogs) loop every 5-11 s; each wanders a few per cent in
  pitch over 13-37 s in the game, so a drop that stands out does not come back as a rhythm.

| File | | What |
|---|---|---|
| rain-hiss, rain-drops, rain-puddles, rain-drips | stereo | the open rain; drops near you; drops into water; after the rain |
| canopy-drum, canopy-drops, canopy-runoff, eave-drips | | the shed's sheets in heavy and light rain; water off its edge; its edge dripping |
| cab-roof, cab-glass, cab-glass-dense, coach-roof | | the cab roof; the windscreen's ticks and spatter; the coach roof |
| wind-roar, wind-rustle | | the wind |
| wheel-hiss, spray-wash | mono | wet wheels, spray |
| wiper-motor, wiper-swish, wiper-flip-0..2, wiper-squeak-0..3, wiper-park-0..1 | mono | the wipers |
| thunder-near-0..4, thunder-far-0..4 | mono | thunder |
| night-chorus | stereo | frogs and crickets |

## Levels

Set against the game's own mix, where a passing express's loudest second is about -24 dBFS
and the running sound in a cab or coach at 100 km/h is about A -28 dBFS: a storm in the open
about 10 dB under a passing train, under a shed's sheets about 5 dB under, light rain 11-13
dB under a storm. All in dBFS on the master, A-weighted RMS unless said; no clipping
anywhere (the bank's files peak at -1 dBFS at most, the output's limiter at -0.8).

**The weather sounds alone** (`tools/capture_weather_sounds.gd`, headless, 8 s each; the cab,
coach and head out at 90 km/h; the wind of each level, no gust):

| Place | Light | Medium | Heavy | Stormy |
|---|---|---|---|---|
| Outside | -45.3 | -40.9 | -37.5 | -33.9 |
| Under a shed | -43.0 | -38.6 | -34.6 | -29.0 |
| Cab, 90 km/h | -45.8 | -42.0 | -36.5 | -34.8 |
| Cab, at a stand | -52.0 | -46.4 | -41.4 | -35.7 |
| Coach (closed) | -52.6 | -46.8 | -41.0 | -35.2 |
| Coach, at an open window | -47.7 | -44.3 | -39.5 | -34.5 |
| Head out, 90 km/h | -40.0 | -36.0 | -32.3 | -29.5 |

A stormy gust (21.5 m/s) on its own, outside: -32.3 (over 45 s). The wipers on their own in the cab at a
stand: about -38 to -40 (fast, slow; wet), -35.6 on a dry screen at fast (the motor's load,
the squeaks).

**Thunder alone**, outside, from 1 s before it arrives, 18 s (bank file by distance):

| Strike | A-weighted RMS | Loudest 100 ms | Peak | Crack (first 0.3 s) centroid, share over 2 kHz | Within 20 dB of its loudest |
|---|---|---|---|---|---|
| 400 m | -37.8 | -13.5 | -2.7 | 189 Hz, -23.5 dB | 3.3 s |
| 900 m | -43.8 | -16.5 | -4.7 | 235 Hz, -24.5 dB | 3.9 s |
| 1.8 km | -46.8 | -19.4 | -8.4 | 155 Hz, -34.0 dB | 4.9 s |
| 3.5 km | -52.3 | -21.5 | -12.2 | 100 Hz, -52.5 dB | 9.5 s |
| 6 km | -56.6 | -24.5 | -14.1 | 63 Hz, -69.6 dB | 9.1 s |
| 10 km | -59.0 | -26.8 | -15.8 | 70 Hz, -63.7 dB | 8.7 s |

Near: a crack and a short, bright rumble; far: a long, low, dull roll. A first fit of the
level laws stepped 9 dB down where the banks meet (1.8 km -43.4, 3.5 km -52.6); refitted.

**In the real game** (`tools/record_weather_sound.gd`, the development launcher, Movie Maker
lockstep; V011, a Vande Bharat, at 21:30 at about 108 km/h; Ernakulam Junction platform 1):

| Recording | km/h | Master RMS / A / peak / clipped | Train A | Rain A | Roofs & glass A | Thunder A (peak) | Gusts A | Wipers A | Spray A | Frogs A | Weather ms (median / 90 %) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| cab-light | 109 | -23.2 / -28.4 / -5.9 / 0 | -29.1 | -81.2 | -44.1 | -360 (-240) | -98.3 | -42.3 | -50.4 | -74.2 | 0.165 / 0.291 |
| cab-heavy | 109 | -22.8 / -27.7 / -6 / 0 | -29.1 | -73.2 | -36.4 | -360 (-240) | -77.3 | -39.8 | -43 | -74.4 | 0.164 / 0.219 |
| cab-stormy | 109 | -21.5 / -27.3 / -3 / 0 | -29.1 | -70.3 | -34.8 | -45.4 (-5) | -70.6 | -39.8 | -43 | -80.2 | 0.173 / 0.288 |
| canopy-stormy | 5 | -25.8 / -28.7 / -4.5 / 0 | -44.2 | -39.8 | -29.2 | -46 (-4.7) | -44.7 | -360 | -66.3 | -61.9 | 0.177 / 0.284 |
| coach-heavy | 109 | -22.6 / -27.6 / -4.9 / 0 | -29.0 | -72.6 | -41.2 | -360 (-240) | -74.1 | -360 | -43.3 | -75.3 | 0.164 / 0.284 |
| passing-heavy | 109 | -20.5 / -23.1 / -0.8 / 0 | -23.7 | -38.2 | -69.1 | -360 (-240) | -55.1 | -74 | -38.7 | -48.1 | 0.152 / 0.26 |
| headout-stormy | 109 | -16.6 / -18.5 / -0.8 / 0 | -19.3 | -30.5 | -45.1 | -47.8 (-6.2) | -41.9 | -51.9 | -31.1 | -57 | 0.167 / 0.291 |
| cab-standing-light | 0 | -42.7 / -46.1 / -19.3 / 0 | -71.9 | -81.5 | -51.7 | -360 (-240) | -94.2 | -47.6 | -360 | -92.3 | 0.157 / 0.267 |

(Train A: the train sound's buses together, all trains. -360 / -240: nothing on that bus.
Peaks of -0.8 are the output's limiter catching the AI driver's horn, not the weather.)

- **The cab** (V011 at 108 km/h, wipers on auto): the rain on roof and glass sits 15 dB under
  the running sound in light rain, 7 dB under in heavy, 6 dB under in a storm; the wipers
  13-10 dB under. A 600 m strike lifts the whole cab's sound by 8 dB for half a second (100 ms
  levels -22 -> -14 dBFS) and its rumble is heard for about 2 s; a 5 km roll stays 10 dB under
  the running sound, felt more than heard, as in a running cab.
- **Under the shed** at Ernakulam Junction platform 1 (found: 561 m along the road, 3.7 m out),
  in a storm: the sheets' drumming and runoff A -29.2, the open rain beyond -39.8, gusts -44.7,
  the trains in the station -44; a 900 m strike lifts it from -27.5 to -18 dBFS.
- **In a coach** (V011's middle car, a sealed chair car, heavy rain): the roof's patter and the
  window's ticks 14 dB under the running sound.
- **A train passing in heavy rain** (V011 at 108 km/h, 3.5 m from the track): its rolling roar
  -22.5 dBFS, its spray's wash -33 on top of it (a different band: the roar's centroid about
  320 Hz, the wash's 1-4 kHz), the rain -38, frogs -46 before and after.
- **Standing in light rain, wipers intermittent** (V011 at its origin, 18:13): six wipes, six
  flips at the far end, six parks, and a squeak or judder every wipe; too many for steady
  light rain, so rain now falls onto the raked glass at a stand (`screen_flux`'s 3 m/s) and
  squeaks are left to drizzle and drying screens.
- **Head out in a storm**: the rain -30.5, your train's wind -33, gusts -42, your own wheels'
  spray -31 under the rolling's -21; a 1.2 km strike at -20 under the horn the AI sounded.

The first round of recordings (before the levels were set from them) had the coach roof 17.5
dB under a chair car's running sound (raised 4 dB), the near thunder barely over a running cab
(+3 dB and less muffled), and the windscreen ticks in light rain at speed as loud as the cab's
whole rain in heavy (7 dB down).

## Cost

- **GPU: none**; no draw calls, no primitives.
- **Main thread**: `weather_audio.gd`'s own frame in the real game (V011's cab at 108 km/h,
  light to stormy; the PC busy with three other agents' runs): median 0.16-0.17 ms, 90 % 0.22-0.29
  ms. On its own, headless, in heavy rain in the cab: 0.053 ms (the rain's layers 0.021, the
  wet wheels 0.008, the gusts 0.006, wipers and thunder 0.003 each). **Clear and dry: 0.0024 ms**
  (every player stopped, nothing done but the check). Inside the 0.4 ms an agent may take.
- **Mixer**: only what is heard plays; a layer is stopped half a second after it falls silent
  and its volume is sent only when it changes by 0.05 dB. In a stormy cab at speed about 15
  voices (roof, two layers of ticks, spatter, the rain through the shell, roar, rustle, motor,
  swish, the wipers' one-shots, two of spray, thunder); in clear weather none. Ten buses (seven
  channels, three thunder voices), at most one low-pass each.
- **Memory**: the bank is 25 MB of PCM (38 files), read once with the first journey's loading
  (75 ms) and kept.
- **The train sound**: three multiplications by `1 - k * wet_rail`.

## Checks and tools

- `tests/test_weather_audio.gd`: the rain rate and loudness laws; clear weather plays nothing
  and does nothing a frame; rain by place (the shell, the cab roof only in the cab, the shed's
  sheets over the open rain, runoff); light rain is drops and a storm is hiss (as heard, each
  file's own level); the windscreen ticks grow with speed and spatter at speed in heavy rain;
  thunder arrives at distance/343 s, near ones crack and far ones roll, far quieter; forty
  strikes never repeat a file twice running and use most of the bank; gusts by place; the
  wipers flip at each end, squeak on a dry screen and not a wet one, park once, stop, only in
  the cab; frogs and crickets on a wet night, little by day, none on dry ground, faint in the
  cab, drowned by a downpour; wet wheels hiss and spray and the train sound hears the rail is wet (and dry is
  identity); the station drips on after the rain and is still ten minutes later; paused, all
  holds; the mixer's six channels (buses, levels, mutes, presets, menu names); the bank on
  disk loops, its thunder distances match, nothing clips.
- `tools/capture_weather_sounds.gd`: the weather sounds alone, headless (every place by
  level, a gust, thunder at six distances, the wipers dry and wet).
- `tools/record_weather_sound.gd`: the real game through the development launcher, Movie
  Maker lockstep, the master, the train's buses and the weather's buses; `--wipers`,
  `--strike=near@4,far@20`, `--under-shed`, `--trackside-ahead=<m>`, `--weather-hold=<level>`.
- `tools/audio-comparison/weather_sounds.mjs`: level, A-weighted level, peak, clipping,
  centroid, band shares, the 100 ms level's spread, impacts a second, a thunderclap's crack
  against its roll.

## To adjust by ear

`LEVEL` in `game/weather_audio.gd` (each layer's level at a storm in its place), `NEAR_LIMIT`
(where the crack bank gives way to the roll), the rate law's 0.6, `screen_flux`, the
wipers' squeak threshold (0.3 of the film), the water stores' times, `WET_SHELF_DB`,
`WET_DULL`, `WET_SQUEAL` in `game/platform_audio.gd`.
