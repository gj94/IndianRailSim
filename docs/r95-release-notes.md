# R95 release notes (3 December 2026)

**This is the build to play.** R94 with fewer, better yellow boards, coach boards that
name the train, level-crossing gates, through trains that get their green earlier, and
room for up to 1024 services in a world.

## Through trains get the green earlier

A train running through a station on double line no longer meets a yellow at the home
signal while the line beyond is free. The dispatcher now sets the starter as soon as the
train has passed the green before it (the other PC's rule `run_through`). Starters onto
single line still wait as before. The operating day was made again with this rule.
Waits are a little different: the longest is now 35 minutes (M064 at Cherthala), against
23 minutes in R94. Fewer calls wait more than 10 minutes (22 against 26).

## Yellow boards

- **Speed boards** stand only for the running line's own limits: curves, bridges and line
  speed. Speed through points, loops and platform roads is governed by the signals, as on
  Indian Railways. This cuts the boards from 3,428 masts (six a kilometre) to 888.
- **Speed boards show numbers only:** no more plaques of track names under them. Termination
  boards read T/P.
- **Station nameboards:** island platforms no longer get two boards back to back. One
  double-sided board stands in the middle of the platform.
- **Coach boards name the train:** the yellow route board on ICF coaches and the name panel
  on LHB coaches read the train's number and route, for example "M013 KANNUR –
  TIRUNELVELI". Before, the LHB panel read "INDIAN RAILWAYS" and the ICF board was blank.

## Level crossings

- **Gates at 333 mapped level crossings:** red-and-white lifting barriers on both sides, warning
  lamps, a road deck over the rails and the gatekeeper's lodge.
- **The barriers come down** as a train comes and rise once it has passed.
- **W/L (whistle) boards** stand 600 m before the crossings, on the driver's left (203 of them).

## Behind the scenes

The game now takes up to 1024 services in one world: saves, the dispatcher's saved state
and service files. The shipped day still has 256.

## What to test

1. Drive through a double-line station without stopping: the home should show green
   when the line ahead is clear.
2. Ride or drive along the line: far fewer yellow boards, numbers only; T/P after a
   restriction.
3. Look at the coaches at a platform: the route boards name your train.
4. A level crossing: barriers down as your train comes, up after it; the W/L board before it.
5. An island platform (Kollam, Kayamkulam): one nameboard per end, readable from both sides.
6. An R94 save.
