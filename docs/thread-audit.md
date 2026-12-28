# Thread audit after R120 (10 December 2026)

R120 died without a word because a worker read a static Dictionary while the main thread
replaced it. An agent then read every worker call graph in the game for the same kind of
fault (read-only), and proved several with headless stress scripts
(`.local/night/audit/race_*.gd`, `run_races.ps1`). Counts: **14 real faults**, 12 safe only
because of ordering (3 of those unproven), 62 safe. The R120 fix itself is complete.

## Fixed on 10 December (tests: `tests/test_thread_audit.gd`)

| Fault | Proof | Fix |
|---|---|---|
| Station builders measured text with one shared nameboard font at once (`station_nameboard.gd`, `kerala_station_building.gd`). Every overlapping station build. | process died silently in 4 s | the font is made and measured under a lock (`Nameboard.measure`) |
| Every copy of the map data wrote `style` onto bridge spans shared through the merged map (`geographic_data.gd`), while overhead builds read them. Every journey start. | signal 11 in 8 s | each copy takes its own spans |
| A yard's build task inserted `pools`/`glows` into a dictionary the main thread reads every frame (`yard_scenery.gd`). First build of each yard. | signal 11 on the pattern | both keys exist before the task starts |
| `Tunnels.all()` counted as loaded before its list was in place; two start-up lanes call it first. | one caller got `[]` in 299 of 300 rounds (lost tunnel cover or overhead rows) | loaded under a lock, list first |
| The weather ground dropped its job while that job's task was still queued (`weather_ground.gd`). A weather change with a busy pool. | freed before run in 50 of 50; crash in a release build inferred | the job is held until its task is waited for |
| `yard_scenery._red()` made lazily from two tasks | traced | made under a lock |

## Fixed on 10 December, second round (tests: `tests/test_thread_audit.gd`, the rest of the list)

| Fault | Proof before / test | Fix |
|---|---|---|
| Road traffic `pending()` read `sim.asked`/`sim.lanes` while the step task replaced them; the debug line read them right after starting the step (`geographic_road_traffic.gd`) | structural (`pending()` and the debug line read no `sim.`) | the sim's state for `pending()` is noted on the main thread while no step runs (`_note_pending`, at the step's hand-back and just before the next step); the debug line's counts are taken before the step starts |
| Sky cells task could outlive its object (`weather_sky_cells.gd`) | freed while its task was queued in round 0 (test) | the object holds itself (`_task_self`) until the task is waited for (`tick`, `finish`); the world's `_shutdown` calls `finish()` |
| Debug console read `game.world`/`train.path` while a time skip's worker steps the railway (`debug_console.gd`) | the console read the railway during a skip (test with a fake game) | while `time_skip.running()` the clock row says "time skip running" and the train row is left out |
| `WeatherOverview._lines`/`_stations`/`_bounds` assigned on the pool worker while `_process`/`_draw` read them (`weather_overview.gd`) | structural; the R120 pattern (`race_array_swap.gd`) | the worker fills a holder array bound to its task; the main thread adopts it after waiting (`_adopt_railway`, in `railway_ready()` and `settle()`) |
| Signal-sides task not joined at shutdown (`geographic_world.gd`) | structural | joined in `_shutdown` |
| First impostor foliage tuning on a builder (`_flush_far`) while the main thread set `window_night` on the same materials (`scenery_library.gd`, `night_windows.gd`) | structural (order in `build()`) | `Library.tune_foliage(assets.impostors)` on the main thread after the last impostors (`trackside_assets.prepare`) and before `day_night.bind_scenery`; the builders' call then finds every kind tuned |
| Hang watchdog: the watchdog thread and `slow()` on the main thread appended to the log at once (`hang_watchdog.gd`) | a broken JSON line in the log (test, two writers) | a file lock around the write only |
| `await RenderingServer.frame_post_draw` resumed on the render thread in the packaged game (`dev_launch_runner.gd`, `windshield_rain.gd`, `train_effects.gd`, `weather_capture.gd`) | structural (every such await in `game/` is followed by the re-entry) | `if render_thread.separate(): await get_tree().process_frame`, as `performance_benchmark.gd` already did |
| Train-materials task not joined at teardown (`train_build_queue.gd`) | segfault at exit with the task running (test, old code) | `close()`, and the queue waits for the task when it is freed (`NOTIFICATION_PREDELETE`, inline: a RefCounted cannot call its own methods there) |
| `scenery_regions._ensure` set `_built` before `_load()`: on a reload another thread took the fast path and read half the data | a caller read 0 of 7 axes in round 23 of 30 (test, old code) | nothing counts as loaded during a reload; `_built` is set after `_load()` |

**Left: the opt-in parallel lookahead** (`sim/parallel_lookahead.gd`, from `sim/rail_world.gd`
`simulation_workers`) runs `_calculate` on pool threads, which can reach the native core's
memo tables marked "main thread only" (`tools/native/railcore/src/rail_track.cpp`
`stop_keys`, `approach_keys`, around lines 2415-2488). It is **off by default**:
`RailWorld.requested_simulation_workers()` returns 0 unless the run is started with
`--simulation-workers=N`; no game code or shipped launcher passes it (only benchmark tools set
`simulation_workers`). Not changed: anything under `sim/` or the native core needs a reseal of
the day. **Never ship or measure with `--simulation-workers` above 0 until those tables are
locked or per thread.**

## Found on 22 December 2026: white cards among the trees

A `QuadMesh` (every tree's distant card) is only made at its first use, with no lock. Used first
by several builders at once, one cleared its surface while another set the material: "Index
p_surface = 0 is out of bounds" and white cards for the rest of the run, seen once in two runs on
the Madurai line. Stress script, 3,000 rounds of six threads: 142 of that error; none when the mesh
was made first. `scenery_library.gd build_primitives` now makes them all on the main thread before
the builders start. Any new shared `PrimitiveMesh` outside `assets.meshes`, `assets.impostors` and the houses' shadow boxes
needs the same.

## A trap for new scenery

`scenery_library` fills its mesh and finish tables lazily with no lock. That is safe only
because every placed kind is preloaded on the main thread (`geographic_world.gd:132-147`)
before the builders start. **A new kind left out of `Kerala.ASSETS` or the preload lists
races on every tile that places it.** Since 10 December the world closes both tables
(`make_read_only()`) just before the builders start (`geographic_world.gd` `build()`): such a
kind now fails loudly (an error that the dictionary is read-only, the mesh or material made
but not kept) instead of racing. Add it to the preload. A headless journey start (V011,
111 sections streamed) gave no such error. A script error inside a locked section leaves the lock
held and every builder hangs: keep material work outside locks.
**A builder that asks the renderer something waits for the main thread** (27 Dec 2026). So it must not hold a lock the
main thread may want. The far canopy's meshes (`_far_mesh`) were made by the first builder that needed one, under
`_tune_lock`; they are all made in the set-up now (`Library.prepare_far()`). A test that builds a section on a thread
and simply waits for it hangs for the same reason (the tiles without detail did): the test's fault, not the game's.
Call `RenderingServer.force_sync()` while waiting, as `tests/test_closed_table.gd` does.
