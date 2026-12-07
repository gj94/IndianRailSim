# R96 release notes (3 December 2026)

**This is the build to play.** R95 with a cheaper railway step from the other PC. The
operating day is the same as R95's, call for call.

## Faster fast-forward

The railway step costs about 9% less at fast-forward, measured headless at x16 over ten
simulated minutes at 08:00, 13:00 and 18:00 (for example 47.8 to 43.4 ms of step per
simulated second at 08:00). All the savings are exact: the day re-made here matches the
R95 day in all 8,238 calls, in both the normal and the delayed run.

- The dispatcher works out each train's priority once per cycle, not on every comparison.
- The search for single-line crossings keeps each train's approach and committed routes
  for the length of one search.
- Service entry looks only at the services due within its horizon.
- Passengers skip a moving train with its doors shut.
- Fixed lists of states are built once, and a route that has not changed is not copied.

Everything else is as in R95 (`r95-release-notes.md`).

## What to test

1. Explore by time or a journey at x16: fast-forward should keep up at least as well as R95.
2. Everything on the R95 list still holds: a run through a double-line station, the yellow
   boards, the coach route boards, a level crossing, an island nameboard.
3. An R95 save.
