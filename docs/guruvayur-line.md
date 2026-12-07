# The Guruvayur branch (M3, line `guruvayur`, slot 4)

Status (5 December 2026, branches-real, branch `rest/branches`): **builds and runs** behind
`Kerala.guruvayur_line` (off in committed code), on the mapped track from the mapped turnout.
Tests: `tests/test_branches.gd`; trial: `tools/trial_new_lines.gd --on=guruvayur_line`.
**Nothing here has been looked at in pictures: this PC cannot render.**

```
python tools/maps/guruvayur_line.py plan       # -> data/routes/kerala_coast/lines/guruvayur.json
python tools/maps/guruvayur_line.py terrain    # -> data/routes/kerala_guruvayur/elevation  (heavy lock)
python tools/maps/guruvayur_line.py features   # OSM features in the corridor               (heavy lock)
python tools/maps/guruvayur_line.py tiles      # -> data/routes/kerala_guruvayur/tiles      (heavy lock)
```
`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`; 64-bit Python 3.12 with `-I`;
the 1 October 2026 extract (`southern-zone-261001.osm.pbf`, set in `tools/maps/branch_common.py`).

## What the map says

From the mapped track (`.local/rest/rails.json`, OSM 1 October 2026), on the game's coast axis
(the northern continuation: chainage negative northwards, lateral positive west):

- **The turnout** (OSM node 6031155665) is on the **west track** of the main line (the game's Up
  line, lateral 0) at coast chainage **-75,955.4**, 642 m north of Punkunnam's station node and
  2.65 km north of Thrissur's. The branch leaves **west at once** (5.5 m off at 100 m, 12 m at
  200 m, 36 m at 300 m, 131 m at 500 m).
- **The crossover** (way 640191736, 137 m) leaves the Up line 22 m south of the turnout
  (-75,933) and lands on the Down line at -75,796: a train from Guruvayur reaches the Down line
  through it. Between Thrissur and the turnout there are only the two main tracks.
- **Single line throughout** (`passenger_lines=1`, `usage=branch`, 25 kV), 20.9 km to the buffer
  stops (node 1166965713). **Amala Nagar** (AMLR) is a halt with one track (transects every
  100 m over ±500 m); no other halt (stations.md C).
- **Guruvayur**: the running line with an island platform (way 374730610, **510 m**, laterals
  -0.3..+12) on its north-east side; siding 374730609 at +13 m (the island's other face; dead
  end to the north-west, joined to the main at its south-east end through 640807374); the
  run-round road 640807377 at -5.4 m, 1,084 m, joined to the main at line chainage 19,676 and,
  through 640807372, at **20,730**; the buffer stops **54 m** beyond that. Wikipedia: 3
  platforms, 4 tracks "for both passenger and shunting purpose".

## What the game builds (`guruvayur_line` on)

- **A junction on plain line** (`plain: true`, `sim/layouts/kerala_coast.gd`,
  `C:\w\shared\builder-notes.md`): the turnout `PNQ_GJ` on the Up line at **-75,955.4** (0.0 m
  from the mapped node), the crossover `PNQ_GXOVER` from the Up line at -75,930.4 (mapped
  -75,933.1: a node holds one set of points, so at least 25 m from the turnout) to the Down line
  at -75,828.2 (mapped -75,796.2: kept 15 m clear of Punkunnam's road end, **32 m** north of the
  mapped end). The Up piece between the turnout and the crossover is worked both ways.
  Controlled signals protect it from every side: `MGK_PNQ_U7-H` (Up, from Punkunnam),
  `MGK_PNQ_D5-H` (Down, before the crossover), `PNQ_AMLR_M0-NH` (the branch). A train from
  Thrissur runs north on the Up line and turns off; a train from Guruvayur joins the Up line,
  crosses to the Down line and runs south through Punkunnam's Down platform.
- **Punkunnam stays the through halt it is** (two roads, no crossovers of its own).
- **The branch** is the mapped track: a 100 m lead from the turnout (laid on the coast axis,
  `PNQ_GLEAD`), then the mapped branch (40 m Gaussian plan smoothing beyond 200 m, largest
  move 2.4 m). One curve restriction near the junction (80 km/h, about R 370 m on the
  smoothed track); line speed **90 km/h** (Wikipedia).
- **Amala Nagar**: a through halt, one road, no loop (`capacity_loops: false` on the line).
- **Guruvayur**: three roads (1 main, 2 at +13, 3 at -5.4) with platform faces 1 and 2 on the
  mapped island and **3 reconstructed** on the run-round road's south-west side (the
  station-building side: the station node is 20 m south-west). The **R fan at the mapped
  north-west junction** (0 m), **buffer stops where mapped** (`buffer_m` 53.6), no crossovers;
  1,040 m roads (room for a 600 m train between the starters), so the L fan stands 14 m north-
  west of the mapped south-east junction and the single line splits 186 m short of it.
- **Stabling: the rakes stand on Guruvayur's roads** (`terminus.stable_in_place`:
  `sim/depot_workings.gd`), as the real ones do; after the storage time they go to storage like
  a rake in a depot. No reconstructed stabling fan (nothing is mapped beyond the buffers);
  services that start at Guruvayur appear on their booked platform.

| Code | Name | Line chainage (game) | Mapped node | km from TCR (game / official) | Roads | Class |
|---|---|---:|---:|---:|---|---|
| (PNQ) | Punkunnam (junction) | junction 0 = lead end | turnout -75,955.4 (coast) | 2.0 | 2, unchanged | |
| AMLR | Amala Nagar | 4,767.5 | 4,767.5 (12 m south-west of the track) | 7.51 / (7.57) | 1 | `halt` |
| GUV | Guruvayur | 20,210.0 (platform centre) | 19,892.9 | 22.96 / 22.63 (at the node: 22.64) | 3 | `roadside` |

## How Guruvayur trains work

Real trains start at Thrissur or come from Ernakulam and run Thrissur -> Punkunnam -> branch
without reversing (Guruvayur is north-west of Thrissur). Both work in the game: `TCR -> PNQ ->
AMLR -> GUV`, `ERS -> TCR -> GUV` and back (tests and trial). A train that turns round at
Guruvayur as one working needs the reversing work (`docs/reversing.md`, rest/shoranur); today
the arrival stands on its road and the next departure appears on its platform.

The branch is one block section (no crossing loop, as mapped): one train at a time. A train off
the branch is admitted against Punkunnam's roads (`plain_junction`: the halt receives its single
line; Thrissur, 2.6 km on across the main line, gridlocked with a main-line train between).
Trials (`tools/trial_new_lines.gd`): 18 services over all five new lines from 22:00 and 16 over
the branch and the chord every 10 minutes from 08:00 all finish with no event; 24 every 4
minutes (6 Guruvayur trains in 48 minutes, against 7 a day each way in reality) jam Thrissur.

## Laid without corners (6 December, `docs/track-kinks.md`)

The branch's first 300 m were the mapped polyline (corners of up to 4.6 degrees every 45 m);
eased into the curve (7 corners, moved by up to 0.64 m). The lead from the turnout on the Up line
runs into the branch along its own direction (it met it at 1.9 degrees). The line's name, a
road's evidence text and the two Hindi nameboard texts in `lines/guruvayur.json` were garbled
(text encoded three times over): restored ("Punkunnam–Guruvayur", अमला नगर, गुरुवायूर), in the
file and in `tools/maps/guruvayur_line.py`.

## Still departs from the map

| What | Game | Mapped | By |
|---|---|---|---:|
| Crossover's Up-line end | -75,930.4 | -75,933.1 | 2.7 m |
| Crossover's Down-line end | -75,828.2 | -75,796.2 | 32 m (Punkunnam's 1 km game roads) |
| Game tracks at Punkunnam | Down at -5.3 | Down track at -10.1 | 4.8 m (coast axis) |
| The first 100 m of the branch | a lead on the coast axis | the mapped curve | < 1 m at its ends |
| Guruvayur's L fan / single-line split | 19,690 / 19,490 | first L junction 19,676 | 14 m / 186 m |
| Guruvayur road 2 | runs on to the R fan | dead end at 20,196 | 534 m longer |
| Guruvayur platform face 3 | on road 3 | not mapped (Wikipedia: 3 platforms) | reconstructed |
| Guruvayur's 4th track | not built | not mapped | |
| Rail heights | SRTM, grade-limited 1.25% | not published | |
| Station building | `roadside` | "Modern" (Wikipedia) | style only |

## Scenery (`data/routes/kerala_guruvayur/`)

Elevation tiles (4096 m) only where no earlier root has one; scenery tiles (512 m) within 1.7 km
of the branch (paddy and kole wetland, coconut, towns, buildings, roads, streams). Near
Punkunnam a tile here **replaces the `kerala_north` tile of the same key** (`index.json`
`replaces_north_tiles`). The tiles were made from the earlier alignment, whose first 1.5 km lay up
to 112 m from the mapped track; the tile builder (`kerala_route.tiles`) uses the alignment only
to choose tiles within 1.7 km of it, so the tiles cover the mapped branch as they are (no
rebuild needed; a rebuild could add or drop a few tiles at the corridor's edge). **Not
visually checked.**

## Not verified

Rail heights, bridge types (generic deck), the building style, Hindi names (drafts), Malayalam
names (OSM `name:ml`), Amala Nagar's platform side (from the node), Guruvayur's third face. No
pictures of anything.

Sources: OpenStreetMap contributors (ODbL 1.0), Geofabrik Southern Zone extract of 1 October 2026;
SRTM GL1 (NASA/USGS, public domain); the user's route research (`kozhikode-extension.md` 1.4/1.5,
`station-layouts.md`); `C:\w\shared\research\stations.md` section C (Wikipedia, erail.in,
Onmanorama).
