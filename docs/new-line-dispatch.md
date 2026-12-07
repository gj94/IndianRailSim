# Dispatching the new single lines (rest/core, 5 December 2026)

The five new lines (`Kerala.palakkad_line`, `nilambur_line`, `shoranur_chord`, `guruvayur_line`,
`ernakulam_chord`, all off by default) brought single lines the dispatcher had not met: a
branch that leaves the double main line at a plain-line junction (Guruvayur at Punkunnam), a
65 km branch with three crossing stations and a terminus (Nilambur), a station on two single
legs whose trains reverse (Shoranur), and a single leg into a cabin (Ernakulam D cabin). Before a
full day is authored over them the dispatcher must not jam at any headway. This note gives the
root causes found and the rules added. **Every rule below applies only on a railway of several
lines (a frame network, `Planner._network`)**: with every new switch off the dispatcher is
today's to the bit (A/B against base5 IDENTICAL at 22:00 and 08:00).

## Root causes

1. **Punkunnam: a junction home inside the points' clearance.** The Guruvayur branch's
   junction home `MGK_PNQ_U7-H` stands 60 m from the crossover points `PNQ_GX0` (their clearance
   zone is 195 m; the road `MGK_PNQ_U7` is only 117 m long, so no signal on it can be clear). A
   train for Guruvayur waiting there for the branch fouls the way off the branch (trunk to
   crossover), so the branch train waited for it while it waited for the branch: a deadlock in
   the interlocking itself (T13/T14, then T23 and everything behind). Thrissur's starters let the
   train go because the single line begins only beyond Punkunnam.
2. **Receiving roads seen the wrong way round.** Callers of `receiving_berths.roads` without an
   arrival direction passed the edge's own direction; on a line that joins with its sense reversed
   (Nilambur into Shoranur) no road matched, so a claim had no road and the matching never
   succeeded: trains off the branch stood at Shoranur's home for ever ("Preserve a compatible
   receiving road ...").
3. **A train in a section held for the trains behind it.** The home-signal check counted the
   claims of trains following it in the same single section; they can only arrive after it.
4. **Crossing stations filled with trains facing the same way** (Melattur and Vaniyambalam both
   full, each waiting for the other), and termini filled with starters while a train for them was
   out on the line (Nilambur Road, Guruvayur).
5. **No turn-taking.** The trains of one end took the single line each time it cleared (a
   Thrissur train waited three hours while Guruvayur's starters ran one after another; the same
   at Ernakulam's Kottayam leg and at Shoranur).
6. **A train on the other line's last road at a double-line station** (two Ernakulam trains on
   both of Tripunithura's roads; Ottapalam's and Mannanur's faced roads) so the other line's
   trains queued back to the station those two were waiting for.
7. **A road taken from a train already on a single line** (`_frees_a_standing_train`, R72), and
   trains in a cabin's throat not counted at the station their route runs to: at Shoranur the
   admitted train, waiting at the Thrissur leg's home 60 m from the points both legs share
   (inside their 195 m clearance), fouled the way out of every train standing there.
8. **A non-stop train whose next call is a halt inside the section** before a crossing station
   had its way out at that station judged towards the halt behind it: no road.

## Rules (sim/dispatch_planner.gd unless named)

- **Junction gates** (`gates`, `gate_ahead`, `gate_reason`, `gate_committed`): a controlled
  signal out on plain line (not at a station's roads) whose routes run onto a single line. A
  train bound onto that line there is decided at the controlled signal before it (through
  automatic signals only): it leaves only when the junction route can be set for it at once, and
  the dispatcher sets both routes together (`dispatch_engine._evaluate`, journal
  `junction_route`). The gate's route counts as the train's committed route (claims, origin
  entry).
- **keep_crossing_road**: at a station at the end of a single line S, the trains there that go on
  into S (found from their next call: `onward_section`) may between them hold all but one of the
  faced roads a train off S can be received on. Applied on entering a single line, at a home
  signal (not to a train already on a single line into the station) and to starters
  (`service_lifecycle.can_enter`).
- **alternate**: a train about to enter a single line waits while a train for the other way has
  waited longer for it, standing ready at its station, before its gate or before a station
  whose roads the line feeds (Ernakulam D cabin), and that train could be received where this
  one stands; never longer than `ALTERNATE_LIMIT` (30 min) of its own wait. Also asked of a
  train on its way into a station from which it goes on into the single line (D cabin's one
  road for the leg).
- **other_side_road**: at a double-line station a train running through may take a road on the
  other line's side only while another road there, long enough and faced where it calls, stays
  free for that line's trains, when one of them is within 15 km.
- **station_count** (`station_full`): a train enters a single line towards a station only while
  the trains that will stand there together (on its roads or routed onto them, on or routed over
  a single line into it) are fewer than its roads; a count that a claim with a wrong set of roads
  cannot talk round.
- A train's committed routes include the rest of a route it has already entered (its signal
  behind it, owned by it): a train in a cabin's throat whose route runs on over a single line is
  counted there before its head is on it. (Shoranur at a 5-minute headway: a seventh train for
  six faced roads, admitted while one was still in A cabin's throat, stood at the Thrissur leg's
  home 60 m from the points both legs share, so nobody could leave.)
- At the home, a train on the single line takes a road that leaves the roads of the trains
  behind it whenever one does (`_another_road_keeps`).
- A cabin (no platform face) counts all its roads as receiving roads.
- A train already on the single line into a station is not held at its home for the onward
  escape checks (`_escape_capacity`, `_preserve_arrival_exits`): its way on was kept when it
  was admitted.
- No planned three-train succession (`future_clearance.gd`) on a railway of several lines: it
  let a train into a section behind a vacater that was itself waiting for a third train
  (Vaniyambalam, 20 minutes in the section).
- **Arrival direction** (`receiving_berths.arrival_direction`): with no direction given, the one
  the track gives.
- **Followers' claims** dropped at the home of a train already on the single line
  (`_not_following`); **no road taken from a train on a single line** (`_frees_a_standing_train`
  off).
- **First call beyond** (`receiving_berths._first_call_beyond`) for a train not calling at the
  station.

## Stand-offs on the single legs, and the depots (next/dispatch, 6 December 2026)

The new day's trials (`docs/new-day.md`, "The waits pass") left three faults for the dispatcher.
What they were, and the rules added. All apply only on a railway of several lines.

### A train is held in turn only for one that could take the line

Rule **alternate** held a train for the train the other way that had waited longer, whatever
that one was waiting for. On the two single legs each then stood for the other:

- **Shoranur-B cabin:** a superfast ready at Shoranur gave precedence to a Vande Bharat coming
  off the leg (`_yield_single_line`), and the Vande Bharat, at B cabin, was held in turn for the
  superfast, which had waited longer: S017 and V002, 20 minutes each, until the superfast's hold
  budget ran out (earlier M113, M021 and V014, 40 minutes).
- **Ernakulam Jn-D cabin:** starters for Kottayam were held in turn for a train at D cabin that
  had no platform at Ernakulam Jn until they left (M062 with M077, S045 and L093: 30 minutes,
  the cap; `_room_for_another` saw two 167 m roads free, room for "another" train but not for a
  548 m express); for a train behind another at D cabin's home; and for an empty rake standing
  in Ernakulam's depot for a Kottayam train, which the rule took for a train on its way to the
  leg (L098 15 minutes for M053's rake, L100 19 for S041's, L101 behind it).

`_could_take` (asked by `_alternate` of the train it would hold for): given the line now, that
train could take it. It stands first on its side (no train standing on the roads between it and
the line; one moving across them will clear), and nothing but its turn holds it back:
`admission_reason` for its route with the turn-taking itself left out. So a train that yields
by precedence, one with no road at the far end, one kept out to keep a road, and one behind
another are not waited for: the train that can go goes at once and the other follows. Nor is a
train held where it stands for an overtake or a crossing (a DEMU stood 9 minutes at D cabin's
home for a starter at Ernakulam Jn that was waiting for a Vande Bharat to pass it). The
30-minute cap stays.

A train on its way into a station **where it calls first** takes its turn as it leaves there,
not before (`_calls_next_at`): the turn "on the way into a station whose roads the line feeds"
is for D cabin, where nothing calls; at Ernakulam Jn it held trains outside the station, and
counted depot rakes as waiting for the leg.

Tests: `test_shoranur_leg_precedence_and_turn_do_not_stand_off`,
`test_ernakulam_leg_starter_is_not_held_for_a_train_it_blocks` (both fail on the old rule).

### Depot roads

- **Rakes out of a depot in departure order** (`dispatch_engine._rake_priority`). Empty rakes
  are the lowest category and after 80 s of waiting all stand at its top, so they were decided
  in the order of their ids. At Thiruvananthapuram Central, whose south depot comes out over the
  single line to Nemom, M092's rake (out at 09:23 for 09:40) stood until 10:13 with all five
  platforms empty: each time the line cleared it went to a train of the line or to a rake with
  an earlier id (M008, L046, M044, each out of the depot after it). Now the earlier booked
  departure comes first among rakes, and a rake still short of its platform at its train's
  booked departure takes that train's own place in the order of service, aged by its lateness.
  Only the order in which trains are decided changes; in every other rule the rake is empty
  stock.
- **Empty stock gives a single line to a due rake** (`_late_rake_first`). An empty working
  about to run over a single line (to a depot beyond it, or into a depot on the same lead)
  waits while the rake of a train due within 5 minutes, or up to 30 late, stands in a depot
  whose way out runs over that line the other way and has a platform free for it. The locals
  that ended at the Central ran empty to Nemom's depot over the single line one behind another
  (the Central's own south depot being full of rakes waiting to come out).
- **A rake that has ended clears the platform a starter needs**
  (`depot_workings._platform_wanted`). At a station with a mapped yard behind the rake
  (`yard_turn.gd`, Ernakulam Jn) the rake changed ends at its platform for the yard: 5 minutes
  for a unit, 15 for a locomotive running round. At Ernakulam Jn only platforms 2 and 3 hold a
  full-length train for the Kottayam line (4 an ICF rake; 5 and 6 are 167 m; 1 does not lead
  there), so M046 and M121, ended on platform 3, kept M053's rake in the depot from 16:00 to
  16:42 with a south depot road free ahead of them. Now a rake runs on to the free stabling road
  ahead, without changing ends, when a train about to start there (its rake due at a platform
  before this one would have drawn out) fits its platform and can run from it to its next call;
  with no such train it goes to the yard as before. Since the mapped north throat
  (`docs/ernakulam-junction.md`) the leg reaches every road and platforms 1 to 4 hold a
  full-length Kottayam train (5 and 6 do not): a starter takes another free one (in the test's
  first form its rake came out for platform 4 before the rake ended), so the rule matters when the rake's platform is the only long one left (the
  test occupies 1, 2 and 4). **For the yards branch:** this is the one
  change in `depot_workings.gd`; with a shunting move that draws a rake to the yard without
  standing 15 minutes at the platform, the rule is not needed.
- **Only a train that is near "calls" at a platform** (`depot_starts._called`). A rake comes out
  for a free platform that no other service calls next at; but a train's next call is its
  booked platform however far away it is, so the trains of the Kottayam line, booked at Ernakulam
  Jn's platform 2, kept that platform from every rake all day, and the trains for Kottayam came
  out one behind another for platform 3 alone, after their time (M101 left 42 minutes late, S037
  34, M069 29, M077 26, S045 16 on the rest/waits day; such a train is not on the map until its
  rake comes out, so these did not show among the day's waits). A calling train now counts
  within 12 km of the platform.
- **A rake's platform, by departure order** (`priority_dispatch._highest_platform`): a rake
  keeps the platform it came out for from the rakes of later trains, not from an earlier
  train's.
- **No overtake by a train that leaves by another way** (`priority_dispatch._ways_part`): a
  train is not held at a station for a faster one behind it when one of them goes on over a
  single line that begins there and the other does not (Ernakulam Jn: the D cabin leg and the
  main line north; a MEMU for Kottayam stood 25 minutes for a late Vande Bharat for Thrissur).
  Not when either goes on over one of the coast's own single lines (Mararikulam); this is
  judged by the lines, not the station, since Ernakulam Jn itself counts as a coast station
  (its south line is the coast's) and the guard by station had turned the rule off there.
- The reason shown for a waiting rake was that of the first road by cost, "Road cannot reach
  following call: Thrippunithura" (platform 1), which read as a wrong road taken. A rake's
  reason now says what it waits for: "Empty rake from the depot waits for a platform that leads
  to ...".

Tests: `test_rakes_out_of_a_depot_are_served_in_departure_order`,
`test_rake_clears_the_platform_a_starter_needs`,
`test_empty_stock_gives_the_line_to_a_late_trains_rake`,
`test_a_rake_takes_the_platform_of_a_later_trains_rake`,
`test_no_overtake_between_trains_that_leave_by_different_ways`.

Not changed: a passenger train booked over the Nemom line may still follow another the same
way while a late rake waits (M027 behind an empty at 09:50 kept M092's rake in until 09:57 in
the window trial); and Ernakulam Jn has three platforms for every train of the Kottayam line
and every train that starts southwards from the yard.

## The south end of the coast (next/tvc, 7 December 2026)

Three faults the retiming pass left (`docs/new-day.md`, "The retiming pass", "What remains").
These rules are general: they apply on every railway, not only on the one of several lines
(the user, 7 December 2026: no special treatment for today's railway any more).

### Depot moves inside a station's limits (`RailWorld._station_move`)

Thiruvananthapuram Central's south depot (`TVC_DEPOT_RM_*`) comes out over
`TVC_DEPOT_RM_ACCESS`, the first stretch of the single line to Nemom (`TVC_single`), between
the platforms' starters and the line's first signal. The interlocking refused any route
against the line's direction lock, so every train out to Nemom, from its route being set at
the platform to its arrival at Nemom 7.6 km on, and every train in from Nemom, kept the
depot's rakes in (and the ended trains out of it). In a replay of the normal day from 04:15
the rakes of S002, M108 and S024 stood 14 minutes (05:09-05:22) for one local, L059, with four
platforms free; their reason read "Empty rake from the depot waits for a free platform"
because the planner shows that text whenever no platform's route can be set.

A route between a platform road of a station and a road of one of that station's own depots,
either way, is a move inside the station: the line's direction lock does not refuse it.
Occupied blocks, other routes and point clearance still protect it, and the move itself
claims the access as any route does. In the same replay with the rule, S002 left on time (was
11 min late), M108 8 (12.5), S024 5.6 (9.4), L014 5.7 (9.4). What still holds them there is
the lead itself: one depot lead, at 15 km/h on the fan roads, for the rakes coming out and
the ended trains going in, about five minutes a move, and the departures to Nemom over the
same access. Test: `test_depot_rake_is_not_held_by_the_single_lines_direction`.

With the lock gone the rakes, the lowest priority on the map, took the access in the minute
before a passenger train's departure over it (in a replay from 13:45, M080's rake at 15:08
ahead of M029, already late: 20 min). So **a rake gives way on the access**
(`dispatch_planner._rake_gives_way`): an empty rake whose way from the depot to its platform
runs over a single line waits while a train at the station can leave over that line within
3 minutes (`RAKE_GIVE_WAY`; not one that cannot take the line now, a train in it the other
way) or one on the line is due in within 3 minutes; not when the rake's own train is due
within 5 minutes (`RAKE_OWN_TIME`) or is past its time. And **an ended train going into the
depot over the same lead gives it to a rake due within 10 minutes** (`RAKE_DUE`, was 5; the
dispatch pass's `_late_rake_first`): at 15:24 L021 ran in ahead of M050's rake for 15:30.

Replays of the normal day from its own saved states (same code, then the rules; minutes late
leaving Thiruvananthapuram Central):

| Train | depot | baseline | lock rule only | all rules |
|---|---|---:|---:|---:|
| M025 (04:47) | north | 6.9 | 6.9 | 1.9 |
| L059 (04:59) | north | 14.8 | 20.2 | 1.8 |
| S002 (05:25) | south | 11.1 | 0.1 | 0.1 |
| M108 (05:28) | south | 12.5 | 8.1 | 0.9 |
| S024 (05:35) | south | 9.4 | 5.6 | 0.5 |
| L014 (05:40) | south | 9.4 | 5.7 | 1.5 |
| M029 (14:57) | north | 11.4 | 20.5 | 14.6 |
| L050 (15:00) | south | 29.4 | 10.0 | 10.0 |
| L071 (15:07) | north | under 10 | 25.5 | 18.3 |
| M080 (15:25) | south | 16.9 | 0.1 | 0.1 |
| M050 (15:30) | south | 19.1 | 4.4 | 13.1 |

(The 13:45 replay with all rules was made before the `RAKE_DUE` change; the full days below
have every rule.) At 14:20-15:30 the five platforms are never all taken (at most four,
for minutes): the south throat is. M063 stands 28.8 min on platform 3 for the single line to
Nemom ("escape section protected for L068"), and in 15:10-15:35 the one access carries eight
moves: L019, L021 and L024 ending into the depot, M029, L071 and V005 out to Nemom, the rakes
of M080 and M050 out, each about four to six minutes over the lead at the depot roads' 15
km/h. That is the layout's capacity, not a platform shortage.

**Protection stops, and the fix (`RailWorld._without_station_moves`, 7 December 2026).** As
first committed, the rule let a station move be set against the line's direction, and the move
then *set* that direction: its route claim, and its train once on the access, counted as the
line's direction like any route or train (of several trains on a line, the last in the list
wins). Automatic block control then put the already-cleared automatic signals in front of a
train out on the line back to danger and set the opposite ones. Two protection stops followed
in other agents' days with these rules: L002 at `TVC_NEM_M2-NA`, 17:29:50 on a delayed day
(hold at 26250), behind L023, an ended local going into the depot; and L071 at `TVC_NEM_M3-SA`,
15:11:44 on a normal day with shunting on, behind M080's rake coming out. Now a station move,
neither its route nor its train, sets a single line's direction (script-only, applied to the
mirrored answer: the native index is unchanged), and an automatic signal is never put back to
danger in front of a train that has it as its next signal. An ended train's working into its
station's own depot is recognised by the passenger calls it keeps (`completed_timetable`; its
`timetable` is then the depot working, ending on the depot road): the first form of the fix
missed it, and in a replay of the delayed day from 17:10 (the day re-run here first stopped at
17:29:50 as reported) L023 on the access still turned the line under L002; only the kept
automatic signal saved it. Test: `test_a_depot_move_does_not_turn_the_line_round_under_a_train`
(the state of the 15:11 stop, a rake coming out under a local running south, and of the 17:29
stop, an ended local going in under a local arriving: the line read the move's way in both
before).

What protects a station move against a train on the line, now that the line's direction does
not (tests, native core):

- An ended train going into the depot and a train arriving from Nemom: the home's route into
  the station (`TVC_NEM_M0-NH` to a platform) and the depot move's route (a platform starter to
  the depot road) both lock `TVC_DEPOT_RM_ACCESS` and `TVC_RLEAD_U`. With the arrival's route
  set the depot move is refused ("Conflicts with route from TVC_NEM_M0-NH"); with the depot move
  set, or its train on those blocks, the home is refused (route conflict, then occupancy) and
  stays at danger, and the arrival, at line speed on the line, stops at it on its braking
  curve with no protection stop. A train leaving for Nemom is still refused by the line's
  direction while the arrival is on it. (`test_depot_move_is_refused_while_an_arrival_from_nemom_has_its_route`,
  `test_arrival_from_nemom_stops_at_the_home_while_a_depot_move_runs_out`.)
- A rake coming out ahead of an arrival is a move the same way: its route and then the blocks
  it occupies keep the home at danger (`test_rake_out_ahead_of_an_arrival_is_protected_by_its_route_and_occupancy`).
- The automatic signal kept for the train that has it next still holds its route, so any route
  over the block beyond is refused by that claim in the first place; nothing can be set
  into it (`test_an_automatic_signal_kept_for_a_train_still_locks_its_block`).

### Each held for the other at Nemom (`dispatch_planner._waits_for_us`)

Thiruvananthapuram South (Nemom) and Balaramapuram have two roads each, between single lines.
The stand-off of the retiming pass's trials t1-t3 (14:13, identical in all three) and of M020's
38.7 min on the delayed day: two northbound trains at Balaramapuram (V008, L068), a southbound
one at Nemom waiting for Balaramapuram (L069) and a Vande Bharat (V003) admitted into the
section from the Central, standing at Nemom's home. V003 was refused Nemom's last road "to
preserve a crossing platform for opposing services at Balaramapuram" (`_escape_capacity`: with
it in, both stations are full of trains facing each other), and V008 and L068 were refused it
because "the remaining platforms are reserved for approaching services": V003's claim.

Now a train standing on a single line short of a station, whose way in is refused because
the trains at the station beyond need this station's roads to come away, is not counted
against those trains when they ask for the road (it waits for them). V008 comes up to Nemom,
L069 goes on to Balaramapuram's road it left, V003 takes L069's road and clears the line, V008
goes on north, L068 follows it. One more change was needed for that sequence: L069's move
was refused to "preserve the onward crossing route for L068" because V003 still stood in the
line north of Nemom; an opponent in that approach no longer blocks the way on when every
train claiming the station, the opponent among them, has a road there once the proposed
arrival (L069) has left it (`_escape_capacity`, `away_blocked`). Test:
`test_nemom_and_balaramapuram_do_not_stand_off` (the four trains placed as at 13:40 in t1;
before, both trains at Balaramapuram were refused).

### No refuge on the other line's road while its trains are due (`priority_dispatch._refuge_wanted`, rule `refuge_road`)

Murukkampuzha has two platform roads, the southbound main (road 1) and the northbound main
(road 2), and a faceless loop on the Up side (road 3). A northbound local held there for an
overtake stood on road 1: the evening pile-up of the retiming pass's day2 started there, the
southbound stream queuing outside block by block. At a double-line station where a train held
for an overtake has no free loop to stand in, on either side (none with a platform where it
calls), its refuge would be the other line's main; it is not held there while a train of the
other line is due at the station before the overtaker has left it (plus two minutes): it keeps
its own road and the overtaker takes the loop or passes it at the next station with one. With
no such train due it still stands aside on the other road. A loop on the other side is a
refuge like one's own (Angamaly: southbound locals stand on the Up loop, road 3, clear of the
Up main); the first form of the rule counted it as the other line's road and, in a trial, sent
L134 on from Angamaly to be held at Chalakudi for four overtakes (51.8 min). Test:
`test_overtaken_train_keeps_off_the_other_lines_road_while_its_trains_are_due` (with a
southbound local due, before: the local stood on road 1 and the southbound train crossed to
road 2; now the local keeps road 2, the express takes road 3, the southbound runs through on
road 1).

The booked stands are the planner's (`tools/timetables/kerala_overtakes.gd` `choose_road`:
a held train's road is any faced road but its own main, so at a two-road station the other
main): the 446 day books 13 northbound stands on Murukkampuzha's road 1 (L014 51 min, M135 20,
L160 18, L044 15, L158 15, M108 11...) and 8 southbound on road 2, and about 320 stands of over
three minutes on the other line's main at the coast's double-line stations. Changing that
choice re-plans the trains after them; it is left to the lead's retiming (below).

## Turning round at a terminus

A rake turns round as one working with a reversing call at the terminus (`["GUV", 1, "R"]`,
`docs/reversing.md`); `trial_new_lines.gd --turnaround` runs Thrissur-Guruvayur-Thrissur,
Shoranur-Nilambur Road-Shoranur and Palakkad-Coimbatore-Palakkad. A link from one service to
a differently numbered return working is not modelled.

## Not changed: the ghat's line B in the frames

Positions on the Walayar ghat's line B (the splits, slots 7-9) are seen on the main axis by
unfolding through one end of the split, so they are off by the difference in length between
the two lines (measured, all lines on: a train on line B sees stations beyond Walayar about
1.97-1.99 km nearer than by the track; a station on the main axis sees a train on line B up
to 1.99 km off; and a train on line B sees Walayar's own centre, which is abeam the split,
through the split's start: 20-22 km behind it). A proportional mapping of split axes would
fix it, but it changes the frame network's numbers and so `RailTrack::network_seen` too; not
done (not cheap). It does not decide any of the rules above (they use the track itself).

## Stress trials

`tools/trial_new_lines.gd --stress` (options `--lines`, `--headways`, `--clocks`, `--hours`,
`--mixed`) runs every new single line at 5, 10, 20 and 40 minute headways both ways for 6 hours
from 22:00 and 08:00, and the mixed all-lines trial at 24 and 48 services, and prints one row
each. Tests: `tests/test_new_line_dispatch.gd`.
