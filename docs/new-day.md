# The new day: Kerala Round the Clock on the whole researched map (M5, 5 December 2026)

Branch `rest/shoranur` (other PC), from `route/rest-of-map`. The user: "Deliver the whole thing
by 10AM including a new timetable with more trains and coverage of new routes"; standing goals:
lively, plenty of overtakes, no pointless holds, "as close to real life as we can do".

## The railway of the new day

The five further lines are **on by default** (`sim/layouts/kerala_coast.gd`: `palakkad_line`,
`nilambur_line`, `shoranur_chord`, `guruvayur_line`, `ernakulam_chord`), in one commit of its
own. Today's (R101) railway:

- environment variable `TRAIN_GAME_TODAYS_RAILWAY=1` (every tool and the game), or
- `Kerala.todays_railway()` in code (tests and tools; `todays_railway(false)` turns them on).

`tests/run_tests.gd` calls `Kerala.todays_railway()` before every test: the suite pins the R101
railway's signatures and behaviour; the tests of the new lines switch them on themselves. That
is the only test change.

## How the day is authored

`tools/author_round_the_clock_timetable.gd` as before (`--check` prints REPRODUCED). With the five
lines on it adds the new day's rows (`tools/timetables/kerala_round_the_clock.gd`):

- `EXTRA_PATTERN`: more trains on the lines of the day, in the old row form.
- `ROUTES`: trains over any of the lines, as waypoints ("X" calls, "~X" passes, "X!" calls
  and reverses, `@N`/`@S`/`@C` the portals beyond Kozhikode, Nagercoil and Coimbatore Jn),
  with their other calls ("all", a class, or a list).
- `GENERAL_TERMINALS`: platform limits at the new termini for those trains.

Planning (`tools/timetables/kerala_overtakes.gd`, `path_planner.gd`):

- **Phases.** The 356 services of the day are planned first, exactly as before (same rows,
  same order, same rules); the new trains (phase 1) are numbered after them and planned after
  them, in precedence order, around them. So the day's own trains keep their plan except where
  the railway itself changed (below).
- **Several lines in the planner.** A route row's nodes are every station it passes over any
  line (shortest way over the station graph: each line's stations in order plus the junction
  links SRR-SRRA, SRRB-SRRA (Shoranur chord), SRR-VDKS, PNQ-AMLR, ERN-ERSD (Ernakulam chord),
  ERS-ERSD and MVLK-KYJ). Each node carries its running direction on its own axis; a junction
  leg is timed as given. Same-direction rules (headway, overtakes in loops, catching) apply
  where two trains run the same way at a station; single-line blocks are compared by the
  station pairs they cover, so crossings on the Nilambur and Guruvayur branches and Shoranur's
  single legs are planned, and a single block holds one train at a time either way. The new
  lines' sections get their own line speeds (Palakkad 110, Nilambur 85, Guruvayur 90 km/h).
- **The Walayar ghat:** the elephant limits by the clock (65 km/h 06:00-18:00, 45 at night)
  are booked 8% under the limit (a margin, and line B's ETAs are up to 2 km off until the frames
  fix), line B (eastbound) 12% longer than line A.
- **Reversing calls** (`docs/reversing.md`): booked with `reverse: true`, a dwell of the
  reversal time plus 2 minutes (5 min a unit, 15 min a run-round); at Shoranur on PF 4-7.

Classes and stock: expresses on LHB/ICF rakes (the day's fleet variety), MEMUs (`memu3`), the
Bengaluru Vande Bharat (`vb8`).

## What was added

Departures below are as authored (the first waypoint, a portal's entry time); the planner may
move a new train up to 90 minutes. Real trains guide the patterns (`docs/rest-of-map-stations.md`).

### More trains on the lines of the day (`EXTRA_PATTERN`, 18 services; 15 since the waits pass)

| Row | Southbound / outward | Northbound / return |
|---|---|---|
| Kozhikode-Shoranur MEMU/DEMU | 10:35, 18:55 | 11:45, 19:35 |
| Shoranur-Ernakulam MEMU/DEMU | 13:45, 19:05 | 09:25, 14:45 |
| Thrissur-Ernakulam MEMU/DEMU | 10:45, 16:25 | 09:05, ~~17:25~~ (L188, cut in the waits pass) |
| Ernakulam-Kottayam MEMU (Kottayam line) | 12:15, ~~15:45~~ (L191, cut) | 13:25, ~~16:55~~ (L192, cut) |
| Kozhikode-Ernakulam Intercity | 13:15 | 08:45 |

### Over the new lines (`ROUTES`)

| Train (pattern) | Route | Out | Back | Line(s) |
|---|---|---|---|---|
| Kerala Express (SF), Thiruvananthapuram-New Delhi | TVC, Kollam, KYJ, **Kottayam line**, Ernakulam chord, **ERN** (not ERS), TCR, **Shoranur chord** (not SRR), PGT, ghat, beyond CBE | 11:25 | 06:05 | Ernakulam chord, Shoranur chord, Palakkad |
| Sabari Express, Thiruvananthapuram-Secunderabad | as above | 06:40 | 04:50 | as above |
| Trivandrum Mail (SF), -Chennai Central | as above | 14:50 | 01:40 | as above |
| Raptisagar Express, -Gorakhpur | as above | 16:40 | 02:15 | as above |
| Island Express, Kanniyakumari-KSR Bengaluru | beyond NCJ, TVC, Kottayam line, ERN, TCR, chord, PGT, beyond CBE | 09:35 | 20:40 | as above |
| Vande Bharat, Ernakulam Jn-KSR Bengaluru | ERS, ERN, TCR, chord, PGT, beyond CBE | 14:20 | 10:25 | Shoranur chord, Palakkad |
| Intercity Express (SF), Ernakulam Jn-KSR Bengaluru | as above | 09:10 | 18:35 | as above |
| Amritha Express, Thiruvananthapuram-Palakkad Jn | Kottayam line, ERN, TCR, **reverses at SRR** (PF 4-7), PGT | 20:35 | 23:05 | Ernakulam chord, Palakkad |
| Palaruvi Express, Tirunelveli-Palakkad Jn | beyond NCJ, TVC, Kottayam line, ERN, TCR, **reverses at SRR**, PGT | 19:10 | 16:05 | as above |
| MEMU Ernakulam Jn-Palakkad Jn (2 pairs) | all stations, **reverses at SRR** | 05:50, 15:40 | 09:20, 19:15 | Palakkad |
| Venad Express, Thiruvananthapuram-Shoranur | Kottayam line, **reverses at ERS**, TCR, SRR | 05:05 | 14:35 | (Kottayam leg) |
| Intercity Express, Thiruvananthapuram-Guruvayur | Kottayam line, **reverses at ERS**, TCR, Punkunnam, GUV | 15:30 | 06:25 | Guruvayur |
| West Coast Express, Mangaluru-Chennai Central | beyond CLT, CLT, **straight through SRR**, PGT, beyond CBE | 16:45 | 18:25 | Palakkad |
| Chennai Mail (SF), Mangaluru-Chennai Central | as above | 19:25 | 02:35 | Palakkad |
| Superfast Express, Mangaluru-Chennai Central | as above | 21:50 | 23:35 | Palakkad |
| Intercity Express, Mangaluru-Coimbatore Jn | beyond CLT, SRR, PGT, CBE | 07:20 | 14:40 | Palakkad |
| Express, Kannur-Coimbatore Jn | as above | 11:15 | 06:35 | Palakkad |
| Passenger Shoranur-Coimbatore Jn | all stations | 10:05 | 14:15 | Palakkad |
| MEMU Shoranur-Coimbatore Jn (3 pairs) | all stations | 05:35, 12:20, 17:45 | 07:50, 13:05, 19:30 | Palakkad |
| MEMU Palakkad Jn-Nilambur Road | all stations, through SRR (no reversal: the branch leaves the west end) | 05:30 | 17:05 | Palakkad, Nilambur |
| Rajya Rani Express, Kochuveli-Nilambur Road | Kottayam line, ERN, TCR, SRR, branch (AAM, VNB) | 22:50 | 20:00 | Ernakulam chord, Nilambur |
| Express, Kottayam-Nilambur Road | ERN, TCR, SRR, branch | 07:05 | 15:15 | Ernakulam chord, Nilambur |
| MEMU Shoranur-Nilambur Road (5 pairs) | all stations | 09:10, 14:20, 16:30, 18:00, 20:35 | 03:10, 05:30, 07:00, 12:00, 18:45 | Nilambur |
| Passenger Thrissur-Guruvayur (3 pairs) | all stations | 06:10, 12:40, 18:35 | 03:25, 09:15, 13:40 | Guruvayur |
| Passenger Ernakulam Jn-Guruvayur (2 pairs) | all stations | 07:20, 17:25 | 10:30, 20:05 (L226: Guruvayur-Thrissur only since the waits pass) | Guruvayur |
| Express, Chennai Egmore-Guruvayur | beyond NCJ, TVC, Kottayam line, ERN, TCR, GUV | 20:55 | 23:15 | Ernakulam chord, Guruvayur |
| Express, Madurai-Guruvayur | as above | 13:35 | 05:45 | as above |

Geometry note: on the mapped track the Nilambur branch leaves Shoranur's **west** end, so trains
from the Thrissur and Palakkad sides run into it straight through Shoranur (the research's
"Kottayam-Nilambur express reverses at Shoranur" does not hold on this track); trains from the
Kozhikode side would reverse (none are booked). Thrissur-side trains for Palakkad either take the
Shoranur chord or call at Shoranur and reverse there.

## The day's own services (356)

Same ids, same rows, planned first as before. The railway changed under them: the Thrissur
leg at Shoranur is single now (SRR-SRRB, B cabin a new block station), Ernakulam Jn's roads
and yard are the mapped ones, the Kottayam line is 313 m shorter at its north end with D cabin
on its single leg. So each is planned anew from its R101 departure
(`tools/timetables/round_the_clock_r101_departures.json`), allowed to move by up to 30 minutes
(a move costs two minutes of waiting a minute and earns no pass credit), its holds re-planned.

- **Departures:** 263 of 356 unchanged; 93 moved (most by 5-15 minutes; 9 by 30-40: L005,
  L009, L010, L011, L043, L053, L067, L089, L164). **K1 now leaves Ernakulam at 06:50**
  (07:10), so the delayed day's hold at 07:30 still finds it running.
- **Arrivals at the end:** within 2 minutes for 229, 3-15 minutes for 76, 16-30 for 29,
  over 30 for 22 (L005 and L012 +105, L067 +86, L164 -85, L010 +62, L009 and L089 +58, M029 +49,
  M067 -51, L103 -54; the rest 31-39): locals whose holds the greedy re-plan moved.
- Classes now: 226 locals and MEMUs, 150 mail/express, 56 superfast, 16 Vande Bharat.

## Dispatcher changes (sim/, guarded to the new railway)

1. **Cabins: room towards the train's own signal** (`berth_clearance.room_toward`, used in
   `receiving_berths.roads` and two checks in `dispatch_planner.gd` for cabins only). Ernakulam
   D cabin's roads have 516 m between both ways' signals but 732 m towards each way's own: a 548 m
   LHB express was never admitted onto the single leg from Ernakulam Jn, and the first trial
   stopped at 01:30 with every via-Kottayam express from Ernakulam standing. Test
   `test_full_length_express_over_the_leg_into_d_cabin`. **Layout note:** D cabin's starters
   stand 210 m into its roads; with them nearer the ends the cabin would hold a full rake both
   ways.
2. **The coast's own single lines keep their rules** (`dispatch_planner.old_coast_section`,
   `old_coast_station`): the several-lines rules of rest/core (keep_crossing_road, alternate,
   other_side_road, station_count and the network variants of the receiving claims) applied to
   Ernakulam-Ambalappuzha and Thiruvananthapuram-Eraniel too, and the planned successions
   (`future_clearance.gd`) were off everywhere on the new railway. Trials then stood 45 minutes
   and more on the coast (a road kept at Ezhupunna; a road kept at Kazhakuttam and a local at
   Murukkumpuzha with a queue behind it on the double line). Those lines and their stations
   now keep the rules they had; the new single lines, Shoranur's legs and the Ernakulam leg keep
   rest/core's. Test `test_coast_single_lines_keep_their_rules`.

Both are no-ops on today's railway (no cabins, no frame network). They are behaviour changes
on the new railway only, which needs a new day anyway.

## What the main PC runs

From the merged branch, on the main PC (native core; this PC made no snapshot days):

```
# 0. Rebuild railcore if not already (frames fix, rest/core) and check the pack's source:
<godot> --headless --path . --script res://tools/author_round_the_clock_timetable.gd -- --check   # REPRODUCED
# 1. Make both days (about 45-60 minutes each here, 445 services since the waits pass):
<godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --snapshots --defer-verify --output=<normal>
<godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --delay=600 --delay-at=24600 --output=<delayed>
#    (K1 held at its booked 06:50 departure: 27000 caught it running on later code and held nothing;
#    the installer takes 24600 since R115. The normal run writes its saved states on background
#    threads, tools/checkpoint_writer.gd, since 7 Dec 2026: no slower than a run without them.)
node tools/verify-checkpoints.mjs <normal>
# 2. Compare with the table below (finished, events, longest waits with ids):
python -I tools/new_day_audit.py normal=<normal> delayed=<delayed>
node tools/new_day_traffic.mjs <normal> <delayed>
# 3. Install, register, traffic, seal:
node tools/install_overtake_day.mjs --pack=art/timetables/kerala-round-the-clock.json <normal> <delayed> data/timetables/round_the_clock
#    persistence/operating_days.gd: count 356 -> 445, name "Kerala Round the Clock 445" and the description
node tools/service-traffic.mjs <normal> data/timetables/round_the_clock
node tools/reseal-day.mjs --bootstrap
# 4. Full suite (native core), then build.
```

The installed day stays R101's until then: `test_operating_days` checks the roster count only
once the installed catalogue has the pack's layout signature.

## Trials (native core, CPU, headless, no snapshots)

`tools/prepare_timetable_variant.gd -- --pack=<pack> --predictive --network --lively --native-core`
(delayed: `--delay=600 --delay-at=27000`, K1 held 10 minutes at 07:30), on the pack committed
here (448 services then; 445 since the waits pass, rows "waits r6" below; `--check` REPRODUCED). Tables: `tools/new_day_audit.py` (waits from the
audit, dispatcher-booked overtakes/crossings) and `tools/new_day_traffic.mjs` (overtakes and
crossings by the service browser's traffic detector, as the R101 entry counted them).

| Run | Finished | Safety events | Longest wait (min) | Five longest waits (min, service, place) | Calls waiting over 10 / 20 / 30 min | Overtakes (places, overnight) | Crossings | Peak trains | Last clock |
|---|---|---|---|---|---|---|---|---|---|
| normal | 448/448 | 0 | 60.7 | 60.7 (L196 at AWY), 48.7 (L188 at AFK), 46.1 (M134 at ERN_ERS_D3), 40.0 (M113 at SRR), 39.9 (M121 at ERN) | 110 / 20 / 6 | 125 (36, 109) | 3 | 94 | 08:05 |
| delayed | 448/448 | 0 | 60.5 | 60.5 (L188 at AFK), 44.2 (L100 at ERSD), 43.9 (S028 at ERSD), 42.5 (M012 at TNU), 39.3 (K1 at KVU) | 106 / 19 / 9 | 125 (35, 89) | 3 | 97 | 07:45 |
| waits r6 normal | 445/445 | 0 | 33.6 | 33.6 (L223 at AFK), 33.5 (M092 at TVC_DEPOT_RM_ROAD3), 29.1 (M009 at QLN), 29.1 (L027 at KYJ), 28.3 (M068 at KAVR) | 92 / 14 / 1 | 126 (36, 91) | 2 | 92 | 07:45 |
| retimed normal (446, 6 Dec) | 446/446 | 0 | 33.2 | 33.2 (L045 at KVU), 31.9 (L089 at SRTL), 28.8 (M063 at TVC), 28.4 (V001 at MAKM), 26.9 (L041 at VAK) | 73 / 10 / 2 | 124 (35, 95) | 4 | 92 | 07:45 |
| retimed delayed (446, 6 Dec) | 446/446 | 0 | 38.9 | 38.9 (L138 at AFK), 38.7 (M020 at BRAM), 35.2 (M014 at SRR), 30.7 (L188 at ERS), 28.0 (L069 at TVC) | 93 / 23 / 3 | 123 (42, 80) | 5 | 90 | 07:45 |
| waits r6 delayed | 445/445 | 0 | 39.4 | 39.4 (L089 at SRTL), 39.3 (K1 at KVU), 33.3 (M092 at TVC_DEPOT_RM_ROAD3), 30.8 (L106 at QLN), 29.7 (L136 at ERS_DEPOT_RK_ROAD1) | 96 / 13 / 3 | 125 (38, 98) | 3 | 90 | 07:45 |

Traffic detector: normal **538 overtakes at 52 places (142 overnight), 3,566 crossings**; delayed
**539 overtakes at 54 places (125 overnight), 3,528 crossings** (R101: 505 at 45 / 2,791 and 498 /
2,788). Waits pass, round 6 (445 services): normal **512 overtakes at 50 places (129 overnight),
3,542 crossings**; delayed **550 at 52 places (143 overnight), 3,540 crossings**. Retiming pass
(446 services, re-laid map): normal **538 at 54 places (128 overnight), 3,509 crossings**; delayed
**496 at 52 places (110 overnight), 3,530 crossings**. Waits are in minutes; "calls waiting over 10/20/30" counts station waits.

Per new line (services booked there, each way; detector's overtakes/crossings on the line):

| Line | Services | Outward | Inward | Overtakes (n / d) | Crossings (n / d) |
|---|---:|---:|---:|---:|---:|
| Palakkad line (SRR/chord-Palakkad-Coimbatore) | 42 | 21 | 21 | 3 / 4 (r6: 3 / 3; retimed: 5 / 4) | 29 / 31 (r6: 32 / 31; retimed: 30 / 31) |
| Nilambur branch | 16 | 8 | 8 | 0 / 0 (r6: 0 / 0; retimed: 0 / 0) | 7 / 7 (r6: 7 / 7; retimed: 7 / 7) |
| Guruvayur branch | 16 | 8 | 8 | 0 / 0 (r6: 0 / 0; retimed: 0 / 0) | 1 / 1 (r6: 1 / 0; retimed: 0 / 1) |
| Ernakulam chord (ERN and the Kottayam line, not ERS) | 22 | 11 | 11 | | |
| Shoranur chord (Thrissur side-Palakkad, not calling at SRR) | 14 | 7 | 7 | | |

Reversals: all 12 made, both days, each stood at least its reversal time. Waits pass round 6,
normal: L193@SRR 07:36-07:58, L194@SRR 10:20-10:47, L195@SRR 19:26-19:40, L196@SRR 19:36-19:50,
M129@SRR 03:34-03:51, M130@SRR 23:25-23:52, M131@SRR 02:40-02:57, M132@SRR 16:50-17:08, M133@ERS
07:58-08:30, M134@ERS 14:43-15:01, M135@ERS 21:12-21:29, M136@ERS 08:49-09:06 (all 12 made on the
delayed day too). The 448-service normal day:
Reversals booked: 12: L193@SRR 07:36-07:58, L194@SRR 10:20-10:47, L195@SRR 19:34-19:48, L196@SRR 20:24-20:47, M129@SRR 03:25-03:43, M130@SRR 23:25-23:52, M131@SRR 02:24-02:42, M132@SRR 17:10-17:27, M133@ERS 07:58-08:30, M134@ERS 16:57-17:20, M135@ERS 21:14-21:34, M136@ERS 08:49-09:06

### The iterations (what each trial found)

| Trial | Result | What it showed | Change |
|---|---|---|---|
| 1 (first authoring) | stopped 01:30 | LHB expresses never admitted onto the Ernakulam-D cabin leg | dispatcher fix 1 (cabin room) |
| 2 | stopped 09:58 (S002 45 min at Cherthala) | coast single line Ernakulam-Ambalappuzha jammed under the several-lines rules | dispatcher fix 2 (coast keeps its rules) |
| 3 | stopped 07:08 (S003 45 min before Murukkumpuzha) | a local waiting at Murukkumpuzha for overtakes with a queue behind (other_side_road) | fix 2 |
| 5 normal | 448/448, 0 events | depot rakes waited up to 69.5 min at Thiruvananthapuram Central | 5 trains start at Kochuveli |
| 5 delayed | stopped 11:21 (V006 45 min, Nagercoil single line) | empty rakes from a full TVC sent south | as above |
| 6 normal / delayed | 448/448 both, 0 events | TVC depot rakes still 64-92 min | 4 more start at Kochuveli |
| **7 normal / delayed** | **448/448 both, 0 events** | the pack committed | |

Day 5/6 tables, for comparison: day 6 normal longest 69.3 (M070, TVC depot), 579 overtakes,
3,617 crossings; delayed longest 91.9 (M070, TVC depot).

## The waits pass (5 December 2026, afternoon, `rest/waits`)

The brief: no train waits long, both days, without thinning the day. Tool:
`python -I tools/new_day_waits.py <run folder> [--over=20] [--top=4]` lists every wait over the
limit with the dispatcher's causes merged by the train they name, and each named train's own
lateness there.

### Every wait over 20 minutes in the 448-service trials, with its cause

Normal day (30 waits over 20 min, 9 over 30; minutes, train, where, cause):

| Wait | Train | Where | Cause |
|---:|---|---|---|
| 60.7 | L196 (new MEMU Palakkad-Ernakulam) | Aluva | 47 min late (Shoranur reversal and the single Thrissur leg), then held 46 min for M087 (22 late) to pass; one of four locals leaving Thrissur southbound within 21 min ahead of five expresses, booked to stand 18 + 26 min at Aluva and Kalamassery |
| 48.7 | L188 (new MEMU Ernakulam-Thrissur) | Angamaly | held for M020 (33 late) and V010; four locals among six expresses northbound out of Ernakulam 17:15-18:25 |
| 46.1 | M134 (new Venad, reverses at Ernakulam Jn) | outside Ernakulam Jn | its 22-minute reversal fell in the 16:00-17:20 crush on the single leg to D cabin; L098 and M064 were booked over the leg at the same time and waited for it at D cabin while it waited for them |
| 40.0 / 39.7 / 28.8 | M113, M021 / V014 | Shoranur / B cabin | V014 16 min late met the two southbound mails at Shoranur's single Thrissur leg: each held for the other (dispatcher) |
| 39.9 | M121 (new Kozhikode-Ernakulam DD) | Ernakulam Town | behind M134 for the road into Ernakulam Jn |
| 35.4 | L089 | Cherthala | coast single line: overtaken by V011, escape section held for L012 |
| 33.6 | L223 (new Ernakulam-Guruvayur) | Angamaly | booked to stand 36 min there and 24 at Karukutty for M122 and S051 (new) |
| 33.5 | M092 | Thiruvananthapuram depot | empty rake waits for a platform (depot working; also delayed day) |
| 28.7 / 25.7 | L098 / M064 | D cabin | M134 on the leg (above) |
| 28.3 / 26.8 | M068 / L082 | Kalavur / Aroor | coast single line crossings with late K1, L005, L083 |
| 26.5 / 25.7 | L172 / L144 | Chalakudi / Angamaly | overtaken by V014 (54 late), S010, M014 / S008, S020 |
| 25.1 / 23.7 | L226 (new Guruvayur-Ernakulam) | Thrissur / Guruvayur | the southbound local bunch at Thrissur (L196); crossing M149 (64 late) on the branch |
| 25.0 | L159 | Perunguzhi | L160 and M147 in the blocks ahead |
| 23.6 / 23.5 / 21.7 / 20.7 | L168 / L122 / L015 / M027 | Murukkampuzha / Pattambi / Karunagapalli / Thiruvananthapuram South | overtakes (S012, M106 / V002 71 late / M003, S050, S005 / V001) |
| 22.9 / 20.4 | L063 / L087 | Thiruvananthapuram Central / Ernakulam Jn | starters waiting for the throat |
| 22.3 | L057 | Thiruvananthapuram North | overtaken by M057 (46 late) |
| 21.9 | M149 (new) | Karukutty | L188 (66 late) ahead |
| 21.8 / 20.0 | V002 / S017 | B cabin / Shoranur | as M113/V014: each held for the other on the Thrissur leg |
| 20.6 | L181 (new) | Idappally | queue into Ernakulam Jn |

Delayed day (32 waits over 20 min, 15 over 30): L188 60.5 at Angamaly (V010, S049, M020, as
above); the Ernakulam D cabin leg twice, 16:30-17:30 (S028 43.9 at D cabin for M079 and M134,
M134 30.1, M079 24.2) and 20:00-21:30 (L100 44.2 at D cabin, M012 42.5 and L088 29.5 at
Tirunettur, S041 32.1, V011 32.0, L101 30.1, M052 22.5, M013 21.3: L100 inbound and S041/L101
outbound each waited for the other while the coast single line backed up behind them); K1 39.3
at Kadakavur (the delayed train itself, 110 late, overtaken by M063, M069, M007); the north
line's locals in the 17:00-19:00 bunch (L225 38.7 and 24.7, L140 35.1, L138 20.2) and L223 25.3;
the coast single line (V011 34.2 at Vayalar, S020 33.5 at Cherthala, M075 22.9, M005 26.0, L081
21.6, L106 30.8 at Kollam); depot rakes (M092 33.3 and S032 28.1 at Thiruvananthapuram, L136 29.7
at Ernakulam; M103 24.6 and M079 24.2 at Ernakulam's depot: "road cannot reach following call:
Thrippunithura"); L063 22.9, M032 22.7, L015 21.7, M149 20.6.

**Dispatcher behaviour, not timing** (left alone; this pass is timetable only): the mutual
waits on the two single legs (Shoranur-B cabin; Ernakulam Jn-D cabin), where a train at each
end waits for the other for 20-45 minutes; depot rakes at Ernakulam put on a road that cannot
reach the Kottayam line (24 min); Thiruvananthapuram's depot rakes waiting for a platform.

**Planner finding, left for later:** the planner books the Ernakulam Jn-D cabin leg as double
line (opposing trains are timed over it at once; `tools/new_day_leg_meets.py` lists 24 booked
opposing pairs within 6 minutes there and 20 on Shoranur's Thrissur leg).

### How the day was retimed

- **Fixed departures.** `tools/timetables/round_the_clock_fixed_departures.json` holds the time
  each of the 448 trains was planned from (the authored time plus the slot the planner chose);
  `author_round_the_clock_timetable.gd` plans every train from exactly that time (`--check`
  REPRODUCED the 448-service pack with it unchanged), so a hand move changes that train and the
  holds of the trains planned after it, not every departure of the day. `--dump-departures=<file>`
  writes the times again; `--free` plans as before (slot search).
- **Inputs** (`tools/timetables/kerala_round_the_clock.gd`): `MOVES` (id -> minutes from the
  fixed time), `FREE` (ids planned with a 30-minute slot search around the fixed time; empty now),
  `CUT` (ids left out; the others keep their numbers).
- **Moves** (from the fixed time): L196 -45 (MEMU Palakkad-Ernakulam, out of the southbound
  bunch at Thrissur), M134 -60 (Venad, its Ernakulam Jn reversal out of the 16:00-17:20 leg
  crush), M132 -20 (Palaruvi, out of V008's path on Shoranur's Thrissur leg), and two of the
  day's own: M015 -10 and L171 +10 (both met V012 at Shoranur's Thrissur leg, 40 min each).
- **Cut** (main line, extras of the new day): L188 (Ernakulam-Thrissur MEMU 17:40, 20 min behind
  L225 over the same stations; 49-61 min at Angamaly; moved 80 min earlier it upset the Kottayam
  leg's 16:00-16:30), L191 and L192 (Ernakulam-Kottayam MEMUs over the D cabin leg at 16:05 and
  18:45, in the hours its trains stood up to 46 min there).
- **Shortened:** L226 (Guruvayur-Ernakulam passenger 20:25) ends at Thrissur (its own route row,
  last among the locals, so it keeps its id): from Thrissur on it stood 25 min, then 52 with its
  hold re-planned and 50 at Aluva moved 75 min later. The Guruvayur branch keeps its 16 trains.
- **Tried and dropped:** the Ernakulam Jn-D cabin leg planned as single line (every via-Kottayam
  train re-planned; the normal trial jammed at 08:49, V001 45 min on the coast single line);
  L223 40 min earlier (it left Ernakulam Jn into the Kottayam leg's 07:00-07:30 and the day jammed
  at 14:12 on the Nagercoil single line); L226 75 min later (above). After round 6: L223 planned
  with a slot search and no credit for being passed (07:40, booked hold 10 min instead of 36 +
  24): the normal day then had L106 40 min at Kollam by 12:00 (the change rippled down the coast;
  trial stopped, dropped); L089 15 min earlier or 10 min later: its plan on the coast single line
  went to 72 and 43-minute booked holds (not run). The coast's own long waits on the delayed day
  (L089 39.4, K1 39.3) stay: L089 waits at Cherthala for V011 to pass, K1 is the delayed train.

### Result (round 6: 445 services, both days 445/445, 0 events, 12 of 12 reversals)

| | 448 normal | r6 normal | 448 delayed | r6 delayed |
|---|---:|---:|---:|---:|
| Longest wait (min) | 60.7 (L196, Aluva) | 33.6 (L223, Angamaly) | 60.5 (L188, Angamaly) | 39.4 (L089, Cherthala) |
| Waits over 20 / 30 min (station and signal) | 30 / 9 | 18 / 2 | 32 / 15 | 21 / 4 |
| Station calls waiting over 10 / 20 / 30 min | 110 / 20 / 6 | 92 / 14 / 1 | 106 / 19 / 9 | 96 / 13 / 3 |
| Overtakes (detector) | 538 | 512 | 539 | 550 |
| Crossings (detector) | 3,566 | 3,542 | 3,528 | 3,540 |

Waits still over 30 min: L223 33.6 (normal; booked to stand 36 min at Angamaly for M122 and
S051: the overtakes it is there for), M092 33.5 / 33.3 (Thiruvananthapuram depot rake waiting for
a platform), L089 39.4 (delayed; coast single line at Cherthala, overtaken by V011), K1 39.3
(delayed; the delayed train itself, 110 min late after its 10 minutes at 07:30 on the coast single
line, overtaken by M063, M069, M007 at Kadakavur), L106 30.8 (delayed; Kollam, routes). The rest
over 20: overtakes of locals (L027, L140, L225, L015, L168, L161, L162, L054, M027), the coast
single line (M068, L082, M005, L081, L159, L157, L160, M103), Shoranur's Thrissur leg (S017 / V002,
21.8 / 20.0, each held for the other), Ernakulam's depot road that cannot reach the Kottayam line
(M053 22.9 normal, S041 25.1 delayed), L136's depot rake at Ernakulam (29.7 delayed), L100 at D
cabin (20.0 delayed), L063 at Thiruvananthapuram Central, M009 at Kollam.

## The dispatch pass (6 December 2026, `next/dispatch`)

The three faults the waits pass left (above), two reported from the main PC during the pass
(late starts from Ernakulam's depot; V016 on the wrong road through Vallathol Nagar), and what
the trials showed. Rules: `docs/new-line-dispatch.md`, "Stand-offs on the single legs, and the
depots". All of it applies only on a railway of several lines; today's railway
(`TRAIN_GAME_TODAYS_RAILWAY=1`) is identical (A/B against base5, 300 s at 22:00 and 08:00).

### What the faults were

| Fault | Cause found | Fix |
|---|---|---|
| Stand-offs on the two single legs (S017 / V002 20 min each; M062 with three starters 30 min; L098 15, L100 19, L101 11) | Rule alternate held a train for whichever train the other way had waited longer: one that was itself giving precedence to it, one with no platform until it left, one behind another train, one held for an overtake, an empty rake in Ernakulam's depot | `_could_take`: only for a train that could take the line now; a train calling at Ernakulam Jn takes its turn as it leaves |
| Thiruvananthapuram Central depot rakes (M092 33 min, M048) | Not platforms (all five stood empty). The south depot comes out over the single line to Nemom; rakes were decided in the order of their ids, so three rakes out after M092's went first; locals that had ended ran empty to Nemom's depot over the same line one behind another | rakes in departure order, a rake late for its train in the train's place; empty stock gives the line to a due rake |
| Ernakulam Jn depot rakes "on a road that cannot reach the Kottayam line" (M053 23 min, S037 20, S031 17; S041 25 delayed) | No wrong road: the reason shown was platform 1's. Only platforms 2 and 3 take a full-length train for Kottayam (4 an ICF rake; 5 and 6 are 167 m), and rakes that ended on them changed ends there for the yard, 15 min each | a rake that has ended runs on to the south depot when a starter needs its platform; clearer reason text |
| Late starts from Ernakulam's depot (main PC: M101 23.8 min, M077 10.4, S045 8.1, S037 3.5, M069 0.4; in this PC's rest/waits trial M101 42.2, S037 34.4, M069 29.1, M077 25.8, S045 16.0) | A rake comes out only for a platform that no service "calls next at", and a train's next call is its booked platform however far away: platform 2 was never free for a rake. Such a train is not on the map until its rake comes out, so these never showed among the waits | only a train within 12 km counts; a rake's platform by departure order |
| Planner books the Ernakulam Jn-D cabin leg as double line (19 opposing pairs booked over it together) | the leg is no section of the planner's station model | `path_planner.separate_legs` after planning: the train running in to end at Ernakulam Jn stands 1-9 min longer at its last call; 12 pairs parted, 7 left to the dispatcher; 12 trains change (M036, M040, M052, M054, M064, M098, M100, S040, S042, L092, L114, L116), only their dwell at Tripunithura or Kottayam and their arrival at Ernakulam Jn |
| V016 through Vallathol Nagar over two 30 km/h crossovers and the Up road | the train's side of a station was judged by its direction on the road its head was on when the choice was made (the Palakkad line, the other way round) | by the direction on the road itself. In a two-hour window (11:00-13:00) from one saved state, old against new: V016 is the one non-stop train that changes road |
| A MEMU for Kottayam held 25 min at Ernakulam Jn for a late Vande Bharat for Thrissur (delayed trial) | both "northbound" out of the station; one cannot pass the other beyond it | no overtake hold between trains that leave by different ways |

### Trials of the pass (native core, CPU, headless, no snapshots; this PC)

| Run | Code | Finished | Events | Longest wait (min) | Waits over 20 / 30 (all) | Station calls over 10 / 20 / 30 | Overtakes / crossings (detector) | Reversals |
|---|---|---|---|---|---|---|---|---|
| base normal (rest/waits, re-run here) | d24e6ef2 | 445/445 | 0 | 33.6 (L223, Angamaly) | 18 / 2 | 92 / 14 / 1 | 512 / 3,542 | 12 |
| r6 delayed (rest/waits) | d24e6ef2 | 445/445 | 0 | 39.4 (L089, Cherthala) | 21 / 4 | 96 / 13 / 3 | 550 / 3,540 | 12 |
| f1 normal | 6b0c8852 (the three faults) | 445/445 | 0 | 38.1 (K1, Kadakavur) | 21 / 1 | 97 / 18 / 1 | 529 / 3,557 | 12 |
| f1 delayed | 6b0c8852 | 445/445 | 0 | 38.8 (V004, before Cherthala) | 19 / 5 | 108 / 12 / 2 | 532 / 3,578 | 12 |
| f3 normal | 25cfca4e | 445/445 | 0 | 45.1 (L223, Angamaly) | 15 / 3 | 91 / 10 / 3 | 534 / 3,567 | 12 |
| f3 delayed | 25cfca4e | **stopped 08:57** | 0 | V001 45 min at Mararikulam | | | | |

- **No full day has been run at the branch head** (45cc0916): the machine was needed for the
  map merge. f3 delayed stopped on the coast single line (Mararikulam and Kalavur full with
  trains facing each other). In a window of that morning (04:00-09:00, K1 held at 07:30) the
  stop goes away without the "near train" depot rule, and with it kept to Ernakulam Jn and
  Shoranur, which is what the head has (e0dc022a narrowed by 45cc0916). Both days must be run
  after the merge.
- **The waits the pass was for are gone** in f1 and f3: no stand-off over about 10 minutes on
  either leg (longest turn wait 9.1 min, since removed by the held-train rule), M092 11 min late
  out of Thiruvananthapuram's depot instead of 44, M053 on time.
- **The longest wait did not come down.** L223's 45.1 min at Angamaly is its booked 36-minute
  stand for M122 and S051 again: M122 leaves Ernakulam Jn 14 minutes late in both days, and L223
  now leaves Ernakulam on time (its rake is out earlier) and so reaches Angamaly earlier and waits
  longer for the same two trains, then for M133 and S002. K1's 38.1 (f1) and L057's 38.5 (f3) at
  Kadakavur and L138's 35.5 at Angamaly are chains of three to five overtakes of a local, the
  policy's own (a local's budget is 60 minutes). These are for the timetable pass.
- **Late starts from the depots** (booked departure to actual, minutes; a train not yet out of
  the depot is not on the map, so these are not among the waits):

| Train | base normal | f1 normal | f3 normal |
|---|---:|---:|---:|
| M101 | 42.2 | 35.6 | 4.5 |
| M077 | 25.8 | 0.1 | 0.5 |
| S045 | 16.0 | 5.8 | 29.7 |
| S037 | 34.4 | 18.2 | 9.9 |
| M069 | 29.1 | 0.1 | 0.1 |
| starters over 3 min late at Ernakulam Jn and Thiruvananthapuram Central | 75 | 68 | 63 |

  Not cured: in f3 M045 leaves 38.9 min late, M063 34.8, S045 29.7. Ernakulam Jn has two
  platforms for a full-length Kottayam train and the day books five such departures in 35
  minutes at 19:30-20:05 and three in 20 at 07:05-07:25; which of them is late moves with the
  day.
- **Not done:** restoring L188, L191, L192 and L226's full run (no machine time left for the two
  days each needs); the audit of every other use of the head road's direction for a station in
  another frame (`priority_dispatch.conflict` and its arrival table, `next_loop`,
  `_crossing_window`, `overtaker_has_road`): only the road choice is changed.

## The retiming pass (6 December 2026, `route/junctions-and-kinks`)

The map was re-laid under the day (track kinks out; Kayamkulam, Thrissur, Podanur/Kanjikode,
Shoranur's two ends and Ernakulam Jn's north throat on the mapped track) and the dispatch pass's
fixes merged; the day kept its departures and its waits grew. Brief: retime the day back to the
waits pass's figures (normal: longest 33.6 min, waits over 20 / 30 min 18 / 2, 512 overtakes;
delayed: longest about 40), moving as little as possible, timetable only.

Tools: `tools/author_round_the_clock_timetable.gd -- --trial=<json> --output=<pack>` authors a
candidate with extra moves (`{"moves": {...}, "free": [...], "cut": [...]}`; a move there replaces
the definitions' move of that train), so several move sets can be planned and tried side by side.
The plan is read before any trial: booked holds per train and the trains whose plan changed
(a move re-plans the trains planned after it, so a move of one of the day's own expresses
re-plans dozens of locals and was not used).

### Baseline (e0b5d169, day3) and what the waits were

| Run | Code | Finished | Events | Longest wait (min) | Waits over 20 / 30 | Station calls over 10 / 20 / 30 | Overtakes / crossings (detector) | Reversals |
|---|---|---|---|---|---|---|---|---|
| day2 | 2ab78823 | 445/445 | 0 | 42.1 (L223, Angamaly) | 30 / 5 | 90 / 19 / 5 | 536 / 3,546 | 12 |
| day3 (baseline) | e0b5d169 | 445/445 | 0 | 47.7 (L225, Chalakudi) | 25 / 7 | 88 / 20 / 6 | 522 / 3,529 | 12 |

The morning is the same in day2 and day3 (the parting-ways fix first changes a train after
13:00); the evening differs. Every wait over 20 min in day3, with its cause:

| Wait | Train | Where | Cause |
|---:|---|---|---|
| 47.7 / 29.7 | L225 (new, Ernakulam Jn-Guruvayur 17:20) | Chalakudi / Thrissur | an all-stations local among the evening's northbound expresses: V010, M020 (21 late), M149 (39 late); then M125, M118 |
| 43.4 | S011 | Aroor, 00:26 | coast single line at night: L002 (55 late) and L012 (48 late) inbound, late from the Ernakulam evening below |
| 42.1 | L223 (new, Ernakulam Jn-Guruvayur 07:50) | Angamaly | booked to stand 36 min there and 24 at Karukutty for M122 and S051 (both new); S051 22 min of it |
| 37.5 | L144 (21:35) | Angamaly | overtaken by S020 (26 min), M088, M135 |
| 35.5 / 28.8 / 27.3 / 23.9 | M019 / S019 / L087 / L089 | Ernakulam Jn / Kumbalam | Ernakulam Jn's south end 18:20-20:40: V009 came in 41 late (13 lost before Shoranur, 26 between Thrissur and Ernakulam behind the southbound M019, M146, M011, M132), V010 23 late, and the starters for the coast single line queued for it |
| 33.2 | L045 | Kadakavur | overtaken by M077, 24 late: M077 stood 13 min at Varkala for V001, itself 38 late off the coast single line (below) |
| 30.4 / 25.5 | L002 / L012 | Ezhupunna / Thuravur | coast single line, night: M014 and S011 |
| 29.5 / 22.2 / 20.6 | L162 / S012 / M060 | Thiruvananthapuram depot | empty rakes waiting for a platform, 23:56-00:25 |
| 28.4 | V001 | Mararikulam | coast single line, morning: crossing M068 (21 late), with L005 and K1 standing at Mararikulam (booked 74 and 25 min there) |
| 28.2 / 21.4 | L097 / L138 | Ernakulam Jn | rakes in 12-14 min early, starts 25-28 min late: the south throat 13:35-14:05 (L085, L009, M092 24 late, V006 37 late off the coast single line) |
| 26.9 | L041 | Varkala | four overtakes; S050 34 late (20 min lost Kollam-Varkala) |
| 26.1 | L134 | Chalakudi | V002, M122, M145, M133 (three new) |
| 23.5 / 21.4 | L167 / L056 | Paravur | overtakes (V013, M059 / V014) |
| 23.3 | K1 | Kalavur | coast single line, morning (S016, M006, L006) |
| 21.1 | M003 | Kayamkulam | 06:50-07:20, fourteen trains through the station in 40 min |
| 20.8 | L063 | Thiruvananthapuram Central | the single line south (V004, L044) |

**The late-evening pile-up between Kollam and Thiruvananthapuram (day2).** Murukkampuzha has two
roads. The plan stands northbound trains that are overtaken there on road 1, the southbound road:
M129 (Amritha) 33 min from 21:20 and M147 (Guruvayur Express) 59 min from 22:11 after 37 min at
Kazhakuttam, then L160, L158, L162. Booked to the minute, this works only while the southbound
stream is on time. In day2 it was not: M019 came 17 min late into Kayamkulam at 20:03 (late from the north line), L027
(Kayamkulam-Thiruvananthapuram) waited 12.5 min for it to pass before starting and was overtaken again at Sasthamkotta and
Kadakavur, 38 late by Varkala. At Murukkampuzha road 1 was taken by L160 and M147, so L027 stood
27.6 min outside, and behind it the southbound line filled block by block (M101 29.2, S031 27.0,
then L157, S043, M093, M103, M013: "waiting for automatic block clearance" at Chirayinkeezhu and
Perunguzhi), while L158/L162 stood 44 min on road 1 for the northbound expresses. M132 (Palaruvi,
southbound) was planned through that stream with 2 hours of holds between Kollam and Thiruvananthapuram
North and left caught by M103 (the planner's 1,370 s unresolved); it held a route at Chirayinkeezhu
18 min with M101 behind it. Trains reached Thiruvananthapuram 50-108 min late. In day3 L027 was 17 min
late by Varkala, not 38, and was through Murukkampuzha at 22:27, as M147 stood there; the evening's
lateness began instead at Ernakulam Jn (above). Neither the new Kayamkulam nor the coast single line started it.

### Moves (MOVES in `tools/timetables/kerala_round_the_clock.gd`, from the fixed departures)

| Train | Move | Departs (was) | Why | Plan after |
|---|---:|---|---|---|
| L223 (new) Ernakulam Jn-Guruvayur | +15 | 08:05 (07:50) | ahead of M122 and S051 instead of 36 + 24 min booked at Angamaly, Karukutty | holds 87 -> 19 min; 53 min earlier at Guruvayur |
| M147 (new) Thiruvananthapuram North-Guruvayur | +60 | 22:05 (21:08) | 37 min at Kazhakuttam and 59 on Murukkampuzha's road 1 | holds 148 -> 40 min; 65 min earlier at Guruvayur |
| M129 (new) Amritha | +15 | 21:28 (21:05) | 33 min on Murukkampuzha's road 1 | 12 min there; 4 min later at Palakkad |
| M131 (new) Palaruvi, northbound | +60 | 20:10 (19:10) | 61 min at Varkala, 16 at Kappil, 13 at Kadakavur | holds 138 -> 61; 29 min earlier at Palakkad |
| M132 (new) Palaruvi, southbound | -20 more (-40) | 15:55 (16:15) | 2 h of holds Kollam-Thiruvananthapuram North in the evening stream; caught by M103 | holds 151 -> 44; 134 min earlier at Thiruvananthapuram North |
| L225 (new) Ernakulam Jn-Guruvayur | +30 | 17:59 (17:22) | 47.7 min at Chalakudi, 29.7 at Thrissur | holds 62 -> 26 |
| L176 (new) Shoranur-Kozhikode | +30 | 23:45 (23:15) | 32 min to start behind S020, M088, S008 | holds 23 -> 12 |
| L144 Ernakulam Jn-Shoranur (one of the day's own) | +15 | 22:00 (21:35) | 37.5 min at Angamaly (S020, M088, M135) | holds 38 -> 27; L154, M130 re-planned (2-7 min) |
| L226 (new) Guruvayur-Ernakulam Jn, **full run restored** | +20 | 20:45 (20:25, to Thrissur) | its row runs from Ernakulam Jn again (`["ERS","TCR","GUV"]`) | 19 min of holds, at most 2 |
| L188 (new) Ernakulam Jn-Thrissur MEMU, **restored** (out of CUT) | -20 | 17:20 (17:40 when cut) | ahead of L225, now 30 min later | 21 min of holds (8 at Ernakulam Town) |

The M132 move re-plans the Nilambur branch's evening crossings: L211 leaves Shoranur 28 min later
(16:58) and L206 is booked 33 min at Vaniyambalam for it; L180 starts 13 min earlier (22 min earlier
at Kozhikode), L184, L196 and L213 change by a few minutes. Seven of the 92 new
trains and one of the day's own moved, two new trains restored: **446 services** (L191 and L192
stay cut); every id kept; new-line coverage unchanged (Palakkad 42, Nilambur 16, Guruvayur 16,
Ernakulam chord 22). The planner's unresolved conflicts
went from 12 to 18 with the eight moves (20 with the restorations): headways short by up to 70 s, and three "caught" with no delay (L223 by M145, S048,
S050); M132's 1,370 s is gone.

### Trials (native core, CPU, headless, no snapshots; this PC)

| Trial | Moves | Result |
|---|---|---|
| t1, t2, t3 | L223 +25 (and the evening moves) | **stopped 14:13** (all three): a stand-off at Thiruvananthapuram South, below |
| u1 | L223 +10, the evening moves | 445/445 to 01:00, then stopped by hand: L138 54.2 min at Angamaly (S047 standing in the block ahead), V010 41.6 at Parassala |
| **u2** | **L223 +15, the evening moves (committed)** | **445/445, 0 events, 33.2 / 12 / 1** |
| u3, u4 | as u1 without M132 / without L144 | stopped by hand at 16:30: L138 53.8 at Angamaly |
| v1 | u2 + L045 +20 | 445/445, 0 events, 34.3 (M014, Shoranur), 10 / 2, 511 overtakes |
| v4 | u2 + L045 +20, L134 -5 | stopped by hand at 21:10: L223 31.1 at Angamaly (M133) |
| r226a | u2 + L226 to Ernakulam Jn, -20 (Guruvayur 20:12) | normal 445/445, 0, 33.2, 13 / 1, 526; delayed 445/445, 0, 38.9, 18 / 3: L226 waited 23 / 33.4 min at Guruvayur for M149 (late) on the branch |
| r191 | u2 + L191, L192 back | 447/447, 0, **37.7** (M014 at Shoranur at 01:00, overtaken by S056, V014, S010; nothing near the MEMUs), 12 / 2, 521: not restored |
| r188a | u2 + L188 back, -20 (17:20) | normal 446/446, 0, 33.2, 14 / 2 (L089 31.9 at Cherthala), 529; delayed 446/446, 0, 38.9, 24 / 3 (L188 30.7 at its start) |
| r226b | u2 + L226 to Ernakulam Jn, +20 (20:45) | normal 445/445, 0, 33.2, 11 / 1, 520 |
| all3, two | L226 at 20:12 with L188 (and L191/L192) | stopped by hand mid-day (L226 28 min at Guruvayur again) for the round below |
| **twob** | **u2 + L226 +20 (full run) + L188 -20 (the final pack, 446 services)** | **normal 446/446, 0, 33.2, 14 / 2, 538; delayed 446/446, 0, 38.9, 24 / 4** |

L223 +10 and +15 differ by two minutes at its start and gave a clean day once in four: the day is
chaotic past a few minutes' change (u1 and u2 part at 09:30 at Chalakudi, where L223 at 08:03 ran
into L134's overtakes). The figures below are one run each. The final pack is twob: the
largest restoration that met the brief on both days (normal at or under 33.6 min, delayed about
40). It costs the delayed day seven more waits over 20 min than u2 (24 / 4 against 17 / 2; L188
30.7 at its start, M014 35.2 at Shoranur); the normal day keeps u2's longest wait.

### Result

| | day3 normal (baseline) | u2 normal (ce6de815) | **final normal (twob)** | waits r6 delayed | u2 delayed | **final delayed (twob)** |
|---|---:|---:|---:|---:|---:|---:|
| Services / finished / events | 445 / 445 / 0 | 445 / 445 / 0 | 446 / 446 / 0 | 445 / 445 / 0 | 445 / 445 / 0 | 446 / 446 / 0 |
| Longest wait (min) | 47.7 (L225, Chalakudi) | 33.2 (L045, Kadakavur) | 33.2 (L045, Kadakavur) | 39.4 (L089, Cherthala) | 38.9 (L138, Angamaly) | 38.9 (L138, Angamaly) |
| Waits over 20 / 30 min (station and signal) | 25 / 7 | 12 / 1 | 14 / 2 | 21 / 4 | 17 / 2 | 24 / 4 |
| Station calls waiting over 10 / 20 / 30 min | 88 / 20 / 6 | 73 / 8 / 1 | 73 / 10 / 2 | 96 / 13 / 3 | 91 / 16 / 1 | 93 / 23 / 3 |
| Overtakes (detector; places, overnight) | 522 (49, 131) | 525 (52, 119) | 538 (54, 128) | 550 | 498 (52, 106) | 496 (52, 110) |
| Crossings (detector) | 3,529 | 3,500 | 3,509 | 3,540 | 3,499 | 3,530 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |

Final normal, every wait over 20: L045 33.2 (Kadakavur, M077 24 late, as above), L089 31.9
(Cherthala, coast single line), M063 28.8 (Thiruvananthapuram Central: "escape section protected
for L068 at Nemom", the single line south), V001 28.4 (Mararikulam), L041 26.9 (Varkala), L161 26.7
(Kollam), L138 26.6 (Angamaly, V006), L141 26.0 (Thrissur, S019 and M085), K1 23.3 (Kalavur), S008
22.6 (Mararikulam), L050 21.4 (Thiruvananthapuram depot rake), M003 21.1 (Kayamkulam), M092 21.1 (D
cabin, behind L097 and M091), L063 20.8. The evening pile-up is gone (nothing over 20 at
Murukkampuzha). Delayed, over 30: L138 38.9 (Angamaly: V015 and S047, the latter late), M020 38.7
(Balaramapuram: L068 and L069 on the single line south, K1 93 late there), M014 35.2 (Shoranur,
01:00: overtaken by S056, V014, S010), L188 30.7 (its start at Ernakulam Jn, 17:13-17:52).

### What remains

- **Dispatcher, for a later pass (not changed here):**
  - A stand-off at Thiruvananthapuram South (trials t1-t3, 14:13, identical in all three): V003
    at Thiruvananthapuram Central held to "preserve a crossing platform for opposing services at
    Balaramapuram" while V008 and L068 at Balaramapuram were held because "the remaining
    platforms are reserved for approaching services" at Thiruvananthapuram South (L069, V003);
    L069 at Nemom and M020 at Neyyattinkara behind them. 41.8 min and growing when the run
    stopped. The same rules give M020 38.7 min on the delayed day.
  - Murukkampuzha's two roads: a northbound train overtaken there stands on the southbound road;
    the plan books it so, and the southbound line queues behind it when its stream runs late.
  - Thiruvananthapuram Central's depot rakes still wait 20-30 min for a platform around 15:30 and
    23:45-00:25 (L050, L158, L162, S012, M060).
  - Starters at Ernakulam Jn whose rakes are in early still leave 20-28 min late when the south
    throat is busy (L097, L138 at 13:35; L087 at 18:43).
- **Timetable, untested ideas:** L191/L192 need a second trial rather than a new slot (their
  one trial's long wait was M014 at Shoranur, nowhere near them); L188 after L225 instead of
  before it (30.7 min at its start on the delayed day); M014 and S056 at Shoranur around 01:00
  (35-38 min in three of the runs: a dispatcher overtake of a train 10 min late).
- **Timetable, left:** the coast single line's morning (L005 booked 74 min at Mararikulam and 29 at
  Kalavur; K1, M068, V001) and its knock-on (M077 late, L045 33.2 min at Kadakavur). Moving L005 or
  M068 re-plans most of the coast's locals (L005 +60: L082 +43 min; M068 -10: twenty locals, L006
  +123 min) and was not tried in a day. L045 +20 (v1) took L045 off the list but gave 34.3 (M014)
  and 511 overtakes.
- The day is chaotic: a two-minute change at 08:00 decides whether Thiruvananthapuram South
  stands off at 14:13. The pack here is one clean run each day, not a margin.

## The south end of the coast (7 December 2026, `next/tvc`)

Three dispatcher faults the retiming pass left at the south end (rules and causes:
`docs/new-line-dispatch.md`, "The south end of the coast"). Dispatcher only; no departure
moved; `--check` REPRODUCED. The rules are general (every railway), at the user's word of 7
December; the suite, which runs today's railway, is unchanged by them (below).

| Fault | Cause | Fix | Test |
|---|---|---|---|
| Thiruvananthapuram Central's depot rakes 10-30 min late | the south depot's access is the first stretch of the Nemom single line: its direction lock kept the rakes in (and the ended trains out) for each train's whole run to or from Nemom, with platforms free; then, without the lock, rakes and ended trains took the one lead ahead of departures | `RailWorld._station_move` (no lock for a move between a station's platforms and its own depot); `_rake_gives_way`; `RAKE_DUE` 300 -> 600 s | `test_depot_rake_is_not_held_by_the_single_lines_direction` |
| Thiruvananthapuram South / Balaramapuram stand-off (t1-t3 at 14:13; M020 38.7 delayed) | V003 at Nemom's home held for the trains at Balaramapuram, they held for V003's claim on Nemom's last road | `dispatch_planner._waits_for_us`; `_escape_capacity`'s approach exception | `test_nemom_and_balaramapuram_do_not_stand_off` |
| Murukkampuzha: a train overtaken there stands on the other line's main | the dispatcher held it there with that line's trains due (the booking does too, below) | rule `refuge_road`, `priority_dispatch._refuge_wanted` | `test_overtaken_train_keeps_off_the_other_lines_road_while_its_trains_are_due` |

Each test fails on the code before (checked by running it against the old file).

### Result (native core, CPU, headless, no snapshots; final code 61d72cee)

| | baseline normal (twob, re-run here: identical) | **final normal (c4)** | baseline delayed (twob-d, re-run: identical) | **final delayed (c4-d)** |
|---|---:|---:|---:|---:|
| Finished / events | 446/446, 0 | 446/446, 0 | 446/446, 0 | 446/446, 0 |
| Longest wait (min) | 33.2 (L045, Kadakavur) | **29.2** (L188, its start at Ernakulam Jn) | 38.9 (L138, Angamaly) | **29.2** (L188, Ernakulam Jn) |
| Waits over 20 / 30 min | 14 / 2 | **11 / 0** | 24 / 4 | **11 / 0** |
| Station calls waiting over 10 / 20 / 30 | 73 / 10 / 2 | 89 / 9 / 0 | 93 / 23 / 3 | 88 / 9 / 0 |
| Overtakes / crossings (detector) | 538 / 3,509 | 499 / 3,505 | 496 / 3,530 | 499 / 3,505 |
| Reversals | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Starts from Thiruvananthapuram Central over 5 / 10 min late (of 101) | 33 / 12 | **9 / 1** | 24 / 9 | **9 / 1** |
| Minutes late leaving the Central, all starts | 389 | 181 | 309 | 181 |

**Correction (7 December 2026, evening).** The "final delayed" column above was not a delayed
day: `--delay-at=27000` holds K1 only while it stands at a station, and with these rules K1 was
running between Turavur and Vayalar at 07:30, so that run equals the normal one (identical
audits but K1's calls). A hold that bites is `--delay=600 --delay-at=26250` (07:17:30, K1 at
Ezhupunna). With it the day **stopped at 17:29:50 with a protection stop** (L002 at
`TVC_NEM_M2-NA`; reproduced here on the merged branch at 4d525c13, run `tvcd0`), and another
agent's normal day with shunting on stopped at 15:11:44 (L071 at `TVC_NEM_M3-SA`). Cause: the
depot-move exemption (`RailWorld._station_move`) let a move over the south depot's access set
the Nemom line's direction under a train already on it; automatic block control then put that
train's next signal back to danger. Fixed (`_without_station_moves`, e822b1fc and b351f054,
`docs/new-line-dispatch.md`).

Days on the merged branch (`route/junctions-and-kinks` with R110, code b351f054; one run each;
the delayed day with the hold at 26250; "before" is the same branch with the three south-end
files as before these rules, the other agents' work kept):

| | **normal, fixed** (tvcg) | **delayed, fixed** (tvcg-d) | delayed, before the south-end rules (pre-d) |
|---|---:|---:|---:|
| Finished / events | 446/446, 0 | 446/446, 0 | 446/446, 0 |
| Longest wait (min) | 38.0 (L221, its start at Thrissur) | 42.4 (L223, Chalakudi, 09:16) | 36.2 (K1, the Central) |
| Waits over 20 / 30 min | 14 / 2 | 14 / 2 | 12 / 1 |
| Station calls waiting over 10 / 20 / 30 | 69 / 11 / 1 | 84 / 12 / 2 | 80 / 12 / 1 |
| Overtakes / crossings (detector) | 493 / 3,511 | 495 / 3,494 | 507 / 3,497 |
| Starts from the Central over 5 / 10 min late (of 101) | 11 / 2 | 12 / 0 | 24 / 6 |
| Minutes late leaving the Central, all starts | 197 | 146 | 307 |
| Waits over 10 min at Murukkampuzha, Nemom, Balaramapuram | 3 (L028 18.4) | 4 (L028 17.4) | 9 (L162 27.2, L158 23.0) |

The figures of the c4 columns (29.2 min, 11 / 0) were on `next/tvc` before the merge with R110;
these are on the merged branch and are not comparable with them; no normal day without the
south-end rules was run on the merged branch. The delayed day's longest waits, L223 42.4 and
L134 32.0 at Chalakudi at 09:00-10:00 (overtakes on the north line), are the same in the run
with the protection stop (42.4 by 10:00) and are not in the "before" run: they may come from
the `refuge_road` rule (locals not held at Angamaly with its loop taken and southbound trains
due, then held at Chalakudi); not proved, for the lead. The 38.0 of the normal day is L221's
start at Thrissur for the Guruvayur branch, 32.3 S010 at Ezhupunna.

Targeted trains (minutes late leaving the Central, baseline normal -> final): S002 11.1, M108 12.5, L063 20.8, L065 11.0, M029 11.4, L050 29.4, M080 16.9, M050 19.1, M106 14.7, S012
12.8 -> all under 10; L162 13.2 -> 14.2 (at its platform at 23:22, two minutes after its time,
it left at 23:34: it waited there, not in the depot; the only start over 10 left). Delayed:
L069 35.4, M029 13.6 and the morning's six -> under 10. M020 at Balaramapuram 38.7 (delayed) ->
under 10; nothing over 10 min at Nemom or Balaramapuram in either final day (baseline: L068 13.2,
M064 13.5 at Balaramapuram, M028 10.6 at Nemom). Murukkampuzha, waits over 10: baseline 4
normal (longest L024 17.5) and 6 delayed (L158 24.1), final 4 each (longest L058 17.1,
northbound locals held there while their overtakers go through the Up loop, road 3).

Every wait over 20 in the final days: L188 29.2 (its start at Ernakulam Jn 17:15-17:51,
overtaken by S006 and M010; 30.7 in the baseline delayed day), L019 26.5 (Varkala), L134 25.7
(Chalakudi, overtakes), M003 25.2 (Kayamkulam, as before: 21.1), M099 25.1 (Varkala), L167 24.1
(Kayamkulam), L223 22.8 (Chalakudi), V003 21.8 and M063 21.6 (the Central, the Nemom single line:
M063 28.8 before), V002 20.4 (Thumpoly), M005 20.1 (Kalavur). Overtakes are 39 fewer than in the
normal baseline (499 against 538, as many as in the delayed one): fewer locals held at
two-road stations with the other line's trains due, and the waits moved elsewhere on the coast
are as listed; for the lead's retiming.

### What remains

- **The booked stands on the other line's main.** The planner (`kerala_overtakes.choose_road`)
  books a held train on any faced road but its own main, so at a two-road station on the other
  line's main: 13 northbound stands on Murukkampuzha's road 1 in the 446 day (L014 51 min, M135
  20, L160 18, L044 15, L158 15...), 8 southbound on road 2, and about 320 over three minutes at
  the coast's double-line stations. The planner's station capacity counts a passing train for
  30 s only. Booking a hold there only while no train of the other line passes, or at the next
  station with a loop, re-plans the trains planned after it (not tried; for the retiming).
- **Thiruvananthapuram Central's south throat** at 14:20-15:40 is at its capacity: one depot
  lead at 15 km/h for rakes out and ended trains in, and the departures to Nemom over the same
  access; M063 (21.6) and V003 (21.8) wait there for the single line. Platforms are not short
  (at most four of five taken). A second depot lead, or fewer locals ending into the south
  depot in that hour, would be the cures.
- The planner's booking of the Nemom line and Balaramapuram (two roads each) is unchanged.

## The planner and the refuge road (7 December 2026, `next/planner`)

The dispatcher's rule `refuge_road` (priority_dispatch._refuge_wanted) drops an overtake at a
double-line station where the held train's only refuge is the other line's main while that
line's trains are due. The planner did not know this. It booked such overtakes, and its road
choice (kerala_overtakes.choose_road / _route_road) ranked the other line's main, as the
lowest road of its lane, before any loop on that side for every hold of a minute or more. Over
the day, 147 held calls at double-line stations were booked on the other line's main, and 91 of
them had an opposing train planned there in the stand's window (Murukkampuzha 21, of which 15).
The author tool's `--refuges` report gives these counts.

What is in the planner (path_planner.gd `refuge_road`, off; the PLANNER setting of
kerala_round_the_clock.gd):

- `world_stations` carries each station's refuges by the dispatcher's tests, and each
  request carries the train's length.
- `refuge_avoid`: a train is not passed at a station without a long enough loop while an
  opposing train is planned there from 120 s before it arrives to 120 s after it leaves.
- `refuge_hold_later`: each clear stand is recorded, and an opposing train planned later is
  held before the station.
- A train the rule leaves unresolved is planned without it.
- With the setting on, the road choice books the other line's main only for a stand the plan
  marks clear, after any loop. Otherwise the train goes to a loop or its own main.
- The single legs are now read from the layout (kerala_overtakes.layout_legs): only Ernakulam
  Jn-D cabin, as listed by hand before. The pack reproduces byte for byte.

Trials (on the provisional Nemom-line fix e822b1fc, before the accepted b351f054; not rerun,
since no variant is adopted; delayed days hold
K1 10 min at 07:17:30 at Ezhupunna, `--delay-at=26250`; both baselines on the same code):

| Pack | Normal: longest / >20 / >30 / overtakes | Delayed: longest / >20 / >30 / overtakes |
|---|---|---|
| baseline | 26.5 / 11 / 0 / 484 | 45.2 / 11 / 4 / 486 |
| r2: road choice only (180 services' roads, no times) | 35.5 / 9 / 1 / 477 | 42.4 / 11 / 6 / 500 |
| r3: `refuge_avoid` only (203 services, 62 retimed; 25 unresolved) | 71.1 (L011 at Ernakulam Jn) / 13 / 4 / 526 | not run (normal day already worse) |
| r1: full rule (215 services, 79 retimed; 30 unresolved) | stopped 20:10, Kalamassery | - |

**On this timetable the rule does not improve the day.** r2 and r3 finished 446/446 with 0
events; r1 did not finish. None is better than the baseline on both days, so the setting stays
off and the pack is unchanged (the author tool's `--check` reproduces it with the rule off and
the legs read from the layout).

What the rule changes on paper:
- Stands on the other line's main at double-line stations fall from 147 to 54-63, and those
  with an opposing train due from 91 to 10-18. At Murukkampuzha they fall from 21 (15 due) to
  7-9 (2-3 due).
- In r2, held trains move to a loop on either side, or to their own main.
- In r1 and r3, overtakes move to other stations, or the overtaken train is held earlier.
  Planned overtakes rise from 571 to 622-677.

In the run, the dispatcher already drops those overtakes on its own (its rule), so the paper
gain does not show. The re-planning moves trains the day's MOVES were tuned around: in r1 the
changes set off a capacity conflict at Ernakulam, and L151 was booked 66 min on its own main
at Kalamassery, where the evening's stream locked up.

What a retiming would have to do: plan with `refuge_road` on from the start. Then retune the
hand moves (MOVES, FREE, CUT) and the unresolved trains around the new plan. The fixed
departures were chosen under the old booking, so with them pinned the rule can only push
trains into holds elsewhere. The retiming to follow the rebuild of Thiruvananthapuram
Central's yard is the place to try it. The rule, its tests, the `--refuges` report and the
`--planner=<setting>=on|off` switch are kept for that.
## The yards in use (6-7 December 2026, `next/yarduse`)

Ernakulam Jn's coaching yard and Shoranur's yard roads (`docs/yards.md`) were laid but their
shunting move was off. This pass ran it through whole days, fixed what stood in the way and
turned it on by default (`TRAIN_GAME_SHUNT_MOVES=0` turns it off). No departure moved; `--check`
REPRODUCED. Rules (`docs/yards.md`, "In the day"): `Shunt.KEEP_SIDE_UNTIL` 6 -> 11 min; a rake
coming out of the yard ranked by its train's departure (`dispatch_engine._rake_priority`); an
arrival leaves a rake coming out its platform when another will do (`Shunt.TARGET_COST`); a
depot rake leaves alone the booked road of an earlier train not yet on the map
(`depot_starts.kept_for_start`, general: Shoranur's L213, 13 min late before, on time); a
southbound locomotive-hauled train at Ernakulam Jn comes out of the yard when the yard at D cannot
put its rake out.

| Run (code) | Finished / events | Longest wait (min) | Waits over 20 / 30 | Overtakes / crossings | Reversals | Ernakulam Jn starters over 3 min late (rake late) |
|---|---|---|---|---|---|---|
| baseline normal, before the merges (twob, move off) | 446/446, 0 | 33.2 (L045, Kadakavur) | 14 / 2 | 538 / 3,509 | 12 | 27 (3) |
| first day, move on, old code (y0) | 446/446, 0 | 41.6 (L140, Angamaly) | 18 / 2 | | 12 | 28 (7) |
| **final normal, move off** (a4cb6c3a, N) | 446/446, 0 | 38.0 (L221, Thrissur) | 14 / 2 | 493 / 3,509 | 12 | 24 (5) |
| **final normal, move on** (a4cb6c3a, Y) | 446/446, 0 | **31.1** (L089, Ernakulam Jn) | 15 / 3 | 484 / 3,481 | 12 | 29 (5) |
| **final delayed, move off** (K1 held at 06:50, Nd3) | 446/446, 0 | 42.3 (M063, the Central) | 11 / 3 | 508 / 3,504 | 12 | 27 (7) |
| **final delayed, move on** (Yd3) | 446/446, 0 | **35.6** (M020, Balaramapuram) | 12 / 3 | 489 / 3,498 | 12 | 22 (3) |

Shunting moves a day (move on): Ernakulam Jn 35 in / 37 out (delayed 34 / 40), Shoranur 7 / 10
(8 / 10). The delayed day holds K1 at its booked departure (`--delay=600 --delay-at=24600`): on
the merged code the old hold time (07:30, and 07:17:30) caught K1 standing in one run and running
in the other, where the hold does nothing, so the two runs were not disturbed alike. The yard
moves themselves cost other trains a few minutes a day (about 7 in the first day trial); the
waits that differ between the runs are the day's hotspots, decided the other way by small
differences (the day is chaotic: the same shunting-off code gave 26.5 and 38.0 min on two
bases). Ernakulam Jn starters over 3 min late, method: booked departure to actual, of the 105
that start there; "rake late" where the rake stood at the platform less than a minute before
departure (`tools/new_day_starters.py <run> ERS`).

## The retime after the yards (7 December 2026, `next/retime`)

The day had not been retimed since the south end's dispatcher rules, the Nemom-line fix and the
yards in use (shunting on) landed. Brief: both days good (normal: longest about 33 min or under,
waits over 20 / 30 min at most 12 / 2; delayed: about 40, 14 / 3), at least about 480 overtakes,
new-line coverage unchanged, every id kept, newer trains moved first; timetable only, no
dispatcher change. Code 1446a52c throughout (the Thiruvananthapuram Central rebuild was deferred,
so there was no second phase).

Method: the baseline pair's waits over 20 min, each with its cause (`tools/new_day_waits.py`);
then candidate move sets authored side by side (`--trial`, which now also takes an `"uncut"`
list) and read on paper first (booked holds and the trains each move re-plans), then run as
pairs, normal and delayed (K1 held 10 min at its 06:50 departure, `--delay=600 --delay-at=24600`;
K1 really held in every delayed run: it left 10.1 min late), up to eight at once.

### Baseline (1446a52c, the pack unchanged) and what the waits were

| Run | Finished / events | Longest wait (min) | Waits over 20 / 30 | Station calls over 10 / 20 / 30 | Overtakes / crossings (detector) | Reversals | Starters over 3 min late: Ernakulam Jn / the Central |
|---|---|---|---|---|---|---|---|
| normal | 446/446, 0 | 31.1 (L089, its start at Ernakulam Jn) | 15 / 3 | 83 / 11 / 3 | 484 / 3,481 | 12 | 29 / 25 |
| delayed | 446/446, 0 | 35.6 (M020, Balaramapuram) | 12 / 3 | 79 / 10 / 2 | 489 / 3,498 | 12 | 22 / 25 |

The yards pass's Y and Yd3 to the decimal (same code, same pack: the runs are deterministic).

Normal day, every wait over 20 min:

| Wait | Train | Where | Cause |
|---:|---|---|---|
| 31.1 | L089 (19:25) | its start at Ernakulam Jn | rake at the platform on time; held for M085 coming in, then S041 and M080 on the south ladder; then 19 min at Kumbalam (V011), 19 at Turavur (M075) and Vayalar (crossing L012): the coast single line's evening |
| 30.2 | L140 (17:00) | Chalakudi | overtaken by M010 (15 late) and S006: four locals (L195 new, L140, L188 new, L225 new) among six expresses northbound out of Ernakulam 16:55-18:30 |
| 30.1 | L015 (06:40) | its start at Kayamkulam | booked out at 06:40 ahead of S050, M003, S023 and M039 (four southbound expresses in 15 min) with 11 + 17 min booked at Karunagapalli and Sasthamkotta for them; the dispatcher holds it at the start instead (delayed day too) |
| 28.2 | L085 | Thumpoly | dispatcher: a three-train crossing plan made L085 (10 late) wait for L086, not due out of Alappuzha for 26 min, to clear the single section so that L009 could take its road |
| 24.4 | V002 (Vande Bharat) | Thumpoly | the coast single line in the morning, 55 late there: 22 min lost Thiruvananthapuram-Kayamkulam, then crossing M068, L005 (booked 74 min at Mararikulam, 29 at Kalavur) and K1 |
| 23.8 | L019 (10:50) | Thiruvananthapuram North | a Kayamkulam starter overtaken all the way (17 min at its start for M005, then Karunagapalli, Sasthamkotta, Kollam): 51 late there, then M007 (50 late) |
| 23.7 / 20.2 | S053 (new) / S011 | before Shoranur (Karakad), 21:12-21:24 | M144 (new, from Nilambur) booked 15 min on Shoranur's platform 1 from 20:49, where S011 is booked at 20:53; L130 and L215 (new) leaving at the same time |
| 22.5 | L009 | before Thumpoly | L085's crossing plan (above) |
| 21.5 | M101 | Kayamkulam | 22 late (its rake), then V011 and L011 |
| 21.3 | L224 (new) | its start at Guruvayur | L223 27 late off the single branch |
| 21.0 | L027 (20:00) | its start at Kayamkulam | M019, 15 late, overtakes it at the start |
| 20.9 / 20.2 | L017 / L056 | Varkala | locals overtaken by three late expresses in turn |
| 20.2 | M075 | Ernakulam Jn's yard neck | its rake; L089's approach at Ezhupunna |

Delayed day, every wait over 20 min:

| Wait | Train | Where | Cause |
|---:|---|---|---|
| 35.6 | M020 | Balaramapuram | no road at Thiruvananthapuram South (Nemom): L068 booked 43 min there (13:38-14:21) on one of its two roads, K1 70 late on the other |
| 32.7 | L223 (new) | Thrissur | 20 late (V002, late off the coast, overtook it at Angamaly), then S051, M122 and L224 on the Guruvayur branch |
| 30.1 | L015 | its start at Kayamkulam | as on the normal day |
| 27.3 | M063 | its start at Ernakulam Jn | the D cabin single leg (M078 26 late, L104, M040) and L007's rake |
| 26.7 | V003 | the Central | 37 late; the single line south (V008), M072 out of the depot |
| 24.8 / 23.5 / 21.5 | L057 / L159 / L157 | Varkala, night | overtaken by V011, S031, M011 (48 late), M132 (27 late), M013 |
| 24.2 | L064 | Thiruvananthapuram South | M027 to cross; no platform at the Central |
| 22.3 | L166 | Paravur | M102 (25 late), S044 |
| 22.3 | V012 | Mararikulam | the coast single line at night (L012, L089, V011) |
| 20.0 | S002 | Alappuzha | V001 (33 late) has the single section |

### Moves (MOVES in `tools/timetables/kerala_round_the_clock.gd`, from the fixed departures)

| Train | Move | Departs (was) | Why | Plan after |
|---|---:|---|---|---|
| L068 (own) Nagercoil-the Central | +30 | 12:35 (12:05) | 43 min booked on one of Nemom's two roads; M020 35.6 min at Balaramapuram (delayed) | one 14-min stand at Nagercoil Town; L069's 16 min at Nemom moves to Neyyattinkara |
| M144 (new) Nilambur Road-Thiruvananthapuram North | +20 | 20:00 (19:40) | 15 min booked on Shoranur's platform 1 where S011 is booked; S053 23.7, S011 20.2 outside Shoranur | no hold; L215 (new) leaves 21:11 (20:51) |
| L140 (own) Ernakulam Jn-Shoranur | -10 | 16:50 (17:00) | 30.2 min at Chalakudi (M010, S006) | no hold, 24 min earlier into Shoranur; L180, L195, L196, L206 (new) re-planned by minutes |
| M135 (new) Thiruvananthapuram North-Guruvayur | +15 | 17:00 (16:53) | 20 min booked on Murukkampuzha's road 1 (the other line's main) and 12 at Chirayinkeezhu | no hold but its reversal |
| L223 (new) Ernakulam Jn-Guruvayur | +60 (was +15) | 09:15 (08:05) | ran just ahead of V002 and S002, late off the coast most mornings: 32.7 at Thrissur (delayed), and L224 21.3 at Guruvayur waiting for it | no hold; L186 (new) leaves 09:42 (09:20) |
| L188 (new) Ernakulam Jn-Thrissur | +35 (was -20) | 18:15 (17:22) | left just ahead of S006, M010, S049: 22.5 at Angamaly, 38-39 at its start on a delayed day | 15 min at Karukutty, after L225 |
| L015 (own) Kayamkulam-the Central | +15 | 07:00 (06:40) | 30.1 min at its start on both days (four expresses in 15 min) | no hold |
| L005 (own) Ernakulam Jn-Kayamkulam | +30 | 07:08 (05:59) | 74 min booked at Mararikulam, 29 at Kalavur, 15 at Thumpoly in the coast's busiest hour; without this move L015's move sets off the gridlock below | 11-21 min at Turavur, Vayalar, Cherthala, Tiruvizha, behind K1; 2 min later into Kayamkulam |
| L012 (own) Kayamkulam-Ernakulam Jn | +40 | 20:05 (19:25) | 172 min of stands on the coast single line in the evening (41 at Cherthala, 32 at Turavur ...): L089 31.1 / 41.3, S008, V012 held for its crossings | one 18-min stand at Haripad, 96 min earlier into Ernakulam; L089 now booked 48 min at Mararikulam and 22 at Kalavur |
| S056 (new) Chennai Central-Mangaluru | +15 | 23:45 (23:30) | 11 min booked at Shoranur at 01:19; M014 held up to 32 min there for it | no hold |
| L191, L192 (new) Ernakulam-Kottayam MEMUs | restored | 16:05, 18:45 | cut since the waits pass; alone back on this code the normal day went 15 / 3 -> 13 / 1, nothing near them | 448 services again |

Five of the 92 newer trains moved by hand (M144, M135, L223, L188, S056; the planner shifted L186,
L215, L180 and three more by minutes around them) and two restored (L191, L192); five of the
day's own moved (L068, L140, L015, L005, L012), each the train whose own wait or booked stand was
the cause. No new cut. Every id
kept; new-line coverage unchanged (Palakkad 42, Nilambur 16, Guruvayur 16, Ernakulam chord 22).
The planner's unresolved conflicts 20 -> 23 (headways short by seconds); planned overtakes 571 -> 563.

**The coast single line's gridlock (dispatcher, `_escape_capacity`; not changed).** At
Mararikulam-Kalavur-Thumpoly a northbound train (M068) is let into Kalavur while both of
Mararikulam's roads hold southbound trains (V001 and K1), with V002 behind it: nothing can move,
and the trial stops at 08:57 (V001 45 min). Timings that set it off on the delayed day (K1 held
10 min at 06:50), each with the rest of the day as in the final pack's family: L015 at 07:00 or
07:09 with L005 at 05:59 (two of two runs). L015 at 06:30 brought V001 to 27 min at Mararikulam at
08:40 without stopping. With L005 at 07:08 the morning held in every run (K1 held 10, 15 and 20
min). The same three stations take the evening's crossings (L089, L012, M013, M075, L090).

### Trials (native core, CPU, headless, no snapshots; this PC; up to eight at once)

| Run | Moves | Result |
|---|---|---|
| baseline pair | none | as above |
| refuge (normal) | `refuge_road` on from the start (215 services re-planned) | stopped by hand at 10:50: a block jam at Kaduvayil (L044 57.8 min and growing) |
| r191 (normal) | L191, L192 back | 448/448, 0, 30.1, 13 / 1, 484 overtakes |
| A (delayed) | L005 +30, L015 +15 | stopped by hand at 19:00: L138 57.6 at Angamaly 15:10 (M127), the K-family's delayed-day failure |
| B, G (delayed) | L015 +15 / +25, L068 +30, L223 +25 | **stopped at 08:57**: the coast gridlock (V001 45 min) |
| F pair | L068, M144, L140, M135, L223 +25, L191/L192 | normal 32.5 (L223 at Angamaly, S002), 11 / 3, 498; delayed 32.4, 10 / 3, 492 (committed at 05:10) |
| F2 pair | F with L223 at 08:05 | normal 30.1 (L015), 12 / 1, 491; delayed 32.7 (L223), 10 / 2, 482 (committed at 06:45) |
| F2 + L012 +40 | | normal 31.4, 12 / 2, 484; delayed 32.7, 8 / 3, 478 |
| F2 + L180 +25 | | normal 30.1, 11 / 1, 491; delayed as F2 |
| F2 + L009 -20, L188 +35, L180 +25 | | normal 30.1, 7 / 1 (the Thumpoly crossing gone); delayed 42.0 by 21:10, stopped |
| K3 | F2 + L005 +30, L015 +15 | normal 33.7 (M013, Cherthala), 12 / 3, 500; delayed stopped at 16:40, L138 64.9 at Angamaly |
| J2 | L005, L015, L019 -10, L223 +60 | normal stopped at 12:50, L033 48 min at Kayamkulam |
| J6 | K3 + L223 +60, S056 +15, L188 +35 | normal 41.4 (L089 at Cherthala, crossing L012), 9 / 1, 513; delayed 33.0, 10 / 1, 503 |
| **J7** | **J6 + L012 +40 (the final pack)** | **below** |

### Result (final pack J7; code 1446a52c; one run each)

The final pack proved on the normal day, the delayed day and four further disturbances (each
hold checked in the audit: the held train left 10-15.6 min late, K1 41.7 with the 20-min hold), beside the baseline and the
committed fallback F2 (96c5e1d7) under the same disturbances:

| Run | Finished, events | Longest wait (min) | Waits over 20 / 30 | Station calls over 10 / 20 / 30 | Overtakes / crossings (detector) | Reversals | Starters over 3 min late: Ernakulam Jn / the Central |
|---|---|---|---|---|---|---|---|
| baseline normal | 446/446, 0 | 31.1 (L089, Ernakulam Jn) | 15 / 3 | 83 / 11 / 3 | 484 / 3,481 | 12 of 12 | 29 / 25 |
| baseline delayed (K1 10 min at 06:50) | 446/446, 0 | 35.6 (M020, Balaramapuram) | 12 / 3 | 79 / 10 / 2 | 489 / 3,498 | 12 of 12 | 22 / 25 |
| F2 normal | 448/448, 0 | 30.1 (L015, Kayamkulam) | 12 / 1 | 80 / 10 / 1 | 491 / 3,501 | 12 of 12 | 27 / 25 |
| F2 delayed | 448/448, 0 | 32.7 (L223, Thrissur) | 10 / 2 | 73 / 8 / 2 | 482 / 3,519 | 12 of 12 | 18 / 27 |
| F2, M014 10 min at 19:15 | 448/448, 0 | 30.1 (L015) | 12 / 1 | 82 / 10 / 1 | 504 / 3,511 | 12 of 12 | 27 / 27 |
| F2, M012 10 min at 16:30 | 448/448, 0 | 30.1 (L015) | 9 / 1 | 79 / 7 / 1 | 484 / 3,510 | 12 of 12 | 24 / 23 |
| F2, K1 15 min at 06:50 | 448/448, 0 | 30.1 (L015) | 6 / 1 | 74 / 6 / 1 | 497 / 3,538 | 12 of 12 | 22 / 19 |
| F2, K1 20 min at 06:50 | 448/448, 0 | **64.8** (L161, Kollam, night) | 14 / 5 | 80 / 13 / 5 | 514 / 3,532 | 12 of 12 | 29 / 24 |
| **J7 normal** | **448/448, 0** | **26.2** (V002, before Kalavur) | **7 / 0** | 89 / 6 / 0 | **509** / 3,534 | 12 of 12 | 26 / 19 |
| **J7 delayed (K1 10 min at 06:50)** | **448/448, 0** | **35.8** (L161, Kollam, 23:07) | **10 / 2** | 79 / 9 / 2 | **495** / 3,501 | 12 of 12 | 30 / 24 |
| J7, M014 10 min at 19:15 | 448/448, 0 | 26.2 (V002) | 8 / 0 | 95 / 7 / 0 | 512 / 3,535 | 12 of 12 | 27 / 21 |
| J7, M012 10 min at 16:30 | 448/448, 0 | 31.9 (L159, Varkala) | 10 / 1 | 87 / 9 / 1 | 506 / 3,538 | 12 of 12 | 27 / 26 |
| J7, K1 15 min at 06:50 | 448/448, 0 | 37.6 (L006, Turavur) | 11 / 1 | 78 / 10 / 1 | 486 / 3,485 | 12 of 12 | 26 / 19 |
| J7, K1 20 min at 06:50 (left 41.7 late) | 448/448, 0 | 26.7 (L012, Thumpoly) | 9 / 0 | 83 / 9 / 0 | 474 / 3,502 | 12 of 12 | 23 / 20 |

Under the 20-min hold the fallback F2 fell apart in the evening (L161 64.8 min at Kollam, L024
38.8, L081 33.8; 14 / 5) where J7 kept 26.7 and 9 / 0. A sibling pair (J7 with L180, Shoranur-Kozhikode, 25 min later) gave the J7 days exactly
(normal 26.2, 7 / 0; delayed 35.8, 10 / 2). Station calls waiting over 10 min are a few more than in the baseline (89 against
83 on the normal day): more small waits, fewer long ones.

Every wait over 20 min in the final normal day: V002 26.2 (before Kalavur, 64 late: crossing
M068 on the coast single line in the morning), L056 26.0 (Varkala, M056 and S010), M068 24.9
(Kalavur, K1 19 late), L002 24.9 (Eraniel, V005 and M029), L172 21.9 (Chalakudi, S010 and V014),
M039 21.1 (Kayamkulam at 07:00, routes for M038 and M017), M032 20.1 (Neyyattinkara, V012). In the
final delayed day: L161 35.7 (Kollam at 23:07: M093 20 late, S043), L022 33.0 (Varkala, beyond a
28-min booked stand: S038, S049), L089 28.4 (Cherthala, V011, M013), L047 25.1 (Thiruvananthapuram
North, 35 late: M045, M109), M068 24.3 (Cherthala, L081 on the single section), L172 23.4, M039
21.1, L215 21.1 (its start at Shoranur: M144 24 late off the Nilambur branch), S002 20.4 (crossing
M068), M032 20.3.

**Dispatcher-side causes left (not changed; evidence in the trial audits):**
- The coast single line's three-station gridlock (above): a northbound train admitted into
  Kalavur with both of Mararikulam's roads holding southbound trains (`_escape_capacity`). Avoided
  by timing (L005 out of the morning hour); it is still there for other timings.
- The three-train crossing plans on the coast single line (`future_clearance`): a train is held as
  the "vacater" for an opponent not yet due (L085 at Thumpoly 28 min for L086, 26 min before
  L086's departure; L089 at Cherthala "escape section protected for L012"). Moving L009 20 min
  earlier took that crossing apart on paper; the pair with it did not finish within the targets.
- Kayamkulam's starters are held at their start for every express in the next quarter hour
  (L015, L019, L027, L105 at 10:30 on the delayed day).
- Locals overtaken by three or four late expresses in turn at Varkala and Kollam at night (L159,
  L161, L057), and the Angamaly local chain when the coast's expresses run late (L138 57-65 min in
  the runs with L223 at 08:05 and L015 moved).
- Ernakulam Jn starters over 3 min late: 26 on the normal day (29 in the baseline), mostly the D
  cabin leg and the throat; M063 on the delayed day (the leg, M078 26 late).

### What remains

- The coast single line is the day's weak place both ways of the clock: the morning crossing of
  V002, M068, K1 and V001 still costs V002 and M068 about 25 min every run, and the evening's
  crossings (L089, L012, M013, M075, L090) give the longest waits of several trials. L089 is now
  booked 48 min at Mararikulam (20:48-21:36) after L012's move; it ran within the targets in every
  final run but is the train to watch.
- Untried or not adopted: L009 -20 (above); L180 +25 (no effect on J7's days); L215 later (S011 at
  Shoranur on the delayed day, 21 min); L012 +40 on F2 alone was no better than F2.
- The day is chaotic: the same move set gave 26.2 and 41.4 min on the normal day with one train
  (L012) different. The figures above are one run each, under five disturbances.
- The main PC must re-make and install the day (448 services) before building.

## Known issues

- **Longest waits** since the retime after the yards (448 services, 1446a52c's code): 26.2 min
  normal (V002 before Kalavur), 35.8 delayed (L161 at Kollam); waits over 20 / 30 min 7 / 0 and
  10 / 2; see "The retime after the yards". Before it, after the retiming pass (446 services,
  re-laid map): 33.2 min normal (L045 at
  Kadakavur), 38.9 delayed (L138 at Angamaly); see "The retiming pass". Before it, on the re-laid
  map: 47.7 normal (day3). The waits pass had 33.6 / 39.4 on the old map; the 448-service day 60-61.
  With the south end's dispatcher fixes (next/tvc, not yet merged): 29.2 both days (L188 at
  its start), see "The south end of the coast".
- The dispatcher faults the waits pass left (stand-offs on the two single legs, Ernakulam's and
  Thiruvananthapuram's depot rakes, the Ernakulam Jn-D cabin leg booked as double line) are
  dealt with in "The dispatch pass" above; what remains is listed there.
- The planner books the new lines with a simple model (junction legs at fixed speeds, the ghat
  at its limits on line A's stretch, line B 12% longer); the day runs to it but some new
  trains run early or late against their booking by a few minutes.
- Overtakes on the new lines are few (Palakkad line 3-4, branches none): the branches are single
  with crossings only, and the Palakkad line's stations have few faced loops.
- The authored real-train times are a guide only: the planner moves new trains by up to 90
  minutes to fit them round the day's own.
- With the five lines on, the installed day (R101) no longer matches the railway: the main PC
  must make and install the new day before building.
- 22 of the day's own services end more than 30 minutes earlier or later than in R101 (holds
  re-planned on the changed railway); see the list above.

## Progress entry (for the lead to put at the top of docs/progress.md)

## 5 December 2026, morning - other PC: the new day, Kerala Round the Clock on the whole map (M5, rest/shoranur)
Branch `rest/shoranur` (local), from `route/rest-of-map` with the frames fix merged. Details:
`docs/new-day.md`. **READY for the main PC to make and install the day.**
- **The railway of the new day:** the five further lines on by default (one commit, `77739b25`);
  today's railway with `TRAIN_GAME_TODAYS_RAILWAY=1` or `Kerala.todays_railway()`. The test runner
  starts every test on today's railway.
- **The day: 448 services** (356 + 92): the 356 keep their ids and R101 departures where they
  can (263 unchanged, 93 moved, most by 5-15 min; K1 now 06:50), 18 more on the lines of the day,
  74 over the new lines: Palakkad line 42 (Kerala-Chennai/Bengaluru/north expresses over the
  Shoranur chord, Mangaluru/Kannur-Coimbatore/Chennai through Shoranur, Shoranur-Coimbatore
  MEMUs, the Ernakulam-Bengaluru Vande Bharat), Nilambur 16 (8 each way), Guruvayur 16 (8 each
  way), Ernakulam chord 22; 12 reversing calls (8 at Shoranur, 4 at Ernakulam Jn). Night ghat
  trains booked at 45 km/h, day at 65.
- **Authoring tools for several lines:** route rows over any lines, per-node directions,
  single-line blocks by station pairs, junction legs, time-of-day limits, reversing calls; the
  day's own trains planned first as before. `--check` REPRODUCED.
- **Dispatcher (guarded to the new railway, tests added):** a full-length express may run over
  the single leg into Ernakulam D cabin (room towards its own signal); the coast's own single
  lines keep their old rules (the several-lines rules jammed Ernakulam-Ambalappuzha).
- **Trials (native, no snapshots):** normal and delayed 448/448, 0 events; longest waits 60.7
  (L196 at Aluva) / 60.5 min (L188 at Angamaly); overtakes 538 / 539 (detector), crossings
  3,566 / 3,528. Tables in `docs/new-day.md`.
- **Main PC:** make both days with snapshots, verify, install, register 448 in
  `persistence/operating_days.gd`, `service-traffic.mjs`, `reseal-day.mjs --bootstrap`, full
  suite, build (commands in `docs/new-day.md`). Nothing seen rendered.
