# Punkunnam (Guruvayur branch) junction and Guruvayur: the mapped layout against the game's (6 December 2026)

The question after Kayamkulam (`docs/kayamkulam-junction.md`): is the Guruvayur branch's junction
at Punkunnam, just north of Thrissur, laid like the real one, and is Guruvayur? Research only;
nothing was changed at the junction or at Guruvayur. Thrissur has since been re-laid (below).

**Short answer.** The junction is **right**: the real branch is a single line that leaves the
west (Up) main line at one turnout, with one crossover to the east (Down) main just south of it,
and the game builds exactly that, at the mapped places to within 3 m except one crossover end
(32 m). Guruvayur is **simplified but laid the same way** (single line into three roads, a
run-round road, a dead-end road beside the island platform, buffer stops); its roads are
longer than the real ones. Thrissur's own roads, which Guruvayur trains use, did **not** follow
the map; they were re-laid on it the same day on `next/thrissur` (below, "Thrissur").

**Source.** OpenStreetMap only: the Geofabrik Southern Zone extract of 6 October 2026
(`.local/kerala-route/southern-zone-261006.osm.pbf`, © OpenStreetMap contributors, ODbL),
not checked against imagery or a railway diagram. `.local/kerala-route/rails.json` stops at
10.05 N, so the railway ways around Thrissur (10.44-10.66 N) were read from the pbf with a
small reader (`.local/junctions/pbf_rails.mjs`; this PC has no 64-bit Python 3.12 for
pyosmium). Its output matches `rails.json` exactly (0.000 m on 240 ways at Ernakulam). The game's
track is the shipped day's (`Times.load_state(...states[0]).world`, headless,
`.local/junctions/probe.gd`). Where the turnout is concerned this agrees with what
`tools/maps/guruvayur_line.py` and `docs/guruvayur-line.md` recorded from the 1 October extract
(same OSM node and way ids).

Frame below: the game's coast chainage (negative northwards) and lateral (positive west, the
game's Up line at 0). "North of Punkunnam" is metres north of Punkunnam's station node
(OSM 5243679372, chainage -75,313).

![Mapped tracks at Punkunnam](punkunnam-junction-mapped.png)

Along the line left to right, south to north; sideways stretched four times; west is up. Thick
green: mapped running lines. Orange: the mapped crossover. Yellow dots: mapped switches. Thin
red: the game's tracks, with white squares at its nodes. The red roads up-left are Thrissur's
reconstructed stabling roads (not mapped). Ticks: metres north of Punkunnam's station node.

## What is mapped

- **From Thrissur to beyond the junction, two main tracks and nothing else**: no loop or siding
  at Punkunnam (a halt with two tracks), no crossover between Thrissur's north end (2.0 km south
  of Punkunnam) and the junction. The east (Down) track is 9.4-10.3 m from the west (Up) track
  around the junction, closing to about 5 m at Thrissur.
- **The turnout** (node 6031155665) is on the **west (Up) track**, 642 m north of Punkunnam's
  node (chainage -75,955). The branch (way 561523469, `usage=branch`, `passenger_lines=1`,
  electrified) leaves **west at once** and is **single** from the turnout on; no second track,
  no crossing loop anywhere to Guruvayur (Amala Nagar is a one-track halt).
- **One crossover** (way 640191736, 137 m): from the Up track 22 m south of the turnout
  (-75,933) to the Down track at -75,796. With it a train off the branch runs south on the Down
  line; a train from Thrissur reaches the branch by staying on the Up line.
- Checked by a search through the mapped track without reversing (`.local/junctions/reach.mjs`):
  Thrissur Up line northbound -> branch; branch -> Down line southbound (and, against the normal
  direction, the Up line southbound).

## What the game builds

| | Mapped | Game | Off by |
|---|---|---|---:|
| Turnout on the Up line | node 6031155665, -75,955 | `PNQ_GJ` -75,955.4 | 0 m |
| Lead from the turnout | the mapped curve | `PNQ_GLEAD` 100 m, 60 km/h | within 0.6 m |
| Branch | single, way 561523469 | `PNQ_GS` -> `PNQ_AMLR_*`, single, 80 then 90 km/h | within 2.2 m |
| Crossover, Up end | -75,933 (22 m south) | `PNQ_GX0` -75,930.4 (25 m) | 2.7 m |
| Crossover, Down end | -75,796 | `PNQ_GX1` -75,828.2 | **32 m** north |
| Up line turnout to crossover | worked both ways (as needed) | `MGK_PNQ_U6`, 25 m, both ways | |
| Down track | 9.4-10.3 m east of Up | 5.3 m east (`MGK_PNQ_D5` 4.5 m off on average) | about 5 m |
| Punkunnam | two tracks, halt | `PNQ_P1/P2`, two roads, no crossovers | |

The 32 m is deliberate (`guruvayur_line.py`): the crossover's Down end is kept 15 m clear of
Punkunnam's 1 km game roads. The same moves are possible in the game (`reach.mjs` on the game's
track, honouring each edge's direction): Up line northbound -> branch; branch -> Punkunnam's
Down road and every Thrissur road.

## What it costs in play

Nothing that the real junction does not cost:

- A train **to Guruvayur** leaves the Up line at a facing turnout and touches nothing else.
- A train **from Guruvayur** comes onto the Up line, runs 25 m on it and crosses to the Down
  line: while it does, it stands in front of northbound Up trains (at the turnout) and of
  southbound Down trains (at the crossover's Down end). That is the real move.
- The branch is one block section of 20 km with no crossing loop, as mapped: one train at a
  time. The bottleneck found in trials is Thrissur, not the junction
  (`docs/guruvayur-line.md`, "How Guruvayur trains work").
- Speeds: the game gives the lead 60 km/h, the crossover 30 km/h and the branch an 80 km/h
  curve limit near the junction; the map carries no speeds, so these are not checked.

## If it is rebuilt

Nothing at the junction needs rebuilding. Two small corrections would bring it onto the map:

- The crossover's Down end 32 m south, to the mapped place: Punkunnam's game roads would have to
  end at least 15 m further south (they are 1 km long; the real halt is shorter).
- The Down track at its mapped spacing (about 10 m from the Up track here). This is a coast-line
  alignment matter, not the junction's.

## Guruvayur, the terminus

![Mapped tracks at Guruvayur](guruvayur-terminus-mapped.png)

Along the line left to right, towards the buffer stops (north-west); sideways stretched ten
times; the island platform's side is up. Blue: sidings. Grey outline: the island platform.
Ticks: metres from Guruvayur's station node (OSM 4760378950).

**Mapped:** the single running line (way 1214493080) ends at a buffer stop 891 m beyond the
station node. Beside it:

- **Road 2**, 13 m to the north-east (siding 374730609), the island platform's other face: a
  dead-end road entered from the south only, through a turnout on the running line at -168 m
  (640807374). It has a 185 m stub behind that turnout (buffer at -246 m) and ends at a buffer
  stop at +372 m.
- **The run-round road**, 5.4 m to the south-west (640807377, 1,084 m): joined to the running
  line at both ends (-217 m and, through 640807372, +837 m); a short stub runs on to a buffer at
  +867 m.
- **The island platform** (374730610) between the running line and road 2, from about +30 to
  +540 m (510 m). No platform is mapped on the run-round side.
- A level crossing over the running line inside the station (node 1358277747, +295 m).

**Game** (`GUV_*`): the running line, road 2 at +13 and road 3 at -5.4, each 1,040 m between the
fans; the R fan at the mapped north junction (0 m off), the L fan 14 m from the mapped south
junction, the single line splitting 186 m short of it (`GUV_LM`); buffer stops 53.6 m beyond the
R fan. The same moves as mapped (`reach.mjs`): road 2 is a dead end entered from the single line;
road 3 joins the running line at both ends.

| | Mapped | Game |
|---|---|---|
| Road 2 | dead end at +372 m, 185 m stub behind its turnout | runs to its own buffer stop at +891 m (534 m longer), no stub |
| Road 2's turnout | on the running line at -168 m | the single line's split at -403 m (`GUV_LM`) |
| Run-round road | -217 to +837 m, stub to +867 m | road 3, -203 to +837 m, no stub |
| Platform faces | island (510 m), faces 1 and 2 | three faces, face 3 reconstructed on road 3 |
| Road length | platform 510 m | 1,040 m (room for a 600 m train) |

**Checked again and left as it is (6 December, `next/thrissur`).** The 1,040 m is not the
platform's length but the distance between the run-round road's two junctions, which is what is
mapped (217 m south to 837 m north-west of the node: 1,054 m). What is longer than real is the
platform (640 m in the game, as every platform, against 510 m) and road 2 (through to its own
buffer stop instead of a dead end at +372 m). Shortening either needs a platform length per
road in the berth rules (`sim/berth_clearance.gd`, shared with the dispatcher and the native
core) or a road that ends inside the station, which the builder has not: not cheap, not done.
Punkunnam was confirmed against the 1 October extract: the turnout on the west main 2,647 m
north of Thrissur's node (`PNQ_GJ` 0.3 m from it), the crossover from 2,624 m (Up) to 2,488 m
(Down) against the game's 2,622 and 2,520 m, the branch single. The Thrissur rebuild moves
nothing north of 310 m north of Thrissur's node.

**Verdict: simplified, not wrong.** In play the difference is room: the game's roads hold
longer trains than Guruvayur's 510 m platform, and road 2 is no longer a short bay. Rakes that
end here stand on their road (`stable_in_place`), as the real ones do.

## Thrissur

**Re-laid on the map, 6 December 2026 (`next/thrissur`, the other PC).** The research below
("As it was") found Thrissur on the wrong side. The map was read again for the rebuild
(the 1 October 2026 extract, `.local/rest/rails.json`; OpenStreetMap only, not checked against
imagery), and Thrissur is now built from `data/routes/kerala_coast/station_overrides/TCR.json`
whenever a further line is on. Without them (the R101 railway) it is untouched. A layout
change: the day must be re-made.

![Thrissur before](thrissur-before.png)
![Thrissur after](thrissur-after.png)

South to the right, west up, sideways stretched eight times; metres from Thrissur's station
node (OSM 5243679373); laterals from the surveyed coast axis. Green: mapped main lines; teal:
mapped track without a service tag; blue: mapped sidings and yard; orange: mapped crossovers;
grey: mapped platforms; red: the game's track, white squares its nodes.

### What the map shows

Laterals from the mapped Down main at the platforms, west positive.

| Mapped | Way | Lateral | Along the line (from the node, south positive) |
|---|---|---:|---|
| Down main | 799819791, 1239036782 | 0.0 | through; platform 1 east of it |
| Platform 1 | 858379882 | -1.5 to -12.5 | 208 m north to 482 m south (690 m) |
| Up main | 661620947, 1239036780 | +4.4 to +5.5 | through; island 2/3 west of it |
| Island platform 2/3 | 858379884 | +5.9 to +18.3 | 124 m north to 533 m south (657 m) |
| Loop (platform 3) | siding 640191741 | +17.5 to +19.1, +21 at its south end | leaves the Up main 237 m north, rejoins it 772 m south (640191742); a neck runs on to 996 m south |
| Platform 4's road | siding 121292203 | +22.9 at the node, +38.6 to +40.3 beside the platform | leaves the loop's lead 200 m north (640191744), rejoins the loop 641 m south; a stub north of its turnout to 292 m north |
| Platform 4 | 858379874 | +24 to +38.5, east of its road | 118 to 534 m south (416 m) |
| Goods road | 365963236 (no service tag) | +42.6 to +45.4 | joined to platform 4's road at both ends (106 m north, 692 m south) |
| Yard road | 640191746 | +65.5 to +67.0 | off the goods road, 7 to 626 m south |
| Dock siding | 858379881 | -7.7 | east, 364 to 511 m south (148 m), into the Down main |
| North crossovers | 640191737, 640191740 | | Down to Up 413 to 349 m north; Up to Down 304 to 237 m north |
| South crossover | 640191743 | | Up to Down, 803 to 893 m south |

**The surveyed coast axis changes track at Thrissur.** North of the station it runs on the
mapped Up (west) main, with the Down main 5 to 10 m east. Between 310 and 70 m north of the
node it moves across to the mapped Down (east) main and stays on it southwards (checked to
Pudukad, 14 km: the second track is 4.4 to 14 m west of the axis all the way). The builder
lays the Up line on the axis and the Down line 5.3 m east of it, so from Thrissur south the
game's pair stood one track spacing east of the mapped pair, and the station with it.

**Where this differs from the research.** The research's verdict stands (Up road on the mapped
Down main, a loop east where nothing is mapped, every extra road west). Added or corrected:

- The cause is the axis changing track in the north throat, not the station's data alone.
- The research gave the west roads' laterals at the node (+22.9, +29.4) and called both
  "beside platform 4". The roads swing out south of the node: platform 4 (118 to 534 m south)
  faces only siding 121292203, there at +38.6 to +40.3, and stands **east** of it; 365963236 runs
  5 m further west without a platform. Nothing faces platform 4's east edge (12 m from the loop).
- The research did not mention the south crossover (one only, Up to Down), which decides which
  platforms a train from the south can reach, or the east dock siding (the one mapped track east
  of the Down main, 148 m).
- Platform numbers 1 to 4 are the mapped `ref` tags; not checked elsewhere.

### What is built

| Game | Road | Offset from the Up main | Mapped lateral | Platform | Length |
|---|---|---:|---:|---|---:|
| `TCR_P1` | Down main, the only Down-side road | -5.0 | 0.0 | 1, east of the road | 1,365 m |
| `TCR_P2` | Up main | 0.0 | +5.0 | 2, west (island) | 1,365 m |
| `TCR_P3` | loop | +12.5 | +17.5 | 3, east (island) | 1,040 m |
| `TCR_P4` | platform 4's road | +35.3 | +40.3 | 4, east of the road | 1,040 m |
| `TCR_P5` | goods road, storage (unconnected, as Shoranur's yard roads) | +40.2 | +45.2 | none | 280 m, 250 to 530 m south |
| `TCR_P6` | yard road, storage | +61.9 | +66.9 | none | 270 m, 215 to 485 m south |

- **The axis** (`axis_shift` in the override, `Kerala._shift_axis`): through the station the axis
  stays on the mapped Up main, 5.0 m west of the surveyed points, from 310 m north of the node
  (the surveyed axis's own jog, taken out) to 1,170 m south, and eases back onto the surveyed
  axis by 1,880 m south, short of the 80 km/h curve. Speed limits are as they were: 85 km/h
  through the platforms, 100 km/h on the curve north (343 m of the Up line, 242 m of the Down),
  80 km/h on the curve south (347 and 363 m). So the station is the builder's ordinary one
  (Up main on the axis, Down main east of it), standing where the mapped one does.
- **Gone:** the east loop (the old `TCR_P4`, 17.8 m east of the Up road: east of platform 1,
  where the station building stands, its node 21 m east of the Down main), the south crossover onto the Down main (`TCR_XOVER_R1`: not mapped;
  its nodes `TCR_XRD1`/`TCR_XRU1` stay as plain joints) and the north-east stabling fan
  (`TCR_DEPOT_LD_*`: nothing is mapped east, and no train can stand on the Down main facing north).
- **Added:** `TCR_LADDER_LU0`/`RU0` and their nodes `TCR_LU0`/`TCR_RU0` (the loop's lead, from
  which platform 4's road parts, as mapped), `TCR_P5`, `TCR_P6`.
- **Crossovers:** north `TCR_XOVER_L1` (Down to Up) and `TCR_XOVER_L0` (Up to Down), south
  `TCR_XOVER_R0` (Up to Down): the mapped three, in the mapped order.
- **Along the line:** the platform faces stand from 180 m north to 460 m south of the node (640 m
  each; mapped platform 1 from 208 m north to 482 m south); the loop's points 542 m north and
  822 m south. The south crossover ends 41 m short of the level crossing 989 m south of the node
  (`lc:-10019:-59780`), which the two mains cross as plain track, as mapped.
- Measured against 43 points on the mapped tracks (`tests/test_thrissur.gd`): both mains within
  1.0 m (1.2 m where the mapped mains are 6 m apart north of the station and where the axis
  crosses), the loop within 0.5 m at its north end and 3.8 m at its south end (the mapped loop
  spreads from +17.5 to +21), platform 4's road, the goods road and the yard road within 1.0 m
  beside the platform. Before: the game's Up road 0.1 m from the mapped **Down** main, nothing
  within 27 m of platform 4's road.

### What it gives in play

- **Northbound** (Up line): the main and two loops with platforms (3 and 4; one before). A
  stopping train is put on a loop and an express passes on the main (test).
- **Southbound** (Down line): platform 1 is the only road on its own side, as mapped. A stopping
  train makes way by crossing to platform 2, 3 or 4 over the north crossover and regains the
  Down line over the south one, while the express runs through on the Down main: the dispatcher
  does this as the station stands (test), and it is what the mapped crossovers are for. While it
  crosses it stands in the way of the Up line; the old east loop did not.
- **From the south, platform 1 cannot be reached** (no mapped crossover): northbound trains have
  2, 3 and 4.
- **Guruvayur trains:** one starting north leaves from any platform (from 1 over the Up-to-Down
  crossover, as mapped); one arriving from Guruvayur comes in on the Down line to platform 1 or
  across to 2 to 4, and can change ends there (a reversing call, tested). One ending at
  platform 1 stables in the south-east fan.
- The day as authored (445 services, same ids and departures): seven trains that were booked on
  the old east loop (L145, L147, L149, L151, L153, L185, L187, all southbound) are booked on
  platform 1; 17 services have a time 0.1 minute different; 609 planned overtakes and 7
  unresolved conflicts, as before.

### Where the built station leaves the map

| | Mapped | Built | Why |
|---|---|---|---|
| Loop's points on the Up main | 237 m north, 772 m south (1,009 m apart) | 542 m north, 822 m south (1,365 m) | the game's roads: a 640 m platform and 200 m clear at each end between the loop's own points (1,040 m), plus a 162 m ladder each end |
| North crossovers | 413 to 237 m north | 788 to 568 m north | they stand outside the fans, 100 m each (mapped 64 and 67 m) |
| South crossover | 803 to 893 m south | 848 to 948 m south | the same |
| Platform 4 | 416 m | 640 m | every platform is 640 m (`berth_clearance.platform_span`) |
| Platform 4's road | swings from +22.9 to +40.3 over 250 m | straight at +40.3 | station roads are parallel to the axis |
| Loop | +17.5 widening to +21 | straight at +17.5 | the same |
| Goods and yard roads | joined at both ends | storage, unconnected | a fourth connected road on the Up side would add a 290 m ladder at each end |
| Dock siding, the stub and the loop's neck | mapped | not built | short dead ends |
| Stabling | the goods and yard roads | three reconstructed fans (north-west, south-west, south-east), 80 to 116 m from the line | the game's stabling everywhere; the south-east one is kept because a train ending at platform 1 has no other stabling ahead short of Ernakulam. Their junctions stand 210, 210 and 265 m beyond the crossovers (not 220) so that no block boundary falls within 120 m of the end of a curve restriction, which would spread the lower limit over a whole block (`depots_why` in the override) |
| South of the station | Down main on the surveyed axis, Up main 4.4 to 14 m west, as far as checked (Pudukad) | the pair eases 5 m east between 1,170 and 1,880 m south and runs on as before (Up line on the mapped Down main) | the plain line's convention; not Thrissur's to change. Holding the shift on to Ollur's north throat (the two last knots of `axis_shift`) would put 4 km more of the Down line on the map |

### As it was (the research, before the rebuild)

Guruvayur trains start and end at Thrissur, so its roads were drawn too
(`thrissur-mapped.png`: south to north, sideways stretched six times, west up; ticks from
Thrissur's station node). They did **not** follow the map:

![Mapped tracks at Thrissur](thrissur-mapped.png)

- **Mapped** (laterals at the station's middle, from the game's Up road): the Down main at 0.0
  (platform 1 east of it), the Up main at +5.2 (island 2/3), a loop at +17.8 (platform 3, way
  640191741), roads at +22.9 and +29.4 (121292203, 365963236) beside platform 4, then a yard.
  **Every extra road is on the west side.** Two crossovers (640191737, 640191740) between the
  mains 250-400 m north of the station node.
- **Game (then):** a four-road pattern station (`TCR_P1..P4`): its Up road lay on the mapped
  **Down** main, its Down road at -5.3, **inside platform 1's mapped outline**, a loop at +12.5
  (on the west, near the mapped loop) and a second loop at -17.8, **east, where nothing is
  mapped**. Plus four reconstructed stabling fans (`TCR_DEPOT_*`, not mapped), 80-121 m either
  side of the line.

## Not known

- Signalling at the junction and at Guruvayur, speeds over the turnout, crossover and branch
  (the map has no `maxspeed`).
- Which Thrissur platforms Guruvayur trains use, and whether road 2 or the run-round road at
  Guruvayur takes passenger trains (platform face 3 is from Wikipedia's "3 platforms", not the
  map). Guruvayur's fourth track (Wikipedia) is not mapped.
- Whether the map is current: the extract is two months old and unverified against imagery.
