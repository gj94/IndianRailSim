# R130 - real water on the windscreen, an even railway (26 December 2026, local)

Everything in R129 (`docs/r129-release-notes.md`), with the changes below. The timetable is the same made day:
**saves from R129 and R128 load.**

## Rain on the windscreen (`docs/windshield-rain.md`)
- **One body of water.** Small drops hang; heavy ones run, down at a stand and up the glass at speed. They take in what they touch
  and leave a wet track. The wiper pushes the water before it and leaves a straight edge. Heavy rain splashes.
- **At night** signals, lamps and headlights glint in the drops.
- **A dry glass costs nothing.** The graphics quality you choose sets how fine the water is.

## An even railway (`docs/smooth-steps.md`)
- **The railway no longer holds up a frame** for 20 to 40 ms every few seconds. Trains and the dispatcher do exactly what they did in R129.
- **The first second of a journey** is less rough.

## Known
- The first frame of a journey is still a long one: the railway catches up with the loading.
- Rain at a station platform's canopy falls through the roof of a WAP-7's cab. WDM-3A, WDM-3D and WAG-9 have no water on the windscreen.
- What R129 lists as *not drawn yet* is still not drawn.

## To playtest, in this order
1. **V001 at 07:30 in a storm:** at speed, wipers off, slow and fast. Does the water look and move right?
2. **The same journey, clear:** is the picture even? Does the line-ahead card look as before?
3. **K1 in rain,** standing and then starting: hanging drops, then running ones.
4. **V002 after dark in rain:** lamps and signals in the drops.
5. **Outside view and back to the cab, and a pause,** both in rain.
6. **A busy evening start (about 18:00)** in the weather you usually play: is it even?
