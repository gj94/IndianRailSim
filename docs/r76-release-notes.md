# R76 release notes (30 November 2026)

R75 with a faster busy station and the first native simulation code in the tree (switched
off). The timetable and map are unchanged; R73, R74 and R75 saves load.

## Ernakulam with live traffic: 34 to 49 fps

Measured fullscreen at a verified 3840x2160, High preset, the shipped day at 08:00, same
camera each time (`Benchmark.ps1 -Resolution 4K -Fullscreen -Only ERS`):

| | R73 | R75 | R76 |
|---|---:|---:|---:|
| Median frame | 30.4 ms (33 fps) | 29.6 ms (34 fps) | 20.6 ms (49 fps) |

- **Body sway** (each coach rocking on its springs) was being worked out for every train in
  view: 3.4 ms a frame at Ernakulam. It is now done for your own train and trains within
  120 m of the camera.
- **Trains standing still** for three seconds are no longer re-posed every frame.
- **Why a few milliseconds matter so much there:** when a frame takes longer than 16.7 ms the
  engine runs two simulation ticks in it, which makes it longer still. Shorter frames carry
  one tick, so the gain compounds. In R76 the graphics card is now the larger share there
  (14.8 ms of the 20.6); the same view with traffic frozen takes 15.8 ms (63 fps).
- **Simulation:** passenger exchange uses a per-door index and the AI driver decides every
  0.2 s of simulated time at any frame rate (it was every four frames). Both are proven to
  leave the day unchanged at the step size the day was proven at.

## Native simulation code (off)

The second PC's work is merged: a C++ track mirror that answers the "what is ahead of this
train" questions. Its results match the script exactly in its own proof, and it halves AI
driving cost there. **It is not active in R76**: the library is not shipped, and the script
path runs. Switching it on needs its full-day run to pass and the library built into the
package.

## The day's proof

Re-recorded, not replayed: the merged simulation code gives the same whole-world hash as
R75's after 15 simulated minutes from 08:00, 13:00 and 18:00 at the audit step size. The
reason is logged in the day's catalogue.

## What to test

1. **Ernakulam at a busy hour**, from a platform and from a passing train: is it smoother?
2. **Sway:** watch a train approach and pass close. Its coaches should start rocking without
   a visible jump as it comes within about 120 m.
3. **A train leaving a platform** after standing for a while: it should move off cleanly,
   with wheels turning and bogies steering from the first frame.
4. Everything listed for R75 (sound) and R74 (cab views) still applies.
