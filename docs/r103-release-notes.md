# R103: R102 without its crash (4 December 2026)

R102 could crash, most easily in fast-forward: with the renderer on its own thread the
simulation step ran beside the game code that reads the railway. In R103 the step runs on the
main thread whenever the renderer has its own thread, so the two can no longer overlap.
Everything else is R102 (notes below). Fast-forward x16 is about as it was in R101 (about
12 fps, x14): the unsafe arrangement was what had made it faster.

Also: scenery is prepared 45 seconds of travel ahead (was 7), and the sound no longer fails
when Windows resets the audio device.

---

# R102: smoother driving, doors, depot starts and new sorts (4 December 2026)

The operating day is Kerala Round the Clock with terminal limits (R101's day), re-made after the
other PC's speed round four and identical call for call.

## Smoother
- **The renderer runs on its own thread.** Newly built scenery no longer holds the game up while
  it uploads: on the benchmark drive, frames over 33 ms went from about 25 to 9 and the 99th
  percentile from 25 to 17 ms. Godot still calls this mode experimental; if you see crashes or
  flickering, Graphics > Display > Rendering thread > Main thread (applies on restart).
- **The first seconds of a journey are smooth.** The simulation's start-up work, your train's
  sound routes and the clack sounds are prepared behind the loading screen (the first frame
  of play was 172 ms, now about 35).
- **Train sound** with many clacks in flight no longer costs 15-40 ms frames (1-3 ms now).
- Fast-forward: x8 holds x8; the benchmark no longer drops to x1 when a signal clears.

## New
- **Doors you work.** O (controller A) opens and closes the doors of the train you drive when it
  stands at a booked stop with the whole train on the platform. A call counts once the doors have
  been open 20 seconds; close earlier and it is not served (passengers left behind, NOT SERVED in
  F12). No traction while the doors are open. Assists > Automatic doors gives the old behaviour.
  See `doors.md`.
- **Start in the depot.** For 295 of 356 services: begin in the cab on the depot road, wait for
  the exit signal and bring the empty rake into the platform yourself.
- **Sorts** in the service browser: traffic met, overtakes, overtaken (from the made day).

## Behind the scenes
- The day is sealed by behaviour (replays), so exact speed-ups no longer need a re-make.
- Speed round four from the other PC: the step about 5% cheaper again.
