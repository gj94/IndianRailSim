# Into Chennai: land, houses, roads, water

Scenery beside the lines behind the switch `chennai_line` (29 December 2026). With the switch off nothing of this is
opened. Notes for whoever goes on with it.

## Where it is

| what | where | made by |
|---|---|---|
| ground, 759 squares of 4,096 m | `data/routes/kerala_chennai/elevation/` | `chennai_scenery.py built`, `terrain` |
| map tiles of 512 m | `data/routes/kerala_chennai/tiles/` | `chennai_scenery.py read`, `tiles` |
| how dry the country is, coconut | `data/terrain/chennai_country.json` | by hand (assumed, below) |
| the state's border to its north end | `data/terrain/tamil_nadu_chennai.json` | `chennai_scenery.py border` |
| distant hills | `data/terrain/horizon/` | `chennai_scenery.py horizon` |
| rows beside the shared tables | `<table>-chennai.json` next to each | below |
| the reader of those rows | `game/scenery_tables.gd` | |

Set up: `KERALA_ROUTE_CACHE` (map extract, Python packages) and `CHENNAI_SCENERY_WORK` (downloads, work files). Every step can be run
again by itself; `read` takes 15 minutes, all the others seconds to a minute.

## The ground

- SRTM GL1, as everywhere else. All 13 squares were on this PC (downloaded for the line's survey, docs/chennai/map.md).
- Compared with the rails every 100 m over all 17 lines (5,800 places): the rail lies 0.5 m over the ground in the middle, within 3 m at
  98 %. One place is more than 6 m off: 7.0 m at km 0.2 beside Tamaraipadi, in ground that line A already has.
- **Roofs taken off.** The satellite's radar saw the houses: at Egmore it gave 3 to 14 m within 100 m, where the rails and the streets
  lie at about 5 m. Where 8 to 20 % of the land is under roofs the ground is the lower quarter of what lies within 180 m, smoothed.
  Places 8 to 13 m higher than that are hills and stay: the Rock Fort in Trichy (110 m, 32 m over the town),
  St Thomas Mount (76 m), Tirusulam (138 m). The ground at T Nagar now changes 0.03 m from one point to the next (32 m), before 0.74 m.
- Line A's cities (Madurai, Dindigul) still have the roofs in their ground. Not changed here.

## Downloads

All on 29 December 2026, from the publisher, without a login. They lie in `C:\w\appdata\chn-scenery\work\open-map`.

| what | from | licence | credit in the game |
|---|---|---|---|
| Google Open Buildings v3, 4 files, 1.63 GB | storage.googleapis.com/open-buildings-data/v3 | CC BY 4.0 (or ODbL 1.0) | yes, there already |
| Meta/WRI canopy heights v2, parts of 19 files, 0.15 GB | dataforgood-fb-data.s3.amazonaws.com/forests/v2 | CC BY 4.0 | yes, there already |
| Descals coconut map 2020 v1.2, 0.05 GB | zenodo.org/records/8128183 | CC BY 4.0 | yes, there already |
| Google Open Buildings 2.5D Temporal, year 2023, parts of 66 files, 0.54 GB | storage.googleapis.com/open-buildings-temporal-data | CC BY 4.0 | yes, there already |

The loading screen, F1 and the package's licence file name these three already, for the other lines (docs/open-trackside-data.md).
The canopy and height files are sparse: only the blocks beside the line were fetched, so their sums are of this PC's files, not the
publisher's. The sha256 of every file: `docs/chennai/scenery-downloads.sha256`.

## The tiles, and how dense they are

7,922 tiles, 1.7 km either side. Made on the final tracks (0bf2db2d) with the six yards of `lines/chennai.json`: 6 buildings, 7 roads, 3 streams and 23 pieces
of land gave way to their tracks (`YARD_CLEAR`). `tiles --only yards` makes those 27 tiles alone.
35 near Tamaraipadi take the place of line A's; each holds everything the old one had.

| in one tile of 512 m | today, all lines: most / 99 % / 95 % | here: most / 99 % / 95 % |
|---|---|---|
| mapped buildings | 857 / 377 / 201 | 1,202 / 523 / 203 |
| roads | 129 / 65 / 41 | 225 / 77 / 52 |
| km of road | 10.8 / 6.7 / 4.8 | 11.6 / 7.6 / 5.9 |
| KB | 314 / 153 / 84 | 298 / 129 / 61 |

- Roads need no limit: the fullest tile has 7 % more road than the fullest one there is.
- Mapped buildings: only 40 % more in one tile, and next to the line they are not what is drawn: the footprints of Open Buildings take
  their place (docs/open-trackside-data.md). What counts is under "Houses and trees".
- Nothing is thinned out in the tiles.

## Houses and trees

`assets/open_trackside_chennai/` (39 packs, 7,129 tiles, 49.8 MB), as `docs/open-trackside-data.md` tells for the other lines: every
building of Google's footprints, with its measured height where there is one, and trees where the canopy is. Made by
`tools/maps/chennai_trackside.py`, which runs the shared tools with this railway's lines and folder; the packs of today's lines are not touched.
`check` ends with ALL GOOD (nothing on a track, platform or road). On the final tracks: the nearest wall is 4.6 m from a track's middle, the nearest trunk 9.0 m,
the nearest edge of a crown 2.5 m.

    <godot> --headless --path . --script res://tools/open_trackside_tracks.gd -- --out=D/tracks.json      (TRAIN_GAME_CHENNAI_LINE=1)
    python chennai_trackside.py sources fetch|check|clip ...; heights fetch|check ...; packs --jobs=3 ...; check ...

200,385 houses near the line, 910,126 simple ones farther out, 3.74 million trees. **Chennai is not denser than what the game already draws:**

| | today: most / 95 % of tiles under | here: most / 95 % |
|---|---|---|
| houses in one tile | 1,356 / 485 | 1,109 / 521 |
| simple far houses in one tile | 2,241 / 676 | 2,001 / 779 |
| trees in one tile | 11,108 / 5,559 | 9,427 / 4,135 |
| houses in 7 x 7 tiles (what one sees) | 12,711 | 10,425 (Trichy) |
| far houses in 7 x 7 tiles | 40,742 | 39,932 |
| roads in 7 x 7 tiles | 3,957 | 3,374 |

So no limit is set and nothing is thinned out. What is new is that dense tiles follow each other for 60 km; the frame rate there is not
measured (no pictures on this PC).

## Gates and roads

The shared road tools with their own rules, run on this railway's tiles alone. `tools/maps/chennai_roads.py` (Python tools),
`chennai_crossings.gd` and `chennai_works.gd` (Godot tools) only change which tiles are read and where the result goes. A tool whose
text no longer fits stops them. All steps in order, about 25 minutes, with the list of the gates and the wide roads from nothing 45; G is `<godot> --headless --path . --script`, with
`TRAIN_GAME_CHENNAI_LINE=1`, R is `python tools/maps/chennai_roads.py`:

1. `G tools/export_scenery_context.gd`, copy `.local/scenery-context.json` to `.local/scenery-context-all.json`, `R context`, `R water`
2. `G tools/maps/chennai_crossings.gd` (only when the map or the tracks change: the list of the gates), `G tools/maps/chennai_works.gd -- bridges`
3. `R gates`, `R course`, `R heights --cuts`, `R course --cuts`
4. `G tools/maps/chennai_crossings.gd -- --course=.local/road-course-report-chennai.json`, `R gates --cuts`, `R heights`; step 4's first command once more
5. `R bridges`, `R overbridges`, `G tools/maps/chennai_works.gd -- ends`, `R check`

When the map's roads, the tracks or the platforms change: remove `wide_roads`, `added_gates`, `map_gates`, `road-decks`, `crossing-works`, `road-shifts` and `level-crossings`
(`-chennai.json`), do 1 to 4, then `R wide --nodes <map .osm.pbf>`, `R wide <logs of heights>`, `R added`, `R decks`, and 1 to 5 again. The first command of 2 always with
`TRAIN_GAME_NO_ROAD_SHIFTS=1`: the list of the gates is made from the map's own roads. Before all this the houses: `tools/open_trackside_tracks.gd`, `chennai_trackside.py packs`, `check`.

**What depends on the tracks.** Houses and trees (tracks and platforms), gates, road courses and heights, bridges. Signals are asked by none of these steps: the game keeps
plants and houses clear of them when it lays a tile. So a signal that moves needs nothing made again. The last change (0bf2db2d: up to 0.36 m at Beach, signals at Egmore) changed one
house pack and two tiles there; no gate, bridge, course or height of a road came out different.

**How the roads get their heights, and what the Windows build checks.** `road-surfaces-chennai.json` holds the heights,
made by the same `road_surfaces.py` as the shared two and read by `scenery_tables.gd heights()`. `tools/verify-road-surfaces.mjs`, which the
Windows build runs, knows only `road-surfaces.json` and `road-surfaces-extension.json`: **the build does not check these roads.** Their own
check is `R check`: the sha256 of everything they were made from is in the file, and it fails when one has changed. (Hand-over, below.)

What came of it:

- **202 level crossings, 350 whistle boards.** The road of 66 is turned a little to cross more squarely. 17 gates came back when the platforms were moved clear of them
  (VDM, AYR, MPA, SMDM, KLS, TPTN, UKV, KTTR, PMB, ICHG, PEI, NMO, KSGL, KGZ, PTM, OV, TRX); each stands 9.9 m or more from a platform.
- **Five gates are still missing**, the map's crossing being at a platform's end. The road ends on both sides there, as at 39 such places on today's lines.

  | station | road | the crossing lies |
  |---|---|---|
  | MCJ Manjattidal | secondary | at the very corner of the platform, in it |
  | PUG Punggudi | tertiary | 1.7 m from it |
  | TPE Tiruchchirappalli Palakarai | residential | 2.3 m |
  | VKM Venkatesapuram (Katpadi line) | unclassified | 3.8 m |
  | VPJ Vaiyampatti | secondary | 7.9 m |

  A gate needs 4 m to a platform and 12 m to a station's buildings, and may move 30 m along the line for it. So each comes back if the platform is moved or cut by some 20 m.
- **A gate of today's railway whose track is laid anew here** stands in this railway's files too, under the same id and number, and that row holds
  (`scenery_tables.gd gates()`); the old row's road bank goes with it (`add()`). `chennai_crossings.gd` finds them by the height of the rails and
  takes them over (`replaced()`; `-- --replaced` does only this, 5 minutes, then `R heights`). One today: way 796729710 beyond Tamaraipadi, whose
  gate hung 4.8 m over the new rails and whose bank lay up to 2.2 m deep on them. The road heights came out the same to the last piece.
- Pennadam (PNDM) has no gate either, rightly: the state road's bridge beside it (15 m) has taken its place.
- 87 railway bridges with piers and a hollow, 3 roads that go under one deeper than the land lies. The longest span is 55.4 m, in Trichy
  (Karur line over a main road, too aslant for a pier).
- 1,131 roads with a raised part, 116 decks over tracks, 405 places where a road is above a track. No column of
  a pier is nearer to a track than the 2.9 m that `road_bridges.py` asks. The tool counts one pier "in the way": of the Bazulla flyover
  (Kodambakkam), and in the way of a street, not of a track. It is the one at x 425979, z -346263, 191 m from the line: its hammer head
  hangs over the street beside it, its shaft stands 8 cm clear of the tar. It is left. At the tracks that flyover's nearest columns are 4.1 m off.
- A street that ends at the line, and a footpath that the map takes over the tracks at under 20 degrees, stop before their end comes into the ballast
  (`off_the_ballast()` in `chennai_roads.py`, step `course --cuts`; three streets' or paths' ends that were drawn in the ballast are clear of it now). The last metres of a street between two raised roads
  get their height (`short_links()`, step `heights`; 2 places). Both are rules of this railway's own steps; the shared tools are as they were.
- Where the map's road lay on the ballast or at a post it was moved aside where a house left room for it.
- Lake View Road at Mambalam (x 425596, z -345537) does not cross in life, nor in the map: it ends at the Railway Border Road, which runs along
  the west side. The crossing there is the Doraiswamy Subway, 25 m north, which the map has as a tunnel under all the tracks (way 209513213)
  and which the newspapers name as the way through. The game's westernmost track lies some metres west of the map's, on that street corner; so
  the street ends 8 m from its middle. The subway is treated as every tunnel of a road is in this game: not drawn, no gate, nothing over it.
- The state road 27 at Ariyalur (x 302438, z -133225) has its gate 67 m farther along; where the map takes it over the tracks a second time it ends.
- 12 roads near Tamaraipadi stand in both files; they keep line A's heights.
- `tests/test_chennai_works.gd` asks the shared tests' own questions (piers, wires, banks, headroom, gates, courses) with these files in.

**The repository's audits**, on the roads as they are drawn (7,922 tiles, 7.15 million triangles; `G tools/maps/chennai_works.gd -- roads`, then
`R audit <name>`). Line A was put through the same for comparison; two of the four do not pass on either.

| audit | here | line A (Dindigul) |
|---|---|---|
| `road_surfaces`: road in a platform or station, or at a track where it must not be | passes, 4,676 crossings looked at | not run |
| `parallel_roads`: road along a track within 2.75 m | 4 triangles, 0.3 square metres, at two gates | 395 triangles |
| `road_support`: banks and walls under raised roads | none on a track, in a station or at a post. 20 % stand over a lower road beside them, 0.7 % touch a house | 23 %, 0.3 % |
| `road_junctions`: roads that meet at one height | passes: 65 looked at, 2 cm at most | not run |

What is left along a track is the corner of a street at the gate lc:201812:-56745 near Ayyalur (`xz:201816,-56740`) and at lc:391998:-288137 at Karunguzhi: they belong to the crossings.
Before the two rules above it was 78 triangles and 20 square metres at four places, and two roads that met 6.3 m and 2.6 m apart.
`check_road_render_geometry.gd` itself is out of date on this map (it lacks calls that road bridges make since);
`chennai_works.gd` puts them in for its own run, the tool is unchanged.

## Loading, memory and size

Headless on this PC (half the time of the big one or less; no graphics memory in these figures), 29 December 2026:

| | switch off | switch on |
|---|---|---|
| the whole game as it starts: until the loading screen lifts | 59.4 s | 91.0 s |
| memory after 600 frames | 4,158 MB | 4,684 MB |
| scenery alone, Madurai: railway / set up / tiles about the train | 11.9 / 16.8 / 27.3 s | 28.8 / 22.8 / 27.3 s |
| memory there | 2,621 MB | 3,046 MB |
| Trichy Palakkarai: tiles about the train, memory | | 28.0 s, 3,046 MB |
| Kodambakkam | | 18.9 s, 2,924 MB |
| Tambaram, with its yards | | 30.6 s, 3,170 MB |

So the city loads about as fast as Madurai does today, and what is drawn about the train takes 125 MB more at most. Some 30 seconds and 500 MB more
are there wherever the train stands: the longer railway and its tables; most of the time goes into laying out the railway and its trains. (Other work ran on this PC, so
one run differs from the next: in three runs each 59 to 79 s without and 88 to 102 s with it.) Of the memory some 60 MB are the scenery's own tables (road heights 36,
courses and banks 13, the rest 9); the others grow with the railway: tracks, map index, stations.

Files: tiles 109.7 MB, ground 25.3 MB, houses and trees 49.8 MB, gates, bridges and roads 8.8 MB, 647 squares of hills 5.5 MB: 199 MB;
packed for a release less. They are not in a release until `scenery-export.patch` is applied, so one with the switch off does not grow.

## Tests

- 59 older test files of the scenery in one run: 489 passed, none failed, with the switch off and again with it on. (Most of them build the railway
  by `todays_railway()`, which turns this line off, so with it on they show little more than that nothing breaks.)
- `test_chennai_scenery.gd` (9) and `test_chennai_works.gd` (7, asks the older tests' questions with this line built): all pass.
  The yard test asks every track of every yard (3,130 places) for mapped buildings, water and roads, for houses and trees of the packs, and for the ground as drawn, which lies
  0.15 m under the rails everywhere. It fails without the yards, and it failed on the tiles that were made before them (a shed 3.7 m from a track at Tambaram).
- `node tools/verify-road-surfaces.mjs`: both shared road files are current. `test_road_shifts.py`, `test_road_surfaces.py`, and `test_chennai_roads.py` for the two rules of this railway: pass.
- Of the shared data files one is changed: `data/terrain/horizon/index.json`, which has a list `with_lines.chennai_line` more, read with the switch alone.

## Hand-over to the main PC

Three things are left to whoever turns the switch on for a release. None is done here, as each touches a file that is not this piece's:

1. **The export patch.** `git apply docs/chennai/scenery-export.patch`: the new files in `export_presets.cfg` and their licences in
   `tools/build-windows.ps1`. Without it a build has none of this scenery.
2. **The road check in the Windows build.** Beside `node tools/verify-road-surfaces.mjs` in `tools/build-windows.ps1` a line
   `python tools/maps/chennai_roads.py check`: it fails when something the Chennai roads were made from has changed since.
3. **Names.** Done: `game/map_words.gd` names the new lines and places, with the switch on only.

To know besides:

- `game/prepared_scenery.gd` takes a fingerprint of `game/`, `data/terrain/`, `assets/models/scenery/` and `assets/open_trackside/works/`. The new files there
  change it, so prepared scenery is made again at the next build, with the switch off too. The result with the switch off is the same.
- The new `.gd` files have no `.uid` beside them: no editor was started here. The first start of the editor makes them.

## What R137 asks of this line

Read on 29 December 2026 from origin/main ac835dc3 (`docs/walking.md`, `platform-width.md`, `track-edges.md`, `road-shifts.md` and the code they name). A list for
the joining; nothing of it is done. Found by reading and by laying R137's files under this branch's; nothing was run in the joined game.

**Done since, on `next/chn-stations` (`stations.md`): 1 to 6 and 9.** The road chain and the houses were made again on the final tracks (map 2911040b): 202 gates, numbered from 612 on.

**One thing first (cured: `TRAIN_GAME_CHENNAI_LINE=1` now holds): R137's tools do not see this line.** `bake_platform_backs.gd`, `check_station_walk.gd`, `check_station_walk_sight.gd` and the new tests switch the lines
with `todays_railway(false)`, and that turns `chennai_line` off. Each needs `Kerala.chennai_line = true` after it, or it passes without looking at one station here.

**Data to make**

1. **Ways between platforms** (`game/station_walk_links.gd` `HALTS`). 42 of the 96 stations here are halts with two platforms and no row; each would get a foot crossing over the
   rails as a "guess". The map has a footbridge at 20 of them, which need `["bridge", "map"]`: PWU, MMNK, POTI, UPM, TBMS, CMP, PV, TLM, MN, PZA, STM, GDY, SP, XMBM, MKK, NBK, MSC,
   XMS, MPK, MSF (TBMS and NBK also a subway). 22 are for the rule "an express calls: bridge, else crossing": AYR, CII, SMDM, TPTN, UKV, BXS, KTTR, VER, ICHG, PNDM, VRT, NMO, PCLM,
   KSGL, TZD, ACK, PQM, PTM, OV, TRX, VDR, PRGL.
2. **Two footbridges at one station.** Nine mapped footbridges are drawn here already (`road_bridges-chennai.json`): 144 to 192 m from the middle at XMBM, NBK, MSC, MPK, PZA, PV, farther off at
   MBM, MS, UPM. R137 puts its own near the middle. Either is right by itself; whether both should stand is to be decided.
3. **The floor behind outer platforms** (`game/platform_back_table.gd`, made by `bake_platform_backs.gd`). 161 outer faces here, 156 of them 3.4 m wide. Two obstacles:
   - The tool reads roads, water, mapped houses and platform outlines from `data/routes/kerala_coast/tiles` alone. Here they are in `kerala_chennai/tiles`: floors would be laid over roads, and the
     outlines that 30 of these stations have would not be used. (The lines with tiles of their own, line A among them, seem to have the same gap in R137.)
   - It is one table for all lines, and `test_platform_back.gd` counts its rows against the stations. With this line's rows in it the test fails with the switch off: a table beside it, as the others here, or a test that knows.
4. **Places of footbridges** (`PLACES` in `station_platform_civil.gd`) **and houses in their way** (`BUILDINGS_IN_THE_WAY`): from `check_station_walk_sight.gd -- --all`, once 1 is done.

**Steps to run again**

5. **The whole road chain** ("Gates and roads"; 25 minutes, houses and wide roads not needed). Because `road_surfaces.py`, `road_course.py`, `geographic_earthworks.gd` and `station_precinct_plan.gd` have changed
   (`R check` will say so), and because the masts move: they now keep clear of the footbridges and crossings of halts, and the roads keep clear of the masts.
6. **The gates' numbers.** R137's shared file goes to 611, the numbers here begin at 597: 15 are double until `chennai_crossings.gd -- --course=` has run. Part of 5; `test_chennai_scenery.gd` fails until then.
7. **The export patch does not fit R137** (`export_presets.cfg`: two new files in the same line). To be made again; the part for `build-windows.ps1` is unchanged.
8. `tools/prepare_railway.gd`; the build does it.

**Small changes in this line's own tools**

9. The new rule for roads beside water under a railway bridge reads the clear height from the shared `rail_bridges.json`, in `Ground.girders()` of `road_surfaces.py` and in `run()` of `build_rail_bridges.gd`.
   `chennai_roads.py` and `chennai_works.gd` must point both at `rail_bridges-chennai.json`; without it 2.0 m is taken for every bridge here. The game itself reads both.
   The other changes that these two tools make to the shared ones still fit R137's text, and `test_chennai_roads.py` passes with its tools.

**What it assumes, and how it looks here**

10. **A foot crossing** takes the line for a plain double track: exactly two outer platforms, each on its own track. Between Chengalpattu and Beach more tracks run beside the platforms; the way out over those is not thought of.
11. **The edge of the line** (`track_edges.gd`) needs no data: it takes wet or dry from `scenery_regions.gd`, so from `chennai_country.json`, which is assumed. In a city it should be thin; to be seen. To run with the
    switch on: `check_track_edges.gd -- --all` (no plant hides a signal, board or gate) and `check_water_drift.gd -- --all`.
12. **Station building** may now stand right of the line where the outer platform is there; walls, kit and boards are in Tamil by the station's `state`, which is TN here. No data needed.
13. **Glow of towns** goes by the number of platforms, no further than 32 km and eight towns at once. The suburban halts count one by one; Chennai may come out weaker than Madurai. To be seen.
14. **None of the fingerprinted scripts is changed here**, also by R137's longer list; `scenery_tables.gd` still fills the tables from outside.

## To look at on the main PC

Nothing here was seen as a picture: this PC runs the game headless only. Left and right are for a train to Chennai. `look.gd --at=<code>` or
`--at=xz:<x>,<z>`, with `TRAIN_GAME_CHENNAI_LINE=1`.

**Frame rate, the densest first.** Each as `--views=cab,aerial --aa --gpu --drive=20 --speed=60`, against today's densest, Madurai
(`xz:199682,5076`), in the same run. The numbers are houses in 3 x 3 tiles / simple houses in 7 x 7 tiles (Madurai 4,790 / 40,648).

| # | place | at | houses near / far |
|---|---|---|---|
| 1 | Trichy, Palakkarai, 0.5 km towards Trichy Town | `xz:262038,-95692` | 4,554 / 36,162 |
| 2 | Kodambakkam | `xz:425794,-346595` | 3,562 / 38,132 |
| 3 | Chromepet | `xz:416929,-336384` | 3,950 / 31,373 |
| 4 | St Thomas Mount | `xz:422913,-340498` | 4,137 / 28,170 |
| 5 | Chetpet, the most roads (753 in 3 x 3 tiles) | `xz:429568,-349835` | 1,776 / 28,180 |
| 6 | Golden Rock, the most trees (40,956 in 3 x 3 tiles) | `xz:264709,-93696` | 804 / 16,714 |

If one of them is slower than Madurai by more than the driver would see, the four tracks and their trains are the likelier cause than the houses.

**What to look at.**

| place | side | what should be there |
|---|---|---|
| Tamaraipadi, `xz:190464,-48294` | both | the seam with line A: no step in ground, roads or bridge; no line in the fields |
| Trichy Town | left, 0.6 km | the Rock Fort, 32 m over the town. Only the rock as ground: no temple on it |
| Kaveri, `xz:262694,-98681`, and Kollidam, `xz:262620,-102179` | both | long bridges (616 m and 919 m), wide sandy beds, paddy and coconut between them |
| Ariyalur, 0.3 km before the station | both | SH 27: the gate, and the road's dead end beside it |
| Villupuram to Tindivanam | both | paddy, palmyra, tanks; are fields too green or too dry? |
| Palar, `xz:396997,-295462` | both | bridge of 720 m |
| Chengalpattu | both | hills on the left before the station (222 m); Kolavai lake on the right after it, 1.2 km |
| Vandalur | right, from 0.5 km | a wooded hill (161 m) |
| Tirusulam to Pallavaram, `xz:419502,-338916` | both | hills (138 m), houses up to their feet |
| St Thomas Mount | left, 1.6 km | the mount (76 m) |
| Kodambakkam, `xz:425764,-346321` | both | the Bazulla flyover over the four tracks |
| Mambalam, `xz:425596,-345537` | left | Lake View Road ends 8 m before the line |
| Egmore to Beach, `xz:430506,-349996` | both | ground level with the rails, no roof shapes in it |
| Two side streets, `xz:364609,-253584` and `xz:263418,-102463` | | each meets a raised main road at its height, without a step or a hole |

**Yards.** No house, tree, water or road inside, ground level with the rails: Tambaram `xz:414536,-333080` (sheds west, coaches east), Egmore `xz:427830,-349440`,
Beach `xz:432236,-350855`, Chengalpattu `xz:399872,-305494`. The sheds that the map has at Tambaram stood on the tracks and are gone; none is drawn in their place.

**Gates that came back** at the platforms' ends, for instance Padalam `xz:396419,-294936`, Karunguzhi `xz:391998,-288137`, Pullampadi `xz:286106,-109951`: room between gate and platform.

## Left out, and why

- **The MRTS viaduct** (Beach to Park Town, and at St Thomas Mount). The game draws a viaduct only under a road or under tracks of its own
  railway. Showing it needs a new kind of model, or the MRTS as a line. The game lays every railway of the map that it does not build flat on the ground,
  so the MRTS would have run through the streets as a siding: `off_the_ground()` in `chennai_scenery.py` leaves such ways out of the tiles
  (a viaduct of 200 m or more, or a tunnel; 24 ways, 15.6 km). Sidings and the other lines at Chennai Central stay.
- **Tanks.** OpenStreetMap has 421 waters along the line; many of the dry-season tanks between Villupuram and Tambaram are not mapped. None is invented.
- **Temples, the Rock Fort, the Central and Egmore buildings** as models of their own.

## The country (assumed)

`chennai_country.json` says for every kilometre how dry the land is (0 green, 1 dry) and how much coconut its farms have. No
source gives that by the kilometre; it follows the general geography: dry uplands to Trichy; the Kaveri and Kollidam with paddy, banana
and coconut; the dry limestone country of Ariyalur; paddy and tanks from Vriddhachalam to Villupuram; drier with palmyra
to Maduranthakam; the Palar; gardens in Chennai. `game/scenery_regions.gd` and `tools/maps/chennai_trackside.py` read the same file.

## Shared files

The fingerprints in `road-surfaces.json` and `road-surfaces-extension.json` cover 29 scripts and files that read or make roads, among
them `geographic_data.gd`, `road_shifts.gd`, `geographic_road_profiles.gd`, `crossing_banks.gd`, `station_precinct_plan.gd` and
`road_surfaces.py`. An edit to one of them stops the Windows build until the road heights are made again. They matched exactly on
29 December 2026, and none is touched here: `game/scenery_tables.gd` `add()`, called from `coastal_station_sites.gd`, fills their tables
from the files beside them before the first tile is built.
