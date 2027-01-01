# The first start, and what the picture stands still for

24 December 2026 (agent `smooth`). Two things were asked: why the first start of a new version
takes so long and freezes, and which stutters are left while driving. Every number here was
measured on the main PC (RTX 4090 Laptop, 32 logical processors) at 1920x1080 with the native
core, Direct3D 12 and the renderer on its own thread, as the packaged game runs. Other jobs were
using about six processors all night, so compare runs with each other, not with a quiet evening.

## What a first start is made of

Three things have to happen that later starts find done:

1. **The engine turns its shaders into the graphics card's language** (GLSL to DXIL). About 2,500
   processor-seconds, spread over all threads. The result is kept in the player's folder
   (`user://shader_cache`, 225 MB, about 430 files) and does not depend on the card. A package
   carries none of it, so every new profile and every changed shader pays for it.
2. **The graphics driver turns those into programs for this very card** (pipelines). About 1,000
   processor-seconds. The driver keeps them itself; a new driver or a changed shader starts again.
   They depend on the card and cannot be shipped.
3. **The set-up of the journey**, 20 to 30 s, every start, first or not: one long call of
   `main.gd _ready()` with no frame in it.

## Why the picture stood still

- **The set-up** (3) drew nothing at all, so the first half minute was always frozen.
- **The world was drawn behind the loading screen.** A surface that has to be drawn before its
  pipeline is ready makes the render thread wait for it.
- **The render thread is one of the engine's pool threads.** With `--render-thread separate`
  (thread model 2) its loop is a task of the `WorkerThreadPool`. Whenever it has nothing to draw,
  or waits for one single pipeline, it takes the next job from the same queue: a pipeline of two
  to six seconds. With 450 of them queued at once it compiled for 15 s of a 19.7 s standstill.
  Seen in stack samples of the thread; the code is `WorkerThreadPool::_wait_collaboratively` and
  `RenderingServerDefault::_thread_loop`.
- **What was made ahead did not fit.** The renderer makes a new model's pipelines in advance for
  the *project's* anti-aliasing setting, not for the view's. `project.godot` said 8x MSAA; the game
  has played at 2x since R90. So every pipeline was made for nothing, and again at the moment the
  model was first drawn, with the render thread waiting: 129 of them when the loading screen
  lifted, two to eleven at a time while driving. (`_update_global_pipeline_data_requirements_from_project`.)
- **Culling needs a free pool thread.** The same thread cuts its culling into jobs for the pool
  and waits. With all threads inside the driver it waits for one to come back.

## What was changed

| Cause | Change | Where |
|---|---|---|
| Set-up in one call | The loading screen comes up before the change of scene and is drawn about ten times a second from inside the set-up, with what is being done, a bar and the seconds. The close button pressed meanwhile is passed on when the set-up is over | `game/start_screen.gd`, `game/loading_screen.gd` |
| World drawn behind the screen | While the screen covers it, the world is drawn through a camera that sees nothing. Sky, effects and settings stay on, because the pipelines asked for depend on them. The screen lifts when the scenery is in, the pipelines are through and the player's own camera has drawn four frames behind it | `game/loading_curtain.gd` |
| Hundreds of pipelines queued at once | Scenery and carriages enter the world a helping at a time, each when a quarter of the pool's threads are free. Helpings double while the driver has everything at hand, so later starts are not held up | `game/loading_curtain.gd may_attach()` |
| Pipelines made ahead for 8x MSAA, the view at 2x | The project setting follows the player's choice, and starts at 2x. Nothing looks different: the view always had its own value | `game/graphics_options.gd _apply_viewport()`, `project.godot` |
| Anti-aliasing and effects set after the first models were in, so all their pipelines were made twice | The settings that decide pipelines come first | `game/graphics_options.gd apply_early()` |
| The rain's height field drew every roof and tree round the camera in its first frame | Taken when the scenery is in, behind the screen | `game/weather_rain.gd _unseen()` |
| Nothing of (1) in the package | `tools/gather-shader-cache.mjs` runs the game at four places (the first gives 437 files, the outside view 6 more) and collects the compiled shaders; the build puts them in `TrainGame.pck`, where the engine looks when the player's folder has none. A file that does not fit any more is not used: that shader is compiled as before | `tools/build-windows.ps1`, `tools/updater/split-packs.mjs` |

## Before and after

M035 at 15:05, cab, heavy rain; empty player's folder **and** empty driver cache, from source.
"New" has the gathered shaders where the package has them. Before and after in turn, one at a time.

| | Ready to play | Longest standstill | Standing still in all (gaps over 0.25 s) |
|---|---|---|---|
| R127 | 208, 220, 224 s | 102, 101, 101 s | 179, 191, 192 s |
| New | 99, 95, 93 s | 5.3, 4.0, 6.3 s | 54, 54, 48 s |

These are colder than the user's own first starts (143 and 110 s): the driver had kept much of its
part there. Later starts, everything at hand, one pair: 56.7 s without the curtain, 57.4 s with it.
The standstills that are left are the driver's: at most 6 s, behind a bar that has just said what
is being done.

## While driving

**The first drive with a new driver or new shaders.** V011 from Kozhikode, 05:59:45, cab, clear;
72 s from the lift of the loading screen, empty driver cache. Gaps between frames:

| | Over 250 ms | Over 100 ms | Over 50 ms | Longest |
|---|---|---|---|---|
| R127 (two runs) | 6, 6 | 7, 7 | 8, 10 | 2,249 and 1,482 ms |
| New, but the anti-aliasing setting as it was | 6 (second run) | 6 | 7 | 2,574 and 2,110 ms |
| New (three runs) | 0, 0, 0 | 0, 0, 0 | 0, 1, 2 | 43, 51 and 75 ms |

The six long ones came at the same places in every run (27, 30, 35, 40, 46 and 55 s), old code or
new, until the anti-aliasing setting was right. Named by `TRAIN_GAME_PIPELINE_LOG`: "draw"
pipelines, 1 to 11 at a time.

**A signal coming into range** stalled the main thread for 45 to 200 ms (501 ms once): each made its
own copy of the steel and concrete materials, read the concrete's three pictures from disk again,
and asked the renderer for the shapes of its boxes and rods back. One builder for all of them now,
and the shapes are kept (`game/primitive_arrays.gd`). Over the map's 519 signals, headless: middle
199 -> 0.3 ms, worst after the first 501 -> 2.7 ms.

**The game's own jobs on the render thread.** The same mechanism as with the pipelines above: a job
handed to the shared pool in the moment the render loop has nothing to do is done by the render
loop, and the picture waits for it. Found by the agent `scenery` in a trace taken on the render
thread itself: 1,077 of a 1,084 ms frame while a road's lanes were laid out. Their long jobs have
threads of their own (`game/own_thread.gd`); the short, frequent ones (train materials, weather,
windscreen drops, signal sides) go through `game/pool_job.gd`, which hands a job back to the pool
when the render thread is the one that got it. In the storm run below with the old behaviour
(`TRAIN_GAME_POOL_JOBS=before`) the render thread did 1,650 of the game's jobs in 200 s, 11 s of
work: 1,624 times "train body water" (middle 7 ms, longest 56 ms) and once the weather map (164 ms,
in a frame of 243 ms). With `pool_job.gd` it did none; giving one back takes 0.06 ms in the middle
and 2 ms at most, bar one of 4.6 ms.

**A stormy night arrival** (M130 from 21:24, driver cache full, in turn; two runs each, the first
158 s of them):

| | Over 50 ms | Over 33 ms | Longest | Main thread's own share over 33 ms |
|---|---|---|---|---|
| R127 | 11, 9 | 67, 47 | 112, 75 ms | 2, 4 frames (longest 77, 71 ms: signals) |
| New | 6, 4 | 52, 33 | 77, 57 ms | 1, 0 frames (longest 34, 30 ms) |

The middle frame is the same within the runs' own spread (13.1 to 13.6 ms before, 12.4 to 13.5 after).
Only 158 s, because of a mistake of this very change that these runs brought out: once a wet
train had passed, `weather_body_water.gd` asked the engine's pool about a number that was now
`pool_job.gd`'s, and got an error every frame, 5 to 40 ms of the main thread for the rest of the
drive. Fixed, with a test; from 21:26:20 the
same minute has 11 to 18 ms frames where it had 33 to 47, and no such error in the log.

**A carriage type's first car** copied its window glass on the main thread, which asks the renderer
for the glass's settings and waits for the answer. Now copied on the worker thread with the type's
other materials (`game/ported_train_view.gd prepare_materials()`). Building one car took at most 15
to 17 ms of a frame in the storm runs before this. The gain is not measured on its own.

## What is left

- **Frames of 35 to 60 ms in the storm arrival when the other train comes alongside**, in the
  renderer's share, old code and new. In a traced run they held one to three "specialization"
  pipelines (made in the background, drawn meanwhile with the general one) and the arriving
  train's new parts (roof water, saloon glow, lamps). Which of these costs the time is not shown.
- **A first start still stands still for 4 to 6 s at the longest**, inside the driver's compiler.
- **The compiled shaders have only been used from source.** No package was built with them.
- **The development launcher's own start puts the quit question away** when it resumes the
  journey, so the close button during its loading does nothing there. A saved journey continued
  from Home asks, as it should.

## Tried and not kept

- **Holding a new section or train back until its pipelines are through** in play: no difference in
  the drives, with the anti-aliasing setting wrong (it waited for the wrong ones) or right.
- **Keeping the shaders of materials that are only met later alive**: no fewer pipelines.
- **Reading the train files with plain `load()` in pool jobs**, to keep them off the render thread:
  the game hung in its first start, the main thread waiting for a job and 14 pool threads for each
  other. The engine's own threaded request stays, and may still land on the render thread.
- **A larger engine thread pool** (96 threads, `threading/worker_pool/max_threads`): the picture
  stood still 44 s instead of about 58 s of a start with an empty driver cache, longest 4.7 s
  instead of 5 to 6 s. While driving it changed nothing for the better (V011: middle frame 7.7 ms
  against 7.2 ms). Not worth another 64 threads in every session.
- **The engine's own shader baker** (`shader_baker/enabled`): it bakes materials stored in
  resource files. Most of the game's are made in code.

## Looking again

- A stutter that will not go away: look for `ERROR:` in the log first. One in every frame costs more
  than most of what is drawn.
- `python tools/first_start_probe.py` measures a start: every thread's processor time by
  library, when each frame left the renderer, and the gaps between them. `--no-driver-cache`
  gives that process an empty driver cache without touching the PC's own.
- `TRAIN_GAME_PIPELINE_LOG=1`: what the curtain is waiting for, on the console; with
  `TRAIN_GAME_FRAME_TRACE` also which pipelines were asked for in play and what had just come
  into the world.
- `TRAIN_GAME_POOL_JOBS=count` prints the jobs kept off the render thread; `before` lets it do them.
- `TRAIN_GAME_NO_CURTAIN=1`: as it was before the curtain (the set-up still draws).
- The full frame trace asks the renderer for its counters and the main thread waits for the answers.
  S016 at 10:47, 2560x1440, clear, the same half minute: 27.6 ms a frame with it, 11.0 ms with
  `TRAIN_GAME_FRAME_TRACE_LIGHT=1`. Take frame times from the light one, GPU times from the full one.
- `<trace>.present.csv` now begins at the launch, not when the journey is ready.

## Two threads and one line (1 January 2027)

The first R139 stopped in 3 of 90 single starts while the first sections were built, with nothing in the log. A dump of one (Windows' own; the
game must be started with its error reporting on) shows a section builder calling address 0 in the engine's script interpreter, with two Vector3 to
work out and the answer already made ready.

- **The engine:** a sum of values without a declared type is looked up when its line first runs, and the result is kept beside the line, the types
  first and the function after them. Another thread that comes to the line in between finds the types right and calls nothing.
  `tools/untyped_race.gd` stops plain Godot 4.7.2 within seconds, 3 times out of 3; with one run before the others, 13,259 scripts went through.
- **Here:** eight builders begin the same scripts at the same moment behind every loading screen. That is as old as the builders; one crash
  from source on 30 December was never explained.
- **The cure:** the first job of a kind runs alone, the others go on after it, 4 ms apart (`game/first_alone.gd`; section builders, long jobs, hills).
  Lines that the first job did not come to can still meet two threads at once, but no longer in step. Declared types end it for a line altogether.
- **Not the cause:** labels set on threads and laid out on the main thread, suspected first. They are set on the main thread now all the same (`game/label_words.gd`).
- **Under a debugger, or with two games at once,** it did not show in 134 starts.
