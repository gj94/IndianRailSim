# Performance and target-PC benchmark

## 29 December 2026: big stations by night

Measured at Shoranur (SRR), Ernakulam (ERS) and Thiruvananthapuram (TVC), mostly at 20:00 in heavy rain, High.

**First ask which thread holds the frame.** The packaged game draws on a thread of its own, and that is right: at Shoranur,
turn by turn, 17.1 / 16.4 / 12.4 ms a frame against 21.9 / 21.1 / 19.9 with drawing on the main thread (one run each). But
the frame then lasts as long as the slower of the two. Under a full train at Shoranur that was the main thread, so fewer
draw calls gained little there and fewer lines of script gained a lot. A tool that asks the renderer anything (counts of
draw calls, a render time) makes the main thread wait for it, about 9 ms a question: measure frame times without asking.

**The crowd.** Of 13.4 ms on the main thread, 7.5 were `passenger_crowd.gd`: 2,350 events of an emptying express looked at in
every frame, everybody who had got off placed again for 35 seconds, and 200 people placed of whom the 80 nearest are drawn.
Now: whoever is through is left alone, those beyond the last one drawn are asked for only when they could have come nearer,
and the way along the platform is worked out ten times a second and drawn smoothly between.
On foot the platform panel read the day's trains twice in one frame, twice a second (6 ms), and every 30 seconds all their
stops again: 53 of the 111 ms of the frame at the stair head of Thrissur. Now one list a frame, the stops a share at a time,
and lateness only for trains that are listed: the same rows, 1 to 2.3 ms a list (`station_board.gd`, `on_foot.gd`).
The gangs beside the line asked for the place of all 131 trains, nine times, five times a second: 6 to 13 ms in one frame.
Tried and taken back: signals are asked for their aspect all in one frame out of six; a sixth of them in every frame cost more,
not less (Ernakulam 20:00, two runs each by turns: .51 ms a frame at once, .75 to .79 by turns, .70 to .84 by turns from a list),
and the slowest 5 % of the frames were no quicker.

After all that, heavy rain, High, 1600x900, the day of 733 trains, one run each, milliseconds a frame while time runs:
SRR 20:00 9.7 / 9.2 / 8.6 (before: 17.1 / 16.4 / 12.4), SRR 18:30 6.7, ERS 18:30 8.0 to 9.4, ERS 20:00 10.3 to 11.2.

**A lamp that never rests.** A lamp with shadows draws them once and keeps them, until something in its reach moves. One
thing that "moves" keeps the lamp drawing everything in its reach in every frame: 294 to 1,409 calls for one lamp in a coach.
What counts as moving, found by trying each in the engine (4.7.2):

- a shader that names `TIME` in `vertex()` and writes `VERTEX`, or names `TIME` in `fragment()` and has `discard`, on
  anything that casts a shadow. It does not matter whether it stands still. Read through a function of the shader
  (`float clock_now() { return TIME; }`) it does not count. **Do so in every new shader for something that casts.** True for
  the earth beside the track, the forecourts and the umbrellas until today; tarpaulins, flags and wet stock would be next.
- a write to a MultiMesh, even of the same values. Send a batch only when it changed (`weather_umbrellas.gd` compares a hash).
- the reach of that batch is its box. The umbrellas had one of 200 km, so they kept every lamp on the map awake. A batch
  that follows the camera gets a box about the camera.

Something that is only drawn differently and casts the same shadow should not wake the lamps; something that really walks
through the light should, and does.

**What a lamp draws.** Ceiling lamps draw shadows of what can stand in their way inside, not of the train's underside
(`shadow_caster_mask`). Headlights leave out sleepers, clips and fishplates, which lie flat in the ballast (their render layer
is `track_view.gd` `UNDERFOOT`). The parts of a MEMU or DEMU coach throw one joined shadow. In one view of a DEMU 1,597
shadow calls became 1,040, and 393 with what the ceiling lamps leave out. The window panes are not in it: glass lets the light through.

**The joined track does not flicker more.** Two successive frames from a moving cab, head out, High; share of the picture that
jumps by more than 12 of 255 and comes back: night with the headlight at 57 km/h 9.56 % joined, 9.60 and 9.59 % in short pieces;
day at 66 km/h 14.80 % joined, 15.06 and 14.75 % in short pieces. `TRAIN_GAME_OLD_TRAIN_SHADOWS=1` brings the short pieces
back, for measuring only. Headlights at Ernakulam, 20:00: 1,530 to 1,066 shadow calls, no difference to be seen.

**The biggest kinds of draw calls** (picture and shadows, 20:00, High; TVC on the day of 733 trains, before the joined track):

| Kind | ERS | TVC |
|---|---|---|
| Track (bed, earth, rails, sleepers, clips) | 951 | 451 |
| Tree cards (the far woods) | 776 | 852 |
| Trains | 476 | 835 |
| Ground tiles and small plants | 425 | 423 |
| Overhead wires | 216 | 56 |
| Near trees | 148 | 45 |
| Terrain | 91 | 75 |
| Station buildings and furniture | 66 | 50 |
| People | 21 | 13 |

Bed, earth and rails of one road are now one piece for 256 m
instead of 64: 120 to 540 calls fewer from a cab in six places (SRR 4,101 to 3,564, ERS 3,340 to 2,901).

**Tried and dropped.** Hidden parts of far coaches left where they are instead of travelling along (1,700 parts of 65 coaches):
-0.2 and +0.2 ms, nothing. Joining a coach's parts by material: too few of a kind to be worth it.
**Not explained:** the renderer needs 1 to 3 ms more to set up a frame once the trains move. It is on its own thread.
**An idea for later:** the tree cards, the largest kind after the track.

## 24 December 2026: the first start, and pictures that stood still

`docs/first-start.md` has the whole of it. For anyone adding to the game:

- The renderer makes a model's pipelines ahead for the **project's** MSAA setting. It has to equal
  the view's, or each one is made again at first draw with the picture standing still.
  `graphics_options.gd` keeps them equal; a tool with a viewport of its own must do so itself.
- The render thread is one of `WorkerThreadPool`'s threads and may take any job handed to it.
- **"Attempting to initialize the wrong RID"** (with `"mem" is null`): 1 to 12 a run from source while the scenery is built,
  at any line that makes something for the card; none in 18 packaged drives of R134 to R136. Source runs draw on the main
  thread, the package on a thread of its own. Not looked into further (29 Dec 2026). The kinds in a package's log: `.local/engine-errors.sh`.
  Short jobs go through `game/pool_job.gd`, long ones get a thread of their own
  (`game/own_thread.gd`).
- After a change to a shader, run `node tools/gather-shader-cache.mjs` before a build: the package
  carries the compiled shaders, and one that is out of date is compiled again by the player's PC.

## 2 December 2026, afternoon: the 1 FPS at Thiruvananthapuram Central, and what sound costs

**The 1 FPS (R91, the user's L022 wait at TVC, 19:25-19:41).** Reproduced from L022's prepared
start (`--benchmark-service=L022 --benchmark-watch=:900`, 4K, D3D12, the user's graphics). From
19:29 single frames of 0.2-0.9 s, from 19:37 every frame 4-13 s; GPU 12 ms throughout, trains and
world about 11 ms; the time was "audio control", our sound scripts. Thread stacks during the 1 FPS:
the main thread blocked on a critical section inside an engine call from GDScript, one engine thread
running in AudioServer's mix in every sample (11.6 CPU-minutes in a 15-minute run). Every train
within 3.2 km had its full sound set, and trains "asleep" beyond 400 m still played every voice at
-120 dB: a rolling voice per bogie side, up to 24 joint-route buses each with a low-pass and a
21-band EQ, two or three reverbs, 12 squeal buses made and deleted per squeal. The mixer could not
keep up, held its lock, and every sound call on the main thread waited for it. Paused, nothing plays,
so the menu was smooth.

**Fix (c7019ad0):** a train's own sounds only within 40 m of the listener, fading to 70 m; beyond,
dormant: players stopped, buses bypassed (a reverb processes silence otherwise), engine, air and
brake-hiss nodes dormant with it; wakes inside 50 m. Your own train too. Only the horn carries, to
600 m. Squeal buses reused. Same replay after: audio control median 1-3 ms, frame median 18.0 ms,
p99 31.3 ms, no collapse.

**Profile after the fix** (`--benchmark-sound-ablate=SECONDS`, game/sound_ablation.gd: each family
of train sound off in turn for SECONDS; the mixer thread's CPU sampled from outside with
`.local/slow/mixer-cpu.ps1`, which finds it by its stack):

| | Main thread, our sound scripts | Mixer thread |
|---|---|---|
| TVC platform, 4 trains awake, all standing | 0.52 ms mean, 4.5 p99 | 2-14% of a core |
| Moving cab, 08:00, 24-129 km/h | 1.12 ms mean, 4.8 p99 | too idle to catch in 20 stack samples |
| Before the fix, same TVC replay | 17 ms mean, seconds at worst | 100% |

Standing at TVC, switching off: rolling 14 -> 5%, squeal 8 -> 5%, traction fans 8 -> 5%,
reverbs 6 -> 4.5%, all effects 10 -> 5.5%, all train sound -> 2% (noisy, trains coming and going).
Rolling is the largest share although every train stands still: 4 awake trains keep 344 rolling
voices playing. Main-thread parts in the moving cab (ms/frame): rolling .26, events .18, squeal .16,
history .14, sweep .12, look-ahead .09, locate .04.

**A train's sound setup is a hitch of its own:** 25-54 ms in one frame (134 ms once) whenever a
train comes within 3.2 km. Timed in game: the four squeal loops loaded and duplicated per train
38 ms, the rolling bed and impact samples 21 ms, the engine's fan loops up to 26 ms; buses, players
and the rest about 3 ms. (Measured with a stray second game running, so high in absolute terms;
the shares hold.) The duplicated waves are identical for every train.

**Correction, later the same afternoon.** The profile above under-counts: switching the
clack family off paused the track player, and the track sound skips its whole update when that
player is paused, so the ablation runs measured 0.5 ms where play costs more. Without ablation
(`--benchmark-audio-census`) the mixer climbed from 5% to about 50% of a core in 2.5 minutes at
TVC and stayed there with every train standing. Single interventions, each left in place
(`--benchmark-sound-probe`): stopping the 10 idle joint-route players 49 -> 35%, bypassing the
train buses' effects -> 15%, stopping the fans -> 13.5%, stopping every train player -> 2.4%.
Godot mixes a playing player even when it is silent and keeps its bus and effects (EQ21,
reverbs) running. Fixed (fc53f7ce): those players play only while something sounds on them,
standing trains stop their rolling voices and skip their per-frame work, the waves are shared.
Same replay after: mixer 1-3% standing (peaks 25% while trains squeal past), our sound scripts
0.8 ms a frame standing (was 2.9), 6-10 ms with trains moving past (was 9-13).

**Two remaining stalls are not sound:** a 1.8 s frame (0.2, 0.7, 1.8 s in a row) once per run,
with our scripts at 10-19 ms and the GPU at 14 ms, cause unknown; and a train coming into view
(train build 521 ms in one frame with 122 shader compilations). The stall recorder
(game/hang_watchdog.gd) now runs in benchmarks too, also from source, where it had been switched
off by the editor build's "editor" feature.

## 2 December 2026 overnight: GPU time, frame spikes and shimmer (R90)

The user asked for better GPU performance "without sacrificing visual fidelity too much",
less shimmering and steadier frame times. Measured on this PC (i9-13980HX, RTX 4090
Laptop) at 4K fullscreen with the user's own graphics preferences (8× MSAA, TAA, FXAA,
8192 shadows, SDFGI, volumetric haze), from source, on the benchmark's open-line cab run
at 109 km/h and the user's slot-5 save at Nagercoil.

**How it was measured.** `--benchmark-passes` adds the renderer's own per-pass GPU
timings (run with Godot's `--gpu-profile`, which also prints once a second and stalls
the frame then, so frame times from such runs are not representative) and lists the
slowest frames by pass; `--benchmark-frames=40` with `--fixed-fps 60` saves 40
consecutive lock-step frames for a flicker measure (mean |I(t) - (I(t-1)+I(t+1))/2|,
which smooth motion keeps small and shimmer raises; `.local/gpu/flicker2.py`), on two
crops: distant scenery and wires (a) and the track bed beside the cab (b).
`--graphics-override=`, `--env-override=` and `--viewport-override=` change one run's
settings without saving them. A benchmark no longer rewrites the player's preferences.

**What the GPU time was.** At the station (22.4 ms): opaque pass 6.5, transparent 6.0,
depth pre-pass and GI 3.9, sun shadows 1.8, MSAA resolves and TAA 1.7. 8× MSAA multiplies
the first three. In the cab, single frames of 26-36 ms against a 22 ms median were
SDFGI re-voxelising after a cascade scrolled behind the moving cab ("Render SDFGI", 8-13
ms on those frames).

**Findings.**
- FSR 2 (at 100, 85 and 75%) was 6-11 ms cheaper but shimmered 2-3 times more on
  foliage and wires. It is offered as an option, not used by default.
- Under TAA, 8× MSAA bought nothing measurable over 2× (distant flicker 0.94 against
  0.92 with FXAA kept) and cost 5 ms. FXAA is kept: without it the image is 5% sharper
  but flickers 8% more.
- SDFGI was fed every tree and palm at full detail and every LOD level of each at once
  (it ignores visibility ranges): about 1.5 billion triangles of foliage within the
  cascades. Leaving vegetation, small things, track parts and wires out of SDFGI
  (`game/gi_participation.gd`; trees' cheap shadow proxies, buildings, terrain,
  platform walls and trains stay in) removed the spikes: "Render SDFGI" at most 0.3 ms.
- A 0.5 m SDFGI cell was a little steadier, but let light through the thin cab walls
  (a cab interior 40% brighter, as with GI off). Kept at 0.25 m. Trains likewise stay in
  SDFGI: left out, their interiors lit up.
- **Raised floors stay out of SDFGI too** (29 Dec 2026). The light probes stand in rows 1.33 m apart. The row just
  below a platform's floor was shut in between floor and ground, and every wall under a station roof took its light
  from that dark row up to the next one: black for .3 to 1.1 m above the floor, by the floor's height in the rows.
  In a test scene (sunny ground, roof, wall) the wall 5 cm above the floor read .001 to .024 at all
  seven floor heights tried, and .12 at all seven with the floor left out. Other y scales only move the heights; bias, bounce and longer waiting
  do nothing; occlusion off cures it but lights the back wall of the WAP7's cab eight times brighter. The floors are the
  meshes `Railway_platform` and `Railway_station_building_floor`; the ground 1.26 m lower does the bouncing instead, so
  a wall behind sunlit red paving no longer glows pink.
- **So do the station buildings' roofs, with a lid in their place** (29 Dec 2026). The same rows of probes, the other way
  up: in the 1.33 m of height that holds the roof, the wall under it took its light from the row above the roof, which stands
  in the open. A pale band with a hard edge ran along the top of the wall under the veranda (CNGR, SDN). A thicker roof made the
  band black; no roof at all left the wall as light as one in the open. So the roofs are a mesh of their own
  (`station_building_roof`, on the list in `gi_participation.gd`), and a flat sheet at the next row (`station_light_lid`,
  `kerala_station_building.gd` `_lid()`) shades in their stead. It is never drawn. The light only takes what casts a shadow, so
  it casts, on a render layer of its own (`LIGHT_ONLY_LAYER`, `game/geographic_mesh.gd`) that the sun's shadows and the rain's height field
  leave out. The platform sheds are as they were.
  Still open: at SDN at 13:00 under cloud a bright strip with a sawtooth edge stands at the very top of the wall. It was there
  before the lid; its cause is not known.
- A mip-map bias of +0.5 and switching SSIL off made no measurable difference to flicker.

**Result, open-line cab, 4K, the user's settings** (paused frame identical to before
within 0.55 of 255 on average):

| | GPU median | GPU p95 | GPU p99 | flicker a | flicker b |
|---|---|---|---|---|---|
| before (8× MSAA, all geometry in SDFGI) | 22.6 ms | 28.5 | 33.0 | 0.94 | 3.77 |
| after (2× MSAA, vegetation out of SDFGI) | 17.0 ms | 19.4 | 20.3 | 0.94 | 3.59 |

Saved preferences with 4× or 8× MSAA move to 2× once (`graphics_options.gd` REVISION 2);
choosing them again is kept. Epic keeps 8×.

## 14 October overnight scenery pass

Shared scenery bounds keep every detail level and shadow caster at the same
distance from the camera. Stable background terrain patches replace repeated
whole-chunk rebuilds; detailed tiles replace them only after activation finishes.
Station scene/material caches now retain eight station bundles, while active
chunks retain their own resources. A 17-station native comparison used
564,048,096 versus 733,133,120 bytes of GPU allocations (about 161 MiB less).
The live station survived eviction and its revisit image was pixel-identical.
This is an isolated cache fixture, not a whole-game VRAM prediction.

Four tree families use offline material batches and separate cheap shadow
surfaces. The native four-tree comparison went from 104 to 47 draw calls with
identical visual triangle counts. Source/batched image RMS was 0.404–0.419 on
the 0–255 scale; original geometry and imported automatic LOD indices remain.
Distant trees now blend 64 closely spaced views. The turn test reduced its
largest quarter-degree frame difference from 2.255 to 0.367 RMS, avoiding the
doubled trunks observed with a rejected broad eight-view blend. A 97-tree grove
measured 3.668/3.674/3.683 ms GPU for nearest/blended/nearest views on the 780M.
These microbenchmarks demonstrate the local changes, not an equivalent FPS gain.

The complete paused five-train day/night fixture remained valid (23 checks;
91 vehicles and 5,580 simulated passengers), but short whole-scene observations
were 1–8% slower in several views after the combined fidelity/streaming changes.
For example, median GPU time was 28.856→29.695 ms on the daytime platform,
21.518→21.943 ms at night and 38.024→41.028 ms for the daytime overview.
These were separate development-PC runs, not a thermal-controlled target-PC A/B.
Do not advertise a general frame-rate increase from the draw-call reduction.
The denser tree atlases add approximately 37 MiB of compressed texture storage
when all four families are resident. They trade a little memory for smoother
distant silhouettes; the authored near geometry remains unchanged.
Raw results and visual evidence are under
`art/performance/overnight-2026-10-14/`. The target remains the i9-13980HX /
RTX 4090 Laptop 16 GB, and needs its own returned benchmark.

The final occupied-train benchmark completed at 1600×900 with five formations,
91 vehicles and 5,580 passengers. Pilot view rendered zero seated passengers;
the passenger view retained 140 nearby seated meshes. All five trains moved
23.62 m in the live case. Median live costs were 12.92 ms for train presentation,
14.39 ms total game code and 42.73 ms GPU on the 780M. This identifies moving
train presentation as remaining CPU work; the scenery changes do not resolve it.

For CPU-only timetable profiling, the 100-service operating-day audits and
rendering-free time skips, see [the timetable guide](busy-timetable.md).
For the measured multicore experiment, see [parallel simulation](parallel-simulation.md).
The [render-thread investigation](render-thread-2026-10-11.md) explains the
corrected asynchronous timing collection and the current coach surface counts.
The [day/night guide](day-night.md) records sky-cache cadence, the 24-light
station budget and native development-PC observations, including dusk cost.
The graphics benchmark retains its original 32-service fixture for comparable
measurements; ordinary play starts the new 100-service day.

Per-option controls are now available under **Menu → Graphics settings**. See
[the graphics guide](graphics-settings.md) for presets and the 18 live controls.
Add `-SavedGraphics` to `Benchmark.ps1` to measure your saved preferences; otherwise
the benchmark uses the High baseline. Both modes disable frame caps and V-sync.

Confirmed target from the 10 October report: Core i9-13980HX, RTX 4090 Laptop GPU
with 16 GB VRAM, 64 GB RAM and an NVMe SSD. This supersedes the earlier assumed
desktop RTX 4080 target. The benchmark requests 2560×1440 and 3840×2160 by default;
verify the actual captured size because Windows can constrain a window.

See [the first target-PC analysis](benchmark-2026-10-10.md) for results and
limitations, including the non-4K size of the run labelled 4K, train-creation
stalls and the cache profile's RTX 4080-only rule.

**Removed in R73:** the route sequence over a separate 32-service scenario (cab, Kumbalam,
Nagercoil), the five-train stages and the `-CrowdedOnly` and `-RenderCosts` switches. The
paragraphs below, and the dated benchmark notes they link to, describe the benchmark as it
was up to R72; their figures are not comparable with the day run. The five-train fixture
itself (`game/traffic_benchmark.gd`) remains for the developer check tools.

The new scenery/performance build adds a reproducible five-train stress fixture:
WAP-7 + ICF passenger, WAP-7 + LHB express, another ICF rake, VB8 and VB16 on
separate ERS roads. **91 vehicles and 5,580 onboard passengers** remain resident.
Pilot, passenger, platform and elevated overview cases each compare full-detail
reference rendering with the optimized presentation in the same process.
The reference enables all train interiors/eligible nearby seated passengers,
original detailed vehicle shadows/LOD bias and original-distance track detail,
building geometry and grass density.
It is an A/B rendering diagnostic, not a separate historical release benchmark.

The A/B fixture pauses dispatch for reproducible rendering. It verifies that
five trains and their passenger population survive every view, pilot has no
seated meshes, and the passenger camera still has people. The regular benchmark
also retains its separate 75-second live 32-service simulation phase. A final
12-second crowded phase releases all five formations to coast at an initial
2 m/s, entirely within their separate station roads. Their travelled metres,
CPU simulation/motion costs and passenger counts are recorded. This controlled
fixture measures crowded movement; it is not a timetable or dispatcher test.
Passenger meshes are observer-local: at most 140 seated and 80 platform/moving
actors, not one mesh for every simulated passenger. Pilot view skips the seated
population entirely. Counts for both groups appear in each stress-case JSON.

Until R72 the launcher ran it automatically after the route sequence.
Each case records the actual captured pixel dimensions. Keep the game focused;
do not infer native 4K from a requested resolution alone.

RTX 4090 Laptop now receives a measured-allocation warm-cache ceiling of 8 GiB
and up to 96 retained chunks. RTX 4080 Laptop uses 6 GiB; recognized large desktop
GPUs use 10 GiB. These are conservative cache trimming thresholds, not total
VRAM caps or automatic measurements of every GPU model's installed memory.
Nearby AI resources load in the background and assemble one coach per frame;
the JSON reports the largest nonblocking assembly step. Initial player creation
and an explicit immediate handover can still synchronously finish a formation.

Full nearby scenery geometry is retained. Supplied tree LODs, model-baked
impostors, distant track silhouettes and camera-dependent train visibility are
documented in [the collection port](trackside-collection.md).
The [R24 development capture](crowded-benchmark-2026-10-10.md) records the
five-train comparison, moving-phase results and remaining loading hitches.

## Run on the target PC

Use the current build's own `Benchmark.ps1`: R73's measures the shipped operating day.

**Historical R23 launcher fix:** if you downloaded the original R23 game ZIP, also download
`TrainGame-Benchmark-Fix-1.zip` from the LAN page and extract its contents beside
`TrainGame.exe`, replacing `Benchmark.ps1` and `Run Performance Benchmark.cmd`.
The fixed launcher displays **Train Game benchmark - launcher 2** immediately.
The original game executable and PCK stay the same. The incremental updater also
delivers this fix in sequence 24 (`R23-BenchmarkFix1`).

1. Update the installation on the SSD using Update & Play, or extract the entire
   current portable download for a fresh installation.
2. Close other games and heavy background work. Keep the normal driver settings;
   do not change overclocks or clear shader caches for this run.
3. Double-click **Run Performance Benchmark.cmd**. No Godot, Python, administrator
   access or extra monitoring installation is needed.
4. Leave the game focused and let it control the cameras. Do not drive or open
   menus. It closes and reopens automatically for the next resolution.
5. Send back **Documents/TrainGame-Benchmark-<date-time>.zip**.

Allow roughly 10–20 minutes for both runs; actual loading time depends on the PC.
The console reports completion. If a run fails, it still packages the partial
reports and error logs. The launcher stops its own game after 30 minutes per run.
No saved game or display preferences are overwritten.

The console shows each startup hardware query, then a running message every
15 seconds and a message while packaging results. Hardware inventory has a
25-second process timeout; NVIDIA probes each have a 5-second limit. Partial
inventory and unavailable counters are recorded in the ZIP. Optional Windows
performance counters run separately and are stopped after 20 seconds without
new samples, so a stalled provider cannot hold up the game or its timeout.
If a particular machine still needs it, `-SkipHardware` bypasses optional Windows
and NVIDIA collection while retaining engine/frame/process measurements.

For a shorter first run, open PowerShell in the extracted folder:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Benchmark.ps1 -Resolution 1440p
```

Since R73 the benchmark runs **inside the shipped operating day** and nothing else. Since
5 December 2026 it is **an arrival** (the user: "a train pulling into a station with more
trains in it already", the camera going from the cab to the head-out view and then turned to
look back along the train, the AI driving throughout). It restores the 448-service day at
08:50 with the dispatcher live and rides S023, the Ernakulam-Thiruvananthapuram Superfast via
Kottayam, which runs in to Thiruvananthapuram Central at 08:53 past four other trains
(`ARRIVAL` in `game/performance_benchmark.gd`). Three cases, changed by the distance still to
run to the stopping place:
- `arrival_cab`: the cab view, from 3.7 km out (about 110 s);
- `arrival_head_out`: head out on the side where the other trains are, from 900 m (about 30 s);
- `arrival_looking_back`: turned to look back along the train, from 300 m until it has stood
  20 s (about 65 s).
Then it asks for ×8 and ×16 and records the rate actually achieved; Home's shorter run
("the arrival only", `--benchmark-arrival-only`) leaves that out. The arrival was chosen from
the made day's two-second positions: daytime, at least three other trains standing, a run-in
of 2.5-4 km in three to five minutes with no stand at a signal (Kollam at 07:33, tried first,
crawls in behind signals; the Vande Bharat into Ernakulam Junction at 16:18 is lighter).
`--benchmark-day=HH:MM --benchmark-observer=<id>` tries another arrival: that service runs in
to its next station call. The earlier cases (a standing and a running cab, four stations
paused and live) remain for development: `--benchmark-only=CAB,ERS,...`,
`--benchmark-service=<id> --benchmark-drive=<s>` (the V011 driving test), `--benchmark-watch`.
achieved. SUMMARY.txt starts with what each run really rendered (`RESOLUTION OK` or
`RESOLUTION MISMATCH`) and gives the simulation time and over-budget frame counts for every
view. `-DayClock 18:00` picks another prepared time. Add `-Fullscreen` to measure at the
display's own resolution: a window as large as the screen cannot keep its size. Latest
result: [R73 at true 4K](benchmark-2026-11-30.md).

Options: `-Resolution 4K`, `-Passes 2` for repeatability, and
`-RenderThread separate` for a separately labelled experimental renderer-thread
comparison. The default engine render-thread mode stays `safe`; scenery workers
remain genuinely parallel in both modes. Do not interpret a different render
mode as a quality setting. `-Quick` is a developer validation run, not a benchmark.

## What the ZIP contains

- **SUMMARY.txt**: frame median/p95/p99/max, GPU time, peak allocation and loading
  frames for each case; completion state and any missing counters.
- **hardware.json**: CPU model/core count, RAM capacity/speed, GPU and driver,
  Windows version, power plan, disk type/free space and build identity.
- **Each run's JSON**: exact adapter/API, resolution and render-target dimensions,
  refresh/VSync, all rendering settings, worker/cache budgets, startup time and
  stage statistics. A quick validation is explicitly flagged.
- **Each run's frames.csv**: every sampled frame, including loading. Timestamps,
  CPU/GPU render time, engine/game/simulation/train/crowd/HUD/audio-control costs,
  draw calls, primitives, graphics allocations, object counts, active workers,
  backlog, activation queue, residency, cache hits, simulation/camera state and
  focus/window state and individual pipeline-compilation counters.
- **Each run's jobs.json**: request/submission/start/completion times for scenery
  and station preparation, cancellation state, and main-thread activation events.
- **system-telemetry.jsonl**: timestamped process CPU/core use, RAM and
  thread/handle counts. **Each run's system-counters.jsonl** stores timestamped
  individual logical-CPU counters, memory pressure/paging and disk I/O separately.
  Raw disk timing counters are included to avoid rounded sub-second latency.
- **gpu-telemetry.csv**: NVIDIA load, memory, clocks, temperature, power/P-state
  and clock-limiting flags, when the installed driver exposes them.
- **Engine logs and PNGs**: errors and a screenshot of every measured view.
- **launcher.log, inventory-worker.log and inventory-partial.json**: startup and
  run progress, the last attempted hardware query and partial inventory on timeout.

The scripted sequence covers startup, cab and passenger interiors, 75 seconds of
live 32-service traffic, Kumbalam wide/close views, 25-second outbound and return
streaming passes, a warm revisit, Nagercoil landscape, and return to the cab.
Loading and settled views are reported separately. The streaming camera moves at
45 m/s to cross tile/origin boundaries; this is not a train-speed test.

## Reading the measurements

120 FPS allows 8.33 ms/frame; 60 FPS allows 16.67 ms. Judge p95/p99 and long stalls,
not only average FPS. Loading samples deliberately include the preparing screen.
Camera motion is wall-clock based; live simulation advances normally and can
pause for missing required scenery. Its clock/speed/loading state are recorded.
Driver-level VSync or caps can override the game's uncapped request.

GPU queries can lag the corresponding CPU frame; some engine counters refresh up
to one second late. Engine graphics allocations
are estimates and are distinct from NVIDIA's whole-GPU memory use. Static engine
memory is unavailable in release builds (marked in each JSON); its zero samples
are not zero RAM use. Process working/private RAM is recorded separately.
Unsupported sensor values mean unavailable, not zero.
CPU temperature requires a separate hardware sensor provider and is not guessed.
Windows disk/CPU telemetry covers the whole system as well as this game's process.

CSV writes, statistics, JSON and PNG capture happen between measured stages.
System and GPU telemetry runs at a nominal one-second interval; WMI query time can
lengthen it, so use recorded timestamps. Instrumentation itself has some overhead.
The script neither changes power/driver settings nor clears disk/shader caches.
Initial versus repeat runs are process-cold versus warm, not guaranteed cold SSD
or cold driver-cache measurements. No files are uploaded automatically.

## Changes in R23

- Persistent sleeping scenery workers scale from 2 to 8 using logical CPU count,
  leaving capacity for simulation, audio and engine work. A separate resource
  worker prepares stations; immutable cached bundles have synchronized publication.
- Scene activation is spread over frames (2 ms/24 top-level children per update).
  One large indivisible subtree may exceed the soft budget.
- Nearby hidden chunks retain uploaded meshes/buffers for revisits. RTX 4080
  gets up to 96 warm chunks for 120 seconds, trimmed when measured allocations
  exceed 10 GiB. Active scenery is never evicted to meet this cache ceiling;
  it is not a hard cap on total GPU memory.
- Tree impostor meshes/materials are shared. Train position queries reuse exact
  samples; unchanged pantographs, lights, wheel transforms and point blades avoid
  redundant updates. All simulation rules and physics timing remain unchanged.
- F10 shows frame percentiles, GPU allocations and worker/cache activity. It is
  hidden normally.

Texture sizes, geometry, visibility distances, 8× MSAA, shadow resolution/filtering,
SSAO and SSIL remain unchanged. A trial of broad occlusion culling was removed
after it added overhead without a meaningful gain on the development PC.

Local 1600×900 R22 baseline on the Radeon 780M: cab median 65.85 ms / p95 69.10 ms;
passenger 68.50 / 71.56; Kumbalam wide 62.41 / 64.35; station close 54.47 / 56.74.
Those are development-machine numbers, not RTX 4080 predictions. Its cab GPU
allocation was about 3.25 GiB; deliberately filling 16 GB is not a performance
goal. The target-PC reports are needed before selecting further GPU optimizations
or promising a 60/120 FPS target.

Implementation references:
[Godot threading](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html),
[Godot performance monitors](https://docs.godotengine.org/en/stable/classes/class_performance.html),
[NVIDIA telemetry](https://docs.nvidia.com/deploy/nvidia-smi/index.html).

## Railway corridor rendering (R25)

The 3D camera now stops at **60 m above local terrain**, with orbit distance
limited to **300 m** and the far clip at **2,200 m**. Distance haze blends the
last kilometre into the horizon. These limits also apply to controller input
and restored external cameras. Onboard views and the 2D dispatcher map retain
their existing movement and navigation.

Detailed 512 m tiles are requested within 1,150 m of the observer and must
intersect the railway corridor. Buildings, trees and crops concentrate within
220 m of the route, including depot branches. Other nearby tiles retain mapped
ground and water, with no decorative buildings or planting. Shared terrain
edge samples preserve tile joins. Cheap background terrain covers the full
view beyond them. Stations retain a 2 km streaming radius; track, overhead
equipment, signals and speed boards retain 1,650 m. The simulation continues
to operate the entire route.

To playtest, use R3 at a station, hold RB to climb, and confirm the camera stops
60 m above the ground and descends immediately with LB. Check mouse/controller
orbit zoom, then return to pilot with L3. Inspect nearby vegetation, platform
boundaries and backwaters at ERS and Kumbalam. Load an older save with an elevated
external view, then verify its height is bounded and its service is unchanged.
The existing five-train benchmark records camera height, far clip and requested
chunk kinds alongside frame timings. Its overview now uses a 55 m offset;
older 95 m overview captures are not directly comparable.

The render-cost breakdown (`--benchmark-render-costs`, one geometry group or effect removed
at a time over the five-train overview) was removed with the old benchmark in R73.

## Memory of a journey (27 December 2026)

Measured on the chaos branch, from source, 1600x900, K1 from 07:33, head-out looking back, private memory of the
process every ten seconds (`tools/nature_ride.gd --watch=10 --put=none`):

- Plain journey: 9.3 GB as the loading screen lifts, 14.0 after 35 s, 14.3 after 2 min, 14.6 after 3 min.
- With a chaos flood, 7.5 min, the train running through it: highest 14.8 GB, no slope over the last five minutes.
- Of it about 2.9 GB are the engine's own and 9.6 to 10.4 GB graphics memory.

There is no earlier figure for a whole journey, so whether it has grown is not known. A PC with 16 GB of RAM or a
small graphics card has not been tried.

## The railway's own step on the day of 733 trains (29 December 2026)
`tools/step_peaks.gd`, native core, without a window, other jobs running: ten stretches that once stood still every second
(06:28, 08:00, 08:24, 12:00, 12:10, 15:05, 15:15, 17:50, 18:10, 21:20; 9 to 15 minutes each, 207,000 steps). Median 2.1 to 2.8 ms,
p99 15 to 22 ms, 10 steps over 60 ms, none in a rhythm. The longest, 154 ms, is the third step after a state is loaded (15:05). What is left over
60 ms is `service_entry` (a train enters the railway: 66 to 127 ms) and now and then `e.candidates`: for the timetable PC.

## The five-minute save (29 December 2026)
A drive stood still for 151, 99 and 66 ms exactly five minutes after its start: the recovery save. Taking the railway's state
(`sim/world_snapshot.gd` `capture()`) held the main thread for 160 to 230 ms at every save, not only the first: it copied the
passenger records (every seat, every walk through a door) of the 128 trains then running, 12 MB. The writing was on its own thread already.
`game/autosave_capture.gd` now takes the state, the same byte for byte (`tests/test_autosave_capture.gd`):
- A copy of a train's record is kept from save to save. It is used only if it equals the railway's own at that moment: compared value
  by value, types and the order of keys too. No counter, time or phase decides, so there is none that a change could forget to move.
  Kept so: the passenger records of running trains, whole records of trains at rest, the signals. All else is copied every time.
- From 18 seconds before the save the missing copies are made ahead, half a millisecond a frame, and once more 3 seconds before it.
  Here the passengers' `revision` and `phase` say what is worth copying again; if they are wrong the save itself copies it, a little later.
- Comparing is shared by up to eight short threads of its own while the main thread waits: the railway stands still during it as
  before, so the save is of one moment.
Without a window, 12:05 on the day of 733 trains, other jobs running: 200 to 250 ms before, about 35 ms now, 70 with no copies made ahead
(quick save, the save before a time skip or on leaving). With a window at 1440p in heavy rain (M053 08:00) the frame of the save took
84 to 122 ms before and 33 to 38 now, the frame's own 12 ms in it. Leaving the game still waits for the file, which is read back and checked.

Proof: `tools/soak_autosave_capture.gd` runs the railway at the game's step and takes both captures at the same step every 20 to 30 s,
also with chaos, a custom service, driving and doors by hand, and straight after a load. On 29 December 2026
twelve runs, 4 h 20 min of the day of 733 trains (from 06:25, 08:20, 12:00, 18:10 and 21:20; by hand 08:20, 17:00, 18:10; chaos 08:00 and
12:00; a custom service 10:00): 640 captures and 121 straight after a load, no difference, and no save changed after it was taken.
With a keeper made careless on purpose it found one stale seat among all trains at the first try.

For the simulation: the same belongs into `capture()` and its `cache`; then `game/autosave_capture.gd` can go. Whoever changes how
`sim/world_snapshot.gd` takes the state (a field of a train or timetable, a part beside `disruptions`, the function itself) gets a red
test in `tests/test_autosave_capture.gd` that says so. Then: bring `game/autosave_capture.gd` in line, run the tool above, and note
the new sum in the test. A new field in the lists of trains or timetables also makes the game use the old capture until then
(`known()`): slower, but nothing is lost. New fields in `WORLD`, `DISPATCH` or `FUTURE` need nothing: those lists are read from there.
