# The dispatcher on a ring of lines (26 December 2026, branch `next/wm-dispatch`)

With the Pollachi and Madurai lines the railway is a ring. On a ring every station can be
reached from everywhere, one way or the other, and every train stands somewhere on every line's axis. Rules
that asked "can it get there" or "is it coming this way" by those two things went wrong.

## 1. A way round the map is no way

**The fault.** At Nagercoil Jn a train for Tovalai, 9.7 km on, "can reach its next call" by Thiruvananthapuram, Shoranur,
Pollachi and Madurai too. With the short way taken for a moment it was sent round, 565 km (L231, 24 December).

**The measure.** `RailWorld._reaches` now means: there is a way, and it is not more than 45 km (`RouteDistances.WAY_ROUND`)
longer than *the track between the two places*, turning round allowed. Not "longer than the other roads offered here"
(the trial's rule): when only the wrong way is on offer, or a rule asks about one road by itself, there is nothing to compare with.
And not a share of the distance: the next call may be 10 km off or 300.

Why 45 km: driving it takes about as long as the longest wait we allow anywhere (half an hour at 80 to 100 km/h), so
waiting for the right way is never worse. That holds for any map. On this one nothing lies near the limit:

| | longer than the track |
|---|---|
| The 1,046 legs booked from call to call, both days | 4.0 km at most |
| Every road out of every station on those legs that is right | under 5 km |
| Every road out that is wrong | 105 km at least |

(Between far places, Kovilpatti to Ernakulam and the like, everything from 0 to 1,500 km occurs; no leg is like that.)

**Where it is asked.** Every place that asked "is the distance finite" asks `_reaches` now: routes on offer, roads at the station beyond,
platforms, the player's choice of platform or route, rakes from and to a depot, shunts, turning in a yard, reversals,
stuck points. `is_finite(_stop_distance(...))` is true both ways out of every station: do not use it for this.

**A train already on its way round** (a save from before, a road set by hand before): when its next call lies ahead of it only round the
map, the long way counts for that train and it runs on (`RailWorld._leads`).

## 2. A timing point at the edge of the map is no call

A stop with a `boundary` (`PCO_PORTAL_D`) begins with the station's code. `LineFrames.call_code(stop)` gives the station a
stop is a call at, and "" for such a point; `receiving_berths.gd` and the rules that look for "its call here" use it.
A train may pass the last station before the edge without a call.

## 3. Wait only for a train whose own way leads here

`sim/booked_way.gd` keeps, for each train, the stations and single lines (with the direction) its way runs over from its last call
to its end, by the track. It depends on the layout and the calls alone. `_yield_single_line` and `_traps_follower` ask it, and so do an
overtake, a crossing, "a through train is due" and "the refuge is the other line's road" in `priority_dispatch.gd`. It only takes
holds away; it adds none.

## 4. The present day under these rules

`node tools/reseal-day.mjs --check`: not sealed, as after any change to `sim/`. The windows
replayed (10 minutes each, compared by the hash of the whole state):

- **All three rules:** 54 of 64 windows run, then stopped because the PC was wanted. 18 end
  differently (02:30, 03:00, 04:00, 10:30, 11:00, 11:30, 12:00, 13:30, 14:30, 16:00, 16:30, 17:00,
  17:30, 18:30, 19:00, 20:00, 22:30, 23:00), 36 the same. **The present day does not stay the
  same**; it must be made again, not sealed. The first one traced: S040 takes its booked road at
  Shoranur, from which it used to be moved for a "through train" that goes by the chord and never
  comes to Shoranur.
- **Rules 1 and 2 alone:** 02:30 and 04:00 the same, 03:00 different; the others not run. The
  03:00 one was compared field by field, minute by minute: no train, route, signal or decision
  differs; one line of the dispatcher's log does ("projected priority delay saved 0s at CBE"
  instead of 8s). S024 enters by the portal at Coimbatore, and that entry counted as a call at the
  station (rule 2). No fault.
- The whole present day has not been run with these rules here.

## 5. The mapped loops

**`short_main` (from next/wm-loops 6f8a4212): can a train stopped there by a red signal shut others in?**

- It cannot be asked to let anyone by there. A hold is given only to a train at its own call, or together with the road of
  a loop (`choose_platform`: `is_loop`); this road is neither.
- Where it stands, its tail covers the loop's points behind it. A train for the loop waits at the home for it; one in the loop
  leaves by the other end.
- **Off a single line it could**: those points are then also the way out for a train beside it that goes the other way. `passes`
  refuses that now (434836fb, `tests/test_short_main.gd`). The admission to a single line asks for a proper berth anyway, so this
  is a second lock on the same door.
- `tools/loops_lockup.gd` puts traffic by chance through such stations and wants every train to arrive.

**Sent round the loop for nothing** (`loop_for_hold`). In the first of those runs a mail and an express went through Ollur's loop at
34 km/h with the main empty, and nothing passed them: `conflict` said "give way", minutes ahead, and the hold was then refused, or
taken back one second later because the forecast had the pass further on. Now a train that does not call takes the loop only if
the hold would stand (`Policy.giving_way`); else it keeps to its main, or waits for it while it is still far enough off
(`follow_main`).

## 6. Needless waits

- **`hold_bound`**: all the giving way at one station together ends after 30 min at a station of five roads or more, 20 min at a
  smaller one, and half of that where the train goes on over a single line. Not for a Vande Bharat; never a crossing. It was tried
  on 24 December without the half (docs/new-day.md). It only ends the giving way: the train asks for its route like any other.
- **`keep_if_coming`**: at a crossing station with two platform roads one was always kept for a train off the single line, even
  with none in sight: no overtake was possible there at all (S041 and L036 at Kollengode and Pudunagaram, run wm1). Kept now only
  while a train whose own way leads over that line can be there within 20 min. What prevents a lock-up is `way_out`, which every
  admission asks as before; without that rule this one is off.
- **`another_open`**: "another road keeps the roads of the trains behind" counts only a road the train may really have.
- **`loop_between`**: a loop between the two mains, leading into both (Tanur, Tirur), is a train's own loop, not one across the
  other main. An Up train to be passed stayed on a main because the loop cost more, and the express went round at 29 km/h.
- **`rake_admitted`**: a rake in the depot takes the best platform the checks let it have, not only the best one. At Shoranur
  road 1 was kept from a rake while road 5 stood free, and it was still in the depot 20 min after its time.

A service may now have 96 stops, in a pack and in a save (49e1e5bb): the journeys round the ring have more calls than before.

Each has a switch in `dispatch_engine.gd` `rules` and a test (`test_turn_kept.gd`, `test_needless_waits.gd`).

## 7. A lock-up that is in R130 today (for the main PC)

**What happens.** On a single line, two trains one way stand on the two platform roads of a crossing station, and two the other way
on those of the next. All four wait for good; the trains behind them pile up. The game goes on, but nothing on that line moves.

**Where.** A station at the end of a single line (a line of the frame network, not the old coast) that has roads with a platform
**and** a road without one: Muthalamada, Minatchipuram, Kollengode, Pudunagaram for example. At least one of the four must be
a train that does not call there. It takes dense traffic: found with 14 trains in one hour between Palakkad Town and Pollachi
(seed 6 of `tools/loops_lockup.gd`; seeds 0 to 5 got through here before the mend, and were not tried on R130). R130's code gives the same 11 standing trains as this branch
did before the mend. No booked day is known to have met it. It can be met in play when trains are late or added by hand.

**How to know it.** Four trains at two neighbouring stations, each "Expect a wait before ...", naming one another.

**Why.** `way_out.gd` asks before each move whether some order gets every train out. It counts every road a train fits on, so
for a train that does not call also the road without a platform. `station_full`, an older check, counted platform roads only.
`way_out` allowed the fourth train in because a non-stop train could leave by road 3; `station_full` then refused exactly that.

**The mend** (rules in `dispatch_engine.gd` `rules`):

- `roads_agree`: `station_full` counts a road without a platform too, for a train that does not call and fits on it.
- `open_ring`, the net below it: where trains have each stood 2 min, each refused for another of them in a ring, one may go if
  `way_out` finds an order for all after its move. It overrules a dispatcher's check, never the interlocking.
  `way_out.openings` keeps each such move: the check that had refused, and who stood where.

To take it into R130 alone: the changes to `sim/way_out.gd`, `admission_reason` and `station_full` in `sim/dispatch_planner.gd`,
and the two rule names. Test: `tests/test_way_out.gd`, `test_a_ring_of_refusals_is_opened_where_an_order_remains`.

## 8. Every hold and its way out

The rule: a hold either ends by a clock of its own, or it **names the trains it waits for**. Names are what a lock-up is seen by:
where every train named stands refused too, and the waits come back to the first, `open_ring` lets one go if an order exists
(section 7). It follows only names, so a hold that names nobody hides the whole ring. `tools/loops_lockup.gd` prints
`NOBODY NAMED` for each train that has stood over 2 minutes with neither.

| What the train is told | Ends by |
|---|---|
| Booked departure / dwell until | the clock |
| Departure held for X to pass (`vb_close`) | 7 min after its own departure at most; X named |
| Expect a wait at S until X overtakes / crosses | X past, late, without a road, or itself held behind; `hold_bound` 20 min (30 at a station of 5 roads or more, half before a single line); X named |
| Expect a wait at S until X enters / clears (planned crossing) | the plan is dropped when all of it have stood 5 min (`plan_stalled`); the plan's trains named |
| Planned crossing platform; section kept for a plan | the same |
| Route left for X, which has waited (`turn_kept`, `room_kept`) | own wait 30 min, 10 min for `room_kept`; X named |
| Depot move waits for X (`rake_gap`) | 5 min before its train's departure; X named |
| Route held for X (`vb_path`) | 4 min at one signal; X named |
| Junction leg kept clear | named: whoever keeps the roads on from there |
| Waiting for a booked platform; empty rake waits for a platform | named: the trains on those roads or bound for them |
| X has waited longer for the single line (`alternate`) | own wait 30 min; X named |
| Wait: X has precedence; X goes first, to free Y (`_yield_single_line`, unblocker) | named |
| Every road is taken or promised; no free platform; remaining platforms reserved; preserve a receiving road; keeps the roads of the trains behind | named: the trains counted. On the single line itself the preferences end after 5 min (`section_release`) |
| Preserve a crossing platform / downstream capacity / onward route; both would be full | named |
| Keep a road for trains off the single line; last road on the other line's side | named: the trains coming |
| Its last free road is the way out for trains beyond (`way_out`) | named; refused only if an order exists without the move |
| Rake comes out first / uses the depot's way out first | 30 min late at most / 3 min before it uses it; X named |
| Wait for the junction at G | named, or the reason of the route beyond |
| Conflicts with a route, occupied, too close beside | the interlocking, never overruled; named |
| A depot rake at the neck (`shunt.gd`) | 7 min |

**No way out by itself, on purpose:** an operator's hold or signal, a disruption's hold, a missed stop, the emergency brake.
**Not a wait but a fault of booking or map** (it never turns to yes, other roads are asked): road too short, no platform face,
"cannot reach", "round the map", "cannot reverse towards", terminal platform that blocks the depot's line, a depot road that is
not the train's own.

Found nameless when this list was made, now named: the planned crossing's own hold and platform, `turn_kept`, `rake_gap`,
`vb_path`, the junction leg (which had no clock either) and the booked platform.

## 9. Planned crossings, the creeping driver, tracks too close

- **`plan_platform`, `plan_stalled`** (`sim/future_clearance.gd`). A planned crossing promised a train one road while its booking
  named another: refused the booked road by the plan and the promised one by the booking, it stood for good (Thiruvananthapuram to
  Nagercoil, seeds 221, 223, 226 of `tools/loops_lockup.gd`). The promised road is now allowed, a plan takes a booked road first,
  and a plan whose trains have all stood 5 min is dropped.
- **The creeping driver** (`sim/automatic_control.gd`, `rail_track.cpp`; R130 has it too). A train that was still rolling as its home
  signal cleared went on at walking pace to the platform. It now runs up under its braking curve. Needs the new `railcore.dll`
  (SHA-256 began `2fd3a28d`; section 12 has the present one).
- **Tracks that share no points but lie too close** (`sim/fouling.gd`, `RailWorld.set_fouls`). The map gives the places by metres
  (`sim/track_fouling.gd`). A route over the one track is refused while a route is set over those metres of the other, or a train
  stands or can come there; the same both ways. Two station roads that cannot both hold a train count as one road for `way_out`,
  `station_full`, the matching and the forecast. `tools/check_fouling.gd` lists what the map has to mend first.
  It is on for the railway with the mapped loops (`Kerala.close_tracks`; `TRAIN_GAME_CLOSE_TRACKS=0` turns it off, to measure).
  An automatic signal with such a place in its block is cleared by a route instead: its own route, set again behind each train,
  would keep the other track shut for good. On the map of 79bb38ec:
  253 places, none under a train at a platform, no two station roads that exclude each other, no such automatic signal; 6 under a
  train that waits at a signal: 5 on depot roads (a rake at its exit keeps the road beside it shut until it leaves, never itself)
  and the bypass at Nagercoil beside a depot's lead (a train is let onto the bypass only with a road for it beyond).

A train that has such a place behind it does not change ends while another has the other track there (`Fouling.may_turn`; the driver
asks again). What is left: a train that runs from one edge onto the next past no signal is only looked for on the edge its head
is on. Such joints are held by the route it came by; a player's unscheduled run after changing ends has no such route.

## 10. The windows for `keep_if_coming`, `another_open`, `loop_for_hold`

The planner's day wm2n (586 trains), each window from one saved state, the three rules in and out:

| Window | Times that differ | Longest wait, in | Unsafe events |
|---|---|---|---|
| 07:30-09:30 | 0 of 586 | 19.3 min | 0 |
| 11:00-13:00 | 0 of 586 | 11.7 min | 0 |
| 16:00-18:00 | 0 of 586 | 14.5 min | 0 |
| 18:00-20:00 | 0 of 586 (one passage, M105) | 18.1 min | 0 |

They stay in: on this day they change next to nothing, and each mends a case of another day with a test. One day on one map; late
days are not covered by this.

## 11. The booked road counts: `own_road`, `start_road`

The timetable says which road each call uses, and the dispatcher gave that no weight. On the day as booked 1555 of 7636 calls after
the first (20.4 %) were made on another road; at the major stations 40 %; of the starts 222 of 376. (An earlier 9 % counted
passages without a call; 1767 of 7848 had 212 stops at the map's edge in it.) Of the trains that started late, about half had
another train standing on the road booked for them.

- `own_road` (`choose_platform`, `_highest_platform`, `depot_starts.gd`): the booked road is worth 150 points, a preference only.
  A road taken, too short or without a face, an overtake, a late train and the way out of a full station all count for more.
  It is worth nothing for the main it is booked on while another train is to pass it there, nor ever for the main of the other
  direction: services made by hand are booked on the first road (`tests/test_loop_between.gd`, `test_overtake_booked_stand.gd`).
- `start_road` (`DepotStarts.start_roads`): a road from which a train starts within 20 min costs another train 500 points. The list
  is made again every 10 s.

Each window from one saved state of the planner's day wm2n, without -> with both rules, no unsafe event in any:

| | 08:30-11:20 | 11:00-16:00 | 16:00-18:00 | 18:00-22:40 | 16:00-20:30, `evening` day with delays |
|---|---|---|---|---|---|
| Calls on another road than booked | 219 -> 85 | 316 -> 135 | 163 -> 81 | 384 -> 163 | 401 -> 184 |
| ... with nobody on the booked one | 187 -> 64 | 265 -> 101 | 134 -> 62 | 325 -> 123 | 321 -> 116 |
| Booked overtakes done | 63 -> 65 of 69 | 101 of 119 -> 103 of 120 | 61 -> 63 of 68 | 107 -> 107 of 118 | 113 -> 120 of 149 |
| Starters' delay together, min | 104 -> 54 | 108 -> 80 | 29 -> 13 | 120 -> 87 | 157 -> 124 |
| Mean lateness, min | -0.2 -> -0.7 | -0.6 -> -0.9 | -0.3 -> -0.5 | -0.2 -> -0.4 | 1.4 -> 1.0 |
| Longest wait, min | 16.2 -> 13.2 | 18.9 -> 15.1 | 14.5 -> 14.5 | 21.1 -> 21.1 | 21.9 -> 24.8 |
| More than 10 min late | 5 -> 3 | 4 -> 2 | 6 -> 5 | 8 -> 7 | 18 -> 18 |

The second and fourth are with the rule as it is now; the others were run before it gave way to an overtake (in the two run both
ways that changed little: 8 and 11 more calls off the booked road, one more overtake). Both rules stay in. What is worse: single
trains (L120 on time -> 22 min late at Thiruvananthapuram's single line, L111 3 -> 9), and the longest wait of the delayed day
(L181, for Shoranur). All on the older map, one timetable and one set of delays.

## 12. Trains that begin their run, ending rakes, the middle loops' points

- **`start_way_out`** (`WayOut.shut_in`). `way_out` is asked when a train wants a route. A train that begins its run at a
  platform is put there without one, so nobody asked. At 11:26 in seed 540 of the Nilambur branch X5 was stood on Shoranur
  road 1, the only road that takes trains off that branch, with ten trains on it: until that second there was an order for
  all, afterwards none, and they stood for good. The code for starters is the same in R130 (that seed does not lock with R130's
  rules, but the gap is there). Now the question is asked first: the train takes another road of the station if one fits, else it
  waits outside, and its status names the road and the trains. A rake from a depot or a yard is asked for each platform
  before it comes out. A train that is on the railway, the player's too, is never held or moved by this.
  Counted wrongly by `way_out` before, and mended with it: a rake that has come out of a yard (as if gone), and a train that
  turns on its way (not followed at all; now up to the call after the turn, and all the way once it has turned).
- **Ending rakes and the yard** (`_highest_platform`). `own_road` kept a train that ends on its booked road even where that road
  has no way into the station's yard, and a rake from Shoranur then ran empty to Thrissur. A road with a way goes before a
  booked road without one; with a way from both or neither the booked road keeps its weight. Without a way for a rake arriving
  southbound: Ernakulam 1 and 3, Shoranur 1, 4, 6 and 8.
- **Points of the six middle loops** (`Berth.short_of`, `_train_near_switch`, `near_point` in railcore; found by `planner`).
  They have two distances: `clearance` (68-86 m) keeps the two leads apart, `standing` (12-61 m) is where a train on the loop is
  clear of both mains. The release of the points knew only the first, so a train over 475 m at Aluva kept the home signal behind it
  as long as it stood, and four booked overtakes failed. A body on the loop now holds the points to `standing`, one on a lead to
  `clearance` as before. Room between a train on the loop and any coach on another track, sway counted
  (`tests/test_middle_loops.gd`): Chengannur 1.11 m, Aluva 1.12, Tirur 1.53, Pattambi 1.59, Tanur 1.60, Kadalundi 2.32.
  New library, SHA-256 begins `0e03d5e6`. A library older than the scripts is refused, and the script path is used.

### What was shown for it (all on e6b22079, the code of the acceptance runs)

Final day (`final1.json`), against the planner's own run on 1b2f8e5e from the same saved states:

| | 11:00-14:30 | 16:00-18:30 |
|---|---|---|
| Trains whose lateness changed by more than 1 min | S069 11 -> -1 | M072 13 -> 0 |
| Longest wait, whole window | 13.2 min | 10.5 min |
| Unsafe events | 0 | 0 |

At Aluva S069 passes M065, which stands in the loop. S052, S077 and S150 were not run. In the evening window 38 rakes ended:
5 were stabled away from their end station before, 4 with the mend and 4 with `own_road` off. The other 14 of 18 until
18:30 were there before the window; most end at Kottayam and Palakkad, cause not looked at.

`own_road` off -> on in the evening window, with the mend: calls on another road than booked 197 -> 73, mean lateness -0.6 -> -0.8 min,
overtakes 71 of 74 both ways, starters' delay together 22 -> 27 min (worse).

## 13. The lock-up series

`tools/loops_lockup.gd`: trains at random times over one line, crowded; a run fails when a train has not arrived at the limit.
All on e6b22079 and the map of ea7e77cf, 150 seeds, **none failed**. "d": with two disruptions.

| Line | Trains | Seeds |
|---|---|---|
| Palakkad Town - Pollachi | 14 in an hour | 100-119, d 500-509 |
| Pollachi - Oddanchatram | 10 in an hour | 130-139 |
| Thiruvananthapuram - Nagercoil Jn | 12 in an hour | 220-229, d 560-564 |
| Kumbalam - Kayamkulam | 12 in an hour | 240-249 |
| Thrissur - Chalakudi | 16 | 300-309, d 520-524 |
| Calicut - Shoranur | 16 | 320-329, d 530-534 |
| Nagercoil Town - Nagercoil Jn and the bypass | 22 in 40 min | 0-9, d 600-604 |
| Shoranur - Nilambur Road, twice the real day | 12 in two hours | 200-209, d 540-549 |
| the same, dense | 12 in an hour | 200-209, d 540-549 |

- The Nilambur runs have a limit of 12 hours, the others 4. Dense, some take longer than 4 hours: slow, not locked. Seed 540
  waits up to three hours for the single line. The real day has at most 3 trains an hour there.
- `open_ring` opened 22 rings. Holds that named nobody: automatic signals, for seconds, and failures that end by their own clock
  (longest 12.6 min, a signal without light at Nagercoil).
- (Mended in section 18.) `way_out` gives up after 400 positions and then lets a train go. On the dense Nilambur branch it did so for minutes on end
  (seed 200, 9 or 10 trains). Nothing locked, but there the rule does not guarantee it.
- Not covered: the whole railway at once, other lines, more than two disruptions.

### For the main PC, in five lines

1. **Dispatcher**: the ring, the portals, single lines and middle loops have rules of their own; nobody is let in where the way out is shut
   (`way_out`, asked for starters too); the booked road is kept where nobody is in the way (`own_road`, `start_road`).
2. **Switches**: `rules` in `sim/dispatch_engine.gd`, each true or false; every rule added here is on (`open_ring`, `roads_agree`, `start_way_out`,
   `own_road`, `start_road`, `hold_bound` ...). `TRAIN_GAME_CLOSE_TRACKS=0` turns off the net for tracks laid too close together. `hold_bound` is not yet judged on four days.
3. **Library**: `tools/native/railcore` must be built again (`build.bat`). `NativeCore.available()` refuses a library without `RailTrack.set_standing`,
   says so and runs the slow script path. Built here with `next/wm-steps` in: SHA-256 `9ca49f60...`.
4. **Faults of R130 it mends**: shown there, the ring of refusals that locks a dense single line (section 7) and the creeping driver (section 9). In the same
   code but not seen to happen there: a starter put on the last way out (section 12).
5. **To be done there**: make the shipped day again. Until then seven old tests fail for want of it: `test_native_questions` 4, `test_benchmark_arrival`,
   `test_line_rings`, `test_reversing` 1 each. States saved on the old map are refused.

## 14. For later, in order of worth

1. (Mostly done, section 18.) A `way_out` search that never gives up on a dense branch.
2. `hold_bound` on and off on at least four days, and L075.
3. Step cost, from the list of `checks`: the look for overtakes, and the question asked at the home signal.
4. Depot roads at Kottayam and Palakkad: most rakes stabled away from their end station end there (18 of 231 in all until 18:30). Cause not studied.
5. Holds of 9 to 13 min for overtakes that are not booked, near the last call: M056, M107, M072, M065.
6. The single line at Thiruvananthapuram.

## 15. Two faults of this branch, found by the whole test suite on 27 December

Both came from a list of affected tests that was too short. Every test file is now run once on the final code, shared with `game`.

**Trains crept to their platform after a red signal** (from 42b929f4; `sim/automatic_control.gd`, `rail_track.cpp`). A train that had braked for its home signal took the speed at
which it came onto the platform's track, still gathering way, for its ceiling to the stop. Now it is noted that it braked for the signal, and that
brake has to come off before a braking counts as the one for the stop. The second half also cures a signal cleared at 10 m/s, which left a ceiling
of 10 m/s in R130 too. Tests: `test_station_approach` (let go from a stand, at 2.4, 6 and 10 m/s), `test_disruptions_join` (player and computer driver
past a failed signal with leave), script and library the same.

Final day (`final2.json`), 07:30-10:30, 187b2e45 against cc0b8e69 (the mend and `next/wm-steps`):

| | without | with |
|---|---|---|
| Arrivals changed by more than 1 s | | 12 of 2,561, all earlier, 424 s together |
| Largest | | V001 at Thrissur 140 s, V008 there 52 s |
| Trains kept to 7 m/s or less from 200 m out or more | 28, 1,000 s lost | 23, 628 s lost |
| Mean lateness, longest wait, unsafe events | -0.92 min, 9.3 min, 0 | the same |

What is left are mostly rakes on their way to their first platform: they brake for a low speed limit and keep to that speed. R130 has it too. Not changed.

**Failed points: nobody asked for them to be wound** (from f5da444f; `disruptions/roads.gd` `leads_to`). A train whose booked road was taken could have called on
the road beside it, which the failed points cut off. That road had only been found by a way round the map. Now a road of the calling station counts.
Without it the train stood until the points were mended. Only disruptions ask this. Test: `test_disruption_track`.

## 16. Known in this version: calls on the loop across the other main

Found by `test_mapped_loops` ("the dispatcher overtakes at Pudukad by itself"): the southbound local stood on road 3, the Up loop, and not on 4, its own. It crosses the
Up main going in and again coming out. Two things together: a service made by hand without a platform is put on the first road that fits, and rule own_road keeps a
train on its booked road. The rule leaves out the opposite main, but not a loop beyond it. The test now names platform 4, as a booked train has it. The mend is on the branch
`next/wm-own-side`; nothing in `sim/` changed here.

Counted over one whole day (`planner`'s day2, older code than 4789b637, 8,073 calls), with a platform loop of the train's own side empty during the whole stay:

- **35 calls stood on the far loop as booked.** 16 have a reason: at Shoranur (6) the own loops are too short for the train; at Palghat (5) and Podanur (5) the own
  loop does not lead from the last call or to the next one. 3 at Madurai cross nothing (roads 3 and 4 there are filed on the Up side, but reach either line without the other
  main). **16 have no reason that was found.**
- **40 were booked on their own side and moved across.** 15 of them are at Madurai and cross nothing, so about 25 are real. The cause is not proved. In 7 of 9 looked at, another train had
  left the booked loop 1.5 to 5.5 minutes before the arrival, so it was probably still taken when the route was set. Prove that first, before any rule.

"Empty during the stay" does not prove that the loop could be had when the route was set.

The booking itself can be put right in the timetable. 33 calls of the final pack are booked on the far loop although an own one fits, leads on, crosses nothing and
was empty from 5 minutes before the arrival; in 5 more it was empty only during the stay. `planner` has the list.

## 17. A railway loaded from a state ran on differently (only on next/wm-resume, for the next version)

`checks` found it: a day resumed from its saved state was not always the unbroken day (M072 not held for S087 at Podanur; M056 a minute out by Walayar). A state and the
recording's next one, five minutes on, are the same railway, so a state loaded and run on for five minutes must equal the next byte for byte. `tools/check_resume.gd` asks that.
Three things were not the same. R130 has all three.

- **The forecast's own map of the limits** (`predictive._worker._topology`). It was copied from the track once, when the first forecast was made. A day run from midnight so forecast
  the whole day with the night's 45 km/h on the four elephant sections by Palghat, and a railway loaded by day with 65. The unbroken day was the one that was wrong. No train drives by this map,
  it only decides which overtakes are planned. Now it follows the limits at 06:00 and 18:00 (where things go wrong it did already, `disruptions/edge_limits.gd`).
- **When services next enter** (`_next_service_entry`) was left out of a prepared day's states on purpose, and a train entered up to a second off. It is in every state now, and so is
  since when a train gives way to a Vande Bharat.
- **The costs of the routes from a signal** (`_route_options_cache`) were kept at the limits of the moment they were first asked for. 58 of 3,417 signals have a route over
  a track with a limit by the hour, and four of those have a choice of roads. The order of the roads is the same by day and by night at all four, so no train went another way: only the figure in the
  record differed (M112 at Walayar, 19:25). They are now forgotten when the limits change.

One thing is left as it is: distances to a stop are kept by its place to a millionth of a metre (`sim/route_distances.gd`), so the last figure can differ with what was asked first.
Ten of 383 recorded states show it, one or two distances each, and nothing else. `tools/check_resume.gd` counts them apart.

Proof on the first recording (the 4789b637 rules; entry times worked out again and the forecast given midnight's map, as that day had it): 371 of 383 states run on to the next byte for byte, ten differ in
a last figure, one by the route cost above, one (the last) only because the recorder cuts its last step. Across 06:00, loaded at 06:10: without the mend the first difference came at 06:21,
with it none to 06:45.

**This changes the day, so it needs a new recording** and a new seal. Run `tools/check_resume.gd` on that before it is installed. Tests: `test_forecast_limits`, `test_save_service_entry`.

## 18. The next version (`next/tt4-dispatch`, 28 December, cut from 4863a065)

**Joined:** section 17's resume mends, and rule `longer_first`: of two trains at the top of their category the one that has waited longer is decided first, whatever its id
(before: the lower id). `next/wm-own-side` (section 16) is not in it.

**Windows on the third edition.** Off = 4863a065, whose forecast is given midnight's limits as its recorded day had them. On = everything joined except `rake_in`.

| Window | Arrivals changed | Sum | Longest wait, both |
|---|---|---|---|
| 05:50-09:00 | 0 of 1,205 | 0 | 10.4 min |
| 11:00-14:00 | 2 of 1,006 | 1.0 min earlier (M056) | 13.2 min |
| 16:30-19:30 | 2 of 1,231 | 23.9 min earlier (M072) | 10.5 min |
| 20:30-23:30 | 0 of 999 | 0 | 10.0 min |

`checks`' late day "usual", 10:00-12:30: 2 of 922, 1.0 min earlier. Their late "evening", 18:00-20:30, where 104 of 997 arrivals are over 10 min late: 0 changed. Their day "stands", 16:00-18:30: 15 of 1,033, 27.3 min earlier in sum; L132 comes 4.3 min later to Kollam and L143 behind it 4.9 min earlier.

Lock-up seeds: 40 of 40 passed (ten of them on dense Nilambur), no script error. Dispatcher test group: 413 passed, 0 failed.

**`hold_bound` alone** (all rules on against all but that one): no arrival differs in any of these seven windows. It does no harm and cannot be shown to help. It stays.

**A block is asked what it is.** Line blocks are named FROM_TO, so where TO begins with P a line block reads as a platform of the station behind it, and a portal (`CLT_PORTAL_D`) as a call
at the station before it. `LineFrames.call_code(stop)` and `LineFrames.platform_station(w, edge)` answer from the map now, everywhere in `sim/`. `can_defer_plan` was never misled in
16:30-19:30. The name loop of `_places` only made a list longer that is filtered again. "Does this train end here?" gave wrong answers at ten portals, but no arrival changed.
Test: `test_block_names`. Not mended, in `game/`: `dispatch_plan_map.gd` near line 772 and `disruption_facts.gd` line 449.

**The search for a way out** (`way_out.gd`) treats roads that are alike as one, drops a position from which some train can never arrive, and remembers long answers. Limit 1,200 positions (400).
Dense Nilambur: at most 67 positions and 2 ms, before 1,608 and 62 ms. 1,154 random lines: the same answer as the old search run to its end. Of about 30,000 harder random lines 13 need more than 400,
the worst 12,330 (0.5 s), and nearly all of those have no order at all; it can still give up there. Test: `test_way_out_search`.

**Cost of a step** (30 a second, other runs going on the PC, so only for comparison): with 119 trains at 18:40 median 3.3 ms before and 3.2 to 3.4 after, 1 in 100 over 14.8 and 14 to 15. At 09:00 with 104
trains 2.8 and 15; at 03:00 with 48 1.1 and 6. What grows with traffic is the look for overtakes. No fixed limit is near: a pack may hold 1,024 services, 96 stops, 8 MB. About 135 at once has not been measured.

**What limits the number of trains:** the throats of junctions with yards. Calm day, waits by cause: crossing moves 357 min, block ahead occupied 330, held for an overtake 144, single line 39. By place:
Kayamkulam 69, Madurai 64, Kollam 55, Thrissur 47, Ernakulam 43, Tirunelveli 42.

**`rake_in`, judged and still off (the lead decides).** `rake_gap` covers only rakes coming out of a depot. On that calm day rakes going in cost the other trains 202 min of waiting, those coming out 69
(a wait counts for each train its reason names). With the rule an ingoing rake gives way as under `vb_path`: only to a train of a higher priority within 150 s whose road can be set now and that is not held
itself, and at most 240 s at one signal. Test: `test_rake_in`. On against off, the same code:

| Window | Arrivals changed | Sum | Waited in all |
|---|---|---|---|
| Third edition 05:50-09:00 | 42 of 1,205 | 59.8 min earlier | 253 to 223 min |
| Third edition 11:00-14:00 | 19 of 1,006 | 35.8 earlier | 211 to 200 |
| Third edition 16:30-19:30 | 47 of 1,230 | 114.3 earlier | 343 to 334 |
| Third edition 20:30-23:30 | 16 of 999 | 9.2 earlier | 212 to 206 |
| Late day "usual" 10:00-12:30 | 8 of 922 | 18.1 earlier | 219 to 215 |
| Late day "evening" 18:00-20:30 | 85 of 997 | 69.3 earlier | 512 to 465 |
| Late day "stands" 16:00-18:30 | 44 of 1,033 | 41.0 earlier | 269 to 251 |

Longest waits are the same in all seven, no unsafe event. Single trains come later, at most 7.6 min (S092 at Aluva: an overtake moved to an earlier station). The price is paid by the rakes: on the late evening they
stand 111 min instead of 73, the longest 15.8 instead of 7.7 (L161, Kayamkulam); in the afternoon window 57 instead of 34. No queue grew behind them. The lock-up seeds have no depots and say
nothing here; the late day "knot" from 02:00 to its end does: all 582 finished, longest wait 21.5 min, as without the rule.

**A train that waits to start stopped the railway for half a second every second** (02ca8405, 68dc584c). It is in R134: 06:29-06:36 (K1), 08:26-08:36 (L080), 12:20-12:30 (L124), 15:06-15:16 (M094), 18:10-18:20 (L203).
`Shunt.try_start` asked `WayOut.shut_in` before it knew whether a yard road is free. While services enter, the railway's caches are off, and the question went through every train and, for each, all signals:
0.3 to 0.5 s here, thrown away and asked again a second later. Now the yard is looked at first, only the trains the mirror finds on that single line are gone through (and those that came since), and the
routes are read once. The same for `keep_crossing_road` in `can_enter` (0.4 s, once per such start). No answer changes. Test: `test_start_question`.

Proof. On R134 (fd1976fe) with 02ca8405 alone: 0 of 4,441 arrivals changed in the four windows (1,205, 1,006, 1,231, 999), 2,282 start questions answered both ways with no difference, and four of the seal's
64 stretches (06:30, 08:30, 12:30, 15:00) equal bit for bit to R134 and to the shipped proof. On this branch with both commits: 0 of 4,441. Dear entries (over 100 ms): R134's five spells had 57 to 60 a minute, none
is left; on edition 4 the spells at 08:00, 12:02 and 15:14 (578, 601 and 360 dear entries) leave 9, 0 and 0. The change of order in `shunt.gd` has no test of its own.

**Before the new day is installed:** its own recording, and `tools/check_resume.gd` on it. Light engines have not run on this branch.
