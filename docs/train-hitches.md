# The hitches when other trains come in (24 December 2026)

Frames of 35 to 80 ms in a stormy arrival, at the same moments of every run. The renderer's
share of the frame, not the simulation's and not the graphics card's. Two causes, both the
same thing in the engine: **Godot 4.7 works out a mesh's draw records (each surface, with every
graphics program it may need looked up) in one go, in the first frame after something marks
the mesh "changed"**, about 3 usec a surface with plain materials and more with ours.

## 1. A train that came into range

`game/train_visibility.gd` turns off the detailed shadows of coaches more than 65 m away. A
train was built with them on, and in the first frame it was drawn every part of every coach
was told otherwise: 3,000 to 4,000 surfaces, 20 to 40 ms. The engine marks a mesh changed
whenever `cast_shadow` is written, *also with the value it already has*.

Measured alone (23 coaches, 506 parts, 3,450 surfaces, plain materials, `Setup 3D Scene`):

| Change to the whole train | Longest frame |
|---|---|
| none | 1.3 ms |
| shown again after being hidden | 2.7 ms |
| `cast_shadow` off | 11.2 ms |
| `cast_shadow` off again, no change | 11.1 ms |
| `lod_bias` | 1.2 ms |
| a headlight's `light_projector` set or taken away | 10 to 12 ms |

Now: nothing is written that does not change; a train being built has each coach settled as it
is assembled, one a frame, while the train is still hidden (`settle()`); in play at most two
coaches change a frame, except the one you are in.

## 2. A new region of scenery

A region is 1,000 to 2,000 nodes. A builder thread makes them in a few milliseconds and the
main thread adds them to the scene 18 a frame. The adding was never the cost: the engine marks
a mesh changed when the node is **made**, in the scene or not, so the one frame after the
making carried the whole region (12 to 30 ms). 500 nodes made on a thread and never added to
any scene: 9.4 ms in one frame; the same 500 made 40 at a time: 0.9 ms.

Now the builders share an allowance of surfaces a frame while the game is in play
(`game/draw_pace.gd`, 120 surfaces, about half a millisecond). Behind the loading screen
nobody waits. A new maker of scenery that runs on a builder thread should call
`DrawPace.mesh(mesh)` before each node.

## How it was found

- `TRAIN_GAME_FRAME_TRACE=<csv>` with `TRAIN_GAME_FRAME_TRACE_LIGHT=1`: the slow frames, by the
  railway's clock; the same clock times in run after run mean a cause, not chance.
- `TRAIN_GAME_FRAME_TRACE_RENDER=1` with `--gpu-profile --render-thread safe` (Godot's console
  build): the renderer's own marks, "RENDER ..." lines for each frame over 15 ms. The cost falls
  in whichever part of the frame is first to need the records (`Setup 3D Scene`, or
  `Render SDFGI` when the light grid moves).
- Then one change at a time in a scene of nothing else.

## Before and after

M130 from 21:24, stormy, 2560x1440, the last 112 s to Ernakulam Junction, Godot's release engine on the
source tree, a day being made on the same processor in both:

| | Before | After |
|---|---|---|
| Middle frame | 14.0 ms | 13.9 ms |
| Frames over 33 ms | 32 | 13 |
| Frames over 50 ms | 5 | 0 |
| Longest | 81 ms | 41 ms |
| Frames with over 15 ms of the renderer's processor time | 14 | 4 |

## What is left

- **The map's origin moves** with the camera, at most once a kilometre: every mesh in the world is
  placed again in one frame (19 ms of the renderer's time, 34 to 38 ms the frame).
- **The first train of a kind** in a journey: 7 to 16 ms in up to three frames as its textures and
  materials reach the graphics card.
- **A graphics program the driver has never made**, wanted in play: the renderer's thread can be
  handed the making of it by the engine (`docs/load-time.md`, finding 2) and the picture stands for
  that long. Seen once, 479 ms, in S016's first drive on an empty cache; not in the second drive.
- **Seen once, not explained:** in one start of Godot's console build every frame reported
  "Uniforms were never supplied for set (4)" (an object drawn without its material's values).
  Not in 25 starts after three shader values of the lineside figures (`line_life_eye`, `_hour`,
  `_clock`) were declared in `project.godot`: programs got ready on Home had been made before
  the journey added them. Look for that line in the log of any run.

## A crash as the loading screen lifts (24 December 2026)

One cold start in seven of the first R128 package ended with an access violation (0xC0000005) as
the loading screen lifted; never in the editor's engine. `tools/crash_catch.py` caught it: the
render thread, inside the engine's `Callable::callp`, calling a method of an object that was gone.
`game/pipelines_ahead.gd` had let go of its loading curtain while the curtain's question to the
renderer (`RenderingServer.call_on_render_thread(_read)`) still waited its turn.

A `Callable` to a plain method does **not** keep its object alive, RefCounted or not. The editor's
engine prints an error for that; the release engine does not look and crashes. So whatever goes to
the render thread is bound to its asker (`_read.bind(self)`), or is static, or is a lambda that
holds what it needs. The three places are mended (`loading_curtain.gd`, `render_telemetry.gd`,
`geographic_world.gd`) and `tests/test_render_thread_questions.gd` watches for new ones. With the
order forced, the old call crashed two times of two at that moment and the new one passed two of two.

In one of those forced runs (the renderer held for 0.4 s on purpose) the graphics driver dropped
the game later: 'Parameter "uniform_set" is null', then D3D12 error 0x887a0005 (device removed).
The likely cause was found the same night: "A shader compiled twice" below.

## A beat of 0.4 s while a train stands in the rain (25 December 2026)

M069's arrival at Ernakulam Junction, heavy rain: from a second after the stop every 24th or 25th
frame took 40 to 54 ms, the longer the more passengers had got off. `game/weather_umbrellas.gd`
dropped every walking passenger's answer to "is there a roof over them?" every 0.4 s and asked
them all again in that one frame, 0.33 ms and more each (the station's shed runs worked out afresh
for each). Now the shed runs are kept, an answer holds a second, and no frame spends more than
half a millisecond on new ones, the oldest first (`tests/test_umbrella_questions.gd`).
At the same stop: frames over 33 ms 41 -> 10, over 50 ms 2 -> 0, the 99th of a hundred 33.7 -> 25.7 ms.

Found with `TRAIN_GAME_SLOW_NODES=<ms>` beside the frame trace: it names the script whose
`_process` took longer than that in a frame. Use it first when `process_ms` is much larger than
`main_ms`. The same measurement through M130's stormy arrival (170 s) and S016 from 10:47 (100 s)
names no other script that repeats.

## Pictures that stood still in the first drive: things first seen half faded (25 December 2026)

On an empty driver cache (a new build, a new driver) M069's arrival stood still for 0.31, 0.37 and 0.35 s
at the same railway second in every run. Each time a figure, an animal, a bicycle or a bench of a kind
not met before came near enough to fade in. A thing that is half faded is drawn by another graphics
program, and that program was asked for only when it was drawn, with the picture waiting.

The engine means to ask earlier. It works out a node's programs in the first frame drawn after the node
is made, fading ones included, but the fade distance reaches the renderer only when the node stands in
the scene and is shown. Scenery is made on the builders' threads and added hidden, so the engine never knew.
`game/fade_programs.gd` now makes, for each new kind that fades, a stand-in that is half seen from the
start and never in a scene; the driver has the program ready while the thing is still far off.

Programs asked for while drawing (`draw` in the frame trace, or `TRAIN_GAME_PIPELINE_LOG=1`), before
-> after: M069 25 s near Tripunithura 5 -> 0; M069's whole arrival on an empty cache 0 after, its longest
frame in play 367 -> 108 ms. None in M130's stormy arrival (100 s) nor in S016 from 10:47 (60 s).
Any `draw` above zero in play is worth looking into: it is a wait.

Left, on an empty cache only: about four seconds of 65 to 108 ms frames as the first train comes alongside,
while some fifty variants of its programs are made on all threads at once.

## A shader compiled twice: things missing, and perhaps the driver dropping the game (25 December 2026)

One warm start of the finished package in M130's storm logged 'Parameter "uniform_set" is null'
2,727 times; a run from source the day before had 24,596 of "Uniforms were never supplied for set (4)",
33 or more in every frame from the start to the end. The first errors of the run in which the driver
dropped the game (above) are the same line. No shader of the engine's has a set 4.

The engine's ShaderRD::enable_group (4.7.2) raises the flag of its second group of variants, then
compiles that group for every shader. A shader made on another thread in between compiles the group too,
and is then compiled again into the same record, whose list of inputs is appended to, not replaced:
eight sets where the renderer supplies four. In the release engine the failing draw also returns with
sets noted as bound that never were, so what is drawn next can run without its inputs. That this is what
the driver dropped the game over is likely, not proven.

The group went on in the first frame drawn with TAA or SDFGI, with the builders at work.
`game/shader_group.gd` now switches it on from `bootstrap.gd`, before there is a second thread.
`tools/shader_race.gd` provokes the race: 6 of 30 runs bad without it, none of 30 with it.
