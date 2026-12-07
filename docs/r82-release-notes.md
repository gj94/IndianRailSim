# R82 release notes (1 December 2026)

**Superseded by R83** the same night: R83 is R82 with one fix to Phase 4 from its author
(see `docs/r83-release-notes.md`). Play R83; R82 can be deleted.

R81 with two fixes to the dispatcher's map and the second PC's native Phase 4, which
makes the dispatcher's once-a-second step cheaper. The timetable and the map of the
railway are unchanged, the day runs to identical results, and R73 to R81 saves load.

**R81 is the same game without Phase 4**, kept beside this one. If anything about train
running or dispatching looks wrong in R82, play R81 and say what you saw.

## The dispatcher's step costs less (native Phase 4)

Once a second the dispatcher decides who goes next. That step was the largest thing left
on the main thread: about 17 ms, which is most of a frame at 48 fps and the reason for
most of the slow frames that remained after R80.

Phase 4, written and proved on the second PC overnight, takes the repeated work out of
it: a train's forecast plan is looked up once for a whole conflict pass instead of once
per other train, each train's priority is worked out once before sorting, the planner's
walk along the signals ahead of a train runs in the native mirror, and so does the
question of which trains stand inside a set of points. All of it sits behind the same
switch as the rest of the native core, with the script path left as it was.

Proved again on this PC before it went in: the whole-railway state after fifteen
simulated minutes is identical with the switch off and on, at 08:00, 13:00 and 18:00 and
at both step sizes, and the off results are still the R75 reference values. 1145 tests
pass with the script core and with the native core.

Measured from the two packages on this PC, the slot 5 ride at 4K, one minute each:

| | R81 | R82 |
|---|---:|---:|
| Median frame | 20.7 ms (48 fps) | 20.6 ms (48 fps) |
| Slowest 5% of frames | 25.3 ms | 24.9 ms |
| Slowest 1% of frames | 29.5 ms | 27.2 ms |
| Frames over 30 ms in a minute | 24 | 11 |
| Frames over 27 ms in a minute | 57 | 30 |
| Wait for the step at the end of a frame, 99 times in 100 | up to 7.3 ms | up to 1.8 ms |

At the busy stations the slowest 1% of frames with trains running came down as well
(Ernakulam 20.1 to 17.4 ms, Shoranur 22.7 to 19.5 ms), to what they are with the railway
paused. Fast-forward at ×16 reaches ×12.8 (R81 ×12.4), and at ×8 its slowest frames fell
from 88 to 62 ms. The typical frame rate is unchanged: that is set by the graphics card.

`Play with script simulation.cmd` runs without any of the native code, as before.

## Two fixes to the map

- **Tight curves.** At Kollam, twelve roads spread sixteen pixels apart on a 350 m curve
  crossed the centre of the curve and folded back on themselves. On the inside of a curve
  the spreading is now held within the curve, with the roads still in order.
- **The thing in hand.** A selected train was marked by the box around its footprint,
  which on a curve is a large empty square. It is now marked on its tag, or by a ring.

## What to test

1. **A long ride or drive, as you would normally play.** This is the build with a changed
   dispatcher path, so the thing to watch is the railway itself: crossings on the single
   line, overtakes, trains held at red for no reason, anything that looks unlike R81.
2. **Smoothness** on the slot 5 ride and at a busy station: the once-a-second hitch
   should be smaller.
3. **Fast-forward** at ×8, ×16 and ×32.
4. **The desk at Kollam** (zoom in on the map, north up and turned).
5. Everything listed for R81.
