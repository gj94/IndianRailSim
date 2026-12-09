# R121 — a crash at stations in rain fixed; a 475-service day (9 December 2026, local)

Everything in R120 (`docs/r120-release-notes.md`), with one crash fixed and a new operating day.
Saves from R120 and earlier were made on another day's timetable.

## Fixed
- **The game quit without a word at a station in rain** (seen once, 35 minutes into a journey, standing at
  Varkala in a thunderstorm). The worker that places the water falling from station roofs read the ground's
  water map while the game replaced it with a newer one. The map is now taken under a lock everywhere.

## The day: Kerala Round the Clock, 475 services
- **28 more services:** MEMUs in the quiet hours, and two full-length locals by Kottayam: L228 Nagercoil
  Jn-Kozhikode at 06:30 and L229 Kozhikode-Nagercoil Jn at 08:07, 469 km each.
- **Shorter booked halts:** station holds are booked from research into real halts (88.5 hours across the
  day's first 447 services against 122.1 before).
- **Dispatcher:** three more rules on (`serving_side`, `section_release`, `stock_escape`), against crossings
  that waited for a train that was not coming.
- **How it runs** (re-made on this PC): a normal day 475/475 with no safety event, the longest wait 25.4
  minutes (29.7 before), two calls waiting over 20 minutes and none over 30. With K1 held ten minutes at its
  07:07 departure: 475/475, no safety event, the longest wait 32.1 minutes (L161 at its Kayamkulam start; the
  one wait over 30).
- **Benchmark:** the arrival is now V006 into Shoranur Junction at 15:20. Reports made before R121 rode
  another train and do not compare with new ones.
