# Checks for the whole-map day (branch `next/wm-checks`)

How to say quickly whether a planned day is good. From the pack alone in seconds (1), from a day run in
pieces (2), from a fair set of disturbed days (3), and one table for the owner (4).

Python below is `python.exe -I` (3.12).

## 1. A pack in seconds: `tools/whole_map/day_quality.py`

    python tools/whole_map/day_quality.py <pack.json> [<pack.json> ...]            verdict table, side by side
    ... --details            every finding of the checks that are not a pass, worst first, and trains by stretch
    ... --details=small_halts,empty_hours --most=0        all of the named checks
    ... --train=K1           one train at every station, with who passes it and whom it meets
    ... --station=TCR        everything booked at a station
    ... --json=<file>        for other tools

It follows every train over the track from call to call (`day_model.py`), so it knows the stations a train
passes as well as those it calls at. The railway is `tools/whole_map/railway.json`, made by
`tools/whole_map/export_railway.gd` in half a minute. **If a pack is made for another map the tool says so:
export again**, and keep the old file as `railway-<first 8 of its signature>.json`: a pack finds its own map by its
signature. `railway-cc2cc390.json` is the map before the mapped loops (the present day, the candidate); it also names
the switch the game needs to build that map, and the runs set it. Major station, small station: the planner's own rule (`physics_booking.majors`).

What it does not do: running times against the engine's power, and block signals. `tools/check_day_pack.gd`
does those (a minute, needs Godot). Run both on every plan.

**How far to believe it.** Times at stations passed without a call are the booked run shared out by the
speed limits, good to about a minute. Of the overtakes it finds on the present day all 514 are booked in the
pack as such, and none is found that is not; the pack's other 75 are where the two ways part (a junction), or
the passer goes a few minutes after the hold; the tool counts 65 of them. No passing between stations on either day. "No reason" means nobody passes and nobody
is met during the stand: six looked at by hand were so (L186 at Chalakudi 10:40, 14 min: the next train its
way comes at 11:07).

**Passing times.** Without `--passing=<file>` the time of a train that passes a station without a call is an
estimate, and it can be over a minute out: `planner` found M064 leaving Cherthala 89 s after S070 passes where the tool
said 14 s. Findings that rest on one are marked and do not count for the verdict. With the planner's file
(`tools/timetables/whole_map/plan.mjs --passing=`) they are the plan's own times; a file of another day is refused.
Counted by booked calls only, both older days have no crossing under a minute and no trains under two minutes
apart; the first draft has 51 such crossings.

On the first whole-map draft (71334935) seven single-line crossings were followed by hand in the raw plan and
were true. (Two more were first reported as true too, but rested on an estimated passing time: M110 at Turavur, S044 at
Vayalar.) So were seven empty stretches of hours and two stands without a reason. Six findings about names
were not: trains named for Coimbatore that leave the map beyond Dindigul go round by a way that is not on it. The tool
now gives such trains in one line and leaves it to the reader.

**The limits** are in `LIMITS` with where each comes from. They are set so that what the owner has ruled out
fails wherever it is (a booked stand over 20 min at a small station, over 30 at a major one, a meet on single
line), and the rest fails only when it is clearly worse than the present day. So the present day itself fails
on its long stands at small stations; that is meant.

## 2. A day in pieces: `tools/whole_map/day_pieces.py`

    python tools/whole_map/day_pieces.py run <pack.json> <out> --jobs=3 [--pieces=6] [--warm=60] [--ring-guard]
    ... --states=<folder>    go on from saved states of an earlier run of THE SAME pack, for a changed dispatcher
    ... --only=2,3           some of the pieces, for a look at some hours
    ... --plan=<day.json>    a disturbed day (section 3)
    python tools/whole_map/day_pieces.py agree <out> <whole day's audit.json>

It writes `<out>/audit.json` like a whole day's, so every report reads it. The runs are
`tools/whole_map/day_run.gd`, which also stops at a given time, starts from a saved state and makes things go
wrong; it is made on `prepare_timetable_variant.gd` and changes nothing in `sim/`.

Two ways to begin a piece:

- **From the plan** (no `--states`): works for a pack that was never run. An hour before the piece counts,
  every train that should be on its way is put at the next signalled station it passes, at its booked minute,
  from a stand. The hour is for the lateness to build up again. What was already wrong before that hour is
  not there: trains begin on time.
- **From saved states**: only for the same pack, for a change of the dispatcher.

- `--late=<audit.json>` says how late trains are when they are put on the way: from an earlier run, by default the
  installed day's. A train the earlier run had is as late as it was there; another as late as some train of its class
  (`--typical`: all of them so). `--late=none` starts everyone on time; **do not use it to judge a plan**.

**How well it agrees with a whole day.** The present day on R130's code, six pieces, trains as late as on R130's
*other* day (K1 10 min late), against the whole day as booked. The last column is what R130's two whole days
differ by between themselves, so what any small change does.

| | in pieces | whole | the other whole day |
|---|---|---|---|
| Vande Bharat within 10 min; mean late | 94 %; 2.6 | 100 %; 1.3 | 94 %; 1.9 |
| superfast within 20 min; mean | 83 %; 8.4 | 87 %; 7.4 | 87 %; 7.1 |
| mail within 30 min; mean | 95 %; 7.9 | 98 %; 6.6 | 97 %; 6.5 |
| stopping within 45 min; mean | 99 %; 4.8 | 99 %; 4.4 | 99 %; 4.4 |
| waits over 10 / 20 / 30 min | 57 / 3 / 1 | 37 / 4 / 1 | 36 / 3 / 0 |
| hours of waiting | 71.5 | 64.9 | 64.6 |
| finished | 456 of 458 | 458 | 458 |
| calls within 2 / 5 / 10 min of the whole day | 65 / 79 / 90 % | | 80 / 89 / 95 % |

- It is **a little too strict**: mean lateness 15 % too high, up to 6 points fewer trains within their limits, half as
  many waits again over 10 min. A plan that is good in pieces is probably good; one that misses by a few points may be too.
- It does **not** find the same long waits: of the eight longest of the whole day two came again (M083 before
  Shoranur, L138 at Ernakulam). A single train's result means nothing. Nor do two whole days agree on that.
- Two trains "not finished" (L026, L075) had only not come in 25 min after their piece ended. It cannot say whether
  every train finishes, and a stand-still that takes hours to build up may not show. Only whole days say that.
- With `--late=none` 08:30 to 12:00 came out half as late as the whole day (1.5 to 2.4 min against 2.8 to 4.1),
  and that did not mend within four and a half hours.
- This is one day and one timetable. Lateness from an earlier plan was not tried on a changed one: if the new plan is much
  better or worse, the first hours of each piece still carry the old plan's lateness.

**Time.** 20 to 30 min a piece with three at once and other work on the PC: about 75 min for all six, against 108
min for the whole day. **The 20 to 30 minutes hoped for need six processes at once** (not tried), or one or two
pieces of the day with `--only`. **So the lead decided: whole days side by side are the trial; the pieces are
for a look at one stretch of hours** (`--only=3`), with the limits above.

## 3. Disturbed days: `tools/whole_map/disturbed_days.py`

    python tools/whole_map/disturbed_days.py list <pack.json>            what goes wrong on each day, in words
    python tools/whole_map/disturbed_days.py run <pack.json> <out> [day ...] --jobs=3 [--ring-guard]
    python tools/whole_map/disturbed_days.py accept <pack.json> <out>    all six and knot, four at once, and <out>/report.md

`accept` is the acceptance in one command. Given again after a break it runs only the days that are missing, a
day that was cut off from the last state it saved, and it refuses a folder with runs of another map, dispatcher or pack.
Long waits, trains waiting for each other in a circle and four that stand at neighbouring stations are told as they come
(`run_watch.py`). With under 1.5 GB of memory free for a minute it stops the youngest day and runs it again later.
It keeps the railway every two hours in `<day>/at`, and beside it what the run had noted (`.record`); an empty file
`save-now` in a day's folder saves both at once. A day that goes on from there (`day_run.gd --resume`) is the unbroken
day, and the report marks it ("Run without a break: no, went on from 08:20"). Compared from 08:00 to 08:40 with a break at 08:20,
two trains held across it and a slow section: not one difference in any time, wait or dispatcher's note.

At first three times at calls differed by a second or less. That was no rounding: `Snapshot.capture()` leaves two clocks out of a
trial's state, when services next enter and since when a train gives way to a Vande Bharat. **A player's save keeps both**
(`sim/world_snapshot.gd`), so the game does not have this. `day_run.gd` now puts them in as well. States made with `--save-at` by
`prepare_timetable_variant.gd`, or by `day_run.gd` before this, still lack them.

**The six days of the acceptance set:**

| day | what goes wrong |
|---|---|
| calm | nothing |
| usual | 12 trains of all four classes 5 to 20 min late, 05:00 to 22:00 |
| usual2 | the same with another draw |
| slow | two sections at 45 km/h for four hours each, morning and afternoon, and 5 trains late |
| stands | three trains stand 20 to 25 min longer at a major station, and 5 trains late |
| evening | 20 trains 10 to 20 min late between 14:30 and 21:00, when most trains run |

A misfortune is drawn as a place, an hour and a class, not as a train, and the plan's nearest such train
gets it. So the present day, the candidate and the new plan meet the same luck as far as they have such trains.
The draw is from the day's own seed: the same every time. The two holds of the older trials are there as
`k10` and `m10`, for comparing with older tables.

**A seventh day, `knot`, is not of the set.** It is aimed at the lock-up of two trains each way at neighbouring stations of
a single line where a road has no platform (found by `dispatch`, in R130 already). It takes the closest such places of
the plan itself and holds the earlier trains so that all four come in together by the plan. For proving the mend;
not run yet.

A train is held at its last major station before the place drawn, past its booked time there; if it comes in
late anyway, only what is left of the hold counts. A slow section is a speed limit on the track, which the
drivers and the dispatcher both see; nobody is told beforehand. Checked on half an hour of the present day: seven
trains took 494 to 496 s over a section of 7.0 km at 45 km/h that takes about 260 s without, the one that was in it when the
limit ended 330 s; a train held 12 min at Kozhikode was let go 12 min after its booked time to the second,
and only its wait after that is counted as one.

## 4. The owner's table: `tools/whole_map/trial_board.py`

    python tools/whole_map/trial_board.py "New day:<pack>=<out>/calm,<out>/usual,..." "Present day:<pack>=..." --each
    python tools/whole_map/trial_board.py waits <pack> <run> --over=15       every long wait, where and why

One column a plan. A train that did not finish counts as outside its limit. "Waits" are unbooked ones. A wait
at a signal counts by the station the train waits for, the next one on its way: 30 min outside a major station,
20 outside a small one, a halt too. A junction's cabin is no station; a train on a loop beside a platform is at
that station. Waits at signals have lines of their own as well, since they look worse than a stand at a
platform. On R130's normal day the longest is M083, 27.5 min before Shoranur Junction, and L226's 20.2 min
before Punkunnam is over the limit.
"Minutes others lose for a minute put in" is a sum over trains nothing was done to, against the same plan's
calm day. **On one day alone it says little**: with K1 10 min late the others together were 63 min *earlier*
than on the calm day, 31 trains over 5 min later and 34 over 5 min sooner. Any small change shuffles that many.

**Never across makes.** Every run of `disturbed_days.py` and `day_pieces.py` writes `made_of.json` beside its audit: map,
dispatcher (with its native library) and pack, each by content and by the commit that last touched it. The table
shows them on top, refuses a column whose runs differ (`--mixed` forces it), and says so when two columns do.
`--owner` prints only the rows an owner asks for, with the makes under the table. What a run's record cannot say stands in a
`note.json` beside it (`cells`, `made`, `under`): such a cell has a star, and the reason is under the table.
`python tools/whole_map/made_of.py <run>` reads it. The installed audits of R130 have none: "not noted".

**What a day did besides being on time**: `day_facts.py <pack.json> <run folder>`: trains that overtake ten or are overtaken ten times, booked and made; engines alone; what ran at the peak, with the rakes
on their way to a start and the ended trains apart; ended trains no yard road could take, by station; what a step of 2 s cost, by three hours. The yards and the rakes apart are noted by `day_run.gd` from
28 Dec 2026 on; earlier runs say so.

### A wait written down at the station behind (mended 27 Dec 2026)

The recorder (`tools/prepare_timetable_variant.gd`) named the place of a wait by cutting the road's name at the first `_P`. That turns `STKT_P3` into STKT, but also the line block `PLL_PGT_D6`
into PLL wherever the next station's code begins with P (Palakkad, Podanur, Punkunnam, Perinad, Pattambi and others). A wait at a signal on such a block was counted at the station
behind instead of the one ahead. Mended there (`place_of`), and in `trial_board.py` for runs already recorded: such a wait is known by its signal, and by the train never having
stood at that station for so long. A wait at the border counts by the border station, as before. Runs without passages (the 550 candidate) go by the signal alone.

What it did to the tables: **no longest wait and no wait over a limit changes, in round 1, round 2, the present day or the candidate.** In rounds 1 and 2 one wait moves on every day, M005,
9.3 min before Palakkad (had counted at Parli, limit 20, now at Palakkad, limit 30), and on evening S113, 1.3 min. The present day: five, up to 4.3 min. The candidate: 53, the longest M016, 12.3 min.

Checked by another way than the board's own: every wait of a minute or more in the twelve runs of rounds 1 and 2 against the times each train recorded (it stood there that long, or took that long
from the station before to the one ahead). Before the mend two or three a day did not show; after it 5 of 4053, all at junction cabins with roads of their own (SRRB, ERSD), which split
the journey: L125 16.3 min before Shoranur, the others under 6. None is near a limit.

## 5. What was booked and not carried out: `tools/whole_map/undone.py`

    python tools/whole_map/undone.py <pack.json> <run> [--passing=<file>] [--short]

Every booked overtake and single-line meeting that was not done where booked, with the two trains' times there, sorted by
which of the two was off its time; and every train that started late at a station, with who stood on its road.
`planner` has `carried_out.py` for the same count. The two agree on meetings; that one misses some overtakes at
junctions (nine on 4f8f1d2e, seven of them at Kayamkulam) that by the trains' times on the roads were done.

**4f8f1d2e, as booked:** 13 of its booked overtakes were not done (and 33 were done at another place), and 5 of the meetings on
single line. Of the 13 one was a rule of the dispatcher's on the way; the others came of a train that was off its time or had no
loss in it. **One booked call in five was made on another road than booked** (1555 of 7636; at major stations two in five).
29 of 376 trains started over 4 min late, 14 of them with a train booked elsewhere on their road. `dispatch` made two rules for it.

`tools/whole_map/test_checks.py` (seconds) spoils a good day in one way at a time and asks for the finding.

## 6. What a step of the railway costs at the peak

`tools/step_peaks.gd` (1/30 s, as in the game) and `tools/benchmark_fast_forward.gd`, headless, the days in turn, on a PC that others
were using: to compare, not to take as absolute. Dispatcher 434836fb; present day at 18:00 with 100 trains, 4f8f1d2e at 18:30 with
123, its peak.

| | present day | new day | |
|---|---|---|---|
| median of a step (3 rounds) | 3.3 to 3.5 ms | 4.6 ms | a third more, for 23 % more trains |
| 95 / 99 of 100 steps under | 11 / 15 ms | 13.5 / 18 ms | of 33 ms at normal speed |
| longest of 6000 | 40 to 45 ms | 43 to 44 ms | the same |
| fast-forward, simulated by real seconds (2 rounds) | 9.8, 9.9 | 8.3, 8.6 | 14 % slower |

At 16:00, with 112 trains, the new day's median is 3.9 to 4.5 ms. What grows faster than the trains is the choice of roads
(`d.evaluate`, `e.candidates`), `d.prepare_approach` and `passengers_and_depots`. The two days run on different maps, so not all of
it need be the trains.

**The net over close tracks costs nothing that can be measured.** Dispatcher af1e0356, map a0a25fd9 (253 places), one state at 18:50 with 113
trains, a draft of the final day. On and off were run at the same moment, five pairs, so that both met the same load:

| | net on | net off | on by off, pair by pair |
|---|---|---|---|
| median of a step | 2.60 ms | 2.62 ms | 0.96 to 1.02 |
| 95 / 99 of 100 steps under | 10.3 / 15.4 ms | 10.4 / 15.6 ms | 0.96 to 1.03 |
| fast-forward | 11.7 | 11.7 | 0.98 to 1.02 |

Run in turn instead, the same test gave medians between 2.3 and 4.0 ms for either, by what else ran on the PC. **For a difference under a
fifth, run the two side by side.** The figures of the two tables here are of different hours and are not to be compared.

**The final day (6622f779) against the present day, side by side in the same way**, three pairs each. Both ran on dispatcher
af1e0356, each day on its own map; the final day by `planner`'s run from midnight:

| against the present day at 18:00, 98 trains | final day 18:00, 112 trains | final day 18:30, 118 trains |
|---|---|---|
| median of a step | 14 to 27 % more | 26 to 34 % more (3.7 for 2.8 ms) |
| 95 of 100 steps under | 14 to 19 % more | 33 to 35 % more (13.4 for 10.0 ms) |
| 99 of 100 | 14 to 18 % more | 29 to 39 % more (19.1 for 14.4 ms) |
| longest of 3000 | 29 to 34 for 28 to 35 ms | 36 to 38 for 26 to 32 ms |
| fast-forward | 10 to 12 % slower | 20 to 21 % slower (8.6 for 10.8) |

A state that was started in the afternoon (a draft, 113 trains at 18:50) came out only 1 to 5 % dearer than the present day: such a
state has the traffic but not the cost. **Time a step on a state of a day run from midnight.**

One part stands out at 18:30: `service_entry`, once a second, is 9 ms there (present day at 18:00: 1.5). See 2 in the list below.

### The parts of a step, and what could be cheaper without changing any result

The final day at 18:30 (118 trains) against the present day at 18:00 (98), three paired profiles of 100 s, mean ms a step. The
parts sum to **5.23 against 4.16**. "d." and "e." and "s." are inside `dispatch_and_signals`, and `e.candidates` inside `d.`

| part | present | final | more | how it comes |
|---|---|---|---|---|
| dispatch_and_signals | 1.29 | 1.63 | 0.34 | |
| - d.prepare_approach | 0.31 | 0.53 | 0.23 | up to 21 ms in one step |
| - e.candidates | 0.24 | 0.33 | 0.10 | 5 to 20 ms, about three times in 2 s |
| - d.policy_scan | 0.18 | 0.25 | 0.07 | 7.5 ms once a second |
| - d.evaluate | 0.31 | 0.25 | -0.06 | |
| - d.predictive | 0.19 | 0.21 | 0.02 | 5 ms once a second |
| - s.automatic_blocks | 0.12 | 0.16 | 0.04 | 2.3 ms twice a second |
| fused_trains | 1.15 | 1.34 | 0.19 | every step, by the number of trains |
| step_trains | 0.67 | 0.80 | 0.13 | every step |
| step_prelude | 0.45 | 0.53 | 0.08 | 3.8 ms in every seventh or eighth step |
| service_entry | 0.03 | 0.27 | 0.24 | 8 ms once a second |
| route_release | 0.24 | 0.27 | 0.03 | every step |
| passengers_and_depots | 0.07 | 0.18 | 0.11 | small, in many steps |

In the order of what they promise. None is done; the proof of each is an identical replay.

1. **All 3417 signals listed again whenever one route changed** (`_claims_dirty`, `relist_routed` in `RailWorld.step`). 123 of 900 steps begin
   so, and take 3.7 ms more than the others (7.8 for 4.1); the listing alone is 2.6 to 2.9 ms. Whoever sets `_claims_dirty` knows the signal: put
   that one in or out of the list, in the signals' order. Worth up to 0.4 ms a step in the mean, and most where steps are long.
2. **`service_lifecycle.seen_reserved` walks all signals in the script, once a second,** as soon as one train due to start gets as far as asking.
   1.9 ms when asked over and over, about 6 when it comes once a second. The routes are in the world's own index already
   (`_route_signals`, 1379 signals), and the native library lists them. Worth about 0.2 ms a step and a spike of 6 ms a second. (L209 at
   Shoranur, named earlier, is only the first to ask; its own questions take 1.2 ms, 1.0 of it the shunt's `try_start`.)
3. **The question about a home signal ahead** (`_prepare_approach`, `candidates`): 1 to 10 ms each, about once a second. **In 65 of 100 cases
   the answer is that of a second ago**, and those take half the time. Nearly all of it is `_admission_checks` (0.5 to 8 ms for the 2 to 5 roads together) and
   `Policy.choose_platform` (0.3 to 4.7 ms). What they ask of the station (claims, exits, roads to be kept) is the same for each road
   offered: ask it once a question. Keeping an answer from one second to the next would need to know all it read; not proposed.
4. **The scan for overtakes** (`Policy.scan`): 21 trains at their calls, 0.3 ms each, every second, and `arrival_table` 1.3 to 1.8 ms. 98 of 100 answers
   are the same as before. An exact short cut would be a bound that rules out most trains first: none faster is due within the time looked at.
5. **Every step walks all 580 trains for the 118 on the map** (`list_active_sync`, 0.14 ms alone, 0.41 straight after a step). Over the 118 alone it is
   0.08. A list kept when a train comes or goes would do. The rest of `step_trains` I could not account for.
6. `passengers_and_depots`: two and a half times the present day's. The depot turn of each train in a depot state is 0.002 to 0.004 ms, so
   that is not it. Not found.

Not worth touching: `way_out.reason`, asked once in 2 s, 0.8 ms (but 18 ms once); the fouling net; `apply_timed_limits`; reachability
and distances, which are kept. `fused_trains` grows as the trains do.

Asked with `tools/whole_map/probes/asked_again.gd` (each question once a second for every train, timed and compared with the last answer) and
`step_parts.gd`. Both ask from outside, so they also ask what the dispatcher skips: for a train that calls before its next signal the
engine asks nothing, and the probe's "candidates, next signal, running" counts those too.

#### Points 2 and 1 carried out (27 Dec 2026, branch `next/wm-steps`)

On dispatch's 187b2e45, two commits that change no result; not part of the acceptance runs. 3dd3ce5e: `seen_reserved` is gone; `reserved(road)`
asks only the signals whose routes can hold that road (`Planner.road_signals`), `reserved_from(road)` the signals standing on it. 5ef44468: after a
route change the native library lists the routes from its own copy (`list_from_mirror`, in place of `relist_routed`), without reading a signal, and
leaves an unchanged list alone. It needs its own railcore.dll (`tools/native/railcore/build.bat`); with an older one the step reads every signal as before.

Before and after side by side, the fingerprint of the whole railway after every simulated second (every running train, every signal, the dispatcher and its
plans, the order of the route list; once a minute the whole save as bytes):

| State of the final day (6622f779) | Compared | Same | Mean of a step, before / after |
|---|---|---|---|
| 07:30 | 600 s | all | 4.83 / 4.35 ms |
| 18:00 | 600 s | all | 5.69 / 5.33 ms |
| 18:30 | 600 s, and 40 min in steps of 2 s | all | 6.73 / 6.00 ms |
| 17:03, with trains held late on purpose (5 over 5 min at the end) | 600 s, and 40 min in steps of 2 s | all | 6.30 / 5.83 ms |
| 18:30, native core off | 180 s | all, and the same as with it on | |
| 17:03, with trouble on the line | 420 s | all | 7.62 / 7.05 ms (one after the other) |

The spread at 18:30, 9000 steps, side by side: median 3.41 / 2.97 ms, 90 of 100 under 10.4 / 7.4, 95 under 12.4 / 11.0, 99 under 19.0 / 18.8; steps over
16.7 ms 159 / 111. The longest steps (230 ms) are unchanged: here the forecast is worked out inside the step, in the game on another thread.

Trouble: a signal failed, a stretch without signals, one held at red, points stuck, a track occupied, a rail broken, an engine failed; a train with locked
routes deleted; one taken over, braked and given back; two routes put to red by hand and let go; a rewind of 25 s; saved and loaded. In the same run the short
way and the walk over every signal agreed for every road of the map, 14 times.

The commits: 3dd3ce5e, 5ef44468, 44ee60a9 (comment, and a core switched on again copies everything) change no result. The last, d7b2363b, can:

**A route set between two steps was missing from the next step's list** (d7b2363b, a line each in `_index_route_claims` and `set_route`, with a test that fails without it).
- What the player must do: hold a signal or a service and let it go again (or delete a service), at a moment when the dispatcher can set a route at once.
- What happens: the claims are made complete and `_claims_dirty` goes down, but the step trusts its old list. The route is locked and its roads are claimed,
  only the list lacks it, until any other route changes (as a rule within a second).
- What could follow: if that other route is set in the very same step, the claims are made anew from the list, without the first route. For the rest of that step
  a third route could be locked across it. Not seen; found by `verify_signal_trust` and by reading.
- The five game-step replays above came out the same with this commit, and so did 40 min in steps of 2 s from two of the states.
- R130 (a7d0d330) has the same lines, so it has the gap too. Read, not tried there.


## 7. What the trials said

The first plan with all trains, 4f8f1d2e (586), on dispatcher 434836fb and map 921192e1. All trains finished on all three days, no
safety event, no stand-still:

| | as booked | evening | slow |
|---|---|---|---|
| Vande Bharat within 10 min | 96 % (V015 outside) | 96 % | 96 % |
| superfast within 20 | 100 % | 99 % | 100 % |
| mail within 30, stopping within 45 | 100 % | 100 % | 100 % |
| all trains, mean late | 1.0 min | 1.5 | 1.0 |
| longest wait, major place (limit 30) | 22 | 23 | 22 |
| longest wait, small place (limit 20) | **22** | **22** | **22** |

Over the limit were M088 before Walayar and L246 before Madurai East. The first came of night minutes the plan had not allowed for on
the ghat (check `clock_limit`, added for it), the second of two trains booked on one road at Madurai.

The present day (458 trains) on the same dispatcher, as booked: all finished; Vande Bharat 94 %, superfast 87 %, mail 97 %, stopping 100 %;
mean late 5.3 min; longest wait 21 at a major place and at most 18 at a small one, so **there it is better than 4f8f1d2e was**. The run
was broken at 20:42 and went on from its state; counts of waits and overtakes before that are missing. The 550 candidate has one run,
by `dispatch` (c550a-normal), dispatcher not recorded: 95 / 88 / 97 / 99 %, 5.1 min, longest 33 and 25. Neither will be run again.

**The new plan 6622f779 (580 trains), as booked**, map a0a25fd9, dispatcher 1b2f8e5e (not the accepted one; run by `planner`): all 580
finished, no safety event, no stand-still, at most 120 trains at once. Vande Bharat 100 %, superfast 99 % (one outside: S069, 21 min),
mail 100 %, stopping 100 %; mean late 0.5 min; 11 trains over 5 min late at their end. Longest wait 18 min at a major place (S046, a
signal before Shoranur, 07:45 to 08:03) and 13 at a small one, both within the limits. Overtakes: 491 of 525 as booked, 27 at another
place, 7 not done; meetings 247 of 256. 10 of 369 trains started over 4 min late. **On no line of the table is it worse than 4f8f1d2e or
the present day** but for the cost of a step (section 6). The disturbed days are not run yet.

**Round 1: the second edition ab0fae4d (582 trains, fd1a73fbe2b7)** on dispatcher 187b2e45 (code of e6b22079, library 0e03d5e69d8e), map a0a25fd9. Every day
that ran: 582 of 582 finished, no safety event, no lock-up. The booked day is `planner`'s run (day2), of the same make file by file. `stands` and `usual2`
were stopped after a few minutes, because a fault of the driver in this dispatcher (a train that had braked for a red signal within reach of its platform came in too
slowly) is mended and all seven days run again.

| | as booked | usual | evening | slow | knot |
|---|---|---|---|---|---|
| Vande Bharat within 10 min | 100 % | 100 % | 100 % | 100 % | 100 % |
| superfast within 20 | 100 % | 100 % | 99 % | 100 % | 100 % |
| mail within 30 | 100 % | 100 % | 99 % | 100 % | 98 % |
| stopping within 45 | 100 % | 100 % | 100 % | 100 % | 100 % |
| all trains, mean late | 0.5 min | 0.6 | 1.0 | 0.5 | 1.0 |
| longest wait, major place (limit 30) | 13 | 14 | 14 | 13 | 15 |
| longest wait, small place (limit 20) | 13 | 16 | 17 | 15 | **21** |
| most trains at once | 121 | 123 | 124 | 121 | 121 |
| overtakes as booked / elsewhere / not done, of 524 | 501 / 19 / 4 | 487 / 28 / 9 | 468 / 42 / 14 | 499 / 21 / 4 | 485 / 25 / 14 |
| crossings as booked / elsewhere / not done, of 256 | 249 / 6 / 1 | 243 / 12 / 1 | 227 / 28 / 1 | 246 / 9 / 1 | 207 / 48 / 1 |

Over the limit: M042 at Turavur in knot, 21.5 min, until K1 crossed, which that day holds 20 min late on purpose.
A day takes about two hours with four at once, and 1.7 GB in the evening.

**Round 2: the third edition (582 trains, ed822b515452)** on dispatcher 4789b637, library 9ca49f602cac, map a0a25fd9. 27 Dec 2026, 11:26 to 15:28, all seven days in one go, four at
once. Every day: 582 of 582 finished, no safety event, no lock-up. The third edition differs from the second in M044 alone; the dispatcher in the mended driver.

| | calm | usual | usual2 | slow | stands | evening | knot |
|---|---|---|---|---|---|---|---|
| Vande Bharat within 10 min | 100 % | 100 % | **96 %** | 100 % | 100 % | 100 % | 100 % |
| superfast within 20 | 100 % | 100 % | 100 % | 100 % | 100 % | 99 % | 100 % |
| mail within 30 | 100 % | 100 % | 100 % | 100 % | 100 % | 99 % | 98 % |
| stopping within 45 | 100 % | 100 % | 100 % | 100 % | 100 % | 100 % | 100 % |
| all trains, mean late | 0.5 min | 0.6 | 0.8 | 0.5 | 0.7 | 1.0 | 1.0 |
| longest wait, major place (limit 30) | 13 | 14 | 16 | 13 | 13 | 13 | 15 |
| longest wait, small place (limit 20) | 13 | 16.5 | **20.3** | 14.6 | **20.3** | 16.8 | **21.5** |
| most trains at once (limit 135) | 121 | 123 | 124 | 121 | 121 | 124 | 121 |
| overtakes as booked / elsewhere / not done, of 524 | 501 / 19 / 4 | 487 / 28 / 9 | 481 / 34 / 9 | 499 / 21 / 4 | 496 / 24 / 4 | 467 / 43 / 14 | 485 / 25 / 14 |
| crossings as booked / elsewhere / not done, of 255 | 250 / 4 / 1 | 244 / 10 / 1 | 241 / 13 / 1 | 247 / 7 / 1 | 240 / 14 / 1 | 228 / 26 / 1 | 208 / 46 / 1 |

Outside their limits at the end: V004 on usual2 (24.7 min; the day itself holds it 20 at Nagercoil Town), M094 39.8 and S106 25.2 on evening, M045 34.1, M053 39.2 and M066 46.0 on
knot. Over the limit for a wait: L143 at Sasthankotta on usual2 and stands (below), M042 at Turavur on knot, as in round 1. The five days that ran in both rounds came out
the same, or within two crossings and one overtake of each other.

M044 on calm: left Palakkad road 4 at 07:05 as booked, stood at Kollengode road 3 from 07:29 to 07:41 while L030 passed (07:32 to 07:35), and at Minatchipuram road 3 from 07:57
to 08:07 while S039 passed (08:03). It ended 0.2 min late. In round 1 it left at 07:29.

The owner's table, where the board rounds to whole minutes: `trial_board.py --owner` (command in the round's folder); 20 there is 20.3.

### For the next version: L143 at Sasthankotta, 20.3 min on two unlike days (27 Dec 2026)

Found in round 2 on `stands` and `usual2`, to the same second on both; limit 20, so over it. L143 stood at STKT road 3 from 15:52:40 to 16:16:20: 7.0 min for M063
to overtake (booked there, but 10 min late), 9.6 for V014 to overtake (L143 is booked to stay ahead of it), 2.4 for L132, the rest for track not yet clear.

Where it comes from: M063 is booked away from Ernakulam at 13:23:42, and **every day** the empty train for S081 is in the south ladder before it. On calm, usual and evening M063
gets away at 13:28, 4 min late, still makes its meeting with M066, and its booked stand at Aroor takes the lateness up. On these two days the empty holds it until 13:29 or
13:30; M066 is then let onto the single line first (M063 +6 min), and at Vayalar M063 waits 5 min for S062, which it otherwise meets at Cherthala: +16 min from there, +10 at
STKT. Not traced: which of the delays drawn for the two days makes the empty hold it longer. knot has the same weakness in another form (M063 31 min late at Cheppad).

1. Plan (told to `planner`): the way of an empty train from the yard to its platform is not known to the planner; that is the cause, and it is in planner.md. S081 cannot go
   3 to 5 min later; M063 3 min earlier changes no other train but stands 16.6 min at Aroor, over the 15 wished for.
2. Dispatcher (told to `dispatch`): among trains of equal effective priority the one that has waited longer first, then by id. L132 came 11 min after L143 and went before it,
   because the age of both had reached the ceiling of their class (19 points, 380 s) and equals go by id. Tried, below.

**Cure 2 tried** (27 Dec 2026, in a copy, not in any branch): `sim/dispatch_engine.gd`, `_cycle_slice`, rows `[-priority, -waited_seconds(w, s), id]` instead of `[-priority, id]`, the
id taken from entry 2, behind a rule `longer_first` that is off by default. Five windows of two hours from the saved states of round 2, off and on side by side:

| window | trains that ran otherwise | longest wait off / on | waits in all, train-hours off / on | lock-ups |
|---|---|---|---|---|
| stands 16:00 to 18:00 | L143 4.9 min sooner at Kollam, L132 4.3 later | 20.3 / 17.9 | 20.29 / 20.27 | 0 |
| usual2 16:00 to 18:00 | L143 7.7 min sooner at Kollam, L132 7.5 later | 20.3 / 17.9 | 22.67 / 22.66 | 0 |
| evening 18:00 to 20:00 | none | 16.8 / 16.8 | 27.41 / 27.41 | 0 |
| knot 08:00 to 10:00 | none | 21.5 / 21.5 | 8.45 / 8.45 | 0 |
| usual 10:00 to 12:00 | none | 11.4 / 11.4 | 10.88 / 10.88 | 0 |

(Waits in all count from the start of the day.) So L143 comes inside the limit on both days, at the cost of L132, and the rule seldom acts at all. It does nothing for M042 in knot. Not
proved: whole days with it, a test of its own, other plans, the native core off.

**A day resumed from a saved state is not always the unbroken day.** With the rule off, two of these five windows ran exactly as in round 2; in the other three one train differed: M072 at
Podanur (not held for S087, 9 min sooner; both 16:00 windows) and M056 between Walayar and Podanur (up to 1 min; usual, 10:00). Found by `dispatch`: the forecast copies the speed
limits once, at the start of a run, so an unbroken day forecasts with midnight's limits all day and a resumed one with those of its hour. None of the seven days of round 2 was resumed, so the table is not touched by it.

`day_run.gd --resume` given without `--plan` ran a `slow` day without its slow sections: the plan was taken from the record after they had been laid. Mended: the record is read
first. The `slow` day resumed at 10:00, to 11:00, against the unbroken one: five trains differ before (all through the slow section), one after (K1 at Perinad, let go 8 min sooner; it
waits there for V006, which passes the slow section, so most likely the forecast again; not proved). `disturbed_days.py accept` always gives `--plan` again and was never affected.

## The trial of the fourth edition: calm and evening (28 Dec 2026)

Dispatcher 774225bb, library 55b3437a514c, plan 156c1381 (733 trains, pack 88b66e233767). Two whole days side by side, with other work on the machine. evening because its
twenty late trains fall into the plan's fullest hours. **All 733 trains finished on both, no lock-up, no safety event.** Every train in the time for its class.

| | calm, round 2 | calm, trial | evening, round 2 | evening, trial |
|---|---|---|---|---|
| trains | 582 | 733 | 582 | 733 |
| late at the end, mean min: all | 0.47 | 0.62 | 0.98 | 0.85 |
| Vande Bharat / superfast / mail / stopping | 0.26 / 0.35 / 0.65 / 0.42 | 0.07 / 0.63 / 0.56 / 0.71 | 0.91 / 0.79 / 1.09 / 1.04 | 0.34 / 0.90 / 0.78 / 0.92 |
| longest wait, major / small station, min | 13.2 / 13 | 27.0 / 20.07 | 13 / 16.8 | 27.0 / 20.07 |
| most at once (aim 135) | 121 | **140** | 124 | **140** |
| overtakes booked: as booked / elsewhere / not | 501 / 19 / 4 | 684 / 27 / 6 | 467 / 43 / 14 | 665 / 40 / 12 |
| overtakes made in all | 524 | 732 | 528 | 737 |
| late away from their first station by over 4 min | 10 of 371 | 30 of 459 | 14 of 360 | 34 of 447 |
| a step of 2 s, 06 h / 12 h / 18 h, ms | 206 / 173 / 258 | 254 / 286 / 284 | 206 / 175 / 274 | 252 / 287 / 294 |
| the day by the clock, min (round 2: four at once) | 123 | 174 | 126 | 176 |

**Over a limit:** L146 at Madukkarai 1,204 s, limit 1,200, both days: M153 and M156 are booked to pass it there, and M170 passes it as well. It is the latest train at the end too, 21.9 min.

**Worse than round 2: Kollam.** The three longest waits of calm are three trains that begin there: L178 27.0 min (held for V013, booked to pass it at Varkala), L127 20.8 (M061), M104 16.2 (V004). Of
the late starts 13 of 30 (calm) and 17 of 41 (evening, the trains held on purpose counted in) are at Kollam. All inside the limit of 30.

**More than 135 at once:** 13 ten-minute marks on calm, 12 on evening, between 09:40 and 18:40. The peak is before noon and the same on both days, so not from late running: at 10:20 139 trains,
of them 12 ended ones and 4 rakes on their way to a start. The plan had 133 at most. Trains in service alone: 134 at most (calm, 18:40).

**Ten overtakes:** S058, S074 and V017 made ten each, on both days. Overtaken ten times or more, calm / evening: L031 15 / 16, L077 14 / 15, L177 12 / 11, L146 12 / 12 (booked 8).
Corrected on 28 Dec 2026: I had first told eight for V017. `trial_board.py` counts a pair only when both come to the station from the same one before; V017 comes to Kayamkulam by Alappuzha and passed two trains
standing there that had come by Kottayam (calm M111 and M135, evening M135 and S079). `planner` saw it. `day_facts.py` now counts those where ways join as well, 29 on each day; the totals in the table above are without them, as in round 2.

**Engines alone** (L001, L005, L009, L017, L024, L279): all finished, L001 3.4 min late, the others early; longest wait 6.5 min (L001 at Coimbatore).

**Yards without a road:** none at Kollam or Thiruvananthapuram. Ernakulam only: M037 6 min from 06:20 on both days, S151 22 min from 22:58 on calm. The recorder is seen to work now.
`planner`'s two doubtful starts: L225 at Kottayam 7.1 min late, M141 at Palakkad on time, both days.

### Spells of dear steps, and a wrong silence in round 2

`day_facts.py` tells them now: ten minutes that took over 1.6 times what those around them took. Round 2 had five on every one of its seven days and I had not seen them: I had looked at the mean by three
hours and at the slowest step. `probes/dear_steps.gd` goes through a spell again from the day's own saved states and says which train and which question.

| day | spell | s by the clock / usual | train, booked away | one question, ms at most |
|---|---|---|---|---|
| round 2, calm (the other six alike) | 06:30 to 06:40 | 146 / 46 | K1, Ernakulam Jn 06:56 | 422 |
| | 08:20 to 08:40 | 320 / 93 | L080, Shoranur 08:56 | 569 |
| | 12:20 to 12:30 | 248 / 40 | L124, Shoranur 12:50 | 488 |
| | 15:00 to 15:20 | 285 / 91 | M094, Shoranur 15:36 | 454 |
| | 18:10 to 18:20 | 361 / 64 | L203, Ernakulam Jn 18:40 | 591 |
| trial, calm / evening | 08:00 to 08:10 | 363 / 64, 351 / 63 | L081, Shoranur 08:30 | 557 |
| | 12:00 to 12:20 | 495 / 143, 493 / 145 | L141, Shoranur 12:32 | 585 |
| | 15:10 to 15:30 | 314 / 142, 339 / 145 | M154, Shoranur 15:44 | 551 |
| | 17:50 to 18:00 | 374 / 68, 380 / 78 | L218, Ernakulam Jn 18:19 | 597 |
| | 21:20 to 21:30 | 312 / 64, 300 / 64 | L266, Shoranur 21:51 | 533 |

Always the same: a train that could come out of the yard early is asked for once a second of the railway's time, and refused. In the game the picture would stop for about half a second
once a second (`game`, from the code, not measured). The cause, found by `dispatch`: the question gathered all trains and signals before it was known that no yard road was free, and threw the answer
away; mended in 02ca8405 and 68dc584c. I had suspected the search itself: wrong. In all 1,025 s of 7,365 on calm in round 2, 1,376 of 10,442 in the trial. Replayed on 774225bb, so round 2's
with a later dispatcher than its own; the trains and minutes fit. Of evening only the 15:10 spell was replayed (M154 again).

### The slow day is written down

R134 took the old candidate timetable away, by whose traffic the two slow sections were drawn. They are in `tools/whole_map/slow_day.json` now, and the day written for round 2's plan is the same byte for byte.
`test_checks.py` takes that old timetable out of git.

### Not proved

The other five days; anything on R134's version; the step in the game itself (all figures here are headless, with other work beside them). Why L178 is held at Kollam and not at Varkala is not traced.
