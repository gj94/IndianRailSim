# Stage A groundwork: line A, Nagercoil Jn – Tirunelveli – Madurai – Dindigul (13 December 2026)

Branch `next/extension` (from `next/long-haul`). The plan is `docs/palakkad-nagercoil-extension.md`
("the research" below); this file is what the repository and the mapped track say about it, what
was done in this phase, and the steps from here. The sections from "Summary" on are the record of
13-14 December and speak of the lines as off by default; since 22 December they are part of the
railway (next section).

## Since 22 December 2026: both lines are part of the railway

- **On by default.** `Kerala.build()` builds line A, line B, the bypass and the five stubs with the
  others. `TRAIN_GAME_DINDIGUL_LINE=0` / `TRAIN_GAME_POLLACHI_LINE=0`, or `Kerala.dindigul_line = false`
  / `Kerala.pollachi_line = false` before the build, leave one out; `Kerala.todays_railway()` (R101's
  map, where every test starts) leaves both out and `todays_railway(false)` has both.
- **No service of the day uses them** (a candidate day with services: section 13)**.** The 458 services keep their names, times, roads and waits; the
  pack was re-signed, not planned afresh (`tools/resign_service_file.gd -- ...
  --marks-without=dindigul_line,pollachi_line`): the platform marks of Nagercoil Jn, Palakkad Jn and
  Podanur Jn lie elsewhere on their roads now, so the stops there moved with them (Palakkad Jn's by
  up to 149 m, the others by up to 93 m). Planned afresh on the larger railway
  (`tools/author_round_the_clock_timetable.gd`, 62 minutes) it is another day: 459 services, 455 of
  them the same ids, 141 on other roads, times up to 70 minutes apart. So `... -- --check` no longer
  prints REPRODUCED for this pack; the next planned day will be made on this railway.
- **The junctions and station plans were mended** (section 9m): `tests/test_track_kinks.gd` surveys
  the whole railway, and with the lines on it found 191 turns over their limits.
- **The ring rule is settled** (sections 5.4 and 6.2 for the fault, 6.3 for the rule).
- **The day on it, and what is worse.** Six full days, native core, no checkpoints, each beside the
  same day on R126 (as booked; K1 held 10, 15, 20 min; M014 and M012 held 10). All finish 458 with no
  events:

  | | R126 | both lines on |
  |---|---|---|
  | **Vande Bharat within 10 min** | **88 to 100%, average 92%** | **75 to 88%, average 79%** |
  | Vande Bharat mean / worst lateness (min) | 1.9 to 3.5 / 8 to 27 | 4.0 to 7.9 / 21 to 34 |
  | Superfast within 20 min | 80 to 86% | 81 to 89% |
  | Mail within 30 min | 94 to 97% | 94 to 99% |
  | Local within 45 min | 99 to 100% | 100% |
  | Longest wait (min) | 33 to 35 | 26 to 31 |

  Two more early holds, run later the same way: M004 held 10 min from 02:30, R126 75%, both lines
  88%; M132 held 10 min from 03:20, R126 94%, both lines 75%. So a Vande Bharat loss is usual here
  but not every day's. With both lines off this code gives 75% on the day as booked and 88% on the
  M132 day, so the order of trains the ring rule changed is part of it even without the lines; how
  much is the rule and how much a timetable tuned on R126 meeting any other order is not shown.
- **V009** is 18 to 45 min late on those eight and on time on R126's eight, always behind local L022
  into Kollam. L022 waits 8 min at Nemom for L021 (R126's M132 day has that too, and V009 is on
  time), is passed by two or three expresses at Varkala, and leaves Paravur, the last loop before
  Kollam, at 10:48 to 10:51 in front of V009. As booked it then stands 12.7 min at Kollam's
  home for the one free Up road, with V009 at the signal behind it. On the M004 day V009 is held
  9 min more at Kollam while L022 clears to the depot, misses its path on the single line and is
  45 min late. What would cure it: keeping a local at the last loop when a Vande Bharat behind it
  would catch it before the next station can take both. **Done on 23 December**: rule
  `vb_not_behind`, V009 on time on all three days run with it (`docs/new-day.md`). On three further days (L059, M047
  and L062 held 10 min before 07:00; no R126 run beside them) V009 is on time and 81 to 94% of
  Vande Bharats are within 10 min.
- **A standstill, found and mended**: the M132 day stood for good at 18:20 between Eraniel and
  Palliyadi. The fault was in the crossing plans, in R126 too (`docs/new-day.md`, "A crossing plan that
  shut its vacater in").
- **Cost**: a full day takes 15% longer to run than on R126 (7,220 against 6,270 s, four pairs side by
  side); the railway takes 6.8 s to build against 3.5 s (1.5 s of it the first automatic-block pass,
  which indexes the routes again for each one it sets); saves are 8% larger.

## State of Stage A (after phase 6, 13 December 2026)

For someone who has seen none of the work below: what exists, how to use it, what is proved,
and what others must decide or do.

**What exists** (everything behind one switch, on by default since 22 December):
- **Line A**, Nagercoil Jn - Tirunelveli - Madurai - Dindigul - Tamaraipadi, 300 km of mapped
  double track with 36 stations (`data/routes/kerala_coast/lines/dindigul.json`, slot 11), its
  two split stretches near Kodaikkanal Road (slots 13, 14), the **Nagercoil bypass** chord
  (Nagercoil Town - line A without Nagercoil Jn, slot 12), and five **stubs** to portals:
  Karur (`@KUTR`), Manamadurai (`@MES`), Tuticorin (`@PYM`), Tiruchendur (`@PCO`), Tenkasi (`@TYT`)
  (slots 15-19). Beyond Dindigul the line leaves the map by `@TMP`.
- **Madurai and Tirunelveli** are laid whole from the mapped track (station plans: every road at
  its mapped length; 565 m trains call there to and from every side); Dindigul's north end is
  laid as mapped. Depots (stabling) at Madurai and Tirunelveli; **none at Dindigul**.
- **Nagercoil Jn** reaches line A from every road and from the Kanniyakumari portal (with line A
  on, its north end gains one crossover; off, it is today's).
- **Scenery**: `data/routes/kerala_dindigul/` (5,267 tiles, 527 elevation tiles, 91 MB), 440
  horizon tiles and 123 level-crossing gate sites, all drawn only with line A on; Tamil Nadu by
  its mapped border (`data/terrain/tamil_nadu.json`).
- **Tools**: `tools/maps/dindigul_line.py` (every step from the OSM extract to the scenery; no
  download needed now), `tools/dindigul_stress_trial.gd` (a two-hour made-up traffic trial).

**How to leave it out**: `Kerala.dindigul_line = false` (sim/layouts/kerala_coast.gd) or the
environment variable `TRAIN_GAME_DINDIGUL_LINE=0`; `Kerala.todays_railway()` has it off.

**What is proved** (headless, tests and trials): with the switch off the full suite gives the
same results as before (the same four old-day failures) and nothing loads, draws or builds
differently; with it on `tests/test_dindigul_line.gd` (11 tests) passes: the line builds,
trains run the whole line both ways, over the bypass, through every portal and every stub with
full-length rakes, every Nagercoil Jn road reaches line A, Madurai and Tirunelveli take 565 m
trains from every side, the planner knows the line, and the Tamil Nadu look follows the border.
The stress trial (21 services, 05:00-07:00 entries) finishes every train with no events, no
stand-off and no wait over 7 min (section 9i). The loader finds ground under the whole line
(3,337 samples, worst 9.3 m from rail).

**What is not built**: line A has **no services in the operating day**; research look data for line A (as Palakkad's
`ghat.json`); a depot at Dindigul; the newer dispatcher rules on `next/vb2` were not tried here.

**For the other PC's lead to decide or do**:
1. **Frames ring rule**: done on 22 December (section 6.3).
2. **Reseal when merged**: the day is unchanged with the switch off, but `kerala_coast.gd`, the
   horizon index and the level-crossing file changed; reseal after merging, and again when line
   A goes into the day (its layout signature differs with the switch on).
3. **Packaging**: the export filter ships `kerala_dindigul/` (91 MB) and the horizon tiles even
   in a build with line A off; decide whether a build without line A leaves them out.
4. **Depot starts** (`sim/depot_starts.gd`, the coordinator's): a scheduled entry's rake now
   reaches line A from any Nagercoil Jn road; no change was needed there.

**What the day's generator needs from line A** (section 9c in full):
- Portal tokens `@TMP` (Chennai and the north), `@KUTR`, `@MES`, `@PYM`, `@PCO`, `@TYT`;
  `@S` (Nagercoil Jn's south portal) only for Kanniyakumari.
- The destination-to-portal table (9c): today's `@S` rows bound elsewhere are re-routed over
  line A, adding up to 300 km: re-plan their times, do not shift them.
- Thiruvananthapuram-side trains to line A run by the **bypass** and call at Nagercoil Town
  (`JUNCTION_LINKS` in `tools/timetables/kerala_overtakes.gd` already knows it), unless booked to
  call at Nagercoil Jn, where they reverse.
- A train starting at Nagercoil Jn for line A may start on any road.
- Trains ending at Madurai or Tirunelveli stable there; **do not end trains at Dindigul** (no
  depot): run them on to `@TMP` or Madurai.

## State of Stage B (after phase 8, 14 December 2026)

**What exists** (`Kerala.pollachi_line`, on by default since 22 December,
`TRAIN_GAME_POLLACHI_LINE=0` leaves it out): line B, Palakkad Jn - Palakkad Town - Pollachi Jn - Palani -
Dindigul Jn (177.6 km, single, 17 stations, 14 crossing stations with their mapped loops), and
Pollachi - Kinathukadavu - Podanur Jn (38.7 km); Pollachi laid whole from the map; Palakkad Jn
and Podanur Jn as mapped (each line runs straight on from a station road's own end); scenery
(`data/routes/kerala_pollachi/`, 57 MB), 63 horizon tiles and 117 level-crossing sites, all only
with the switch on. Independent of line A: alone it ends in a portal beyond Akkaraipatti; with
line A on, it joins Dindigul's north end and the ring closes.

**Proved**: with the switch off nothing changes (full suite, a test); `tests/test_pollachi_line.gd`
(4 tests): it builds alone with its portal and loops; trains run through Palakkad Jn, reverse
there from the Shoranur side, run Podanur - Pollachi - Dindigul and cross on the single line;
with line A on, trains run Palakkad - Dindigul - Madurai and Madurai - Dindigul - Podanur. The
stress trial (both on) finishes all its trains without events. Ground under the whole line.

**Not built**: line B in the day; Palakkad Town's real station node (placed by hand); a second
road at Palakkad Jn for line B (only road 4 reaches it); the Palakkad Town - Parli bypass
(approved, not built).

**For the other PC's lead**: the ring rule for the whole map (with both lines on: Shoranur -
Palakkad - Pollachi - Dindigul - Madurai - Nagercoil - Thiruvananthapuram - Ernakulam - Shoranur)
is done (section 6.3); a reseal after merging; packaging of `kerala_pollachi/` (57 MB) like `kerala_dindigul/`.

**For the day's generator**: Pollachi-line trains start and end on Palakkad Jn's road 4; trains
from the Shoranur side reverse there (`R`), from the Coimbatore side run through; Podanur -
Pollachi trains use Podanur Jn's road 4; Palakkad - Podanur via Pollachi would reverse at
Pollachi; no depot at Dindigul; without line A, `@API` (the portal beyond Akkaraipatti) stands
for Dindigul and beyond.

**Marks.** [M] read from the OSM extract on this PC (Geofabrik southern zone, 1 October 2026,
`southern-zone-261001.osm.pbf`, © OpenStreetMap contributors, ODbL 1.0). [R] read in this
repository. [T] shown by a test or a headless run. [I] inference.

## Summary

- **The mapped route is 292.20 km** from Nagercoil Jn's station node to Dindigul Jn's (official
  291.90 km), 300.78 km to Tamaraipadi, the first station on the Tiruchchirappalli line. **36
  stations and halts** from NCJ to DG inclusive, all within 0.33 km of the research's chainage
  except Sattur (1.02 km). OSM has four the research lacks (Dalapatisamudram, Illavalengal halt,
  Karupatti, Vellodu) and lacks one it has (Kaval Kinaru halt). [M]
- **Double all the way, but not one double line.** Between Vadippatti and Ambaturai the two
  tracks are two single lines on their own alignments, like the Walayar ghat: 3.7 km near
  Vadippatti (up to 177 m apart) and **13.1 km against 9.4 km between Kodaikanal Road and
  Ambaturai (up to 3.4 km apart)**; the long western line is tagged one-way towards Dindigul.
  The research has this stretch as plain double line. For about 70 km between Kovilpatti and
  Tirumangalam the second track is still tagged `railway=construction` (opened 2021-23). [M]
- **Nagercoil (the question the research could not settle from the map):** the Tirunelveli line
  leaves **Nagercoil Jn's north (Thiruvananthapuram-side) throat**, sharing it for 745 m with the
  coast line, on the coast's Down side; the Kanniyakumari line leaves the south end. **The
  bypass is mapped: an 866 m single chord** (official 0.90 km) from the coast line 1.63 km north
  of NCJ's station point to the Tirunelveli line 1.15 km out. The research's reading is right. [M]
- **Every junction's branches leave from the Nagercoil-side end** (Tirunelveli, Vanchi
  Maniyachchi, Madurai), except Dindigul (all three from the north end) and Virudhunagar (both
  branches on plain line 2.5-2.7 km out). Vanchi Maniyachchi has a mapped bypass chord too. [M]
- **The schema can already express every Stage A shape** (a line at NCJ's L throat beside the
  coast's portal, the bypass chord between two cabins, stubs ending in portals, chained stubs,
  a stub against the line's chainage, a plain-line branch off a further line): built and routed
  both ways in `tests/test_extension_shapes.gd` [T]. One gap found and closed: further-line
  stations other than termini could not be depot stations (Madurai, Tirunelveli): line files now
  take `depots` (below) [T].
- **Portals are named by their station** (`<code>_PORTAL_D/U`) and already generic in the sim; the
  day's planner had a fixed table of three. It now also takes `@<code>` for any portal the layout
  has (`kerala_overtakes.portal_of`), with `@N/@S/@C` unchanged [T].
- **Downloads needed** (not fetched): SRTM GL1 N08E077, N09E077, N09E078, N10E078 and N08E078
  (about 50-60 MB). The research's belief that N08E076/N08E077/N09E077 are already here is wrong
  for this PC. Nothing else is missing.
- **Rings:** in a triangle the frames see the far line through its own junction and fold it
  back towards the observer: for a train about to go round by the chord the error is twice the
  distance along the far line (measured at Shoranur: Palakkad Jn seen 11.6 km *behind* a
  northbound train at Thrissur, against 75.2 km ahead by the track). Nagercoil's bypass will do
  the same to line A for every through train calling at Nagercoil Town, so the ring rule
  (design in 6.2, preferred: a train's own calls along its own route) should come **before
  Stage A's day**, not only before Stage B. Pinned by a test meanwhile.

## 1. How a line is added in this repository

Read from `docs/rest-of-map.md`, `docs/palakkad-line.md`, `docs/new-line-dispatch.md`,
`tools/maps/palakkad_line.py`, `branch_common.py`, `kerala_route.py`, `sim/layouts/kerala_coast.gd`,
`sim/line_frames.gd`, `sim/boundary_services.gd` [R].

### The generator (one per line, `tools/maps/<line>_line.py`)

Run with the 64-bit Python 3.12 at `%USERPROFILE%\.pyenv\pyenv-win\versions\3.12.0\python.exe` and
`KERALA_ROUTE_CACHE` pointing at the main checkout's `.local/kerala-route` (PBF, SRTM `.tif`,
and the pinned libraries in its `python` folder: osmium, pyproj 3.8.0, shapely 2.2.0, scipy
1.18.1, numpy 2.5.3, Pillow 12.3.0). **They run here as they are** (checked: every import works;
the extract of the corridor took about two minutes). Intermediate work goes to
`.local/<line>/` (not committed). Steps, as `palakkad_line.py` has them:

| Step | Reads | Writes | Needs |
|---|---|---|---|
| `extract` | the PBF (railway, public_transport) | `.local/<line>/rail_extra.json` | PBF |
| `plan` | the extract | `data/routes/kerala_coast/lines/<id>.json` (alignment, stations, operations with OSM transects, sections, junctions, cabins, terminus, splits, spans, bridges, curves, gradients, speed zones, level crossings, signs), with a self-check | **SRTM** (rail heights) |
| station passes | the line file | the same file (e.g. `palakkad_stations.py`: mapped roles of station roads) | |
| `terrain` | SRTM | `data/routes/kerala_<id>/elevation/` (4096 m tiles, 32 m grid) | **SRTM** |
| `features` | the PBF (land cover, water, roads, buildings) | `.local/<line>/features.json` | PBF |
| `extras` | features | `data/routes/kerala_<id>/<extras>.json` | |
| `tiles` | features | `data/routes/kerala_<id>/tiles/` (512 m), `index.json` | |
| `horizon` | SRTM | `data/terrain/horizon/` (distant relief) | **SRTM** |

Projection: UTM 43N, origin (642000, 1102000) (`kerala_route.xy`); the coast's box stops at
77.60° E, so line A needs its own box, as `palakkad_line.py` has. Madurai is in zone 44; staying
on 43 costs about 1 m in a km of scale (research 6.6) [R/I].

### The game (per line)

1. **Line file** `data/routes/kerala_coast/lines/<id>.json`: schema in `docs/rest-of-map.md`
   ("M0 as built" onwards). Any file under `data/routes/kerala_coast/` un-seals the shipped day
   (`node tools/reseal-day.mjs --check`), so a new line means a re-made day.
2. **Switch** in `sim/layouts/kerala_coast.gd`: an entry in `EXTRA_LINES`, a `static var`, a
   `match` arm in `switch_on()` and a term in `todays_railway()` (four small edits per line; not
   data-driven).
3. **Station overrides** `station_overrides/<code>.json` with `applies_with: [<switch>]` for
   host stations whose throats or yards change (Nagercoil Jn certainly).
4. **Scenery root** `data/routes/kerala_<id>/`: `game/geographic_data.gd` now appends
   `kerala_<line id>` for every built line by itself; `export_presets.cfg`'s `include_filter`
   needs the root's `index.json`, `tiles/*.json` and `elevation/*.bin` (main PC's packaging).
5. **Tamil Nadu look**: `game/scenery_regions.gd` has its own `LINES` table and a straight state
   border at Walayar; line A and a real border (Kanniyakumari district is Tamil Nadu) need adding.
6. **Day**: `tools/timetables/make_long_haul.py` → `kerala_long_haul.gd`; the planner
   `tools/timetables/kerala_overtakes.gd` (station graph, `JUNCTION_LINKS`, portals), then the
   re-make and seal (main PC).
7. **Tests**: a `tests/test_<line>.gd` in the manner of `test_rest_of_map.gd` / `test_branches.gd`.

## 2. What Stage A needs here, concretely

- `tools/maps/dindigul_line.py` (started: `extract`, `survey`): add `plan`, `terrain`, `features`,
  `tiles`, `horizon`, `check`, reusing `palakkad_line.py`'s machinery (routing, U-shift onto the
  right-hand running line, station transects, splits with their own axes, bridge spans, curves).
- Line A `lines/dindigul.json` (id `dindigul`, switch `dindigul_line`, slot 11), `requires: [""]`:
  junction at **NCJ's L throat, lane D** (mapped, section 4.1), stations NCJ … DG … Tamaraipadi,
  `terminus: portal` beyond Tamaraipadi (Tiruchchirappalli, Chennai); **two splits** (section
  4.3), `depots` for Madurai and Tirunelveli; speed 110 km/h (decision 8).
- The bypass `lines/nagercoil_bypass.json` (slot 12): single chord, cabins on the coast and on
  line A (section 4.1).
- Stubs (slots 15 up): Karur at Dindigul's north throat (chained with line B later), Rameswaram
  at Madurai's south throat, Tuticorin at Vanchi Maniyachchi (plain line or the station's south
  throat), Tiruchendur (plain line 1.7 km south of Tirunelveli), Tenkasi at Tirunelveli's south
  throat; optional Bodinayakanur, the two Virudhunagar branches (plain line), the MEJ bypass.
- `station_overrides/NCJ.json` (`applies_with: ["dindigul_line"]`): the junction at the L throat
  with the LD stabling fan kept (`depot_setback`), and the portal's meaning (Kanniyakumari).
- Planner: junction links for the new junctions, portal tokens (`@TMP`, `@KUTR`, ...), and the
  southern services re-routed from `@S` to real stations and the new portals.

Slots: 11 line A, 12 the bypass, 13-14 line A's split legs, 15-21 stubs; line B (Stage B) after
them (it needs only lower slots for the Palakkad line and line A). Every slot is 400 km; the
frame network is a slots² table, fine at 25 slots [R/I].

## 3. The research's [R] claims against this branch

| Claim (research) | On this branch |
|---|---|
| A line must be under 380 km; split at Dindigul | Right. Line A is 300.8 km to Tamaraipadi |
| Frames: fewest links, breadth first, lower slots first; a ring of four axes would see line B through the Palakkad line | Right (`LineFrames.network`) |
| "Junctions sit on double-line throats only", so Pollachi needs a schema change | **Out of date.** Since 5-6 December a junction can stand on a single end (`lane: "M"`, Shoranur's Palakkad leg), in a single end's lead (`anchor: "lead"`) and on plain line (`plain: true`, single leads) |
| Several junctions on one throat lane chain outwards in slot order | Right [T] |
| Portals only at line ends, so each branch is a stub line | Right; the terminus station needs two roads (a crossing station will do [T]) |
| Palakkad Jn: roads 4/5 at +23.1/+28.7 m, a 302 m ladder | Right (`palakkad.json`; ladder 300.7 m by the formula) |
| `docs/palakkad-line-junctions.md`'s "Shoranur to Pollachi is a straight run" is the wrong way round | **The research is right.** Drawn from `rail.json` (1 October): the Pollachi line leaves the west throat heading west, hooks south and back east, so Shoranur-side trains reverse at Palakkad and Coimbatore-side ones run through |
| NCJ: a double-line station with a portal at its far end, `DEPOT_STATIONS` with exits `["RD"]` | Right |
| NCJ 276.71 register km, NJT 5.04 km away | Register right; the game has NJT 4.96 km from NCJ (272 371.7 and 277 328.5) |
| 13 mapped roads at NCJ | 13 rail crossings at the register's transect, yards included; the game builds 6 roads |
| `kerala_network.gd` sends all southern trains out by `NCJ_PORTAL` | That is the old 208-service day (still used by `author_network_timetable.gd` and a test). The shipped long-haul day books them as route waypoint `@S` (24 rows), which is the same portal |
| The day is the 479-service R123 day | On this branch: the long-haul day, 463 services (`docs/long-haul-day.md`), not yet re-sealed |
| Palakkad line 100.77 km | 100.898 km since the 5 December junction re-lay |
| `geographic_data.gd` reads roots from a fixed list | Out of date: it appends `kerala_<id>` per built line |
| Export filter lacks the new roots | Fixed since (`export_presets.cfg` lists palakkad, nilambur, guruvayur); new roots still need adding |
| SRTM N08E076, N08E077, N09E076, N09E077, N10E075-N11E077 already downloaded | **Not on this PC**: N08E076, N08E077 and N09E077 are missing (the coast south of 9° N was built elsewhere) |
| Cabin room `yard_half + 245 m` each side; reversal 15 min for a run-round; a "TN" station style | Right |
| `scenery_regions.gd`: one straight border at Walayar, a fixed list of lines | Right |

## 4. The corridor as mapped

`tools/maps/dindigul_line.py extract` then `survey` → `.local/dindigul/corridor.json` (route,
stations with their transects and platforms, track state by stretch and section, splits,
bridges, level crossings, stubs, the bypasses). The route is the shortest running-track path
NCJ → TEN → MEJ → VPT → MDU → DG → Tamaraipadi (service tracks cost five times); chainage below
is km along it from NCJ's station node. Lateral = metres right of the route.

### 4.1 Stations and halts (km from Nagercoil Jn)

| Code | Station | km | Research km | Δ km | Rail tracks at transect | Platforms mapped |
|---|---|---:|---:|---:|---:|---:|
| NCJ | Nagercoil Jn | 0.00 | 0.00 | 0.00 | 16 (2 main, 4 sidings, 10 yard) | 2 |
| THX | Tovalai (halt) | 9.60 | 9.62 | -0.02 | 2 | 0 |
| AAY | Aralvaymozhi | 12.92 | 12.87 | 0.05 | 5 | 2 |
| NPK | North Panakudi | 23.30 | 23.46 | -0.16 | 3 | 0 |
| — | Kaval Kinaru (halt) | — | 19.41 | — | not mapped | — |
| VLY | Valliyur | 31.22 | 31.16 | 0.06 | 3 | 2 |
| DYS | Dalapatisamudram | 37.95 | — | — | 2 | 0 |
| NNN | Nanguneri | 45.25 | 45.20 | 0.05 | 3 | 2 |
| SGLM | Sengulam | 58.59 | 58.55 | 0.04 | 2 | 0 |
| MP | Melappalaiyam (halt) | 69.76 | 69.69 | 0.06 | 2 | 0 |
| TEN | Tirunelveli Jn | 73.34 | 73.29 | 0.05 | 8 | 3 |
| TAY | Talaiyuthu | 80.14 | 80.09 | 0.05 | 7 | 0 |
| GDN | Gangaikondan | 87.89 | 87.80 | 0.09 | 7 (5 goods sidings) | 0 |
| NRK | Naraikkinar | 95.50 | 95.41 | 0.09 | 3 | 0 |
| MEJ | Vanchi Maniyachchi Jn | 102.29 | 102.19 | 0.10 | 6 | 0 |
| IVL | Illavalengal (halt) | 108.98 | — | — | 2 | 0 |
| KDU | Kadambur | 116.11 | 116.18 | -0.07 | 3 | 0 |
| KPM | Kumarapuram | 128.16 | 128.01 | 0.15 | 3 | 0 |
| CVP | Kovilpatti | 138.45 | 138.49 | -0.04 | 4 | 0 |
| NLL | Nalli | 150.09 | 150.05 | 0.04 | 3 | 0 |
| SRT | Sattur | 159.95 | 160.97 | **-1.02** | 3 | 0 |
| TY | Tulukapatti | 171.44 | 171.35 | 0.09 | 4 | 0 |
| VPT | Virudhunagar Jn | 186.83 | 186.67 | 0.16 | 8 | 2 |
| KGD | Kalligudi | 198.18 | 198.08 | 0.10 | 3 | 0 |
| SVK | Sivarakottai | 203.26 | ~202.97 | 0.29 | **1** (no loop: a block station) | 0 |
| TMQ | Tirumangalam | 212.74 | 212.53 | 0.21 | 5 | 0 |
| TDN | Tirupparankundram | 223.24 | 223.17 | 0.07 | 6 | 3 |
| MDU | Madurai Jn | 230.01 | 229.85 | 0.16 | 11 | 5 |
| KON | Kudal Nagar | 233.86 | 233.60 | 0.26 | 6 | 0 |
| SER | Samayanallur | 242.64 | 242.35 | 0.29 | 5 | 0 |
| SDN | Sholavandan | 251.37 | 251.14 | 0.23 | 5 | 0 |
| KYR | Karupatti | 255.39 | — | — | 2 | 0 |
| VDP | Vadippatti | 259.13 | 258.88 | 0.25 | 5 | 0 |
| KQN | Kodaikanal Road | 270.28 | 269.95 | 0.33 | 6 (the two lines 22-30 m apart) | 0 |
| ABI | Ambaturai | 281.08 | 280.78 | 0.30 | 4 | 3 |
| VO | Vellodu | 287.12 | — | — | 2 | 0 |
| DG | Dindigul Jn | 292.20 | 291.90 | 0.30 | 9 | 4 |
| TMP | Tamaraipadi (Tiruchchirappalli line) | 300.73 | — | — | 5 | 0 |

- Madurai Jn has no station node in the extract; its stop position (local_ref 2, node
  7078542805) stands for it. Its 11 rail tracks agree with the research's 11.
- "Rail tracks at transect" is the widest of seven cross-sections within ±250 m (yards and
  sidings included, ±80 m); the line file's station roads come from a proper transect in `plan`.
  Platforms are mapped at only 10 of 37 stations.
- Two-track halts (THX, DYS, SGLM, MP, IVL, KYR, VO) are crossing-free stops on the double line.

### 4.2 Single or double

`line_state` every 100 m (running tracks within 40 m of the route, a 5-sample majority):

| From – to (km) | Mapped | Note |
|---|---|---|
| 0 – 265.3 | double | except that the second track is tagged `railway=construction` between Kovilpatti and Tirumangalam (138.8 – 217.0 km, with short mapped-double pieces at the stations) and for 0.8 km at 71.8 km (Tirunelveli – Melappalaiyam). The research dates their opening 2021-25, and `operations.json` already treats such stale tags on the coast as double ("Commissioned double line; prior OSM construction classification superseded by dated report"). Recommendation: double, with the construction ways as the second track's geometry |
| 265.3 – 269.0 | **two single lines apart** (split 1) | 3.69 km on the route against 3.76 km, up to 177 m apart, between Vadippatti and Kodaikanal Road |
| 269.0 – 271.1 | double | through Kodaikanal Road, the lines 22-30 m apart at the station |
| 271.1 – 280.5 | **two single lines apart** (split 2) | the eastern (route) line 9.36 km, the western line **13.08 km**, up to **3.43 km** apart, Kodaikanal Road to Ambaturai; the western line's ways are `railway:preferred_direction=forward` towards Dindigul |
| 280.5 – 300.8 | double | Ambaturai – Dindigul – Tamaraipadi |

By section (share of samples, 500 m round the stations left out): every section double, except
VDP–KQN (35% apart) and KQN–ABI (95% apart) as above. **The research calls Dindigul – Madurai
plain double (doubled 2007-10); the map says the climb off the Vaigai valley to Dindigul is two
lines on two alignments, the long one (eased, climbing) used towards Dindigul.** In game lanes
(D = towards Dindigul, rising chainage, left-hand running) the western line is on the D side, so
it would be a split of the D lane, as line B in the Walayar ghat; Kodaikanal Road between them
probably wants its Down roads on the split's axis (`lane_axis`, as Walayar). [M/I]

### 4.3 Junctions as mapped

| Junction | What leaves, where | Game shape [I] |
|---|---|---|
| **Nagercoil Jn** (0.0) | The Tirunelveli line and the coast line leave the **north end**, together for 745 m, then the Tirunelveli line turns right (east) looking outwards: on the coast's Down side. The Kanniyakumari line leaves the **south end** (`Nagercoil - Kanniyakumari mainline`, double). Coast chainage of NCJ's station point 277 328.5 | Line A: junction at NCJ's **L throat, lane D**. The existing NCJ portal (R end) becomes Kanniyakumari only |
| **Nagercoil bypass** | **Single** chord, OSM ways 642058775 (its west end tagged `service=siding`) and 642058776 (`passenger_lines=1`, electrified), **866 m**, from the coast line at coast chainage ≈ 275 699 (1.63 km north of NCJ's station point, 3.33 km from NJT) to the Tirunelveli line 1.15 km from NCJ. NJT → Tovalai: 12.59 km by the bypass, 14.46 km by NCJ (and a reversal) | A chord line between a cabin on the coast (NJT–NCJ, 4.96 km, room enough) and a cabin on line A. The line A cabin must stand about 1.5-2 km out, not 1.15 km (room for line A's own junction turnout and the cabin's throat); say so in the line's doc |
| **Tirunelveli Jn** (73.3) | Both branches at the **south** (Nagercoil) end: the Tenkasi line (single, west, via Tirunelveli Town) leaves 0.69 km south of the station point; the Tiruchendur line (single, east, via Palayankottai) crosses the Thamirabarani on line A's bridge and leaves on the east bank **1.74 km** south | Tenkasi: junction at TEN's L throat. Tiruchendur: a plain-line junction (`plain: true`) south of TEN, or a cabin. Depot station (270 coaches, 3 pit lines) |
| **Vanchi Maniyachchi Jn** (102.3) | The Tuticorin line (double) leaves 1.03 km **south** of the station point, to the east; a **mapped bypass** joins the Tirunelveli side to the Tuticorin line (Naraikkinar → Tuticorin line 11.2 km without MEJ, 13.5 km through it) | Tuticorin stub at MEJ's L throat (double), the MEJ bypass a second chord (optional) |
| **Virudhunagar Jn** (186.8) | Both branches on **plain line**: the Tenkasi line (single, south-west) 2.70 km south, the Manamadurai line (single, east, via Aruppukkottai) 2.47 km north | Plain-line junctions, both optional (few trains) |
| **Madurai Jn** (230.0) | All three at the **south** end: the Virudhunagar line (line A, double, south-west), the Bodinayakanur line (single, west) and the Manamadurai/Rameswaram line (single, east, via Madurai East 3.7 km) within about 1 km of the platforms (from the drawing); the yard and coaching depot lie north-west, beside the north throat | Rameswaram stub at MDU's L throat; Bodi stub optional on the same throat (chained). Depot station (453 coaches, 4 pit lines) |
| **Dindigul Jn** (292.2) | All three at the **north** end: the Palani line (single, line B) 1.13 km, the Karur line (single) 1.29 km north of the station point, both to the west; the Tiruchchirappalli line (double) runs straight on | Line A runs on to Tamaraipadi and a portal; Karur stub at DG's R throat (lane U side), line B chained on the same lane later |

### 4.4 Bridges

129 mapped bridge groups on the route (parallel decks counted once), 17 of them 50 m or more.
OSM gives position and length; span arrangements are not mapped.

| km | Length (m) | Decks mapped | Crosses (OSM water) | Research |
|---:|---:|---:|---|---|
| 231.55 | 339 | 2 | Vaigai | "Vaigai, Kudal Nagar – Madurai, H": right |
| 158.87 | 279 | 1 | Vaippar | "Vaippar just south of Satur, M": right (1.1 km south) |
| 71.90 | 275 | 1 | Thamirabarani | "within 2 km of TEN, M": right (1.4 km south) |
| 90.20 | 236 | 2 | Chittar | research put "possibly the Chittar" between Talaiyuthu and Gangaikondan; it is **between Gangaikondan and Naraikkinar** |
| 168.67 | 169 | 1 | Arjuna | "Kowsika/Arjuna, L": right |
| 267.74 | 123 | 1 | (none mapped) | on split 1's other line |
| 39.42 | 114 | 2 | Nambiyar | right |
| 162.02 | 99 | 1 | Uppodai | |
| 184.43 | 97 | 2 | Kousiga Maga Nadhi | right |
| 1.24 | 90 | 3 | Pazhayar | right (at Nagercoil) |
| 211.43 | 80 | 1 | Therku river | |
| 299.43 | 69 | 2 | river | beyond DG |
| 238.19 | 66 | 2 | canal | |
| 203.46 | 64 | 1 | Gundar | right |

Where only one deck is mapped on a double line (Vaippar, Thamirabarani, Arjuna and most of
Kovilpatti – Tirumangalam) the second line's bridge is either part of a construction-tagged way
or not tagged as a bridge; `plan` should give both tracks the mapped span. [M/I]

### 4.5 Level crossings

131 distinct crossings within 30 m of the route, NCJ to Tamaraipadi (239 OSM nodes, one per
track). Most in the south: NCJ–Tovalai 18 nodes, Dalapatisamudram – Melappalaiyam 41, and
Vadippatti – Kodaikanal Road 15, Ambaturai – Vellodu 14. OSM does not say which are closed or
replaced by bridges (the research: no unmanned crossings remain on broad gauge) [M].

### 4.6 Stubs: first stations

| Junction | Line | First station (for its portal) | Length from the junction station | Mapped |
|---|---|---|---:|---|
| DG | Tiruchchirappalli | Tamaraipadi (TMP) on line A itself; then Vadamadurai | 8.5 km | double |
| DG | Karur | Kulathur (KUTR) | 10.5 km | single |
| DG | Palani (line B) | Akkaraipatti (API) | 10.8 km | single |
| MDU | Manamadurai / Rameswaram | Madurai East (MES) | 3.7 km | single |
| MDU | Bodinayakanur | Nagamalai West (NGMW) | 9.1 km | single |
| VPT | Tenkasi via Sivakasi | Sankaralingapuram (SLGM) | 12.1 km | single |
| VPT | Manamadurai via Aruppukkottai | Aruppukkottai (APK) | 22.4 km | single |
| MEJ | Tuticorin | Pandiyapuram (PYM) | 6.6 km | double |
| TEN | Tiruchendur | Palayankottai (PCO) | 5.5 km | single |
| TEN | Tenkasi | Tirunelveli Town (TYT); Pettai beyond | 2.9 km | single |

### 4.7 Where OSM disagrees with the research

1. Kodaikanal Road – Ambaturai (and 3.7 km near Vadippatti) is two single lines on separate
   alignments, not a plain double line (4.2).
2. Four stations the research lacks (Dalapatisamudram, Illavalengal, Karupatti, Vellodu); Kaval
   Kinaru not mapped; Sattur 1.0 km nearer Nagercoil than the research's "about 310".
3. The Chittar bridge is between Gangaikondan and Naraikkinar, not Talaiyuthu – Gangaikondan.
4. Sivarakottai is mapped as a station with no loop (a block station).
5. Virudhunagar's branches leave on plain line 2.5-2.7 km out, not at the station.
6. Tiruchendur trains share line A's Thamirabarani bridge and leave 1.7 km south of TEN.
7. The bypass at Nagercoil is mapped single; the research did not know.
8. The second line between Kovilpatti and Tirumangalam is still tagged construction (stale).

## 5. Code prerequisites done in this phase (no map data)

### 5.1 Schema shapes (`tests/test_extension_shapes.gd`, fixtures `tests/fixtures/lines/fs*.json`)

Synthetic lines from `make_stage_a_fixture.mjs`, hung off Nagercoil Jn as line A will be:
`fsa` (slot 2, double) from NCJ's L throat, lane D, to a portal beyond SA2; `fsb` the bypass, a
double chord between cabin SB1 on the coast (NJT–NCJ) and SB2 on fsa before its first station;
`fsc` and `fsd` single stubs chained on SA1's R throat lane D, each to a crossing station and a
portal; `fse` a single stub from SA2's L throat against fsa's chainage; `fsf` a plain-line
branch between SA1 and SA2 with its crossover. Checked [T]:

- they build (cabins in their host lines' order, every junction point a switch with its lead as
  the reverse road, fsd chained beyond fsc, NCJ keeps its RD stabling with line A at its L throat);
- every line end without a junction is a portal named `<station>_PORTAL_D/U`, the exit running
  away from its station;
- trains are routed both ways over every junction, the bypass included, and through every portal
  in and out; Nagercoil Town → line A is shorter by the bypass than by reversing at NCJ;
- `neighbour` / `tracks_beyond` stay on their own lines;
- what the frames make of the bypass ring (5.4).

Nothing in the schema had to change for these shapes.

### 5.2 Depot stations on further lines (`depots` in a line file)

Only a further line's terminus could be a depot station (`terminus.depot`); Madurai and
Tirunelveli are mid-line, and further-line double sections never called `_depot_exit` (only
coast sections and termini did). A line file now takes `depots: [{station, exits?}]`: each
station of that line becomes a depot station, its sections' ends get stabling fans as a coast
depot station's do (none where a junction leaves the throat lane without `depot_setback`), and
the groups in `exits` (default all four) get exit signals (`Kerala.along_depots`,
`_section`). Inert without the field: no shipped line file has it, the new code runs only when
one does, and the full suite (with the signature tests) passes [T,
`test_a_depot_station_along_a_further_line`].

### 5.3 Portals

**How they are named today [R]:**
- The sim: `Kerala._boundary` builds `<station>_BOUNDARY_<lane>` / `_NETWORK_<lane>` nodes and the
  portal road `<station>_PORTAL_<lane>` beyond the coast's two end stations and beyond any further
  line's terminus station when `terminus.kind == "portal"`; `w.scenery.network_portals[road] =
  {kind: entry|exit, boundary: "north"|"south", direction, station}`. `sim/boundary_services.gd`
  only reads that table (timing points at portals, retiring a train on its exit road). The
  `boundary` label is written but read nowhere (a further line's portal is always "south").
  The packed day stores each portal call as a stop with `block` = the portal road and
  `boundary` = entry/exit. So **several southern and eastern portals already work in the sim**,
  one per terminus station.
- The day: `make_long_haul.py` writes route rows with waypoints; `@N`, `@S`, `@C` are the
  portals beyond Kozhikode, Nagercoil Jn and Coimbatore Jn, resolved by the planner's fixed
  table `kerala_overtakes.gd PORTALS`. The old 208-service day (`kerala_network.gd`) hard-codes
  `NCJ` and the first station.

**Done:** `kerala_overtakes.portal_of(w, token)`: `@N/@S/@C` as before; `@<code>` is the exit
portal beyond station `<code>` wherever the layout has one, read from `network_portals`; an
unknown token is a planning error ("no portal @X"), where it used to crash on a missing key.
On today's railway `@CLT`, `@NCJ`, `@CBE` give exactly `@N`, `@S`, `@C` [T]. The day itself is
unchanged (it uses only the three old tokens).

**Still to do with line A (specified, not implementable without it):**
1. Line A's portal beyond Tamaraipadi is `TMP_PORTAL_*` (`@TMP`); stubs give `@KUTR` (Karur,
   Erode, Coimbatore via Karur), `@MES` (Manamadurai, Rameswaram), `@PYM` (Tuticorin), `@PCO`
   (Tiruchendur), `@TYT` or `@PEA` (Tenkasi, Sengottai), optionally `@NGMW`, `@SLGM`, `@APK`.
   `@S` (`NCJ_PORTAL_*`) then stands for **Kanniyakumari only**.
2. `make_long_haul.py`: a destination → portal table instead of `@S` for every southern train:
   Kanniyakumari → `@S`; Chennai, Tiruchchirappalli and the north via Trichy → `@TMP`;
   Tuticorin → `@PYM`; Tiruchendur → `@PCO`; Rameswaram → `@MES`; Tenkasi/Sengottai → `@TYT`;
   Coimbatore–Nagercoil (16321/16322, via Karur) → `@KUTR`; Madurai and Tirunelveli trains end
   at MDU and TEN themselves. The planner's routes then run over line A (and the bypass for
   Thiruvananthapuram – Tirunelveli through trains that call at Nagercoil Town).
3. A label for portal stops: today "Continues beyond Tamaraipadi" (the portal's station name). A
   line file's `terminus.towards` copied into `network_portals[road].towards`, and NCJ's
   override giving `towards: "Kanniyakumari"`, would let the planner write "Continues towards
   Tiruchchirappalli". Optional; it is passenger text only.
4. `kerala_overtakes.gd JUNCTION_LINKS` is a fixed table of the planner's links between lines
   (station pairs, metres, speeds, senses). New entries are needed for NCJ–line A, the bypass
   (SB1 → SB2), and each stub; or `_station_graph` derives them from `w.scenery.lines[*].junctions`
   (host station, joining line's first station, `other_s`, throat for the sense). Deriving is
   the generic way; the hand-tuned "as booked" metres of today's links would have to be kept
   where given.
5. The old 208-service day (`kerala_network.gd`) is left as it is (not the shipped day).

### 5.4 The small rings: Shoranur today, Nagercoil with the bypass

`LineFrames.network` gives every pair of axes the route with fewest links. In a triangle (coast,
Palakkad line, Shoranur chord; or coast, line A, bypass) every pair is one link apart, so each
axis is seen from the others **through its own direct link**, and positions are unfolded onto
the observer's axis at that link's point with `|x - point|`. Consequences [R, T]:

- A position on the far line is seen as if the train went through the far line's own junction.
  For a train going round by the chord this is the wrong junction: at Nagercoil, line A leaves
  NCJ's L throat towards Nagercoil Town, so from Nagercoil Town line A's positions are folded
  onto the coast **behind** a Down train that is about to take the bypass onto line A
  (`test_the_bypass_ring_is_seen_through_the_direct_links` pins it: SA1 seen from NJT lies at
  the junction point minus SA1's distance along fsa).
- Shoranur is the same shape: the Palakkad line leaves Shoranur's R throat, the Thrissur side, so
  for a Thrissur → chord → Palakkad train the Palakkad line's positions are folded onto the coast
  on the Thrissur side, behind it. Measured on today's railway: section 7.2.
- The chord itself is seen exactly from both ends (the distances add up to its length) [T].
- Dispatch uses the frames to order trains on different axes (`dispatch_planner`, the forecasts,
  `priority_dispatch`, the overtake solver; 18 calls). **The error is not bounded by the
  triangle's size: it is twice the distance along the far line.** The far line is folded back
  towards the observer, so its near stations look too near and its far ones behind (measured,
  7.2: from Thrissur, northbound by the chord, Mannanur 5.9 km along the Palakkad line looks
  26.8 km ahead against 36.9 km of track, and Palakkad Jn 11.6 km *behind* against 75.2 km
  ahead). It concerns trains on the coast before they enter the chord (all the way from
  Thrissur); on the chord itself both ends are seen exactly. The Shoranur triangle has run
  every day since 5 December and `leg_keep_clear` reads the track, not the frames, so the day
  copes; but at Nagercoil every Thiruvananthapuram – Tirunelveli through train calling at
  Nagercoil Town takes the bypass, and from Nagercoil Town all of line A beyond 3.7 km would
  look behind it. **Recommendation: settle the ring rule (6.2) before Stage A's day is made, not
  only before Stage B.**

## 6. Stage B, analysed only

### 6.1 A junction on a single-line throat (Pollachi)

Pollachi Jn is three single lines (Palakkad, Podanur, Dindigul); line B runs Palakkad → Pollachi
→ Dindigul through it, and the Podanur line joins its Palakkad-side end (no reversal Palakkad ↔
Dindigul or Coimbatore ↔ Dindigul: both enter from the same end). The schema already has the
pieces: `lane: "M"` puts a junction's joint `stem` m beyond the station's single-line node
(`<code>_LM`/`_RM`) and the single section starts at the joint (built for Shoranur's Palakkad
leg); `anchor: "lead"` cuts the turnout into the lead of a single end. So the Podanur stub (or
the whole 39.8 km Podanur – Pollachi line, joining Podanur's road 4 by `anchor: "road"`) should be
expressible without a schema change. Not tried in a fixture in this phase; the first step of
Stage B is a fixture stub on a single-line station's end (`lane: "M"`), built and routed both
ways, as in 5.1. What the dispatcher makes of a single-line station with two single lines on one
end is the real question (`docs/new-line-dispatch.md`: single-line groups are per leg,
`SRR_SRRA_single`/`SRR_VDKS_single`).

### 6.2 The long ring

Line B closes coast – Palakkad line – line B – line A – coast. From the coast near Nagercoil a
position on line B is two links away by the Palakkad line and two by line A; breadth first,
lower slots first takes the Palakkad line (slot 2) — about 600 km round instead of 300. The
research is right about this (read, not run).

**Proposed rule: the shortest way, chosen per query.** For each pair of axes keep every route
with the fewest links *and* the alternative round the ring (all simple routes up to the ring's
length in links, in practice two), and let `seen` take the one whose unfolded distance
`|from - near point| + inner + |x - far point|` is least. Between two routes the choice changes
where the two distances are equal: a line in (from, x), not a threshold on one axis, so it cannot
be compiled into `side()` keys the way the Kottayam rule is. Two consequences:

- `side(frames, from)` (the dispatcher's table key: two observers with the same key see every
  position alike) no longer holds for a ring pair. Either the key gets the ring's crossover
  points on the observer's axis for each target axis's *midpoint* (approximate: exact only for
  the target's middle), or the users of `side` re-check ring pairs. Which users rely on it must
  be read first (`dispatch_forecast_input.gd`, `dispatch_planner.gd`).
- `RailTrack::network_seen` (native, `tools/native/railcore/src/rail_track.cpp`) mirrors the
  packed network; the packing gains a route count per pair and the native code the same
  minimum. `tests/test_several_lines.gd::test_native_frames_agree_with_the_script` and a ring
  fixture (a synthetic four-axis ring: two lines from the coast joined by a third) prove it.

The same rule fixes the small triangles (5.4): Nagercoil Town would see line A through the bypass
(shorter) and Nagercoil Jn's platforms through line A's own junction. It changes the frames of
today's railway at Shoranur, so it changes dispatching there: a new day and a full A/B. That is
why it belongs with Stage B and the frames' owner, not here.

A cheaper alternative, if the minimum per query is too slow: per pair, choose the route by the
observer's position only, at the ring's antipode on the observer's axis (one threshold per ring
pair, compiled like the Kottayam rule's), accepting error only for targets near the far side.

What `side()` keys today (read): `dispatch_forecast_input.train` and `dispatch_prediction`
cache a train's own future calls expressed on its present axis, re-made when the key changes.
For those, the geometric choice is the wrong question anyway: a train's own calls lie on its own
booked route, so the honest distance is the track distance along that route (the sum of the
legs the planner already knows), whichever way round the ring the train goes. A route-aware
expression of a train's own calls would remove the ring from the forecast entirely and leave
the frames for comparing *other* trains, where the shortest-way rule fits. This is the design
to put to the frames' owner first.

### 6.3 The rule as built (22 December 2026)

`sim/line_frames.gd`, mirrored in `RailTrack::network_links` / `network_seen`
(`tools/native/railcore/src/rail_track.cpp`). Not the undirected shortest way of 6.2: that sees a
line beyond a junction by a way no train can run without reversing. Instead **a train does not turn
back at a junction**:

- The route of fewest links stays the choice while a train can run it, unless another way is more
  than 40 km shorter (`WAY_MARGIN`). Where it needs a turn, the shortest way that needs none is taken,
  if it is at most 40 km longer. These ways are worked out once per pair of axes and packed with the
  network; a query reads them. 700 m (`TURN_SLACK`) is allowed for a station's throat.
- A train's own calls are placed along its booked route (`calls_seen`), reversals and rings
  included, whichever way round it goes; `side()` is now only the key of that kept list.
- The Kottayam ring's frames are bit for bit what they were.

Measured against the track with both lines on, over the 13,203 pairs of stations on different axes
with a run between them within 330 km: more than 6 km wrong in 2,894 pairs before, 64 now (the
cabin at Ernakulam's D leg seen from Kayamkulam southwards, 9.3 km; Virudhunagar against Ettimadai and Madukkarai by
an alternative line, 7 km). Tests: `tests/test_line_rings.gd`, `tests/test_extension_shapes.gd`,
`tests/test_several_lines.gd` (script and native agree).

Kept as before: the running directions of trains on different axes are compared as they stand, and
a station a train is not booked to is placed by the frames, not by its booked route.

## 7. Measurements on today's railway

### 7.1 Tests run

Section 9.

### 7.2 The Shoranur ring (frames against the track)

Today's railway with every further line on, `LineFrames.seen` against `RailWorld._stop_distance`
between platform roads (probe script kept in `.local/dindigul/probe_ring.gd`, not committed):

| Train | Frames: distance ahead | Track | Note |
|---|---:|---:|---|
| Thrissur, northbound, by the chord to Mannanur | 26 808 m | 36 873 m | folded: 2 × 5.9 km short |
| Thrissur, northbound, by the chord to Palakkad Jn | **-11 562 m** (behind) | 75 241 m | folded: 2 × 43.5 km short |
| Mannanur, westbound, by the chord to Thrissur | 37 366 m | 36 860 m | direct link: right within 0.5 km |
| Ottappalam, westbound, by the chord to Thrissur | 44 348 m | 43 839 m | right |
| Shoranur Jn to Mannanur | 5 916 m | 6 085 m | right |
| Thrissur to Shoranur Jn (same axis) | 32 724 m | 33 018 m | right |

The fold is one-sided: from the far line looking back at the coast it is right, because the coast
side of the chord and the far line's own junction are near each other; from the coast looking at
the far line it is wrong by twice the distance along it.

## 8. Decisions (research 7.1) and where this plan departs

| # | Decision | Taken | Why |
|---|---|---|---|
| 1 | Route via Pollachi and Dindigul | yes | |
| 2 | Split at Dindigul | yes; line A runs on to Tamaraipadi (8.5 km) for its portal | the Tiruchchirappalli line is double, a natural continuation |
| 3 | Model the reversal at Palakkad Jn | yes (Stage B) | the map confirms Shoranur-side trains reverse |
| 4 | Pollachi: a junction on a single throat | yes, probably without a schema change (6.1) | lane `M` exists |
| 5 | Frames: a ring rule before line B | yes (6.2), Stage B | |
| 6 | Build the Nagercoil bypass | yes, **single** as mapped | |
| 7 | Stubs: Trichy (line A's own end), Karur, Rameswaram, Tuticorin, Tiruchendur; Tenkasi (TEN) probably; Bodi and the Virudhunagar branches optional | yes | |
| 8 | 110 km/h on line A | yes | 130 km/h signalling sanctioned, not commissioned |
| 9 | A real Tamil Nadu border, Kanniyakumari district inside | yes (scenery step) | |
| 10 | Downloads | **five tiles, not two** (section 10) | N08E077 and N09E077 are not on this PC; N08E078 for the Tuticorin stub's terrain |
| new | Kodaikanal Road – Ambaturai as two splits (ghat-style) | **needs the user** | the research says plain double; the map says two alignments up to 3.4 km apart. Recommended: as mapped (the repository's rule), as Walayar |
| new | Second-line ways tagged construction (Kovilpatti – Tirumangalam) | double, construction ways as geometry | the coast's precedent |

## 9. Results of this phase

- `tests/test_extension_shapes.gd`: 7 tests, all pass; with `test_several_lines`,
  `test_rest_of_map`, `test_branches`: 42 passed, 0 failed.
- Full suite (`tools/run-tests-parallel.ps1 -Jobs 4`), before the `depots` change: 2 231
  passed, 4 failed, exactly the four expected for the old day (`test_full_length_trains` ×2,
  `test_operating_days` ×1, `test_service_facts::test_single_line_depot_start`). After it (final
  state of this phase): **2 232 passed, 4 failed**, the same four, in 1 445 s.
- The ring measurement: 7.2.
- Phase 2 (line A built, switch off), full suite: **2 238 passed, 4 failed**: the same four
  old-day failures; the 6 more passes are `test_dindigul_line.gd` (which switches the line on
  itself), in 1 721 s.
- Phase 3 (stubs, switch off), full suite: **2 239 passed, 4 failed**, the same four; the one
  more pass is the stubs' test. With the switch on, `test_dindigul_line.gd`: 7 passed (every
  phase 2 test with line A and its stubs built, and the stubs' trains).
- Phase 4 (mapped ends, all five stubs, the Tamil Nadu look; switch off), full suite: **2 240
  passed, 4 failed**, the same four; the one more pass is the Tamil Nadu look test. With the
  switch on, `test_dindigul_line.gd`: 8 passed.

## 9a. Line A as built (phase 2, 13 December 2026)

The five SRTM tiles were fetched with the user's yes (N08E077, N08E078, N09E077, N09E078,
N10E078, beside the others in the main checkout's `.local/kerala-route`). Line A is built from
the mapped track as far as a line the game loads and runs trains over. **No scenery, terrain
tiles or horizon** (a later CPU job); **the day is unchanged**; the line is behind
`Kerala.dindigul_line`, **off by default** (and off in `todays_railway()` either way;
`TRAIN_GAME_DINDIGUL_LINE=1` turns it on for tools).

### Pipeline

```
set KERALA_ROUTE_CACHE=<main checkout>\.local\kerala-route
python tools/maps/dindigul_line.py extract   # the corridor's railway from the PBF -> .local/dindigul/rail_extra.json
python tools/maps/dindigul_line.py survey    # .local/dindigul/corridor.json (section 4)
python tools/maps/dindigul_line.py plan      # lines/dindigul.json and lines/nagercoil_bypass.json, with a self-check
python tools/maps/dindigul_line.py check     # the self-check again
```

`plan` reuses `palakkad_line.py`'s machinery (Transect, station_roads, throat_extent,
blend_end, rail_profile, spans_on, curves, gradients, check) unchanged; what differs is in
`dindigul_line.py`: the running pair is looked for up to 25 m apart (`PAIR_WIDE`: the
2018-25 doublings laid the second line on its own formation, 10-22 m from the first), and ways
tagged `railway=construction` count as running track (decision taken).

### The line file `lines/dindigul.json` (slot 11, id `dindigul`)

- **299.961 km of axis** from the junction point 769 m out of Nagercoil Jn to the portal 3 km
  beyond Tamaraipadi; the mapped route NCJ - DG is 292.2 km (official 291.90). Rail 14.7 to
  306.3 m from SRTM (pinned to the coast's rail at the junction); steepest 1.27% (1 in 79,
  one stretch, a WARN of the self-check), grade cap 1 in 80.
- **36 stations and halts** (Tovalai ... Dindigul Jn, Tamaraipadi), every one with its roads
  from the mapped cross-section (running lines, loops, platform faces where OSM maps
  platforms, reconstructed faces to the research's count elsewhere; 2 where the research has
  none). Self-check WARNs: Valliyur and Kovilpatti 2 faces against 3 in the research (no
  mapped road has room), Tirupparankundram 3 and Ambaturai 4 against 2 (mapped platforms).
  Madurai 7 faces (4 mapped), Tirunelveli 5 (all mapped), Dindigul 5 (all mapped).
- **Depots**: Tirunelveli and Madurai (`depots`, phase 1's field): 16 stabling roads each,
  exit signals.
- **Two splits** (the D lane, towards Dindigul, on its own mapped alignment; the U line on the
  axis), slots 13 and 14:

  | Split | D line | U line (axis) | Apart up to | Reconstructed ends |
  |---|---:|---:|---:|---|
  | Vadippatti - Kodaikanal Road | 3 610 m | 3 535 m | 176 m | the converge, 411 m, at most 76 m off the mapped line (it rejoins inside Kodaikanal Road's throat) |
  | Kodaikanal Road - Ambaturai | 12 529 m | 8 664 m | 3 427 m | the diverge, 289 m, 50 m off; the converge, 838 m, **185 m off** (the mapped line rejoins inside Ambaturai's throat) |

  Kodaikanal Road stands between the two splits as a double-line station with its mapped
  roads (the lines 21-26 m apart there; no `lane_axis` needed).
- 128 mapped bridges, 97 curves, 131 level crossings (as data; `build_level_crossings.gd
  --new-lines` not run), 110 km/h.
- **The junction at Nagercoil Jn.** The mapped Tirunelveli line leaves the coast's Down track
  745 m out of NCJ, inside the throat the game builds (fan 630 m out, crossovers to about
  890 m). A junction beyond the crossovers (every road reaching it) would have to stand 1.25
  km out, where line A has already turned away north-east: tried first, it needed a
  reconstructed curve of 2.8 km lying up to 721 m off the mapped line. So the junction is
  at **NCJ's Down fan** (`anchor: "fan"`, stem 10 m, as Shoranur's Palakkad junction), its
  lead running to the mapped track 769 m out, 20 m to the side: the axis is the mapped track
  from its first metre. **Consequence: only Nagercoil Jn's Down-side roads (1 and 6 with
  platforms) reach line A**; a train on an Up-side road reaches it only the long way round
  (574 km, measured).

### The bypass `lines/nagercoil_bypass.json` (slot 12, line A's companion)

The mapped chord (OSM 642058775, 642058776), **866 m, single**, between two cabins:
`NBPA` on the coast (Nagercoil Town - Nagercoil Jn), whose R throat's junction point is the
mapped turnout 1.63 km from NCJ's station point (873 m clear of Nagercoil Town's throat), and
`NBPB` on line A at 1 614 m, whose L throat's junction point is the mapped join 367 m along line
A. Nothing reconstructed but the cabins' roads.

### Nagercoil Jn's portal

Unchanged: `NCJ_PORTAL_D/U` beyond the R end. With line A it stands for Kanniyakumari only (the
day's `@S`); line A's own portal is `TMP_PORTAL_D/U` (`@TMP`). With the switch off nothing
changes; with it on, trains run from line A into Nagercoil Jn and out through its portal (A3
below) and in through it onto line A.

### Wiring

- `sim/layouts/kerala_coast.gd`: `EXTRA_LINES.dindigul_line`, the switch, `switch_on`,
  `todays_railway`. Nothing else in `sim/` changed in this phase.
- `sim/boundary_services.gd`: nothing needed (portals are generic, section 5.3).
- `tools/timetables/kerala_overtakes.gd` (minimal, inert unless the line is built):
  `LINE_KMH.dindigul` 110 and `nagercoil_bypass` 50; two `JUNCTION_LINKS`, Nagercoil Jn -
  NBPB (2.4 km, 40 km/h) and NBPA - NBPB (3.1 km, 50 km/h). The planner then routes Nagercoil
  Town - Tovalai by the bypass and Thiruvananthapuram - Dindigul without Nagercoil Jn.
- Not done (scenery phase): `game/scenery_regions.gd` LINES and the Tamil Nadu border, the
  scenery root `data/routes/kerala_dindigul/`, `export_presets.cfg`. Hindi board names are
  OSM's where it has them (11 stations), else empty; Tamil from OSM `name:ta` (22 stations).

### Proof (`tests/test_dindigul_line.gd`, 6 tests)

- The switch is off by default; with every other further line on and it off, no line A
  station or line exists.
- With it on: the lines, 37 stations (with NBPB), NBPA between NJT and NCJ, frames for slots
  11-14, the portals (TMP's the right way), the depots with exit signals, a platform face each
  way at every station.
- Routes both ways: NCJ's Down roads - line A, the bypass (12.6 km Nagercoil Town - Tovalai),
  the whole line through both splits, line A - NCJ's portal, Tamaraipadi's portal out and in.
- The timetable checks' road-level model (`tools/tt_builder/check/network.gd from_world`)
  builds with line A, with runs from its roads both ways and through the bypass cabins.
- **Trains** (Pack with boundary portals, the dispatcher, `Trial.audit`, 9 h from 04:55), all
  finished, **no events, no overspeed**, in 83 s of CPU:
  A1 beyond Tamaraipadi -> Dindigul - Madurai - Tirunelveli - bypass - Nagercoil Town -
  Thiruvananthapuram Central; A2 the reverse to Tamaraipadi's portal; A3 beyond Tamaraipadi ->
  Madurai - Tirunelveli - Nagercoil Jn -> Kanniyakumari (NCJ's portal); A4 Nagercoil Jn ->
  Tirunelveli - Madurai - Dindigul; A5 Dindigul -> Nagercoil Jn. A1 and A2 took the bypass and
  never touched NCJ's roads; A3 and A5 came in by line A's junction.
- The planner: `@TMP`, `@S` unchanged, the bypass and line A routes in its station graph.

**Found in the proof (not fixed, dispatcher owner's):** a service starting at a depot station
comes out of the depot onto "the highest-numbered free passenger platform" (`sim/depot_starts.gd`),
whether or not its next call is reachable from it by a sensible way. At Nagercoil Jn with line A
that put A4 on road 5 (Up side), from where line A is 574 km away round the railway; the test
starts A4 on its booked road instead. Before the day uses Nagercoil Jn - line A starts, the
depot start should prefer platforms from which the next call is reachable (a generic rule; it
would change nothing where every platform reaches every way, as on today's railway, but that
must be proved by a day trial, so it is not done here).

### Where the frames' ring fault bit (section 5.4, 6.2; settled since, section 6.3)

Measured on this line (by the formula of `test_the_bypass_ring_is_seen_through_the_direct_links`):
from Nagercoil Town a Down train about to take the bypass sees Tovalai (8.8 km along line A) at
the junction point minus 8.8 km, i.e. **4.6 km behind it** against 12.6 km ahead by the track,
and Tirunelveli 68 km behind against 76 km ahead. It bites only for trains on the coast between
Nagercoil Town (and further north) and the bypass, looking at trains or stations on line A:
dispatch forecasts across the two axes (which trains are ahead, conflict estimates at the
bypass cabins). On the chord and on line A itself everything is seen through the direct links,
correctly. Line A does not depend on the fix: the trains above ran without events. A busy day
with many through trains Thiruvananthapuram - Tirunelveli over the bypass is where it would show
(holds or route reservations misjudged near NBPA); that is the first thing to watch in the day's
trials, and the design to hand over is in 6.2.

### Effect on the day's seal

`lines/dindigul.json` and `lines/nagercoil_bypass.json` are new files under
`data/routes/kerala_coast/`, and phase 1 changed `sim/layouts/kerala_coast.gd`: both are inputs
of the day's seal (`persistence/prepared_sources.gd collect()`), so this branch un-seals the
shipped day as any line addition does (`docs/palakkad-line.md`, "The prepared day"). The
railway built with the switch off is unchanged (every signature test passes); the main PC's
reseal is needed when this branch is merged, not a re-make.

## 9b. Stub lines (phase 3, 13 December 2026)

`dindigul_line.py plan` now also writes the stubs, each a short line from its junction station
along the mapped branch to the branch's first station and a portal 3 km beyond it, and lists
those it built as line A's `companions` (built with it, behind the same switch
`dindigul_line`; with the switch off no stub exists, so "off = today's railway" needs nothing
more). Slots 15-19.

| Stub (id, slot) | Junction | Leaves line A (mapped) | Game junction | First station, portal | Length | Track | Built |
|---|---|---|---|---|---:|---|---|
| `karur` 15 | Dindigul Jn, R throat, Down lane | 1.30 km north of the station point, west | beyond the crossovers (30 m stem); the mapped branch leaves inside the 1.38 km throat the game builds for Dindigul's seven roads, so the first 926 m are reconstructed (radius 250 m, **up to 216 m off the map**), then the mapped branch | Kulathur (KUTR) at 8.5 km; `@KUTR` | 11.5 km | single; KUTR a crossing station (loop reconstructed where not mapped) | yes |
| `tuticorin` 17 | Vanchi Maniyachchi (laid whole from the map since 22 December, 9m) | 0.42 km south, east | the line's own two tracks onto MEJ's plan; road 4 reaches it | Pandiyapuram (PYM) at 5.5 km; `@PYM` | 8.4 km | double, as mapped | yes |
| `tiruchendur` 18 | Tirunelveli Jn, L throat, Up lane | 1.76 km south, east, after crossing the Thamirabarani on line A's bridge | beyond the crossovers, a 554 m stem (the Up line worked both ways inside the station's limits) and a 100 m lead to the mapped branch | Palayankottai (PCO) at 3.3 km; `@PCO` | 6.3 km | single | yes |
| `manamadurai` 16 | Madurai Jn, L throat | **0.48 km** south, east (it leaves at the platforms' end) | none fits: Madurai's ten roads make a 1.28 km throat in the game, and a junction beyond it would need a reconstruction 1.3 km off the map | Madurai East (MES), `@MES` | - | single | **no** |
| `tenkasi` 19 | Tirunelveli Jn, L throat | **0.71 km** south, west | none fits: inside the 0.86 km throat (fan), and from beyond the crossovers the reconstruction is 607 m off the map | Tirunelveli Town (TYT), `@TYT` | - | single | **no** |

**What the two not built need:** the junction station's end laid as mapped, not from the
game's standard fan and ladder: a mapped `throat` (`docs/rest-of-map.md`, "A station end as
mapped"; Ernakulam Jn's north end) or a station `plan` (Kayamkulam). Both exist in the
builder; each is a station-sized piece of work (1-2 days each, Madurai's being the larger:
ten roads and a coaching depot). The generator reports them and writes `stubs_not_built` into
line A's file with the reason; it builds them unchanged once the junction fits. Until then the
day books Rameswaram, Manamadurai and Tenkasi trains to end at Madurai and Tirunelveli (table
below).

**Stations on the stubs.** A single stub's terminus is a crossing station (a portal needs two
roads): the running track and its mapped loop, or a loop reconstructed 5.3 m to the right where
none is mapped (Kulathur and Palayankottai: say so in `evidence`). Pandiyapuram is on the
double Tuticorin line and has its two mapped running lines.

**A fix this phase found in line A itself.** The proof's first run had a train from the
Tiruchendur portal that could never end at Gangaikondan: the mapped platforms there are on the
Up-side loops only, and a train calls on its own lane's roads. `plan` now gives every lane of
every station a platform face (`lane_faces`: reconstructed on the lane's main where none is
mapped; Gangaikondan, Naraikkinar, Kadambur, Kodaikanal Road and others got one), and the
line's test checks a face on each direction's own lane at every station.

**The MEJ bypass chord: not worth building now.** It lets Tirunelveli - Tuticorin trains avoid
reversing at Vanchi Maniyachchi. The day has none (Tuticorin's trains run to and from Madurai
and beyond, which use MEJ itself), it would close a third triangle with the frames' ring fault
(5.4, 6.2), and the Tuticorin stub's junction is at MEJ's Up fan, so the chord would need its
own cabin on the stub and one on line A south of MEJ. Build it with the ring rule, if a
Tirunelveli - Tuticorin service is wanted.

**Proof** (`tests/test_dindigul_line.gd::test_stub_lines_have_portals_and_trains_run_through_them_both_ways`):
for each built stub, `portal_of(@KUTR / @PYM / @PCO)` gives the station and its exit direction,
and two trains run by the dispatcher without events or overspeed: one from the line A station
before the junction (the first with signals) through the junction station and the stub's
station out through the portal, and one in through the portal to that line A station.

## 9c. The day's destinations and their portals (specification for make_long_haul.py)

For the timetable generator, when line A goes into the day (not done: the generator is not
changed). A row's far end, as the long-haul day names it (`origin`/`destination` beyond the
map), picks the portal token its route row starts or ends with; the route's waypoints between
come from the planner's station graph (line A, the bypass, the stubs).

| Far end (journey name) | Leaves the map by | Token | Route on the map | Note |
|---|---|---|---|---|
| Chennai (Egmore, Central), Tambaram, Tiruchchirappalli, Villupuram, Puducherry, Karaikal, Thanjavur, Velankanni, Howrah, Shalimar, Bhubaneswar, Hyderabad, the north via Chennai | past Dindigul, beyond Tamaraipadi | `@TMP` | line A, Dindigul - Madurai - Tirunelveli - (bypass, calling at Nagercoil Town, or Nagercoil Jn) | the Ananthapuri, Guruvayur - Chennai, Kanniyakumari - Chennai expresses |
| Karur, Erode, Salem, Tiruppur, Coimbatore (via Karur), Bengaluru via Salem | past Dindigul, the Karur line | `@KUTR` | line A to Dindigul, the Karur stub | 16321/16322 Coimbatore - Nagercoil |
| Rameswaram, Manamadurai, Ramanathapuram, Karaikkudi | at Madurai, by Madurai East | `@MES` | line A to Madurai, the Manamadurai stub | built (phase 4); full-length trains call at Madurai's east-side roads (9g) |
| Tuticorin (Thoothukudi) | at Vanchi Maniyachchi | `@PYM` | line A to Vanchi Maniyachchi, the Tuticorin stub | trains from the north reverse nowhere (they come from Madurai); Tirunelveli - Tuticorin would reverse at MEJ (no bypass) |
| Tiruchendur | at Tirunelveli | `@PCO` | line A to Tirunelveli, the Tiruchendur stub | 16731/16732 Palakkad - Tiruchendur (Stage B), Tirunelveli - Tiruchendur passengers |
| Tenkasi, Sengottai, Punalur via Tenkasi | at Tirunelveli | `@TYT` | line A to Tirunelveli, the Tenkasi stub | built (phase 4); full-length since phase 6 (9i) |
| Kanniyakumari | at Nagercoil Jn, the south end | `@S` (`NCJ_PORTAL`) | coast to Nagercoil Jn, or line A into Nagercoil Jn and on (any road since phase 6) | unchanged from today, but **only** Kanniyakumari |
| Madurai, Tirunelveli (as destinations) | not a portal | `MDU`, `TEN` | they end on the map, at the depot stations | today they leave by `@S` |
| Virudhunagar, Sivakasi, Rajapalayam, Aruppukkottai | not a portal (no stub) | `VPT` | end at Virudhunagar Jn | stubs optional (plan 4.6) |
| Palakkad, Pollachi, Palani via Dindigul | Stage B | - | - | line B |

Rules the generator should keep:

1. Today's `@S` rows whose far end is not Kanniyakumari are re-routed by this table; their
   on-map part grows by up to 300 km, so their times move by hours. Re-plan, do not shift.
2. A Thiruvananthapuram-side train to any line A destination runs by the bypass and calls at
   Nagercoil Town (the real practice, plan 5.1), unless it is booked to call at Nagercoil Jn,
   where it reverses (`NCJ!`: it arrives on a Down road and leaves by the Down fan junction).
3. A train that starts at Nagercoil Jn for line A may start on any road: since phase 6 every
   road reaches line A (9i). (Before, only the Down-side roads 1 and 6 did.)
4. Madurai and Tirunelveli are depot stations (16 stabling roads each, exit signals): trains
   that end there stable there.
5. Dindigul has no depot (few trains really end there): the day should not end trains at
   Dindigul, or should send their rakes on (beyond Tamaraipadi, `@TMP`, or to Madurai).

## 9d. Scenery and terrain for line A: a dry run (nothing run)

What `palakkad_line.py` did for its 101 km, scaled to line A (300 km of axis, 16 km of split
legs) and the three stubs (26 km), and what is still to write.

**Still to write before running (about 1 day of code):** `dindigul_line.py terrain`, `features`,
`tiles`, `horizon` (and `extras` if line A gets look data: the Muppandal turbines, the
Aralvaimozhi gap). `palakkad_line.py`'s steps are bound to its own paths (`LINE`, `WORK`,
`SCENERY`, the ghat's legs, `kerala_north` overlap): they port by parameterising those (the
corridor is line A's axis, its two split legs and the stubs; the overlap check is against
`kerala_coast`'s own tiles near Nagercoil, which line A's root must then carry, as the Palakkad
root does for `kerala_north` near Shoranur). The scenery root is `data/routes/kerala_dindigul/`
(`game/geographic_data.gd` appends `kerala_<line id>` for every built line; for the stubs and
the bypass it looks for `kerala_karur/` and so on and skips a root without `index.json`, so
their corridors belong in line A's root).

**Commands** (in order; KERALA_ROUTE_CACHE set as for `plan`):

```
python tools/maps/dindigul_line.py terrain    # 4096 m elevation tiles, 11 km either side
python tools/maps/dindigul_line.py features   # OSM land cover, water, roads, buildings over the 1.8 km corridor (heavy)
python tools/maps/dindigul_line.py tiles      # 512 m scenery tiles
python tools/maps/dindigul_line.py horizon    # missing distant-relief tiles (data/terrain/horizon)
tools/maps/build_level_crossings.gd --new-lines   (Godot, headless)
```

**Expected sizes** (Palakkad line: 1,683 scenery tiles, 40 MB; 154 elevation tiles of its own,
5.5 MB, plus 39 keys shared; for about 101 km of axis plus 22 km of split legs):

| Output | Line A + stubs (342 km of corridor) | Disk |
|---|---:|---:|
| Scenery tiles (512 m) | about 4,700-5,700 (13.7-16.7 per km; fewer where the corridor overlaps the coast's near Nagercoil) | 110-140 MB |
| Elevation tiles (4096 m, 32 m grid) | about 450-650 new keys | 16-24 MB |
| Horizon tiles (`data/terrain/horizon`, 926 today, 12 MB) | a few hundred new (the Palani hills, Sirumalai, the Mahendragiri range, the Aralvaimozhi gap) | 4-8 MB |
| `.local/dindigul/features.json` (work file, not committed) | | 0.5-1.5 GB |

About 130-170 MB more in the repository; the packaged game grows by about the same.

**CPU** (estimates, not measured; Palakkad's run times were not recorded): every step is one
Python process (no multiprocessing in the generators), so the 16 cores do not help unless the
steps are parallelised by tile range.
- `features`: one pass over the 558 MB PBF with areas, single-threaded: about 20-40 min, peak
  RAM a few GB.
- `tiles`: about 0.3-0.6 s a tile single-threaded: 0.5-1 h for 5,000 tiles.
- `terrain` and `horizon`: minutes each (the SRTM tiles load into about 1.2 GB of RAM).
- Total about 1-2 h single-threaded; not a night. Split by tile range over 4 processes (the
  4-Godot-process limit does not apply to Python, but other sandboxes share the PC): under an
  hour. The heavy-step lock (`C:\w\locks\heavy`, docs/rest-of-map.md) applies to `features`
  and `tiles`.

**Export filter** (`export_presets.cfg`, main PC's packaging; `docs/map-edges.md`): add
`data/routes/kerala_dindigul/index.json,data/routes/kerala_dindigul/tiles/*.json,data/routes/kerala_dindigul/elevation/*.bin`
(and the line A extras file if one is written). The line files themselves are already covered
by `data/routes/kerala_coast/lines/*.json`. Without the elevation `.bin`s the packaged ground
falls back to the horizon's 128 m grid (no walls since R107's fallback, but coarse).

**Also with the scenery:** `game/scenery_regions.gd` LINES gets `dindigul` (and the stubs), and
a Tamil Nadu border polygon replacing the straight Walayar line, with Kanniyakumari district
inside; Hindi board names for the 25 stations OSM lacks them for.

## 9e. Scenery steps, the Tamil Nadu look, the export filter (phase 4, 13 December 2026)

### The scenery steps (code only; nothing generated is committed)

`tools/maps/dindigul_line.py` now has `terrain`, `features`, `tiles`, `index`, `horizon` and
`scenery-check`: `palakkad_line.py`'s steps for line A's root `data/routes/kerala_dindigul/`,
whose corridor is line A's axis, its two split legs **and every companion** (the bypass and
the five stubs: the game reads `kerala_<line id>/` for each built line and skips a root without
`index.json`, so their corridors belong here). Near Nagercoil the root's tiles replace the
coast's tiles of the same key, so they carry the coast's corridor too (`index.json`
`replaces_kerala_coast_tiles`), as the Palakkad root does for `kerala_north` near Shoranur.
Options: `--root` (a scratch folder for trials), `--work`, `--upto KM` (only the corridor
within 6 km of line A's first KM km), `--part I --parts N` for the tiles; `index --parts N`
gathers them. SRTM is read only for the tiles a step needs (`LazyElevation`), so four tile
processes do not each hold 1.2 GB.

**Proved on a short stretch** (Nagercoil Jn - Tovalai with the bypass and the coast beside it,
`--upto 10`, into `.local/dindigul/scratch`; nothing committed):

| Step | Output | Time (measured, this PC) |
|---|---|---|
| `terrain` | 15 new elevation tiles (36 keys already in other roots) | 1.2-2 s |
| `features` | 23,648 buildings, 2,679 roads, 156 land, 113 water, 70 streams, 71 rails, 5 platforms, 518 points | **609 s**: one pass over the whole 558 MB PBF with areas; the corridor's size changes only the output |
| `tiles` | 290 scenery tiles, 8.3 MB | 3.4 s in one process (four parts: 3 s with start-up) |
| `index` | `index.json` (290 tiles, 65 replacing the coast's, 15 elevation) | < 1 s |
| `horizon` | 16 new distant-relief tiles (into a scratch copy of the index) | about 2 s |
| `scenery-check` | OK: every tile file well formed (origin, 4,096-byte mask), every elevation file 4 + 129 x 129 x 2 bytes, no 512 m key within 1,150 m and no 4,096 m key within 2.6 km of any axis without data | < 1 s |

**The game reads it** (copied into `data/routes/kerala_dindigul/` for one headless run, then
removed): with line A on, `GeoData` lists the root, all 46 sampled tiles along line A's first
9 km come from it, and the ground there is within 9.1 m of the line's rail heights.

**Full generation** (the user is asked first; Git Bash, from the sandbox):

```
export KERALA_ROUTE_CACHE='<the checkout with the raw downloads>/.local/kerala-route' PYTHONIOENCODING=utf-8
PY=python   # 3.12
$PY tools/maps/dindigul_line.py terrain
$PY tools/maps/dindigul_line.py features
for k in 0 1 2 3; do $PY tools/maps/dindigul_line.py tiles --part $k --parts 4 > .local/dindigul/tiles$k.log 2>&1 & done; wait
$PY tools/maps/dindigul_line.py index --parts 4
$PY tools/maps/dindigul_line.py horizon
$PY tools/maps/dindigul_line.py scenery-check
```

**Estimate from the measured run** (the short run covered about 10.5 km of track and 6 km of
the coast beside it; the full corridor is 300 km of line A, 16 km of split legs, 0.9 km of
bypass and 40 km of stubs):
- `features`: one PBF pass, about 10 min, plus clipping about 30 times the features: **15-25
  min**, a few GB of RAM (one process: osmium's pass is not split).
- `tiles`: about 85 tiles a second in one process here: 5,000-6,000 tiles **1-2 min** in one
  process (towns like Madurai and Tirunelveli are denser than Nagercoil's outskirts; allow 5).
- `terrain`: 450-650 tiles, **under a minute**; `horizon`: a few hundred tiles, **about a minute**.
- **Total: about 20-30 min**, nearly all of it the one `features` pass; the 4-process split
  only matters for `tiles` and is offered for safety, not need. Not a night of CPU.
- **Disk:** scenery tiles about 29 KB each (measured) x 5,000-6,000 = **145-175 MB**;
  elevation 36 KB each x 450-650 = 16-24 MB; horizon about 5 MB; the work file
  `.local/dindigul/features.json` about 0.3 GB (not committed).

### The Tamil Nadu look and its border

- `tools/maps/dindigul_line.py border` writes `data/terrain/tamil_nadu.json` (committed, 62 KB):
  Tamil Nadu as OSM maps it (boundary=administrative, admin_level=4), clipped to lon 75.4-78.6,
  lat 7.9-11.9, simplified to 30 m, in game x/z (2 rings, 3,139 points; 23 s).
- `game/scenery_regions.gd`: `LINES` gains `dindigul` (its companions' axes are added with
  it); **with line A built** `tamil_nadu()` and `sample().tn` come from that border (sampled
  on a 250 m lattice and blended between, cached; thread-safe under its own lock) instead of
  the straight line at Walayar, everywhere on the map, not only beside the new lines; off the
  new lines `sample()` gives the state's look (`tn`, `country`: signs, houses, road users) but
  not the lines' dry country (`east`).
- **With the switch off nothing changes**: the border file is not read, the regions are built
  from the same lines as before, and the test pins Nagercoil Town, Nagercoil Jn and
  Thiruvananthapuram at 0.
- **What changes with it on, on the existing map** (not silent, so listed): Kanniyakumari
  district takes the Tamil Nadu look: on the coast from the Kerala border (between Parassala
  and Kuzhithurai) to Nagercoil Jn, i.e. Kuzhithurai, Eraniel, Palliyadi, Viranialur, Nagercoil
  Town and Nagercoil Jn get Tamil Nadu houses, signs and road users. The stations themselves
  keep their buildings: `kerala_station_building.gd` asks the station's `state` first, and the
  coast's stations are `KL` in the data (a data change for the look phase, if wanted). Beyond
  Walayar the border is the real one instead of a straight line (a few hundred metres'
  difference at most). The coast's flora stays green: `east` (the dry country) is not raised
  off the new lines.

### The export filter

`export_presets.cfg` `include_filter` gains `data/routes/kerala_dindigul/index.json`,
`data/routes/kerala_dindigul/tiles/*.json`, `data/routes/kerala_dindigul/elevation/*.bin` and
`data/terrain/tamil_nadu.json`. With line A off nothing new is read; the root does not exist
until the full generation, so today's packages are unchanged.

## 9f. Madurai, Tirunelveli and Dindigul ends laid as mapped; all five stubs (phase 4)

- **Station points.** Line A's stations now stand at the middle of their mapped platforms
  where OSM maps platforms (the game centres roads and platforms on the station point; OSM's
  station node at Tirunelveli is at the platforms' south end): Tirunelveli moved 318 m,
  Dindigul 303 m, Nanguneri 226 m, Virudhunagar 158 m, Tirupparankundram 145 m, others less.
- **`mapped_throat`** (new, generic): a station end laid from the mapped track in the `throat`
  form `Kerala._mapped_throat` reads (as Ernakulam Jn's north end): from each road's own track
  IN m out, the shortest ways over the mapped track (never doubling back through a turnout) to
  the two running lines OUT m out and to the branch; their union cut at turnouts and every
  120 m; switches from the geometry (the trunk is the track the other two leave from, the
  normal the straighter); the branch's turnout is the stub's joint (`<code>_<tag>J`, its lead
  the junction's `<code>_<tag>LEAD`); each road begins at its own track's start, or at the free
  node nearest its lateral where several roads share one (a node holds three tracks at most).
  Where some roads reach only one running line over the mapped track (the crossovers between
  the two sides are not mapped inside the window), the game's standard pair of crossovers is
  added beyond the mapped end, so every road reaches both lines; the throat records them
  (`crossovers_added`).
- **Builder:** a line file's `throat` chainages are line-local like everything else in it
  (`_merge_extras` adds the base); and a precision fix that matters at slot 11:
  `Kerala._step` replaces `smoothstep(a, b, s)` in the block law and the lateral ease, because
  Godot's smoothstep takes two ends closer than a relative 1e-5 for one point (44 m at line A's
  4,400 km), so short throat pieces got slopes of thousands and 36 km of track. Today's and the
  all-on railway's signatures are unchanged (their tests pass).
- **Laid as mapped:** Madurai's south end (25 nodes, 25 tracks, 13 switches; the two sides
  meet only through the added crossovers), Tirunelveli's south end (14 nodes, 15 tracks, 9
  switches; added crossovers), Dindigul's north end (20 nodes, 22 tracks, 14 switches; every
  road reaches both lines over the mapped track). Every road of the three stations reaches the
  next station both ways by the expected distance (probe: Madurai to Tirupparankundram
  6.96 km from every road).
- **All five stubs are built**: Karur (Dindigul's mapped north end, joint 775 m out, no
  reconstruction now), Manamadurai (Madurai's mapped south end, joint 557 m out, 6.1 km to a
  portal beyond Madurai East), Tuticorin, Tiruchendur, Tenkasi (Tirunelveli's mapped south end,
  joint 566 m out, 5.6 km to a portal beyond Tirunelveli Town). Portal tokens `@KUTR`, `@MES`,
  `@PYM`, `@PCO`, `@TYT`.
- **Known short of the real thing: Madurai's east-side roads.** The roads that reach the
  Manamadurai stub over the mapped south end (roads 1-5) begin 200-280 m south of the station
  point, where their tracks meet the ladder; the game keeps a road's middle at the station
  point, so they end as far short of the north end and are 400-560 m long, and with starters
  210 m in from each end they hold no train. So a train cannot yet call at Madurai on its way
  to or from the Manamadurai stub; the stub's own trial trains run between Madurai East and its
  portal. The fix is Madurai laid as a whole station plan (`plan`, as Kayamkulam: its ten roads
  of real length and both ends as mapped), about 1-2 days. The west-side roads (6-10, up to 997
  m) and Dindigul's and Tirunelveli's roads (731-1,198 m) are long enough.
- **Proof** (`tests/test_dindigul_line.gd`): the phase 2 trains (the whole line both ways,
  over the bypass, beyond Tamaraipadi to Thiruvananthapuram, to Kanniyakumari) still run
  without events with the mapped ends; each stub's portal token; trial trains out through each
  stub's portal and in, without events (through Dindigul, Vanchi Maniyachchi and Tirunelveli;
  the Manamadurai stub's from Madurai East, above); the Tamil Nadu look test.

## 9g. Madurai laid whole from the map (phase 5)

- **`station_plan`** (new, generic, `tools/maps/dindigul_line.py`; `STATION_PLANS` names the
  stations): a station laid whole from the mapped track in Kayamkulam's `plan` form
  (`Kerala._plan_station`), from L_OUT m before the station point to R_OUT m beyond it
  (Madurai: 1,000 m each way).
  - Each road's own track: from its mapped way at the station point straight on to its mapped
    platform's ends (a turnout inside the platform, a mid-platform crossover, is left out);
    from there the shortest ways over the mapped track (never doubling back through a turnout,
    never over another road's platform) to the two running lines at each end and to the branch.
  - The running lines at each end are the pair of mapped main-line ways nearest one track
    spacing apart there; the branch's end is the first node of its mapped path 20 m clear of
    the running lines, beyond the platforms (Madurai: 557 m south, 34 m east), and the branch's
    track ends there on the stub's axis (`line_end`; the stub's junction is `kind: "plan"`, its
    single track's end node `M`).
  - The union is cut at turnouts into tracks (the straightest way on through each turnout) and
    crossovers (short diagonals whose two ends stand on a track running through; any other is a
    track piece). A road is the piece between the turnouts beyond its platform's ends; its
    platform is the mapped one (`platform_span`), its starters 80 m in, every switch's clearance
    70 m.
  - A road that reaches nothing at one end over the mapped track is left out (`roads_left_out`).
    Where some roads reach only one running line at an end (the crossovers between the two sides
    are not mapped), a pair of crossovers (one each way) is added between the running lines
    beyond the first mapped turnout (`added_crossovers`), as the reconstructed stations' are.
  - `_merge_extras` makes the plan's chainages absolute, as the throat's; a `kind: "plan"`
    junction may name one node (`M`) for a single line.
- **Madurai as laid**: 10 tracks, 1 mapped crossover and 2 added at the south end (mapped south
  of the platforms the two sides meet only beyond 1.6 km, if at all), 8 roads of the 10:
  | Road | Length | Between starters | Reaches |
  |---|---|---|---|
  | 1 (Down main, no platform) | 759 m | (no face) | all three sides |
  | 2 | 842 m | 666 m | Tirunelveli, Dindigul, Manamadurai |
  | 3 | 1,014 m | 694 m | all three |
  | 4 | 1,153 m | 727 m | all three |
  | 5 | 762 m | 590 m | all three |
  | 6 (no platform) | 1,227 m | (no face) | Tirunelveli, Dindigul |
  | 7, 8 | 651, 654 m | 448, 451 m | Tirunelveli, Dindigul |
  Roads 9 and 10 (the westernmost) are left out: mapped, they join road 8's track inside its
  platform on the north side, so they have no way out of their own there. The Manamadurai
  branch is reached from roads 1-5 (east side) only: it leaves the Up line inside the station,
  south of the platforms, and the west side reaches the Up line only by the added crossovers
  further out, which would be a reversal.
- So a full-length train (565 m) calls at Madurai on roads 2-5 to and from Tirunelveli's side,
  Dindigul's side and the Manamadurai stub (`test_madurai_is_laid_whole_and_full_length_trains_call_from_every_side`),
  and the stub trial trains now run through Madurai from Koodal Nagar with full-length rakes.
- **Tirunelveli** tried the same way (`STATION_PLANS['TEN']`) and left as its mapped south end:
  over the mapped track no road reaches the Tenkasi branch inside 1 km of the station, road 1
  reaches nothing at the north end, road 5's way runs into road 4's inside its platform, and
  the north end has 91 m between the last mapped turnout and 1 km out (the crossovers need
  330 m; at 1.4 km it lays 3 roads). Roads 1 and 3 there still reach the lines only by the
  throat's added crossovers; the Tenkasi trains need roads 4-5 (731 m, about 300 m between
  starters), so the stub test runs eight-car sets there. Laying Tirunelveli whole needs the
  branch found by its own mapped way rather than the routed path, and a way for roads that share
  a way: about a day.

## 9h. Line A's scenery generated; a stress trial (phase 5)

### Generation (run with the user's approval, after Madurai's plan, from the final line files)

| Step | Output | Time |
|---|---|---|
| `terrain` | 527 elevation tiles (36 keys already in other roots), 19 MB | 5 s |
| `features` | 54,502 buildings, 29,292 roads, 708 land, 290 water, 471 streams, 1,015 rails, 27 platforms, 2,741 points | 797 s (one PBF pass) |
| `tiles` (3 processes) | 5,267 scenery tiles, 72 MB | 11 s |
| `index --parts 3` | 65 tiles replace the coast's near Nagercoil | 2 s |
| `horizon` | 440 distant-relief tiles, 5.2 MB | 4 s |
| `scenery-check` | OK, no holes | 32 s |
| `build_level_crossings.gd --new-lines` | 123 gate sites on line A, its legs and stubs (2 more had no track under them and are left out) | 120 s |

Total 14 min of CPU for the root (the estimate was 20-30 min) and 91 MB on disk (the estimate
was 160-200 MB: the tiles average 14 KB, not 29). No research look data (`extras`) exists for
line A, as Palakkad's `ghat.json` does for the ghat.

**The switch off changes nothing.** The root is read only with line A built (phase 4). The
horizon and the level-crossing file are shared, so:
- the horizon step writes line A's tiles under the index's `with_lines.dindigul_line`, which
  `game/geographic_horizon.gd` draws, and `geographic_data.gd`'s coarse ground reads, only with
  the line on;
- level-crossing gates in a switched-off further line's slots (its own, its split legs', its
  companions': `Kerala.slots_switched_off`) are not built; the run's refits of existing rows
  (six Palakkad and one Guruvayur row made again from today's track, one coast row by the
  bypass now crossing four tracks) are not taken, so the file only gains line A's rows.

**The loader finds ground under the whole line** (headless, line A on): 3,337 samples every
100 m over line A and every companion, on 786 distinct 512 m tiles, all of them from
`kerala_dindigul` and none without a tile; ground minus rail median 0.8-1.3 m, 99th percentile
at most 3.9 m, worst 9.3 m (line A at 7.5 km, near Nagercoil). The export filter lists the
root's index, tiles and elevation, the horizon and the level-crossing file.

### Stress trial (`tools/dindigul_stress_trial.gd`, line A on)

Eighteen made-up services entering between 05:00 and 06:40 (not the operating day; nothing
sealed): stopping trains Tirunelveli - Madurai - Dindigul each way (MEMU), expresses over the
bypass to and from Thiruvananthapuram, to and from Kanniyakumari, from Tiruchendur to Karur, from
Karur to Manamadurai, from Manamadurai, Tuticorin passengers each way, a Tenkasi passenger, a
16-car Vande Bharat each way, depot starts at Tirunelveli (3) and Madurai (2). Booked at 50 km/h
(stopping), 80 (express), 95 (Vande Bharat).

- **No events, no stand-off; 16 of 18 finished.** 11 overtakes: the Vande Bharat and the
  Tiruchendur express past the Down MEMU (Kadambur - Kumarapuram, Sattur - Tulukapati); four
  trains past the Up MEMU (Kovilpatti - Kumarapuram twice, Vanchi Maniyachchi - Naraikkinar,
  Kadambur - Illavalengal); three past the Tuticorin passenger (Virudhunagar - Tulukapati); two
  past the Dindigul - Madurai MEMU (Vadippatti - Karupatti, Kudalnagar - Madurai).
- **Two trains never reached line A**: from Kanniyakumari's portal through Nagercoil Jn towards
  Tirunelveli, and from Nagercoil Jn (scheduled entry) towards Tirunelveli, both left Nagercoil
  Jn along the coast and went round the whole Kerala railway (still running at 11:55). Only
  Nagercoil Jn's Down-side roads (1, 3, 6) reach line A's junction (phase 2); a train from the
  Kanniyakumari portal arrives on the Up side, and a scheduled entry's rake comes out of the
  depot onto road 5 (Up side) whatever road is booked, so neither can reach line A and the
  dispatcher takes the only way there is. Probe: the same service standing on road 1 from the
  start takes line A's lead and arrives; entering from the depot it goes up the coast. To fix:
  a way from Nagercoil Jn's Up side to line A's lead (a crossover at the north end, inside the
  station, as the map's own layout has to be checked for), about half a day; and the depot-start
  platform rule (the coordinator's) to put a rake on a road that reaches its first call's
  onward way.
- **Tirunelveli's south end holds the Up expresses**: one express stood 19 min outside
  Tirunelveli because the only road there with room for a full-length train towards Nagercoil
  (road 3, 630 m between starters; roads 1-2 have 462 m, 4-5 about 300 m) was taken by another
  express. The mapped south end shortens the roads (section 9g); laying Tirunelveli whole fixes it.
- **Dindigul has no depot**: the stopping train that ends there stands on its road for the rest
  of the run (297 min). Madurai and Tirunelveli stable theirs.
- Every other wait was 5 min or less (Madurai and its approaches 2-3 min). The two split
  stretches (Vadippatti - Kodaikkanal Road - Ambaturai) and the stations with platforms on one
  side gave no waits.

### Tests (phase 5)

- Switch off, full suite: **2,241 passed, 4 failed** (2,240 before plus the new Madurai test;
  the same four old-day failures: `test_service_facts::test_single_line_depot_start`,
  `test_full_length_trains` x2, `test_operating_days` x1).
- Switch on: `test_dindigul_line.gd` 9 of 9 (the stub trains full length again but Tenkasi's,
  the new Madurai test), with `test_level_crossings.gd` and `test_terrain_horizon.gd` (24 in all).

## 9i. Tirunelveli laid whole; Nagercoil Jn's Up side to line A; stress trial again (phase 6)

### Tirunelveli as a whole station plan
`station_plan` (9g) gained, generically:
- **The branch by its own mapped way**: the routed path to the branch's first station may run
  on along the running lines; the branch begins after the path's last node within 6 m of them,
  at its first node 20 m clear, and the plan reaches 250 m beyond that point.
- **Mapping gaps**: a way that ends within 35 m of a track it heads onto is joined to it
  (`gaps_joined`; at Tirunelveli 11, ways drawn short of their turnouts).
- **Roads that share a way**: where a road's track runs onto another road's within 120 m of that
  road's end, that road ends there (`roads_trimmed`; Tirunelveli's road 4 ends where road 5
  joins it).
- **One running track mapped at a plan end**: the other is reconstructed as a straight track at
  its lateral to the first mapped track inward (`running_lines_reconstructed`). South of
  Tirunelveli the map has one main track for about 900 m (the second is drawn only from 1.85 km
  out); the Down line is reconstructed for 242 m to the mapped track it meets.

Tirunelveli as laid: 7 tracks, 1 mapped crossover, all 5 roads (the Tiruchendur stub still
joins 2 km out by a standard junction):

| Road | Between starters | Reaches |
|---|---|---|
| 1 | 740 m | Nagercoil side, Madurai side, Tiruchendur |
| 2 | 735 m | Nagercoil side, Madurai side, Tiruchendur |
| 3 | 700 m | also Tenkasi |
| 4 | 654 m | also Tenkasi |
| 5 | 581 m | also Tenkasi |

Roads 1-2 do not reach the Tenkasi branch (it leaves the west side). The stub test runs
full-length rakes to Tenkasi again.

**Scenery**: all 5,267 tiles were made again from the new line files into a scratch root and
compared: **0 changed** (the corridor did not move: the Tenkasi stub's start moved inside
Tirunelveli's own corridor); `scenery-check` OK. 6 of line A's 123 level-crossing rows (near
Tirunelveli) were refitted to the new track; no other row changed.

### Nagercoil Jn's Up side to line A
The map joins both of line A's tracks to the station (its Thiruvananthapuram line is single,
being doubled); the game's coast is double to Thiruvananthapuram and line A's junction is at the
Down fan, so the Up side had no way to it without a diamond. Line A's mapped track turns away
within 300 m of leaving, so the junction cannot move out beyond the station's crossovers. The
smallest reconstruction, a generic option of fan junctions (`cross_from_other`, set for Nagercoil
Jn in line A's file): a crossover from the Up lane 5 m outside its fan onto the Down lane before
the joint; the north fan stands one crossover (115 m) further in so the joint and lead stay where
they were, and the south fan as much further out, so every road keeps its length (road 1 630 m,
roads 4-6 about 609 m between starters). Only with line A built: with the switch off Nagercoil Jn
is today's (tested). Every road (1-6) leaving towards Thiruvananthapuram now reaches Tirunelveli
by line A in 73.7 km, and so does the Kanniyakumari portal; a train standing on Up-side road 5
runs out over the crossover onto line A (test).

### Dindigul
No depot for now: the day should not end trains at Dindigul, or should send their rakes on
(9c rule 5). The stress trial's Madurai - Dindigul stopping train now runs on beyond Tamaraipadi.

### Stress trial again (`tools/dindigul_stress_trial.gd`, line A on)
The 18 services of 9h plus three: Madurai - Tenkasi and Tenkasi - Madurai expresses (full
length), an express standing on a Nagercoil Jn road from the start for Dindigul.
- **All 21 finished, every one by line A**; no events, no stand-off; done by 10:01.
- The Kanniyakumari train now takes line A from Nagercoil Jn (3 min of waits in all, against
  never arriving before); the Nagercoil Jn starters likewise.
- Longest waits 6.4 min (the Madurai - Tenkasi express behind the Up MEMU between Sattur and
  Tulukapati), 5.6 min outside Tirunelveli (the Up Vande Bharat), 5.4 min at Kadambur; nothing
  else over 4.5 min. 20 overtakes, at Kadambur, Kumarapuram, Kovilpatti, Virudhunagar,
  Tulukapati, Illavalengal, Vadippatti, Kudalnagar.
- Still awkward: expresses booked at 80 km/h arrive early and stand at calls, so a passenger
  train passed an express twice (a booking effect of the made-up services, not the layout);
  Tirunelveli's roads 1-2 cannot reach Tenkasi, so Tenkasi trains need roads 3-5.

### Tests (phase 6)
New: `test_every_nagercoil_road_and_the_kanniyakumari_portal_reach_line_a`,
`test_tirunelveli_is_laid_whole_and_takes_full_length_trains_both_ways`; the switch-off test also
checks that Nagercoil Jn's north end is today's.
- Switch off, full suite: **2,243 passed, 4 failed** (phase 5's 2,241 plus the two new tests;
  the same four old-day failures).
- Switch on: `test_dindigul_line.gd` 11 of 11.

## 9j. Stage B survey: Palakkad Jn - Pollachi - Palani - Dindigul (phase 7, survey only)

`tools/maps/stage_b_survey.py` (`extract`, `survey`): line A's survey machinery on Stage B's
box (lon 76.55-78.05, lat 10.20-11.05) from the same OSM extract (`southern-zone-261001.osm.pbf`,
26 s for the extract), into `.local/stage_b/`. Nothing built. [M] unless marked.

**The line.** 179.09 km mapped Palakkad Jn - Dindigul Jn by the running track (official 179.07):
**single throughout** (99% of the length; 0.4 km double at each end, the station throats).
67 mapped bridges, 112 level crossings. Ground (SRTM, every 500 m along the route) from 75 m to
396 m, the summit at 73.5 km (Gomangalam), as the research says.

**Stations** (18 mapped; km from Palakkad Jn, research difference in brackets; loops = mapped
service tracks across the station):

| km | Station | Loops | Mapped platforms |
|---:|---|---|---|
| 0.0 | Palakkad Jn (PGT) | in the game | 4 |
| (4) | Palakkad Town (PGTN) | **not in the extract** (no station node with a ref) | - |
| 15.04 | Pudunagaram (PDGM) | 2 | - |
| 20.27 | Vadakannikapuram (VDK) | none (halt) | - |
| 22.69 | Kollengode (KLGD) | 4 | - |
| 30.93 | Muthalamada (MMDA) | 2 | - |
| 41.76 | Minatchipuram (MXM) | 2 | - |
| 49.50 | Anaimalai Road (ANM) | none (halt) | - |
| 57.83 | **Pollachi Jn (POY)** | 4 | 1 (595 m) |
| 73.49 | Gomangalam (GMGM) | 2 | - |
| 87.05 | Udumalaipettai (UDT) | 2 | 2 (about 550 m) |
| 96.48 | Maivadi Road (MVRD) | 2 | 2 (516 m) |
| 99.79 | Madathukulam (MDKM) | none (halt) | 1 |
| 107.21 | Pushpattur (PPTR) | 2 | - |
| 120.68 | **Palani (PLNI)** | 3 | 2 (about 580 m) |
| 136.24 | Chatrappatti (CHPT) | 2 | - |
| 146.24 | Oddanchatram (ODC) | 2 | - |
| 168.37 | Akkaraipatti (API) | 2 | - |
| 179.09 | **Dindigul Jn (DG)** | line A's | 4 |

Every mapped station is within 0.5 km of the research's km. Crossing stations: 13; the longest
stretch without a loop is Oddanchatram - Akkaraipatti, 22.1 km (the single line's limit).

**Junction forms** (from the mapped paths):
- **Palakkad Jn**: the Pollachi line leaves the **west** (Shoranur) end: the route runs 313 m
  along the Shoranur line before it turns away, so **Shoranur-side trains reverse** at Palakkad
  Jn for Pollachi and Coimbatore-side trains run straight through. The research's reading is
  right and `docs/palakkad-line-junctions.md`'s conclusion is the wrong way round. The game
  already has Palakkad Jn's roads 4-5 as the Pollachi line's; Palakkad Town is 4 km out, unmapped
  as a station in the extract (it needs a hand-placed station point).
- **Pollachi Jn**: the Podanur line leaves 517 m on the **Palakkad** side, so the Palakkad and
  Podanur lines enter from the same end: Podanur - Dindigul runs straight, Palakkad - Podanur
  reverses. Three single lines meet: the schema's junctions need a double-line throat
  (research 1), so Pollachi needs a single-line junction form (as Shoranur's plain
  junctions, or a station plan with a single branch as Madurai's Manamadurai stub: the second
  is now generic).
- **Dindigul Jn**: line B enters at the **north** end with the Karur line (leaves 1,062 m out)
  and the Tiruchchirappalli line (1,110 m out); line A to Madurai leaves the south end. So
  Palani - Madurai runs straight and Karur - Palani reverses. Line B joins at Dindigul's mapped
  north end (laid in phase 4) beside the Karur stub's junction.

**Stubs and portals wanted:**
- **Podanur (Coimbatore) at Pollachi**: 39.7 km mapped Pollachi - Podanur (single, through
  Kinathukadavu); a stub of a few km to a portal beyond Kinathukadavu (`@CNV`), or the whole
  line to Podanur, which the game already has (the Palakkad line's Podanur road), closing a
  second ring (Palakkad - Podanur - Pollachi).
- Nothing at Palani or Udumalaipettai (no branches). Line B's own far ends are on the map.

**Data**: the extract covers all of it (no download). SRTM tiles needed: terrain N10E076,
N10E077, N10E078 (on this PC, 13.0, 13.0, 9.9 MB); horizon also N09E076, N09E077, N09E078,
N11E076, N11E077 (on this PC). The box test also names **N11E078** (not on this PC), but no point
of it is within the horizon's 42 km of the route (the nearest, Dindigul, is about 67 km away):
not needed. **Nothing to ask the user for.**

**Phase estimate (Stage B as one phase of work, about 3-4 days):**
1. `plan` for line B (generic now: the station plan for Pollachi with the Podanur branch, the
   mapped ends for Palakkad Jn's west end and Dindigul's north end, single-line sections with
   13 crossing loops): 1-1.5 days. Palakkad Jn's reversal is a game rule already
   (`docs/reversing.md`).
2. The Podanur stub (or the whole Podanur line), portal token, the planner's links: 0.5 day.
3. Tests and a stress trial (single line: crossings, the 22 km section): 0.5-1 day.
4. Scenery (terrain, features, tiles, horizon; about 15 min of CPU, 50-60 MB) and level
   crossings: 0.5 day.
5. The ring rule in the frames matters more here (Shoranur - Palakkad - Pollachi - Dindigul -
   Madurai - Nagercoil - Thiruvananthapuram - Ernakulam - Shoranur is a ring of the whole map):
   the other PC's lead's decision first.

## 9k. On R124 (phase 7)

`next/extension` merged R124 (`route/lines-and-kottayam` 48c6ec8d, the long-haul day and its
dispatcher rules; merge 5203d8713, no conflicts; the day and pack as R124 has them, nothing
re-made or resealed).
- `author_round_the_clock_timetable.gd --check`, switch off: **REPRODUCED**
  `art/timetables/kerala-round-the-clock.json` (80 min on a busy machine).
- Full suite, switch off: **2,250 passed, 0 failed** (R124's 2,232 plus this branch's 18: 11 in
  `test_dindigul_line.gd`, 7 in `test_extension_shapes.gd`); the four old-day failures are gone.
- Switch on: `test_dindigul_line.gd`, `test_level_crossings.gd`, `test_terrain_horizon.gd`: 26
  passed.
- Stress trial under R124's rules: the same as phase 6 to the minute (21 of 21 by 10:01, no
  events or stand-off, longest wait 6.4 min, the same 20 overtakes): R124's dispatcher rules were
  already on this branch's base (`next/long-haul`).

## 9l. Line B built: Palakkad Jn - Pollachi - Palani - Dindigul, and Pollachi - Podanur (phase 8)

`tools/maps/pollachi_line.py plan` writes `lines/pollachi.json` (line B, slot 20) and
`lines/podanur.json` (slot 21, its companion), and two station overrides that apply only with
the line on (`station_overrides/PGT.json`, `PTJ.json`). Switch `Kerala.pollachi_line`
(`TRAIN_GAME_POLLACHI_LINE=1`), off by default and in `todays_railway()`, independent of line A.
Requires the Palakkad line (it is on by default).

**The line.** 177.6 km single track on the mapped running track, 100 km/h [I]; 17 stations, 3 of
them halts without a loop (Vadakannikapuram, Anaimalai Road, Madathukulam); Palakkad Town placed
by hand at the research's km 4 (no station node in the extract; marked `placed`); 67 bridges,
105 level crossings; summit 396 m at 76.3 km (Gomangalam). Pollachi - Podanur: 38.7 km, 4
stations (Kinathukadavu a crossing station; three halts).

**Crossing loops, as mapped, measured between their turnouts** (every one would take a
full-length train in reality: 565 m plus clearances needs about 685 m):

| Station | Loops (m) | | Station | Loops (m) |
|---|---|---|---|---|
| Palakkad Town | 957 | | Udumalaipettai | 1,008, 1,028 |
| Pudunagaram | 1,214, 1,208 | | Maivadi Road | 983, 965 |
| Kollengode | 1,122, 1,143 | | Pushpattur | 1,001, 1,012 |
| Muthalamada | 958, 1,052 | | Palani | 1,001, 1,120, 1,120 |
| Minatchipuram | 1,017, 1,019 | | Chatrappatti | 997, 995 |
| Pollachi Jn | 1,152, 1,152 (plan) | | Oddanchatram | 1,000, 991 |
| Gomangalam | 1,003, 1,000 | | Akkaraipatti | 999, 1,005 |
| Kinathukadavu (Podanur line) | 964, 931 | | | |

Tracks that do not rejoin the running track at both ends are sidings and are left out. The
game lays each crossing station with its standard roads (1,040 m between fans, about 600 m
between starters), which holds a 565 m train on the running track and the first loop (tested);
platform faces where mapped, else up to the research's count (one on the running track and one
on the first loop at the others, so trains crossing there both call).

**Palakkad Jn, as mapped.** The line runs straight on from the west end of road 4 (its own way,
1453154551): with line B on, road 4 ends on its own turnout 143 m west of the station point
(`road_ends`, as Shoranur's platform 1 road for the Nilambur branch) with a link from the Up
ladder, and line B's track starts there. So **Shoranur-side trains reverse** at Palakkad Jn
(on road 4) and **Coimbatore-side trains run through** (tested both ways);
`docs/palakkad-line-junctions.md` is corrected (it had the conclusion the wrong way round). Only
road 4 reaches line B. To keep it long enough for a 565 m train between its starters, the east
fan moves out 212 m with line B on (`yard_half_R` 1,033 m).

**Pollachi Jn, as mapped**: laid whole (a single-line station plan: `station_plan` with the
line's own running track at each end, `LM`/`RM`) with the Podanur line its branch on the west
(Palakkad) side. Its mapped **diamond** (the Podanur line crossing the running track to reach
the north roads) is laid as two turnouts 40 m apart (`diamonds_split`): the Podanur line joins
the running track at the diamond and leaves it for the north roads 40 m on. Podanur - Dindigul
runs through; Palakkad - Podanur would reverse (as the map has it). Three roads.

**Podanur Jn, as mapped.** The Podanur line runs straight on from the south end of the
station's west road (road 4, the Pollachi road) with line B on, as at Palakkad Jn (road 4 ends
on its own turnout 360 m out); no reconstruction. The whole line is built (it closes onto track
the game has).

**Dindigul, north end.** Dindigul is now laid whole from the map (`tools/maps/dindigul_line.py`,
a station plan with two branches: the Karur stub and line B); line B ends on its plan node BRB
(`kind: "plan"`, single). With line A off, line B's last section and that junction are left out
(`requires: dindigul`, a builder rule) and it ends in a portal beyond Akkaraipatti; with line B
off, the plan's track for it ends in a buffer stop (another builder rule), so Dindigul works the
same for line A. Still no depot at Dindigul.

**Scenery** (`pollachi_line.py terrain|features|tiles|index|horizon|scenery-check`, the line A
steps with this root's shared hosts):

| Step | Output | Time |
|---|---|---|
| terrain | 276 elevation tiles (90 keys already in other roots), 9.8 MB | 3 s |
| features | 14,624 buildings, 14,062 roads, 652 water, 1,026 streams, 619 rails | 605 s |
| tiles (2 processes) | 3,358 scenery tiles, 47 MB | 7 s |
| index | 128 tiles replace kerala_palakkad's (near Palakkad Jn and Podanur Jn) | 1 s |
| horizon | 63 distant-relief tiles (under `with_lines.pollachi_line`) | 3 s |
| scenery-check | OK, no holes | 21 s |
| level crossings | 117 gate sites (built only with line B on) | 85 s |

`data/routes/kerala_pollachi/` is **57 MB** (the estimate was 50-60 MB). The box takes in
SRTM N11E078, not on this PC, about 70 km from the track: skipped, not needed. Ground under the
whole line (headless, line B on): 2,120 samples every 100 m on 506 tiles, all from the root,
none without a tile; ground minus rail median 1.1-1.4 m, 99th percentile 6.8 m, worst 9.5 m
(line B at 42.8 km).

**Stress trial** (`tools/pollachi_stress_trial.gd`, both lines on; 10 trains placed within a few
minutes of each other on the single line: through Coimbatore side - Palakkad Jn - Dindigul -
Madurai, a Shoranur-side train reversing at Palakkad Jn, Podanur - Pollachi - Dindigul, a
16-car Vande Bharat each way, a stopping MEMU each way, Madurai - Palakkad Jn - Coimbatore,
Dindigul - Podanur, Dindigul - Palakkad Jn reversing for Shoranur):
- **All 10 finished; no events, no stand-off.**
- Waits by place (total): Pollachi 47 min, Palani 29 min, outside Palakkad Jn 19 min,
  Gomangalam 18 min, Chatrappatti 13 min, Anaimalai Road 13 min, Udumalaipettai 6 min,
  Oddanchatram 5 min; the longest single waits 19.2 min (an express outside Palakkad Jn while
  the reversing train held road 4) and 15.4 min (the Vande Bharat at Pollachi, crossing).
- **Where capacity binds**: Pollachi (the single line's junction with the Podanur line, and
  three roads), and Palakkad Jn's road 4, the only road that reaches line B (a reversing train
  holds it for its reversal). The 22 km Oddanchatram - Akkaraipatti section held one train 5 min
  at Oddanchatram; with this traffic it was not the limit.
- Trains booked on the shortest way: with both lines on, the whole map is a ring, and the trial
  machinery's road choice can pick a road whose only way on is round the ring; the trial and
  the tests book Palakkad Jn's and Podanur Jn's road 4 explicitly (`[code, dir, "", [4]]`). The
  frames' ring rule (the other PC's) is the general fix.

**Tests (phase 8)**: switch off, full suite **2,254 passed, 0 failed** (2,250 plus the 4 of
`test_pollachi_line.gd`). Line A on (`TRAIN_GAME_DINDIGUL_LINE=1`): line A, level-crossing and
horizon tests 26 passed (Dindigul now laid whole). Line B on: line B, level-crossing, horizon and
new-lines lineside tests 26 passed. Both on: line A and level-crossing tests 22 passed (and line
B's own both-on test above).

## 9m. Junctions and station plans mended (22 December 2026)

`tools/maps/extension_junctions.py`, run after the two lines' `plan` steps (its header has the
usage; it needs `dindigul_line.py extract`, here from the 6 October extract). With both lines on,
`tests/test_track_kinks.gd` found 191 turns over their limits; none now. What it was:

- **Two stubs turned round on the spot.** The Tuticorin stub began on the *bypass chord* from the
  Tirunelveli side (the shortest mapped path from Vanchi Maniyachchi runs back over it), so a train
  out of the station turned 179 degrees at the junction. The Tuticorin line's own two tracks leave
  the station's south end and run beside line A for 300 m; the stub starts on them, and Vanchi
  Maniyachchi is laid whole from the map, as Madurai is, since the throat the game builds for its
  widely spread roads is 865 m long. Its roads are 1 to 4; road 4 reaches the Tuticorin line. Its
  fifth mapped road (the Tuticorin line's Down track through the station) joins road 4 instead. The
  Tiruchendur stub's joint stood 58 m *beyond* the branch: it was measured from a reconstructed
  throat, before Tirunelveli was laid from the map.
- **Tirunelveli's road 1** ended on road 4's track, 14 m to the side in 29 m (a mapping gap joined to
  the wrong track): it ends on the running line it heads for.
- **Corners in the plans' mapped polylines** (38 to 170 m radius at Madurai, Tirunelveli, Dindigul and
  Pollachi): every plan is eased to 200 m or more, moving tracks by up to 9 m (Dindigul road to the
  Palani line, at its throat), 8 m at Madurai's north ladder, 5 m at Pollachi, 2 m elsewhere. The
  Madurai East branch is drawn as one curve with its stub.
- **The stations' kilometres** agree with the kilometre posts (they were up to 0.6 km off).

The scenery's ground and features were generated along the old Tuticorin alignment: the first
600 m of the stub lie up to about 250 m to the north-west of it now.

## 9n. Found on the way, not changed: a booked passer of equal priority (22 December 2026)

With `RailWorld.verify_native` on, `priority_dispatch.conflict` reports "Fast path differs from the
script" for M014 at Mannanur (MNUR) from 03:52. R126 does the same, 237 times between 03:48 and 04:03,
as does this code with the two lines off. The fast path passes over every train of no higher
priority once it has looked up the forecast; since the rule `booked_passers` (10 December) such a
train can still be the one the timetable books to pass here (M084 passes M014, both priority 55),
and the script path holds for it. The pack has 35 such bookings. The fast path is what ships, so
every day so far was made with it; mending it changes the dispatching and needs its own trial.

## 10. Data (downloaded 13 December for phase 2)

The five tiles below are on this PC since phase 2 (the user approved them). Listed as asked in phase 1:

| File | Source | Size (estimate) | Why |
|---|---|---|---|
| `N08E077.tif` | SRTM GL1 (NASA/USGS, public domain), OpenTopography's public archive, as the 4 December tiles | 10-14 MB | Nagercoil – Tirunelveli – MEJ (8-9° N, 77-78° E) |
| `N09E077.tif` | same | 12-14 MB | MEJ – Virudhunagar – Tirumangalam, west of 78° E |
| `N09E078.tif` | same | 10-14 MB | Madurai, Kudal Nagar, Madurai East, the Rameswaram stub |
| `N10E078.tif` | same | 10-14 MB | Dindigul's east side, Tamaraipadi and the Tiruchchirappalli portal, the Karur stub, the horizon east |
| `N08E078.tif` | same | 3-8 MB (mostly sea) | the Tuticorin stub's terrain and the 11 km terrain band east of MEJ |

Already here: N10E077 (Dindigul's west, Kodaikanal Road, Palani). The corridor's band (route and
stubs ±0.1°, about the generator's 11 km) needs exactly these six keys; sizes from the existing
tiles (0.4-16.6 MB, compressed GeoTIFF). The OSM extract on this PC covers the whole corridor.

## 11. Steps from here, with rough effort (after phase 2)

Done in phase 2: the line file from the map, the Nagercoil junction and bypass, the depots,
the wiring behind a switch, the proof (9a). Still to do:

| # | Step | Needs | Effort |
|---|---|---|---|
| 1 | Stubs: all five **built** (9b, 9f). Madurai as a whole station plan, so trains for the Manamadurai stub can call there (9f) | - | 1-2 days |
| 2 | Depot starts: prefer a platform from which the next call is reachable (9a, "Found in the proof"); prove on the day | dispatcher owner | 1 day plus a day trial |
| 3 | The ring rule (6.2), before the day runs through trains over the bypass | frames' owner (sim/line_frames.gd, native copy) | 2-4 days |
| 4 | Scenery: the steps, the Tamil Nadu border, the regions and the export filter are **done** (9e); the full generation (about 20-30 min of CPU, the user to approve), `build_level_crossings.gd --new-lines`, look data (`extras`: the Muppandal turbines), Hindi board names | the user's yes | half a day |
| 5 | Stress trials on the line with no day (`trial_new_lines.gd --stress` taught line A: headways both ways, the splits, the bypass) | - | 1-2 days |
| 6 | The day: destination -> portal table in `make_long_haul.py`, Madurai and Tirunelveli trains ending there, depots; re-make and six-day trials; reseal on the main PC | steps 1-5 | 3-5 days, heavy CPU |

Stage B (line B, Pollachi, the long ring): after Stage A is in the day.

## 12. Not verified

- Nothing has been looked at against imagery; OSM may be incomplete (e.g. second-line bridges).
- Which split line carries which direction rests on `railway:preferred_direction` tags on the
  western line only.
- Madurai Jn's position is its stop position, not a station node.
- Level crossings: open or closed is not mapped.
- The MEJ and Madurai branch leave points were read from drawings (`.local/dindigul/pics`), not
  measured as exactly as the others.

## 13. Services for both lines: a candidate day (24 December 2026)

Nothing here is installed. The day the game plays is still the 458 services of R127; the candidate
is a pack beside it, `art/timetables/kerala-extension-candidate.json` (550 services), made by
`tools/author_extension_services.gd` from the definitions in `tools/timetables/kerala_extension.gd`.

### In short

- **92 new services** on the two lines and their branches, and **17 of the day's own expresses
  carried on** past Nagercoil to Madurai, Tirunelveli, Tiruchirappalli and Chennai, as the real ones
  are. The other 441 services are byte for byte the day's; the 17 keep their calls, roads and times
  north of Nagercoil.
- **The new lines carry them easily.** Alone on the lines all 109 finish, mean lateness under a
  minute, longest wait 5 min.
- **It cannot be installed on the dispatcher as it is.** The lines have made the railway a ring, and at
  Nagercoil Jn a train for Tirunelveli that finds its line taken for a moment is sent the other way
  round: 565 km by Thiruvananthapuram, Shoranur and Pollachi. One rule in `sim/` is needed first
  ("The ring" below; written and tried here outside `sim/`).
- **A smaller candidate needs no change to the dispatcher**: the same without the trains between
  Nagercoil and Tirunelveli (72 new services, option `--not-from-nagercoil`).

### The services

Made as the plan of 9c says: what runs on the real lines, at about its real hours, with the game's own
trains. By stretch and the hour the train enters it (carried expresses included):

| Stretch | 00–03 | 03–06 | 06–09 | 09–12 | 12–15 | 15–18 | 18–21 | 21–24 | All | VB / SF / Mail / Local |
|---|---|---|---|---|---|---|---|---|---|---|
| Nagercoil–Tirunelveli | 2 | 3 | 7 | 4 | 5 | 7 | 6 | 3 | 37 | 6 / 6 / 19 / 6 |
| Tirunelveli–Madurai | 4 | 4 | 9 | 2 | 5 | 6 | 7 | 4 | 41 | 6 / 8 / 21 / 6 |
| Madurai–Dindigul | 7 | 6 | 7 | 9 | 5 | 9 | 8 | 6 | 57 | 6 / 16 / 23 / 12 |
| Dindigul–Pollachi |  | 1 | 2 | 1 | 2 | 3 | 1 |  | 10 | 0 / 2 / 4 / 4 |
| Pollachi–Palakkad |  | 1 | 2 | 1 | 1 | 2 | 3 |  | 10 | 0 / 2 / 2 / 6 |
| Pollachi–Coimbatore |  |  | 1 | 3 | 2 | 1 | 1 |  | 8 | 0 / 0 / 2 / 6 |
| Tiruchendur branch |  | 1 | 2 | 2 | 3 | 1 | 2 | 1 | 12 | 0 / 0 / 4 / 8 |
| Tenkasi branch |  |  | 2 | 1 | 2 | 1 | 2 |  | 8 | 0 / 0 / 0 / 8 |
| Tuticorin branch |  | 1 | 1 | 2 |  | 1 | 3 |  | 8 | 0 / 2 / 2 / 4 |
| Rameswaram branch |  | 1 | 1 | 1 | 2 |  | 3 |  | 8 | 0 / 0 / 2 / 6 |

| Kind | Which |
|---|---|
| Vande Bharat (3 pairs new, 2 carried on) | Nagercoil–Chennai and Tirunelveli–Chennai (16 cars), Madurai–Bengaluru (8); Madurai–Mangaluru and Tirunelveli–Kannur now start and end where they are named for |
| Superfast (8 pairs, 1 carried on) | Kanniyakumari, Nellai, Pearl City and Pandian by night, Vaigai and Tejas by day, Nagercoil–Coimbatore by night, Palakkad–Chennai by Pollachi and Palani (it changes ends at Dindigul) |
| Mail and express (9 pairs, 5 pairs and M137 carried on) | Nagercoil–Coimbatore, –Bengaluru, –New Jalpaiguri (Amrit Bharat), Kanniyakumari–Howrah, Tuticorin–Mysuru, Chendur, Rameswaram–Tirupati, Palakkad–Tiruchendur, Coimbatore–Madurai |
| Stopping (26 pairs) | Nagercoil–Tirunelveli 3, Tirunelveli–Madurai 2, Madurai–Dindigul–Tiruchirappalli 3, Tirunelveli–Erode 1, Madurai–Tuticorin 2; Coimbatore–Pollachi–Palakkad 2 (changes ends at Pollachi), Coimbatore–Madurai 1, Palakkad–Madurai 1; Tiruchendur 4, Tenkasi 4, Rameswaram 3 |

Every train with its times: `py -I tools/extension_day_table.py art/timetables/kerala-extension-candidate.json --list`.

**How it is planned.** The tool lays the 458 trains into the path planner at the times of the pack (worked
out again they come within 18 s of it) and plans only the new ones round them, Vande Bharats first,
stopping trains last. So nothing of the day moves, and it takes 10 minutes, not 62. The price: a new
train is never booked to pass one of the day's. No train had to be dropped, none is unresolved, and
`tools/check_day_pack.gd` finds no more in the candidate than in the day (no meets on single line, no run
booked too fast).

**What the map set.**
- No train ends at Dindigul, Pollachi or Vanchi Maniyachchi: they have no depot. Palakkad Jn has
  none either; its trains run empty to Coimbatore or Shoranur, as today's do.
- The Pollachi line leaves Palakkad Jn from road 4 alone, the Pollachi–Podanur line enters Podanur Jn on
  road 4 alone, Tenkasi trains use Tirunelveli's roads 3-5, Rameswaram trains Madurai's 2-5, Tuticorin
  trains Maniyachchi's 4: booked as `platforms`, so depot starts keep to them.
- Maniyachchi's Tuticorin road has no way out towards Tirunelveli, so the Tuticorin MEMUs run to Madurai.
- The Guruvayur Express southbound (M138) is not carried on: it is at Nagercoil at 05:59 the next morning
  and would lengthen the recorded day by two hours.

### The ring: a rule the dispatcher needs

**What happened.** L231, 06:35 Nagercoil–Tirunelveli passenger, next call Tovalai 9.7 km away. The Punalur
Express was coming in over the junction, the line to Tirunelveli was taken for two minutes, the coast line
was free. The dispatcher asks of each road only whether the next call can be reached by it at all
(`sim/dispatch_planner.gd` `candidates`, `is_inf(distance)`), and by Thiruvananthapuram, Shoranur, Pollachi, Dindigul
and Madurai it can. L231 reached Tovalai at 13:13, 388 min late, from the right side, with no event and no
wait: nothing in an audit says so but the lateness. In the whole day without the carried expresses M159 and
M161 did the same, both in the day as booked and with K1 held.

**Where.** Asked of every departure in the trials: at Nagercoil Jn for every train to Tirunelveli, at the
Nagercoil bypass's junction for every train from it, and at **Palakkad Jn, road 4, for trains of
the present day**: a westbound train that is given road 4 can go by Pollachi, 808 km longer. In the trials that was
S044 (booked road 2, put on road 4 at 06:48), S050 and S042. It did not happen in R127's recorded day; in
play, when a player or a late train holds the way to Shoranur, it can.

**The rule**, `tools/ring_guard.gd` (40 lines, put into the dispatcher by `tools/trial_ring_guard.gd` for
trials): a road whose way to the next call is more than 100 km longer than another's at the same signal is no
road for the train. It belongs in `candidates`, before `available` is worked out. Test:
`tests/test_extension_services.gd`. The day as it is (458) run with the rule comes out the same as the installed day at every call (`compare-day.py`: SAME DAY), though three trains at Palakkad road 4 were refused the long way: so it should pass `reseal-day.mjs` without a re-make.

**A second one, worked round here.** A train that passes the last station before a stub's portal without a
call waits for ever at the station before (M158 at Tirunelveli, 77.9 min and the trial stopped):
`sim/receiving_berths.gd` `roads` takes the stop at `PCO_PORTAL_D` for a last call at PCO, because both
begin with `PCO`, and finds no platform on a portal. The candidate gives such trains a call of a minute at
the station (Palayankottai, Kulathur and so on; `GATES`). The rule: pass over stops with a
`boundary` when looking for the call at the station. With it 10 night expresses lose a call they do not
have in life.

**A third, small.** `_yield_single_line` holds a train at a crossing station for a Vande Bharat it takes to be coming
through the single line, by direction, position and last stop on one axis, without asking whether the
Vande Bharat's way goes there. L252 stood 12 min at Gomangalam on the Pollachi line for V010, which was then
between Thrissur and Ernakulam. It costs a stopping train some minutes; the rule: only for a train whose own calls or road lead through the section.

### The trials

`tools/extension_day_report.py` makes the figures; late at the last call, early counted as 0. "Within" is the
class's limit: Vande Bharat 10 min, superfast 20, mail 30, stopping 45. No run wrote saved states.

| Services, dispatcher, day | Finished | VB within | VB mean / worst | SF within, mean | Mail within, mean | Stopping within, mean | All, mean | Longest wait | Waits over 20 / 30 | New: mean / worst |
|---|---|---|---|---|---|---|---|---|---|---|
| **R127**, as booked | 458/458 | 88% | 2.6 / 15 | 81%, 8.3 | 96%, 7.3 | 99%, 5.2 | 6.26 | 33.0 | 4 / 1 |  |
| 458, rule, as booked | 458/458 | 88% | 2.6 / 15 | 81%, 8.3 | 96%, 7.3 | 99%, 5.2 | 6.26 | 33.0 | 4 / 1 |  |
| **550, rule**, as booked | 550/550 | 94% | 2.9 / 27 | 86%, 8.1 | 97%, 6.8 | 100%, 4.4 | 5.72 | 22.3 | 1 / 0 | 0.8 / 11 |
| 530, no rule, as booked | 530/530 | 81% | 4.3 / 23 | 86%, 7.8 | 97%, 7.3 | 100%, 4.5 | 5.93 | 31.8 | 2 / 1 | 0.9 / 11 |
| **R127**, K1 +10 | 458/458 | 81% | 5.6 / 49 | 86%, 7.6 | 95%, 8.2 | 99%, 5.2 | 6.57 | 29.0 | 3 / 0 |  |
| **550, rule**, K1 +10 | 550/550 | 100% | 2.5 / 9 | 83%, 8.2 | 95%, 7.8 | 100%, 4.5 | 6.08 | 25.1 | 3 / 0 | 0.8 / 11 |
| 530, no rule, K1 +10 | 530/530 | 88% | 2.6 / 11 | 86%, 8.4 | 94%, 7.0 | 100%, 4.5 | 5.85 | 33.1 | 4 / 1 | 0.9 / 11 |
| **R127**, M132 +10 (from `docs/new-day.md`) | 458/458 | 88% | 2.0 / 10 | | | | 5.68 | 28.5 | | |
| **550, rule**, M132 +10 | 550/550 | 81% | 4.4 / 21 | 87%, 6.9 | 93%, 7.9 | 100%, 4.6 | 6.01 | 41.5 | 3 / 1 | 0.8 / 11 |
| 530, no rule, M132 +10 | 530/530 | 88% | 2.3 / 12 | 87%, 8.1 | 95%, 7.5 | 100%, 4.8 | 6.10 | 25.1 | 3 / 0 | 0.9 / 11 |

550 = the full candidate, 530 = the smaller one, "rule" = the ring rule above. The lateness and "within" columns are of the
day's own 458 trains, the last column of the new ones. No event and no standstill on any; peak
of trains running 123-125 with 550, 114-120 with 530, 103-108 on R127; 8,800-8,900 s of running a day with 550 (R127 7,200-7,300 s).

- **The new trains**: every one within its class's limit on all six days. Madurai line mean about half a minute late,
  0.7 to 1.6 h of waits in all; Pollachi line mean 2 to 3 min, 0.7 to 1.1 h. The longest wait is S086's, 10.6 min before Palakkad Jn for a
  platform (12.3 min for L252 with 530, the third rule above).
- **The day's own trains** are 0.5 min better in the mean as booked and with K1 held, 0.3 min worse with M132 held.
  Trains end up to half an hour later or earlier than in R127 (100 of 458 by more than 5 min): one more train at
  Nagercoil, Coimbatore or Palakkad changes who meets whom all along the coast. The Vande Bharats move with it.
- **Worse than R127**: as booked V008 27 min late against 6; it left Coimbatore on time, fell 9 min behind at Ernakulam (S034 in front),
  14 at Kollam, and waited outside Thiruvananthapuram Central for a platform. With M132 held: Vande Bharats 81% within 10 min against 88%,
  V009 21 min (on time at Kayamkulam; lost between Alappuzha and Thrissur), and M060 stands 41.5 min at
  Thiruvananthapuram Central (20 min let past by V008 and S010, then the single line taken against it) against a longest wait of 28.5. All on the old
  lines, and all the dispatcher's.
- Not run: M004 held, the smaller candidate with the rule, any day with a player holding trains.

**In steps before the whole days**: the 92 new ones alone, 92 of 92, longest wait 4.4 min; with the 17
carried on (109), on the dispatcher as it is, 108 on time and L231 388 min late by the ring; with the
rule 109 of 109, longest wait 5.0.

### Worth driving

In this order, for what the run shows:

1. **M165 / M166 Tiruchendur Express, Palakkad Jn–Tirunelveli–Palayankottai** (5 h 25, diesel or electric ICF): the whole
   Pollachi line on single track with crossings, Dindigul, then the double main line with faster
   trains behind.
2. **V009 Madurai–Mangaluru Vande Bharat** (06:54, 8 h 10): Madurai to Kozhikode in one cab, changing ends at Nagercoil Jn.
   V013 from Tirunelveli is the shorter one.
3. **S085 Palakkad–Chennai Superfast** (15:10, 2 h 45): Pollachi and Palani by afternoon, change ends at Dindigul.
4. **L249 Coimbatore–Pollachi–Palakkad MEMU** (17:10, 1 h 52): 15 calls, change ends at Pollachi; a whole
   job in under two hours.
5. **S071 Kanniyakumari Superfast Express** (18:05) and **S073 Nellai** (20:40): the evening procession of night
   trains north from Tirunelveli and Madurai.
6. **L253 Palakkad–Madurai Passenger** (12:12, 4 h): 28 stops, for patience.
7. **M147 Punalur Express** (Madurai 13:46, 5 h 50) for a stopping express over the old and the new line.

The branch shuttles (Tiruchendur, Tenkasi, Rameswaram) are ten-minute runs to the map's edge: they are there to be
met, not driven.

### Before a re-make

1. **The dispatcher's owner**: put the ring rule into `sim/dispatch_planner.gd` `candidates` (text in
   `tools/ring_guard.gd`), and better also the `boundary` rule in `sim/receiving_berths.gd`; then
   `node tools/reseal-day.mjs` on the present day says whether they are exact there. If the second goes
   in, empty `GATES` in `tools/timetables/kerala_extension.gd`. If the dispatcher changes otherwise
   (the late Vande Bharats), the trials above have to be run again on it.
2. Author again on that code if anything of the day or the map has changed (10 min):
   `<godot> --headless --path . --script res://tools/author_extension_services.gd -- --extend`.
   Then `tools/check_day_pack.gd -- --pack=res://art/timetables/kerala-extension-candidate.json`.
3. `cp art/timetables/kerala-extension-candidate.json art/timetables/kerala-round-the-clock.json`. (The tool reads the 458
   from that file: to author again later, give it the old one with `--pack=`.)
4. Names of terminals: add `Nagercoil Junction`, `Tirunelveli Junction`, `Madurai Junction` to `inside` in
   `tools/install_overtake_day.mjs` and in `tests/test_operating_days.gd`, and 22 Vande Bharats for 16 in that
   test. Not before: the present day's seal holds the installer's checksum. `tests/test_extension_services.gd` compares the candidate
   with the day and goes when they are one.
5. Count and description: `persistence/operating_days.gd`, `README.md`, `tools/prepare-day.ps1`, `CLAUDE.md` (550 for 458).
6. Make, about 2 h 30 each side by side, 6 GB free:
   ```
   <godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --snapshots --defer-verify --output=.local/day/normal
   <godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --delay=600 --delay-at=26100 --output=.local/day/delayed
   py -I tools/extension_day_report.py .local/day/normal .local/day/delayed --new
   node tools/verify-checkpoints.mjs .local/day/normal
   node tools/install_overtake_day.mjs --pack=art/timetables/kerala-round-the-clock.json .local/day/normal .local/day/delayed data/timetables/round_the_clock
   node tools/service-traffic.mjs .local/day/normal data/timetables/round_the_clock
   node tools/pack-day.mjs --before-proof
   node tools/reseal-day.mjs --bootstrap
   ```
7. The game around it: the station announcements have no clips for the new names and numbers
   (`tools/announcements/texts.py`, `build_bank.py`; without a clip the train is not announced); the benchmark's journey has to be
   chosen again (`game/performance_benchmark.gd`); the frame rate wants a look at Madurai and in the evening, when more
   trains run than on any day before.
8. Full test run, build, playtest.

**The smaller candidate instead** needs no step 1: author with `--not-from-nagercoil` in place of `--extend`, 530
for 550 and 20 Vande Bharats for 22 in steps 4 and 5; `Nagercoil Junction` is then no new terminal. It lacks
the trains over the Aralvaymozhi gap, V009 from Madurai among them. The ring rule is worth having without either: the trap at Palakkad
road 4 is in the game now.

### What to leave out

- **The branch shuttles** (22 passengers to and from Tiruchendur, Tenkasi and Rameswaram, ten minutes each) if the day has to be lighter: 22
  names in the browser for no driving. The express stock on the branches is enough to see trains there.
- **M138 past Nagercoil** (the southbound Guruvayur Express): two hours more of recorded day for one train.
- **Planning all 550 afresh**: not tried. The first way works, and afresh moves 141 roads and times by up to
  70 min.
- **Freight and more Rameswaram and Tenkasi expresses**: the first is not in the game's day at all, the second would only be
  seen for ten minutes.
