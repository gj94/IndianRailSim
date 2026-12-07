# R78 release notes (30 November 2026)

R77 with shorter loading: starting a journey, arriving somewhere after a jump or a time
skip, and the freezes when a new kind of train first appeared. Nothing in the simulation,
timetable or map changed; R73 to R77 saves load, and the native simulation core stays on.

## What was slow, and what changed

Measured from the packaged games, R77 against R78, with the benchmark's quick run
fullscreen at 4K: start in the cab of a Kozhikode–Shoranur MEMU, then jump to Ernakulam,
Shoranur, Kozhikode, Kottayam and back. Each package was run twice; the two runs agree to
within a second.

| | R77 | R78 |
|---|---:|---:|
| Launch to the first frame of the journey | 24.4 and 25.1 s | 14.1 and 14.8 s |
| Loading screen up, six stages added together | 40.2 and 41.1 s | 32.5 and 32.6 s |
| Frames frozen for over a quarter of a second by train models | 6 (7.6 to 7.9 s in all) | none |
| Longest single freeze as a train appeared | 2.4 to 2.5 s (Shoranur) | 0.06 s |

Per stage, the loading screen is up 4.5 to 6.6 s in R78 where it was 5.3 to 9.4 s.

### Starting a journey

About 20 s of the wait was one queue of preparation on a single thread. It now runs in
lanes side by side:

- the railway worked into the map data, then station sites, then road reservations;
- where vegetation must keep clear, then the speed boards placed against it;
- the overhead wire layout;
- the rail-joint layout that train sound uses;
- and, on the main thread meanwhile, the scenery models and materials, with the model
  files read by background threads.

The longest lane (railway, station sites, road reservations: about 7 s) now sets the pace.

### Freezes when a train first appeared

Arriving at a busy station froze the picture for a second at a time, five times over at
Ernakulam. Each detailed coach type and each station carries its own copy of the same
shader files: 310 files, 57 distinct. Every copy was compiled separately on the main
thread, and coach shaders twice (plain, then with the door cut-outs).

- Identical shaders now share one compiled copy.
- Passenger coaches get the cut-out shader directly.
- A detailed model's shaders, textures and shadow meshes load in the background, and its
  materials are prepared on a worker thread before the train is assembled.

The WAP-7's first appearance cost 2.5 s and each LHB coach type about 1 s; in the test
sequence every assembly step is now under a tenth of a second.

### Loading screens after a jump or a skip

- The loading screen is opaque, but the full 4K view was being drawn behind it, and the
  scenery loader is paced by frames. The hidden view is now drawn small and the loader runs
  several passes a frame while the screen is up.
- Terrain tiles (several seconds each) are started first; they used to queue behind a
  hundred short track jobs.
- Trains in range are requested at once and assembled for several milliseconds a frame
  while the screen is up, not one coach a frame.

**Tried and dropped:** twelve scenery builders in place of eight. Every tile took longer
and the loading screen stayed up longer, so the count stays at eight.

## What is left

- The loading screen after a jump is still 5 to 6.5 s. That is now the time to build the
  nearest terrain tiles (3 to 5 s each), not scheduling: making it shorter means building
  tiles faster or saving built tiles to disk.
- Starting a journey is paced by the 7 s route lane. Its results only change when the map
  does, so they could be saved to disk, or worked out while the Home screen is showing.

## Tools

- `TrainGame.exe -- --startup-trace` prints how long each start-up stage took.
- The benchmark report gained `startup` (the same stages) and `train_builds` (train
  assembly steps over 30 ms, split by part).

## What to test

1. **Start a journey** from Home: is the wait before the railway appears clearly shorter?
2. **Arrive at Ernakulam or Shoranur** by a jump (journey browser, station view) and after
   a **time skip**: the loading screen should lift sooner, and the picture should not
   freeze as trains appear.
3. **A WAP-7 and an LHB train coming into view while you are driving or riding** (first
   time in a session): no freeze as they appear, and they should look exactly as before,
   doors and gangways included.
4. **Board a coach and walk through** an LHB train and a Vande Bharat: doors open, gangway
   passages are open between coaches, WC doors still drawn.
5. **Stations**: platforms, buildings and furniture as before at Ernakulam, Thiruvananthapuram
   and Kollam (their shaders are shared now).
6. **Night**: coach windows glow and station lights are as before.
7. Everything listed for R77 (native core) still applies.
