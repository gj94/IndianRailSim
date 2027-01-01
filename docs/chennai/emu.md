# The Chennai suburban EMU

Begun 29 December 2026 on `next/chn-emu`. A new train type, `emu_chn` "Chennai suburban EMU · 12 cars". The old
`emu` (Mumbai colours) is untouched, and no train of the recorded day uses either.

Each figure below is marked **published**, **measured** (from a photograph's proportions or in the game) or **assumed**.

## The real train

### Make-up

| What | Followed | Source |
|---|---|---|
| Kind | conventional 25 kV EMU of ICF, DC motors (WAU-4) | IRFCA FAQ; photographs |
| Length | 12 cars; all suburban trains since June 2025 (published) | Southern Railway press release in DT Next |
| Driving motor coaches | four, at places 1, 4, 9 and 12 | see below |

The IRFCA FAQ says that outside Mumbai a 12-car train is made of two end units (motor coach + 2 trailers) and two middle
units (the same). It gives the places 1, 4, 9, 12 for South Eastern Railway. A photograph caption of a Chennai train
(12188, May 2018) says "12-Car EMUs with 4 powering cars", and a photograph of a whole 9-car Chennai train shows
M T T T M T T T M. The places in a Chennai 12-car train are therefore **assumed** from the other railway.
The middle motor coaches have a driver's cab too (photograph); which way each one faces is assumed: the first two forward, the last two back.

### Colours: at least two liveries run

1. **Cream above, dark green below**, silver-grey roof, the cream coming down in a bell on the front. Conventional sets,
   photographs from 2010 to June 2024 (12220, 12143, 12188 and one at Urapakkam). **This one is built.**
2. **White with a magenta band and a yellow front** with a black band round the lamps, two windscreens: the three-phase
   sets of ICF, since February 2018 (15351 at Kodambakkam). Another body front, other motors. **Not built.**

Older sets had three front windows, or brown instead of green. The air-conditioned EMU is a train of its own.
No photograph later than June 2024 was found, so the share of each livery today is not known.

### Measures and performance

| What | Value | Kind | Source |
|---|---|---|---|
| Body, length x width | 20.726 x 3.658 m | published | IRIEEN, RDSO 0096 |
| Height of the roof, pantograph locked down | 3.810, 4.3815 m | published | the same |
| Bogie centres, wheelbase, wheel | 14.630, 2.896, 0.952 m | published | the same |
| Car to car | 21.6 m | assumed | body plus couplers |
| Motor coach, empty | 53.868 t | published | RDSO 0096 |
| Trailers, empty | 36.775 / 37.937 / 39.061 t | published | RDSO 0096 |
| Train, empty | 514 t | worked out | 4 motor coaches, 8 trailers |
| Train with every seat taken | 590 t, used in the game | worked out | 1,168 people at 65 kg |
| Power | 4 x 187 kW a motor coach all day, 4 x 210 kW for an hour | published | RDSO 0096 |
| Power in the game | 3.36 MW (the hour rating) | choice | |
| Mean acceleration 0 - 40 km/h | 0.52 (IRIMEE), 0.54 m/s² (0096) | published | |
| Top speed in service | 100 km/h | published | |
| Braking | 0.76 (110 to 50 km/h), 0.84 m/s² (50 to 0) | published | RDSO 0096; the game has 0.8 throughout |
| Brakes | electro-pneumatic and automatic air, no regeneration | published | |
| Seats | 1,168 in 12 cars, 876 in 9: 76 a motor coach, 108 a trailer | published | |
| Standing | about twice the seats | published | the game has seated passengers only |

The three-phase sets differ: 0.8 m/s², 285 kW motors, regeneration, 1,168 seats and 4,852 standing (DT Next, 20 February 2018).

### Front, sides and inside

- **Measured** by proportion on photograph 12220: windscreen 2.7 - 2.9 x 0.85 m, number plate about 1 x 0.3 m, twin
  headlamp 3.7 m up at the roof's edge, flasher on the viewer's left, a round lamp at the point of the bell, pantograph
  7.9 m behind the front. Doors and windows were placed by perspective from a photograph of a whole train.
- The middle doorway of the motor coach is shut by a louvred leaf in every photograph seen.
- Coaches are not joined by a gangway. The cab and the saloon are not joined either: the equipment room is between them.
- **Assumed**: what the round lamp is for (built as the tail lamp), the lettering's exact size, the coach numbers (12164
  is made up), "CHENNAI BEACH" as the destination in red LED.
- Inside (photograph of 2012): brown benches with steel tops, partitions with curved rails, poles, three ceiling rails
  with loops, racks, caged fans, grey floor.

### Sources and licences

| Source | Licence |
|---|---|
| IRFCA FAQ, irfca.org/faq/faq-mu.html | site's own copyright; facts only |
| IRIEEN "EMU MEMU technology in IR", IRIMEE "Basics of EMU" | training papers, no licence stated; facts only |
| RDSO specification 0096 rev. 4 | government document, no licence stated; facts only |
| DT Next, 20 February 2018 and June 2025 | newspaper; facts only |
| Wikimedia Commons: ChennaiEMUfull, ChennaiEMUNew, Suburban train in Chennai, Urapakkam June 2024 (CC BY 4.0), Chennai Suburban Train Inside (CC BY-SA 3.0), Heritage-Light-Houses-Chennai-India | free licences; looked at only |
| RailPictures 659843, 662013, 649768 | all rights reserved; looked at only |

Nothing is traced or copied from a photograph, and no picture is in the game's files. The Southern Railway PDF site did not answer.

## How it is made

`tools/blender/chennai_emu/`: `layout.py` (every measure and seat), `build_chn_emu.py` (the three coaches),
`port_chn_emu.py` (into the game), `render_emu.py` (check pictures), `far_pictures.py` (drawings for the far models).
Common parts come from the owner's own Amrit Bharat generators, as with the Vande Bharat Sleeper.

| Model | Coach | Triangles | Seats |
|---|---|---|---|
| `ir_chn_dmc` | driving motor coach | 140,324 | 76 |
| `ir_chn_tc` | trailer | 125,980 | 108 |
| `ir_chn_tl` | trailer with the ladies' and the first class section | 143,488 | 108 |

Train: motor, ladies, trailer, motor, 4 trailers, motor, trailer, ladies, motor.

Near models have the insides, a working cab (below), windows half open, doorways open (the real doors
of these trains stand open), rain shapes, places to walk, 1,168 marked seats, each reached from a door. The far models (2,700
triangles each) are drawn in Blender without a game window; the light service wear of a windowed bake is not in them.
Bake again, in this order: `port_chn_emu.py`, `exterior_door_census.py -- chn`, `bake_interior_walkways.py -- ir_chn_dmc ir_chn_tc
ir_chn_tl` (again with `--open-passages`), an import, `tools/bake_passenger_paths.gd`, the four commands at the head of `tools/far_without_window.gd`.
The port's copies (`.local/chn-emu-normalized`) are not in git; `build_chn_emu.py` and `port_chn_emu.py` make them again.
These two need the owner's generators in `.local/amrit-bharat-source`.

## Width: what would lock

The game's rule (`sim/track_fouling.gd`) takes every body as 3.29 m wide, with 0.15 m beside each. The EMU is 3.658 m wide.
Its width stands as data in `sim/stock/ported_stock.gd` (`WIDE_HALF`, `half_width()`). The interlocking reads it since 29 December 2026 (next section);
no service may run the type until the lead lifts the ban (`tests/test_track_fouling.gd`, for the old EMU too).

Measured 29 December 2026 on the wider tracks of `map` (0fcf3f3a, merged here) with `tools/chennai_emu_width.gd` (the rule's own code with another width):

| | Needs on straight track | New places on the whole new line (before the widening) | Places that get longer |
|---|---|---|---|
| today's rule | 3.59 m | - | - |
| EMU beside another train | 3.77 m | 9 (33) | 79 (83) |
| EMU beside an EMU, reckoned as long as an LHB coach | 3.96 m | 55 (72) | 113 (96) |
| **EMU beside an EMU, as long as it is** | 3.96 m | **26** | 98 |

On a curve a coach swings out by its length. The rule reckons with the LHB coach (23.54 m); the EMU's is 20.726 m with bogies 14.630 m apart (published) and swings out a third less.
Reckoned as an LHB coach the EMU would lock several stretches of up to 110 m before Beach for nothing.
The last row covers every pairing: on no curve of the game does an EMU beside an LHB coach, or two LHB coaches, need more than two EMUs.

**Away from points, between Chengalpattu and Beach** (EMU beside EMU; in brackets if already so beside another train):

| Where | Apart | Locked | Who runs there |
|---|---|---|---|
| Beach, the suburban pair 370 - 388 m from its south end (tracks TM3_0 and TM4_0) | 4.21 m, on a curve | 18 m | **every suburban train** |
| Chengalpattu roads 1 and 4, 2 and 3, before their north signals | 3.90, 4.02 m | 15, 13 m (roads 1 and 4 also) | nobody stands there |
| Beach siding beside the track to roads 6 and 7 | 3.87 m | 10 m (also) | rakes to the siding |
| Egmore coaching yard: roads 1 and 4, 3 and 4, two leads | 3.75 - 4.05 m | 10 - 18 m (roads 1 and 4 also) | no EMU |
| Tambaram coaching yard: roads 1 and 2, two leads | 3.87, 4.03 m | 15, 10 m (leads also) | no EMU |
| Tambaram EMU shed: roads 4 and 5 | 3.99 m | 20 m | rakes to the shed |

The eight places of the first measurement are gone, but for the last metres at Chengalpattu.

**What it forbids** (`tools/chennai_emu_moves.gd`: 831 routes; pairs of routes that today may be set together and then may not, and trains at platforms that hold a place):

- **Egmore roads 2 and 3 become one road.** Where they meet at both ends today's list already locks them; an EMU makes that place 2.5 to 10 m longer, and now the signals lie inside it: a train that stands on one road shuts the other.
  Likewise a train on road 6, towards Beach, shuts road 9. That holds for an EMU beside an express too. About 23 EMUs a day use the main pair, 9 of them in the morning peak; 17 begin or end at Egmore (`suburban-trains.csv`, partly inferred there).
- **Beach: no EMU may leave on the suburban pair while another comes in**, for as long as one is on those 18 m: five pairs of routes.
- Nothing else. All other new and longer places lie where the points or today's list forbid the same moves already. No automatic signal has to change.

**In traffic** (`tools/chennai_emu_trial.gd`: the peak of `chennai_trial.gd`, 48 trains in two hours, 38 of them this EMU; the wide list between Chengalpattu and Beach **for every train**, which is more than the real rule would do; one run each):

| List of close tracks | Arrived | Fast EMUs to the city, minutes late at the end: middle / worst | Tambaram EMUs to the city, worst | Expresses, worst to / from | Unsafe events |
|---|---|---|---|---|---|
| today's | 48 of 48 | 0.3 / 12.3 | 1.4 | 8.3 / 10.1 | 0 |
| the wide one | 48 of 48 | **5.0 / 15.1** | 2.0 | 8.3 / 10.1 | 0 |
| the wide one, Egmore and Beach as if mended (below) | 48 of 48 | 0.3 / 12.3 | 1.4 | 8.3 / 10.1 | 0 |

In the third run every train is as late as in the first; only empty rakes moved a little differently afterwards (one stood 7 minutes longer at Egmore). It leaves those places as today's list has them; the signals themselves were not moved. It is the first time this EMU ran in traffic at all: until now the trials used the old one.

**Asked of `map`** (done in 0bf2db2d; what is left is in the next section):
1. Egmore: signals farther in, so that who waits stands clear of the longer place: N2 and N3 from 122.5 to 131 m, S2 from 792.4 to 784 m, S3 from 793.4 to 784 m, S6 from 688.2 to 687 m (metres along the roads).
   In `chennai_line.py` that is `stand_clear(near=3.75)`, which looks for 3.75 m between tracks; two EMUs need 3.96 m and what they swing out. The shortest of the three still has room for the longest express.
   `test_trains_stand_clear_of_the_next_road_at_the_large_stations` does not see this: it looks at the train's own length with today's list, while the lock counts to the next signal ahead.
2. Beach: the suburban pair 4.3 m apart at 370 - 388 m, where it has 4.21. At most 6 cm each.

## The rule for wide trains (built 29 December 2026)

**A second list of close tracks, beside today's.** Today's list is as it was and binds every train. The second is measured with the EMU's body (3.658 m wide, 20.726 m long, bogies 14.630 m apart).
A place on it counts only if one of the two trains is wide; **a train that is not known counts as wide**. An EMU beside an express is reckoned as two EMUs, a little too careful.
No train and no station is named: wide is whatever `ported_stock.gd` `WIDE_HALF` makes wider than 1.645 m from its middle (today `emu` and `emu_chn`).

| Where | What |
|---|---|
| `sim/track_fouling.gd` | `measure(graph, body)`; without `body` as before, with the same key. `measure_wide`: what two wide bodies need and today's list does not hold already. `wide(graph)`, `both(graph)`: the stored lists |
| `sim/layouts/kerala_coast.gd` | `both` instead of `of` where the Chennai line is on |
| `sim/fouling.gd` | a place knows that it is for wide trains; then every train and every set route on the other track is looked at, not the first alone. `bound`: the train a set route is for, found along the routes that lead to it. `is_wide` |
| the same, `may_turn` | a narrow train does not turn away from a route set before it while another narrow one is beside it on such a place: the next to use that route could be an EMU |
| `tools/build_track_fouling.gd` | writes and keeps the second file. If a railway does not build, nothing is cleared away (it used to delete the lists then) |
| `tests/test_wide_trains.gd` | 16 tests |

Kept **out of "roads that count as one"**, which knows no trains. The second list only adds refusals: today's places are asked by the same lines of code as before.
It holds wherever the switch for the Chennai line is on, on the old lines too. `rail_world.gd` and `dispatch_resources.gd` ask through `sim/fouling.gd`. `dispatch_resources.gd` is unchanged; `rail_world.gd` has two new lines (a call in `step` that is made only with the second list, and what it remembers); the native core has no part in this rule.

**Both lists are stored for the tracks of 0bf2db2d, with `map`'s two mends**: 380 rows for every train, 362 for wide ones; most of these only lengthen a place of the first list, by 2.5 m.

**What it costs after the mends** (`tools/chennai_emu_moves.gd`): between Chengalpattu and Beach only Egmore's north end is left. Beach has no such place any more.

| Roads | How far the signal lies inside the wide list | What it means |
|---|---|---|
| 7 and 9 | 0.6 and 0.7 m | a train on the one facing north, or bound for it, shuts the other's north end, if one of the two is an EMU |
| 6, towards 7 | **0.2 m** (signal at 680.2 m, the list from 680.0) | a train on 6 facing north shuts road 7. `map` can mend it with a signal 0.5 m farther in: the road has room to spare (600 m between its signals, the longest express is 548.6 m) |

Two expresses there are not touched. In the peak trial (48 trains, 38 of them this EMU, 2 hours, one run each):

| Tracks | List | Fast EMUs to the city, minutes late: middle / worst | All other groups |
|---|---|---|---|
| before the mends | today's alone | 0.3 / 12.3 | |
| before | the rule | 2.6 / 15.1 | Tambaram EMUs 2.0 instead of 1.4 at worst |
| with the mends | today's alone | -0.3 / 10.9 | |
| **with the mends** | **the rule** | **0.2 / 12.3** | the same to a tenth of a minute, but for the best of one group |

All 48 arrived in every run, 0 unsafe events. So it costs the fast EMUs half a minute in the middle and 1.4 at worst.
`map`'s test for standing clear with both lists is ready as `docs/chennai/emu-stand-clear.patch`; it names these three pairs of roads and finds no other.

**Proof that today's railway is the same** with the switch off: `railway_digest.gd` and `railway_print.gd` (r101) equal byte for byte; the three stored lists rewritten byte for byte the same;
ten minutes of the recorded day from 03:00, 08:30, 13:00, 18:30, 20:10 and 23:00 equal. With the switch on, only the rows of close tracks differ in the digest. The 68 replays are run by `checks`.

**Tests that fail without it:** nine pieces of the rule taken out one at a time, each noticed. Without the whole: 8 of the 12 tests fail. 62 tests in seven files around it passed, 0 failed.

**Cost** (`tools/wide_trains_cost.gd`, 50 EMUs and 8 other trains, the same state for both, four runs each in turn): 1.215 ms a step with today's list alone, 1.206 with both; 99 of 100 steps under 5.49 and 5.62 ms. No difference that can be measured.

**A route whose train is gone:** two narrow trains were let in side by side, and one leaves the map before it has used its route. The next to come could be an EMU. So whenever the trains on the map are others than before, or a save was loaded, a set and unused route over such a place is taken back if it is now for a wide train or for nobody known and the other track is taken (`drop_left_open`). The other train keeps its route. The next train asks anew and waits until the place is free. Nobody is running up to such a signal: the train that is gone stood between.
The other way to the same place: a narrow train goes another way and leaves its route set. A wide train is then not given a route that leads up to it while the other track is taken (`_beyond_for_wide`).
Proof: four tests more, each piece taken out is noticed; the six recorded times (ten minutes each), the r101 railway and the railway with the switch off are equal to before; the two peak hours with 48 trains are the same line for line, so it never came to this there.

### For the planner

The planner must know the second list, or it books what the interlocking then refuses. Nothing of this is built: these files are `timetable`'s.

**Which list, which format**

- `Fouling.of(w.graph)` (`sim/track_fouling.gd`): today's list, for every train. As now: `fouling` in the export.
- `Fouling.wide(w.graph)`: the second list. **Take it besides, never instead.** The same fields, `a, a0, a1, b, b0, b1, apart`, and `wide = true`: metres `a0` to `a1` of track `a` against `b0` to `b1` of track `b`.
  A place may be in both lists, longer in the second. That does no harm: ask both.
- Stored as `data/routes/kerala_coast/fouling/<key>-wide.json`: `{"key", "body": [half width, length, bogies apart], "rows": [[a, a0, a1, b, b0, b1, apart], ...]}`. Better ask the function than the file: it finds the right key and measures if the file is missing.
- Only where the line into Chennai is on. The game asks `w._fouls.has("wide")`; export an empty list otherwise.

**Who is wide:** `Stock.half_width(choice) > Fouling.HALF`, by the kind of rake (`sim/stock/ported_stock.gd`). Export it with each kind of the fleet; do not write names into the planner.

**How to ask:** as today's list, with one more condition: two uses of the two sides of such a place exclude each other only if at least one of the two trains is wide. Times as now (`routeLead`, `foulMargin`, until the tail is off).
**Enter narrow trains on it too**: an EMU has to find the express that is there.

| File (as on `next/chn-timetable`, aa33dc56 and later) | Change |
|---|---|
| `tools/export_plan_model.gd`, where `fouling` is made | besides it `fouling_wide = Fouling.wide(w.graph).map(...)` with the same seven columns if `w._fouls.has("wide")`, else `[]`; and `wide` for every kind of the fleet |
| `railway.mjs`, the loop over `d.fouling` | the same loop over `d.fouling_wide ?? []` into the same `foulOn` and `foulNames`, and a list `foulWide[i]` (true for these). Side `at` belongs to place `at >> 1` |
| `runs.mjs` (`out.foul`), `railway.mjs` `foulStanding` | nothing: narrow and wide trains both get all places |
| `planner.mjs`, the three comparisons: `against` (`e.against`), the run (`for (const q of run.foul)`), the stand (`spells`, `this.foul[f ^ 1]`) | leave out the other train `o` if `foulWide[at >> 1]` and neither this train nor `o` is wide. In `against` the entry must carry its `at` for that. The kept spells of `spells` are for one train; if ever shared between trains, their key needs the width |
| `test_plan.mjs`, `[foul]` | two EMUs kept apart, EMU and express kept apart, two expresses not |
| roads that count as one (`as_one`) | nothing: the second list is not in it |

A plan without an EMU stays the same plan.

### The ban

It stands in three places. **The change is ready and not made**: `docs/chennai/emu-ban.patch` is one commit, to be taken with `git am docs/chennai/emu-ban.patch`.

- `tests/test_track_fouling.gd`: an EMU only in a timetable whose railway has the second list.
- `tools/timetables/whole_map/check_catalogue.py`, `tools/whole_map/day_quality.py`: `emu_chn` is allowed, and at least four a day wanted, where the line to Beach is; elsewhere as now. The old `emu` stays out.
- A fourth place, `unfit` in `tools/timetables/whole_map/settings.mjs`, is `timetable`'s and not in the patch: `['emu']` there, once the planner asks the second list.

**Not done, as proposed:** `HALF` itself to 1.829 (changes today's railway and joins roads at Madurai, Dindigul and Tirunelveli for every train); the wide list for every train only between Chengalpattu and Beach (an EMU that leaves that piece would be unprotected).

## Doors and halts

Every coach of the game had two doors, a walk of 22 s from seat to platform, and boarding began when the last one off had reached the end of the walk. So a small halt took 67 s.
Now a kind of coach may bring its own doorways: `DOORS` in `sim/passenger_service.gd`, by model. Only the three coaches of this EMU have such an entry; **every other coach keeps its two doors and its times to the bit**.

| | Before | Now | Where from |
|---|---|---|---|
| Doorways on a side | 2 | motor coach 2 (the middle one is shut), trailer 4 | counted on our model; test |
| Who uses which | in turn, up to 20 m to walk | each seat its nearest: 4 m in the middle, 6.3 m at most | measured on the model's walkways; test |
| Doorway | | 1.25 m clear | on our model, from photographs |
| Walk, seat to platform | 22 s | **12 s** | worked out: nobody goes faster than 1.4 m/s, an ordinary walking pace, not even from the farthest seat |
| Between two people at a doorway | 1.2 s | **0.6 s** | reasoned: two abreast in 1.25 m, each file as before |
| First one on sets out | when the last one off is done | when he reaches the doorway just as the last one off has left it | reasoned; they still never meet in the doorway |

No measured figure for Indian suburban trains was found. A study of train doors by Harris, Risan and Schrader (2014) says that people do pass a wide door both ways at once, and that width alone counts for less than one would think
(<https://doi.org/10.2495/CRS140051>, abstract only). So getting on and off at the same moment was not put in: the time saved comes from the number of doorways and the short walks.

**How long the doors take**, opening to shut (60 trains of 24 calls each; nothing was tuned to reach a number):

| Load | On / off, whole train | Before | Now |
|---|---|---:|---:|
| low: 1 on and 1 off a coach | 12 / 12 | 51 s | **25 s** |
| 4 on and 4 off a coach | 48 / 48 | 57 s | 27 s |
| **ordinary, small halt** (what the game draws) | 113 / 93 | 67 s (61 - 78) | **32 s** (28 - 40) |
| ordinary, large station | 152 / 124 | 72 s (64 - 81) | 34 s (29 - 40) |
| every seat taken, half get off, 24 a coach get on | 288 / about 580 | 99 s | 46 s |
| every seat taken, all off, 24 a coach on | 288 / 1,168 | 127 s | 59 s |
| end of the journey, all off | 0 / about 900 | 79 s | 46 s |

The train goes when the fullest doorway is done: 14 people there at an ordinary halt. Standing passengers (about 2,300 more in the real train at its fullest) are not in the game; a real crush is longer than the last lines.

**In traffic**, from standing still to moving again: 37 s in the middle, 35 to 40 (peak trial, 75 calls at small halts of EMUs that were late, so that nothing but doors and driver held them). The driver adds about 5 s. An EMU that is early still waits for its booked time.

**Proof that all other trains stand as before:** the ten-minute runs from 03:00, 08:30, 13:00, 18:30, 20:10 and 23:00 of the recorded day are equal minute by minute to those before the change; the one from 08:30 has 89 stops with open doors and 22,197 people through them, 18:30 has 84 and 24,092, 23:00 has 69 and 23,124.
Five faults put in on purpose are each noticed by `tests/test_passenger_service.gd` (5 new tests).

**For the planner:** the time of every single call is known beforehand, because it follows from the train's name, its calls and the kind of station: `tools/tt_builder/check/dwell.gd` `exchanges(id, stock, major)`. It asks the game's own code and gives the new times without a change.
To the time of the doors add about 5 s until the train moves. Without that tool: 40 s at a small halt covers nearly every ordinary call; 30 s is too short for all of them.

**On the platform** (`game/passenger_crowd.gd`): people now go to and wait at all four doorways; before, the picture knew the two at the ends only. It takes its times from the simulation, so the shorter walk is drawn as it is, at 1.4 m/s at most.
Those who get on set out while the last ones off are still on their last steps on the platform; they pass each other there. No other file in `game/` has a time of its own for this: `hud*.gd`, `door_control.gd` and `main.gd` show what the simulation says.
The player's own doors (`MIN_DOORS_OPEN`, 20 s) are as before. Not looked at in a window on this PC.

## The cab

The motor coach has a working cab of its own since 29 December 2026: **docs/cabs/chn_emu.md** (sources, what is assumed, what the game moves).
No picture of a Chennai cab was found; it is built after the same kind of train in Kolkata and Mumbai. The digital screens of the common
fittings are gone, also from the cab at rest. The old EMU (`ir_emu_dmc`) still has no working desk.

## Tests

`tests/test_chennai_emu.gd` (7): make-up, seats, mass, power, speed, 0 - 40 km/h, tables, far forms, width, the old EMU as before. With wrong mass,
order and width put in on purpose it fails. 42 test files that touch the changed lists: 351 passed, 0 failed. Two of them hold lists and were
moved on: 47 detailed models instead of 44, and the Chennai EMU among the trains without gangways. Not run: the recorded day, the full suite,
and any look at the train in the game itself (no window on this PC).

`tests/test_cab_chn_emu.gd` (9): the cab's description, no screens, speed needle, controller, dead man's handle, brake handle with its lamp, reverser and
wiper valve, pedal, both ends, the room inside its shell. With ten values of the description made wrong on purpose the matching tests fail; the old
coach had five screen paints, the new one has none. The wider run (108 test files that touch the changed lists,
the walking maps and the cabs; without `test_parallel_lines.gd`): 863 passed, 1 failed, a list of 44 models that is 47 now (moved on, passes).

A trap found on the way: in GDScript `condition or "text"` is always `true`, so a test that ends `return x or "why not"` can never fail. 108 such last
lines stood in 40 older test files. They now read `true if x else "why not"`, and `tests/test_tests_can_fail.gd` finds any new one. Seven tests failed then.
All seven were wrong from the day they were written; the game was right:

| Test | What was wrong in it |
|---|---|
| `test_cab_wap4.gd`, which way things go | looked at a point beside the A9 handle: 79.6 mm of travel where 80 were asked; the handle's end moves 135 mm to the right |
| `test_cab_wap4.gd`, the room fits | asked for 1.500 m from the middle; window rubber and bars reach 1.506, inside the glass at 1.507 (measured) |
| `test_cab_wdm3.gd`, which way things go | looked across the two levers instead of along them; power comes 0.21 m towards the driver, the A9 goes 0.11 m away |
| `test_cab_wdp4.gd`, which way things go | took the speed needle as built upright; it is built standing on 0, lower left |
| `test_coach_route_boards.gd`, boards as built | looked for the second board by a name the engine changes; both are lettered |
| `test_manual_doors.gd`, open is refused | had no passengers aboard, so every refusal came from that and none from its own reason |
| `test_manual_doors.gd`, call not served | all three calls lay in one place, so the train had already arrived at the last one |

## Before it can run in a timetable

The ban is not the only thing. **Must be done:**

1. The width: the rule is built (above). `map`'s two mends, then both lists stored again; the planner has to learn the second list.
2. The ban: `docs/chennai/emu-ban.patch`, on the lead's word.
3. The timetable's rows say `emu`, the old EMU (`chennai.py` in `next/chn-timetable`): `emu_chn` instead, and plan again, because it pulls away and brakes differently. The export of the fleet takes it from the list of kinds.
4. `docs/chennai/emu-main-pc.patch`: the train's name for `game/launch.gd` (the main PC's file).
5. The seal: `sim/stock/ported_stock.gd` and `sim/passenger_service.gd` got new entries only, but they are under it, as are the files of the rule for wide trains and its second list: seal again after the merge, no new day.
6. A look at it in the game on the main PC, with the time a frame takes: outside, inside, cab, and many at once. Never done.

**Others' work that it waits for** (their notes): yard roads (26 rakes at night, 11 roads) and the mark "stays where it ended"; the passenger lists of finished trains dropped, or the evening's saved state comes too near its limit.

**Can wait, but shows:** standing passengers (the game knows seated ones only, 1,168 people instead of about 3,500); no door leaves move, these trains run with open doors; the second livery.
