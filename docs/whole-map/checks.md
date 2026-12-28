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

The new plan 6622f779 (580 trains, map a0a25fd9) in the quick check: 0 fail, 3 look, 23 pass. Its trials are to come.
