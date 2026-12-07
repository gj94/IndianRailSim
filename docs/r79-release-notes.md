# R79 release notes (1 December 2026)

R78 with what the first long play session on it turned up: a higher frame rate in play, a
false "being overtaken" message fixed, a way round a hang in the graphics driver, and the
second PC's third round of native simulation work. The timetable and map are unchanged;
R73 to R78 saves load.

## Frame rate in play

Riding a train at 4K, the game ran at about 40 frames a second while the graphics card had
time for more. The limit was the game's main thread, and two things on it:

- **The railway was stepped 60 times a second.** A step costs the same however short it is,
  and train movement is drawn smoothly between steps anyway, so 60 bought nothing you could
  see. It is now stepped 30 times a second (a finer step than the timetable is proven at).
- **Movement bookkeeping for every train.** Each step copied the route of all 256 trains
  twice so that their movement could be drawn smoothly. Only the few trains on screen need
  that. The rest now catch up when they are next looked at.

Measured from a save made during that session (slot 5: riding a 16-car Vande Bharat into
Nagercoil, your own graphics settings):

| | R78 | R79 |
|---|---:|---:|
| Median frame while riding | 26.7 ms (37 fps) | 21.7 ms (46 fps) |
| Slowest 5% of frames | 32.8 ms | 27.8 ms |
| Slowest 1% of frames | 45.8 ms | 39.0 ms |
| Simulation on the main thread, per second | 290 ms (60 steps of 4.8 ms) | 93 ms (30 steps of 3.1 ms) |

46 fps is what the same view gives when paused, so in that view the graphics card is the
limit again. Where the card has more room (it needed 12.5 to 16 ms in the two places noted
during play) the gain should be larger; those spots were not measured.

**Still there:** about one frame a second is long (the slowest 1%), because the dispatcher
does its once-a-second work in a single step. The second PC has a change for that which
alters the timetable's results and is still being proven.

## "You begin being overtaken by" a train 197 km away

After a skip, R78 announced the Thiruvananthapuram–Ernakulam Antyodaya as overtaking a
Vande Bharat near Amaravila while it was entering Ernakulam. The coast line and the
Kottayam line count distance on separate scales, and a train crossing the junction between
them had its head on one and its tail on the other, so it appeared to stretch across the
whole coast. This could happen for any train through the Ernakulam or Kayamkulam junctions
since the Kottayam line was added. Such a train is now left out until it is on one line,
and a pass is only announced when the two trains really are alongside.

## The hang, and Direct3D 12

During the session the game stopped on a still picture and never recovered. It was captured
before it was closed: the game was waiting inside the NVIDIA graphics driver while handing
a frame to the screen, and restarting the driver did not release it. The cause is not
known. The two benchmark freezes of 30 November probably were the same thing.

- **`Play with Direct3D 12.cmd`** (in the game folder) starts the game drawing with
  Direct3D 12 in place of Vulkan, which avoids the part of the driver it was stuck in. The
  first start is slow while shaders are compiled. Whether the hang can still happen this
  way is not known yet.
- **If it hangs again:** leave it, capture it (see the progress log), then end it from Task
  Manager.

## Native simulation, Phase 3

The second PC's next round is in: the dispatcher's arrival forecasts and the stopping
distance calculations run as compiled code.

- **Same results:** identical to the script at 08:00, 13:00 and 18:00 at both step sizes on
  both PCs, and the tests pass with either core (1,127 each). Before this, the second PC ran
  a whole day on the R77 native core: all 8,238 recorded arrival and departure times equal
  the shipped day's, normal and delayed.
- **What it gives:** on the second PC, fast-forward rises from about 1.5 to about 1.8 times
  the script's speed, and the rare very long steps (over 50 ms) all but disappear.
  On this PC, on screen at 4K: fast-forward asked x8 now reaches x8.0 (R77: x7.8), and asked
  x16 reaches x10.2 (R77: x8.8; script only: x7.3).
- **At normal speed** it changes nothing measurable here (42 against 43 fps in the test
  ride); the gain in play above is from the two changes in the first section.

## Tools

- `Benchmark` gained `-- --benchmark-save=<slot>`: measures a saved journey as you left it.
- `-- --simulation-hz=60` restores 60 steps a second for comparison.

## What to test

1. **Ride and drive as before**, especially where it felt slow: is it smoother, and does
   anything about train movement look wrong (stepping, jitter, a train jumping as it comes
   into view)?
2. **Driving by hand:** does the throttle and brake feel any less immediate?
3. **Skip to an overtake or a crossing** a few times: the message should name a train that
   then really passes.
4. **Fast-forward** at x8, x16 and x32.
5. **`Play with Direct3D 12.cmd`**: does it look and run the same, and does it ever hang?
6. Everything listed for R78 (loading) and R77 (native core) still applies.
