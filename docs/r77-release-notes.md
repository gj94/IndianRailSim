# R77 release notes (30 November 2026)

R76 with the native simulation core switched on. The timetable and map are unchanged;
R73 to R76 saves load.

## Native simulation core: on

Part of the simulation now runs as compiled C++ (`railcore.dll`, beside `TrainGame.exe`)
instead of script. It is the second PC's work, Phases 1 and 2:

- **Phase 1:** the questions about what is ahead of a train (next signal, first red, buffer,
  obstruction, speed limits ahead), asked by every AI driver and every train movement.
- **Phase 2:** the route interlocking checks: is a train near these points, which routes
  conflict with this one, single-line direction, and route release.

Everything else (dispatcher, passengers, train physics, saves) is unchanged script. The
native code is a mirror of the track: the script still owns the railway, and saves and the
dispatcher desk read the same data as before.

### What it gives

Measured on this PC from one package, fullscreen at a verified 3840x2160, the shipped day
at 08:00, script core against native core:

| | Script | Native |
|---|---:|---:|
| Simulation's share of a frame, live views (median) | 5.7 to 6.2 ms | 5.1 to 5.3 ms |
| Fast-forward asked x8, achieved | x7.1 | x7.8 |
| Fast-forward asked x16, achieved | x7.3 | x8.8 |
| Frame rate at normal speed (Ernakulam, Shoranur, Kozhikode, Kottayam) | 62, 54, 49, 45 fps | the same |

- **Fast-forward is where it shows:** about 20% more simulated time per second at x16. It
  still does not reach x16.
- **Normal speed does not change:** at 4K every view is limited by the graphics card, so a
  shorter simulation step does not raise the frame rate. The worst frames are a little
  shorter.

### How it was proven

- **Same results as script:** after 15 simulated minutes from 08:00, 13:00 and 18:00 the
  whole railway (every train, signal, route, passenger count) hashes identically with the
  native core off and on, at both the audit step and the game's 1/60 s step, on both PCs.
  With it off the hashes equal R75's, so the day's proof is re-recorded, not replayed.
- **Tests:** all 1120 pass with the native core off and with it on.
- **Not yet done:** a whole simulated day with the native core on. The second PC started
  one; its result is not recorded yet.

### Switching it off

- Start the game with **`Play with script simulation.cmd`** (in the game folder), or
- start `TrainGame.exe -- --script-core`, or set `TRAIN_GAME_NATIVE_CORE=0`.

`BUILD.txt` says whether the library is in the package. If `railcore.dll` is missing the
game runs on script by itself. Saves are interchangeable between the two.

## Known issue: the benchmark can freeze as it closes

After a full `Benchmark.ps1` run the game has twice written its report and then frozen
while closing (last frame left on screen). The report is complete when this happens: end
the game from Task Manager and the launcher packs the results as usual. It has not
happened in seven later runs (direct or through the launcher, short or full), and it happened with either
simulation core. The cause is not yet known.

## Benchmark

- The report records which simulation core ran (`operating_day.simulation_core`), and the
  summary prints it.

## What to test

1. **Play as usual** for a while: drive, ride, watch from stations, use the dispatcher desk.
   Anything that behaves differently from R76 (a train passing a red, a route that will not
   set, a train stuck where it never was) is what to report. Then try the same spot from
   `Play with script simulation.cmd`.
2. **Fast-forward** at x8, x16 and x32 for several minutes: is it faster than R76, and does
   the railway stay sane (no jams, no events)?
3. **Save, quit, load**, and load an R76 save: trains should carry on as before.
4. **Skip to an event** (time skip) and return: no trains out of place.
5. **Quit the game normally** a few times after a long session and after fast-forward: does
   it ever freeze while closing?
6. Everything listed for R76, R75 (sound) and R74 (cab views) still applies.
