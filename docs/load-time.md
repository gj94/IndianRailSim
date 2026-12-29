# From the icon to a playable service

24 December 2026. The user: "In 2026, a game cannot take so long to load on a high speed SSD."
The disk was never the reason: a load was almost entirely one thread working things out.

## What took the time, and what was done

| Cause | Cure | Where |
|---|---|---|
| The railway (graph, planner tables) and the scenery's plans were worked out from the route data at every start, always with the same result | Worked out once by the build and read back | `sim/prepared_railway.gd`, `game/prepared_scenery.gd`, `tools/prepare_railway.gd` |
| What is still worked out ran in script | Ground height, clearance and track lookups in the native library, to the bit the same | `tools/native/railcore/src/rail_ground.*` |
| Builder threads got in each other's way (below) | The clearance checks all of them share answer from the native library, not from script dictionaries | `game/scenery_clearance.gd` |
| Files were read one after another when first needed | Read on four threads from the moment Home is up | `game/read_ahead.gd` |
| The graphics driver compiled about 1,200 programs behind the loading picture | Asked for from Home on, one kind of surface at a time | `game/pipelines_ahead.gd` |
| Everything it had compiled was thrown away once more as the journey opened (below) | The shadow filter is set only when it changes | `game/graphics_options.gd set_shadow_filter()` |

## Three findings worth remembering

**Script threads slow each other down over names.** Reading a named field or key
(`d.key`, `d["key"]`, `thing.field`) counts a reference to the name's string. With eight
threads reading the same name that count is fought over: about 64 ns alone, 1,100 to 1,800 ns
with eight. Whole numbers and vectors as keys, array indexes, packed arrays, own members,
locals and sums are not affected. In a loop that runs on several threads, read the fields
once into locals before it, or use packed arrays.

**The drawing thread is one of the pool's threads.** With a render thread of its own
(`--render-thread separate`, as the game runs) Godot runs it on the worker pool. When it
waits it takes whatever job is left in the pool, and a graphics program can take the driver
two to six seconds: the picture stands still for as long. So never queue more programs than
there are free threads. `loading_curtain.gd` counts the free ones (`FREE`, half the PC's
threads) and `pipelines_ahead.gd` asks for one kind of surface (5 to 12 programs) at a time.

**Setting a shadow filter throws away every graphics program**, even when it is set to
what it already is (`RenderingServer.directional_soft_shadow_filter_set_quality` and the
positional one: the engine's `set_default_specialization` clears every shader's programs).
The game did so twice at each start of a journey and whenever a graphics option was
applied. Go through `graphics_options.gd set_shadow_filter()`, never to the server directly.

## What the prepared railway may not do

It must be the railway the laying out leaves, no more and no less. Two things that looked like
improvements were not, and the day's replays (`tools/reseal-day.mjs`) showed them when a
comparison of the data had not:

- **Routes worked out early.** A signal's list of routes is kept from the first question on,
  with costs from the speed limits of that moment, and some limits go by the time of day. A copy
  with every list in it changed two of 64 replays. It now holds the lists the laying out asked
  for; the others are kept apart for the warm-up, and only those no timed limit can bear on.
- **A list made late.** `rail_world.gd _station_move_signals()` keeps a list of the signals round
  the depots, by the number of signals and depots. A saved state puts new signals in place of the
  old ones and the number stays, so after every restore (each prepared start, each saved game) the
  list named signals nobody used, and `_without_station_moves()` missed the routes set for moves
  to and from a depot: such a move could still turn a single line's direction, what the rule of
  7 December was made to stop. The prepared railway first made the list after the restore,
  rightly, and 26 of 64 replays differed: a fault of the game, in R127 too. Put right with the
  re-make of 24 December (the list now belongs to one set of signals).

## The prepared files (`data/prepared/`)

- `railway.bin` and `scenery.bin` (about 68 MB, not in git): made by
  `godot --headless --path . --script res://tools/prepare_railway.gd` (about 80 s).
  `tools/build-windows.ps1` always makes them anew and runs `tests/test_prepared_*.gd`, which
  compare what is read back with what the game works out itself.
- `train_shapes.bin` (0.44 MB, the same step; alone with `-- --trains-only`, 20 s): doorways, route boards, lamps, stone guards and window panes of the
  train models (`docs/smooth-steps.md`, "Read back from the graphics card"). After a new or changed model it is made again by the build.
- `train_shadows.bin` (28 MB, made with it): the joined shadow shape of each MEMU and DEMU coach (`docs/other-trains.md`).
  In a build a missing or outdated file fails `tests/test_prepared_trains.gd`; from source the coaches then throw their
  shadows part by part, as they did before.
- A file answers to a key: its format, the engine's version, the map's switches and, from the
  project folder, the date and size of every source. After an edit of `sim/` or `game/` a run
  from source works everything out as before until the files are made again (a longer load,
  nothing else). A packaged game trusts its own copy.
- `read-ahead.txt` and `pipelines.res` (in git): the files and the kinds of surface journeys
  use, written by `node tools/gather-shader-cache.mjs` over its four starts. An entry that is
  missing costs time, never a fault. Shapes and materials are kept apart in `pipelines.res`:
  a mesh read with its material on has its programs compiled there and then, one by one.

Turn each off to compare: `TRAIN_GAME_PREPARED=0`, `TRAIN_GAME_READ_AHEAD=0`,
`TRAIN_GAME_PIPELINES_AHEAD=0`.

## Measuring

`tools/first_start_probe.py <name> [--fresh] [--no-driver-cache] --exe=<TrainGame.exe> --seconds=5`
starts the game in a profile of its own and reports when the picture stood still and whose
processor time was used. `--fresh` is a new player, `--no-driver-cache` a driver that has
never seen the game. `TRAIN_GAME_HOME_SECONDS=<s>` leaves a developer start on Home for so
long. The line to read is `LOAD ==== ready after`.

A driver that has never seen the game has about 1,100 processor-seconds of compiling to do,
some 35 seconds with all 32 threads busy. That happens once, and again after a driver
update; only time spent on Home shortens it.

Figures of the packaged game, R128 as released, 4K, seconds from the press of Start to a playable
service (25 December 2026). Home is up 4 s after the program starts, 7 s with nothing kept:

| Start | R127 | R128 |
| --- | --- | --- |
| M069 13:10 heavy rain, nothing kept from before | 151 | 50, 54, 55 |
| M130 21:24 storm, nothing kept | - | 59, 60, 60 |
| M069, nothing kept, 20 s on Home first (from the press) | - | 32 |
| M069, a later start | 43 | 12 to 13 (6 starts) |
| M130, a later start | - | 19 to 23 (5 starts) |
