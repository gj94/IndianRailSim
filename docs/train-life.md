# People on the trains, seen from outside (13 December 2026)

A train passing a platform, a level crossing or the window of a train going the other way
was an empty shell: seated passengers were drawn only within 32 m of an outside camera (and
never from a cab), every door was shut on the run, the cab was empty, the last coach had
nobody at its door, and by night the open windows of a non-AC coach were black (only glazing
glowed). This adds what an Indian railway traveller sees:

| What | When and how far |
|---|---|
| **People in the open doors** of sleeper, general and second-sitting coaches (ICF, LHB, Amrit Bharat, Antyodaya): one in the doorway with a hand up on the rail, often a second and a third behind in the vestibule; four in ten of the front ones lean out and look the way the train goes; where two stand together they are as often turned to each other, talking | on the run, to 200 m |
| **Somebody sitting in the doorway**, feet on the footboard (four doors in ten that have anybody) | under 8 m/s and at a stand away from a platform (a train held at a signal), by day |
| **Behind the shut doors of the other side**: at three doors in ten of a non-AC coach (one in eight on AC) somebody stands looking out through the door's window | whenever the simulation's doors are shut |
| **AC coaches**: doors shut; one door in ten has somebody at it, open | on the run |
| **MEMU, DEMU, EMU**: doors open on the run, two to four people standing just inside each | on the run |
| **Vande Bharat, Tejas, Vistadome, double decker, vans, pantry**: nobody at a door, ever | |
| **Drawing into a platform, standing ready and leaving**: the open doors are on the platform side and fuller: up to four people at a door, women and children among those waiting behind the first to get down, half of them with a bag, a case or a sack at their feet (the platform's own luggage, `game/platform_luggage.gd`); AC coaches too, half their doors | from the AI's station approach until the train has left at 14 m/s; hidden while the simulation's doors are open and its own crowd gets on and off |
| **Faces at the windows** of every coach with seats: the simulation's own passengers in the window seats (the person the riding crowd draws when the camera is near), at most three figures a coach | 30 to 110 m from an outside camera; from 0 m when the camera is in a cab |
| **The guard** at the rear door of the last coach, in a white shirt, looking along his train: a **green flag** held up and waved before the train starts, as it leaves, as it draws in, and all the way through a station it does not stop at; a **green hand lamp** swung at night | to 200 m (the lamp to 400 m) |
| **Units and Vande Bharats**: the guard sits in the rear cab | to 140 m |
| **The crew in the leading cab**: loco pilot and assistant in sky-blue shirts, seated; every train with a cab, the player's own from outside too (never from inside the cab) | to 140 m |
| **The assistant's green flag** out of the cab's side window (a lamp at night) | while the train runs through a station without stopping |
| **The lit saloon at night**: a row of lit windows with the heads and shoulders of the people at them dark against the light; the vestibules lit too, so an open doorway is lit and whoever stands in it shows against it | every coach with seats within 225 m |
| **Diesel exhaust**: ALCos (WDM-3A, WDM-3D) smoke black under power, EMDs (WDP-4, 4B, 4D) and DEMU power cars a thinner grey, a wisp when coasting or standing; the generator van of an LHB rake (EOG) smokes steadily, at a platform too. The smoke is left behind over the train | to 320 m |
| **A train asleep**: from 22:00 berth coaches (sleeper, AC 3/2/1 tier) go dark to a blue night lamp with a reading lamp here and there, and the light their windows throw on the ground dims with them; general coaches, chair cars and units stay lit; almost nobody at a door | 23:30 to 04:30, easing either side |

Fewer people show at night (doors about half, windows two thirds), in rain (doors down to
a twelfth in heavy rain and shut where nobody is left at them, windows to half) and in the
small hours. Each person has a rank; those under the share for the hour and the weather are
drawn, so the same people stay as it thins. A train that has finished its service, and in a
journey any train the simulation has given no passengers (empty stock from or to a depot),
has nobody at its doors or windows (nor the guard at his); its crew and its lights stay.

Already there, not touched: tail lamps and the last-vehicle board (`game/coach_ends.gd`),
brake sparks (`game/train_effects.gd`), the riding crowd and the boarding and alighting at
platforms (`game/passenger_crowd.gd`).

## How

`game/train_life.gd`, `game/train_life_props.gd`; one line in `game/ported_train_view.gd`
(`finish_build` registers the view).

- **Who and where** is `plan_car()`: a hash of the train's id, the vehicle's place in the
  train, the side, and whether it is at a platform. Nothing is stored or saved: the same
  person is at the same door after a save and a load.
- **Figures** are the game's own people (`game/passenger_figures.gd`, read only): MultiMesh
  instances of the standing and seated figures at their levels of detail (full to 6 m, mid
  to 30 m, 45 m for people at doors, low beyond), parented to the coach. A coach is first
  given the mid and low figures at its doors and the low one at its windows; the full
  figure at the doors (within 26 m of the coach) and the mid one at the windows (within
  48 m, when the riding crowd is not drawing them: from a cab) are added when the camera
  comes near. Most coaches never need them, and each MultiMesh is a dozen calls to the
  renderer. The coach moves them; the people's vertex
  shader breathes, shifts and glances for them; the engine's visibility ranges cull them. No
  script runs for a figure once it is made.
- **The new people** (29 December 2026, `docs/people.md`, "At a coach door") are a head and an outfit, two batches with four levels: full detail only near, and only at the doors.
  The crew and the guard wear them as soon as an outfit marks sets of colours as `"crew": "pilot"` or `"guard"`; until then the old figures do.
- **A hand on the rail and the guard's raised arm** are the shader's umbrella arm (custom
  data `holds`); two talking are its talking pair (`talks`). Everybody at a door stands clear
  of the leaf swung in at one jamb (which jamb comes from the portal's leaves). **Uniforms** are seeds chosen so the shader's palette gives a white or a
  blue shirt (`uniform_seed`).
- **Open doors on the run**: `hold_doors()` cuts the doorway out of the body and swings the
  leaves in exactly as `game/passenger_portals.gd` does at a platform (its instance uniform
  `passenger_openings`, its leaves' poses), without touching the portal's own record, and
  only on the five or so meshes of a coach that reach a doorway (`door_meshes`, worked out
  once a model). One side of a coach at a time (the cut-out has one side): the coach's own
  side on the run, the platform side at a station. While the simulation has the doors (a
  station stop) ours are let go and the people at them hidden; they are back when its doors
  have shut. After a station the coaches go back to their own sides one by one over two
  minutes (somebody shuts a door, somebody opens another), at once where they are too far
  to be seen. The crowd rewrites every coach's doors when the simulation's side changes sign
  between two track edges: one portal of each train is watched every frame and the held
  doors are opened again in the same frame or the next.
- **The coach the player walks in** keeps its doors open but nobody stands at them: the
  doorway is his to stand in and look out of.
- **The lit saloon** is one unshaded panel just inside each body side, facing in, so the far
  one is seen through the near windows and everything between stands against it; and lit
  partitions across the coach a bay apart, which are what is seen through windows looked at
  along the train (shown only while the coach's own interior is not drawn). Brightness
  follows the global `train_night_glow`; hidden by day and on the coaches whose own ceiling
  lamps are on (the one the camera is at and two either side).
- **The flag** is one small mesh waved and rippled by its vertex shader; **the lamp** a
  camera-facing additive disc swung by its vertex shader.
- **Exhaust** is one `GPUParticles3D` on the stack of each diesel (stack places read off the
  models' roofs, `EXHAUSTS`), in world space; the manager sets `amount_ratio` from the
  train's throttle.
- **One manager** (`Manager`, a node under the journey), nothing per train:
  - ten times a second it looks at a slice of 16 vehicles of the trains within range (a busy
    station is gone round in under a second): which need people, whose doors change side,
    flag, steps, lit saloon, share;
  - the figures are made from a queue, **0.35 ms of batches a frame** (two or three; one on
    a frame that ticked; a batch is one figure's people on one coach, 1 or 2 MultiMeshes),
    nearest coach first: a 22-coach train is peopled in about two seconds, while it is still
    225 to 150 m away. Window faces are only made within 130 m. A tick plans at most two
    door groups and moves at most six coaches' doors, so a train's doors open in a ripple;
  - a coach's people are freed 300 m from the camera, a whole train's at once when it is
    further than that from end to end.
- **Never one instance of a MultiMesh.** The batches are filled as whole buffers. Setting a
  single instance afterwards (`set_instance_custom_data`) made the renderer read the buffer
  back and the main thread waited 5 to 50 ms: the guard's arm is raised by sending his
  16-float buffer again. Shares use `visible_instance_count` (people are sorted by rank).
- **Made ahead**: the flag, lamp, saloon and smoke materials and meshes are made and used
  once when the manager starts (while the journey loads): the first use of a material or a
  primitive mesh took 5 to 8 ms.
- **The riding crowd** keeps drawing the seats near the camera; the window faces here are
  hidden on a coach exactly while the crowd draws it (`train_visibility.gd seated_allowed`,
  with 1.5 m of overlap so nobody blinks out), and are seated again after a station call
  on the coaches where somebody at a window got on or off.

## Switches

- `TRAIN_GAME_NO_TRAIN_LIFE=1`: off (read once at start). Nothing is registered, made or run.
- `TRAIN_GAME_LIFE_STATS=1`: a `TRAINLIFE` line every ten seconds with the manager's
  main-thread time (average a frame, worst frame, worst tick, worst and average batch).

## Cost

Measured on 13 December with six other agents rendering on the same PC, so the
milliseconds are noisy; draw calls and primitives are exact. 1600x900, the studio
(`tools/look_train_life.gd --gpu`: the people shown and hidden in turn, four times each, in
one run; "off" hides everything this adds and leaves the held doors open).

| View (two 23-vehicle trains) | Draw calls off / on | Primitives off / on |
|---|---|---|
| Platform, 4.6 m from an ICF express, an LHB express passing behind it, day | 2539 / 2586 (+47) | 8.090 M / 8.154 M (+64 k) |
| 22 m off the same two trains, looking along them, day | 2508 / 2557 (+49) | 8.006 M / 8.063 M (+57 k) |
| The same view at 20:30, an ALCo on an ICF rake and the Antyodaya (lit saloons and partitions, smoke) | 1620 / 1677 (+57) | 4.871 M / 4.932 M (+61 k) |

Budget: +120 draw calls, +0.8 M primitives, +0.4 ms.

GPU milliseconds (medians of 120 frames a turn, off / on, alternated):

| Run | Off | On |
|---|---|---|
| Platform view, 08:06, the quietest moment of the night | 4.74, 4.69, 4.51, 4.55 | 4.70, 4.47, 5.02, 4.70 (+0.1 on average) |
| 22 m view, 07:40 | 4.68, 4.16, 4.13 | 4.99, 4.47, 4.21 (+0.2) |
| Night view, 07:45 | 3.11, 3.22, 3.24 | 3.19, 3.15, 3.34 (+0.05) |
| Night view with the partitions, 09:52 | 5.65, 5.81 | 5.80, 5.62 (0.0) |
| Platform view, 09:20, other agents rendering hard (everything twice as slow) | 7.92, 8.14, 7.94, 7.93 | 8.41, 9.14, 9.03, 8.26 (+0.7) |
| 22 m view, 09:22, the same | 7.75, 8.27, 8.48, 8.53 | 10.10, 9.11, 9.84, 9.99 (+1.5) |

| Platform view, 10:06, quiet, everything in (people behind doors, luggage, partitions) | 4.78, 4.80, 4.83, 4.81 | 5.00, 5.08, 5.13, 5.20 (+0.30) |
| The same at 10:08 without the full figure of the one man at a door 5 m from the camera | 4.31, 4.27, 4.30, 4.68 | 4.34, 4.40, 4.39, 4.76 (+0.09) |

So +0.1 to +0.3 ms when the GPU is to itself, most of it the full 15 000-triangle figure of
whoever stands in a doorway right beside the camera (as with the people on the platform
beside him), and several times that when the GPU is shared. After the last measurement the
full figure was cut back from 9 m to 6 m (a run after that, at 10:08, was noise again:
off 5.33, 5.19, 5.29, 4.75, on 5.29, 5.36, 5.76, 5.79). Measure on a quiet PC,
`TRAIN_GAME_NO_TRAIN_LIFE=1` against the default, or `tools/look_train_life.gd --gpu`.

Main thread (`TRAIN_GAME_LIFE_STATS=1`):

| | Average a frame | Worst frame |
|---|---|---|
| The studio, a train within range, nothing changing (60 to 100 frames a second) | 0.010 to 0.03 ms | 0.13 to 0.5 ms (a tick: 0.13 to 0.35 ms, ten times a second) |
| The studio, the ten seconds in which two 23-vehicle trains come into range and are peopled (169 batches, 42 vehicles; 93 frames a second) | 0.057 ms | 0.84 ms (a tick; it was 1.33 ms before a tick was made to stop after 0.45 ms); batches 0.074 ms on average, 0.27 ms at worst |
| The game, K1 from the cab into Kumbalam, standing and away again at twice speed (40 to 64 frames a second, a quiet moment) | 0.022 to 0.035 ms | 0.21 to 0.34 ms; 0.80 ms in the ten seconds with 15 batches (a tick of 0.55 ms and a batch of 0.25 ms in one frame; batches 0.096 ms on average) |
| The game, K1 from the cab at four times speed for six minutes of railway, two to six trains about (22 to 58 frames a second) | 0.02 to 0.07 ms | 0.2 to 0.9 ms |
| The game, K1 from the cab at eight times speed for five and a half minutes (60 to 72 frames a second, a quiet moment; 35 ten-second windows after loading) | 0.015 to 0.065 ms | 0.14 to 0.64 ms |
| The game, Ernakulam Junction platform 2 at 20:26, seven trains about, a passenger train drawing in and being peopled (27 to 34 batches in ten seconds; 40 to 45 frames a second) | 0.047 to 0.055 ms | 0.57 to 0.82 ms (ticks 0.34 to 0.47 ms, batches 0.14 to 0.16 ms on average, 0.29 ms at worst) |
| The game on a platform with six trains in range (the PC at 5 to 20 frames a second under the other agents) | 0.03 to 0.11 ms (a tick nearly every frame at that rate: 0.1 to 0.3 ms a tick) | 0.3 ms |

Last runs of the night (10:13 and 10:16, Kumbalam platform, K1 drawing in at twice speed,
60 to 90 frames a second): 0.019 to 0.044 ms a frame once the journey is in view, worst
frames 0.17 to 0.66 ms. The ten seconds in which the journey comes into view (the loading
screen ending, 70 batches, the train's models met for the first time) had one frame of 1.2
and one of 1.5 ms, and the very first tick of a journey (the station roads read, once) took
1.2 to 1.4 ms: over the 1 ms rule, twice a journey, both while the loading screen is still
up or just gone. A tick now stops after 0.45 ms and goes on next time, and no batch is made
on a frame whose tick ran long; what remains is single steps (a coach's first build, a
model's doorway meshes) that take longer than that when the renderer is busy.

Found and fixed on the way: 30 to 75 ms stalls when the guard's flag came out
(`MultiMesh.set_instance_custom_data` on a buffer-filled MultiMesh, see above), 5 to 8 ms on
the first use of each new material, 7 to 25 ms coaches when a whole coach was made in one
tick (now a queue of batches). When the renderer's thread is saturated (the loading screen,
or this PC with seven agents rendering) every call to it can wait, and a batch then takes
2 to 6 ms: that is the price of making anything on the main thread at such a moment, and
the reason the batches are small.


## Looking at it

`tools/look_train_life.gd` is a studio: two straight tracks, one or two trains of any
family running past each other, a camera, a sequence of pictures; about 20 s to the first.

```
<godot> --path . --resolution 1600x900 --script res://tools/look_train_life.gd -- --trains=icf,lhb --view=platform --shots=6 --every=1 --speed=10
  --view=platform|close|mid|far|cab|door|tail|head|cabfront|roof|doorcam (--car --side --z --off --dz --y)
  --trains=icf_wdm3a (an ALCo), antyodaya (WDP-4D and generator vans), demu, memu3, vb8, lhb, tejas ...
  --time=21:00   --rain=0.8   --power=1 (throttle: smoke)   --through (as if running through a station: flags out)
  --stats (draw calls, primitives)   --gpu (render time, people shown and hidden in turn)   --dump (which doors are open on which coach)
```

In the game, K1 at its first stop (it draws in at 07:22:20 and leaves at 07:24:40):
`--dev-time=07:22:10 --dev-view=platform:Kumbalam --dev-shot=<png> --dev-shot-after=14`.
A passenger train drawing into Ernakulam Junction at night:
`--dev-time=20:25:50 "--dev-view=platform:Ernakulam Junction:2" --dev-shot-after=38`.

Pictures and films of 13 December: `.local/life/trainlife/` (`best-*.png`,
`film-game-kumbalam-arrival.mp4` from the game, `film-platform-passing.mp4` from the studio).

## Tests

`tests/test_train_life.gd` (22): every model has a class; nobody at the doors of sealed
stock, locomotives, vans; the same plan on every call and another on another train; how many
doors are open on sleepers and AC coaches; everybody inside the body at a door that is open
on the open side, nobody on the steps at a platform; the platform side is the side asked
for and fuller; fewer at night, in rain and in the small hours, and which coaches sleep;
faces only at window seats; the guard alone at the rear door on the open side; flag by day,
lamp at night, through a station and before the start, neither otherwise; the crew either
side of the cab facing forward; staff in uniform; holding doors open leaves the portal's
own record alone, never moves a leaf the simulation is moving, and tells only the meshes at
a doorway; every diesel has a stack on its roof and smokes harder under power; the crew of
a hood unit sit inside its cab; a coach shows at most three figures at its windows and a
woman stays a woman; luggage only with people waiting to get down, and the man in the
doorway stands off the jamb the open leaf is at; people behind shut doors are on the other
side, inside the body, looking out; two talking face each other and share their turns.
And the manager itself on a real ICF express (headless,
6 s): it peoples the coaches near the camera and not the far ones, cuts the doorways it
holds without touching the portal's record, seats the crew, makes the mid figures beside
the camera, stands the guard at the rear with his flag out, and lets everything go and
shuts the doors when the camera is 6 km away.

## Limits

- One side of a coach has its doors open at a time (the body's doorway cut-out is one
  instance uniform with one side). Away from stations half the coaches show an open door to
  a watcher on one side; at a platform, the platform side. The other side has only the
  people behind its door windows.
- When a train stops at a platform the people at its doors go as the simulation opens the
  doors (its own crowd then gets down from the seats); the door leaf snaps shut and swings
  open again in that moment.
- The pantry car, generator vans and locomotives have no doorway that can be shown open
  (`passenger_portals.gd` makes none for a vehicle without seats): where the last vehicle is
  one of them the guard rides the coach next to it.
- The guard and the crew are passenger figures in the nearest clothes (no cap, no badge).
- New people at the windows hold their hands as for a phone, paper or bag, but the thing itself is drawn only by the riding crowd.
- Cost of the new people (29 December 2026, 3840x2160, High, RTX 4090 Laptop, `tools/look_train_life.gd --trains=icf,lhb --gpu`, people shown and hidden in turn, eight
  pairs each): from the platform 0.34 ms against 0.15 ms with the old ones, from the cab 0.18 against 0.08. A train coming in (`--late=lhb|memu3`): longest frame 6.0 to 6.5 ms
  against 5.7 to 6.9 ms, no pipeline compiled.
- The glazing of AC berth coaches keeps its own evening glow in the small hours (one global
  for all glass, `game/fleet_surface.gd`); only the saloon behind it goes dark.
- Smoke rises through a platform roof or a bridge over the line.
- A manually driven train has no station approach: its doors change to the platform side
  when it stops, not as it draws in.

## Playtest

1. Stand on a platform (on foot, or `--dev-view=platform:<station>`) as a passenger or
   express train draws in, stands and leaves: people at the doors on your side as it comes,
   some with a bag at their feet, gone while the doors are open, back as it starts; the
   guard at the last door with his flag as it leaves.
2. The same from the platform across the tracks: shut doors on your side, a face at the
   window of some.
3. From the cab or a passenger window, meet a train the other way: faces at its windows,
   men in its doors (two of them talking, one leaning out to look ahead), two people in its
   cab.
4. Wait at a signal behind a red: people sit down in the doorways of your own train (head
   out, or the outside camera). Walk to a door of your own coach: it stands open, and
   nobody is in your way.
5. Night (after 19:00): a passing train is a row of lit windows with heads in them; after
   23:30 the sleepers are dark and the general coaches still lit; the guard's lamp is green.
6. Heavy rain: most doors shut, few people at them.
7. A Vande Bharat or a Tejas: never an open door.
8. A diesel (a WDM-3A on an ICF rake, a WDP-4D on the Antyodaya, a DEMU on the Kottayam
   line): smoke from the stack, thick as it pulls away, a wisp when it coasts.
9. A train running through a station you stand at: the guard's flag at the last door, the
   assistant's out of the cab window.
