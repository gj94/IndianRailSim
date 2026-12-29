# Even railway steps (26 December 2026)

The railway steps 30 times a second on a thread of its own while the picture is drawn, and the
frame waits for it. A step longer than the drawing is a longer frame. Median 1 ms, but some took 8 to 30, and
the first of a journey 70 to 107. `tools/step_peaks.gd` shows them; it now steps on a thread, as the
game does (`--on-main` for the old way), because one of the causes was only there.

## Causes and what was done

1. **Windows stopped the step for a whole turn (24 to 33 ms, about every 5 s).** Forecasts go to four pool
   threads; Windows woke one on the processor the step was busy on, with 28 of 32 idle. Plain arithmetic stood
   still as well, so it was no lock. The step's, the main and the render thread now have a higher priority
   (`game/frame_threads.gd`, `RailThread` in the library: Godot's own priorities do nothing on Windows).
   Two levels: Windows lifts a woken thread by one. `TRAIN_GAME_THREAD_PRIORITY=0` for comparison.
2. **Every decision asked all the running trains for their routes.** The library names the few that can matter
   (`RailTrack.trains_through`, `DispatchPlanner.trains_near`, `trains_on_part`), and who holds a station's
   roads (`routes_over`, `first_approaching`). The rules are unchanged and still decide.
3. **The distances of the whole map, solved for a question of yes or no.** `RailWorld._reaches` asks whether a stop
   can be reached; that is kept for each block and direction. And a solve already made is kept
   (`solve_stop`; nine of ten were repeats). The cache of `route_distances.gd` keeps its exact history: answers depend on it.
4. **No index of the stations on the step's thread.** It was for the main thread only, so in the game every question
   walked all the stations. The thread has its own (`LineFrames.stepping_here`).
5. **The library was built twice.** Timed speed limits came on in the first step and dropped the one the loading
   screen had made (24 ms, and again whenever a limit changed on the way). It is told the new limits (`set_limits`).
6. **First questions about the layout** (up to 56 ms) are asked behind the loading screen (`DispatchPlanner.warm`).

7. **The card of the line ahead** followed 60 km of track in one frame of each second (3.4 ms, game only): spread
   over frames (`line_ahead.gd`, `work`).

## Measured

Steps alone (`tools/step_peaks.gd`, 5 minutes): over 7 ms at 07:30 126 before and 25 after, at 18:00 252 and 79; the worst
of a 15-minute run was 62 to 107 ms and is now about 16. About one step in half a minute still takes 10 to 16.

In the game (V001 from 07:30, 25 s, source run, after the first second):

| | before | after |
|---|---|---|
| Longest wait of a frame for the railway | 41 ms | 6 to 8 ms |
| Longest frame, clear | 52 ms | 22 to 32 ms |
| Longest frame, stormy | about 43 ms | 25 to 28 ms |
| Frames over 16.7 ms, clear | 46 to 56 | 22 (13 in a second run) |
| Longest frame of the first second | 209 to 232 ms | 74 to 115 ms |

**Not mended:** the first frame of play runs seven or eight steps at once, to catch up with the loading; now and then the
render thread stands still for about 20 ms (two frames in one of five drives; not the railway); in a storm a frame takes 14 ms on
average, so many pass 16.7 by a little.

## In the package (R130, the same evening)

**The figures above are from source runs, where the step has a thread of its own. The package is different:** its renderer has
a thread of its own (`game/render_thread.gd`), so the step runs on the main thread, and `frame_threads.gd` (cause 1) is never
switched on: `_step_start` returns before it. No step of 24 ms or more was seen in 19 drives of the package, so it was left so. Causes 2 to 7 are
mended there too. Measure the package, not a source run, before saying how the game feels.

The player's own graphics, a window of nearly 4K (3747 x 2108), V-sync off, V001 from 07:30, 25 s, after the first second:

| | R129 | R130 |
|---|---|---|
| Railway steps over 8 ms / over 15 ms | 62 / 4 | 6 / 0 |
| Longest step | 27.8 ms | 10.5 ms |
| Frames over 25 ms | 34 | 6 |

| R130, weather | frames a second | longest frame |
|---|---|---|
| Clear, haze | 58 to 59 | 40 to 45 ms |
| Overcast, break in the monsoon, storms over the ghats, severe thunderstorms | 53 to 56 | 41 to 42 ms |
| Active monsoon, scattered showers | 51 to 52 | 45 to 47 ms |
| Light, medium and heavy rain, stormy | 46 to 48 | 45 to 50 ms |
| Widespread rain, heavy rain on the coast | 43 to 44 | 48 to 53 ms |
| Stormy night | 40 | 58 ms |
| M069 13:10 (Ernakulam), clear / heavy | 78 / 68 | 29 / 37 ms |
| M130 21:20, stormy | 72 | 38 ms |

(The presets of the whole map give the weather there at that hour: *severe* had little rain at this place.)

- **The graphics card sets the pace:** 17 ms a frame clear, 20 in rain. The railway does not.
- A frame of 25 to 29 ms is mostly followed by one as much shorter: the clock of the main thread, not the picture.
- **Left then: about three real hitches in these 24 s**, one frame of 34 to 58 ms each, at the same places in every weather. Found and mended since: next section.
- Only in the developer's engine: four waits of 15 ms at 17.3 s in the first call to the renderer. Not in the package.

## Read back from the graphics card (26 December, after R130)

**The cause of the hitches that were left, and of the stutter at station throats.** Some calls make Godot copy data *back* from the graphics card. For that the
renderer finishes every frame under way and waits, 10 to 20 ms each time, whichever thread asked. Our own work, the step and the card's time all look normal.

| Where | What did it | Now |
|---|---|---|
| The first pantograph arc or brake spark of a drive | One instance written into a `MultiMesh` whose data had been sent whole (`buffer =`): the batch has no copy on this side, so it is read back first | `InstanceBuffer.blank()` |
| Each new stretch with kit houses, once for every group of them | The same: `building_impostors.gd` did not say its batch was a billboard, so `scenery_lod.gd` wrote it one by one | Sent whole; the slow branch is gone |
| Every set of points: 7 in a row, at a station throat a fifth of a second of late frames | `SurfaceTool.append_from(BoxMesh)`: even a plain box is read back | Two sets of rods, made behind the loading screen, shared by all points |
| The first train of a type to come near: 1 for a locomotive, 6 to 8 a coach type (LHB), about 50 (MEMU, Tejas, Humsafar, Garib Rath) | `surface_get_arrays` on its model, to find doorways, route boards, lamps and stone guards | The build works them out: `data/prepared/train_shapes.bin` (0.24 MB), `game/train_shapes.gd` |
| Rain begins while you sit in a coach, or you sit down in one in the rain | `surface_get_arrays` on every window and door of the coach, then 5 to 35 ms of sorting | The build works out the panes too (`game/window_panes.gd`): 0.1 ms |

The number of surfaces a type reads was counted, not timed; only a locomotive was seen doing it in play.

Measured in packages, the player's own graphics at nearly 4K, after the first second:

| Drive | | frames over 25 ms / over 30 ms | longest frame |
|---|---|---|---|
| V001 07:30, clear, 20 s | R130 | 7 / 3 | 37 ms |
| | mended | 1 / 0 | 27 ms |
| V001 19:30, stormy night, 25 s | R130 | 5 / 2 | 41 ms |
| | mended | 3 / 0 | 26 ms |
| M069 13:10, Ernakulam, heavy rain, 45 s | arcs and houses mended only | 19 / 9 | 41 ms |
| | points too | 5 / 2 | 33 ms |
| | trains too | 0 / 0 | 25 ms |

Read-backs in play in the last drive: 31, then 1, then none. M130 21:20 in a storm (50 s, the second of these packages): none, one frame of 31 ms.

**How it was found.** The renderer's thread in the package was sampled every half millisecond and its place in the engine named from the error texts the program
carries. In every hitch it stood in `buffer_get_data`, under `multimesh_instance_set_...` or a mesh read.

**For later work.** In play, none of these: `surface_get_arrays`, `get_mesh_arrays`, `append_from` (all shapes, plain ones too), `duplicate()` of an imported mesh,
`get_image`, `get_instance_...`, single `set_instance_...` on a batch filled by `buffer =`, a new `mesh` for such a batch. A worker thread does not help. Behind the loading screen they are fine.
`tests/test_instance_buffer.gd`, `test_primitive_arrays.gd` and `test_prepared_trains.gd` hold the four mends.

**Left:** getting into another cab in the rain reads that cab's glass and wipers (`cab_glass.gd`, `cab_wipers.gd`), and a coach seat in the rain its windows
(`coach_window_rain.gd`), once per model. Not measured.

## What is in the native core and what is not

In the library: the track, signals ahead, train movement, forecasts, distances and, since this work, which trains and
routes concern a station. In GDScript: the dispatcher's rules, all of those of 23 to 25 December too (way out, turn kept, room kept,
ends here, crossing booked, the Vande Bharat rules, disruptions). They use the library's answers; nothing falls back to the script core.

## Rules for later work

- A new rule that walks `active_trains()` for a station or a single line should walk `trains_near` / `trains_on_part`.
- *Can it get there* is `_reaches`, never `is_finite(_stop_distance(...))`.
- What depends on the layout only belongs in `DispatchPlanner.warm`.
- `tests/test_native_questions.gd` compares each native answer with the walk it stands for.
