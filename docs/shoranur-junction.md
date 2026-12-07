# Shoranur junction (M1): the real yard, the triangle and where the game puts it

Shoranur Junction (SRR) as the OpenStreetMap extract of 1 October 2026 maps it, against SRR as the
game builds it today (`lines/kozhikode.json`, R73), and the data that makes it real behind the new
switches. Generator: `tools/maps/shoranur_lines.py` (`survey`, `nilambur`, `chord`, `check`).
The Nilambur branch itself is in `docs/nilambur-line.md`.

**Nothing here has been looked at in the game** (the main PC's list for the ends is in `docs/progress.md`, 6 December). (Positions below are measured on the built railway against the map by `tests/test_rest_of_map.gd`.) This PC cannot render: every position below is
from the map and the layout arithmetic of `sim/layouts/kerala_coast.gd`, checked by the generator's
`check` step, not by `tools/look.gd`. The main PC must look at SRR, the chord, B cabin, the
Bharathapuzha bridges and the Nilambur junction.

Positions: "from SRR" is metres along the coast axis from the SRR station node (coast s -106033.0);
lateral + is right of increasing coast chainage, so at Shoranur's east end lateral - is north and
east. World x/z are the game's (UTM 43N, origin 642000/1102000, z southwards).

## What the map shows

| Mapped node | What | From SRR | Lateral | Heading |
|---|---|---:|---:|---|
| 5026951315 | last link from the west yard onto the Nilambur branch (57373433) | -537 | -7 | |
| 5996297963 | the branch way starts at the yard's **east** end and runs past platform 1 | +425 | -13 | |
| 5996298187 | end of the platform roads: the **Thrissur leg** and the **Palakkad leg** part | +598 | -1 | 100 / 95 |
| 5996987806 | Palakkad leg becomes **single** (827738579) | +738 | -78 | 84 |
| 571782439 | **B cabin**: the single Thrissur leg meets the chord's west track and the west Bharathapuzha bridge track | **+1223** (official 1.23 km) | -1 | chord leaves at 2 |
| 3842161530 | the chord's east track meets the **east** Bharathapuzha bridge (380920567) | +1240 | -16 | |
| 5996297904 | "E": the Palakkad leg, by crossover 635768007, joins the chord/Palakkad north track 380921196 | 1.47 km east of SRR | | |

- **The Kozhikode line enters from the west**; the coast axis runs on through the platforms.
- **The Nilambur branch leaves the west end on the north side.** It is the track of platform 1 (its
  OSM way starts at the yard's east end), swings in to 5.7 m beside the Down main 400-500 m west of
  the station, then runs beside the Kozhikode line 16-20 m to the north for 2.4 km (to -2370 m) and
  turns north between -2690 and -2940 m.
- **East of the platforms** the line runs about 600 m to the split (the brief said ~650 m): the
  **Thrissur leg** (single, 628 m) curves south to B cabin; the **Palakkad leg** runs straight on east
  (single, 869 m to E). The **chord** B cabin -> E (799 m) is mapped **double**: its two tracks are
  the Thrissur-Palakkad double line (two Bharathapuzha bridges, 15 m apart, +1237..+1534 m) that
  continues east as the Palakkad double line. Research (Kerala Kaumudi 2024): the triangle legs are
  "single for more than one kilometre"; doubling is sanctioned.
- So the brief's description holds with one correction: the real chord is not a short curve beside
  two double lines but the Thrissur-Palakkad main line itself; Shoranur hangs off it on two single legs.

### The real yard (transect at the station node, mapped offsets)

| Mapped offset | Track (OSM) | Platform |
|---:|---|---|
| -60.5..-55.9 | | **PF1**, side platform, the station building north of it |
| -53.9 | Nilambur branch track (57373433) | faces PF1 |
| -48.9 | siding 514576193 | faces PF2 (island -46.7..-23.7, 23 m wide) |
| -19.7 | siding 48504974 | faces PF2 |
| -14.7 | siding 514576190 | faces PF3 (island -11.4..-2.1) |
| +0.2 | Down main 331726226 | faces PF3 |
| +6.5 | Up main 827738572 | faces PF4 (island +10.6..+19.1) |
| +23.4 | siding 635768036 | faces PF4 |
| +27.6..+50.8 | 4 yard roads, 2 sidings (goods and coaching) | |

Platform areas run -50..+212 (PF1), -170..+274 (PF2), -236..+272 (PF3), -304..+239 (PF4) from
SRR. 7 platform faces, as the research says (PF 1-3 mainly for starting and terminating trains,
4-7 long distance; one terminal building on the north side). Wikipedia's 14 tracks is about what
the transect shows (14 within 60 m).

## SRR as the game builds it today

`kozhikode.json`: 7 roads, all 1.7-30.3 m from the axis: D main -5.3, U main 0, loops +12.5 (U),
-17.8 (D), +17.8 (U), -23.1 (D), +30.3 (U); islands at 0|12.5, 17.8|30.3 and -5.3|-17.8. Throats
782.5 m each way, crossovers to 1027.5 m; four stabling fans (LD, LU, RD, RU), exits LU and RD.
Platform numbers are the road order. Compared with the map: four of the real platform roads are
north of the mains, one south; today's yard has three south of the U main and two north of D, and
no platform at the building's side.

## The real yard in the game: `station_overrides/SRR.json`

Built **only when `nilambur_line`, `palakkad_line` or `shoranur_chord` is on** (it changes today's
railway, so it must not touch the prepared day with every new switch off). Game laterals are the
mapped ones minus 5.8 m (so the mapped Down main lies on the game's Down line).

| Road | Lateral | Lane | Real PF | Mapped | Evidence |
|---:|---:|---|---|---:|---|
| 1 | -5.3 | D main | 5 | +0.2 | Down main, PF3 island north of it |
| 2 | 0.0 | U main | 6 | +6.5 | Up main, PF4 island south of it |
| 4 | -17.8 | D loop | 4 | -14.7 | PF3 island south of it |
| 6 | -23.1 | D loop | 3 | -19.7 | PF2 island north of it |
| 8 | -54.8 | D loop, faces both sides | 1 (north) and 2 (south) | -53.8 / -48.9 | two mapped roads 4.9 m apart made one game road |
| 5 | +17.8 | U loop | 7 | +23.4 | PF4 island north of it |
| 9-12 | +23.1..+39.0 | storage | - | +27.6..+42.4 | goods and coaching roads: unconnected storage with `nilambur_line` alone; with `palakkad_line` they are replaced by the mapped yard behind the east headshunt (below, `docs/yards.md`) |

- **Throat lengths.** The west throat keeps 782.5 m (the Down side has four laddered roads; the last
  pair shares the outer ladder node, so road 8's 31.7 m slew is inside its 195 m transition). A
  fifth Down road would lengthen both throats by at least 100 m. PF1 and PF2 therefore share road 8.
- **The east fan moves in to 600 m** (`yard_half_R`), where the mapped platform roads end (+598 m).
  The east ladder's innermost node is then at +337.5 m, beyond the mapped platform ends (+274 m).
  East crossovers end at +745 (D) / +845 (U) instead of +927.5 / +1027.5. This is what makes room
  for the Palakkad junction (below).
- `platform_numbers` gives each face its real number (schema addition).

## The real Shoranur end in the game (5 December: `palakkad_line`, `shoranur_chord`)

The user (4 December): "as close to real life as we can do". The game now holds the mapped
arrangement: the **Thrissur-Palakkad main line is double all the way** (over both
Bharathapuzha bridges and the chord), and **Shoranur hangs off it on two single legs**. The
coast axis still runs through the Shoranur platforms (Kozhikode side) and on along the Thrissur
leg, so with every switch off nothing changes (bit-identical; A/B and the second-line/north-line
signatures). The real east end is built whenever `palakkad_line` is on (the chord needs it);
with `nilambur_line` alone the east end is as before (double, fans RD/RU).

| Place (OSM node/way) | Mapped | Game | Off by |
|---|---|---|---:|
| East split: the Palakkad leg leaves the Thrissur leg (5996298187) | +597.8 m from SRR | `SRR_PJ` +597.8 (the Palakkad junction's joint, on the single line) | 0.7 m (the coast axis is 0.7 m from the node) |
| Thrissur leg, split to B cabin (635768015, 635768027) | 628 m, single | coast single section `SRR_SRRB_M*` 625.5 m | track within 2.8 m |
| Palakkad leg, split to E (1180723011, 827738579, crossover 635768007) | 869 m, single | lead `SRR_PLEAD` + single section `SRR_SRRA_M*` 869.2 m | track within 1.1 m |
| B cabin junction (571782439): the leg meets the west bridge track (Up) and the chord's west track | +1223.3 m (official 1.23 km) | `SRRB_LM` +1223.3 | 0.74 m |
| B cabin crossover, west to east track (380928876) | +1550 .. +1718 | `SRRB_XOVER_L0` | 0.07 / 0.05 m at its ends |
| East Bharathapuzha bridge track (380920567) | 15-16 m east of the west track | B cabin's Down throat knots | within 1.5 m |
| A cabin junction E (5996297904): the leg lands on the north track (Down) | palakkad s 828.4 (869 m from the split) | `SRRA_LM` | 0.02 m |
| A cabin crossover, south to north track (514576194) | E+51 .. E+118 | `SRRA_XOVER_L0` | 0.05 / 0.03 m |
| The chord: double, B cabin to E (west track 827738577/827738576/380921196; east 827738575/827738574/380920566) | 799 m (west track) | `SRRB_SRRA_D*` 799.3 m, `SRRB_SRRA_U*` 783.5 m | within 3.6 m |

**How it is built** (docs/rest-of-map.md, "Plain-line junctions"):
- **Shoranur's east end is single** (`station_overrides/SRR.json` `switch_fields.palakkad_line`):
  the east fan 440 m out, the single line's node `SRR_RM` 100 m beyond (`single_lead_R`), and the
  Palakkad junction (`lines/palakkad.json` `junctions[0]`, lane `M`) with its joint at the split.
  The Palakkad axis starts on the mapped leg 40 m beyond the split and runs single to A cabin as
  one block, its lateral eased onto the north track by the builder's smoothstep (the axis was
  generated so that track = mapped leg).
- **B cabin and A cabin are plain-line junctions** (`cabins` in `lines/palakkad.json`): the leg
  ends at the junction point on the mapped node; each lane follows its mapped knots to the
  cabin's roads; the one mapped crossover; nothing else (no station crossovers). A line running
  on through the junction (`kind: "through"`, the chord) continues the lanes: at B the chord's
  Down line (west track) continues the coast's Up line, its Up line (east track) the coast's Down
  line over the east bridge; at A both lanes run on as the Palakkad line's.
- **Through trains**: Thrissur-Palakkad trains run B cabin, the chord and A cabin on double track
  and never touch Shoranur station or the legs (tested: route and a run). Trains into Shoranur
  from either end use the legs (tested both ways; the reversing logic is rest/shoranur's).
- The cabins' **roads** (a game cabin needs room for a train to wait: 2 x 520 m) are the running
  lines just beyond the crossover: B cabin +1798..+2838 m from SRR (Vallathol Nagar's throat
  starts at +3317), A cabin 142..1182 m beyond E. Their station points (`s`) are the middle of
  those roads, not the junction; the junction node holds the real position.
- **Stabling**: no fan can hang off a single leg: with the Palakkad line Shoranur keeps the two
  west fans (LD, set back 1510 m with the branch; LU), both with exit signals (`depots.exits`).

### The yard roads and the east headshunt (5 December, `next/yards`; `yards/SRR.json`, `docs/yards.md`)

With `palakkad_line` the three mapped yard roads south of the Up main (373560594, 514576191,
514576201; 540, 435 and 442 m in the game) are stabling roads `SRR_DEPOT_SY_ROAD_1..3`, entered
from the east through the mapped east headshunt 827738580 beside the Thrissur leg
(`SRR_DEPOT_SY_NECK`, 724 m, on the mapped track from +700 m to its end at +1,206 m). Both
turnouts stand on the Up side's lead between its fan and the single line, so the shunting move
(`sim/shunt.gd`: platform, headshunt, reverse, yard road; and the opposite) never touches the
single legs. Trains that end at Shoranur from the Kozhikode side are put on PF7 (then PF6) and
go into the yard (they ran empty to Thrissur's depot before: no stabling road lay ahead of
them); trains for the Kozhikode side and Nilambur start out of it. The storage roads 9-12 are
not built then. Details, measurements and what still departs: `docs/yards.md`.

### Laid without corners (6 December, `docs/track-kinks.md`)

- The Palakkad leg's turnout stands 14.0 m before the mapped east split (`SRR_PJ`, stem 43.8 m
  for the file's 57.8): the mapped node is where the legs part; the lead (54 m) is a turnout
  curve of 235 m radius that passes the mapped split within 0.2 m. Before, the lead swung 7.2 m to
  the side in 39 m and back (a 37 m radius) and met the leg at 15 degrees.
- The first 300 m of the leg were the mapped polyline (a corner of 2 to 3.7 degrees every 20 m);
  eased into the curve (17 corners, moved by up to 0.94 m).
- The chord: its Down line follows the mapped west track as a spline through the profile's
  knots (they wandered by up to 0.8 m from knot to knot; eased); both lines run into B and A
  cabins' junction points along the lines they continue. At A cabin the alignment's last 45 m
  were a 3.6 m jog onto the Palakkad axis (15 degrees one way, 25 back); now a curve of 219 m
  radius (the alignment moved by up to 2.2 m there).
- B and A cabins' throat lanes are curves through their knots; the crossovers leave along them.

### The ends as mapped (6 December, `next/yards`; `tools/maps/shoranur_ends.py`, `tests/test_shoranur_ends.gd`)

The research (`docs/shoranur-junction-research.md`) found two things wrong: the Nilambur branch hung
off the Kozhikode Down main 1.1 km out, and every road met at one point at the east end. Both
are re-laid from the map (the 1 October extract; every way and node the research names was read
again, and the differences are listed under "Against the research").

**West: the branch is the platform 1 road's own track.** `SRR_NS`, `SRR_NLEAD`, `SRR_NJ` and
`SRR_NSTEM` are gone.

| Game | What | Where (m from SRR, lateral) | Length | Mapped |
|---|---|---|---:|---|
| `SRR_NB` | platform 1 road's west end, a turnout of its own: the branch straight on, the ladder's link the other road | -325, -54.8 | | the PF1 road is the branch (57373433); the link to the Kozhikode side is 1316519430 (at -291) |
| `SRR_BLEAD`, `SRR_BLEAD_W` | the branch's own track to the Nilambur line's first point (`SRR_BS`, -1,225.5) | north of the Down side's ladder to -890, then on the mapped track | 653.2 + 243.1 = **896.3 m** | 57373433; within 0.1 m of the (40 m smoothed) mapped track from -890, 1.5 m of its vertices |
| `SRR_LADDER_LD8` | the ladder's link from `SRR_LD1` to `SRR_NB` (trains of the Kozhikode line reach platform 1 road) | -520 .. -325 | 199.7 m | 1316519430 |
| `SRR_BLINK` | from the Down main (`SRR_BJ`, 12.5 m beyond the Down side's fan) onto the branch (`SRR_BK`) | -795 .. -980 | 184.7 m | 635768024 (-457 .. -537, 81 m) |
| the Nilambur line | its first 430 m re-laid on the mapped branch (they eased out from the old junction, up to 6.6 m off) | -1,225 .. -1,655 | | 57373433 |

- The branch runs 12 to 15 m north of the Kozhikode Down line and touches no Kozhikode running
  line: a train between platform 1 road and Nilambur sets no points of the west throat (tested).
- The Down side's roads (1, 4, 6) reach the branch by `SRR_BLINK`, crossing only the Down main's
  throat, as on the map. The Up side's (2, 5) do not.
- The road is 35 km/h, the branch's own track 65 (the mapped `maxspeed`), the two links 25 and 30.
- With `nilambur_line` alone the east end is as before (road 8 on the ladder there).

**East: each leg is fed from its own side** (with `palakkad_line`).

| Game | What | Where | Mapped |
|---|---|---|---|
| `SRR_PSTEM_W`, `_M`, `SRR_PSTEM`, `SRR_RLEAD_D` | the Down side's lead: from its fan (+440, -5.3) onto the mapped Down main's line by +584 and straight on as the Thrissur leg | 80 km/h | 331726226, 635768015 |
| `SRR_PJ`, `SRR_PLEAD`, `SRR_PLINK` | the Palakkad leg's turnout in the Down side's lead (+583.8; the mapped split is at +597.8, `docs/track-kinks.md`), its lead and the leg to the feed's junction | 54.1 + 131.7 m | 1180723011 |
| `SRR_RLEAD_U_F`, `_X`, `_W`, `SRR_RLEAD_U` | the Up side's lead: 5.3 m south of the Down side's to +599, then onto the Thrissur leg | 50 km/h | 827738572, 827738581, 827738582 |
| `SRR_RM` | where the Up side meets the Thrissur leg: the leg is single from here | **+688** (was +540), 2.8 m from node 5996987799 | 5996987799 at +688 |
| `SRR_FB`, `SRR_FLEAD_8` | platform 1 road's east end (+212) and its lead to the feed | 234.6 m, 40 km/h | 57373433, 635768011 |
| `SRR_FLEAD_6` | road 6 runs on to the feed beside the ladder | 263.5 m, 40 km/h | 48504974 |
| `SRR_FN`, `SRR_FEED_W`, `SRR_FEED`, `SRR_FEED_E` | the north feed: from +440 beside the Down side's lead, then beside the Palakkad leg and into it | 120.6 + 76.6 + 130.2 m, 60 km/h; within 0.6 m of the mapped track from +580 | 1316519429, 1316519436 |
| `SRR_PN` | where the feed meets the Palakkad leg: the leg is single from here | **+738** (131.8 m along the Palakkad axis; was +598), 0.8 m from node 5996987806 | 5996987806 |
| `SRR_XOVER_R0` | crossover Up side (+470) to Down side (+570): the Up side reaches the Palakkad leg | 100 m, 30 km/h | 635768018 (+507 .. +585) |
| `SRR_XOVER_R1` | crossover Down side (+460) to the feed (+560) | 100 m, 30 km/h | 635768016 (+479 .. +575) |
| `SRR_DEPOT_SY_NJ` | the headshunt's turnout on the Up side's lead | **+599** (was +470), 1.3 m from node 571782457 | 571782457 |

Which roads reach which leg (tested, both ways):

| Road (face) | Thrissur leg | Palakkad leg | Nilambur branch |
|---|---|---|---|
| 8 (PF 1, 2) | no | the feed | its own track |
| 6 (PF 3) | by the ladder and the Down side's lead | the feed | `SRR_BLINK` |
| 4 (PF 4), 1 (PF 5, the Down main) | the Down side's lead | the split, or `SRR_XOVER_R1` and the feed | `SRR_BLINK` |
| 2 (PF 6, the Up main), 5 (PF 7) | the Up side's lead | `SRR_XOVER_R0` and the split | no |

- A Thrissur-leg move from the Up side and a Palakkad-leg move from the north roads share no
  track and no turnout; so do the Up side to Thrissur with the Down main to Palakkad. The only
  track both legs share is the Down side's lead as far as the split, as on the map.
- Single track begins where it does on the map: the Thrissur leg 535 m (mapped 537), the
  Palakkad leg 697 m from the feed's junction (mapped 697). Before, both began at +598.
- The Palakkad leg's home signal stands 53 m outside the feed's turnout (a cut edge's signals now
  stay with the piece that keeps its id).

**In play** (native core, `tests/test_shoranur_ends.gd`): a Nilambur train leaves platform 1
road while a Kozhikode train leaves platform 4 through the west throat, both running at once; a
Nilambur arrival runs in while a Kozhikode train arrives on the Down line; the Up main leaves
for Thrissur while platform 1 road leaves for Palakkad, and while the Down main leaves for
Palakkad; a train arrives off the Thrissur leg while platform 1 road leaves for Palakkad.

**Which platforms Nilambur trains can use.** On the map: platform 1 and platform 2's north face
without touching the Kozhikode line (the branch and its loop 514576193); platform 2's south
face and both faces of platform 3 by the link off the Down main (635768024, across the Down
main's throat only); platform 4's north face (the Up main) by crossover 635768035 and that link;
not platform 4's south face. From the Thrissur leg a Nilambur train can only use platform 2's
south face or platform 3. The day books Nilambur trains on road 8 where they can use it
(`OWN_ROADS` in `tools/timetables/kerala_overtakes.gd`), else on the Down side.

**Builder** (`sim/layouts/kerala_coast.gd`, all general): `road_ends_L` / `road_ends_R` in a
station's fields (road -> `{node, s, link?, clearance?, signal?, platform?}`: a platform road that
ends on a turnout of its own, with the starter's and the platform's distance from that end;
`sim/berth_clearance.gd` `platform_span` reads the edge's `platform_ends`); `lead_profiles` and
`lead_kmh` (the leads of a single end follow lateral profiles); a junction `anchor: "lead"` (the
turnout is cut into a lane's lead of a single end); `anchor: "road"` with `node` (a line's lead
ends on a named node); `links` may also place a node (`place`, with an `alias` on another axis),
lay an edge on a `profile` (ends `free` where another line continues it; `class: "running"`),
and say which road is which at a turnout (`switch`); `_cut_edge` keeps an edge's signals with
the piece that keeps its id.

**Against the research.** Agreed: every way, node and connection it names; the branch as a
separate track; the Up main's own junction with the Thrissur leg at +688; the north feed's with
the Palakkad leg at +738; the two east crossovers; the link 635768024. Different or added:
- The branch is 5 to 6 m from the Down line at -500 .. -540, 8 to 10 m at -625 .. -700 and 12 to
  15.5 m from -750 to -2,400 (the research: 11-14 m from -540).
- Platform 2's south road (48504974) is not only on the Palakkad feed: 1316519433 (+301 to +398)
  links it to platform 3's north road and so to the Down main and the Thrissur leg.
- The Up main also reaches the branch link (crossover 635768035, -354 to -451, then 635768024);
  platform 4's south road (635768033, joins at -414) does not.
- Platform 1 road reaches the Kozhikode line both ways by 1316519430 and the west crossovers,
  which the game's ladder link stands for.
- The research's extract is 6 October, this one 1 October; nothing named differs between them.

### Still departs from the map (with every switch on)

| What | Map | Game | By | Why |
|---|---|---|---:|---|
| Shoranur east throat | the mains are straight; the Up main is 6.3 m south of the Down main | the three leads (feed, Down side, Up side) slew 5.3 m south between +440 and +584, because the station's roads stand 5.8 m north of the mapped ones | up to 5.8 m west of +584 | the station's roads were placed so (R73, `station_overrides/SRR.json`) |
| East crossovers | 635768018 +507 .. +585, 635768016 +479 .. +575 | +470 .. +570, +460 .. +560 | 15 to 37 m west; 100 m long for 79 and 97 | the builder's crossover length; clear of the Palakkad turnout |
| The branch's own track between platform 1 road and -890 m | swings in to 5.7 m beside the Down main by -500 | runs north of the Down side's ladder (7.6 m clear), up to 30 m north of the mapped track | up to 30 m | the game's west throat is 330 m longer than the real one (the roads hold a 520 m train) |
| Link from the Down main to the branch | 635768024, -457 .. -537, 81 m | `SRR_BLINK`, -795 .. -980, 185 m | 340 m west | it leaves beyond the game's fan |
| Up main to the branch | by crossover 635768035 and the link | not built | | the game's two west crossovers are the builder's pair |
| Platform 1 road and platform 2's north road | two roads, the second a loop on the branch | one road with both faces (road 8) | | as before: a fifth Down-side road lengthens both throats |
| Platform 1 road to the Thrissur leg | no way | none | | (as mapped) |
| Inner east platform road 6 | platform ends +274 m | ladder from +177.5 m (fan +440) | 97 m | the east fan must stand before the split |
| B cabin roads, Down lateral | east track -5.5..-11 m beyond the crossover | -8.54 (median) | up to 3.1 m | a cabin road has one lateral |
| Coast Down line south of B cabin to Vallathol Nagar | -8..-10 m | -5.3 (kozhikode.json, R73) | 3-5 m | the coast's own spacing, not changed here |
| Chord Up line near A cabin | south track 5.9 m from the north track at E | ends on the palakkad axis (5.2 m) | up to 3.6 m | the chord ends exactly on the Palakkad line's Up line |
| Stabling | coaching/goods yard roads south of the mains, the west yard and its headshunt, the north side's sidings | three of the yard roads behind the east headshunt (`docs/yards.md`, about half their mapped length, west ends not connected); reconstructed 4-road fans LD (1510 m out with the branch) and LU for trains from and for Thrissur and Palakkad; RD/RU only with the branch alone | (see `docs/yards.md`) | the east headshunt serves the Up side only, as mapped; the fans face the trains that face away from it |
| A/B cabin station points | the cabin is the junction | the middle of the roads, 1095 m (B) / 662 m (A) beyond the junction | (label only) | dispatcher arithmetic works on a station's point and half-length |

Superseded by this (4 December): B cabin 831 m south of the river, the single chord, the Palakkad
link from the east fan with a 300 m arc, the double Palakkad start, the dropped RD fan with the chord.

## Nilambur

`lines/nilambur.json`: the branch is the platform 1 road's own track ("The ends as mapped"
above): junction `anchor: "road"`, `node: "SRR_NB"`, its lead on a profile along the coast axis
to the line's first point 1,225 m west of the station, on the mapped branch. (Until 6 December:
a Kottayam-style single junction on the Kozhikode Down line beyond the west crossovers.) The LD
stabling fan stands beyond where the branch turns north (`depot_setback` 1510 m, computed so no
fan track comes within 10 m of the branch): a reconstruction, kept (the real stabling is in the
yard, see above).

## Sources

- Map data © OpenStreetMap contributors, ODbL 1.0 (Geofabrik Southern Zone, 1 October 2026, MD5
  ee478a7d5581b887625f8fc792c23fd4). Terrain NASA/USGS SRTM GL1 (public domain).
- The user's route research (`kozhikode-extension.md` 1.4, `station-layouts.md` 1) and
  `C:/w/shared/research/stations.md` (section D): official 1.23 km for SRRB, single triangle legs,
  platform use, SRRA's existence.
