# Sharp turns in the laid track (6 December 2026)

The user, driving V016 in R107: "very sharp turns in the tracks" between Walayar and Ettimadai and
at a place before it, seen on the dispatcher's map at its 20 m scale (`.local/cosmetic/sharp-turn-0025.png`
on the main PC). The track's shape is the simulation's own (`sim/layouts`, `data/routes/kerala_coast/lines`),
so mending it changes the railway and needs the day re-made: for the PC that owns the layout.

The first survey (main PC) is kept below as the "before", with every one of its 96 entries
accounted for; then what the turns were, why the builder made them, how it is mended
(`next/kinks`), and the test that keeps them out.

**In short.** Of the 96 entries, 35 were in the track, all on the new lines, and all are under
1 degree now; 61 were not in the track (a segment of 2 to 164 mm beside a node, whose direction
the single-precision points cannot hold). The 65 and 55 degree entries between Kanjikode and
Ettimadai were not bends of the mapped track: they were position jogs where a split's own track
joins the main track (3.74 m at Kanjikode, 1.01 m before Ettimadai, 0.31 and 0.96 m between
Ettimadai and Madukkarai), because the builder joined the split at the section's track spacing
instead of its mapped lateral; the main PC's Palakkad research says the same, and this is cause A
below. `WRA_ETMD_U4 -> U5` (21 degrees, the place of the screenshot) is a 7 mm first segment
read in single precision: confirmed, nothing is bent there.

**The old coast, plainly.** The first survey's old-coast entries (Kazhakuttam 9, Thiruvananthapuram
Central 6, `KPTM_PVRD_D1 -> D2` 18.4, `TVCN_XRD0 -> XRD1` 16.3, `DAVM_PASA_M3 -> M4` 9.1,
`CKI_DINR_U0` 7.3, `TRVL_CNGR_U3 -> U4` 7.2, `KFQ_KTYM_U1_C1 -> U2` 6.7, `VRLR_NJT_U3 -> U4` 6.6
degrees and the rest) were never in the track the game lays or a train runs on: read exactly, each
is under 1 degree. What was wrong there is the sample a few millimetres from a node, which the
single-precision points (the dispatcher's map, track contacts, the sound) read a false direction
from. **In the default railway (further lines on, what the user plays) those samples are gone on
the old coast too** (1,090 edges lose one): the single-precision reading there now has nothing
over 3 degrees on any running line or turnout, old coast included (worst 1.9 degrees, the 8 mm
grain of single precision over a 0.5 to 1 m segment), and the exact reading nothing over 1.
**The lines-off railway** (`TRAIN_GAME_TODAYS_RAILWAY=1`, tests and tools only) is kept bit for
bit, so it keeps those samples and its single-precision reading (23 over 3 degrees on running
lines); its exact reading is clean, and `tests/test_track_kinks.gd` holds it to 1 degree in the
exact reading like the default railway. Only the two single-precision tests (nothing over 3
degrees, no segment under 0.25 m) are for the default railway alone. That is the one thing left
there, and it is left only to keep the lines-off railway identical to what the R70, R71 and
R101 pins fix.

## The measure

`tools/track_kinks.gd` (the measure) and `tools/survey_track_kinks.gd` (the tool) read the
built graph, not the data:

- at every point inside an edge, the turn between the segment before and the segment after
  (plan), and the radius that turn means over the two segments;
- at every node, for each edge the turn into its straightest continuation;
- optionally the sharpest curve of each edge over 20 m (`--tight=<radius>`) and steps in
  gradient (`--grades=<per mille>`).

```
<godot> --headless --path . --script res://tools/survey_track_kinks.gd -- [--least=1 --top=60 --tight=175 --grades=8 --float32 --tsv=<file> --geometry=<file>]
TRAIN_GAME_TODAYS_RAILWAY=1 ...        # the railway without the five further lines
```

Every edge has a class with its own limit (`LIMITS`, `JOINT_LIMITS`):

| Class | What | Limit at a point | At a joint | Why |
|---|---|---:|---:|---|
| running | plain line, platform roads, stems, shared depot accesses | 1.0° | 1.0° | at a 2.5 m sample 1° is a 143 m radius; the sharpest curve kept is 173 m |
| turnout | junction leads, crossovers, ladders, turnout legs, links | 1.5° | 1.5° | a 1 in 8.5 turnout curves at 221 m (0.65° a sample); 1.5° is 95 m |
| yard | depot and yard roads, their fans and leads | 2.5° | 4.8° | reconstructed stabling fans curve at 95 to 120 m; a mapped yard keeps its turnouts as mapped, two straight tracks parting at the crossing's angle (1 in 12 is 4.8°) |

A joint is held to the stricter class of the two edges that meet. Another builder's roads are
classed by id (`YARD_MARKS`, `TURNOUT_MARKS`) or by setting `kink_class` on the edge (the
builder sets it on `links` edges).

**Two readings.** The game lays track and poses trains from each edge's own origin and local
points (exact). The map-wide `points` are single precision: at 100 km from the origin a
coordinate is good to 8 mm, so a segment of a few millimetres has no direction. The first
survey on the main PC read those: its 83° at Kazhakuttam, 47° at Thiruvananthapuram North, 31° at
Kollam, 21° at Walayar–Ettimadai U4/U5 (the place of the user's screenshot by the main PC's
reckoning), 18° on the Kottayam line and the rest of its list on the old coast are segments of
1 to 26 mm beside a node, and are not in the track: read exactly, the railway without the further
lines had **no** turn over 1° on a running line or platform road, and nothing over 1.26° anywhere.
The real corners were all on the new lines (the next section); the nearest to the screenshot's
place is where line B rejoins before Ettimadai, 1.1 km on (55°). `--float32` gives the first
survey's reading.

## What was there (the railway with the further lines, exact reading)

| | over 1° | over 3° | over 5° | over 10° |
|---|---:|---:|---:|---:|
| running lines, platform roads: before | 108 | 34 | 20 | 12 |
| after | **0** | 0 | 0 | 0 |
| turnouts, crossovers, ladders, leads: before | 43 | 3 | 0 | 0 |
| after | 8 | 0 | 0 | 0 |
| yard and depot roads: before | 113 | 10 | 1 | 0 |
| after | 94 | 2 | 0 | 0 |

Single-precision reading (the first survey's way; the main PC counted 96 / 53 / 18 over 3 / 5 /
10° on running lines and platform roads and 54 more elsewhere, pairing joints its own way):
before, running 280 / 74 / 42 / 20, turnouts 91 / 9 / 5 / 2, yards 199 / 28 / 9 / 7 over 1 / 3 /
5 / 10°; after, running 28 / 0 / 0 / 0, turnouts 18 / 0 / 0 / 0, yards 131 / 2 / 0 / 0.

The railway without the further lines: 0 on running lines, 8 turnout and 29 yard points between
1.0° and 1.26° (Kollam's ladder, Kayamkulam's and Thiruvananthapuram's depot fans), before and
after: it is built bit for bit as it was.

### The causes (264 turns over 1° before), and what mends each

| Cause | Places | Worst | Where | The builder now |
|---|---:|---:|---|---|
| A. A split lane's own alignment was joined at the section's track spacing, not at its mapped lateral | 8 | 65° | where line B leaves at Kanjikode (3.74 m to the side), rejoins before Ettimadai (1.01 m) and leaves and rejoins between Ettimadai and Madukkarai (0.31, 0.96 m) | `_split_lane` takes the split's `diverge_lateral` / `converge_lateral` |
| B. Track laid on one axis arrived at a junction point of another line parallel to the axis it was laid on, whatever direction the other line leaves in | 8 | 20° | the Ernakulam chord's two turnouts (20°, 3°), the Kottayam leg at Ernakulam (9°), the Palakkad leg at Shoranur (15°), Punkunnam (2°), D cabin, B and A cabins, Walayar's east fan | the block's law (`_block_law`): it runs into the node itself, along the node's own line |
| C. Mapped polyline corners left in an alignment: all of a curve's turning at a vertex every 20 to 45 m | 67 | 3.1° | the first 300 m of the Palakkad leg, the Guruvayur branch, the chord's two tracks and the Kottayam line's re-laid north end; line B's ends | `_ease_alignment` when the line is merged |
| C2. The Shoranur chord's last 45 m: a 3.6 m jog onto the Palakkad axis in one 13.7 m segment (15° one way, 25° back) | 19 | 17° | A cabin | the same |
| D. Lateral profiles (the chord's west track, D cabin's leads) as straight lines between knots; a junction throat's lanes knot to knot, each piece flat at both ends | 26 | 3.9° | Shoranur chord Down line, D cabin, B and A cabins | `_profile_curve`: a spline through the knots; a throat's lane is one curve |
| E. A lead too short for its lateral: 7.2 m to the side in 39 m | 13 | 3.4° (37 m radius) | the Palakkad leg leaving Shoranur | `_toe_back`: the turnout 14 m back along the line |
| F. A crossover or link met a track whose lateral is changing as if it ran along the axis | 2 | 3.7° | D cabin's west end | a cut node keeps the track's `slope`; what joins there leaves along the track |
| G. Ernakulam Jn's mapped yard: polyline corners inside its roads | 77 | 5.8° | `ERS_DEPOT_LY_*` | `_ease_points` on a mapped yard's edges; its lead swung on to the turnout it hangs from (`_hung`) |
| G. The same yard's gates: mapped turnouts, two straight tracks parting | 7 | 3.7° | `ERS_DEPOT_LY_G0..G3` | kept as mapped (2 over 3°: 3.7° and 3.1°; the yard class allows a crossing's angle) |
| H. Old coast: depot fans and Kollam's ladder, 95 to 190 m radius | 37 | 1.26° | Kayamkulam, Thiruvananthapuram, Kollam | left: within their limits, and the old railway is not changed |

## The builder's rules now (`sim/layouts/kerala_coast.gd`)

**Mapped track is laid as curves, not corners** (`_ease_alignment`, `_ease_plan`). A further
line's alignment is the mapped track sampled every 5 m. Where the map tools did not smooth it
(near a junction, so that the line starts on the mapped turnout) the mapped polyline's corners
were still in it. A corner is a vertex that turns sharper than a 250 m radius while the track
through it over 20 m either side curves much less, or sharper than 175 m whatever is round it
(Indian broad gauge allows no running line under 175 m). Around corners the plan is smoothed
(Gaussian, sigma 15 m, half as wide again each further round, weighted by the length each vertex
stands for) until none is left; both ends stay where they are and keep the direction they leave
in (the first and last segments are swung back to it over twice the smoothing's reach, so a
join needs no easing on the other side of the node); heights and chainages are untouched. A curve that is evenly sharp is not a corner and is
kept. Vertices more than 7.5 m apart are first given vertices between them on the same straight
lines. `Kerala.ease_report` (printed by the survey) says what moved:

| Alignment | Corners | Moved up to |
|---|---:|---:|
| Palakkad line (the leg from Shoranur) | 17 | 0.94 m |
| Line B, Kanjikode–Walayar / Walayar–Ettimadai / Ettimadai–Madukkarai | 4 / 3 / 2 | 0.47 / 0.23 / 0.92 m |
| Guruvayur branch | 7 | 0.63 m |
| Shoranur chord (the jog at A cabin) | 3 | 2.18 m |
| Ernakulam chord, southbound / northbound track | 2 / 6 | 0.13 / 0.42 m |
| Kottayam line's re-laid north end | 8 | 0.39 m |

Only the further lines' own axes, the splits and the two re-laid stretches at Ernakulam go
through it; the coast, the Kottayam line and the Kozhikode line were smoothed by the map tools
and have no corner.

**Joins between axes** (`_block_law`, `_law_point`). A junction point stands on two lines: its
own axis and an `alias` on the other. A block laid on the other axis now gets, for each end that
stands on another axis, the lateral slope that makes it arrive along the node's own line (seen
from the axis it is laid on, `_slope_on`), added as a cubic over the last 160 m at most
(`EASE_JOIN`; a lead shorter than that is one cubic from end to end), and what is left between
the alias and the node (millimetres, in height too) eased in over the same length. Pieces of a
block and a cut (`_cut_edge`) follow the whole block's law. A node on a track whose lateral is
changing (a cut in a lead, a throat's knot) carries the track's `slope`; a crossover, link or
yard lead that joins there leaves along the track.

**Splits**: `diverge_lateral` / `converge_lateral` (already in the line file) are where the
split's own alignment leaves and rejoins its line; the leg from the station's fan eases to that.

**Profiles** (`_profile_curve`, `_profile_at`): a lateral profile is a cubic spline through its
knots, flat at an end where the track beyond runs at that lateral, free where another line
continues it. The mapped laterals of a section's `down_profile` and of a junction's `profile`
are first eased (each inner knot half-way to the line between its neighbours: two separately
drawn tracks wander by decimetres from knot to knot). A junction throat's lane is one such curve
through its knots to the fan (not eased: its knots are nodes).

**Leads** (`_toe_back`): a mapped junction node is where the tracks part, not where the switch
begins. Where a lead from a stem is too short for its lateral and angle, so that it would swing
out and back, the turnout stands back along the stem (never nearer than 20 m to the fan) until
the lead's sharpest radius reaches 190 m, or as far as helps. One place: Shoranur's Palakkad
junction, 14.0 m (stem 57.8 -> 43.8 m); the lead then curves at 235 m and passes the mapped split
within 0.19 m (`tests/test_rest_of_map.gd` holds it to 1.5 m).

**Short segments** (`END_GAP`): with further lines no sample of an edge stands within 0.5 m of
a node. (A segment of millimetres has no direction in single precision; the dispatcher's map,
`track_contacts.gd` and `body_v2_model.gd` read those points.) 1,090 edges of the old lines lose
one sample beside a node; nothing else of them changes.

**Without further lines nothing changes.** The law and the end gap are off when no further line
is built, the ease pass touches only further lines' data, and a lead that needs no room keeps
its stem: `TRAIN_GAME_TODAYS_RAILWAY=1` builds all 2,800 edges bit for bit as before (the R70,
R71/R72 and R101 pins hold). Its two Kottayam leads meet their line within 0.24° (Kayamkulam):
below every limit, left.

## Real sharp curves kept

No mapped curve was flattened. The sharpest running curves after (radius over 20 m): Kollam's
platform roads 5, 3, 1 (173, 183, 194 m; old coast, unchanged), Shoranur platform road 8 (187 m),
line B's first 30 m after Ettimadai (199 m: the map tool's reconstructed end), the Ernakulam
chord's northbound track (200 m), Pattikkad–Melattur on the Nilambur branch (215 m), the Shoranur
chord at A cabin (219 m), the Palakkad leg from Shoranur (221 m), the Shoranur chord's Down line
(232 m), line B after Kanjikode (250 m: the tool's reconstructed end, "tightest 251 m"). The test
holds running lines to 170 m.

## Left as it is

- **Ernakulam Jn's yard gates** (mapped turnouts at G0 and G2, 3.7° and 3.1°): two straight
  mapped tracks parting; within the yard class. The yards work re-lays this yard.
- **Shoranur chord at A cabin**: a 219 m curve where the mapped east track and the game's
  Palakkad axis do not meet in a line (the Palakkad axis there is laid along the single leg, 5 m
  to the side of the mapped Up track and 9° off the chord's east track 45 m before the junction).
  Laid as a curve now (was a 3.6 m jog); a gentler one needs A cabin's junction re-made in
  `tools/maps/shoranur_lines.py`.
- **Kottayam leads on the railway without further lines** (0.24°).
- **Gradient steps** (not in the brief, found by `--grades`): the rail profile has steps of up
  to 24.5 per mille at one point (Palliyadi–Eraniel; 20.4 Parassala–Kulitturai West; 232 over 5 per mille on today's
  railway, 266 with the further lines), all in the height data of the lines as they were. Not
  touched.

## The test

`tests/test_track_kinks.gd` (9 tests, about 20 s): no turn over its class's limit with the
further lines and without them; no running line under 170 m radius over 20 m; nothing over 3° in
the single-precision reading and no segment under 0.25 m (with the further lines); every junction
point's edges end on the node; the measure finds a made corner and a made turnout; a mapped
polyline is eased into its curve with its ends kept, and an even curve is left alone; a profile
is a curve through its knots.

## What moved

- **Today's railway: nothing** (2,800 of 2,800 edges identical).
- **With the further lines** (3,354 edges; 3,361 before): 2,173 identical, 1,090 lose a sample
  beside a node and are otherwise where they were, 89 moved or re-cut:
  - Lakkidi (below): its four roads 272 m west, the blocks either side re-cut.
  - Shoranur's Palakkad junction 14.0 m back; `SRR_PLEAD` 39.9 -> 54.1 m, `SRR_PSTEM` 57.8 -> 43.8 m.
  - Up to 4.2 m: the Ernakulam chord's northbound turnout lead (`ERS_C2LEAD`, now a 222 m curve);
    3.7 m: line B's leg out of Kanjikode (it ran to the wrong lateral); 2.5 and 2.2 m: the Shoranur
    chord's two lines at A cabin; 2.3 and 1.5 m: the Kottayam leg's lead at Ernakulam and the yard
    lead hung from it (2.3 m); about 1 m: line B's other three leg ends and B cabin's throat;
    under 0.8 m: D cabin's west end, A cabin's throat, the Guruvayur junction, the first 300 m of
    each further line.
  - Edge lengths change by under 1 m except: `KJKD_WRA_D0` -2.55 m, `SRR_SRRA_M0` and its piece
    re-cut at a curve zone 40 m on (the leg's length is the same), the Lakkidi blocks.
- **Stations**: none moved. **Junctions**: Shoranur's Palakkad turnout 14 m, as said.
- **The day's pack** re-authored (`--check` REPRODUCED): the same 445 services, departures,
  roads and booked times; a new layout signature and 18 stop positions (by up to 0.60 m).

## Lakkidi

Mapped: the two loops run from 666 m west of the station node to 248 m east of it (Palakkad
local s 19,113 to 20,027), the platforms stand at s 19,630 to 19,809, and the open level crossing
(s 20,064.6) crosses the two main lines 37 m beyond the loops' east points. The game centred
its 1,040 m roads on the station node, so their east end stood 272 m beyond the mapped points,
with the reconstructed crossovers beyond that, and the roads ran over the crossing.
`station_overrides/LDY.json`: the east fan at the mapped points (248 m), the roads still 1,040 m
(the west fan 792 m out, 126 m beyond the mapped west points), no crossover at the east end (none
is mapped; the west pair stays). The crossing is now on plain line, 37 m east of the fan
(`LDY_MNY_D0` / `U0`). `tools/maps/build_level_crossings.gd --new-lines` must be run again to
build it (rendering data; the main PC).

## To look at by eye (nothing was seen rendered here)

Plots of before (red) and after (blue) are in `.local/kinks/plots/` of the sandbox (README.txt
lists them). In the game: line B leaving Kanjikode and rejoining before Ettimadai and Madukkarai
(V016 or M124 down the ghat and back); the Shoranur chord through A cabin both ways; the Palakkad
leg out of Shoranur's east end; the Ernakulam chord's two turnouts north of Ernakulam Jn and D
cabin's west end; the Kottayam leg and the yard lead at Ernakulam Jn; the Guruvayur branch
leaving at Punkunnam; Lakkidi's east end and its level crossing; overhead wire and masts at each
of these (the track under them moved by up to 4 m).

## The first survey (main PC, before): 96 entries over 3 degrees with a radius under 180 m

Read from the single-precision map points of the installed day's railway (`--float32 --degrees=3
--radius=180` gives this reading with the tool as it is now; it pairs joints a little differently).

```
KINKS 96 on running lines and platform roads, 54 on turnout and depot roads (over 3.0 degrees at a point, radius under 180 m)
  SRRB_SRRA        20
  KZK              9
  TVC              6
  WRA_ETMD         5
  ETMD_MDKI        4
  MDKI             4
  GUV_LLEAD        4
  GUV_END          4
  GUV              3
  SRR              3
  ERSC_ERSD        3
  CRY              2
  PRND_QLN         2
  MYY              2
  PGT_KJKD         2
  MQU              2
  MNY              2
  VRLR_NJT         2
  CYN_MVLK         2
  TRVL_CNGR        2
  DAVM             2
  TVCN             2
  KJKD_WRA         2
  MVLK_KYJ         1
  VNB_NIL          1
  PNQ_AMLR         1
  AMLR_GUV         1
  KFQ_KTYM         1
  CKI_DINR         1
  KPTM             1
KINK  83.3 deg  joint  KZK_P4 -> KZK_XRU0                           at (64158, 156162)
KINK  83.3 deg  joint  KZK_P2 -> KZK_XRU0                           at (64158, 156162)
KINK  65.0 deg  point  KJKD_WRA_D0                                  at (50561, -92570)  radius 3 m
KINK  64.2 deg  joint  KJKD_WRA_D0 -> KJKD_WRA_D1_C0                at (50561, -92574)
KINK  55.4 deg  point  WRA_ETMD_D8                                  at (63348, -102276)  radius 2 m
KINK  54.2 deg  joint  WRA_ETMD_D7 -> WRA_ETMD_D8                   at (63347, -102276)
KINK  21.0 deg  joint  WRA_ETMD_U4 -> WRA_ETMD_U5                   at (62515, -101498)
KINK  20.7 deg  point  ETMD_MDKI_D4                                 at (68159, -103507)  radius 7 m
KINK  20.7 deg  joint  ETMD_MDKI_D3 -> ETMD_MDKI_D4                 at (68157, -103507)
KINK  20.2 deg  joint  ERSC_ERSD_U_M0 -> ERS_C2LEAD                 at (-724, -1614)
KINK  18.4 deg  joint  KPTM_PVRD_D1 -> KPTM_PVRD_D2                 at (14846, 12776)
KINK  16.4 deg  point  SRRB_SRRA_D0                                 at (-1533, -87615)  radius 5 m
KINK  16.3 deg  joint  TVCN_XRD0 -> TVCN_XRD1                       at (67283, 161456)
KINK  16.3 deg  point  TVCN_XRD1                                    at (67283, 161456)  radius 4 m
KINK  13.1 deg  joint  SRR_PLEAD -> SRR_SRRA_M0_C0                  at (-2309, -87525)
KINK  10.6 deg  point  SRRB_SRRA_U0                                 at (-1516, -87614)  radius 13 m
KINK  10.4 deg  point  SRRB_SRRA_D0                                 at (-1517, -87621)  radius 20 m
KINK  10.3 deg  point  SRRB_SRRA_U0                                 at (-1530, -87608)  radius 14 m
KINK   9.6 deg  point  GUV_END_D                                    at (-28061, -70326)  radius 8 m
KINK   9.5 deg  point  GUV_END_U                                    at (-28050, -70333)  radius 8 m
KINK   9.5 deg  joint  GUV_END_U -> GUV_P2                          at (-28050, -70333)
KINK   9.5 deg  joint  GUV_END_D -> GUV_P3                          at (-28061, -70326)
KINK   9.3 deg  joint  GUV_LLEAD_U -> GUV_P2                        at (-27439, -69492)
KINK   9.2 deg  point  GUV_P2                                       at (-27439, -69492)  radius 8 m
KINK   9.1 deg  joint  DAVM_PASA_M3 -> DAVM_PASA_M4                 at (95121, 178552)
KINK   8.9 deg  joint  ETMD_MDKI_D0 -> ETMD_MDKI_D1_C0              at (65824, -103453)
KINK   8.9 deg  point  DAVM_PASA_M4                                 at (95121, 178552)  radius 8 m
KINK   8.6 deg  point  SRRB_SRRA_U0                                 at (-1519, -87614)  radius 16 m
KINK   8.4 deg  point  SRRB_SRRA_D0                                 at (-1521, -87620)  radius 24 m
KINK   7.8 deg  joint  KZK_P4 -> KZK_XLU0                           at (64044, 155129)
KINK   7.8 deg  point  KZK_XLU0                                     at (64044, 155129)  radius 9 m
KINK   7.7 deg  joint  KZK_P2 -> KZK_XLU0                           at (64044, 155129)
KINK   7.7 deg  point  ETMD_MDKI_D0                                 at (65822, -103454)  radius 18 m
KINK   7.3 deg  point  CKI_DINR_U0                                  at (3317, -36674)  radius 10 m
KINK   7.3 deg  point  SRRB_SRRA_U0                                 at (-1532, -87608)  radius 20 m
KINK   7.2 deg  joint  TRVL_CNGR_U3 -> TRVL_CNGR_U4                 at (33698, 67220)
KINK   7.0 deg  point  TRVL_CNGR_U3                                 at (33698, 67220)  radius 10 m
KINK   6.8 deg  point  KZK_P1                                       at (64166, 156161)  radius 11 m
KINK   6.8 deg  joint  KZK_P1 -> KZK_XRD0                           at (64166, 156161)
KINK   6.8 deg  joint  KZK_P3 -> KZK_XRD0                           at (64166, 156161)
KINK   6.7 deg  joint  KFQ_KTYM_U1_C1 -> KFQ_KTYM_U2                at (25220, 40084)
KINK   6.7 deg  point  KZK_P3                                       at (64166, 156161)  radius 11 m
KINK   6.6 deg  joint  VRLR_NJT_U3 -> VRLR_NJT_U4                   at (123130, 195416)
KINK   6.3 deg  point  VRLR_NJT_U3                                  at (123130, 195416)  radius 12 m
KINK   6.0 deg  point  MNY_PLL_U1                                   at (23094, -90090)  radius 12 m
KINK   6.0 deg  joint  MNY_PLL_U0 -> MNY_PLL_U1                     at (23094, -90090)
KINK   5.9 deg  point  SRRB_SRRA_D0                                 at (-1514, -87621)  radius 30 m
KINK   5.3 deg  point  SRRB_SRRA_U0                                 at (-1514, -87615)  radius 27 m
KINK   5.3 deg  joint  AMLR_GUV_M14 -> GUV_LLEAD_D                  at (-27332, -69323)
KINK   5.2 deg  point  GUV_LLEAD_D                                  at (-27332, -69323)  radius 14 m
KINK   5.1 deg  point  GUV_LLEAD_U                                  at (-27332, -69323)  radius 14 m
KINK   5.1 deg  point  SRRB_SRRA_U0                                 at (-1521, -87613)  radius 28 m
KINK   5.1 deg  point  TVC_XLD0                                     at (72151, 163177)  radius 15 m
KINK   5.0 deg  point  SRRB_SRRA_D0                                 at (-1524, -87619)  radius 35 m
KINK   4.9 deg  joint  TVC_P2 -> TVC_XLU0                           at (72175, 163187)
KINK   4.9 deg  joint  TVC_XLD0 -> TVC_XLD1                         at (72151, 163177)
KINK   4.8 deg  joint  PGT_KJKD_U8 -> PGT_KJKD_U9                   at (46219, -92808)
KINK   4.7 deg  point  PGT_KJKD_U8                                  at (46218, -92808)  radius 15 m
KINK   4.7 deg  joint  MYY_PVU_U0 -> MYY_PVU_U1                     at (39908, 125731)
KINK   4.7 deg  point  TVC_P2                                       at (72175, 163187)  radius 16 m
KINK   4.6 deg  point  MYY_PVU_U0                                   at (39908, 125731)  radius 16 m
KINK   4.5 deg  joint  MDKI_PTJ_U0 -> MDKI_PTJ_U1                   at (71884, -104218)
KINK   4.4 deg  point  CRY_PGZ_U3                                   at (56199, 146451)  radius 17 m
KINK   4.4 deg  joint  CRY_PGZ_U2_C1 -> CRY_PGZ_U3                  at (56199, 146451)
KINK   4.3 deg  point  MDKI_PTJ_U1                                  at (71884, -104218)  radius 17 m
KINK   4.1 deg  point  SRRB_SRRA_D0                                 at (-1531, -87616)  radius 29 m
KINK   4.0 deg  point  SRRB_SRRA_D0                                 at (-1732, -87535)  radius 37 m
KINK   3.9 deg  point  GUV_P3                                       at (-27450, -69484)  radius 18 m
KINK   3.9 deg  point  GUV_P1                                       at (-27450, -69484)  radius 19 m
KINK   3.8 deg  joint  TVC_P1 -> TVC_XLD0                           at (72176, 163183)
KINK   3.8 deg  joint  GUV_LLEAD_D -> GUV_P1                        at (-27450, -69484)
KINK   3.7 deg  point  TVC_P1                                       at (72176, 163183)  radius 20 m
KINK   3.7 deg  point  PRND_QLN_D2                                  at (36576, 114802)  radius 20 m
KINK   3.6 deg  point  MQU_XRU1                                     at (59860, 149784)  radius 21 m
KINK   3.6 deg  joint  MVLK_KYJ_U3 -> MVLK_KYJ_U4                   at (25590, 83863)
KINK   3.6 deg  point  SRR_PLEAD                                    at (-2313, -87526)  radius 41 m
KINK   3.5 deg  point  CYN_MVLK_U3_C1                               at (29250, 78433)  radius 21 m
KINK   3.5 deg  joint  MQU_XRU0 -> MQU_XRU1                         at (59860, 149784)
KINK   3.5 deg  point  SRRB_SRRA_D0                                 at (-1509, -87620)  radius 38 m
KINK   3.4 deg  joint  PRND_QLN_D1 -> PRND_QLN_D2                   at (36576, 114802)
KINK   3.3 deg  point  SRRB_SRRA_U0                                 at (-1535, -87608)  radius 43 m
KINK   3.3 deg  point  VNB_NIL_M6                                   at (-5033, -142394)  radius 22 m
KINK   3.3 deg  point  SRRB_SRRA_U0                                 at (-1528, -87609)  radius 44 m
KINK   3.3 deg  point  SRR_PLEAD                                    at (-2347, -87526)  radius 44 m
KINK   3.3 deg  point  SRRB_SRRA_D0                                 at (-1571, -87609)  radius 45 m
KINK   3.2 deg  point  MDKI_PTJ_D4                                  at (72746, -106638)  radius 23 m
KINK   3.2 deg  joint  MDKI_PTJ_D3 -> MDKI_PTJ_D4                   at (72746, -106638)
KINK   3.2 deg  joint  CYN_MVLK_U3_C1 -> CYN_MVLK_U4                at (29250, 78433)
KINK   3.2 deg  point  SRRB_SRRA_U0                                 at (-1509, -87614)  radius 46 m
KINK   3.1 deg  point  ERSC_ERSD_U_M0                               at (-696, -1572)  radius 46 m
KINK   3.1 deg  point  WRA_ETMD_U3                                  at (61801, -100842)  radius 24 m
KINK   3.1 deg  point  SRRB_SRRA_D0                                 at (-1973, -87187)  radius 47 m
KINK   3.1 deg  point  PNQ_AMLR_M0_C0                               at (-9774, -63596)  radius 46 m
KINK   3.1 deg  joint  ERSC_ERSD_D_M0 -> ERS_C1LEAD                 at (-774, -1807)
KINK   3.0 deg  joint  WRA_ETMD_U3 -> WRA_ETMD_U4                   at (61801, -100842)
KINK   3.0 deg  point  SRRB_SRRA_D0                                 at (-1536, -87615)  radius 51 m
```

### Every entry accounted for

"Real" entries are in the exact geometry too (over 1 degree before); the cause letters are those
of the table above (C2/D: the Shoranur chord's jog and its profile). "Not in the track": the exact
turn there was under 1 degree before and is now; the length given is the shortest segment at the
place before. With no sample within 0.5 m of a node any more, none of them reads over 3 degrees in
single precision either.

| First survey | Kind | Edge | At | Verdict |
|---:|---|---|---|---|
| 83.3 | joint | `KZK_P4 -> KZK_XRU0` | (64158, 156162) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 83.3 | joint | `KZK_P2 -> KZK_XRU0` | (64158, 156162) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 65.0 | point | `KJKD_WRA_D0` | (50561, -92570) | real: cause A; now under 1° |
| 64.2 | joint | `KJKD_WRA_D0 -> KJKD_WRA_D1_C0` | (50561, -92574) | real: cause A; now under 1° |
| 55.4 | point | `WRA_ETMD_D8` | (63348, -102276) | real: cause A; now under 1° |
| 54.2 | joint | `WRA_ETMD_D7 -> WRA_ETMD_D8` | (63347, -102276) | real: cause A; now under 1° |
| 21.0 | joint | `WRA_ETMD_U4 -> WRA_ETMD_U5` | (62515, -101498) | not in the track: a 7 mm segment beside the node read in single precision; exact under 1° before and after |
| 20.7 | point | `ETMD_MDKI_D4` | (68159, -103507) | real: cause A; now under 1° |
| 20.7 | joint | `ETMD_MDKI_D3 -> ETMD_MDKI_D4` | (68157, -103507) | real: cause A; now under 1° |
| 20.2 | joint | `ERSC_ERSD_U_M0 -> ERS_C2LEAD` | (-724, -1614) | real: cause B; now under 1° |
| 18.4 | joint | `KPTM_PVRD_D1 -> KPTM_PVRD_D2` | (14846, 12776) | not in the track: a 2 mm segment beside the node read in single precision; exact under 1° before and after |
| 16.4 | point | `SRRB_SRRA_D0` | (-1533, -87615) | real: cause C2/D; now under 1° |
| 16.3 | joint | `TVCN_XRD0 -> TVCN_XRD1` | (67283, 161456) | not in the track: a 10 mm segment beside the node read in single precision; exact under 1° before and after |
| 16.3 | point | `TVCN_XRD1` | (67283, 161456) | not in the track: a 10 mm segment beside the node read in single precision; exact under 1° before and after |
| 13.1 | joint | `SRR_PLEAD -> SRR_SRRA_M0_C0` | (-2309, -87525) | real: cause B; now under 1° |
| 10.6 | point | `SRRB_SRRA_U0` | (-1516, -87614) | real: cause C2/D; now under 1° |
| 10.4 | point | `SRRB_SRRA_D0` | (-1517, -87621) | real: cause C2/D; now under 1° |
| 10.3 | point | `SRRB_SRRA_U0` | (-1530, -87608) | real: cause C2/D; now under 1° |
| 9.6 | point | `GUV_END_D` | (-28061, -70326) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 9.5 | point | `GUV_END_U` | (-28050, -70333) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 9.5 | joint | `GUV_END_U -> GUV_P2` | (-28050, -70333) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 9.5 | joint | `GUV_END_D -> GUV_P3` | (-28061, -70326) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 9.3 | joint | `GUV_LLEAD_U -> GUV_P2` | (-27439, -69492) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 9.2 | point | `GUV_P2` | (-27439, -69492) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 9.1 | joint | `DAVM_PASA_M3 -> DAVM_PASA_M4` | (95121, 178552) | not in the track: a 62 mm segment beside the node read in single precision; exact under 1° before and after |
| 8.9 | joint | `ETMD_MDKI_D0 -> ETMD_MDKI_D1_C0` | (65824, -103453) | real: cause A; now under 1° |
| 8.9 | point | `DAVM_PASA_M4` | (95121, 178552) | not in the track: a 62 mm segment beside the node read in single precision; exact under 1° before and after |
| 8.6 | point | `SRRB_SRRA_U0` | (-1519, -87614) | real: cause C2/D; now under 1° |
| 8.4 | point | `SRRB_SRRA_D0` | (-1521, -87620) | real: cause C2/D; now under 1° |
| 7.8 | joint | `KZK_P4 -> KZK_XLU0` | (64044, 155129) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 7.8 | point | `KZK_XLU0` | (64044, 155129) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 7.7 | joint | `KZK_P2 -> KZK_XLU0` | (64044, 155129) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 7.7 | point | `ETMD_MDKI_D0` | (65822, -103454) | real: cause A; now under 1° |
| 7.3 | point | `CKI_DINR_U0` | (3317, -36674) | not in the track: a 20 mm segment beside the node read in single precision; exact under 1° before and after |
| 7.3 | point | `SRRB_SRRA_U0` | (-1532, -87608) | real: cause C2/D; now under 1° |
| 7.2 | joint | `TRVL_CNGR_U3 -> TRVL_CNGR_U4` | (33698, 67220) | not in the track: a 26 mm segment beside the node read in single precision; exact under 1° before and after |
| 7.0 | point | `TRVL_CNGR_U3` | (33698, 67220) | not in the track: a 26 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.8 | point | `KZK_P1` | (64166, 156161) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.8 | joint | `KZK_P1 -> KZK_XRD0` | (64166, 156161) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.8 | joint | `KZK_P3 -> KZK_XRD0` | (64166, 156161) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.7 | joint | `KFQ_KTYM_U1_C1 -> KFQ_KTYM_U2` | (25220, 40084) | not in the track: a 6 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.7 | point | `KZK_P3` | (64166, 156161) | not in the track: a 5 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.6 | joint | `VRLR_NJT_U3 -> VRLR_NJT_U4` | (123130, 195416) | not in the track: a 104 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.3 | point | `VRLR_NJT_U3` | (123130, 195416) | not in the track: a 104 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.0 | point | `MNY_PLL_U1` | (23094, -90090) | not in the track: a 53 mm segment beside the node read in single precision; exact under 1° before and after |
| 6.0 | joint | `MNY_PLL_U0 -> MNY_PLL_U1` | (23094, -90090) | not in the track: a 53 mm segment beside the node read in single precision; exact under 1° before and after |
| 5.9 | point | `SRRB_SRRA_D0` | (-1514, -87621) | real: cause C2/D; now under 1° |
| 5.3 | point | `SRRB_SRRA_U0` | (-1514, -87615) | real: cause C2/D; now under 1° |
| 5.3 | joint | `AMLR_GUV_M14 -> GUV_LLEAD_D` | (-27332, -69323) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 5.2 | point | `GUV_LLEAD_D` | (-27332, -69323) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 5.1 | point | `GUV_LLEAD_U` | (-27332, -69323) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 5.1 | point | `SRRB_SRRA_U0` | (-1521, -87613) | real: cause C2/D; now under 1° |
| 5.1 | point | `TVC_XLD0` | (72151, 163177) | not in the track: a 115 mm segment beside the node read in single precision; exact under 1° before and after |
| 5.0 | point | `SRRB_SRRA_D0` | (-1524, -87619) | real: cause C2/D; now under 1° |
| 4.9 | joint | `TVC_P2 -> TVC_XLU0` | (72175, 163187) | not in the track: a 115 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.9 | joint | `TVC_XLD0 -> TVC_XLD1` | (72151, 163177) | not in the track: a 115 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.8 | joint | `PGT_KJKD_U8 -> PGT_KJKD_U9` | (46219, -92808) | not in the track: a 20 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.7 | point | `PGT_KJKD_U8` | (46218, -92808) | not in the track: a 20 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.7 | joint | `MYY_PVU_U0 -> MYY_PVU_U1` | (39908, 125731) | not in the track: a 43 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.7 | point | `TVC_P2` | (72175, 163187) | not in the track: a 115 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.6 | point | `MYY_PVU_U0` | (39908, 125731) | not in the track: a 43 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.5 | joint | `MDKI_PTJ_U0 -> MDKI_PTJ_U1` | (71884, -104218) | not in the track: a 76 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.4 | point | `CRY_PGZ_U3` | (56199, 146451) | not in the track: a 161 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.4 | joint | `CRY_PGZ_U2_C1 -> CRY_PGZ_U3` | (56199, 146451) | not in the track: a 161 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.3 | point | `MDKI_PTJ_U1` | (71884, -104218) | not in the track: a 76 mm segment beside the node read in single precision; exact under 1° before and after |
| 4.1 | point | `SRRB_SRRA_D0` | (-1531, -87616) | real: cause C2/D; now under 1° |
| 4.0 | point | `SRRB_SRRA_D0` | (-1732, -87535) | real: cause C2/D; now under 1° |
| 3.9 | point | `GUV_P3` | (-27450, -69484) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.9 | point | `GUV_P1` | (-27450, -69484) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.8 | joint | `TVC_P1 -> TVC_XLD0` | (72176, 163183) | not in the track: a 115 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.8 | joint | `GUV_LLEAD_D -> GUV_P1` | (-27450, -69484) | not in the track: a 15 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.7 | point | `TVC_P1` | (72176, 163183) | not in the track: a 115 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.7 | point | `PRND_QLN_D2` | (36576, 114802) | not in the track: a 33 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.6 | point | `MQU_XRU1` | (59860, 149784) | not in the track: a 164 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.6 | joint | `MVLK_KYJ_U3 -> MVLK_KYJ_U4` | (25590, 83863) | not in the track: a 8 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.6 | point | `SRR_PLEAD` | (-2313, -87526) | real: cause E; now under 1° |
| 3.5 | point | `CYN_MVLK_U3_C1` | (29250, 78433) | not in the track: a 30 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.5 | joint | `MQU_XRU0 -> MQU_XRU1` | (59860, 149784) | not in the track: a 164 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.5 | point | `SRRB_SRRA_D0` | (-1509, -87620) | real: cause C2/D; now under 1° |
| 3.4 | joint | `PRND_QLN_D1 -> PRND_QLN_D2` | (36576, 114802) | not in the track: a 33 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.3 | point | `SRRB_SRRA_U0` | (-1535, -87608) | real: cause C2/D; now under 1° |
| 3.3 | point | `VNB_NIL_M6` | (-5033, -142394) | not in the track: a 78 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.3 | point | `SRRB_SRRA_U0` | (-1528, -87609) | real: cause C2/D; now under 1° |
| 3.3 | point | `SRR_PLEAD` | (-2347, -87526) | real: cause E; now under 1° |
| 3.3 | point | `SRRB_SRRA_D0` | (-1571, -87609) | real: cause C2/D; now under 1° |
| 3.2 | point | `MDKI_PTJ_D4` | (72746, -106638) | not in the track: a 113 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.2 | joint | `MDKI_PTJ_D3 -> MDKI_PTJ_D4` | (72746, -106638) | not in the track: a 113 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.2 | joint | `CYN_MVLK_U3_C1 -> CYN_MVLK_U4` | (29250, 78433) | not in the track: a 30 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.2 | point | `SRRB_SRRA_U0` | (-1509, -87614) | real: cause C2/D; now under 1° |
| 3.1 | point | `ERSC_ERSD_U_M0` | (-696, -1572) | real: cause C; now under 1° |
| 3.1 | point | `WRA_ETMD_U3` | (61801, -100842) | not in the track: a 65 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.1 | point | `SRRB_SRRA_D0` | (-1973, -87187) | real: cause C2/D; now under 1° |
| 3.1 | point | `PNQ_AMLR_M0_C0` | (-9774, -63596) | real: cause C; now under 1° |
| 3.1 | joint | `ERSC_ERSD_D_M0 -> ERS_C1LEAD` | (-774, -1807) | real: cause B; now under 1° |
| 3.0 | joint | `WRA_ETMD_U3 -> WRA_ETMD_U4` | (61801, -100842) | not in the track: a 65 mm segment beside the node read in single precision; exact under 1° before and after |
| 3.0 | point | `SRRB_SRRA_D0` | (-1536, -87615) | real: cause C2/D; now under 1° |
