# R126 — Vande Bharats on time: three dispatcher rules (14 December 2026, local)

Everything in R125 (`docs/r125-release-notes.md`), with the changes below. The timetable is R125's
(458 services); the day runs differently, so saves from R125 and earlier do not continue on it.

## The dispatcher
Three rules, made on the other PC (`docs/long-haul-day.md`, "14 December"):
- **A depot rake waits for a train about to arrive** (`rake_gap`): its route to the platform is not set
  across the road of a higher-priority train that is within 150 s of its next signal. Not within 5 min of
  the rake's own departure.
- **A train about to start waits for a Vande Bharat close behind** (`vb_close`): one running the same way
  within 7 min of the station. At most 7 min past its own departure time.
- **A Vande Bharat's road is kept clear** (`vb_path`): no slower train is given a route sharing track or
  points with the road a Vande Bharat will take within 150 s. At most 4 min at one signal.

Neither Vande Bharat rule acts where the line ahead is single, or for a Vande Bharat that is itself held.

## The day as it runs
- All 458 finish with no events. **Vande Bharats within 10 min of time: 94%** (68% to 93% without the
  rules in the other PC's six trial days), 3.5 min late on average, the worst 27 min (V008 into
  Thiruvananthapuram Central; 25 without the rules). With K1 ten minutes late: 100%, the worst 8 min.
- Superfasts are not helped (80% within 20 min). Mails 97% within 30 min, locals all within 45.
- The longest wait is still 33 min (a Guruvayur local at Thrissur).

## Benchmark
- The arrival is now the express M035 into Ernakulam Junction at 15:00 (R125's M071 finds one train
  standing on this day). Reports made before R126 rode another train and are not comparable.

## To playtest
1. A Vande Bharat end to end, or from the dispatcher's desk: V003, V008. Do trains ahead of it stand
   aside, and does anything wait oddly long at a start for one?
2. A start from Ernakulam Junction or Thiruvananthapuram Central with a Vande Bharat due: is the few
   minutes' wait explained on the driver's card?
3. R125's list still stands (the sounds of life first), and Home, "Benchmark this PC".
