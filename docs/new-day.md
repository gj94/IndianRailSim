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
#    (**Read K1's departure from the pack first:** it is 07:15, 26100, since the long-haul day. 24600 let the
#    hold end before K1 left, 24 Dec 2026: a run that looks accepted and disturbs nothing.)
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

## Running times from physics (7 December 2026, `next/physbook`)

The brief: the timetable builder's checks (`tools/tt_builder/check/`, `docs/tt-builder-check.md`,
brought in from `next/ttbcheck` file by file, not merged) found the shipped day booked faster than
its trains can run on a fifth of its runs. Book every run at the train's technical minimum plus a
recovery allowance, keep it general (no station named), clear the single-line meets and headway
conflicts the checks find, keep the same services and ids, departures where possible, and trial the
day and the delayed day against the day as it is (code b126a4ba, the R115 day).

### What the checks found, and why

`tools/check_day_pack.gd` runs the checks' instant checks (`quick.gd`) on a service pack: each
service's stops as calls (portal calls left out, platforms left to the dispatcher), as
`compare_shipped_day.gd` reads the shipped day. On the day as it was:

| | Day as shipped (A) | Re-authored (B) |
|---|---:|---:|
| Runs booked too fast (`run_too_fast`, error) | 779 | **0** |
| Runs with less than the 7 % margin (`run_no_margin`, info) | 2,142 | 163 |
| Single-line meets (`single_line_meet`, error) | 6 | **0** |
| Headway (`headway`, error) / slowed by a signal (`headway_checked`, warn) | 48 / 33 | **5** / 4 |
| Single line within a minute (`single_line_tight`, warn) | 7 | 2 |
| Stations full at times (`station_full`, warn) | 15 | 19 |
| Dwells 15 s or more short (`dwell_short`, warn) | 50 | 48 |

The planner (`path_planner.gd`) timed a train between stations at `RUNNING_SHARE` of the line speed
(0.927 on double line, 0.856 on single), scaled by a class factor (`PACE`: locals 0.96, mails 1.04,
superfasts 1.095, Vande Bharats 1.035) and a fixed start and stop allowance by class. That is right
on average (booked/minimum median 1.073) but not run by run: 579 of the 779 too-fast runs were
locals', 170 mails'. In the made day trains run at their minimum and wait at stations (the checks'
validation: actual/minimum median 1.000), so they lose time on those runs every day: in trial A only
62 % of the runs between stops were run within their booking, 73 h were lost on the runs, the mean
train ended 14.8 min late and only 31 % ended within 5 min. The six meets and most of the 48
headway conflicts came from the same timings: the planner kept trains apart by times that were
not the trains'.

### How a run is booked now

`tools/timetables/physics_booking.gd`, on when the day's `BOOKING` says so
(`tools/timetables/kerala_round_the_clock.gd`). For each run from one stop to the next (every station
passed on the way timed with it):

- **the train** is the one the sim runs (`sim/service_pack.gd build()`): its stock and rake, a
  booked family's mass, power, adhesion and top speed, its class speed cap;
- **the roads** are the quickest a train stopping or passing there can take, routed over the
  checks' road-level model of the railway (`network.gd`, `routing.gd`), read from whatever railway
  the sim builds (a grown map is timed the same way; the model must be of the railway planned on, or
  the authoring stops);
- **the minimum** is the checks' (`running.gd`): the train driven as `sim/automatic_control.gd`
  drives, from the booked departure (the two horn calls and the handle coming up) to its stand at
  the next stop, the station approach ceiling and the sim's own stop;
- **the booking** is the minimum times 1.07, spread over the run in proportion to it, rounded up to
  6 s (the pack's tenths of a minute carry it exactly). A run the model cannot route is timed as
  before and listed (none on this map); legs to and from the portals at the map's edges are timed as
  before (the model has no portal roads).

Dwells and booked holds are as before. 3,062 runs are worked out for the day; the planning took
135 s against 126 s without it (on a loaded PC).

**The allowance (7 %).** Real railways book a running time above the technical minimum: UIC leaflet
451-1 recommends running-time supplements of a few per cent of the running time for passenger
trains, rising with speed, and Indian Railways adds an engineering allowance per section and a
traffic allowance on the approach to busy junctions and terminals. The checks recommend the minimum
plus 7 %. On this day it is also about what a stop costs a train beyond its booking: the checks'
passenger model finds booked dwells 15-21 s short at 48 calls, and small shortfalls adding up to
30 s or more on about 240 services; 7 % of a typical run between stops (3-6 min) is 13-25 s, so a
train that overruns one dwell is back on time at the next stop. A share keeps it general: no
section or station gets its own allowance. The trials below show what it buys.

### What the planner does with it

The same planner, with settings that go with the booking (`BOOKING.planner`; all off for every
other day, and with them off and `BOOKING` empty the shipped pack is reproduced exactly):

- **Block signals** (`signal_headway`): a train following another the same way may not reach the
  sighting point of a block signal of the plain line before the train ahead's tail has passed the
  next signal (the checks' headway rule, from the booker's run profiles). Without it the 180 s
  headway at stations left 56 conflicts between them on the new timings.
- **One hold for a train ahead** (`hold_once`): a train held for one ahead the same way waits once,
  as long as keeps it behind that train over the rest of their common way, at its last call before
  the conflict. Before, it was held a minute at a time with a technical halt at each station: S047
  (Kerala Express) was booked 16 such halts behind L020 (53 min); technical halts in the day
  171 -> 110.
- **The Ernakulam Jn-D cabin leg** (`leg_margin_out`): a train runs out over the single leg two
  minutes after one has come in (it could leave as the other arrived; the checks count the meet
  until the other's tail is off the single line), and where the train coming in cannot stand
  before the leg, the one starting at Ernakulam Jn waits to start instead (`_leg_start`).
- A train the planner gives up on (unresolved) now keeps the times of the holds it is booked; before,
  its last hold was booked as a wait but not in its times (S047 in the first authoring: a technical
  stop with no time to stop in, its two runs there the only too-fast ones left).

### Retiming (MOVES and FREE in `kerala_round_the_clock.gd`)

On the new timings the planner shifted K1 to 07:11 (S015 now reached Ernakulam Jn 5 min sooner, just
ahead of it onto the coast single line), where the delayed day's hold at 24600 misses it; and it
booked L005 out at 06:34, ahead of K1, with 60 min at Turavur and 40 at Vayalar, the coast morning
that sets off the single line's gridlock. The moves:

| Train | Move | Why |
|---|---:|---|
| S015 (Shoranur-Tuticorin) | +5 | at Ernakulam Jn 06:53 again, behind K1's 06:50 |
| S014 | -2 | off the single line into Ernakulam Jn 06:47:30, so K1 can take it at 06:50 |
| L005 (own) | +73 (was +30) | planned from 07:08 behind K1, as in the shipped day (it leaves 07:34) |
| M063, M077, S045, S043 (start at Ernakulam Jn) | -3 each | out over the D cabin leg before the train coming in reaches D cabin |
| M101, S029, L115 (start at Ernakulam Jn) | +8, +10, +10 | out over the leg after the train coming in (S030, M064) is in |
| S048 (Kerala Express, New Delhi-TVC) | -10 | ran 2 min ahead of S007 from Thrissur to Aluva |
| S049 (TVC North-Chennai Central) | -30, and free | caught by V010 between Aluva and Thrissur after 24 min at Kottayam behind L116 |
| S052, S050, M126, M149 | free (planned around their fixed time, up to 30 min either way) | each behind or among a train of the day's own it may not pass |
| L081 (own, Ernakulam Jn-Alappuzha) | +45 | after the first trial (below): booked 48 min at Kumbalam with L005 standing there for L080, three stopping trains for two platform faces |
| L216 (Nilambur Road-Shoranur) | +70 | booked 65 min at Angadippuram to let M144 by on the branch; M144 stood 52 min at Melattur both days. Now behind M144, still into Shoranur at 22:05 |
| L180 (Shoranur-Kozhikode), L087 (own, Ernakulam Jn-Alappuzha) | +13, +26 | left 13 and 26 min sooner than in R115 and were held 29-45 min at Tanur and 37 min at Cherthala: back near their R115 times |

Trials of the move sets, authored side by side (`--trial`) and read with the checks before any day
was run: physics alone (p07): 2 / 5 / 56 (too fast / meets / headway, the two too-fast runs the
unresolved-times fault above); with the planner's rules (p07c): 0 / 9 / 22; with K1's two moves
(p07e): 0 / 6 / 14; the leg starters and the two superfasts (p07f, p07g): 0 / 2 / 10 and 0 / 1 / 5;
S049 -30 against +30 (p07h, p07i): 0 / 1 / 5 and 0 / 1 / 8; with L115 and S029 later and S048 -10
(p07j): 0 / 0 / 3; with L005 back at 07:08, and in every later set: 0 / 0 / 5. The planner's
unresolved conflicts: 23 in the shipped day, 12 now (S048, S049, and ten trains caught by a faster
one with no loop to stand in, as before).

The day as authored: same 448 services and ids, K1 at 06:50. 108 departures differ from R115: 55
by 5 min or less, 32 by 6-15, 15 by 16-30 and 6 by more (L216 +77, L063 +76, L081 +72, L215 +56,
L044 +52, L011 -35; L063 and L044 from Thiruvananthapuram Central's and L215 from Shoranur's
platforms, as the planner moves a start where a terminal is full). Booked holds 97.1 h at 705 calls
-> 122.7 h at 785 (the locals run their real time now, so more of them are overtaken: planned
overtakes 563 -> 608); technical halts 171 -> 110. Mean booked journey: locals 115 -> 122 min,
mails 265 -> 265, superfasts 272 -> 268, Vande Bharats 321 -> 330.

### Trials (native core, CPU, headless, no snapshots; this PC; one run each)

A is the day as it is on this branch (the R115 pack, code b126a4ba: its figures are the retime's
final J7 runs to the decimal); B the re-authored day (5c14a4d9). Delayed: K1 held 10 min at its booked
06:50 (`--delay=600 --delay-at=24600`; it left 10.1 min late both times). Lateness is against each
day's own booking; "runs within their booking" counts the runs between stops (not portals).

| | A normal | **B normal** | A delayed | **B delayed** |
|---|---|---|---|---|
| Finished, events | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 |
| Longest wait (min) | 26.2 (V002, Kalavur) | 35.7 (L033, its start at Kayamkulam) | 35.8 (L161, Kollam) | 47.5 (L195, Angamaly) |
| Waits over 20 / 30 min | 7 / 0 | 10 / 2 | 10 / 2 | 11 / 4 |
| Station calls waiting over 10 / 20 / 30 min | 89 / 6 / 0 | 64 / 9 / 2 | 79 / 9 / 2 | 60 / 9 / 3 |
| Unbooked waiting, all trains (h) | 89.2 | 86.6 | 90.6 | 87.3 |
| Late at the last call: mean / median / 90th percentile (min) | 14.8 / 11.4 / 31.8 | 13.7 / 8.4 / 33.3 | 15.0 / 11.5 / 34.3 | 13.8 / 7.6 / 34.1 |
| Ended within 5 / 15 min of booking | 31 % / 60 % | 40 % / 65 % | 31 % / 59 % | 41 % / 66 % |
| Late at every call, mean (min) | 10.0 | 9.0 | 9.7 | 9.5 |
| Runs between stops within their booking | 61.6 % | 68.2 % | 61.5 % | 68.0 % |
| Time lost on those runs (h) | 73.1 | 63.6 | 72.8 | 65.0 |
| Overtakes (places, overnight) / crossings (detector) | 509 (51, 116) / 3,534 | 554 (49, 145) / 3,579 | 495 (47, 102) / 3,501 | 556 (50, 132) / 3,577 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Starters over 3 min late: Ernakulam Jn / the Central | 26 / 19 | 25 / 27 | 30 / 24 | 31 / 20 |

Better: trains keep their booking (the median train ends 8 min late, not 11; four in ten within
5 min, not three), 8-10 h less is lost on the runs, the day is livelier (about 50 more overtakes),
and fewer calls wait over 10 min. Worse: the longest waits. On the normal day 10 / 2 over 20 / 30 min
is within the retime's targets (12 / 2) but the longest, 35.7, is not (about 33); on the delayed day
47.5 and 4 over 30 min are not (about 40, 3). The trains still lose 64-65 h between stops: most of
it is the dispatcher's waits at signals and slow routes, which no running time books.

Every wait over 20 min, B normal: L033 35.7 (its start at Kayamkulam: M007 and M069 overtake it
there; the plan books it 19 min at Ochira for them), L082 34.7 (Cherthala, beyond a 41-min booked
stand: an escape section kept for L007, M070 overtaking), V005 29.1 (Ernakulam Jn, crossing M071 and
L082, 77 min late by then), L024 24.7 (Kadakavur), L184 23.5, L195 22.4 and L188 21.1 (Angamaly,
overtaken by the evening's expresses), M084 22.5 (Ernakulam Jn's yard), L140 21.5 (Chalakudi),
S011 20.5 (Cherthala). B delayed: L195 47.5 (Angamaly: S006 25.6, M086 13.8), L022 38.1 (Varkala,
booked 17 min, then M020 and M072), M011 36.0 and L087 30.6 (Turavur, the approach to Vayalar kept
for M019, 64 late), M019 22.9, V001 22.3 and K1 22.1 (the coast single line's morning, K1 held),
M012 21.3, L026 20.3, S015 20.2, L090 20.1.

The trials of the move sets (normal / delayed; the quick checks were 0 / 0 / 5 for all):

| Run | Pack | Normal | Delayed |
|---|---|---|---|
| B1 | before L081's move | **stopped at 11:30**: L080 65 min at Aroor for a platform at Kumbalam (L081 booked 48 min there, L005 standing for L080); V002, 50 min late, then locked Shoranur's B cabin leg with M145 and L194 | stopped by hand at 12:50: 66.7 min (L080 at Aroor) |
| B2 | + L081 +45 | 448/448, 0; 52.2 (M144, Melattur); 17 / 5 | 448/448, 0; 52.2 (M144); 13 / 5 |
| B3 | + L216 +70 | 448/448, 0; 35.7 (L033); 15 / 3 | 448/448, 0; 47.5 (L195); 9 / 4 |
| **B4** | + L180 +13, L087 +26 (the pack) | **as B above** | **as B above** |
| 4 % | B2's moves, 4 % allowance | **stopped at 11:40**: V004 45 min on the coast single line (Ezhupunna, M007) | |
| 10 % | B2's moves, 10 % allowance | **stopped at 22:54**: S011 45 min; L143 58.5 at Aluva | |

The allowance on paper (the same moves, `--allowance`): 4 % booked 131.8 h of holds with 20
trains unresolved and K1 out at 07:04; 10 % 165.2 h with 21 unresolved and locals 11 min longer
on the way; 7 % 122.7 h with 12. Both others stopped their normal days (their moves were tuned for
7 %, so this is not a clean comparison, but nothing in them argued for another share).

### The retime pass on these timings (7 December 2026, evening)

After `route/junctions-and-kinks` (e0955442: the integrated timetable builder, its export choosing
platform roads by the shipped day's rule; the checks themselves unchanged) was merged in: `--check`
REPRODUCED, the quick checks as before (0 / 0 / 5), no sim change, so A and B stand. Brief: worst
waits no worse than A's, keeping B's gains. Candidates were authored side by side (`--trial`) and
run as normal and delayed days at once (up to 15 runs on this PC).

| Set | Moves on B | Normal | Delayed |
|---|---|---|---|
| R1-R3 | L033 +20, L082 +40, L022 +30; with L195 +60 (R2) or L195 -10, L188 +10 (R3) | R2: L195 32 min at its start; R3: L011 36.5 at Tanur, V010 26.6 at Kumbalam (stopped by hand at 19:40) | **all stopped at 16:17**: V008 45 min at Alappuzha, no platform at Tumboli (L086 booked 20 min there, L009, M009) |
| R4 | L033 +20, L082 +40, L022 -15 | 448/448, 0; 43.1 (L153 at its start at Thrissur, for V013); 13 / 4 | **stopped at 16:17**, as R1-R3 |
| **S1** (the pack, 73f9240e) | L033 +20 | 448/448, 0; 35.3 (L140 at Chalakudi); 12 / 4 | 448/448, 0; **32.7** (L188 at Angamaly); **9 / 1** |
| S5 | L033 +20, L082 +40 | as R4 to 15:50 (stopped by hand) | L149 40 min at Chalakudi by 15:40, as R1-R4 (stopped by hand) |
| S2-S4 | L033 +20 with L195 +60, L195 alone, or L195 -10 and L188 +10 | stopped by hand early: R2 and R3 had shown these evenings worse | |

The midday moves cleared their own waits (L082's and L033's in every normal run), but the
delayed day then stood on the coast single line in the afternoon: the plan there is unchanged,
the trains arrive at it differently. A planner rule was also tried and dropped: a train waiting to
cross another at the first station after its origin waits at its origin instead (the locals
booked 20-50 min at Tumboli and Kumbalam); it moved 39 departures, 17 of them by more than 30 min
(L011 +158, L005 and M075 +121), and gave 5 single-line meets in the checks.

Under the further disturbances (S1's pack, one run each; the retime after the yards had, on its
final pack J7: M014 26.2 / 8 / 0, M012 31.9 / 10 / 1, K1 15 min 37.6 / 11 / 1, K1 20 min 26.7 / 9 / 0):

| | M014 10 min at 19:15 | M012 10 min at 16:30 | K1 15 min at 06:50 | K1 20 min at 06:50 |
|---|---|---|---|---|
| Finished, events | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 |
| Longest wait (min) | 35.3 (L140, Chalakudi) | 35.3 (L140) | 44.5 (L149, Chalakudi) | 47.5 (M005, Kumbalam) |
| Waits over 20 / 30 min | 10 / 3 | 16 / 3 | 23 / 4 | 12 / 3 |
| Station calls over 10 / 20 / 30 min | 66 / 10 / 3 | 71 / 14 / 3 | 95 / 18 / 2 | 73 / 8 / 2 |
| Overtakes / crossings | 522 / 3,565 | 530 / 3,573 | 537 / 3,574 | 565 / 3,574 |

Result, A against the previous B (B4, 5c14a4d9) and the new B (S1, 73f9240e):

| | A normal | B normal | **new B normal** | A delayed | B delayed | **new B delayed** |
|---|---|---|---|---|---|---|
| Finished, events | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 |
| Longest wait (min) | 26.2 (V002, Kalavur) | 35.7 (L033, Kayamkulam) | 35.3 (L140, Chalakudi) | 35.8 (L161, Kollam) | 47.5 (L195, Angamaly) | 32.7 (L188, Angamaly) |
| Waits over 20 / 30 min | 7 / 0 | 10 / 2 | 12 / 4 | 10 / 2 | 11 / 4 | 9 / 1 |
| Station calls over 10 / 20 / 30 min | 89 / 6 / 0 | 64 / 9 / 2 | 68 / 11 / 4 | 79 / 9 / 2 | 60 / 9 / 3 | 68 / 8 / 1 |
| Unbooked waiting, all trains (h) | 89.2 | 86.6 | 87.9 | 90.6 | 87.3 | 88.2 |
| Late at the last call: mean / median / 90th pct (min) | 14.8 / 11.4 / 31.8 | 13.7 / 8.4 / 33.3 | 13.5 / 8.9 / 32.9 | 15.0 / 11.5 / 34.3 | 13.8 / 7.6 / 34.1 | 13.7 / 7.8 / 35.2 |
| Ended within 5 / 15 min of booking | 31 % / 60 % | 40 % / 65 % | 40 % / 65 % | 31 % / 59 % | 41 % / 66 % | 40 % / 65 % |
| Runs between stops within their booking | 61.6 % | 68.2 % | 68.5 % | 61.5 % | 68.0 % | 67.8 % |
| Overtakes / crossings (detector) | 509 / 3,534 | 554 / 3,579 | 527 / 3,584 | 495 / 3,501 | 556 / 3,577 | 559 / 3,566 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |

The delayed day now meets A's (32.7 min, 9 / 1 against 35.8, 10 / 2); the normal day does not
(35.3, 12 / 4 against 26.2, 7 / 0), nor do the further disturbances (K1 15 and 20 min: 44.5 and
47.5). B's gains are kept: four in ten trains end within 5 min of their booking (three in A), the
too-fast runs stay at 0, the checks' meets at 0 and headways at 5, overtakes 527-559 (495-509 in A).

Every wait over 20 min, new B normal: L140 35.3 (Chalakudi, an on-time local overtaken by the
evening's expresses), L082 34.7 (Cherthala), L026 31.2 (Kadakavur), L225 31.0 (Angamaly), V005
29.1 (Ernakulam Jn), S010 27.4 (Mararikulam), L024 25.3 (Kadakavur), M007 24.1 (Kayamkulam),
L195 23.8 and L184 23.6 (Angamaly), M084 22.5 (Ernakulam Jn's yard), L057 20.8 (Kollam). Delayed:
L188 32.7 (Angamaly), L026 27.8, M101 26.6 (Kayamkulam), L011 23.0, V001 22.3, M010 22.2, L057 22.2,
K1 22.1, S015 20.2.

What the pass showed: on these timings the long waits are almost all locals held for expresses at
stations the plan does not book them at (Angamaly, Chalakudi, Kadakavur, Kayamkulam's starters),
or the coast single line standing when a train arrives late. A move clears its own wait and, as
often as not, sets off another (L082's and L022's moves cleared the normal day's midday but stood
the delayed day on the coast at 16:17 in every run with them). A move set can only be judged over
several disturbances, and near-identical packs still differ by about 10 min in their longest wait.

### The floor mode (7 December 2026, night)

The replace booking changes every run (runs the old planner booked slower than minimum + 7 % got
faster too), so the whole day moved under the moves A was tuned on. The least invasive form:
`BOOKING.mode = "floor"` (`physics_booking.gd mode`, `path_planner.gd _floor_times`) books each
station at the later of the planner's own time (the share of line speed) and the technical minimum
plus 7 %, so only runs booked faster than the train can run them are lengthened; everything after a
lengthened run moves by as much, everything else is as R115 booked it. Too-fast runs are 0 by
construction. It starts from R115's MOVES and FREE (the replace pass's moves dropped).

On paper (authored side by side; quick checks too fast / meets / headway; departures against R115;
M060's departure crosses midnight and counts as one of the changed):

| Variant | Planner rules | Moves on R115's | Unresolved | Booked holds | Quick checks | Departures changed (over 30 min) |
|---|---|---|---:|---:|---|---|
| A (R115) | | | 23 | 97.1 h | 779 / 6 / 48 | |
| replace, S1 (the pack) | all three | the replace pass's | 12 | 122.3 h | 0 / 0 / 5 | 108 (6) |
| F0 | none | none | 50 | 139.8 h | 0 / 13 / 82 | 85 (9) |
| F1 | all three | none | 15 | 154.7 h | 0 / 5 / 22 | 93 (13) |
| F2 | all three | L005 07:08 | 16 | 156.6 h | 0 / 8 / 22 | 92 (11) |
| F3 | all three | L005 07:08, L223 09:15 | 15 | 154.8 h | | 91 (11) |
| F4 | block signals, D cabin | as F3 | 48 | 132.7 h | 0 / 14 / 84 | 98 (8) |
| F5 | D cabin only | as F3 | 48 | 127.1 h | 0 / 12 / 77 | 103 (8) |

The floor is not less invasive in the plan: the start shifts and holds of every later train change
as soon as some earlier runs are longer, so 85-103 departures move against R115 (108 with replace),
and the locals end up slower than with either timing (mean booked journey 128-130 min against 115
in R115 and 122 with replace), because each run takes the slower of the two. With the planner's
rules the plan books single holds of up to 107 min (L186 at Karukutty, F3); without the one-hold rule
(F0, F4, F5) about 50 trains are given up on (the station headway rule then holds a train arriving
too close at that same station, which does not part them).

The trials (one run each):

| Variant | Normal | Delayed |
|---|---|---|
| F0 | 40.5 min by 09:20 (L134 at Angamaly, S014 25.5 at Cherthala): stopped by hand | 34.1 by 09:10 (S014 25.5): stopped by hand |
| F1 | 46.4 by 13:00: L186 43 at Angamaly (booked 106 min there) with V004, L136, L148, M123 queued behind it at Koratti and Karukutty, L066 34.6, V003 32.4: stopped by hand | 60.1 by 13:00 (L186 58): stopped by hand |
| F2 | **stopped at 09:40**: S002 45 min; the coast single line stood (M005 48 at Kumbalam, L004 41 at Aroor) | **stopped at 09:40**, the same |
| F4 | 37.5 by 08:50 (V001 33.6 at Kumbalam): stopped by hand | 37.8 by 08:50: stopped by hand |
| F5 | 49.1 by 12:30 (M027 43.6 at Kuzhithurai, S018 37.9 at Eraniel: the Nagercoil single line): stopped by hand | 61.1 by 09:50 (L134 55 at Angamaly): stopped by hand |

The further disturbances (M014, M012, K1 15 and 20 min) were started for F0, F1 and F2 and stopped
with their normal and delayed days. No floor variant came near A; each stood or nearly stood a single
line or the Angamaly stretch before noon. The floor stays in the code as a setting (`BOOKING.mode`); the day keeps the
replace booking (S1).

### What remains

- **The floor mode** (above) did not help: every variant stood or nearly stood a single line or the
  Angamaly stretch before noon.
- **Not ready to re-make** (after the retime pass, S1, 73f9240e): the delayed day is as good as A's,
  the normal day is not (35.3 min, 4 waits over 30 against 26.2, 0), and K1 held 15 or 20 min gives
  44.5 and 47.5 min. What is left is the Angamaly and Chalakudi evening (L140, L225, L195, L184, L188:
  on-time locals held 20-35 min for expresses), L082's long stand at Cherthala, Kadakavur (L026,
  L024), and the coast single line when K1 is held longer.
- The dispatcher holds an on-time local for an express well behind it (L195 for S006 and M086,
  L180 for V010 and M138 in B2): the plan books those overtakes elsewhere or not at all. A
  dispatcher question, not a timetable one.
- The checks' 5 headway conflicts left (10-60 s: S048 and S049, which the planner gives up on, and
  V013 behind L226) and 163 runs a little inside the 7 % margin (the checks' routing of a call
  differs from the booker's by a road, or a train booked on another family's timings).
- Six departures move more than 30 min from R115 (above); L063 and L044 now leave the Central an
  hour later, for its three platforms (`TERMINALS`).
- Dwells are as before: the checks' passenger model finds 48 calls 15-21 s short. The allowance
  absorbs them; booking them from the model is the next step of the same kind.

### Where the planner books overtakes (8 December 2026, night, `next/overtakes`)

The brief: find what in the planner's placement of overtakes gives long or badly placed holds on
the physics timings, and fix it generically (a setting of `BOOKING.planner` each, off by default;
no station, train or line named). Paper figures are against the physics day as authored (S1's pack,
`b0` below: 122.3 h of booked holds at 783 calls, 12 unresolved, quick checks 0 / 0 / 5).

**What was found.**

- **Every departure of this day is fixed** (`round_the_clock_fixed_departures.json` plus MOVES, slots
  `[0]`), so the slot cost in `_choose` (the pass bonus, the budget, `LONG_STAND`) decides nothing
  except for the five FREE trains: each train has one attempt, and its holds are whatever the
  conflict-by-conflict resolution in `_attempt` books. A tighter `LONG_STAND` changes nothing here.
- **The planner and the dispatcher do not agree on what a loop is.** The planner passes a train at
  any station with a second road and a face (`_holdable`), which at a two-road double-line station
  is the other line's main. The dispatcher, deciding at a station whether a faster train catches a
  slower one before the next loop (`priority_dispatch.next_loop`), only counts stations with three
  platform roads or more (or every road serving both ways). 60 of the plan's 604 overtakes were at
  such stations: Karukutty 12, Ollur 6, Wadakkanchery 5, Feroke 5, Vallikunnu, Kalamassery,
  Pudukad, Parappanangadi 4 each... In the trials the dispatcher held those locals, unbooked, at the
  station before (Angamaly for Karukutty, Chalakudi for Ollur): L225, L195 and L184 were booked
  12-14 min at Karukutty and waited 23-31 min at Angamaly; L140 was booked 11 min at Ollur and waited
  35 min at Chalakudi, where the dispatcher's next loop is Thrissur.
- **Holds only grow.** A hold booked for a later conflict stays when an earlier hold, booked after
  it, makes it pointless: L045 was booked 15 min at Murukkampuzha for M041 and V001, then 12 min on
  the main at the halt before (Perunguzhi) because Murukkampuzha's loop was full, then 53 min at
  Kadakavur for the same trains and four more, keeping all three (80 min).
- **The hold for a train that catches this one can be booked where their ways have not yet met.**
  M149 was booked 59 min at Kayamkulam for V010, which catches it beyond Ernakulam after the two have
  run there by different lines.
- **Running on between the trains of a flight is already what the planner does**, and the station
  it picks is already the cheapest for one conflict: for a train that catches this one, `_hold_node`
  takes the latest loop before the catch that both pass, and the stand needed there (the faster train's
  departure plus the clearance, less this train's) only shrinks from one loop to the next, since the
  faster train gains on the way. A train stands for a whole flight only where the next train of the
  flight would catch it before the next loop.
- **Unresolved "caught" trains** (L218, L220, L222, L226, L064, L070, L053...): mostly a branch or
  terminal train joining the main line just ahead of an express with no loop before the catch. The
  planner gave up and booked them as they were (V013 behind L226 is one of the 5 headway conflicts).

**The settings** (`path_planner.gd`; `kerala_overtakes.world_stations` now carries each station's
`pass_loop`, read only by the first):

| Setting | Rule |
|---|---|
| `dispatch_loops` | a train is passed only at a station the dispatcher treats as a loop; where there is none between its start and the conflict, as before (and the attempt remembers that it fell back there) |
| `caught_start` | a train caught before any station where it could be passed, by a train that does not pass its start, starts later, behind it (up to 20 min) |
| `shared_run_holds` | the hold for a train that catches this one only on the way both run together up to the conflict |
| `fresh_holds` (a priority) | for trains ranked below it, a hold for a train that catches it drops the holds booked further on; planned both ways and the cheaper kept if it starts at the same time |
| `ahead_margin` (s) | a slower train keeps this much more ahead of a higher-ranked one |

On paper (quick checks too fast / meets / headway; departures against S1's pack):

| Variant | Booked holds | Holds over 30 / 45 min | Unresolved | Quick checks | Services with other times |
|---|---:|---|---:|---|---:|
| b0 (S1's pack) | 122.3 h | 16 / 6 | 12 | 0 / 0 / 5 | |
| `ahead_margin` 120 s | 227.7 h | 105 / 65 | 45 | 0 / 20 / 31 | |
| `shared_run_holds` | 122.0 h | 15 / 5 | 12 | 0 / 0 / 4 | |
| `dispatch_loops` | 128.9 h | 22 / 10 | 13 | 0 / 2 / 5 | 97 |
| `caught_start` | 124.5 h | 18 / 7 | **4** | 0 / 0 / **4** | 22 |
| `fresh_holds` (every train) | 116.2 h | 18 / 8 | 9 | 0 / 1 / 7 | K1 to 07:11 |
| `fresh_holds` 50 (locals) | 119.1 h | 17 / 5 | 11 | 0 / 0 / 9 | 26 |
| `fresh_holds` 50 + `caught_start` | 120.2 h | 18 / 6 | 4 | 0 / 0 / 9 | 39 |

`ahead_margin` at 120 s keeps every local further from every express on every line, the single lines
included: it is far too blunt and was dropped. `fresh_holds` does what it says for the train in hand
(L045 80 -> 32 min) but the changed plans move the trains planned after it: with every train, the
expresses' new plans pushed K1 to 07:11; with locals only, L047 starts 27 min later at the Central and
takes the platform S047 (Kerala Express, planned after the locals) needs, which is then given up on
with a start 69 min late and 4 headway conflicts. It stays off.

**Trials** (native core, one run each; on the dispatcher as it was at 9fa2e0b9, before the rules
`overtake_loss` and `crossing_outsider_wait`):

| | B normal (S1) | **dispatch_loops normal** | B delayed (S1) | **dispatch_loops delayed** |
|---|---|---|---|---|
| Finished, events | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 |
| Longest wait (min) | 35.3 (L140, Chalakudi) | **26.3** (M119, Karakkad) | 32.7 (L188, Angamaly) | 37.0 (L022, Varkala) |
| Waits over 20 / 30 min | 12 / 4 | 15 / **0** | 9 / 1 | 17 / 1 |
| Station calls over 10 / 20 / 30 min | 68 / 11 / 4 | 61 / 10 / 0 | 68 / 8 / 1 | 60 / 12 / 1 |
| Unbooked waiting (h) | 87.9 | 86.1 | 88.2 | 87.0 |
| Ended within 5 / 15 min | 40 % / 65 % | 43 % / 64 % | 40 % / 65 % | 38 % / 62 % |
| Overtakes / crossings | 527 / 3,584 | 521 / 3,591 | 559 / 3,566 | 558 / 3,574 |

With the plan booking its overtakes where the dispatcher makes them, the Angamaly and Chalakudi
evening is gone on both days (no wait over 20 min there but L223, 21.8 min at Angamaly on the delayed
day), and the normal day has no wait over 30 min; but there are more waits of 20-30 min elsewhere (the
coast single line, Kazhakuttam, Mayyanad, Varkala), and the delayed day is worse (L022 37 min at
Varkala for S006, the coast at Kalavur and Alappuzha). caught_start alone (`cs`) was stopped at 15:50:
L149 40 min at Chalakudi for M121, the same next-loop pattern, 43.7 and 40.2 min.

The dispatcher agent found the same cause from the other side (its notes of 00:15-01:30): the
dispatcher's next loop has three roads or more, so seen from Chalakudi the next loop is Thrissur, and a
local held there is held for every faster train due within its whole wait budget. Its rule
`overtake_loss` (cb40bc23) holds a local only as long as the follower would lose before the next place
it could pass, a booked stand of 3 min or more at a two-road station counting. The two are
alternatives: with `overtake_loss` the plan's overtakes at two-road stations are kept to, and
`dispatch_loops` (which moves them away, re-times 97 services and costs 6.6 h more of booked holds and
2 meets on the D cabin leg) is not needed for this.

On the merged code (`next/physbook` 7d2f2b48: `overtake_loss` and `crossing_outsider_wait` on), one run
each, against the lead's O1 (S1's pack on the same code) where it had got to:

| Pack | Normal | Delayed | K1 held 15 min |
|---|---|---|---|
| `dispatch_loops` (dlx) | stopped at 16:40: 33.2 (S017 32 min at the Central's depot access; K1 22 on the Nagercoil line) | stopped at 13:10: 37.5 (L006 32.5 at Aroor, L019 28 at Kayamkulam, M005 27 at Kalavur) | |
| `caught_start` + `shared_run_holds` (cssr: 124.2 h, 5 unresolved, quick checks 0 / 0 / 4, 23 services re-timed) | 448/448, 0; 31.1 (L006, Aroor); over 20 / 30: 6 / 1; calls over 10 / 20 / 30: 62 / 4 / 1; 81.6 h unbooked; 40 % within 5 min; 539 overtakes | 448/448, 0; 40.2 (L027, Kayamkulam, behind M132); 8 / 2; 70 / 6 / 2; 86.4 h; 38 %; 538 overtakes | stopped at 12:30: 30.2 (S015 and K1 20.5) |
| S1's pack (the lead's O1) | 36.0 by 18:20 (18.9 by 12:50) | 27.6 by 18:20 | 448/448: 33.8 |

**Result: no planner setting is trial-proven; all stay off and the pack is unchanged** (`--check`
REPRODUCED on the merged code). The settings that tidy the plan (`caught_start`, `shared_run_holds`) do
what they should on paper, but the 23 services they re-time move the coast single line's morning
(L006 31 min at Aroor by 11:50 on the normal day, where O1 had nothing over 19 min by 12:50, though O1 then reached 36.0 by 18:20) and the
evening behind M132 (L027 40 min at Kayamkulam on the delayed day): a re-timing anywhere moves the day,
and single runs swing by ten minutes for small changes, so a paper gain of this size cannot be shown
by trial in one night (cssr's counts of long waits are the lowest of the night, 6 / 1 and 8 / 2 against
A's 7 / 0 and 10 / 2, but its longest waits, 31.1 and 40.2, are not A's). `dispatch_loops` removes what it was meant to (the Angamaly and Chalakudi
evening) on the old dispatcher, but `overtake_loss` does that in the dispatcher without moving 97
services, and on the merged code dispatch_loops was worse on both days.

What remains, for the planner:
- The plan's longest stands are of the phase-1 trains planned after the day's own locals, which may not
  pass a train planned before them (`overtake_earlier`): M132 (Palaruvi Express) is booked 75 min at
  Kadakavur and 101 min in all behind L027, L057 and L159; M143 54 min at Kazhakuttam behind L162. In
  the delayed trial L027 then waited 40 min at Kayamkulam for M132. Planning those mails among the
  day's own (by precedence, not by phase) would let them pass the locals.
- `fresh_holds` is right for the train in hand (stale holds dropped: L045 80 -> 32 min) but its changed
  plans move the trains planned after it; tried only on paper.
- S048 and S049, which the planner gives up on, are the 4-5 headway conflicts left.

### The dispatcher's holds for an express behind (8 December 2026, `next/dispatchplan`)

The brief: on the physics day the dispatcher held on-time locals 20-35 min (47.5 in one delayed run)
for expresses well behind them, where the timetable books those overtakes elsewhere. Find the
decision, explain the cases, reproduce them small, fix it generally, and prove it on both days.

**Where it is decided.** All in GDScript; the native core only speeds up the arrival estimates.
`sim/priority_dispatch.gd`: `conflict` decides whether a train at a station (from `scan`) or
approaching one (from the route setter's platform choice) is held for a follower, `maintain`
keeps or drops a hold. With Predictive V2 on, `conflict` first asks V2's plan for the train
(`sim/overtake_solver.gd`, made by the workers every 5 s): "pass here" holds it, "follow" or a pass
at a later station does not. When V2 has no plan for the train, Classic's test decides, and that
is common: V2 drops a train's plan whenever one of the followers within 30 km cannot be paired
with it, a newcomer appears, or the plan expires (15 s). Classic holds the train for a
higher-priority follower due within 4 min, or, when the follower "would catch it before the next
loop", for as long as the train's whole hold budget at one station (`precedence.gd`: 60 min for a
local, 40 for a mail, 20 for a superfast). The next loop is the next station with three roads or
more. The estimates are each train's top speed times 0.85 plus its booked dwells
(`dispatch_prediction.gd`), not the booked times.

**Why the plan and the dispatcher disagree.** The planner counts a two-road station of the double
line as a passing place: its crossovers let a local stand on the other line's road while the
express runs through on its own (`kerala_overtakes.world_stations`, roads usable both ways). It
books the overtake there as a stand of the local: L140 12 min at Ollur, on road 1 (the northbound
road), for M086 and M010; L184, L195, L225 at Karukutty. The dispatcher knows only loops of three
roads, so from Chalakudi southbound the next loop is Thrissur (30 km, 40 min for the local with
its stops), from Angamaly it is Chalakudi, from Kazhakuttam northbound Murukkampuzha (50 min).
Every express within the hour "catches" the local before that loop, so the local is held for it
with the 60-min window; when it has passed, the next express is held for in the same way. The
physics timings are not the cause: the dispatcher does not look at them, nor at where the plan
books an overtake; the new day simply books more locals to be overtaken at two-road stations.

A diagnostic run of the physics day (S1's pack, the dispatcher's hold decisions logged; the run
identical to S1) gave the cause of every long wait the brief lists:

| Wait (S1) | Held at | For (distance behind when the hold was made) | Decided by | The plan books the overtake at |
|---|---|---|---|---|
| L140 35.3 | Chalakudi | M086 13 km (on time), M010 11 km (16 late), S006 | Classic, 60-min window, next loop Thrissur | Ollur (12 min stand) for M086 and M010, Vadakkancheri for S006 |
| L225 31.0 | Angamaly | M020 13 km (31 late; first V2's plan, a 14-min stand), S049 14 km, V010 23 km | V2 once, then Classic 60 min, next loop Chalakudi | Karukutty for S049, Chalakudi for V010 |
| L195 23.8 | Angamaly | M086 10 km, M010 9 km | Classic 60 min, next loop Chalakudi | Karukutty for both |
| L184 23.6 | Angamaly | M127 9 km, S018 9 km | Classic 60 min | Kalamassery for M127, Karukutty for S018 |
| L188 32.7 (delayed) | Angamaly | V010 23 km, S049 6 km, M020 9 km | Classic 60 min | Kalamassery for S049, Karukutty for V010 |
| L026 31.2 | Kazhakuttam | V012 11 km, S008, M054 (normal); five in turn (delayed) | Classic 60 min, next loop Murukkampuzha (50 min away) | Kazhakuttam for V012 and S008 (16 min), Murukkampuzha for M054 |
| L024 25.3 | Kadakavur | S030 15 km, M012 18 km | Classic 60 min, next loop Varkala | Kadakavur for both (15 min) |
| L082 34.7 | Cherthala | S004 18 km, M070 24 km (after 15 min for an escape section kept for L007) | Classic 60 min, next loop Vayalar | its booked 41-min stand there, for others |
| K1 22.1 (delayed) | Ezhupunna | V001 6 km | Classic 60 min | |

So on the double line north of Ernakulam the dispatcher held locals one or two stations before the
two-road station the plan books, and on the others (Kazhakuttam, Kadakavur) where the plan books it
but for longer and for more expresses than booked, one after another.

To the morning of the normal day the run had made 238 local holds with the 60-min window, 71 mail
holds with the 40-min and 190 superfast holds with the 20-min (most remade each scan while they
lasted), against 250 V2 "pass" holds.

**Reproduced small** (`tests/test_overtake_booked_stand.gd`): Chalakudi to Thrissur with L140's and
M086's booked times from the day. Without the rule, in Classic, the local is held 14 min at
Chalakudi and then stands its 12 min at Ollur; the express reaches Thrissur at the same time
either way (18:22:35): the hold bought it nothing.

**The rule (`overtake_loss`, dispatch_engine rules, on).** In Classic's test (and so in V2's
fallback):

- the place the train could next be passed (`passing_place`) is the next loop or, before it, a
  call of the train's own with a booked stand of 3 min or more at a station with a second road its
  direction can run through: where the timetable books the overtake;
- the time to it is the estimate or the train's booking from its departure here, whichever is
  longer (the runs are booked from the trains' own physics);
- what the follower would lose behind the train before that place is the train's time to it plus
  its clearance into it, less the follower's time to it (0 if the train is clear first);
- the train is held for the follower at most as long as that loss times the priorities' weight
  (the forecast comparison's, `(10 + follower) / (10 + train)`: 1.6 for a mail over a local, 2.1 a
  superfast, 2.6 a Vande Bharat), between the 4 min look-ahead and the hold budget. A hold the
  follower can no longer make in that time is dropped (`maintain`, as before for the 4 min window).

No station, train or line is named; nothing changes in the interlocking, the crossing rules or V2's
own plans. The second test keeps the case it must not lose: with no booked stand before Thrissur and
the express four minutes behind at Chalakudi, the local is still held there.

**Also fixed**: the forecast's departure-horn allowance (`dispatch_forecast_input.gd`) subtracted the
world's running time from a clock-time cue, so a journey not begun at 00:00 saw a train sounding its
horns as leaving hours later, and V2 made absurd gains (60,557 s saved for an express in the test
world started at 17:00). The trials start at 00:00 and are unchanged; games started later are not.

### Trials of the rule

Native core, CPU, headless, no saved states; one run each (single runs of the same pack differ
by about 10 min in their longest wait). B is the physics day (S1's pack), A the R115 day. Controls:
the S1 runs (the diagnostic run of this branch reproduced S1 exactly until stopped at 19:10) and,
for A, A0: this branch with the rule off (`--disable-rule=overtake_loss`), identical to the lead's
A to the decimal. Commit cb40bc23.

B (the physics day):

| | S1 normal | **rule** | S1 delayed | **rule** | S1 M014 | **rule** |
|---|---|---|---|---|---|---|
| Finished, events | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 |
| Longest wait (min) | 35.3 (L140, Chalakudi) | 36.0 (L191, its start at Ernakulam Jn) | 32.7 (L188, Angamaly) | 27.6 (S018, Eraniel) | 35.3 (L140) | 36.0 (L191) |
| Waits over 20 / 30 min | 12 / 4 | **7 / 1** | 9 / 1 | **9 / 0** | 10 / 3 | **6 / 1** |
| Station calls over 10 / 20 / 30 min | 68 / 11 / 4 | 69 / 5 / 1 | 68 / 8 / 1 | 71 / 7 / 0 | 66 / 10 / 3 | 59 / 4 / 1 |
| Unbooked waiting (h) | 87.9 | 89.0 | 88.2 | 81.1 | 85.2 | 85.1 |
| Late at the last call: mean / median / 90th (min) | 13.5 / 8.9 / 32.9 | 14.4 / 8.4 / 35.5 | 13.7 / 7.8 / 35.2 | 13.0 / 7.0 / 31.4 | 13.2 / 8.3 / 32.4 | 13.6 / 7.9 / 33.1 |
| Ended within 5 / 15 min | 40 % / 65 % | 39 % / 64 % | 40 % / 65 % | 43 % / 67 % | 40 % / 67 % | 41 % / 66 % |
| Time lost on the runs (h) | 63.9 | 69.8 | 62.2 | 62.9 | 62.2 | 66.1 |
| Overtakes / crossings | 527 / 3,584 | 570 / 3,590 | 559 / 3,566 | 542 / 3,548 | 522 / 3,565 | 538 / 3,568 |

The evening at Angamaly and Chalakudi and the long stands at Kadakavur and Kazhakuttam are gone in
all three. L191's 36 min is a start at Ernakulam Jn behind the D cabin leg and the depot routes, not
an overtake. The trains lose a few more hours on the runs (expresses now follow locals to the booked
place), and the normal day's mean lateness is 0.9 min worse; its median and the delayed day's
figures are better. The lead's runs with this rule and crossing_outsider_wait (O1, 7d2f2b48): K1
held 15 min 33.8 / 7 / 1 (S1 44.5 / 23 / 4), K1 held 20 min 29.2 / 11 / 0 (S1 47.5 / 12 / 3).

A (the R115 day):

| | A0 normal (rule off) | **rule** | A delayed | **rule** |
|---|---|---|---|---|
| Longest wait (min) | 26.2 (V002, Kalavur) | 35.9 (L002, Kollam) | 35.8 (L161, Kollam) | 30.5 (M027, Parassala) |
| Waits over 20 / 30 min | 7 / 0 | 14 / 2 | 10 / 2 | **5 / 2** |
| Station calls over 10 / 20 / 30 min | 89 / 6 / 0 | 77 / 13 / 1 | 79 / 9 / 2 | 59 / 4 / 1 |
| Unbooked waiting (h) | 89.2 | 88.3 | 90.6 | 80.9 |
| Late at the last call: mean / median / 90th (min) | 14.8 / 11.4 / 31.8 | 15.2 / 10.7 / 36.8 | 15.0 / 11.5 / 34.3 | 13.6 / 10.0 / 32.2 |
| Ended within 5 / 15 min | 31 % / 60 % | 33 % / 62 % | 31 % / 59 % | 31 % / 62 % |
| Overtakes / crossings | 509 / 3,534 | 472 / 3,504 | 495 / 3,501 | 470 / 3,489 |

The delayed A day is better throughout; the normal A day is worse in its long waits. There the rule
changes the coast's order before 06:50 (K1 leaves on time, not 5.9 min late) and V001 then stands
30 min at Mararikulam for the single line (S002), a knock-on; and several locals stand 20-30 min
for expresses one after another, each hold within its own window (L225 29 min at Chalakudi for M149,
V010 and M020; L012 25 min at Haripad for V012, 29 km behind, window 18 min), and L002 28 min at
Kollam on a 4-min hold kept while V012 stood (a hold the rule does not touch). Overtakes fall by
30-40 on A (B: up). Not ready to call A "not worse": the brief's condition holds on the delayed day
only.

Tried and set aside (not committed):
- the window counting the stand already made at the station (`overtake_loss_total`), so that a
  second and third follower must justify the whole stand: its first runs did not separate it from
  the rule within one run's noise (A: the same morning; B normal: L019 28 min at Paravur on a route
  conflict with K1); patch kept in the worktree's `.local/scratch`;
- on V2's side, its "follow" alternative ending at the next place the express could pass
  (`overtake_solver.compare_orders`): V2 made few of the long holds (L225's first), so it was not
  trialled to the end.

What remains: on A the per-follower window allows chains of holds; a cap on the whole stand at a
station (as tried above) or weight 1 for a follower well behind are the next things to trial, over
several runs each. `test_lively_dispatch` prints a script error from `line_frames.tracks_beyond` on
its synthetic world (no `scenery.route`), older than tonight; the test passes.

### Single lines and crossings (8 December 2026, night, lead)

The lead's part of the overnight pass: single lines, crossings and robustness to delay, then the
integration of the three branches. Trials with two new tools (d4d24b7b): `tools/day_trials.sh`
(author a pack with the checks' instant checks; run the normal, delayed and disturbance days in the
background, each in its own user folder; `TRIAL_ARGS` passes extra arguments such as
`--enable-rule=` or `--disable-rule=` to every run) and `tools/day_trial_report.py` (the A-against-B
table, every long wait with the dispatcher's reasons, long waits so far in running trials). The
days: normal; delayed (K1 held 10 min at its 06:50 departure); M014 held 10 min at 19:15; M012 held
10 min at 16:30; K1 held 15 and 20 min at 06:50.

**Planner settings (6131c0b2, all off; the pack reproduces with them off).** In `path_planner.gd`:
`crossing_margin` (how long a single-line block stays protected for the opposing train; 60 s as
before), `single_face_limits` (count stopping trains against the faces at single-line stations, as
`face_limits` does on the double line), `single_stand_cap` (a crossing wait longer than the cap is
taken at the train's last call before the single line, or as a later start; never a fixed
departure). On paper against S1 (0 too fast / 0 meets / 5 headway, 12 unresolved, 122 h booked
holds): margin 180 s gave 23 meets and moved K1 to 07:10; margin 90 s 4 meets and 146 h; face limits
alone moved K1 to 07:18; the cap at 15 min 25 meets. Only the cap at 30 min was mild (2 meets, 126 h,
16 departures moved). Its trial (V5) was stopped at 14:30-14:50 on every day, negative: the cap moved
a long crossing stand to another single-line station (L082 then 30 min at Kumbalam; M071 34-38 min
before Kumbalam on the delayed and K1 15 days); K1 20 unchanged (M005 47.5 min at Kumbalam). None is
taken: margins and face limits cut the single line's capacity, the cap moves the stands.

**Rule `crossing_outsider_wait` (0ea42f5e, sim, on).** A planned crossing (`sim/future_clearance.gd`:
an incoming train, its opponent and the train vacating the incoming train's road; on the coast's own
single lines only) reserves the incoming train's approach section and the vacating train's escape
section. A plan is made when its three trains are close; when one is then late, the reservation kept
the section closed to every other train: "Escape section protected for ..." and "Approach reserved
for ..." held trains 10-15 min at a time (S1 normal: L082 at Cherthala 15 min, S010 at Mararikulam
15; K1 15: M005 at Cherthala 15, L011 at Alappuzha 14, S007 at Vayalar 12). The rule: when a train
outside the plan has waited more than `MAX_OUTSIDER_WAIT` (600 s, from its first refusal or from when
it began to wait, whichever is earlier) and the plan still refuses it, the plan is withdrawn, unless
its incoming train is already on, or routed into, the approach section (that train entered the single
line on the plan's promise, not through the ordinary admission checks, so its plan is kept). Ordinary
admission takes over: the interlocking and the escape-capacity and station-full checks are unchanged,
and the plans were always an optional layer above them. No new plan over those sections is made while
that train still waits. Refusals are kept in the plan itself (`refused`: train -> first and last
time), so a saved game loads as before; a route preview from the panel does not count as a refusal.
Functions touched: `future_clearance.gd` `update`, `propose`, `section_reason`, new `_outsider_held`,
`_outsider_waiting`, `_refusal`; `dispatch_engine.gd` the rules and `route_preview`. Tests:
`tests/test_crossing_outsider_wait.gd` (six, on the real railway's Kumbalam crossing, no saved
states).

What it did, one run each against the same code without it: on B's normal day it acts in the evening
(waits over 20 / 30 min 7 / 1 -> 6 / 1, station calls over 10 min 69 -> 59, unbooked waiting 89.0 ->
84.3 h; the dispatcher agent's L1 against O1); on B's delayed day and on both A days it does not act
(identical runs). On the K1 days it acts in the morning and evening: with it off (Z1, same code) K1 20 gives 32.2 (M075
22 min at Alappuzha behind "Approach reserved for S010") / 11 / 1 against 29.2 / 11 / 0 with it, and
K1 15 38.8 (M147 at Kollam) / 7 / 4 against 33.8 / 7 / 1 with it; without it, L006 also stood 28.6 min at Cherthala.

**Rule `crossing_late_opponent` (9ce2edd4, off; not effective).** A's longest wait (V002, 26.2 min
before Kalavur) is one crossing plan: V002 the incoming train, already at Kalavur's home signal; M068
vacating its road, to escape north to Mararikulam; K1 the opponent, coming south, 19 min late. The
vacater waits until the opponent has arrived ("until K1 clears the escape approach"): M068 stood 24
min, V002 26, the reservations held S002 11 min at Tumboli, and on the dispatcher's rule V001 30 min
at Mararikulam. `crossing_outsider_wait` leaves this plan alone (its incoming train is on the
approach). The rule made for it (a plan records when its opponent is due; once the opponent is more
than 10 min past that and not on or routed into the escape section, the vacater goes first) passes its
five scenario tests (`tests/test_crossing_late_opponent.gd`) but did not fire in the A trial (QA,
stopped at 08:40: the same Kalavur morning to the minute). Why not is not found tonight (K1 is
probably already routed towards the escape section, or its forecast was already late when the plan
was made); the research state `C:\w\shared\research\gridlock\mararikulam-0850.bin` is that moment.
It stays off and unproven.

**Not done.** The three stand-offs listed in the earlier passes (three stopping trains for a
single-line station's two faces; the Tumboli/Alappuzha stand; the Shoranur B cabin leg's circular
wait, where a local held for a Vande Bharat's precedence through the single line while the Vande
Bharat waited behind a train that waited for that local's platform) do not occur on any of the S1
pack's days, before or after the rules (all 448 finish every time); the timetable moves removed them
(dbd4e69c, 5c14a4d9). The Kumbalam stand-off of S1's K1 20 day (M005 47.5 min: M005 at Kumbalam and
L004 at Aroor holding each other off in the ordinary admission, `_preserve_arrival_exits`, "Preserve
the onward crossing route for L004 at Aroor") is the escape-capacity protection against a gridlock;
it is left as it is, and it does not form on the candidate day.

### The combined day and the verdict (8 December 2026, morning)

**The candidate** (as of 04:00): S1's pack (unchanged; `--check` REPRODUCED on the merged code) with the dispatcher
rules `overtake_loss` (next/dispatchplan) and `crossing_outsider_wait` (lead). No planner setting of
the overtakes pass is trial-proven; all stay off. next/overtakes 4a84771a and next/dispatchplan
1352e7c8 merged (a8dc2681); the full suite there: 1878 passed, 0 failed. The day's own commit after it
(f1f2c868, L191 below) changes only the definitions and the pack: `--check` REPRODUCED, the
operating-day and planner tests pass (28).

The runs (one each; native core, CPU, headless, no saved states): O1 normal, delayed, K1 15, K1 20 on
7d2f2b48 (the same sim as a8dc2681: since then only the off rule, tests and docs; FS normal, the
second normal, on cdea72b0, reproduces O1 normal to the decimal); FS M014, M012 on cdea72b0. A is
the R115 pack on the main PC's code (A normal, delayed) and, for the disturbances, on this branch's
code before tonight (identical to the J7 figures).

| | A normal | B normal (S1) | **Candidate normal** | A delayed | B delayed (S1) | **Candidate delayed** |
|---|---|---|---|---|---|---|
| Finished, events | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 |
| Longest wait (min) | 26.2 (V002, KAVR) | 35.3 (L140, CKI) | 36.0 (L191, ERS) | 35.8 (L161, QLN) | 32.7 (L188, AFK) | 27.6 (S018, ERL) |
| Waits over 20 / 30 min | 7 / 0 | 12 / 4 | 6 / 1 | 10 / 2 | 9 / 1 | 9 / 0 |
| Station calls waiting over 10 / 20 / 30 min | 89 / 6 / 0 | 68 / 11 / 4 | 59 / 5 / 1 | 79 / 9 / 2 | 68 / 8 / 1 | 71 / 7 / 0 |
| Unbooked waiting, all trains (h) | 89.2 | 87.9 | 84.3 | 90.6 | 88.2 | 81.1 |
| Late at the last call: mean / median / 90th pct (min) | 14.8 / 11.4 / 31.8 | 13.5 / 8.9 / 32.9 | 13.7 / 8.6 / 33.5 | 15.0 / 11.5 / 34.3 | 13.7 / 7.8 / 35.2 | 13.0 / 7.0 / 31.4 |
| Ended within 5 / 15 min of booking | 31 % / 60 % | 40 % / 65 % | 39 % / 66 % | 31 % / 59 % | 40 % / 65 % | 43 % / 67 % |
| Late at every call, mean (min) | 10.0 | 9.1 | 8.8 | 9.7 | 9.3 | 8.5 |
| Runs between stops within their booking | 61.6 % | 68.5 % | 67.9 % | 61.5 % | 67.8 % | 68.7 % |
| Time lost on those runs (h) | 73.1 | 63.9 | 65.6 | 72.8 | 62.2 | 62.9 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Starters over 3 min late: Ernakulam Jn / the Central | 26 / 19 | 27 / 25 | 35 / 24 | 30 / 24 | 28 / 24 | 30 / 21 |
| K1 left (min late) | 5.9 | 0.1 | 0.1 | 10.1 | 10.1 | 10.1 |

Overtakes (the service browser's detector): A 509 / 495, B 527 / 559, candidate 567 / 542 (normal / delayed); K1 15 555, K1 20 562.

The disturbances (longest wait, waits over 20 / 30 min, share of trains ending within 5 min of booking):

| Day | A | B (S1) | Candidate |
|---|---|---|---|
| M014 held 10 min at 19:15 | 26.2 (V002, KAVR) / 8 / 0 / 30 % | 35.3 (L140, CKI) / 10 / 3 / 40 % | 36.0 (L191, ERS) / 6 / 1 / 41 % |
| M012 held 10 min at 16:30 | 31.9 (L159, VAK) / 10 / 1 / 31 % | 35.3 (L140, CKI) / 16 / 3 / 40 % | 36.0 (L191, ERS) / 6 / 1 / 40 % |
| K1 held 15 min | 37.6 (L006, TUVR) / 11 / 1 / 30 % | 44.5 (L149, CKI) / 23 / 4 / 38 % | 33.8 (S015, ERS) / 7 / 1 / 40 % |
| K1 held 20 min | 26.7 (L012, TMPY) / 9 / 0 / 31 % | 47.5 (M005, KUMM) / 12 / 3 / 39 % | 29.2 (L054, MQU) / 11 / 0 / 40 % |

**L191's start, and the move that takes it away.** The one wait over 30 min left on the candidate's
normal, M014 and M012 days is the same: L191 (Ernakulam Jn-Kottayam, booked 16:11 from Ernakulam Jn)
left 36 min late. It was booked 3 min behind L115 and 9 min before M053 on the D cabin leg (Ernakulam
Jn-D cabin, single); with `overtake_loss` L115 left 5 min late, L098 then held the leg the other way,
and M053 and M079 (mails) went first, then the depot's routes for M073. Not an overtake hold: a start
squeezed between trains on a single leg. MOVES `L191: 25` (16:36, behind M079) re-times L191 alone
(the checks' instant checks unchanged, 0 / 0 / 5); its normal and delayed days, one run each:

| | Candidate normal | **L191 +25 normal** | Candidate delayed | **L191 +25 delayed** |
|---|---|---|---|---|
| Finished, events | 448/448, 0 | 448/448, 0 | 448/448, 0 | 448/448, 0 |
| Longest wait (min) | 36.0 (L191, ERS) | 29.7 (M101, MYY) | 27.6 (S018, ERL) | 27.6 (S018, ERL) |
| Waits over 20 / 30 min | 6 / 1 | 6 / 0 | 9 / 0 | 6 / 0 |
| Station calls waiting over 10 / 20 / 30 min | 59 / 5 / 1 | 58 / 3 / 0 | 71 / 7 / 0 | 48 / 4 / 0 |
| Unbooked waiting, all trains (h) | 84.3 | 83.2 | 81.1 | 77.6 |
| Late at the last call: mean / median / 90th pct (min) | 13.7 / 8.6 / 33.5 | 13.6 / 8.1 / 32.0 | 13.0 / 7.0 / 31.4 | 12.4 / 6.9 / 30.8 |
| Ended within 5 / 15 min of booking | 39 % / 66 % | 41 % / 65 % | 43 % / 67 % | 43 % / 68 % |
| Late at every call, mean (min) | 8.8 | 8.8 | 8.5 | 8.2 |
| Runs between stops within their booking | 67.9 % | 67.7 % | 68.7 % | 68.7 % |
| Time lost on those runs (h) | 65.6 | 65.3 | 62.9 | 61.7 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Starters over 3 min late: Ernakulam Jn / the Central | 35 / 24 | 34 / 26 | 30 / 21 | 33 / 22 |
| K1 left (min late) | 0.1 | 0.1 | 10.1 | 10.1 |

Better on both days (normal 36.0 / 6 / 1 -> 29.7 / 6 / 0; delayed 27.6 / 9 / 0 -> 27.6 / 6 / 0), so it
replaces the candidate (the coordinator's condition): **the day is S1's pack with L191 25 min later**
(the definitions, re-authored, `--check` REPRODUCED). Its longest normal wait is now M101 29.7 min
before Mayyanad at 23:40, behind a late-night queue on the Kollam line (M129, L157, M147). Its four
disturbance days were started at 05:44 and are reported below as far as they got by the verdict.

By the verdict (06:38) they had reached 21:20-21:30: longest waits so far M014 20.8, M012 20.8 (the
L191 wait gone on both), K1 15 33.8 (S015 at Ernakulam Jn in the morning, as before), K1 20 28.8 (M077,
a depot rake waiting for a platform at Ernakulam Jn at 07:30). Their logs are `.local/runs/logs/V191a-*.log`;
the audits appear in `.local/runs/V191a-*` when they end, a few minutes after the verdict.

**Against the target** (worst waits no worse than A; B's gains kept):

| Case | A (target) | S1's pack with the rules | **The day (L191 +25)** | |
|---|---|---|---|---|
| Normal | 26.2 / 7 / 0 | 36.0 / 6 / 1 | **29.7 / 6 / 0** | longest missed by 3.5 min (M101, 23:40); counts met |
| Delayed | 35.8 / 10 / 2 | 27.6 / 9 / 0 | **27.6 / 6 / 0** | met |
| M014 | 26.2 / 8 / 0 | 36.0 / 6 / 1 (L191) | 20.8 by 21:20 (running) | on course: the L191 wait is gone; A's 26.2 not reached by then |
| M012 | 31.9 / 10 / 1 | 36.0 / 6 / 1 (L191) | 20.8 by 21:20 (running) | on course: the L191 wait is gone |
| K1 15 | 37.6 / 11 / 1 | 33.8 / 7 / 1 | 33.8 by 21:20 (running) | met so far (as S1's pack with the rules until 16:11) |
| K1 20 | 26.7 / 9 / 0 | 29.2 / 11 / 0 | 28.8 by 21:30 (running) | missed so far by 2.1 min (M077, a depot rake at 07:30) |
| Within 5 min of booking | 31 % | 39-43 % | 41 % / 43 % | kept (B 40 %) |
| Overtakes | 509 / 495 | 542-567 | 544 / 532 | kept (over 500) |
| Too fast / meets / headway (checks) | 779 / 6 / 48 | 0 / 0 / 5 | 0 / 0 / 5 | kept |

(Longest wait in minutes / waits over 20 / over 30 min.) The two normal runs of S1's pack with the
rules (O1 on 7d2f2b48, FS on cdea72b0) are identical to the decimal: on the same code the day is
deterministic, so the swing between two runs is 0; a small change anywhere swings a single run's
longest wait by about 10 min, which is why the verdict reads the pattern over the six days.

**A on the new sim** (OA, the R115 pack with both rules): normal 35.9 / 14 / 2 against A's 26.2 / 7 /
0 (worse), delayed 30.5 / 5 / 2 against 35.8 / 10 / 2 (better); identical to the dispatcher agent's
LA runs, so `crossing_outsider_wait` does not act on A. With `overtake_loss` K1 leaves on time
instead of 5.9 min late and the coast morning plays out differently (V001 30 min at Mararikulam),
and several locals stand 20-30 min for expresses one after another, each hold within its own window.
**So the rules and the physics day ship together, as a re-made day; never the rules on R115's day.**

**Verdict: READY, with noted exceptions (the lead's recommendation).** On the pattern over the days the target is met: the delayed day and
K1 held 15 min are clearly better than A, every day run but K1 held 20 min has as few or fewer waits over 20 and over 30 min
than A, the share of trains ending within 5 min of their booking stays at B's 41-43 % (A 31 %), there
are more than 500 overtakes, and the checks stay 0 / 0 / 5. The exceptions, stated plainly: the normal
day's longest wait is 29.7 min against A's 26.2 (one late-night wait, M101 at Mayyanad); K1 held 20 min
gives 29.2 against 26.7 on S1's pack with the rules (two more waits over 20); and the day's own M014,
M012 and K1 runs (the L191 move only changes things after 16:11) were still running at the verdict
(at 21:20 of the day: M014 and M012 20.8, K1 15 33.8, K1 20 28.8 so far). The rules and the new day go together; R115's day must not get the rules.

The day's six runs, A's and S1's: `.local/runs/` on this PC (`V191a-*` the day; `O1-*`, `FS-*` S1's pack
with the rules; `Z1-*` the rule `crossing_outsider_wait` off; `OA-*` R115's pack with the rules;
`A-*`, `S1-*` the references). Status lines of the night: `C:\w\shared\plan-night`.

**For the main PC, if the day is taken** (merge `next/physbook` at f1f2c868 or later):
1. Merge. The sim changes are two dispatcher rules, both on by default in `DispatchEngine.rules`:
   `overtake_loss` (a local stands for a train behind it only as long as that train would lose before
   the next place it could pass it: the next loop, or the local's own booked stand of 3 min or more
   at a two-road station) and `crossing_outsider_wait` (a planned crossing on the coast single line
   is withdrawn once it has held a train outside it more than 10 min, unless its incoming train is
   already on its approach). `crossing_late_opponent` is in the code, off. The forecast's
   departure-horn allowance is fixed (6e2fae6d). They go with the new day only: on R115's day
   `overtake_loss` makes the normal day worse (35.9 / 14 / 2 against 26.2 / 7 / 0).
2. Re-make the day with checkpoints (native): normal, and delayed with K1 held 10 min at 24600.
   Expect normal 29.7 / 6 / 0, delayed 27.6 / 6 / 0, 448/448, 0 events, 12/12 reversals.
3. Register 448 (unchanged), install with the delayed audit (`tools/install_overtake_day.mjs`, hold at
   24600), reseal (`tools/reseal-day.mjs --bootstrap --force`).
4. Full suite (`tools/run-tests-parallel.ps1 -Jobs 8`, `TRAIN_GAME_NATIVE_CORE=1`); build.

**What remains.**
- The day's longest normal wait, M101 29.7 min before Mayyanad at 23:40, in a late-night queue on the
  Kollam line (M129, L157, M147); K1 held 20 min gives 29.2 (L054 at Mayyanad for M014) against A's 26.7.
- A's Kalavur crossing plan with a late opponent: `crossing_late_opponent` did not fire there; the
  research state `C:\w\shared\research\gridlock\mararikulam-0850.bin` is that moment.
- The planner: the phase-1 mails planned after the day's own locals (M132 75 min at Kadakavur) want
  planning by precedence, not by phase; stale holds are never dropped (`fresh_holds`, paper only).
- The dispatcher: on R115's day the per-follower window lets holds chain (L225 29 min at Chalakudi for
  three trains in turn); a cap on the whole stand, judged over several runs.
- The three single-line stand-offs of the earlier passes do not occur on this day; no sim rule was
  made for them.

### Realistic halts: the planner (8 December 2026, evening, `next/overtakes`)

The brief: the long booked halts are not realistic. Indian Railways books a long halt only at a
major station (an early arrival and a later booked departure); a train being overtaken or crossing
stands 5-20 min at a loop, never at a halt. The research (`docs/timetable-realism.md`) gives the kinds
of station and the caps; this is the planner's side. Every rule is a setting (off: R118's pack is
reproduced); the day's `BOOKING` now turns them on.

**Kinds of station** (`kerala_overtakes.station_kind`, with the booker `physics_booking.majors()`):
major (3+ faces and a junction, an end of the railway or a depot, or 6+ faces), halt (a through halt,
a cabin, or fewer than two usable roads), loop (the dispatcher's loop, `pass_loop`), wayside (two roads,
each a running main). On R118's railway 14 / 41 / 62 / 18, the research's table exactly.

**The rules** (`path_planner.gd`):

| Setting | Rule |
|---|---|
| `stand_caps` (STAND_CAPS) | minutes of hold beyond the dwell by kind and class (local / mail / superfast and VB): halt and wayside 0, loop 15 / 10 / 5, major 20 / 15 / 10. A hold that would make a stand longer than its cap is booked at the next place back that can take it (an earlier loop or call), or as a later start (up to `cap_start`, 20 min); where none can, where it was. The capped plan is kept only if it resolves and waits at most `cap_tolerance` (10 min) more in all than the plan without the caps |
| `cap_retime` | a train with a fixed departure still booked over a cap is tried 5, 10, 15, 20 and 30 min earlier and later; the departure with the least waiting beyond the caps is kept, if it resolves and waits little more |
| BOOKING `phase_precedence` (50) | the new day's mails and superfasts are planned among the day's own trains by precedence, not after them: no mail is booked behind a local it may not pass (M132 75 min at Kadakavur, M143 54 at Kazhakuttam) |
| `fresh_holds` (50: locals) | a hold for a faster train drops the holds booked further on (stale: L045 80 min in three holds); planned both ways, the cheaper kept if it starts at the same time |
| `shared_run_holds` | a hold for a train that catches this one only on the way both run together (M149 59 min at Kayamkulam for V010, which meets it beyond Ernakulam) |
| `caught_start` | a train caught before any loop by a train that does not pass its start starts behind it, up to 20 min in all |
| `leg_margin_in`, `leg_start_search`, `leg_stand_through`, `caps_move_fixed`, `cap_*` | tried, left off (no gain on paper) |

Timetable edits that go with them: L089 cut (the coast single line's evening; 125 min of holds in R118
and no path within the caps without meets); MOVES for the Ernakulam Jn-D cabin leg (L115 +22, M093 -4,
M057 -10, M136 +8, M041 -9) and M145 +35 (back near its R118 time at Shoranur: planned by precedence it
reached Shoranur 37 min sooner and the B cabin stood off in the first trial, t4); FREE M143, M015, L158.

**On paper** (R118 against the day as now defined, w5; holds in minutes beyond the dwell):

| | R118 | w5 |
|---|---:|---:|
| Services | 448 | 447 |
| Booked holds | 122.1 h at 782 calls | **89.3 h at 698** |
| Holds over 10 / 15 / 20 / 30 / 45 min | 246 / 111 / 50 / 16 / 6 | 153 / **19 / 8 / 1 / 0** |
| Over the research's caps | 242 holds, 31.4 h beyond | **44 holds, 4.0 h** |
| Longest | M132 75 (Kadakavur) | L088 34 (Cherthala, a crossing) |
| Unresolved | 12 | 1 |
| Quick checks (too fast / meets / headway) | 0 / 0 / 5 | 0 / 0 / 4 |
| Planned overtakes | 604 | 443 |
| Journeys with 3+ holds over 10 min | 18 | 9 |
| Departures changed against R118 | | 187 (69 by 5 min or less, 57 by 6-15, 40 by 16-30, 21 more) |
| K1 | 06:50 | **07:07** (17 min at Ernakulam Jn for S015 and the platforms) |

Tried and dropped on paper: the caps alone (125.3 h, 165 over the caps: a spread wait costs a clearance
each time); larger tolerances or later starts (117-119 h, meets); `dispatch_loops` and `ahead_margin`
of the night before.

**After w5** (evening; paper on top of w5, which was trial-proven against R118 on every day but M014's
longest):

| Variant | Holds | Over the caps | Over 15 min | Checks (too fast / meets / headway) | Other |
|---|---:|---|---:|---|---|
| w5 | 89.3 h | 44, 4.0 h | 19 | 0 / 0 / 4 | 9 journeys with 3+ holds over 10 min |
| slack 4 % + 120 s before majors (BOOKING.slack, physics_booking) | 88.8 h | 51, 4.3 h | 29 | 0 / 10 / 15 | K1 06:59 |
| slack 5 % + 90 s | 93.8 h | 45, 5.4 h | 33 | 0 / 7 / 15 | L005 62 min at Kumbalam |
| `cap_retime_wide` (45 and 60 min too), y1 | 90.8 h | 38, 3.6 h | 16 | 0 / 0 / 4 | |
| `cap_journey` (a third hold over 10 min counts against the caps), y4 | 88.5 h | 45, 4.1 h | 19 | 0 / 0 / 4 | 5 journeys with 3+ over 10; 5 departures moved from w5 |
| both | 87.4 h | 35, 3.6 h | 16 | 0 / 2 / 4 | 74 departures moved, K1 too |
| K1 +8 min | = w5 | | | | the planner books 07:07 anyway |
| K1 +25 min (07:15) | 90.4 h | 47, 4.4 h | 22 | 0 / 0 / 4 | K1 28 min at Murukkampuzha |

The slack fails the checks on top of the caps (meets on the coast single line: arriving early at a
major station moves the crossings), so it stays off. K1 left 7.5 min late on w5's normal day although
booked 07:07: at its start it waits for Ernakulam Jn's ladder (ERS_LADDER_RU*), crossed by M036 going to
the depot after its 06:50 arrival and by S045's rake coming out for 07:27; the planner's terminal model
(platforms from 12 min before a start, 8 after an arrival) does not see the throat, and neither a later
nor the same booking clears it on paper. L017's 24 min at Paravur for S045 is the dispatcher's: the
plan books L017 15 min at Varkala and 9 at Kadakavur, both loops with stands over 3 min.

Trials (one run each, native core): y4 (w5 + `cap_journey`, now the day's BOOKING) against w5:

| | w5 normal | **y4 normal** | w5 delayed | **y4 delayed** |
|---|---|---|---|---|
| Finished, events | 447/447, 0 | 447/447, 0 | 447/447, 0 | 447/447, 0 |
| Longest wait (min) | 29.3 (L082, Ezhupunna) | 26.8 (L047, Kollam) | 28.2 (L017, Paravur) | 27.4 (L109, Kayamkulam) |
| Waits over 20 / 30 min | 7 / 0 | 3 / 0 | 8 / 0 | 5 / 0 |
| Unbooked waiting (h) | 73.7 | 72.1 | 77.4 | 71.1 |
| Ended within 5 / 15 min | 42 % / 71 % | 44 % / 72 % | 42 % / 70 % | 44 % / 71 % |
| Overtakes / crossings | 434 / 3,373 | 438 / 3,369 | 443 / 3,399 | 423 / 3,367 |
| K1 left (min late) | 7.5 | 7.5 | 10.1 | 10.1 |

y1 (`cap_retime_wide`) stopped on its delayed day at 00:40 in a stand-off on the Nagercoil line
(M022 43 min at Balaramapuram, V011 41.7 at Thiruvananthapuram South, L078 37, "no free platform"),
and is not taken.

### Stand-offs at the ends of single lines (8 December 2026, evening, `next/standfix`)

The brief (the user): fix the root cause of the stand-off that stopped the halts team's pack t4
in the sim, not by timing round it. Every t4 run (normal, delayed, K1 15 and 20 min) stopped at
10:50 with "Wait exceeded 45 minutes: S017" at Shoranur.

**What stood, and why** (the P4-normal failure state, read only; `tests/test_shoranur_standoff.gd`
reproduces it on the real railway without it). At 10:54 Shoranur's roads 1, 4, 5, 6 and 8 were free;
only road 2 had a train (L194, waiting to leave over the Thrissur leg). M145 (Kottayam - Nilambur
Road, ICF, 511 m) stood on the Thrissur leg at the home signal. From that leg it can use only road
1, the Down main: the Up side's roads 2 and 5 do not lead to the Nilambur branch, and roads 4
(459 m) and 6 (259 m) are too short for it. Two of the dispatcher's own preferences kept that one
road for someone else:

- rule `other_side_road` (`dispatch_planner._other_side_kept`) keeps a station's last road on the
  other line's side for that line's trains while one is coming. It refused M145 road 1 because
  S017 (Kozhikode - Thrissur, Humsafar, 475 m) was coming from the Kozhikode side. It only checked
  that M145 could reach a road of its own side, not that such a road could serve it;
- S017 was refused road 1 by "another road at Shoranur keeps the roads of the trains behind" (road
  1 was M145's only road, and road 5 would leave it) and road 5 by `other_side_road` again (the Up
  side's last free road, kept for M145's line).

Each kept road 1 for the other. M145 on the leg locked it: L194 could not leave over it, M133
stood at B cabin behind M145's set route, V002 behind M133. Nothing in the interlocking or the
capacity matching held any of them; two preferences, each reasonable alone, made a cycle. The
admission of M145 onto the leg was right (road 1 was free and its own); the home refused what the
admission had counted on. No native-core side: admission is GDScript only.

**The rules** (`DispatchEngine.rules`, both on):

- `serving_side`: `other_side_road` keeps a train off the other line's side only where a road of
  its own side could serve it at all, free or not: long enough, faced where it calls, leading on
  to its next call (`receiving_berths.roads`). A train whose own side cannot take it is not
  "taking the other side by choice".
- `section_release`: a train that has stood `SECTION_RELEASE_AFTER` (5 min) on a single line at
  the home of the station it runs into is no longer kept out by that station's preferences (the
  other side's last road, another road that keeps those of the trains behind, exits and escape
  roads kept). It holds the line for every train either way; a preference that waits for a train
  it blocks is a stand-off, not a wait. What stays: the roads of trains already admitted into
  other single lines (the matching), the interlocking, and the candidate's own refusals (a road
  too short, without a face, or not leading on to its next call). This is the general safety
  valve: whatever pair of preferences forms the next cycle, a train inside a single line is not
  kept there by them for more than 5 minutes.

No station, train or line is named.

**Trials** (native core, CPU, headless, no saved states; one run each; commit 2bff053a, both rules
on; baselines: the lead's V191a and R118 runs, the planner's w5 runs):

| | Longest (min) | Over 20 / 30 min | Calls over 10 / 20 / 30 | Finished, events | Overtakes / crossings |
|---|---|---|---|---|---|
| R118 normal, baseline | 29.7 (M101, Mayyanad) | 6 / 0 | 58 / 3 / 0 | 448/448, 0 | 544 / 3,585 |
| R118 normal, rules | 29.7 (M101, Mayyanad) | 6 / 0 | 58 / 3 / 0 | 448/448, 0 | 544 / 3,585 |
| R118 delayed, baseline | 27.6 (S018, Eraniel) | 6 / 0 | 48 / 4 / 0 | 448/448, 0 | 532 / 3,559 |
| R118 delayed, rules | 27.6 (S018, Eraniel) | 6 / 0 | 48 / 4 / 0 | 448/448, 0 | 532 / 3,559 |
| w5 normal, baseline | 29.3 (L082, Ezhupunna) | 7 / 0 | 39 / 6 / 0 | 447/447, 0 | 434 / 3,373 |
| w5 normal, rules | 29.3 (L082, Ezhupunna) | 7 / 0 | 39 / 6 / 0 | 447/447, 0 | 434 / 3,372 |
| t4 normal, before | stopped at 10:50 (Shoranur) | | | | |
| t4 normal, rules | 85.2 (K1, Thiruvananthapuram Central) | 10 / 4 | 68 / 6 / 2 | 447/447, 0 | 496 / 3,513 |
| t4 delayed, before | stopped at 10:50 (Shoranur) | | | | |
| t4 delayed, rules | 28.1 (L012, Alappuzha) | 9 / 0 | 51 / 8 / 0 | 447/447, 0 | 503 / 3,493 |

On R118's pack the rules never act (every figure equal to the decimal), on w5 next to never (one
crossing). Pack t4 now runs its days to the end with Shoranur clear. Its normal day then meets a
jam at the south end that the stopped runs never reached: a three-train crossing plan at
Thiruvananthapuram South (S018 in after L066, L067 held for it; M064 29 min at Balaramapuram,
"approach reserved for S018") and the Central full, K1 85 min on road 3 waiting for the single
line south (12:50-14:15). It clears by itself, and it is t4's own: the control run (t4 normal with
`section_release` off, `serving_side` on) passes Shoranur the same and has the same south-end jam
to the decimal (K1 80.2 min by 14:10, L022's rake 62.3, M064 28.9). It begins with the crossing plan
(`future_clearance.gd`): L066, the vacater, waited at Thiruvananthapuram South "until L067 clears
the escape approach" while L067 was nowhere near, and S018 and M064 queued behind the plan
(rule `crossing_late_opponent`, the lead's, off, is aimed at this kind).

**The other cases.**
- *Three stopping trains for a single-line station's faces* (B1's Aroor / Kumbalam), reproduced
  small: Kumbalam has one platform face (road 3; roads 1 and 2 are faceless loops). A train on a
  booked stand there holds the only face, and every stopping train either way waits outside ("no
  free platform suitable for this service") until it leaves. Not a cycle: it ends with the stand.
  It is the timetable's to avoid (a long booked stand at a station whose calls share one face);
  noted for the planner.
- *Tumboli / Alappuzha* (t4's morning: V002 24 min at Alappuzha): a three-train crossing plan at
  Alappuzha (M068 in, S002 out, S015 held) keeps the escape section for S002; S002 then takes
  Tumboli's last face beside K1, and V002 waits for the two to cross. It resolves; my rules do not
  touch it (the same in P4).

### Realistic halts: the day and the verdict (8 December 2026, evening, lead)

The user's word on R118's long booked halts: "It's not realistic. But IR does book slack at major
stations in real life where trains arrive earlier and then wait until scheduled departure." Later
the same evening: fewer overtakes are acceptable, and K1 may be re-timed, where that makes the
timetable realistic; and the root cause of the stand-offs should be fixed too, game changes
allowed. Four agents: the research (`docs/timetable-realism.md`: what the real railway books, the
kinds of station, the caps), the planner (above: "Realistic halts: the planner"), the stand-off fix
(above), and the lead (the
measuring tools, the trials, the integration). Measured with `tools/day_holds.py` (new: `paper`, a
pack's booked holds by length, class and kind of station against the caps; `stood`, what the player
sees at each call of a trial). Trials with `tools/day_trials.sh`, which now holds K1, M014 and M012
at their booked departures read from the pack.

**The day** (12180720 and later): the planner's y4 (`tools/timetables/kerala_round_the_clock.gd`:
BOOKING `phase_precedence` 50 and the planner's `stand_caps`, `cap_retime`, `cap_journey`,
`fresh_holds` 50, `shared_run_holds`, `caught_start`; MOVES L115 +22, M093 -4, M057 -10, M136 +8,
M041 -9, M145 +35; FREE M143, M015, L158; CUT L089), re-authored into
`art/timetables/kerala-round-the-clock.json` (`--check` REPRODUCED; instant checks 0 too fast / 0
meets / 4 headway, R118 5), on the code with the stand-off rules. **447 services**: L089 (Ernakulam
Jn-Alappuzha, evening) is cut; on R118 it stood 125 min in booked holds on the coast single line and
made the evening's crossings. **K1 07:07** (was 06:50): the planner books it there anyway once the
caps are on (held 17 min at its start for S015 and Ernakulam's platforms). M145 +35 was made against
the Shoranur stand-off of an earlier pack (t4); with the stand-off rules in it is no longer needed,
but it is kept, since the final set was run with it. The slack setting (`BOOKING.slack`, the
research's lump before major stations) is in the code, off: on R118's moves and on w5 it fails the
checks (7-11 single-line meets).

**The stand-off fix** ("Stand-offs at the ends of single lines" above; `next/standfix` 2bff053a):
rules `serving_side` and `section_release` in `sim/dispatch_planner.gd`, on by default. They clear the
Shoranur stand-off that stopped the planner's t4 at 10:50, and never fire on R118's pack, w5 or (as
far as the final set shows) the day.

On paper (holds beyond the dwell; kinds and caps from `docs/timetable-realism.md`; w5 is the day
before the journey cap):

| | R118 | w5 | **The day (y4)** |
|---|---|---|---|
| Services | 448 | 447 | 447 |
| Booked holds (h) at calls | 122.1 at 782 | 89.3 at 698 | 88.5 at 697 |
| Holds 0-5 min: calls (h) | 180 (8.7) | 162 (7.4) | 164 (7.5) |
| Holds 5-10 min: calls (h) | 311 (34.2) | 322 (36.3) | 323 (36.4) |
| Holds 10-15 min: calls (h) | 163 (31.3) | 172 (33.3) | 169 (32.6) |
| Holds 15-30 min: calls (h) | 110 (35.1) | 41 (11.7) | 40 (11.4) |
| Holds 30-45 min: calls (h) | 12 (7.0) | 1 (0.6) | 1 (0.6) |
| Holds 45+ min: calls (h) | 6 (5.8) | 0 (0.0) | 0 (0.0) |
| Longest hold (min) | 75 (M132, Kadakavur) | 34 (L088, Cherthala) | 34 (L088, Cherthala) |
| local: hours, longest | 73.3, 57 | 56.4, 34 | 55.6, 34 |
| mail: hours, longest | 40.0, 75 | 28.2, 25 | 28.2, 25 |
| superfast: hours, longest | 7.5, 25 | 3.2, 13 | 3.2, 13 |
| vb: hours, longest | 1.2, 16 | 1.4, 9 | 1.4, 9 |
| Over the caps: holds, minutes beyond | 242, 1887 | 44, 243 | 45, 245 |
| At a halt: calls (h), over cap | 15 (1.3), 15 | 1 (0.1), 1 | 1 (0.1), 1 |
| At a wayside: calls (h), over cap | 79 (9.1), 79 | 14 (1.5), 14 | 14 (1.5), 14 |
| At a loop: calls (h), over cap | 578 (96.3), 135 | 553 (72.1), 28 | 553 (71.7), 29 |
| At a major: calls (h), over cap | 110 (15.4), 13 | 130 (15.6), 1 | 129 (15.1), 1 |
| Most held train (min in all) | K1 149 | M005 89 | M005 89 |

The holds over 20 min left on the day: L088 34 at Cherthala, M073 25 at Ezhupunna, L083 24 at
Vayalar (coast single-line crossings), L158 24 at Thiruvananthapuram North, L067 23 at Palliyadi
and 21 at Kulitturai (the Nagercoil single line), K1 22 at Mararikulam, L082 22 at Kumbalam. Of the 45
over the caps, most are coast single-line crossings (the research caps a crossing at a loop at 10
min for a local). Kumbalam has one platform face (the stand-off agent's finding): 19 of the day's
holds are booked there (longest 22, L082), and each keeps every other stopping train out both ways
for its length.

What the player sees (one normal day each, `tools/day_holds.py stood`):

| | R118 (normal) | The day (normal) |
|---|---|---|
| Calls with a booked hold: booked halt / halt stood, mean (min) | 10.5 / 12.0 (782 calls) | 8.8 / 10.0 (697 calls) |
| Other calls: booked / stood, mean (min) | 1.3 / 1.9 | 1.3 / 1.9 |
| Calls reached more than 1 min ahead of booking | 229 (3.5 %), 218 of them left on time | 215 (3.3 %), 200 left on time |
| Held calls reached early / late by over half the hold / stood over 1 min beyond booking | 11 / 442 / 207 | 13 / 392 / 191 |
| Halts stood more than 10 min beyond booking | 49 | 46 |

The trains still rarely reach a station ahead of booking: more than half the held calls are reached
late by more than half the hold, so the holds work as recovery time; and the 7 % allowance is
spread over every run, so a train on time reaches each station about on time. The real railway's
"arrived early, waited for time" before a major station needs the slack lumped there
(`BOOKING.slack`), which does not yet fit the day (it breaks the checks): the next step.

The trials (one run each; native core, CPU, headless, no saved states; the delayed and K1 days hold
K1 at its booked departure: 25620 s = 07:07 on the day, 24600 = 06:50 on R118):

| | R118 normal | **The day normal** | R118 delayed | **The day delayed** |
|---|---|---|---|---|
| Finished, events | 448/448, 0 | 447/447, 0 | 448/448, 0 | 447/447, 0 |
| Longest wait (min) | 29.7 (M101, MYY) | 26.8 (L047, QLN) | 27.6 (S018, ERL) | 27.4 (L109, KYJ) |
| Waits over 20 / 30 min | 6 / 0 | 3 / 0 | 6 / 0 | 5 / 0 |
| Station calls waiting over 10 / 20 / 30 min | 58 / 3 / 0 | 53 / 3 / 0 | 48 / 4 / 0 | 49 / 5 / 0 |
| Unbooked waiting, all trains (h) | 83.2 | 71.9 | 77.6 | 70.9 |
| Late at the last call: mean / median / 90th pct (min) | 13.6 / 8.1 / 32.0 | 10.9 / 6.5 / 26.8 | 12.4 / 6.9 / 30.8 | 11.0 / 6.6 / 27.3 |
| Ended within 5 / 15 min of booking | 41 % / 65 % | 44 % / 72 % | 43 % / 68 % | 44 % / 71 % |
| Late at every call, mean (min) | 8.8 | 7.5 | 8.2 | 7.5 |
| Runs between stops within their booking | 67.7 % | 70.0 % | 68.7 % | 68.9 % |
| Time lost on those runs (h) | 65.3 | 51.7 | 61.7 | 52.3 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Starters over 3 min late: Ernakulam Jn / the Central | 34 / 26 | 32 / 23 | 33 / 22 | 25 / 24 |
| K1 left (min late) | 0.1 | 7.5 | 10.1 | 10.1 |

Overtakes (the service browser's detector): R118 544 / 532, the day 438 / 423 (normal / delayed); crossings about 3,580 and 3,370.

The disturbances (longest wait, waits over 20 / 30 min, share ending within 5 min of booking):

| Day | R118 | The day |
|---|---|---|
| M014 held 10 min | 21.3 (L028, STKT) / 5 / 0 / 40 % | 26.8 (L047, QLN) / 4 / 0 / 44 % |
| M012 held 10 min | 30.2 (L159, VAK) / 7 / 1 / 40 % | 26.8 (L047, QLN) / 4 / 0 / 46 % |
| K1 held 15 min | 33.8 (S015, ERS) / 6 / 2 / 42 % | 27.3 (M014, SRTL) / 6 / 0 / 43 % |
| K1 held 20 min | 28.8 (M077, ERS) / 4 / 0 / 40 % | 27.3 (M014, SRTL) / 6 / 0 / 43 % |

The normal day is the planner's y4-normal to the decimal: the stand-off rules do not fire on the day.

**Against the targets:**

| Target | R118 | The day | |
|---|---|---|---|
| No booked hold over the realistic cap for its kind of station | 242 over (31.4 h beyond) | 45 over (4.1 h beyond): 14 at waysides, 1 at a halt, 29 at loops, 1 at a major | not met; five times fewer, mostly coast crossings |
| Booked hold hours well under 122 h | 122.1 h at 782 calls | 88.5 h at 697 calls | met (-28 %) |
| Longest booked hold | 75 min (6 over 45, 18 over 30) | 34 min (none over 45, one over 30) | |
| Trials no worse than R118's day on every case | normal 29.7 / 6 / 0; delayed 27.6 / 6 / 0; M014 21.3 / 5 / 0; M012 30.2 / 7 / 1; K1 15 33.8 / 6 / 2; K1 20 28.8 / 4 / 0 | normal 26.8 / 3 / 0; delayed 27.4 / 5 / 0; M014 26.8 / 4 / 0; M012 26.8 / 4 / 0; K1 15 27.3 / 6 / 0; K1 20 27.3 / 6 / 0 | met on four; M014's longest wait 5.5 min worse (fewer waits over 20); K1 20 two more waits over 20 (longest better); no wait over 30 on any day |
| 40 % or more within 5 min of booking | 40-43 % | 43-46 % | met |
| Overtakes (no longer a target) | 532-544 | 423-438 | fewer, as allowed |
| All trains finishing, 0 events | 448/448 | 447/447 on every day | met (L089 cut) |
| K1 | 06:50, left on time | 07:07, leaves 07:14 (7.5 late) on the normal day | re-timed, as allowed; its start is not kept (below) |

Also better on every day: unbooked waiting 71.9 / 70.9 h (83.2 / 77.6), mean lateness at the last
call 10.9 / 11.0 min (13.6 / 12.4), time lost on the runs 52 h (65 / 62).

**K1.** Booked 07:07 from Ernakulam Jn. Its rake comes from the depot, reaches road 6 (booked road 1)
at 07:04:44 and leaves at 07:14: Ernakulam Jn's ladder is taken by M036 going to the depot and S045's
rake coming out, which the planner's model of the terminal does not see. Booking K1 later moves
eight locals and holds K1 28 min at Murukkampuzha (the planner's trial), so it stays at 07:07. The K1
15 and K1 20 days are therefore one day: held 15 or 20 min from 07:07 (the runs' HOLD lines), K1
leaves at 07:28 on both, and everything after is the same. The delayed day holds K1 10 min from
07:07 (25620 s); the install step now reads that clock from the pack.

**Unbooked waits left.** The longest waits on the day are the dispatcher's, not the booking's: L047
26.8 at Kollam, L017 at Paravur (S045 then V001, where the plan books the passes at Varkala and
Kadakavur), L082 at Ezhupunna (for S004, then the Aroor single line); M014 at Cherthala on the K1
days.

**Verdict: READY, with noted exceptions** (the lead's recommendation). The booked halts are now of
the kind and length a real timetable shows (none over 45 min, one over 30; 28 % fewer hold hours;
five times fewer holds over the research's caps), and the day runs better than R118's on almost
every count. The exceptions: 45 holds remain over the caps (coast single-line crossings at loops,
capped by the research at 10 min for a local, booked up to 34; and 14 short holds at waysides, where
the cap is 0); M014's longest wait is 26.8 against 21.3; K1 leaves 7 min late from its new 07:07 on
an undisturbed day; the slack before major stations (the user's "arrive early, wait for time") is
not yet in the day. The stand-off rules ship with it (silent on this day; they keep the t4 kind of
day from stopping); the stand-off agent's work on crossing plans with a late opponent
(`future_clearance.gd`) follows separately.

**For the main PC** (INTERIM, 8 Dec 23:30: the user wants one hand-over with the stand-off agent's crossing-plan rules; the combined verdict below replaces this list):
1. Merge. Sim changes: rules `serving_side` and `section_release` (`sim/dispatch_planner.gd`, on by
   default). Timetable: the planner's caps and settings in `tools/timetables/kerala_round_the_clock.gd`;
   the pack `art/timetables/kerala-round-the-clock.json` (447 services, K1 07:07).
2. Re-make the day with checkpoints (native): normal, and delayed with K1 held 10 min at **25620**
   (07:07; was 24600). Expect normal 26.8 / 3 / 0 and delayed 27.4 / 5 / 0, 447/447, 0 events.
3. Register **447** (already in `persistence/operating_days.gd`: name, description, count; the
   variant check and `tools/prepare-day.ps1`). Install with the delayed audit
   (`tools/install_overtake_day.mjs` now checks the hold clock against K1's booked departure in the
   pack, 25620). Reseal
   (`tools/reseal-day.mjs --bootstrap --force`).
4. Full suite (`tools/run-tests-parallel.ps1 -Jobs 8`, `TRAIN_GAME_NATIVE_CORE=1`): on this PC it is
   1975 passed, 1 failed: test_operating_days's availability check, because this PC's installed day is still R118's 448 against the 447 now registered; it passes once the day is re-made and installed; build.

### Crossing plans that wait for a train that is not coming (8 December 2026, night, `next/standfix`)

The brief: the three-train crossing plans of `sim/future_clearance.gd` held trains for an opponent that
was late or elsewhere and let a terminal or a line fill behind them. Find why, and make the plan be
re-made or dropped when its opponent cannot keep it, and not be made when the stations it would fill
cannot hold the queue behind it.

**What a plan does.** At a crossing station of the old coast's single lines a plan has three trains:
the *vacater* stands at the station and is to leave over the single line ahead (the escape section);
the *opponent* is coming the other way over that line; the *incoming* train is to take the
vacater's road. The vacater is held until the opponent has come through (`hold`), the incoming train
is kept off its approach until the vacater has gone, and both sections are kept for the three
(`section_reason`). The plan is retired only when all three have arrived.

**Why it waited.**
- *Nothing bounded the vacater's wait for its opponent.* `propose` caps the opponent's wait for the
  incoming train (`crossing_wait_cap`), not the vacater's for the opponent. Pack t4's normal day:
  L066 stood 30 min at Thiruvananthapuram South for L067, a train booked to leave the Central 14 min
  after the plan was made; S018 and M064 queued behind the plan, the Central filled, and K1 then
  stood 85 min there (12:50-14:15).
- *A plan whose opponent fell late after it was made was never dropped.* The lead's rule
  `crossing_late_opponent` (off) only drops the vacater's hold text: the plan's reserved sections and
  the incoming train's road stay. It does fire in the test below (vacater 25 -> 16 min); at Kalavur it
  could not, because its exemption ("the opponent is on or routed into the escape section") holds when
  a disturbance holds the opponent with its route already set.
- *A plan sent its vacater first into the escape station's last road* while another train at the
  station, not yet ready, was to go the same way (`_waiting_departure` counts only trains already
  ready). Alappuzha, t4's morning: S002 (vacater) took Tumboli's last face beside K1; V002 stood
  behind it 24-35 min.
- Not a plan at all: y1's delayed day stood for good at 00:00 with Thiruvananthapuram South's two roads
  holding two southbound trains and Balaramapuram's two roads two northbound trains (read from the run's
  failure state). One of the southbound pair was an empty rake running on to the Nagercoil depot, and
  the old line's crossing check (`dispatch_planner._escape_capacity`, which keeps a road at the next
  station for the opposing train) returned at once for any empty-stock working.

**The rules** (`DispatchEngine.rules`; `stock_escape` on, the other two OFF by default, see the trials):
- `crossing_opponent_ready`: no plan when the opponent stands at a call of its own booked to leave
  more than `MAX_OPPONENT_WAIT` (10 min) after the vacater could go (a first form refused any
  opponent the vacater would wait 10 min for; it also refused the R118 delayed day's ordinary plan
  for K1 running late at Tumboli, and that day went worse, so it was narrowed); a plan whose opponent is `OPPONENT_OVERDUE` (5 min)
  past when it was due, and not on or routed into the escape section, is withdrawn as a whole; an
  opponent standing on any road of the station counts as come through.
- `crossing_queue`: no plan while another train at the station, due to leave within `HORIZON`, is to
  leave over the escape section, and a plan is withdrawn when such a train comes to the station after
  it was made (t4: V002 came to Alappuzha after the plan for S002).
- `stock_escape`: the crossing check passes over an empty-stock working only when its depot is at that
  station.

Tests `tests/test_crossing_plans.gd` (the real railway): Thiruvananthapuram South with an opponent
not yet leaving (vacater 17 min, incoming 15 -> no stand over 5 min) and with the opponent held 20 min
after the plan (25 / 23 -> 14 / 8 min); Alappuzha-Tumboli (the waiting Vande Bharat 12.6 -> 7.5 min);
the empty rake at Thiruvananthapuram South (refused the last road with the rule). No station, train or
line is named in the rules; the interlocking is untouched.

**Trials** (native core, one run each, all rules on unless said):
- Pack t4 normal: with `crossing_opponent_ready` (first, wide form) the south-end jam is gone (K1 85 min
  at the Central in the run without it; none over 10 min by 14:30); with `crossing_queue` as well
  Alappuzha's V002 wait (24.2 min in every earlier t4 run) is gone by 08:50.
- Pack y1 delayed (stood for good at 00:00-00:40 at Thiruvananthapuram South / Balaramapuram): with
  `stock_escape` it runs on to 07:30 of the next day, longest 31.1 min; it then stopped on an empty
  rake in Ernakulam Jn's yard with "no forward signal" (S026, 445 of 447 finished), not a stand-off of
  these rules.
- y4 (the halts day): the lead reports its runs with the rules equal to FY so far.
- **R118's delayed day goes worse**: longest 39.8 by noon against 27.6 for the whole baseline day
  (the lead's RC-delayed; J-delayed the same). Both plan rules act there, on the baseline's plan at
  Tumboli (L006 the vacater, K1, the disturbed train, the opponent): with `crossing_queue` off the day
  still parts from the baseline at 09:20 (the plan is not made / withdrawn by
  `crossing_opponent_ready`), with `crossing_opponent_ready` off at 09:40 (withdrawn by
  `crossing_queue`). A narrower first test (only an opponent standing at a call booked to leave later)
  did not bring it back. So `crossing_opponent_ready` and `crossing_queue` are OFF by default
  (f83e932c): they stay in the code with their tests for the t4 cases, to be judged over several runs
  and more days; `stock_escape` stays on.

### A crossing plan that shut its vacater in (22 December 2026, `integrate/lines`)

**What happened.** The day with M132 held 10 minutes from 03:20 stood for good at 18:20 on the railway
with the Dindigul and Pollachi lines: M079 and L072 on Eraniel's two roads for Palliyadi, M054 and L025
on Palliyadi's two for Eraniel. Run again from its state at 17:00 with every plan and authority printed:
at 18:11:23 a plan was made at Kulitturai (M016 to come in, L026 the opponent, L025 the vacater, its
escape road PYD_P2) while M054 stood on PYD_P1 and both roads at Eraniel were taken; at 18:14:57 L025
left on it and completed the ring.

**Why it was let.** `admission_reason` skips every check for a section a plan has given its vacater
(`future.admission`), and `_escape_capacity` answers "checked" for a train a plan assigns a road. But
`propose` only checked that a road was free at the escape station, never that the trains there could
still get past those coming to meet them. Asked at that moment, the ordinary check refuses ("preserve a
crossing platform for opposing services at Eraniel").

**The fix.** `propose` asks `_escape_capacity` for the vacater on each candidate escape road, with the
opponent not counted at the escape station (it leaves first). Once a plan is made its road counts as
taken, so a train that would fill the station beyond is refused as before.

**Not from the new lines or the ring rule.** `future_clearance.gd` and `dispatch_planner.gd` were the same
files as in R126, and R126's code fails the same test: `tests/test_crossing_plan_way_out.gd`, five
made-up stations of two roads on a single line, where the six trains stood for good without the check
and all get through with it. The M132 day happened to reach it on this railway and not on R126, nor
with both lines off.

**Days run with it.** M132: 458 of 458, no events, longest wait 22.5 min. As booked, K1 +10 and M004: every
arrival and departure as before the fix (it did not act). Three more early
holds on the single line south of Thiruvananthapuram, 10 minutes each: L059 from 04:55, M047 from 04:20,
L062 from 06:40: 458 of 458, no events, longest waits 28.0, 25.5 and 34.3 min.

### Vande Bharats let to follow a local: rule vb_not_behind (23 December 2026)

**What happened.** On the railway with the Dindigul and Pollachi lines V009 came into Kollam 18 to 45 min
late behind the local L022 on eight of the days run. `vb_first` would have held L022 at Paravur, but it
never got to ask: the forecaster had answered "follow" for the pair (passing there gained the railway
nothing in its sum), and `conflict` skips a pair with that answer. L022 left about 7 min ahead of V009.

**The rule.** Where the forecast says "follow" and the train behind is a Vande Bharat that would lose more
than `VB_FOLLOW_LOSS` (120 s) before the next passing place, `vb_first` decides as if there were no
forecast. The holding train's waiting budget still applies, and a plan to pass further on still stands.
`maintain` does not let the same forecast end the hold (`over_follow`). A first idea, to hold only where the
station ahead is full, never acted and was taken out. Test: `tests/test_vb_not_behind.gd`.

**Whole days** (458 of 458 and no events on every one; lateness at the last call, early counted as 0):

| Day | Rule | VB within 10 min | VB mean / worst | All trains, mean | Longest wait |
|---|---|---|---|---|---|
| As booked | off | 75% | 7.9 / 34 min | 6.50 | 26.0 |
| As booked | on | 88% | 2.6 / 15 | 6.26 | 33.0 |
| M132 +10 (03:20) | off | 75% | 8.3 / 33 | 6.86 | 22.5 |
| M132 +10 | on | 88% | 2.0 / 10 | 5.68 | 28.5 |
| M004 +10 (02:30) | off | 88% | 5.7 / 45 | 6.30 | 25.9 |
| M004 +10 | on | 88% | 2.6 / 15 | 6.27 | 33.0 |
| K1 +10 (07:15) | off | 81% | 5.1 / 21 | 6.17 | 28.4 |
| K1 +10 | on | 81% | 5.6 / 49 | 6.57 | 29.0 |
| R126, as booked | - | 94% | 3.5 / 27 | 6.17 | 33.1 |
| R126, K1 +10 | - | 100% | 1.9 / 8 | 6.78 | 33.1 |

- With the rule M004's hold is absorbed: only 14 of the 458 services run differently from the day as booked.
- **What it costs:** the longest wait goes up by 6 or 7 min, to R126's. Lateness moves between trains: as booked
  L075 is 47 min later, M036 40 and M004 31, while S029 is 62 min better, L025 43 and M069 31.
- **The K1 day gains nothing**: V009 and V004 come right (18 and 21 min to on time), but V008 leaves Kollam 11 min
  late and reaches Thiruvananthapuram Central 49 min late (6 without the rule). Traced in the next section.
- **Still late:** V010 (15 min as booked) and V014 (11); traced in the next section.

### Why V008, V010 and V014 ran late (23 December 2026, branch `next/vb-late`)

Each case was replayed from a state saved in the day itself (`--save-at`), with the dispatcher's holds,
plans and refusals printed, until the replay gave the day's lateness to a tenth of a minute; then one
decision was changed at a time.

**V008, 49 min late at the Central with K1 held 10 min.** It ran behind S034 (a superfast, 22 min late)
all the way from Kayamkulam.
- 18:48:42, Kayamkulam: S034 was let out while V008 was running in beside it. The dispatcher had decided to
  hold S034 for V008, but it then looked for a road V008 could still be received on, found none because
  V008 was already on its own, and dropped the hold. The same at Kollam at 19:34:41, 23 s before V008 was
  ready: 5 min.
- Sasthamkotta, Paravur, Kazhakuttam: S034 was sent into the loop to be passed and never stopped. A
  hold is read when the train stands on the station's road; a train that does not call there asks for its
  starter as soon as it has passed the home, some hundred metres before, and got it. So it ran the loop at
  30 km/h, went out ahead of V008, and was sent into the next loop.
- Replayed from 19:15 (V008 already late at Kollam) it is 18 min late with the hold obeyed, 12 with S034 also held
  beside it. Replayed from 18:45, before Kayamkulam, it is **0.7 min late**, and S034 34.6.

**V010, 15 min late as booked.** At 14:34:23, four seconds before V010 left Alappuzha, a crossing plan was
made at Punnapra: L032 to come in behind L018, V010 to stand until it had. L032 was at Ambalappuzha on
a call booked until 14:42:51, so V010 stood 8 min. The plan's limit on the opponent's wait was 10 min for
every class. Without that one plan V010 meets L032 at Ambalappuzha, L032 leaves on time, and V010 reaches
Nagercoil **1.2 min late**.

**V014, 11 min late as booked.** 4 min at the Central: L065's empty rake came out of the depot across V009's way
out, and V014 waited for V009's platform (left as it is). 7 min behind M004 (a mail, 21 min late) into
Nagercoil: the same fault as S034's. M004 took the loop at Nagercoil Town and at the bypass junction without
stopping. With the hold obeyed it was still dropped, at the second V014 got its road to pass: a road set two
signals ahead has no owner yet and was taken for another train's. With both mended V014 is 7 min late.

**What was changed** (each has a switch in `dispatch_engine.rules`; none names a train or a station):

| Switch | What it does |
|---|---|
| `hold_from_home` | A hold for an overtake counts from the home signal for a train that does not call there. Until it stands it is "arriving", so its overtaker waiting for its tail is not taken for a circular wait. |
| `road_given_ahead` | A road set for the overtaker beyond its next signal counts as its own. |
| `vb_beside` | A slower train waits for a Vande Bharat standing at the same station. Not for one that is itself held. |
| `crossing_vb_wait` | A crossing plan holds a Vande Bharat 2 min at most for a slower train (`MAX_VB_WAIT`). |

The first two only make an existing hold work. All waits keep their limits: the class's hold budget, the
withdrawal of a hold whose overtaker does not come, and the release of circular waits.
Tests: `tests/test_overtake_held.gd`, `tests/test_crossing_plan_way_out.gd`.

**Whole days** (458 of 458 and no events on each of these; lateness at the last call, early counted as 0; "sum" is that
lateness over all trains, in minutes; the K1 +15 day is below):

| Day | | VB within 10 min | VB mean / worst | Superfast within 20 | Mail within 30 | Local within 45 | All trains, mean | Sum | Longest wait | Waits over 20 / 30 |
|---|---|---|---|---|---|---|---|---|---|---|
| As booked | before | 88% | 2.6 / 15 | 81% | 96% | 99% | 6.26 | 2869 | 33.0 | 4 / 1 |
|  | after | 100% | 1.7 / 7 | 86% | 97% | 100% | 5.65 | 2589 | 27.2 | 3 / 0 |
| K1 +10 (07:15) | before | 81% | 5.6 / 49 | 86% | 95% | 99% | 6.57 | 3009 | 29.0 | 3 / 0 |
|  | after | 94% | 2.0 / 10 | 84% | 95% | 99% | 6.38 | 2924 | 49.0 | 5 / 1 |
| M132 +10 (03:20) | before | 88% | 2.0 / 10 | 90% | 96% | 100% | 5.68 | 2601 | 28.5 | 6 / 0 |
|  | after | 94% | 1.6 / 10 | 90% | 96% | 100% | 5.76 | 2637 | 28.5 | 6 / 0 |
| M004 +10 (02:30) | before | 88% | 2.6 / 15 | 81% | 96% | 99% | 6.27 | 2870 | 33.0 | 4 / 1 |
|  | after | 100% | 1.7 / 7 | 86% | 97% | 100% | 5.66 | 2591 | 27.2 | 3 / 0 |
| K1 +20 | before | 81% | 3.9 / 27 | 80% | 95% | 100% | 6.48 | 2968 | 26.2 | 2 / 0 |
|  | after | 94% | 2.5 / 17 | 84% | 96% | 100% | 6.01 | 2752 | 24.2 | 4 / 0 |
| M014 +10 (02:05) | before | 88% | 2.6 / 15 | 81% | 96% | 99% | 6.26 | 2869 | 33.0 | 4 / 1 |
|  | after | 100% | 1.7 / 7 | 86% | 97% | 100% | 5.65 | 2589 | 27.2 | 3 / 0 |
| M012 +10 (18:00) | before | 88% | 2.7 / 15 | 81% | 97% | 99% | 6.33 | 2901 | 28.0 | 3 / 0 |
|  | after | 100% | 1.7 / 7 | 86% | 97% | 100% | 5.68 | 2599 | 27.2 | 2 / 0 |

- **Which change did what, as booked:** `crossing_vb_wait` alone 94%, mean 2.2, sum 2,618; `hold_from_home` and
  `road_given_ahead` alone 94%, mean 2.0, sum 2,868 (no gain for the other trains); all four 100%, 1.7, 2,589.
- **Overtakes** (every change of order): as booked 531 -> 537, K1 +10 548 -> 545, M132 539 -> 545.
- **What got worse.** K1 +10: the longest wait goes from 29 to 49 min, L073 at its start at the Central (55 min later
  at its end), which loses one gap after another on the single line to Nemom; superfasts within 20 min 86 -> 84%.
  M132 +10: the sum of all trains is 36 min higher. As booked: L025 27 min later (27 min at Palliyadi), M149 22,
  S017 17, M147 15, S034 10; V002 5 min late, was on time.
- **Tried and taken out:** `vb_beside` for every faster train (a local at Thrissur stood 33 min for four mails and a
  Vande Bharat); no hold for a train that ends its run at the station (30 to 50 min of such holds a day,
  but four days gave no gain: sums 2,795, 2,630, 2,786, 2,750, Vande Bharats 1.7 to 2.9 min); a route kept for the
  train asked first, and empty stock kept behind a late local, both for L073 (no effect, or little).

**The K1 +15 day stopped for good, before and after these changes.** Traced and mended in the next section.

### The K1 +15 standstill (23 December 2026, evening, branch `next/vb-late`)

**What happened.** With K1 held 15 minutes from 07:15 six trains stood for good from 18:10: L025 and M016 at
Kulitturai (southbound, both roads), M054 at Palliyadi (southbound), L026 at Palliyadi and L072 and M079 at Eraniel
(northbound). At 18:02:23 L026 was let out of Eraniel into Palliyadi's last road, on the strength of M054 going to the
road it left. At 18:06:36 M079, coming in from the double line, was given that road.

**Why the check allowed it.** `_escape_capacity` was asked and answered "no objection", for two reasons, either
enough by itself:
- It takes L026 as able to leave Palliyadi because M054 will make room by going to Eraniel's free road
  (`_vacating`). It is not told that this is the road M079 is asking for: both count on it.
- M079 was booked on Eraniel's road 2 and offered road 1. Asked which roads at Palliyadi it could use from there,
  `receiving_berths` takes its booked call at Eraniel, not reachable from road 1, for its next call beyond Palliyadi, and
  finds none; the check reads "no road" as "not for me to say". Any train offered another road than its booked one
  passes the check this way.

With both corrected, in a copy, the check refuses M079. With only the first corrected it still let it in; the second
alone would not do either (asked about road 2, its booked one, where that fault plays no part, the check had no
objection).

**Not the fault of 22 December** (above), though the same trap at the same place: there a crossing plan passed
over the check; no plan was in force here, and the check itself was wrong.

**The mend.** Both corrections were left out: the check looks one or two stations ahead and guesses who will make
room, and it would guess wrong elsewhere. Instead the whole question is asked after it, `sim/way_out.gd` (switch
`way_out`), at the one place every admission passes, `admission_reason`: *after this move, is there still an order in
which all the trains on the connected single lines can get out?* Trains that can run right out over free roads are
taken off first; what is left is searched one station at a time. All that is not known (trains still on the double line,
times, depots) counts for the move, and a move is not refused in a railway already without an order. So a move is
refused only when no order exists, and a day without such a move runs exactly as before.

**Cost** (script; the native core is not touched). Over a whole day 11,200 to 12,500 questions,
1 ms each on average (0.4 ms when the trains have been met before), 11 to 13 s of a 100-minute run (0.2%). Almost
all of it is finding which roads a train can use, asked once for each train and station; the search itself takes 0.07 ms
as a rule and looked at 74 positions at most (about 3 ms). The slowest single question took 17 to 29 ms, with up to ten runs on the
PC at once; the first one after a load is of that size. After 400 positions it gives up and lets the train go: never
reached in the finished version.

Tests: `tests/test_way_out.gd`, on a made-up line: refused with the train booked on that road or the other; allowed
where one order remains; the six trains get through with it and stand for good without it.

**Whole days.**

| Day | Before | With `way_out` | Moves refused |
|---|---|---|---|
| K1 +15 | stood at 18:10 | 458, no events; VB 100% within 10 min, 1.9 / 7; all trains 6.94 | 1 (M079, 18:06:36 to 18:08:17) |
| K1 +15, late-train mends off | stood at 18:10 | 458, no events; VB 88%, 3.1 / 22; all trains 6.82 | 1 (the same) |
| As booked, K1 +10, K1 +20, M132 +10 | finished | every arrival and departure the same | 0 |
| K1 +5, +12, +25, +30 | not run | 458, no events; VB 100, 94, 81, 94%; longest wait 27, 30, 35, 24 min | 0 |
| L059, M047, L062 +10 (the holds of 22 December) | not run | 458, no events; longest wait 21, 23, 33 min | 0 |

K1 +10, K1 +20 and M132 +10 were run on the version before the last two edits (the order of the search, and empty
stock bound for a depot); both only make it more lenient, and it refused nothing on those days. All the others
were run on the finished one.

**The same trap elsewhere.** 59 part-days of about four hours, each from a saved state with one train of the line
south of the Central held 10 to 20 min: 50 from the day as booked (36 trains, 07:00 to 19:22), 9 from the K1 +15
day at 17:30. None stood (the first 8 were run before the last two edits). The only move refused with cause was M079's again, on two of the K1 +15 ones. The first
version also refused two empty trains at the Central for half a minute, wrongly (they were bound for the depot beside
it, not for Nemom); that is mended and has its test.

**Found on the way, not touched.** M047 +10: V010 42 min late. M142 held 15 min at 16:25: L025 stands 48 min.

**L073's wait at the Central** (49 min with K1 +10, 71 with K1 +15, 34 there without the late-train mends) is not this
trap: no move was refused for it or because of it. Of the 71 min it is held 7 for three trains that end their run at
the Central (S012, S034, V002) and so never overtake it; the rest goes, a few minutes at a time, to trains coming in
off the single line (L072, L074, L076, M149), empty rakes crossing its way out to and from the south depot (M139,
M045, L160, L166, M128) and trains whose road out clears seconds before its own.

### Long waits for a single line, and V010 with M047 late (24 December 2026, branch `next/vb-late`)

**L073 at the Central: 49 min with K1 +10, 71 with K1 +15.** It is ready at about 20:25 to 20:30 for the single line to Nemom.

*Which late-train mend makes the difference.* Each was switched off in a replay from 17:00:

| Off | K1 +10: L073 leaves | K1 +15: L073 leaves |
|---|---|---|
| none | 21:14:30 | 21:40:47 |
| `hold_from_home` | 21:14:30 | 20:38:51 |
| `road_given_ahead` | 21:14:30 | 21:40:47 |
| `vb_beside` | 20:35:23 | 21:40:47 |
| `crossing_vb_wait` | 21:14:30 | 21:40:47 |
| all four | 20:34:25 | 20:38:51 |

So a different one each day, and none holds L073 itself. They change the minute at which the expresses reach the Central, and L073's
first chance, a few seconds long, falls to it or to another. After that it is the same with or without them: nothing bounded the sum.

*Where the 71 min went.* Each time the way came clear, another train could use it some seconds sooner: trains coming in off the line, empty
stock for the depot, rakes out of it, and L075, booked after it. Five times, at just that moment, it was told to wait to be overtaken by
S030, S034, M036, S012 or V002, all of which end their run at the Central and could never overtake it.

**L025 at Palliyadi: 48 min with M142 +15.** Held for M016 and M054, which did pass it (14 min); then every road that came free at Eraniel, one station on, went
to a train coming in from the double line there (L072, M079).

**V010: 42 min late with M047 +10.** At 14:22:13 a crossing plan was made at Tumboli: L086 to come in behind L008, V010 to stand
until it had. L086 was still an empty rake running into Alappuzha for a departure booked at 14:40. The plan's estimate of when a train can
arrive counts the length of its calls, not the time booked for leaving them, so the 2 min limit of `crossing_vb_wait` was judged
against a wrong time. V010 stood 18 min and lost its way on the single lines after. Replayed with that one decision changed it is 4 min late at the Central, not 33;
L086 and L008 are as late as before to a tenth of a minute.

**What was changed** (switches in `dispatch_engine.rules`, all on; none names a train or a station):

| Switch | What it does |
|---|---|
| `turn_kept` | At a station beside a single line, a train that has waited long for the way alone has the next turn over others standing there or in its depot. How long: 30 min is taken as the most at a station of five roads or more, 15 at a smaller one; empty stock and trains of the same class going the same way give way from 7% of that, others of its class or below from a third, higher classes from two thirds. |
| `room_kept` | The same for the last free road at the far end of the line: not given to a train that is not on a single line (it waits outside, 10 min at most). |
| `ends_here` | A train leaving over a single line is not held to be overtaken by one that ends its run there. |
| `crossing_booked` | A crossing plan reckons that no train leaves a call before its booked time. |

`turn_kept` and `room_kept` never delay a Vande Bharat, never wait for a train that is itself held, end after a set time, and let a train go whose
leaving is what lets the next one in. They are not a promise of 30 and 15 min: a train still waits for others on the line and coming in.
Tests: `tests/test_turn_kept.gd`, `tests/test_crossing_plan_way_out.gd`.

**Whole days** (458 of 458 and no events on all; terms as in the section on V008 above; "before" is the branch with the four late-train mends and `way_out`):

| Day | | VB within 10 min, of 16 | VB mean / worst | Superfast within 20 | Mail within 30 | Local within 45 | All trains, mean | Sum | Longest wait | Waits over 20 / 30 |
|---|---|---|---|---|---|---|---|---|---|---|
| As booked | before | 16 | 1.7 / 7 | 86% | 97% | 100% | 5.65 | 2589 | 27.1 | 3 / 0 |
|  | after | 16 | 1.3 / 5 | 87% | 98% | 100% | 5.55 | 2542 | 31.0 | 4 / 1 |
| K1 +10 (07:15) | before | 15 | 2.0 / 10 | 84% | 95% | 99% | 6.38 | 2924 | 48.9 | 5 / 1 |
|  | after | 15 | 1.9 / 11 | 87% | 97% | 100% | 5.41 | 2479 | 22.4 | 3 / 0 |
| K1 +15 | before | 16 | 1.9 / 7 | 87% | 94% | 99% | 6.94 | 3176 | 70.8 | 3 / 2 |
|  | after | 15 | 3.5 / 31 | 76% | 98% | 100% | 6.04 | 2767 | 30.6 | 2 / 1 |
| K1 +20 | before | 15 | 2.5 / 17 | 84% | 96% | 100% | 6.01 | 2752 | 24.2 | 4 / 0 |
|  | after | 16 | 2.0 / 8 | 84% | 95% | 100% | 6.45 | 2955 | 35.3 | 5 / 1 |
| M132 +10 (03:20) | before | 15 | 1.6 / 10 | 90% | 96% | 100% | 5.76 | 2637 | 28.4 | 6 / 0 |
|  | after | 15 | 1.9 / 11 | 91% | 97% | 100% | 5.45 | 2497 | 32.1 | 2 / 1 |
| M047 +10 (04:20) | before | 14 | 4.4 / 42 | 80% | 94% | 100% | 7.00 | 3206 | 22.8 | 5 / 0 |
|  | after | 16 | 1.2 / 5 | 81% | 97% | 100% | 5.78 | 2646 | 33.2 | 2 / 1 |
| M142 +15 (16:25) | before | 16 | 2.1 / 10 | 83% | 97% | 99% | 6.06 | 2775 | 47.7 | 3 / 1 |
|  | after | 16 | 1.3 / 6 | 83% | 97% | 100% | 6.51 | 2983 | 33.0 | 6 / 1 |

Seven days together: Vande Bharats within 10 min 107 -> 109 of 112, their mean 2.3 -> 1.9 min; superfasts 84.9 -> 84.3%, mails 95.6 -> 96.9%, locals
99.4 -> 99.8%; waits over 20 min 29 -> 24, over 30 min 4 -> 6 but the longest 71 -> 35; sum of all trains 20,059 -> 18,869 (-6%).

**How the version was chosen.** Three were run over the seven days, all with these four rules. Single days differ by chance as much as by rule
(a train 33 s sooner at Punkunnam at 06:50 changes who gets the free road at Shoranur, and some 200 trains after it), so the seven were judged together:

| Version | VB within 10 min | Waits over 30 min (longest) | Sum |
|---|---|---|---|
| Before | 107 | 4 (71) | 20,059 |
| **The four rules (kept)** | **109** | 6 (35) | 18,869 |
| and `hold_bound`: all holds for overtakes 30 min together, 20 at a minor station | 108 | 2 (37) | 18,263 |
| and `ends_here` only after 5 min of waiting | 106 | 2 (33) | 19,625 |

`hold_bound` is the nearest to a bound on the wait and has the lowest sum; it lost by one Vande Bharat in 112. It is in the branch's history (commit `40e8986e`) should
waits count for more. `ends_here` was not run by itself without the other three; what speaks for it is the last two lines, the same but for its limit: better without the limit on
six days of seven. (In the trial of 23 December, all such holds removed everywhere and without `turn_kept`, it gave nothing.)

**What got worse.** K1 +15: V016 31 min late (was 3), superfasts within 20 min 87 -> 76%. Four waits over 30 min that were not there: L167 at Thiruvananthapuram
North on K1 +20, M132 and M047 (32 to 35 min, 23 to 27 of them held for M046), and M045's rake in the depot on M142 +15 (33). As booked L025 waits 31 min (was 27). K1 +20
and M142 +15: the sum is 7% higher.

**Left for later**
- **A Vande Bharat behind a superfast from Kollam to the Central** (V016 behind S016, V008 behind S030; with and without these rules): most of the late ones left. On K1 +15 S016
  leaves Kollam 10 min ahead, 22 min late. The forecast says "follow" all the way: S016 would wait 3 to 8 min and V016 gain nothing by passing. V016 loses
  21 min. S016 is sent through the loops at Paravur, Kadakkavur, Murukkumpuzha and Kazhakuttam at 30 km/h and comes out ahead each time. Its state at 11:15 is saved (`.local/runs/hs-k15/at/T040500.bin`).
- L167's hold for M046 at Thiruvananthapuram North, 5 to 27 min on every one of the seven days: `hold_bound` shortens it.
- Shoranur just after 07:00 and about 17:45: whoever is first by seconds shuts out the others for 15 to 27 min (S044, S029 with V013 behind).

### The combined day and verdict: halts and stand-offs (9 December 2026, morning, lead)

The user's word (8 Dec, 23:30): ship the halts day and the stand-off fixes together, in one
hand-over. This replaces the interim list above ("Realistic halts: the day and the verdict").

**What ships**: the halts day y4 (447 services, K1 07:07; `art/timetables/kerala-round-the-clock.json`,
`--check` REPRODUCED, instant checks 0 too fast / 0 meets / 4 headway) on the code with these
dispatcher rules on by default (`DispatchEngine.rules`): `overtake_loss`, `crossing_outsider_wait`
(7-8 Dec), `serving_side`, `section_release` and `stock_escape` (8-9 Dec; "Stand-offs at the ends of
single lines" and "Crossing plans that wait for a train that is not coming" above). Off by default,
kept with their tests: `crossing_opponent_ready` and `crossing_queue` (they clear t4's south-end jam
and Alappuzha's morning, but change R118's delayed day for the worse: with them on it gives 39.8 /
11 / 1 against 27.6 / 6 / 0; my runs with each rule alone put the change on
`crossing_opponent_ready`, which withdraws the Tumboli crossing plan of that morning because K1, its
opponent, is the train held 10 min), and `crossing_late_opponent`.

**The final set** (one run each; native core, CPU, headless, no saved states; the shipping rules; the
delayed and K1 days hold K1 at its booked departure from the pack: 25620 on the day, 24600 on R118):

| | R118 normal | **The day normal** | R118 delayed | **The day delayed** |
|---|---|---|---|---|
| Finished, events | 448/448, 0 | 447/447, 0 | 448/448, 0 | 447/447, 0 |
| Longest wait (min) | 29.7 (M101, MYY) | 26.8 (L047, QLN) | 27.6 (S018, ERL) | 27.4 (L109, KYJ) |
| Waits over 20 / 30 min | 6 / 0 | 3 / 0 | 6 / 0 | 5 / 0 |
| Station calls waiting over 10 / 20 / 30 min | 58 / 3 / 0 | 53 / 3 / 0 | 48 / 4 / 0 | 49 / 5 / 0 |
| Unbooked waiting, all trains (h) | 83.2 | 71.9 | 77.6 | 70.9 |
| Late at the last call: mean / median / 90th pct (min) | 13.6 / 8.1 / 32.0 | 10.9 / 6.5 / 26.8 | 12.4 / 6.9 / 30.8 | 11.0 / 6.6 / 27.3 |
| Ended within 5 / 15 min of booking | 41 % / 65 % | 44 % / 72 % | 43 % / 68 % | 44 % / 71 % |
| Late at every call, mean (min) | 8.8 | 7.5 | 8.2 | 7.5 |
| Runs between stops within their booking | 67.7 % | 70.0 % | 68.7 % | 68.9 % |
| Time lost on those runs (h) | 65.3 | 51.7 | 61.7 | 52.3 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Starters over 3 min late: Ernakulam Jn / the Central | 34 / 26 | 32 / 23 | 33 / 22 | 25 / 24 |
| K1 left (min late) | 0.1 | 7.5 | 10.1 | 10.1 |

The disturbances (longest wait, waits over 20 / 30 min, share ending within 5 min of booking):

| Day | R118 | The day |
|---|---|---|
| M014 held 10 min | 21.3 (L028, STKT) / 5 / 0 / 40 % | 26.8 (L047, QLN) / 4 / 0 / 44 % |
| M012 held 10 min | 30.2 (L159, VAK) / 7 / 1 / 40 % | 26.8 (L047, QLN) / 4 / 0 / 46 % |
| K1 held 15 min | 33.8 (S015, ERS) / 6 / 2 / 42 % | 27.3 (M014, SRTL) / 6 / 0 / 43 % |
| K1 held 20 min | 28.8 (M077, ERS) / 4 / 0 / 40 % | 27.3 (M014, SRTL) / 6 / 0 / 43 % |

Every figure equals the halts result (FY, serving_side and section_release only) to the decimal:
`stock_escape` does not fire on the day. The runs: `.local/runs/FZ-*` and `XB-k15` on this PC (on
the trial branch `lead/combined` with `--disable-rule=crossing_opponent_ready,crossing_queue`, whose
decisions equal the final defaults: every sim change after it sits behind those two rules).
Overtakes 438 / 423 (R118 544 / 532); unbooked waiting 71.9 / 70.9 h (83.2 / 77.6).

**R118's day as the control** (the main PC and players' saves run it until the re-make), on the
shipping rules: normal 29.7 / 6 / 0 and delayed 27.6 / 6 / 0, identical to its baseline to the
decimal in every row (`RZ-normal`, `XB-delayed`). So `serving_side`, `section_release` and
`stock_escape` leave R118's normal and delayed days as they were. `crossing_opponent_ready` does not
(39.8 / 11 / 1 on the delayed day with all the new rules, 22.3 already by 10:30 with it alone); it
is off.

**Verdict: READY, with noted exceptions** (the lead's recommendation), as for the halts result
above: booked holds 88.5 h at 697 calls (122.1 at 782), none over 45 min and one over 30, 45 over
the research's caps (242); every day finishes 447/447 with no events and no wait over 30 min; better
than R118's day on the normal, delayed, M012 and K1 15 days and on unbooked waiting and lateness.
Exceptions: M014's longest wait 26.8 against 21.3 (fewer waits over 20); K1 20 two more waits over
20 (longest better); K1 leaves 7 min late from its new 07:07 on an undisturbed day (Ernakulam Jn's
ladder), so K1 15 and K1 20 are one day from 07:28; 45 holds still over the caps (coast crossings up
to 34 min, short holds at waysides); the slack before major stations is not yet in the day.

**Merged for shipping**: R119 (`00d165bc`: weather, sound mixer, brake squeal; nothing under `sim/`,
`persistence/` or the timetable tools), so the verdict is on the shipping code. On the merged head:
`--check` REPRODUCED; suite 2049 passed, 1 failed (test_operating_days's availability check: the installed day here is R118's 448 against the 447 registered; it passes once the day is re-made and installed).

**For the main PC** (one hand-over; merge `next/physbook` at the commit of this entry or later):
1. Merge. Dispatcher rules on by default (`DispatchEngine.rules`): `overtake_loss`,
   `crossing_outsider_wait`, `serving_side`, `section_release`, `stock_escape`. Off by default:
   `crossing_opponent_ready`, `crossing_queue`, `crossing_late_opponent`. The pack
   `art/timetables/kerala-round-the-clock.json`: **447 services**, **K1 booked 07:07**.
2. Re-make the day with checkpoints (native): normal, and delayed with K1 held 10 min at **25620**
   (07:07; it was 24600). Expect normal 26.8 / 3 / 0 and delayed 27.4 / 5 / 0, 447/447, 0 events,
   12/12 reversals.
3. Register **447** (done here: `persistence/operating_days.gd` name, description and count, the
   variant check `tools/verify-timetable-variants.mjs`, `tools/prepare-day.ps1`, `CLAUDE.md`).
   Install with the delayed audit (`tools/install_overtake_day.mjs` now checks the hold clock
   against K1's booked departure in the pack: 25620). Reseal (`tools/reseal-day.mjs --bootstrap
   --force`).
4. Full suite (`tools/run-tests-parallel.ps1 -Jobs 8`, `TRAIN_GAME_NATIVE_CORE=1`): the one failure
   here (test_operating_days's availability check: the installed day is R118's 448) goes once the
   day is installed. Build.

### More services and full-length locals (9 December 2026, night, `next/capacity`)

The brief (the user): as many services and overtakes as possible without a timetable that looks
wrong, and a couple of locals over the full length of the map. y4's realism is the floor. The
candidate is a named variant (`tools/author_round_the_clock_timetable.gd --capacity=<name>`, the
`CAPACITY` table in `kerala_round_the_clock.gd`); without the argument the author tool gives y4 exactly.

**How services are added** (generic; `kerala_overtakes.gd`, `path_planner.gd`):
- A variant's rows are route rows appended after the day's own, so every existing id keeps its number.
- They are *optional*: planned after every other train (y4's own plans are not moved by them), with the
  caps priced into the choice of their departure slot (`cap_cost`), and left out when the planner
  cannot fit one within the caps (`drop_optional`). So the added services can only add holds that keep
  the caps; the over-cap holds stay y4's own.
- A full-length journey may book one hold over 10 min per 3 h of journey, at least two
  (`cap_journey_per`; the research's two per journey is for an ordinary one). Each hold still keeps
  its cap.
- Route calls "stations": every station but the railway's halts (the pack takes 64 stops a train).

**Full-length locals.** The map's two farthest termini a local's stock can run between, from the
stations' own kilometres: Coimbatore Jn-Nagercoil Jn via Shoranur (where it changes ends), 482 km;
Kozhikode-Nagercoil Jn, 469 km, by Alappuzha or by Kottayam. Tried: Coimbatore-Nagercoil by Alappuzha
(128-181 min of holds; the checks find no route on from the road it is received on at two stations) and
by Kottayam (over the caps); Kozhikode-Nagercoil by Alappuzha (over the caps on the coast single line);
Kozhikode-Nagercoil by Kottayam at several departures: two fit, one each way.

**Added in z10** (30 services; y4's 447 unchanged):

| Service | Route | Booked |
|---|---|---|
| L232 / L233 | Nagercoil Jn-Kozhikode / Kozhikode-Nagercoil Jn by Kottayam, 59-60 calls | 06:20-15:37 / 08:07-17:23; holds 40 / 46 min, longest 15 |
| L237-L242 | Ernakulam Jn-Thrissur MEMUs | 11:35, 13:20, 14:53 / 13:00, 14:38, 16:25 |
| L261 / L262 | Ernakulam Jn-Thrissur MEMU | 19:35 / 20:25 |
| L243, L245, L246, L257-L260 | Kozhikode-Shoranur MEMUs | 07:38, 09:40, 13:40, 18:15 / 08:25, 15:55, 19:40 |
| L247-L250 | Shoranur-Palakkad MEMUs | 08:35, 16:10 / 09:30, 17:35 |
| L251-L254 | Thrissur-Guruvayur passengers | 10:35, 15:31 / 11:53, 16:30 |
| L255 / L256 | Shoranur-Nilambur Road MEMU | 11:45 / 13:45 |
| L263 / L264 | Palakkad-Coimbatore MEMU | 11:05 / 12:30 |
| L265 | Kayamkulam-Kollam MEMU | 13:00 |

Left out as over the caps: both Alappuzha-way Kozhikode-Nagercoil runs, two more Kottayam-way ones,
and six MEMUs (L231, L234, L235, L236, L244, L266).

**On paper:**

| | R118 | y4 | **z10** |
|---|---:|---:|---:|
| Services | 448 | 447 | **477** |
| Planned overtakes | 604 | 439 | **467** |
| Booked holds | 122.1 h at 782 | 88.5 h at 697 | 92.6 h at 730 |
| Holds over 10 / 15 / 20 / 30 / 45 min | 246 / 111 / 50 / 16 / 6 | 148 / 19 / 8 / 1 / 0 | 156 / 19 / 8 / 1 / 0 |
| Over the research's caps | 242, 31.4 h | 45, 4.1 h | **45, 4.1 h** |
| Longest | 75 | 34 | 34 |
| Journeys with 3+ holds over 10 min | 18 | 5 | 6 (L233, within its scaled cap) |
| Unresolved | 12 | 1 | 1 |
| Quick checks (too fast / meets / headway) | 0 / 0 / 5 | 0 / 0 / 4 | 0 / 0 / 4 |
| K1 | 06:50 | 07:07 | 07:07 |

### Stage 2: more services and full-length locals, the verdict (9 December 2026, morning, lead)

The user's word (9 Dec, 00:50): "We want as many overtakes and services as possible but without
stupid looking TT ... try to increase capacity and Overtakes. And I want a couple local services
running full map length." Stage 2 sits on top of stage 1 (the combined day above), on
`next/physbook-capacity`, so stage 1 can ship alone. The planner's candidates are in "More services
and full-length locals" above; two were tried in full on the shipping code (serving_side,
section_release and stock_escape on; one run each).

**The day: z16** (`tools/timetables/kerala_round_the_clock.gd` `DAY_CAPACITY := "z16"`; authoring
with no arguments gives it, `--check` REPRODUCED; instant checks 0 too fast / 0 meets / 4 headway):
y4's 447 services planned exactly as before, and 28 added after them (MEMUs in y4's quiet hours and
two full-length locals by Kottayam: L228 Nagercoil Jn 06:30 - Kozhikode 15:24, 19 min of holds,
and L229 Kozhikode 08:07 - Nagercoil Jn 17:23, 46 min of holds; 469 km, 59-60 calls each). **475
services**, K1 07:07 as in stage 1. z10 (477 services, with an evening Ernakulam Jn-Thrissur MEMU
pair) was rejected: that pair's depot run held L087 35-38 min at its Ernakulam Jn start on the K1
days (37.8 / 5 / 2 against y4's 27.3 / 6 / 0).

On paper:

| | y4 (stage 1) | z10 | **z16 (stage 2)** |
|---|---|---|---|
| Services | 447 | 477 | 475 |
| Booked holds (h) at calls | 88.5 at 697 | 92.6 at 730 | 91.5 at 722 |
| Holds 0-5 min: calls (h) | 164 (7.5) | 171 (7.8) | 170 (7.8) |
| Holds 5-10 min: calls (h) | 323 (36.4) | 338 (38.1) | 336 (38.0) |
| Holds 10-15 min: calls (h) | 169 (32.6) | 179 (34.5) | 174 (33.6) |
| Holds 15-30 min: calls (h) | 40 (11.4) | 41 (11.6) | 41 (11.6) |
| Holds 30-45 min: calls (h) | 1 (0.6) | 1 (0.6) | 1 (0.6) |
| Holds 45+ min: calls (h) | 0 (0.0) | 0 (0.0) | 0 (0.0) |
| Longest hold (min) | 34 (L088, Cherthala) | 34 (L088, Cherthala) | 34 (L088, Cherthala) |
| local: hours, longest | 55.6, 34 | 59.8, 34 | 58.7, 34 |
| mail: hours, longest | 28.2, 25 | 28.2, 25 | 28.1, 25 |
| superfast: hours, longest | 3.2, 13 | 3.2, 13 | 3.2, 13 |
| vb: hours, longest | 1.4, 9 | 1.4, 9 | 1.4, 9 |
| Over the caps: holds, minutes beyond | 45, 245 | 45, 245 | 44, 244 |
| At a halt: calls (h), over cap | 1 (0.1), 1 | 1 (0.1), 1 | 1 (0.1), 1 |
| At a wayside: calls (h), over cap | 14 (1.5), 14 | 14 (1.5), 14 | 13 (1.5), 13 |
| At a loop: calls (h), over cap | 553 (71.7), 29 | 585 (75.8), 29 | 579 (74.8), 29 |
| At a major: calls (h), over cap | 129 (15.1), 1 | 130 (15.2), 1 | 129 (15.1), 1 |
| Most held train (min in all) | M005 89 | M005 89 | M005 89 |

Planned overtakes: y4 439, z10 467, z16 459.

The trials:

| | y4 normal | **z16 normal** | y4 delayed | **z16 delayed** |
|---|---|---|---|---|
| Finished, events | 447/447, 0 | 475/475, 0 | 447/447, 0 | 475/475, 0 |
| Longest wait (min) | 26.8 (L047, QLN) | 25.4 (L223, ERS) | 27.4 (L109, KYJ) | 32.1 (L161, KYJ) |
| Waits over 20 / 30 min | 3 / 0 | 2 / 0 | 5 / 0 | 4 / 1 |
| Station calls waiting over 10 / 20 / 30 min | 53 / 3 / 0 | 53 / 2 / 0 | 49 / 5 / 0 | 52 / 4 / 1 |
| Unbooked waiting, all trains (h) | 71.9 | 77.6 | 70.9 | 77.0 |
| Late at the last call: mean / median / 90th pct (min) | 10.9 / 6.5 / 26.8 | 11.3 / 6.8 / 27.9 | 11.0 / 6.6 / 27.3 | 11.4 / 6.6 / 29.1 |
| Ended within 5 / 15 min of booking | 44 % / 72 % | 43 % / 69 % | 44 % / 71 % | 45 % / 70 % |
| Late at every call, mean (min) | 7.5 | 7.9 | 7.5 | 7.8 |
| Runs between stops within their booking | 70.0 % | 69.2 % | 68.9 % | 69.6 % |
| Time lost on those runs (h) | 51.7 | 56.7 | 52.3 | 57.5 |
| Reversals made | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Starters over 3 min late: Ernakulam Jn / the Central | 32 / 23 | 33 / 26 | 25 / 24 | 26 / 31 |
| K1 left (min late) | 7.5 | 7.5 | 10.1 | 10.1 |

The six days (longest wait, waits over 20 / 30 min, share ending within 5 min of booking):

| Day | y4 | z16 |
|---|---|---|
| Normal | 26.8 (L047, QLN) / 3 / 0 / 44 % | 25.4 (L223, ERS) / 2 / 0 / 43 % |
| Delayed | 27.4 (L109, KYJ) / 5 / 0 / 44 % | 32.1 (L161, KYJ) / 4 / 1 / 45 % |
| M014 | 26.8 (L047, QLN) / 4 / 0 / 44 % | 25.4 (L223, ERS) / 4 / 0 / 45 % |
| M012 | 26.8 (L047, QLN) / 4 / 0 / 46 % | 35.5 (L166, PVU) / 3 / 1 / 45 % |
| K1 15 | 27.3 (M014, SRTL) / 6 / 0 / 43 % | 27.8 (L033, KYJ) / 3 / 0 / 44 % |
| K1 20 | 27.3 (M014, SRTL) / 6 / 0 / 43 % | 27.8 (L033, KYJ) / 3 / 0 / 44 % |

Overtakes (the service browser's detector): z16 443 normal, 439 delayed, 434 on the K1 days (y4 438
/ 423 / 437). Every day 475/475 with no events.

**Verdict on stage 2: READY with noted exceptions** (the lead's recommendation; stage 1 does not
depend on it). It does what was asked: 28 more services (+6 %), 20 more planned overtakes and a few
more run, two locals the whole length of the map, and y4's realism kept (no hold over 45 min, the
same longest hold, 44 over the caps against 45). The days are as good as y4's or better on the
normal, M014 and K1 days. The exceptions: the delayed day and the M012 day each have one wait over 30
min, where y4 has none: L161 32.1 min at its Kayamkulam start at 22:40 (route conflicts and S043's
overtake, y4's own trains) and L166 35.5 min at Paravur at 22:00 (four expresses passing it in
turn, the dispatcher's holds). Unbooked waiting rises with the traffic (77.6 / 77.0 h against 71.9 /
70.9). If the coordinator wants no wait over 30 on any day, stage 1 ships alone and z16 waits for
another pass.

**For the main PC, if stage 2 is taken** (merge `next/physbook-capacity` at the commit of this
entry or later, instead of `next/physbook`): as stage 1's list, with **475 services** (registered
here: `persistence/operating_days.gd`, the variant check, `tools/prepare-day.ps1`, `CLAUDE.md`); K1
07:07, the delayed audit's hold at **25620**; the same dispatcher rules on by default; re-make with
checkpoints (expect normal 25.4 / 2 / 0 and delayed 32.1 / 4 / 1, 475/475, 0 events), register,
install, reseal, suite (here 2049 passed, 1 failed; the one failure is the installed day's availability), build.

### A following train sent through the loop: rule follow_main (9 December 2026, afternoon, other PC)

The user's report: on R118's day the Amritha (M129) crawls through Murukkampuzha's loop for
nothing. Traced with a probe of the day's run (a copy of the trial tool that prints one train's
route decisions): M129 followed the Intercity M076 through the station 3.9 km behind, both
non-stop at 109 km/h. At 21:42:28 its entrance was prepared (`dispatch_engine._prepare_approach`,
"about three running minutes ahead"); M076 was then on the Up main, 250 m past the middle of
the station, so the main read occupied and the first road to be had was taken: the 35 km/h loop
(road 3). The main was clear 20 s later; M129 ran the loop at 34 km/h, 218 s in the station
against 80 s on the main. The entrance can only be prepared once the signals up to the home
are clear, which is as the train in front runs into the station: any train following another
through a station within the three minutes got the loop.

**Rule `follow_main`** (`DispatchEngine.rules`, on; `dispatch_engine._main_clearing`): for a
train not calling at the station, an entrance prepared ahead is not set while a road with a
higher lowest speed than the one on offer (by a quarter or more) is refused by the interlocking
only for trains running the same way, on the move, not calling there and not facing a red. It
is asked again each cycle; within the train's braking distance and 20 s' running (500 m at
least) of the home it takes what there is, as before. Not where the slower road is meant for
the train: a hold, a forecast road, a planned crossing's platform, a conflict it gives way in.
`tests/test_follow_main.gd` (two expresses Thiruvananthapuram Central-Kollam: 2 min apart the
second took a loop, now none and arrives sooner, no slower on the way; 6 min apart it still
took Kazhakuttam's loop without the rule; 20 min apart the run is unchanged).

**What it does over a day** (the 475-service day, normal; a trace of every slower road given
to a train not calling there, with why each faster road was not had; `LT0`, `LT` runs):

| Why the faster road was not had | Rule off | Rule on |
|---|---:|---:|
| Only a train running on ahead, the same way (this fault) | 95 | 4 |
| The train is held there by plan (overtake, crossing) | 122 | 100 |
| It gives way there, no hold kept | 49 | 42 |
| A train calling on the faster road, the same way | 72 | 73 |
| An opposing train on or across the faster road | 82 | 71 |
| The faster road free, not preferred (Ambalappuzha's 60 km/h road) | 15 | 18 |
| Other | 42 | 41 |
| All | 477 | 349 |

Passes of a station without a call at a steady 20-40 km/h, from the trains' positions: 136 to
84 on the day, 160 to 109 on R118's. M129 passes Murukkampuzha at 87-109 km/h on every day.

**Trials** (one run each, the six days; longest wait / waits over 20 / over 30; all 475/475,
0 events; `FM-*` against the shipped runs):

| Day | Shipped | With follow_main | Time lost on runs (h) |
|---|---|---|---|
| Normal | 25.4 / 2 / 0 | 25.7 / 4 / 0 | 56.7 -> 51.9 |
| Delayed | 32.1 / 4 / 1 | 24.5 / 5 / 0 | 57.5 -> 54.7 |
| M014 | 25.4 / 4 / 0 | 25.7 / 3 / 0 | 55.2 -> 51.9 |
| M012 | 35.5 / 3 / 1 | 25.7 / 4 / 0 | 58.0 -> 50.7 |
| K1 15 | 27.8 / 3 / 0 | 24.5 / 5 / 0 | 54.7 -> 54.6 |
| K1 20 | 27.8 / 3 / 0 | 30.1 / 8 / 1 | 54.7 -> 51.7 |

Both waits over 30 min of the shipped day go; K1 20 gets one (M063, the Tuticorin mail, at the
Central: it arrives 9 min sooner and waits for the single line south and depot moves across
the throat, leaving 11 min later than before; a knock-on at the Central's south end, not a road
choice). Unbooked waiting rises 0.3-5.9 h on four days and falls on one (trains that no longer
crawl wait at the next crossing or overtake instead); lateness at the last call is lower on
four days; overtakes 444 / 460 (443 / 439). K1 leaves 4.4 min late on a normal day (7.5).
R118's own day with the rule: normal 36.0 / 7 / 1 (K1 at the Central), delayed 29.7 / 9 / 0
against 29.7 / 6 / 0 and 27.6 / 6 / 0; that day is replaced by the 475-service day.

**What is left at Murukkampuzha** (26 slow roads a day with the rule) is the timetable's: its
loop (road 3) has no platform, so a local booked to be overtaken there stands on a main, the
other line's (20 such stands a day, 16 with an opposing train due in the window); a through
train of that line then finds its main taken. Over the day 110 held calls are booked on the
other line's main, 76 with an opposing train due. The planner's `refuge_road` setting (7
December, off) removes them on paper (110 -> 11, none with an opposing train due; planned
overtakes 459 -> 480) but not within the halts' limits: booked holds 91.5 -> 98.4 h, over the
caps 44 -> 52 (244 -> 445 min beyond), six holds over 30 min (one), the longest 65 min (L057 at
Kadakavur, L028 55 and L160 48 at Kazhakuttam: the overtakes gather at the neighbours with
platform loops), headway errors 4 -> 9, 82 departures moved. Not trialled; the setting stays off.

### Full-length trains where the expresses pass them: the density pass (9 December 2026, night, other PC)

The user (18:00): "improve service density carefully so that two of the full length local
encounters more overtakes. And let's try to add two full length mails as well. Maybe one of
each can become overnight. You can move other trains around as needed."

**What was found.** The two full-length locals of the capacity pass (L228, L229) were passed 2
and 3 times in nine hours. Not for want of trains: 45 fast trains a day each way run north of
Thrissur and 90 between Kayamkulam and Kollam. The planner chose their departures: a local over
the whole map had the 60 min of booked waiting of any local, a departure a minute over a cap
was thrown out (drop_optional), and a second planning pass for locals (fresh_holds) kept its own
departure whenever the two differed. So the departure that dodges the expresses won. A trace of
every departure tried (26 candidates, then the picks) showed departures where 9-11 trains pass
such a local, at 130-160 min of stands and 4-14 min in all beyond the caps.

**In the planner** (`path_planner.gd`; all off unless the variant names them):
- `long_budget_per`: an added train's budget of booked waiting grows with its journey (the
  class's budget for every so many seconds run).
- `seek_passes`: for a long added local (optional, a local's precedence, six hours and more of
  running) each planned pass earns that many seconds in the choice of departure; every five
  minutes of the hour and a half either way is tried (`SLOTS_FINE`); the departure the first pass
  chose is kept when the caps allow it.
- `long_cap_tolerance`: such a train may stand that many seconds in all beyond the caps.
- An added train with a departure within the caps takes it rather than a cheaper one it would
  be left out for (the day mail south was left out for 60 s over a cap with six clean
  departures by; three quiet-hour trains came back the same way).

**The day** (variant `z22`, `DAY_CAPACITY`; 479 services): the quiet-hour trains of the capacity
pass, then one mail each way and, planned last, one local each way, Kozhikode-Nagercoil Jn by
Kottayam (469 km). They replace L228 and L229.

| Train | Runs | Booked holds | Passed by (plan / normal trial) |
|---|---|---|---|
| L255 local, by day | Kozhikode 10:20 - Nagercoil Jn 21:01 | 130 min in 16 stands, longest 19 (Thiruvananthapuram North) | 9 / 10 |
| L256 local, overnight | Nagercoil Jn 19:00 - Kozhikode 05:11 | 96 min in 13 stands, longest 18 (Paravur) | 10 / 10 |
| M151 mail, by day | Kozhikode 13:55 - Nagercoil Jn 22:08 | 30 min in 4 stands | 1 / 1 |
| M152 mail, overnight | Nagercoil Jn 23:40 - Kozhikode 07:34 | 8 min in 1 stand | 0 / 0 |

On paper against the 475-service day: planned overtakes 480 (459), booked holds 96.5 h at 753
calls (91.5 at 722), over the caps 47 (44; the three more are the two locals', 9 min in all),
longest 34 (the same), instant checks 0 too fast / 0 meets / 4 headway (the same), unresolved 1.
458 of the 475 services are as they were; the rest are the old full-length pair and the
quiet-hour trains planned around the new ones (their numbers shift: the added locals are
L227-L256, the mails M151 and M152). `--check` REPRODUCED. `tests/test_full_length_trains.gd`.

**Trials** (one run each, the shipping dispatcher with follow_main; longest wait / waits over 20
/ over 30; all 479/479, 0 events; `D5-*`; against follow_main on the 475-service day, `FM-*`):

| Day | 475 services | 479 services | Overtakes done |
|---|---|---|---|
| Normal | 25.7 / 4 / 0 | 21.6 / 4 / 0 | 484 (444) |
| Delayed (K1 10 min) | 24.5 / 5 / 0 | 24.3 / 3 / 0 | 450 (460) |
| M014 | 25.7 / 3 / 0 | 21.6 / 5 / 0 | 477 (451) |
| M012 | 25.7 / 4 / 0 | 21.6 / 5 / 0 | 474 (439) |
| K1 15 | 24.5 / 5 / 0 | 44.5 / 4 / 1 | 466 (460) |
| K1 20 | 30.1 / 8 / 1 | 44.5 / 4 / 1 | 466 (435) |

Unbooked waiting 76.8-82.2 h (75.3-81.9), time lost on runs 55.7-61.5 h (50.7-54.7): four more
long trains, two of them made to stand. K1 15 and K1 20 are one day again (K1 leaves 23.0 late
in both). **The exception**: on those two days L156 (the 21:28 Thiruvananthapuram Central-Kollam
local) is held for one express after another: 23 min at Murukkampuzha, 15 at Kadakavur and 44.5
at Varkala (23:23-00:16, for M066 at 23:41, M143 at 00:05 and M106 at 00:11), and reaches Kollam
92 min late. On the other four days it runs to time. The dispatcher's hold for an overtake has
no limit on a train's holds in a row, nor does it send a late local on to the next loop when
the express is still 18 min away: the fault of L166 at Paravur and L160 before it, not yet mended.

### A local held for one express after another: rules overtake_worth and hold_limits (10 December 2026, night, other PC; NOT merged)

On branch `next/overtake-worth` (off `route/junctions-and-kinks`, R122). The user: "a local
should not be sidelined for a train 18 mins behind when the next loop could be 5 mins away. Be
careful not to introduce deadlocks".

**Traced** from the shipped 22:00 state (`.local` probe that restores a five-minute state and
prints the dispatcher's reasoning for one train): L156 arrives at Murukkampuzha with S044 7 min
behind; had it run on to Kadakavur's loop S044 would have lost 23 s. The forecast named
Murukkampuzha, and where the forecast names a station `conflict()` takes the stand without
weighing it (the loss test of overtake_loss ran only where there was no forecast). L156 stood
12 min, then 8 more for M147: 20 min, on the Up main, the expresses round it by the loop.

**Rules** (`DispatchEngine.rules`, both on on the branch; `priority_dispatch.conflict`):
- `overtake_worth`: a stand the forecast names is weighed as any other, less what the follower
  loses passing round a train on its fastest road (`_pass_cost`); only on double line with a
  passing place ahead, otherwise the forecast's choice stands. `tests/test_overtake_worth.gd`.
- `hold_limits`: on double line no stand for an overtaker due more than 10 min away, and a
  train that has stood 10 min at the station is held again only for one within 4 min.
Both can only take holds away; neither touches crossings or single line.

**From saved states** (38 windows of 45 min over the 479-service day, both rules off against
on): waiting 7929 -> 7774 min (locals 4650 -> 4522, the others 3279 -> 3251), trains standing
10 min and more 111 -> 106, no events, no window with the fast trains or the longest wait
worse, 21 identical.

**Six full days** (one run each; longest wait / waits over 20 / over 30; all 479/479, 0 events):

| Day | Without | overtake_worth | Both |
|---|---|---|---|
| Normal | 21.6 / 4 / 0 | 33.5 / 4 / 1 | 33.0 / 3 / 1 |
| Delayed | 24.3 / 3 / 0 | 31.5 / 5 / 1 | 31.5 / 5 / 1 |
| M014 | 21.6 / 5 / 0 | 33.5 / 4 / 1 | 33.0 / 4 / 2 |
| M012 | 21.6 / 5 / 0 | 29.5 / 4 / 0 | 33.0 / 6 / 2 |
| K1 15 | 44.5 / 4 / 1 | 31.5 / 5 / 1 | 31.5 / 5 / 1 |
| K1 20 | 44.5 / 4 / 1 | 45.2 / 8 / 1 | 45.2 / 8 / 1 |

Time lost on runs 53.3-57.3 h (55.7-61.5), unbooked waiting 76.5-82.4 h (76.8-82.2). No day
stops. **Not merged**: four days have a longest wait above the day without the rules. The
long waits are elsewhere each time and none is a hold the rules decide: L255 (the full-length
local) 33 min at Kayamkulam for two expresses and a block, L106 31.5 min outside Sasthankotta
for a platform, L007 45 min at Tirunettur for Kumbalam's one face (single line). A day run
differs from another by where its lateness lands, so one run a day does not separate a small
rule from that; the saved-state comparison does, and it is in the rules' favour.

## Known issues

- **Realistic halts and stand-offs** (8-9 December 2026, `next/physbook`, not yet re-made): the day (y4: 447
  services, K1 07:07, the dispatcher rules serving_side, section_release, stock_escape) books 88.5 h of holds at 697 calls (R118 122.1 h at 782),
  none over 45 min, 45 over the research's caps; longest waits 26.8 min normal, 27.4 delayed, no wait
  over 30 on any of the six days; recommended READY with noted exceptions; see "The combined day and
  verdict: halts and stand-offs". R118's day (S1's pack with L191 moved, overtake_loss and
  crossing_outsider_wait) is the one installed until then.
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

### The day re-made with these rules (24 December 2026, main PC, R128)

Normal run with saved states and K1 held ten minutes at 07:15, both 458 of 458 with no events. The figures are the trial's
to the last one: as booked, Vande Bharats 16 of 16 within 10 min, mean 1.3, worst 5 (R127 14, 2.6, 15), all trains 5.55 min
(6.26), longest wait 31.0 min (33.0); with K1 late 15 of 16, 1.9, 11, longest wait 22.4. 373 overtakes (368) and 3,388
crossings (3,375). 841 saved states read back, packed to 524 MB, 64 replays recorded and sealed. Until 03:30 the day is
R127's to the bit, so `reseal-day.mjs --bootstrap` took the old proof for this day's: `--force` was right there.
