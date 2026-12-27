# R131 - no more hitches at stations and new trains (26 December 2026, local)

Everything in R130 (`docs/r130-release-notes.md`), with the change below. The timetable is the same made day:
**saves from R130, R129 and R128 load.**

## The last hitches (`docs/smooth-steps.md`, "Read back from the graphics card")
- **Station throats, the first arc or spark, new stretches with houses:** the game asked the graphics card for data it had sent there, and every
  frame under way had to be finished first. It no longer asks.
- **Ernakulam in heavy rain, 45 s:** no frame over 25 ms, longest 25 ms (19 such frames with only the arcs and houses mended).
- **The first train of a type to come near** (a MEMU, Tejas, LHB express) no longer needs up to 50 such stops; the build works its shapes out beforehand.

## Known
- Not measured: getting into another cab, or a coach seat, in the rain; it may still hitch once.
- What R130 lists as known still holds.

## To playtest
1. **M069 at 13:10 in heavy rain,** into Ernakulam: is it even through the points?
2. **A busy place where many kinds of train pass** (Ernakulam, Shoranur, Kollam) for ten minutes: a hitch when a new one comes in?
3. **A night start:** the first arc at the pantograph.
4. **Looks as before?** Points' rods, houses in the distance, coach doors, route boards on the coaches.
