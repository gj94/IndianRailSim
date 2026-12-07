# Yards behind a headshunt: Ernakulam Jn's coaching yard and Shoranur Jn's yard roads

Branch `next/yards` (5 December 2026, other PC), from `rest/waits` at `d24e6ef2`. The two
yards `docs/ernakulam-chord.md` and `docs/shoranur-junction.md` listed as not built, because
the game had no shunting move that reverses in a headshunt. Both are built only with the new
lines on (Ernakulam's with `ernakulam_chord`, Shoranur's with `palakkad_line`); today's
railway (`TRAIN_GAME_TODAYS_RAILWAY=1`) is untouched.

**The shunting move is on by default since 6 December 2026 (`next/yarduse`)**: it was parked off
while no full day had been run with it; "In the day" below has the proof. `Kerala.shunt_moves`
(static, `Kerala.shunt_moves_default()`: on unless `TRAIN_GAME_SHUNT_MOVES=0`) decides whether
`_shunt_yard` lists a yard in `w.scenery.shunt_yards`. Off: the track, the turnouts and
the roads (depots marked `shunt`, which every stabling search and depot start passes over) are
built, nothing in `sim/shunt.gd` runs (every hook in `priority_dispatch._highest_platform`,
`priority_dispatch.choose_platform`, `depot_starts.try_start` and `depot_workings.update` asks
the listing first), and rakes stable on and start from the fans and roads they used before the
yards. Nothing the old behaviour used was taken away: Shoranur's roads 9-12 were unconnected
storage that no rake could reach, Ernakulam's south fan `RK` only changed sides.
`test_the_shunting_move_is_on_by_default_and_can_be_switched_off` proves both. Today's railway
(further lines off) has no yard, so the switch changes nothing there.

**Nothing here has been seen rendered: this PC cannot render.** The main PC's list is at the end.

**Since 6 December (`next/ersthroat`, `docs/ernakulam-junction.md`) Ernakulam Jn's north end is
the mapped throat.** For this page: the east side's roads begin at the mapped turnouts (platform
3 at +153.1, platform 4 at +216.4; platforms 5 and 6 still at +288, now on the mapped yard line,
which runs on north to D as its own track); platform 6's road swings east sooner, so the pit
lines are 12 and 10 m longer (708.4 m from +376, 665.0 m from +420; they hold 651 and 608 m);
the yard's lead runs into the tandem turnout and the headshunt leaves its turnout without a
corner (`tests/test_track_kinks.gd`); a rake keeps its yard road at D while it changes ends.
The figures below are the yards work's own, of 5 December, except where a line says otherwise.

```
python -I tools/maps/yards.py plan     # -> data/routes/kerala_coast/yards/ERS.json, SRR.json
```
(`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`; 64-bit Python 3.12.)
Tests: `tests/test_yards.gd`. Code: `sim/shunt.gd`, `Kerala._shunt_yard`.

## The shunting move (`sim/shunt.gd`)

In real life a rake that ends at such a station is drawn out of its platform into a dead-end
neck beyond the points (the headshunt), stops, and is propelled back over the points into a
yard road; to start a train the rake is drawn out of its yard road into the neck and propelled
into the platform. The neck keeps the move off the running lines.

The game makes both moves from what it had: the empty-stock working (`sim/depot_workings.gd`),
the depot start (`sim/depot_starts.gd`) and the reversing call (`sim/reversal.gd`).

- **In.** After unloading (90 s), `Shunt.offer` looks for a move that can be made now: the
  station has a yard for this rake, the neck is reached running on from where the rake stands,
  the neck holds it, nobody has the neck, and a yard road that holds it is free. The
  empty-stock working then has three calls: the platform, **the neck (a reversing call,
  `reverse` + `propel`)**, the yard road. The yard road is reserved before the rake moves.
- **Out.** `Shunt.try_start` (from `DepotStarts.try_start`, asked before the ordinary depot
  start, from 30 min before departure when the station has three platforms free, else from 15
  min plus the time in the neck; not later than 11.5 min plus the time in the neck, so that the
  service does not leave late for it: then the ordinary start): the neck free, a platform free
  that the rake can reach from the neck and from which its second call is reached (the booked
  platform first, then the highest-numbered), a yard road free. The rake is put on the
  yard road at its exit signal and runs a working of its own: yard road, **the neck (reversing
  call)**, the platform. Its service's timetable waits meanwhile as plain data in
  `depot.service` (so a save carries it); when the rake stands at the platform it is the service
  again, its origin the road it stands on (`Shunt.arrived`, called from
  `RailWorld._timetable_turn`). A service that leaves away from the neck (northbound at
  Ernakulam Jn) gets its locomotive at the front there (time only). Since `next/yarduse` a
  locomotive-hauled service that leaves *towards* the neck (Ernakulam Jn's southbound expresses)
  comes out the same way: propelled in, its locomotive is already at the neck end, and the rake
  turns round where it stands (`depot.turn`; `turn_back` with the cab flip, no time added).
  Multiple units leaving towards the neck start as before (their driver would walk the train
  twice).
- **In the neck** the change of direction is time only: 3 min for a locomotive-hauled rake
  (propelled back: no locomotive runs round; the consist stays as it stands, `cab_end` flips),
  5 min for a multiple unit (its driver walks to the other cab). A hauled rake that was
  propelled into its platform gets its locomotive at the front there (time only).
- **Authority.** The rake is an ordinary train to the dispatcher: routes are set from signal
  to signal (platform starter to the neck's buffer; the neck's exit signal to the yard road or
  the platform's signal), points lock, and it waits at red like anything else. Priority 15,
  the lowest on the map, as all empty stock.
- **One move at a time has the neck**: a rake with `depot.neck` and a working under way owns it
  from when its working is made until it is stabled (in) or at its platform (out). No new
  world state: the claim is the rake's own `depot` entry.
- **No waiting on running lines, no deadlock.** A move is made only when every part of it is
  free now. Otherwise the rake does what it did before this branch: the other stabling roads
  (in) or the ordinary depot start (out). The one wait allowed: a terminated rake may stand at
  its platform up to 7 min for a move *into* the yard to clear the neck (such a move always
  ends: its road is reserved); never behind a rake coming out, which may itself be waiting in
  the neck for a platform. A rake coming out waits in the neck, off every running line.
- **Platform choice** (`priority_dispatch._highest_platform`, a few lines): a terminating
  rake that the yard takes prefers a loop road from which the neck is reached running on; a
  rake coming out keeps its service's booked platform when it can have it; and while a
  shunting move is under way at the station, a rake out of any depot holds out for a platform
  on its own side until 11 min before its departure (`Shunt.keep_side`; 6 min until
  `next/yarduse`, which left the rake no time to reach its platform). Without the last rule
  a depot rake took the other side's main platform during the minute the ladder was shut, and
  a through train then had to use the yard side, across the Kottayam leg's junction (M002
  lost 13 min at Ernakulam Jn in the first trial). Since `next/yarduse` also: a train that
  stops at the station is given another platform than the one a rake coming out of the yard is
  running to, when another will do (`Shunt.targets`, `TARGET_COST` in
  `priority_dispatch.choose_platform`); and a rake out of any depot leaves alone the booked road
  of a train not yet on the map that leaves before it within 12 min
  (`depot_starts.kept_for_start`, a general rule).
- **No late starts**: a rake is put on a yard road at the latest 11.5 min plus the time in the
  neck before its departure (the move takes 9-10 min of running at Ernakulam Jn), and never
  while the day is being assembled (the world has not stepped).
- **Native mirror.** No C++ change was needed: a move is a depot working or a depot start to
  the native driver (`RailTrack::run_train`: running, the dwell in the neck, waiting for the
  exit signal are its ordinary states), and the change of ends is handed to the script exactly
  as a booked reversal is. `test_native_and_script_agree_on_the_shunting_move` runs the same
  45 minutes with the native driver, with the script's driver and with every native answer
  checked against the script's: identical, 0 mismatches.

## In the day (6 December 2026, `next/yarduse`)

The move was proved in short windows only (above); this branch ran it through whole days of
Kerala Round the Clock (446 services, native core, no checkpoints) and fixed what stood in the
way. Window tool for this work (not shipped): a run from midnight or a saved state to a clock,
printing the moves made, starters late at Ernakulam Jn and Shoranur, waits over 10 min, a
station's platforms and the reasons a depot rake has for not moving.

**What the first days showed (old code, before next/tvc).** Both days finished (446/446, 0
events); the longest waits grew (41.6 and 40.8 min against 33.2 and 38.9), but none of the long
waits was at a yard: the moves themselves cost other trains about 7 min a day in all (reasons
naming a yard road or the neck). The long waits were the day's own hotspots, decided the other
way by small differences: Kayamkulam's starters (L015 or M003 at 06:40-07:20, L033, L021, L027)
held for overtakes; Angamaly's locals (L140, L138); the Thiruvananthapuram South / Balaramapuram
stand-off at 14:12 (since fixed on `next/tvc`). At the yards:

| Found | Cause | Fix |
|---|---|---|
| M063's rake (south fan, 10:15) at platform 4 at its booked departure | `keep_side` held it for its own side until 6 min before its train, while a rake coming out of the yard shut the east side; platforms 1 and 3 were free | hold only until 11 min before (`KEEP_SIDE_UNTIL`) |
| Rakes coming out of the yard ranked as late trains | `dispatch_engine._rake_priority` read the working's departure (when the rake was put on the yard road) | the train's own departure (`depot.service`) |
| M093's rake stood in the neck 15 min; M103 left 19.7 min late | arrivals (M013, L088) took the two platforms that hold a full rake and reach the neck; with the neck held M103's rake could not come out by it and the south fan's way out crosses the Alappuzha line's stem | an arrival is given another platform than the one a rake coming out is running to, when another will do (`Shunt.TARGET_COST`) |
| L213 (Shoranur, 17:34 to Nilambur Road) 13 min late (also with the move off) | the rake of L203 (17:45 to Coimbatore) came out of the depot onto the Nilambur road, L213's only platform | a depot rake leaves alone the booked road of a train not yet on the map that leaves before it within 12 min (`depot_starts.kept_for_start`, general) |
| M069 (Ernakulam Jn 09:57, southbound) 20 min late in the merged day | its rake found no road at D that held it; it appeared at platform 1 once that was clear | a locomotive-hauled train leaving towards the neck comes out of the yard when D has no road for it (`turn`; only then: with every southbound express coming out this way the neck was held so long that the yard's own moves waited, 19 starters over 3 min late before 15:00 against 14) |

**The final days** (code a4cb6c3a: this branch with `route/junctions-and-kinks` at a50e080f
merged, the Nemom-line fix b351f054 and the main PC's R110 in; native core, no checkpoints; one
run each, the move on against the same code with `TRAIN_GAME_SHUNT_MOVES=0`; delayed: K1 held 10
min at 06:50, its booked departure, `--delay=600 --delay-at=24600`, so that the hold bites in
both runs: at 07:30 and 07:17 it stood still in one run and was running in the other):

| | Normal, move on | Normal, off | Delayed, on | Delayed, off |
|---|---:|---:|---:|---:|
| Finished / events | 446/446, 0 | 446/446, 0 | 446/446, 0 | 446/446, 0 |
| Longest wait (min) | **31.1** (L089, its start at Ernakulam Jn) | 38.0 (L221, its start at Thrissur) | **35.6** (M020, Balaramapuram) | 42.3 (M063, Thiruvananthapuram Central) |
| Waits over 20 / 30 min | 15 / 3 | 14 / 2 | 12 / 3 | 11 / 3 |
| Station calls over 10 / 20 / 30 min | 83 / 11 / 3 | 70 / 11 / 1 | 79 / 10 / 2 | 82 / 10 / 3 |
| Overtakes / crossings (detector) | 484 / 3,481 | 493 / 3,509 | 489 / 3,498 | 508 / 3,504 |
| Reversals | 12 of 12 | 12 of 12 | 12 of 12 | 12 of 12 |
| Ernakulam Jn starters over 3 min late (of 105); of them with the rake at the platform less than a minute before departure | 29; 5 | 24; 5 | 22; 3 | 27; 7 |
| Shunting moves in / out: Ernakulam Jn, Shoranur | 35 / 37, 7 / 10 | - | 34 / 40, 8 / 10 | - |

The day is chaotic (two runs of the same shunting-off code on two bases gave 26.5 and 38.0 min);
judged by the pairs: the longest wait is lower with the move on both days, one more wait over 20
each day, overtakes 9 and 19 fewer. The long waits on and off are the day's own hotspots
(Kayamkulam's starters held for overtakes, Angamaly and Chalakudi locals, the coast single line,
Thiruvananthapuram's south end), none of them a yard move. The switch is on by default on that
showing.

**Ernakulam Jn starters late because of the rake, in the final days (move on):** M069 (09:57,
southbound, normal day, 20.1 min: no road at D held its LHB Vista rake, S024's rake had the one
that does, and the east-side platforms the yard reaches were all taken; it appeared at platform
1 when S016 cleared it); M103 (20:35, 18.6) and M101 (19:39, 8.9), rakes from the south fan in the
evening: the south fan's way out crosses the Alappuzha line's stem and the east lead the neck
leaves from, and in 19:30-20:35 the yard's neck was taken by other moves (the day books five
full-length Kottayam departures in 35 min there); M075 (20:45, 6.2, out of the yard southbound,
19 min in the neck for a platform). L089 (19:25, 32.4 min, the normal day's longest wait) had its
rake at the platform on time and was held for M085 and then by moves on the east ladder. In the
delayed day the rake-caused starts were L136 7.4 (south fan), M075 7.6 (D), M103 4.4 (yard).

**Shoranur**: the Kozhikode-side MEMUs (L117-L130, L175-L178) go in and come out by the east
headshunt (7-10 a day each way); the Nilambur trains cannot: they use the platform 1 road (`SRR_P8`),
which does not reach the headshunt, as in real life (their headshunt, 1316519434, is not built).
L215 (20:51 to Nilambur Road) is 10.7 min late in every day, on or off: the rake of L216, ended on
the same road at 20:31, unloads and runs to the west fan (`SRR_DEPOT_LU`) behind trains on the Kozhikode side; the starter appears on the road only once it is clear.

**What remains**: the evening at Ernakulam Jn (one neck for 70 moves a day; the south fan across
the stem); Nilambur's rakes at Shoranur; the day's hotspots above (for the lead's retiming).

## Builder (`sim/layouts/kerala_coast.gd`)

`data/routes/kerala_coast/yards/<code>.json` (made by `tools/maps/yards.py`), read with the
station overrides when every switch in `applies_with` builds its line:

| Key | Meaning |
|---|---|
| `station_fields` | merged into the station's operations entry: `ladder_spans` (`{lane: [m, ...]}`, the ladder's spans instead of the builder's 1 in 13), `tandem` (`{end, lane, stub, lateral, node, edge}`: the lane's last road ends on a second turnout `stub` m inside the last ladder node), `line_depot_side` (which side the reconstructed line depot's fan stands) |
| `drop_roads` | road numbers left out of the station (Shoranur's unconnected storage roads) |
| `cuts` | `{edge, s, node, piece}`: a turnout put into a running edge (`_cut_edge`) |
| `nodes`, `edges` | as a mapped yard's (`yards` in a line file): an edge runs from its far end `a` to its near end `b`; `"@NAME"` is a node of the station. `road: true` a stabling road (a depot, entered running -1, exit signal `exit_offset` m in from its turnout); `neck: true` the headshunt (entered running +1, exit signal `neck_exit_offset` m in) |
| `clearance` | fouling distance of the yard's turnouts (the builder's 195 m everywhere else) |
| `stock` | `hauled` (locomotive-hauled rakes), `units`, `any` |
| `measured` | lengths and distances from the mapped track, for the tests and this page |

The yard is listed in `w.scenery.shunt_yards[code] = {neck, neck_direction, roads, stock}`;
its roads are depots with `shunt: true` and `neck`, which the ordinary stabling search and
depot start pass over.

## Ernakulam Jn's coaching yard (`yards/ERS.json`, with `ernakulam_chord`)

### What the map shows (coast chainage, 0 = 744 m north of the station node; lateral + west)

| Mapped track | OSM way | Where | Length |
|---|---|---|---:|
| The yard line: from D along the Kottayam leg, PF5's road, on south as the headshunt | 640487681 | -376 .. +1,850; PF5's road +338 .. +980 at -48.7 | 3,005 m |
| **Headshunt**: the yard line beyond its last turnout, dead-ended, 4.4 m east of the Alappuzha line | 640487681 | +1,295 .. +1,850 at -4.4 | **555 m** clear (716 m from the yard's south turnout) |
| **Pit line**, between PF5 and PF6, both ends on the yard line | 640552570 | +342 .. +1,079 at -52 .. -54 | **740 m** |
| **Pit spine**: from the yard line's south end north past PF6 to a dead end; PF6's road hangs off it at both ends | 285881579 | +1,135 .. -2; -57.6 .. -59.4 beside PF6 | **1,150 m** |
| PF6's road | 640552573 | +533 .. +1,083 at -66 | 556 m |
| A loop off the spine | 640552576 | +810 .. +997 | 189 m |
| North stubs off the spine and the yard line (9 short roads and links) | 640552579 .. 640552600 | -2 .. +454, -46 .. -132 | 46 .. 449 m |
| Links from the platform roads onto the yard line and the headshunt | 1312327364 (PF2), 640552568 (through line), 640552557 and 640552552 (Alappuzha line), 640552565 (PF1) | +996 .. +1,380 | 59 .. 93 m |

In real life every platform reaches the headshunt: PF4, PF5 and PF6 along the yard line, PF2,
PF3 and the through line by 640552568, PF1 across the Alappuzha line (640552565, 640552557).
The mains converge at +1,205; the east side's roads join the yard line between +980 and +1,135.

### What the game builds

| Game | On | Length | Holds |
|---|---|---:|---:|
| `ERS_DEPOT_CY_ROAD_1` (pit line) | 640552570's line, 4.3 m east of PF5's road (within 1.67 m of the mapped track where it runs beside PF5) | **708.4 m** (+376 .. +1,084; 696.4 m from +388 before the mapped north throat) | 651 m |
| `ERS_DEPOT_CY_ROAD_2` (pit spine) | 285881579's line, 9.6 m east of PF5's road (within 0.96 m) | **665.0 m** (+420 .. +1,084; 655.0 m from +430 before) | 608 m |
| `ERS_DEPOT_CY_LEAD` | from the pit lines' turnout (`G1`, +1,084) to the tandem turnout | 95.8 m | |
| `ERS_TANDEM_R` / `ERS_RT` | a tandem turnout at PF5/PF6's south end: PF5 straight on, then PF6 and the yard's lead | 20 m | |
| `ERS_DEPOT_CY_NECK` (headshunt) | off the east side's lead 20 m beyond its fan (`NJ`, +1,556), then on the mapped headshunt's own line (-4.5) to +2,201 | **645.3 m** | 578 m |

- **The east side's ladder re-laid** (`ladder_spans`: 138, 72, 126 m, the pitch of the mapped
  yard line, 1 in 8.5 turnouts): PF3 from +90 to +1,398, PF4 +162 .. +1,326, **PF5 and PF6
  +288 .. +1,200** (911 and 893 m between turnouts; were +445 .. +1,043, 599 m). The mapped
  yard line's north links are at +278 and +338, its south joints at +980 .. +1,135. The fans
  stay at -48 and +1,536. PF5 and PF6 now hold a 480 m train (167 m before: only a 3-car DEMU).
- **Connections**: the pit lines and PF6 fan out of one tandem turnout at PF5's south end, as
  PF6, the pit line and the spine fan out of the yard line's south end; from there the ladder
  runs to the east side's fan and the neck. Every east-side platform road (PF2 .. PF6) reaches
  the neck running on south and is reached from it; none of it touches the Alappuzha single
  line (`ERS_RLEAD_U`, `ERS_RSTEM` are never run over: tested).
- **Rakes**: `stock: hauled`. Locomotive-hauled rakes that end at Ernakulam Jn from the north
  go into the pit lines by the headshunt; hauled rakes of northbound services come out of them.
  Multiple units, rakes from the south and southbound starts use the yard line and the
  marshalling yard at D (`LY`) or the south fan (`RK`) as before, and so does any rake when the
  neck or both pit lines are taken.
- **The reconstructed south fan `RK`** stands west of the line now (`line_depot_side`), clear
  of the headshunt; nothing else about it changed.

### Still departs from the map

| What | Game | Mapped | By |
|---|---|---|---:|
| Headshunt's place | begins at the east side's fan (+1,556) and ends at +2,201 | +1,205 .. +1,850 | 351 m south, as the game's south fan is (+1,536 against +1,205); the same line (4.5 m east of the Alappuzha line) from +1,850 |
| Headshunt's length | 645 m | 555 m clear, 645 m from the mains' fan | 0 .. 90 m |
| Pit line 640552570 | 708 m, dead end at the north | 740 m, its north end on the yard line at +342 | 32 m; the north turnout not built (PF5's road must stay one piece) |
| Pit spine 285881579 | 665 m beside PF6, dead end at +420 | 1,150 m, on north past PF6 to the stubs | the game's PF6 leaves PF5's turnout at +288 and crosses the spine's line north of +430 |
| PF6's road | between PF5's turnouts | hangs off the pit spine at +533 and +1,083 | the builder's road |
| The pit lines' south end | one lead to a tandem turnout at PF5's south end (+1,084 .. +1,200) | the pit line joins the yard line at +1,079, the spine at +1,135 | 5 .. 65 m |
| Laterals of the pit lines | straight, 4.3 and 9.6 m from PF5's road | 3.2 .. 5.3 m (as traced) | up to 1.12 m |
| The west side (PF1, the through line) | does not reach the headshunt | by 640552565 + 640552557 across the Alappuzha line | not built: the game's west-side fan is on the single line |
| The loop 640552576 and the nine north stubs | not built | mapped | no rake of the day fits them (46 .. 449 m) |
| The east side's ladder | south end: 1 in 8.5 pitch, R 190 m S-curves, to the builder's fan. North end (since 6 December): the mapped ladder and yard line | the yard line itself is the ladder | south joints 65 .. 220 m; north turnouts at their mapped chainages (PF5/PF6's fork 10 m south of the link) |
| Ernakulam Jn's fans, the siding 514137864, the yard turnout | as `docs/ernakulam-chord.md` | | |

## Shoranur Jn's yard roads (`yards/SRR.json`, with `palakkad_line`)

### What the map shows (metres from the station node along the coast axis, + east; game lateral = mapped - 5.8, + south)

| Mapped track | OSM way | Where | Length |
|---|---|---|---:|
| Yard road, both ends on the Up main | 373560594 | -457 .. +585, +22 .. +29 | 1,055 m |
| Yard road, west end on the Up main, east end on 373560594 | 514576191 | -489 .. +403, +28 .. +35 | 908 m |
| Yard road, a loop off 514576191 | 514576201 | -347 .. +334, +33 .. +40 | 697 m |
| Link from 514576201 to the east headshunt | 514576202 | +281 .. +693 | 411 m |
| **East headshunt**, dead-ended, beside the Thrissur leg; off the Up side's feed by 635768031 (93 m) | 827738580 | +693 .. +1,206 | **502 m** |
| West headshunt, dead-ended, off 514576191 | 635768040 | -394 .. -885 | 503 m |
| Shed roads and sidings south of the yard roads | 621140034, 621140035, 621140037, 635768046 .. 050, 584919497 .. 501 | | 138 .. 896 m |
| North side: a headshunt east of PF1 and short sidings | 1316519434 (429 m), 635768012, 621140033 | | |

The yard roads are loops off the Up main: a rake from an Up-side platform is drawn east into
827738580 and propelled back into them (or west, onto the main line and back).

### What the game builds

| Game | On | Length | Holds |
|---|---|---:|---:|
| `SRR_DEPOT_SY_ROAD_1` | 373560594 (within 1.5 m: 4.5 m kept from the game's PF7 road) | **540.0 m** (-270 .. +262) | 483 m |
| `SRR_DEPOT_SY_ROAD_2` | 514576191 (within 1.05 m) | **435.1 m** (-245 .. +182) | 378 m |
| `SRR_DEPOT_SY_ROAD_3` | 514576201 (on it), then into road 2's turnout | **441.8 m** (-250 .. +182) | 384 m |
| `SRR_DEPOT_SY_LEAD`, `_LADDER` | from the Up side's lead (`YJ`, +452) to the roads' turnouts `G1` (+262), `G2` (+182) | 191.7, 80.3 m | |
| `SRR_DEPOT_SY_NECK` (east headshunt) | off the Up side's lead at its mapped turnout (`NJ`, **+599**, 1.3 m from node 571782457; +470 until 6 December), 5.6 m south of the Thrissur leg to +700, then **on 827738580** (within 0.01 m) to its mapped end (+1,206) | **594.6 m** (mapped 93 + 502) | 517 m |

- The four unconnected storage roads (9-12) are gone (`drop_roads`); the platform roads are
  untouched.
- **Connections**: both turnouts stand on the Up side's lead between its fan (+440) and where
  it meets the Thrissur leg (+688, `docs/shoranur-junction.md`, "The ends as mapped"): the
  yard's lead faces the neck, the neck faces the station, so a rake runs platform, neck, yard
  without touching the single line or the Down side's lead (`SRR_RLEAD_U`, `SRR_PSTEM`:
  tested). The Up side's crossover to the Down side (`SRR_XOVER_R0`) leaves the lead between them. The Up-side roads (PF6, PF7) reach the neck; the Down side (PF1-5) does not, as in
  real life (its own headshunt is 1316519434).
- **Rakes**: `stock: any`. Trains that end at Shoranur from the Kozhikode side are put on PF7
  (then PF6) when free and go into the yard; before this they ran empty to Thrissur's depot,
  30 km, because no stabling road lay ahead of them. Trains for the Kozhikode side and Nilambur
  start out of the yard. Trains from Thrissur or Palakkad, and trains for them, use the west
  fans (`LD`, `LU`) as before.

### Still departs from the map

| What | Game | Mapped | By |
|---|---|---|---:|
| East headshunt's turnout | on the Up side's lead at +599, then 5.6 m beside the Thrissur leg to +700 | 635768031 off the Up side's feed at +599 (3.5 m beside the mapped leg) | at its place; up to 2.3 m to the side as far as +745 (the game's leg lies 2.8 m south of the mapped one there) |
| Yard roads' east ends | one lead from +452, turnouts at +262 and +182 | 373560594 at +585, 514576191 on it at +403, 514576201 at +334 | 320, 221, 152 m short |
| Yard roads' west ends | dead ends at -270, -245, -250 | on the Up main at -457 and -489 (514576201 a loop from -347) | not connected; 187 .. 244 m short |
| Yard roads' lengths | 540, 435, 442 m | 1,055, 908, 697 m | about half |
| Yard road laterals | 4.5 m kept between roads and from PF7's road | as traced (PF7's mapped road wanders 17.6 .. 22.4) | up to 1.5 m |
| Link 514576202 (yard to headshunt direct) | through the lead | mapped | not built |
| West headshunt 635768040, shed roads, the sidings south of the yard, the north side's headshunt and sidings | not built | mapped | sheds and goods; the north-side roads would need the Down side re-laid |
| Stabling for trains from Thrissur and Palakkad | reconstructed west fans `LD`, `LU` | the yard | they face away from the east headshunt |
| Everything in `docs/shoranur-junction.md`'s table | unchanged | | |

## What the main PC must look at or change

Nothing was seen rendered. To look at (`tools/look.gd` at `ERS` and `SRR`, aerial and low):
- Ernakulam Jn: the pit lines between PF5 and PF6 (two tracks 4.3 and 9.6 m from PF5's road,
  +388 .. +1,084); the tandem turnout at PF5/PF6's south end and the lead between them; the
  re-laid east ladders at both ends (sharper than the builder's); PF5 and PF6's platforms,
  now 320 m longer (their roads are 911 and 893 m); the headshunt beside the Alappuzha line
  to +2,201 (buildings or a road on it? any bridge between +1,850 and +2,201?); the south
  stabling fan `RK` on the west side now (through what?).
- Shoranur: three yard roads south of PF7; their lead off the east throat; the headshunt
  beside the Thrissur leg (the curve, the Bharathapuzha approach); the storage roads gone.
- A rake propelled into a pit line: the locomotive must be at the south end (`cab_end`
  flipped in the neck); a hauled rake propelled into a platform shows its locomotive at the
  rear until it stands, then at the front (time-only attach).
- `game/depot_start.gd` (reserved, not edited): a player who boards a service while its rake
  is coming out through the headshunt drives the yard working (`depot.service` holds the
  service; `Shunt.coming_out(train)`); if that file assumes `timetable.stops[0]` is the
  origin platform during positioning, it needs `Shunt.target(train)`. `game/hud*.gd`: the
  call list of such a rake is the working's (yard road, "Headshunt", platform).
- Since `next/yarduse` (the move on by default): a southbound express at Ernakulam Jn that came
  out of the yard stands at its platform with its locomotive at the south end, leading (it was
  propelled in from the neck and turned round where it stands, `depot.turn`; no locomotive
  movement is drawn). A northbound one shows its locomotive at the rear while it is propelled
  in, then at the front. Watch for a locomotive drawn at the wrong end of either, and for the
  rake's position after the turn (the head is the old tail; nothing should jump).
- The shipped day was recorded with the move off: with it on by default the day's replays
  differ (`node tools/reseal-day.mjs` will report it). Re-make the day (checkpoints, the delayed
  run beside it) and reseal, as `CLAUDE.md` says for a behaviour change.

## What the move assumes (for other yards, e.g. Thiruvananthapuram Central's)

`sim/shunt.gd` and `Kerala._shunt_yard` assume, for each station: **one** yard, entered only
through **one** dead-end headshunt (`neck`), the neck entered running +1 (`neck_direction` is
written as 1 in `_shunt_yard`) and its roads dead-ended and entered running -1 (each a depot with
one exit signal `<road>-X` at the neck end); one move at a time owns the neck; a rake goes in only
from a platform road it can reach the neck from running on (so a yard can serve only trains that
end facing it), and comes out only to the platforms reached from the neck. A yard with ladders at
both ends, through roads or a second neck (a real yard beside a platform with a neck to one end
and a ladder to the other) does not fit: it needs `neck` and `neck_direction` per entry, roads
with an exit signal at each end, and the in/out choice made per end.
