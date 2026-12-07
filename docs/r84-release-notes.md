# R84 release notes (1 December 2026)

**This is the build to play.** R83 with what the first look on the real screen turned up,
and the second round of the other PC's native Phase 4. Until this morning the new UI
had only been seen through pictures the game took of itself, because the PC was locked
overnight. With it unlocked, the packaged R83 was clicked through with real key presses
and the mouse: Home, the benchmark (a run to the end and a run stopped with Esc),
Continue, the driving HUD, the pause menu, and the desk's map with the wheel, Turn, Fit
and the diagram switch. Everything worked; these are the things that looked wrong.

The timetable and the map of the railway are unchanged, the day runs to identical
results, and R73 to R83 saves load. **R83 is this game without the second round of
Phase 4, and R81 without any of Phase 4**; both are kept beside it.

## Fixed

- **The pause menu after loading a journey** said "Your railway journey", "No scheduled
  stops" and "You are driving" until you resumed and paused again. It was opened before
  the game had told it anything. It now shows your train, the clock, the next call and
  who is driving from the first frame.
- **Two loading screens.** The panel shown while a journey is read from disk was still
  the old plain one, followed by the new one. They now look the same, so it reads as one
  wait.
- **Turn, zoomed in.** The map was turned by the bearing of the whole coast, so a station
  whose own line lies well off that (Thiruvananthapuram is about 45 degrees off) sat
  diagonally across the desk. It now turns to the line under the view: the whole
  railway's bearing when all of it is in view, the station's own when one fills it. As
  you move along the line the map swings gently with it.
- **The desk's buttons jumped sideways** the first time you zoomed, because the distance
  across appeared beside them. It has its place from the start.
- **The map's legend** has a backing, so track running under it no longer cuts through
  the words.
- **Benchmark:**
  - the line saying where the run has got to sat on top of the driver's strip; it is now
    in the lower right corner, which nothing else uses;
  - on the results card the date was pushed out of sight by a packaged build's long
    name; the run's details have a line of their own;
  - a run stopped with Esc no longer counts the view it was stopped in (a second of
    frames is not a measurement), and is not compared with the run before;
  - "since the run before" compares like with like: a full run with the last full run,
    a quick check with the last quick check.

## Phase 4, second round: the dispatcher's step shorter again

Three more shortcuts from the second PC, each behind the same switch as the rest of the
native core: the arrival estimates the dispatcher's hold policy needs are worked out in
one compiled call a station instead of one per pair of trains; the table of claimed
platform roads comes from the native mirror instead of a walk through every route in
script; and the forecast capture keeps each train's list of remaining calls.

Its author proved it before writing it up (tests in three modes, six identical state
pairs, and both full days matching the shipped day call for call), which is what was
waited for this time. Proved again on this PC before merging: off equals on at 08:00,
13:00 and 18:00 at both step sizes, off results still the R75 reference values, and
1148 tests pass with the script core and with the native core.

Measured from the packages on this PC, the slot 5 ride at 4K, one minute each:

| | R81 | R83 | R84 |
|---|---:|---:|---:|
| Median frame | 20.7 ms (48 fps) | 20.6 ms | 20.9 ms (48 fps) |
| Slowest 1% of frames | 29.5 ms | 27.0 ms | 27.3 ms |
| Frames over 30 ms in a minute | 24 | 12 | 10 |
| Wait for the step at the end of a frame, 99 times in 100 | up to 7.3 ms | 2.0 ms | none |

Said plainly: on this ride the second round changes nothing you would notice over R83.
The frame rate and its slow frames are the same within what one run varies by. What it
did is finish the job the first round started: the main thread now waits for the
simulation at the end of a frame less than once in a hundred frames. Ernakulam with
trains running has its slowest 1% of frames at 17.0 ms (R83 18.7), the same as paused.

Fast-forward is the one figure that moved the other way and is not understood: asked for
×16 the package reached ×11.7 (R83 ×12.7), though at 24 frames a second where R83 managed
9. One run of each, so it may be chance. ×8 holds, with its slowest frames at 60 ms
(R83 72).

## What to test

1. **A long ride as you would normally play**, watching the railway itself: this build
   changes the dispatcher's path again (results proved identical, but you are the test
   that matters). Fall back to R83, then R81, if dispatching looks wrong.
2. **Continue** from Home: one continuous loading screen, then a pause menu that already
   names your train.
3. **The desk, turned:** press Turn, then find your train and follow it. The line should
   lie across the desk at every zoom.
4. **Benchmark this PC:** a quick check, then start another and stop it with Esc.
5. **Fast-forward at ×16** for a few minutes: does it feel faster or slower than before?
6. Everything listed for R83 and R81.
