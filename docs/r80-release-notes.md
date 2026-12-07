# R80 release notes (1 December 2026)

R79 with the simulation moved out of the frame's way: steadier frame times in play. The
timetable and map are unchanged; R73 to R79 saves load.

## The simulation runs while the frame is drawn

Until now the railway was stepped on the main thread, between frames. A normal step costs
about 3 ms and, once a second, the dispatcher's step costs about 17 ms, and every bit of
that was added to the frame it fell in. That once-a-second step was behind 60 of the 78
slow frames in a minute of riding on R79.

For much of each frame the main thread only waits for the graphics card. R80 runs the step
on a second thread during exactly that time, and the main thread waits at the end of the
draw for whatever did not fit. The railway is still only ever touched by one thread at a
time, so nothing else in the game had to change, and the second PC has proved that a step
run off the main thread gives identical results.

Measured on the slot 5 save (riding a 16-car Vande Bharat into Nagercoil at 4K), same
package, the change off and on:

| | Off (as R79) | R80 |
|---|---:|---:|
| Median frame | 21.8 ms (46 fps) | 20.9 ms (48 fps) |
| Slowest 5% of frames | 27.8 ms | 25.4 ms |
| Slowest 1% of frames | 38.9 ms | 29.4 ms |
| Frames over 30 ms in a minute | 76 | 22 |
| Main thread time per step | 3.8 ms | 0.3 ms of waiting |

The shipped package measures the same: with the change off, slowest 1% of frames 38.8 ms and 74 frames over 30 ms in a minute; on, 30.6 ms and 33 (median 20.9 ms, 48 fps; slowest 5% 26.0 ms).

**Movement on screen.** A step's movement is now shown from the following step on, so
trains are drawn a further thirtieth of a second behind the simulation. Measured frame by
frame, movement is slightly more even than before (the spread of distance covered per frame
fell from 0.22 to 0.19 of the mean).

**What it does not do.** The dispatcher's step still costs 17 ms; it is hidden when the
graphics card is the limit and only partly hidden when it is not. Fast-forward was
not the aim: there the simulation is most of the frame. It did gain something all the same, because several steps now share one draw: asked for x16 the package reaches x12.4 (R79 x10.2), and x8 is met exactly.

`TrainGame.exe -- --step-on-main` runs the old way, for comparison or if anything looks
wrong.

## What to test

1. **Ride and drive as usual.** Is it smoother? Watch for anything that looks like the old
   R79 behaviour gone wrong: a train stepping or jumping, your own train's movement not
   matching the scenery, doors or passengers out of place at a platform.
2. **Arrive at and leave a platform** from inside a coach and from the platform: the train
   should stop exactly at its mark and pull away without a jerk.
3. **Pause and resume**, **save and load**, and a **time skip**: trains should be where
   they were, with no jump on resuming.
4. **Fast-forward** at x8, x16 and x32, then back to normal speed.
5. **The dispatcher desk**: set a route and watch the train take it.
6. Everything listed for R79 still applies, including `Play with Direct3D 12.cmd`.
