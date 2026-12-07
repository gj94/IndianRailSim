# R65: Station Departure and Arrival Boards

R64 graphics plus live information TVs on every sheltered platform.

- **Platform TVs:** double-sided screens hang between the shelter columns
  (one at halts, three per platform at stations). One face shows Departures,
  the other Arrivals, live from the running railway: booked time, train,
  name, destination/origin, expected time, platform and status.
- **Interactive board:** step off at a stop, look at a screen and use
  left click / A. Switch Departures/Arrivals, pick a train to see its calling
  points with expected times, filter by platform. Controls in
  `docs/station-boards.md`.
- **Fix:** hanging platform-number boards no longer poke through the
  shelter roof.

## What to playtest

1. Stop at a station, step onto the platform and walk under a screen. Does
   the prompt appear when you look at it, and does left click / A open the
   board on the side you faced?
2. In the board: arrows/Tab, wheel and row clicks; P platform filter; Esc
   closes. With the controller: LB/RB, D-pad, X, B. Does anything leak to the
   game (walking, horn, pause) while it is open?
3. Are the times and statuses believable for your own train and others
   (Late N min, Approaching, At platform, Boarding, Departed)? Does your train
   show the right platform?
4. Close up, is the TV text legible enough, and does it shimmer while
   walking? At night, too bright or too dim?
5. Any screens floating, clipping a column or lamp, or blocking a view?
