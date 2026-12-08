# Kerala Round the Clock (the shipped day, 356 services)

A new operating day for the whole map, Kozhikode to beyond Nagercoil and the
Kottayam line, made on the other PC on 3 December 2026 and installed on the main PC
the same night as the only shipped day (`round_the_clock`). It is not derived from the
Coastal Overtakes day (256 services): every departure is newly authored, and the
whole day is planned from scratch. Not a published Indian Railways timetable.

- **Source:** `tools/timetables/kerala_round_the_clock.gd` (the pattern: 178 pairs of
  departures by class and end points), planned by the path planner of
  `tools/timetables/kerala_overtakes.gd` in free mode (`pattern_override`; with it
  empty the Coastal Overtakes day is generated exactly as before).
- **Terminal platforms (4 December 2026):** the planner books the platforms of the two
  terminals: at most 3 trains at once on Thiruvananthapuram Central's (TVC) and 4 on
  Ernakulam's (ERS) (`TERMINALS` in `kerala_round_the_clock.gd`; `terminal_capacity` in
  `path_planner.gd`). A starting train holds a platform from 12 minutes before it leaves,
  while its rake comes out to board; a terminating one holds it for 8 minutes after it
  arrives. When a terminal is full the planner moves the start, or holds an arriving train
  further back. The other new settings (`HOLDS_AS_SLACK`, `PLANNER`, and `face_limits` in
  the planner) are off; with them off and no `TERMINALS`, the planner is unchanged.
- **Author:** `<godot> --headless --path . --script res://tools/author_round_the_clock_timetable.gd`
  writes `art/timetables/kerala-round-the-clock.json` (about 8 minutes).
- **Make the day:** `tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json
  --predictive --network --lively --native-core` (add `--delay=600 --delay-at=24600` for the
  delayed day, K1 held at its booked 06:50 departure; `--snapshots` for the installed one).
- **Running times (7 December 2026):** each run between stops is booked at the train's technical
  minimum running time from the sim's own physics plus 7 % (`BOOKING` in
  `kerala_round_the_clock.gd`, `tools/timetables/physics_booking.gd`), no longer at a share of line
  speed; `tools/check_day_pack.gd` runs the timetable checks on the pack. See `docs/new-day.md`,
  "Running times from physics".

## What is in it

| | Coastal Overtakes (R96) | Round the Clock (3 Dec) | With terminal limits (4 Dec) |
|---|---:|---:|---:|
| Services | 256 | 356 | 356 |
| Departures 22:00-05:00 | 28 | 83 | |
| Departures per hour, 21:00-24:00 | 3, 2, 2 | 18, 18, 13 | |
| Trains over Ernakulam-Ambalappuzha (single line) | 82 | 90 | 90 |
| Trains over Thiruvananthapuram-Eraniel (single line) | 60 | 66 | 66 |
| Overtakes booked by the planner | | 598 at 66 places | 588 at 66 places |
| Booked holds | | 646 calls, 92.2 h | 637 calls, 90.0 h |
| **Made days** (native core): services finished, normal / delayed | 256 / 256 | 356 / 356 | 356 / 356 |
| Safety events | 0 / 0 | 0 / 0 | 0 / 0 |
| Overtakes (traffic detector), normal / delayed | 250 at 46 places | 506 at 48 places (113 overnight) / 505 | 505 at 45 places (112 overnight) / 498 |
| Longest wait, normal / delayed | 35.2 / 21.6 min | 52.4 / 60.1 min | 33.7 / 32.3 min |
| Calls waiting over 10 min, normal / delayed | 22 / 22 | 47 / 62 | 52 / 61 |
| Waits over 20 / 30 min, delayed day | | 22 / 6 | 12 / 3 |
| Unbooked wait, normal / delayed (audit total) | | 71.1 / 81.0 h | 72.6 / 72.7 h |
| Peak trains on the map | 64 | 80 | |
Classes (made day): 176 locals and MEMUs, 120 mail/express (with via-Kottayam and intercity
trains), 46 superfast, 14 Vande Bharat (seven pairs, daytime, whole map). The night
carries long-distance mail, superfast and via-Kottayam trains in both directions; the
first locals start before 05:00 and the last leave after 22:00. K1, the default
playable service, is a 07:10 Ernakulam-Nagercoil local (authored 07:05; the planner may move a departure up to 20 minutes; 06:55 before the terminal limits). At 07:30 it is running between Aroor and Ezhupunna, so the delayed day's ten-minute hold changes the day (6,633 of 11,888 call times differ; 7,118 at 06:55, when it ran between Vayalar and Cherthala). At 05:45 or 06:10 the planner booked it at 05:50 with a 19-minute stand at Punnapra over 07:30, and the delayed day came out identical.

Registered in `persistence/operating_days.gd` as the only shipped day since the main PC
installed it (3 December 2026, night).

## History and open points

- First cut (178 pairs, much of the growth on the coast) gridlocked at 09:56 on both days: 130 trains over the Ernakulam-Ambalappuzha single line. The pattern was re-cut to put the growth on double line (via Kottayam, the line north of Ernakulam, locals south of Kayamkulam).
- Long waits (K1 at 05:50 version): mostly overtake holds on locals (396 min of 58 long calls; 139 min in Coastal Overtakes), then occupied track (221), platforms (125) and single-line locks (119); Ernakulam 8, Aroor 7, Kayamkulam 7. In the final version the longest calls include L005 held 34 min at Ernakulam (its origin) for V001 and M062, and on the delayed day L077 42 min at Thiruvananthapuram for the single line south. The longest single waits (52.4 / 60.1 min) are longer than in Coastal Overtakes (35.2 / 21.6): the busier day is livelier but the worst waits grow; worth a look before installing.
- Terminal limits (4 December 2026, other PC): every long depot-rake wait on the 3 December day fell in the 54 minutes a day when the plan had 4 or 5 trains on TVC's five platforms (99 starts, 99 terminations and 36 through trains a day); ERS was booked at 5 or 6 trains at once for 24 minutes a day. With the limits, 64 departures moved (60 locals and 4 mails starting at TVC; no Vande Bharat or superfast; 33 by 15 minutes or less, 17 by more than 45, mostly knock-on in the greedy re-plan). Both made days are clean and every wait is under the 45-minute target. The normal day's totals are level, and the delayed day's are clearly better. Overtakes are kept. This is partly luck: two other plans with the same TVC limit still had depot rakes wait 52-62 minutes. The depot-rake order and the single line south of TVC are dispatcher work. Tried and not taken: holds booked as arrival slack, which lost overtakes and once deadlocked at TVC; and platform-face limits in the planner, whose re-plan was worse. The trials, tools and the list of dispatcher cases are in the 4 December progress entry.
- Cost: the headless day run took 48% longer than Coastal Overtakes to 19:50 (+90% overnight, +34% by day; peak trains 64 -> 78). Not measured at x16 here: the main PC's re-make with saved states can run tools/benchmark_fast_forward_frames.gd on them.
