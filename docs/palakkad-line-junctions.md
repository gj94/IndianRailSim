# The Palakkad line's stations and junctions: mapped layout against the game's (6 December 2026)

A follow-up to `docs/kayamkulam-junction.md`. That one found that the game brings the Kottayam line
into Kayamkulam on a single lead, where the real station has a pair of roads for each line. This
one checks the Palakkad line's places the same way: Podanur and Coimbatore, Palakkad Junction,
and the Walayar ghat. It also lists every other junction lead in the game. This is research
only. Nothing in the game is changed. Any change here would change the layout, so the day would
have to be re-made, and that belongs with the layout's owner.

**Source.** OpenStreetMap only: the Geofabrik extract `southern-zone-261006.osm.pbf`
(6 October 2026, © OpenStreetMap contributors, ODbL). The places lie outside `rails.json`, so
`.local/pgt/extract.py` read the PBF for lat 10.70–11.10 N, lon 76.55–77.10 E. Nothing was checked
against imagery, a railway diagram or a working timetable. The game's track came from the shipped
day: a headless load of `Times.catalogue().data.states[0]` with `TRAIN_GAME_NATIVE_CORE=1`
(`.local/pgt/probe.gd`, `probe2.gd`). The comparison scripts are in `.local/pgt/`:
`topo.py` traces routes through the mapped tracks, `ends.py` lists each way's ends and what
joins them, `offmap.py` measures how far the game's track lies from the nearest mapped track,
and `draw.py` draws the pictures.

In the tables, "verified" means read from the map's ways and shared nodes. "Inferred" means my
reading of it.

## Rebuilt on 6 December 2026 (`next/podanur`): Podanur and Kanjikode

The sections below are the research as written, before any change. This section says what was
checked again, what is built now and what is still left. The check used the 1 October 2026 extract
(`.local/rest/rails.json` on the other PC; the research used 6 October): every mapped way was
drawn on the game's own axis (metres along it, metres to the side) and read from the drawing.
**The research's reading of Podanur, Kanjikode and Walayar is confirmed in every point.**

### Podanur Jn

![Podanur before](podanur-before-rebuild.png)
![Podanur rebuilt](podanur-rebuilt.png)

Mapped track in green (crossovers magenta, sidings blue), the game's in red; metres along the axis
from the station node, metres to the side (sideways stretched 18 times; west is up).

- **Mapped, confirmed.** No triangle. The west Madukkarai track (128964717) runs through
  949367647 into the middle road (949367648), which runs on into the east Coimbatore track. The
  east Madukkarai track (369420114) runs straight into the east road (949367646), which runs on
  into the Bypass. The west road (550735697) continues the Pollachi line and runs on into the
  west Coimbatore track; a Down train reaches it by crossover 633680002. Crossovers measure 75 to
  96 m (633680000: 87 m, 0001: 91, 0002: 96, 0003: 95, 0004: 75, 0006: 75, 0012: 84, 0013: 96,
  0014: 93, 0015: 94, 0016: 96).
- **One thing the research does not say:** by the map neither line runs straight through. An
  eastbound train on the middle road has to take crossover 633680016 to reach the west Coimbatore
  track (or run by the west road), and a westbound train reaches the east road by 633680015.
  The game cannot hold that as it is drawn (its running lines do not pass through crossovers);
  see "departures".
- **Built** (`lines/palakkad.json`, written by `tools/maps/palakkad_stations.py`):

  | Road | Mapped way | Lane | From the axis | Face | Before |
  |---|---|---|---:|---|---|
  | 1 | 949367648, the middle road | Down main | 0 | island, east face | road 2, the Up main |
  | 2 | 949367646, the east road | Up main | +4.24 m | east platform | road 3, an Up loop |
  | 3 | 128974493 | Up loop | +17.93 m | east platform, far face | road 4 |
  | 4 | 550735697, the west (Pollachi) road | Down loop | -24.29 m | island, west face | road 1, the Down main |
  | 5 | 128964731 | Down loop | -29.54 m | west platform | road 5 |

  - Every road stands where it stood (within 1 m of its mapped way beside the platforms); what
    changed is which are the running lines.
  - The four crossovers `PTJ_XOVER_*` are **100 m** at 30 km/h between mains 4.24 m apart (were
    318 m between mains 24.29 m apart).
  - The fans stand 736 m south and 936 m north of the station node: the roads are centred on
    the mapped platforms (150 m south to 400 m north of the node). The north crossovers end
    1,181 m out, short of the Noyyal bridge (1,339 m); before they ended at 1,297 m.
  - The plain line either side lies within 6 m of the mapped tracks (before: the Down line up to
    24 m off for 1.3 km each side).
  - Ids. Roads `PTJ_P1` to `PTJ_P5`, the fan and crossover nodes and the four crossovers keep
    their names. Gone: `PTJ_LADDER_LU0` / `_RU0` (nodes `PTJ_LU0` / `PTJ_RU0`). New:
    `PTJ_LADDER_LD0` / `_RD0` (nodes `PTJ_LD0` / `PTJ_RD0`), the ladder to the west roads;
    blocks `MDKI_PTJ_D8` / `_U8` and `PTJ_CBE_U4` (the plain line either side begins nearer the
    station), with their signals (`MDKI_PTJ_D8-H` is the Down home now, `MDKI_PTJ_D7-A` automatic).
- **In play.** Through trains keep 110 km/h on roads 1 and 2. A train changing lines spends 100 m
  at 30 km/h, not 318 m. The Down side has two loops (the island's west face and the west
  platform), the Up side one. A Down train into road 4 or 5 takes a 316 m ladder at 25 km/h each
  end, as any 24 m wide loop does in the game.
- **Departures from the map.**
  - The running lines keep to their roads and move 4.2 to 5.7 m sideways into the plain line's
    tracks over the last block either side (a slow drift, no points), where the map has the
    middle road join the east Coimbatore track and the east road the Bypass, with a crossover for
    each line. The axis was not moved (it would move every chainage beyond Podanur).
  - The roads are the game's 1,040 m (mapped: about 500 m between the west road's points), so
    the fans and crossovers stand further out than mapped (south crossovers 761 to 981 m from
    the node against 411 to 598 m; north 961 to 1,181 m against 512 to 1,071 m).
  - Each end has the game's standard pair of crossovers between the mains; the map has two at
    the south end and five at the north between three roads.
- **Bypass and Pollachi line: not built, and a stub is not worth having.** A stub that no train
  uses would be scenery, and scenery does not belong in the railway's data. With the roads now in
  their real roles each line can be added later without touching the station again: the Bypass
  leaves road 2 (the east road) at the north end and needs a portal towards Irugur; the Pollachi
  line joins road 4 at the south end, over a bridge across both Madukkarai tracks, and needs its
  own portal. Both need services to be worth their track.

### Kanjikode

![Kanjikode rebuilt](kanjikode-rebuilt.png)

- **Mapped, confirmed.** The loop between the mains (635702909) leaves the Up main (line A,
  891304501) 850 m west of the node and rejoins it 150 m east; the outer loop (635702906) is the
  Down main's. Crossovers west (635702907/8) and east (635702904, 148 m; 635702905, 121 m).
- **Also mapped (not in the research):** a level crossing crosses all four roads 372 m west of
  the node, inside the loops (row 303 of `data/terrain/level_crossings.json`).
- **Built.**
  - Road 3 (-5.25 m) is an **Up loop** now, from the Up fans (`KJKD_P3` runs `KJKD_LU` to
    `KJKD_RU`); the Down roads are 1 (line B) and 4. `KJKD_LADDER_LD0` / `_RD0` and their nodes
    are gone.
  - **East crossovers** `KJKD_XOVER_R0` / `_R1`, 126 m at 30 km/h (mapped 148 and 121 m). The
    Down line's two points stand 641 and 661 m east of the node, before line B leaves the main
    axis at 720 m; the Up line's stand on line A itself, 515 and 787 m east. New nodes
    `KJKD_XRD0/1`, `KJKD_XRU0/1` with their pieces of running line. The research and
    `docs/palakkad-line.md` held that these needed crossovers between two axes; they do not:
    only the Down line's points have to stand before the leave.
  - The roads keep 1,040 m and stand 30 m west of the node (fans 550 m west, 490 m east; were
    620 m each side with the ladder). The platforms, 640 m about the middle of their roads, end
    22 m short of the level crossing.
- **In play.** A westbound train off line A can be looped and overtaken at Kanjikode (it could
  not before); road 3 has no platform, so it takes trains that do not call. Through the east
  crossovers a train off line A reaches the Down side's roads (road 4 has the platform), and a
  train from the Up side's roads leaves east onto line B: either ghat line can be worked from
  any road, as the map allows. The day's planner uses it at once: L198 (westbound, 14:20 from
  Coimbatore) is overtaken at Kanjikode's road 4 instead of waiting 8 minutes at Walayar.
- **Departures from the map.**
  - The roads stand further east than the mapped loops (mapped 850 m west to 130-150 m east of
    the node; built 550 m west to 490 m east), and the east crossovers with them (built 515 to
    787 m east; mapped 231 to 515 m). The level crossing sets this: with the roads where the
    loops are mapped (tried: 200 m west of the node) the game's 640 m platforms stand over the
    crossing, and `tools/maps/build_level_crossings.gd` leaves out a crossing over a platform
    road beside its platform. Putting the roads on the mapped loops needs platforms of their
    real length and place (not mapped; they must lie east of the crossing).
  - The crossovers at each end are the game's pair (the map's cross the other way round at the
    east end: the same moves are possible).
  - Line B's leave east of the station is still the map tool's reconstruction (up to 41 m off
    the mapped line B for 503 m), not touched here.

### Walayar: the links between A and B are not built

![Walayar](walayar-mapped-and-built.png)

- **Mapped, confirmed.** 195337118, 380623508 and 520249774 run from line A 390 m west of the
  node to the west end of line B's loop (380623507) 30 m west of it; the loop runs to 290 m east;
  520249773 runs on to line A 660 m east. All are tagged sidings. The loop is about 310 m long.
- **Why not.** Lines A and B run within 30 m of each other for only 470 m (80 m west to 390 m
  east of the node); 150 m west of the node they are 41 m apart, 370 m west 157 m. The game's
  roads on line B are 1,040 m. So the mapped link points fall in the middle of the game's berth
  on road 4 (30 m west and 290 m east of the node), where a platform road would have to be cut
  in three with its signals and stopping marks, and links from the roads' ends would be 300 m or
  more of track through the forest that is not on the map. The dispatcher would not route a
  train over them either (it gives a train the roads of its own line). Building them wants
  station roads of mapped length first.

### Small items

- **Coimbatore's track to the portal: left.** The line file's alignment ends 2,550 m beyond the
  station; the portal tracks run 660 m and 1,860 m further, straight on, where the mapped line
  curves. Mending it means 2 km more alignment from the map tool, with heights, and scenery and
  elevation tiles beyond the present corridor.
- **Palakkad Jn's east crossovers: left.** The map shows none within 6 km, but trains that end
  at Palakkad (L193-L196, L205/206, M129-M132) and their empty stock use the station's ends, and
  whether the map is complete there is not known.

## Verdicts (as researched, before the rebuild)

| Place | Game layout | What it costs in play |
|---|---|---|
| Podanur Jn (PTJ) | **Simplified; one part is wrong.** The station roads are on the mapped tracks, but no line branches off. The Down main is laid on the road that is really the Pollachi line's. | No bypass and no Pollachi line, so every train for beyond Coimbatore runs through Coimbatore Jn. The station's crossovers are 318 m long at 30 km/h. |
| Coimbatore Jn (CBE) | **Simplified, about right.** A through station with six roads. The portal track beyond it leaves the mapped line. | Little. The portal stands in for both real routes beyond (Peelamedu–Irugur and Coimbatore North). |
| Palakkad Jn (PGT) | **Simplified, about right.** The Pollachi line is not built. The game adds two crossovers at the east end that the map does not show. | The Pollachi line's own roads become Palakkad-line loops. No conflict that the day needs is lost. |
| Ghat, Kanjikode–Madukkarai | **The lines are right; the ends are simplified.** Line A and line B follow the map within 5 m. Two leave-points are reconstructed (up to 40 m and 21 m off the map). Kanjikode's east crossovers and Walayar's links between A and B are missing. Kanjikode's middle loop is on the wrong line. | A westbound (line A) train has no loop at Kanjikode. No train can change between A and B at Walayar or at Kanjikode's east end. |
| Other junction leads | None outside the places other agents cover. | — |

## 1. Podanur Junction and Coimbatore Junction

![Podanur to Coimbatore, plan](podanur-coimbatore-plan.png)

Plan view with north up, 10 m to a pixel, ticks every 1,000 m east of an arbitrary point. Green
is the mapped track; red is the game's track. Podanur is at bottom centre, where three lines
meet. Coimbatore Jn is the cluster at upper left. Irugur is at the right edge. The line leaving
Podanur to the north-east is the Coimbatore Bypass. The line to the south-east is the Pollachi
line. The line along the top runs from Coimbatore North east through Peelamedu to Irugur.

![Podanur station, along its axis](podanur-junction-mapped.png)

Podanur along its axis, left to right towards Coimbatore. Sideways distances are stretched three
times, and west is up. Ticks are metres from the game's station point. The Pollachi line climbs
in from the lower left: it crosses over the Madukkarai tracks on a bridge and joins the west
road. The Bypass leaves at the lower right.

### What is mapped (verified)

- **There is no triangle at Podanur.** Three lines meet in the station's own throats, and no
  mapped track links two of them without passing through the station:
  - **From Madukkarai:** double (ways 128964717 west and 369420114 east), with two crossovers
    410–600 m south of the station point.
  - **The Pollachi line:** single ("Podanur - Pollachi", way 128964699 onwards). It comes from
    the south-east and crosses over both Madukkarai tracks on a bridge (550735680,
    `bridge=yes`, `layer=1`) about 1.1 km south of the station point. It then joins the
    **west road** at the south throat, facing north. Pollachi to Coimbatore is a straight run.
    Pollachi to Madukkarai would mean reversing at Podanur.
  - **Towards Coimbatore Jn:** double (405636249 and 1459473812/66068609), from the north throat
    about 1.4 km north of the station point.
  - **The Coimbatore Bypass Line** (`name:en`, `usage=branch`, ways 550735686/687 onwards):
    **single**. It leaves the **east road** at the north throat, facing north, and runs about
    9 km east to the Coimbatore–Irugur line near Irugur. Madukkarai to Irugur is a straight run
    through Podanur that does not touch Coimbatore Jn.
- **Through roads, west to east:**
  - the west road (550735697, *named* "Podanur - Pollachi"): it continues the Pollachi line in
    the south and the west Coimbatore track in the north;
  - the middle road (949367648): fed in the south by the west Madukkarai track and joined in
    the north to the east Coimbatore track;
  - the east road (949367646): fed in the south by the east Madukkarai track and joined in the
    north to the Bypass.
  - Further east are sidings and a yard. A goods road lies west of the west road.
- **Crossovers:** south throat 633680002/3/4/6 (Madukkarai west track to the Pollachi road,
  between the roads); north throat 633680012–16 (between all three roads).

### What the game builds

- Five roads. Their lanes and offsets follow the mapped cross-section:
  - road 1, the Down main at −24.3 m, is OSM 550735697, which is the Pollachi road;
  - road 2, the Up main at 0, is the middle road;
  - roads 3 (+4.2) and 4 (+17.9) are on the Up side;
  - road 5 (−29.5) is on the Down side.
- The standard pair of crossovers at each end. Because the mains are 24.3 m apart, each crossover
  is **318 m long at 30 km/h** (`PTJ_XOVER_*`). The game's Down line from Madukkarai drifts 18 m
  across to reach the west road (`MDKI_PTJ_D7`).
- No Pollachi line and no Bypass. Podanur–Coimbatore Jn is the plain double line. Beyond
  Coimbatore Jn the map ends in a portal (`CBE_END_*`, `CBE_PORTAL_*`).

### Differences that matter

| | Mapped | Game |
|---|---|---|
| Madukkarai Down track enters | the middle road | the west road (really the Pollachi road) |
| Changing roads | short crossovers between roads about 5 m apart (75–96 m) | 318 m crossovers at 30 km/h across 24 m |
| Bypass to Irugur | single line from the east road | none: everything goes via Coimbatore Jn |
| Pollachi line | single line into the west road | none |

**In play (inferred).**
- In the game, every train bound beyond Coimbatore uses the Podanur–Coimbatore double line and
  passes Coimbatore Jn's roads.
- On the real railway, a train that does not call at Coimbatore Jn can take the Bypass from
  Podanur. Which of the day's trains would really do so has not been checked.
- At Podanur itself, a train changing between the two mains spends about 320 m at 30 km/h,
  because the roads are 24 m apart.
- Nothing the day needs is impossible.

### If it is rebuilt

- Put the Down lane on the middle road and the Up lane on the east road, as the Madukkarai tracks
  are mapped. The west road would become a loop, or the Pollachi line's road if that line is ever
  built. The crossovers would then be 5 m ones, not 318 m.
- Add the Bypass only together with a second portal (towards Irugur) and services that use it.
  Today's single portal beyond Coimbatore Jn stands in for every route beyond.
- Add the Pollachi line only with its own portal and services. `docs/palakkad-line.md` lists both
  lines as not built.

### Coimbatore Junction (verified unless marked)

- **Mapped:** a double line runs straight through. There are two mains (134498436 west,
  415419930 east), one loop between them (456067775), two loops and a coaching yard of nine roads
  to the west, and a short road on the east side. There are two crossovers between the mains
  south of the platforms (949367664, 633704691) and three north of them (456067773, 456067776,
  633704696). OSM maps no platforms at Coimbatore Jn.
- About 2.4–3.6 km north of the station the line divides. The double line to Peelamedu and Irugur
  turns east (66239977, 455843876). The line to Coimbatore North goes on north. Trains from
  Podanur to Irugur do not reverse at Coimbatore Jn.
- **Game:** six roads on the mapped tracks (within 8 m, except the reconstructed island road 4,
  23 m) and the standard crossovers. The END/PORTAL tracks run straight on north-west and leave
  the mapped line: 51–70 m off at the end of the 2 km END pieces, 430–460 m at the portal.
  **Simplified.** The station itself is about right. The portal is an abstraction of both real
  routes beyond, and its track is not on the map.

## 2. Palakkad Junction

### What is mapped (verified)

- Two mains: the Down main (380913794) on the north side and the Up main (380917607/1453154554)
  on the south side. Three more roads: one Down-side loop (554711459, off the Down main by
  sidings) and two Up-side roads (1453154551 `usage=main`, 554711454 siding) that rejoin the Up
  main about 700–800 m east. The sidings and the MEMU shed spurs lie to the north.
- **The Pollachi line ("Pollachi - Palakkad", 648926036 / 184943614 / 184943611) leaves the
  west end, towards Shoranur.** It joins the two Up-side roads at their west end (1453154552)
  and the Up main through two crossovers (554711453, 554711452). It then curves away south to
  Palakkad Town. ~~So Shoranur to Pollachi is a straight run, and Coimbatore to Pollachi would mean
  reversing at Palakkad Jn.~~ **Corrected 14 December 2026 (docs/extension-plan.md 9l): the
  other way round.** A line that leaves the west end heading west is reached straight only from
  the east: a Coimbatore-side train runs through onto it, and a Shoranur-side train, arriving
  from the west, has to back out the way it came, so it **reverses** at Palakkad Jn. The mapped
  track says so (line B's route runs 143 m west along road 4's own way, 1453154551, before it
  leaves by the Pollachi line's 184943611), and so do the timetables, the press on the Amritha
  Express's 20-minute engine reversal and the approved Palakkad Town - Parli bypass meant to end
  it (docs/palakkad-nagercoil-extension.md 2.6). The geometry above was right; the conclusion
  drawn from it was wrong. Line B is built that way (`tools/maps/pollachi_line.py`: it runs
  straight on from road 4's west end).
- **Crossovers between the mains:** one at the west end (554711470). Within 6 km east of the
  station the map shows **none**.

### What the game builds

- Five roads on the mapped tracks:
  - road 1 (Down main, −3.3 m) and road 2 (Up main, 0);
  - road 3 (Down loop, −18);
  - roads 4 and 5 (+23.1, +28.7), the Pollachi line's roads, reached from the Up lane by a
    302 m ladder at 25 km/h.
- The standard pair of crossovers at **each** end. Three sidings are kept as goods lines.

### Differences, and what the missing Pollachi line changes

- **Simplified, about right.** The station's shape is the mapped one.
- Without the Pollachi line, roads 4 and 5 serve only the Palakkad line. In the real station they
  are where Pollachi trains start and arrive, and they are reached straight off the Pollachi
  line without crossing either main. Only a Pollachi train using the Up main itself needs the
  west crossovers 554711453/554711452. So the missing line takes no road away from what the day runs, and it adds no
  conflict (inferred).
- The game's two east-end crossovers are **not on the map** (it shows none). A train that changes
  between the mains east of Palakkad can do it in the game but, by the map, not in reality.
  Whether OSM is complete there is unknown.

## 3. The ghat: Kanjikode – Walayar – Ettimadai – Madukkarai

### Where the game's track lies (verified, `offmap.py`)

- The game's Down lane on its split axes (slots 7–9) lies on **mapped line B**:
  - Walayar–Ettimadai: within 2.5 m everywhere;
  - Kanjikode–Walayar and Ettimadai–Madukkarai: within 5 m everywhere except the reconstructed
    ends.
- The Up lane on the main axis lies on **mapped line A** within 2 m, and so does every Up edge.
- The two reconstructions are those `palakkad.json` already declares (`reconstructed_ends`):
  - **Kanjikode east:** `KJKD_WRA_D0` and `KJKD_WRA_D1_C0`, 862 m, up to **40 m** off line B;
  - **Ettimadai east:** `ETMD_MDKI_D0` and `ETMD_MDKI_D1_C0`, 360 m, up to **21 m** off.
- **The split matches the mapped A and B lines.** The lines go to the right lanes (B north,
  carrying the Down; A south, carrying the Up), and they leave and rejoin where the map has them,
  apart from the two reconstructed ends.

### The sharp turns in `docs/track-kinks.md`

**None of them is in the mapped track. They come from how the game joins one axis to another.**

| Kink | What it is |
|---|---|
| `KJKD_WRA_D0`, 65° at a point | A **4.1 m sideways jog** in the last metres of the edge, where the piece on the main axis meets the start of split 7 (`KJKD_WRA_DSPLIT0`). It lies inside the reconstructed end. |
| `WRA_ETMD_D8`, 55° | A **1.2 m stub** at another angle where split 8 ends (`WRA_ETMD_DSPLIT1`) and the lane goes back to the main axis. The track on either side lies within 2.5 m of mapped line B. |
| `ETMD_MDKI_D4`, 21° | The same kind of jog of about 1 m, where split 9 ends (`ETMD_MDKI_DSPLIT1`). |
| `ETMD_MDKI_D0`, 8° | The same, where split 9 begins (`ETMD_MDKI_DSPLIT0`). |
| `WRA_ETMD_U4 -> U5`, 21° joint | A zero-length first segment (0.01 m) of `WRA_ETMD_U5`. It is not a bend: the edges either side both run at −42.5°. The survey reads a heading from it. |

The fix is in the layout (the split's end node and the lane's node on the main axis must agree in
position), not in the line data.

### Stations at the ends of the splits

- **Kanjikode, mapped:**
  - Two mains (891304503, which becomes line B; 891304501, which becomes line A). The lines simply
    part at the east end, each continuing as its own single line. **There is no junction turnout.**
  - Crossovers between the mains at **both** ends: west 635702907/8, east 635702904/5.
  - One loop for each main: 635702906 outside the Down main, and 635702909 **between** the mains,
    attached at both ends to the **Up main (line A)**.
- **Kanjikode, game:**
  - Crossovers only at the west end (`crossover_ends: ["L"]`), because crossovers between two axes
    are not built.
  - Road 3 (OSM 635702909, the middle loop) is laid on the **Down** lane.
  - In play, the Up lane at Kanjikode has one road. A westbound train off line A cannot be held
    clear of the main or overtaken there, while the Down side has three roads. The map gives each
    side one loop, and crossovers at both ends.
- **Walayar, mapped:** line B's loop (380623507) is linked to line A at both ends, by ways tagged
  `service=siding`: 195337118 → 380623508 → 520249774 in the south, and 520249773 in the north.
  `docs/palakkad-line.md` says "none mapped between the lines". That is true of `service=crossover`,
  but these links join the two lines all the same.
- **Walayar, game:** no connection between A and B (`crossover_ends: []`).
- **What the Walayar and Kanjikode differences cost (inferred):**
  - In the game, the ghat is strictly two one-way single lines from Kanjikode's west crossovers to
    Madukkarai.
  - The research (IRFCA) saw both lines used in either direction. The links at Walayar and
    Kanjikode's east crossovers are how that is done.
  - The day runs A westbound and B eastbound, so nothing it needs is lost. Working round a failure
    or a stalled train on one line is.
  - Whether the Walayar links are running connections or slow siding connections is not known.
- **Ettimadai:** the map shows two lines with no crossovers, and the game has the same. It is
  right, apart from the reconstructed split-9 leave just east of it.
- **Madukkarai:** the map shows one crossover at each end (635670180 west, 635670172 east). The
  game has two at each end. Simplified, with one more crossover each end than the map.
- **Madukkarai–Podanur:** the map shows two tracks side by side. The game's plain double line
  lies on them (except the last 1 km into Podanur's west road, above).

### If it is rebuilt

- **Kanjikode:** move road 3 to the Up lane. Building the east-end crossovers needs crossovers
  between two axes, which the layout cannot build yet; the same capability would lay the
  Kanjikode and Ettimadai leaves on the mapped line B instead of reconstructing them
  (`docs/palakkad-line.md`, "Still reconstructed in the ghat").
- **Walayar:** link line A to the Down loop at both ends. These are crossovers between two axes
  too.
- **The kinks:** make the split's end nodes coincide with the lane's nodes on the main axis
  (a 1–4 m position mismatch). This is a layout change, and every service over the ghat is
  re-timed, so it is a new day.

## 4. Other junction leads (the inventory asked for)

- **Every edge whose id contains `LEAD`**, depots left out (shipped day, 6 December):
  - **Junction leads**, the `_junction` pattern: `ERS_C1LEAD`, `ERS_C2LEAD`, `ERS_KLEAD`,
    `ERS_KLEAD_LEG`, `ERSD_CDLEAD(_B)`, `ERSD_CULEAD(_B/_C)`, `KYJ_KLEAD`, `PNQ_GLEAD`,
    `SRR_NLEAD`, `SRR_PLEAD`. **All are at SRR, PNQ, ERS, ERSD or KYJ**, which other agents
    cover. **No junction lead is left uncovered.**
  - **Single-line station leads** `<code>_LLEAD_D/U` and `<code>_RLEAD_D/U`: the 200 m fork where
    a single line opens into a station's two roads. These are not junctions. They are at 30
    stations: AAM, ALLP, AMPA, AMVA, AROR, BRAM, DAVM, ERL, EZP, GUV, KAVR, KUMM, KZT, KZTW,
    MAKM, MLTR, NEM, NIL, NYY, PASA, PUPR, PYD, SRTL, TMPY, TNU, TRVZ, TUVR, TVC, VAY, VNB (plus
    ERS and SRR). They were not checked against the map.
- **Line ends:**
  - **Kozhikode (CLT, the north end):** a double-line station with standard crossovers and a
    portal. There is no lead, and the real station is not a junction.
  - **Nagercoil Jn (NCJ, the south end):** the same, with no lead. The real Nagercoil is a
    junction (for Kanniyakumari and Tirunelveli), so the portal stands in for both routes. It was
    not checked against the map; `rails.json` covers it.
  - **Nilambur Road (NIL) and Guruvayur (GUV):** single-line termini with a single-line lead and
    buffers. They are not junctions and were not map-checked here.
  - **Coimbatore Jn:** above.

## Not known

- Signalling, turnout speeds, and which crossovers and links are in everyday use. In particular:
  - whether passenger trains use the Coimbatore Bypass;
  - whether Walayar's siding-tagged links between A and B are running connections.
- Platform numbers and which faces serve which road (OSM maps no platforms at Coimbatore Jn).
- Whether OSM is complete and current. In particular, does Palakkad really have no crossover
  between the mains at its east end? The extract is two months old and not checked against
  imagery.
- Whether any of the day's trains for beyond Coimbatore would really take the Bypass rather than
  call at Coimbatore Jn.
