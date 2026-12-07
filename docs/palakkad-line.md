# The Palakkad line: Shoranur Jn – Palakkad Jn – Coimbatore Jn (M1/M2, data only)

Line id `palakkad`, slot 2 (chainage base 800 000), switch `Kerala.palakkad_line` (off by
default; the loader for the several-lines schema is the core engineer's, `docs/rest-of-map.md`).
Generator `tools/maps/palakkad_line.py`; railway data `data/routes/kerala_coast/lines/palakkad.json`
(sealed with the day); scenery `data/routes/kerala_palakkad/` (render only). 4 December 2026.

**Nothing here has been seen rendered.** This PC cannot render: every station, the junction, the
ghat, the bridges, cuttings, forest and boards below are data checked by script and by plotting
the mapped track in 2D only. The main PC must look at all of it (`tools/look.gd`) once the loader
and the renderer changes (end of this file) exist.

## Sources and licences

- **Track, stations, platforms, bridges, land cover, roads, buildings, water:** OpenStreetMap,
  Geofabrik Southern Zone extract `southern-zone-261001.osm.pbf` (1 October 2026), © OpenStreetMap
  contributors, **ODbL 1.0**. The line file and the scenery tiles are adapted databases under ODbL.
- **Heights:** NASA/USGS **SRTM GL1** (public domain) via OpenTopography: N10E076, N10E077,
  N11E076, N11E077.
- **Research** (facts only, no text copied): the user's `route-research` (`kozhikode-extension.md`
  Part 3, `station-layouts.md`), and this round's `stations.md` and `walayar-ghat.md` (NGT
  committee report on the Walayar lines, IRFCA Walayar ghat gallery 2006, The News Minute 2021-22,
  RoundGlass, The South First, Mongabay, DT Next, Onmanorama, Wikipedia).

## Pipeline

```
set KERALA_ROUTE_CACHE=<main checkout>\.local\kerala-route     (PBF 261001, SRTM tifs)
python tools/maps/palakkad_line.py extract    # railway/public_transport objects rails.json lacks (heavy)
python tools/maps/palakkad_line.py plan       # lines/palakkad.json, with a self-check
python tools/maps/palakkad_stations.py        # after plan: Podanur's and Kanjikode's lanes as mapped (6 December)
python tools/maps/palakkad_line.py terrain    # elevation tiles
python tools/maps/palakkad_line.py features   # OSM features in the corridor (heavy)
python tools/maps/palakkad_line.py extras     # kerala_palakkad/ghat.json
python tools/maps/palakkad_line.py tiles      # 512 m scenery tiles (heavy)
python tools/maps/palakkad_line.py horizon    # missing distant-hill tiles (data/terrain/horizon)
python tools/maps/palakkad_line.py check      # re-run the line file's self-check
```

`plan` reads the shared rail extract `.local/rest/rails.json` (env `PALAKKAD_RAILS` overrides) and
`.local/palakkad/rail_extra.json` (from `extract`). Run with the 64-bit Python 3.12 and the
libraries in `.local/kerala-route/python`.

## The line as mapped

100.77 km of axis from the junction point east of Shoranur to the portal 3 km beyond Coimbatore
Jn's platforms (Coimbatore Jn at 98.22 km; 98.95 km from the Shoranur station node against 99.9
published). The axis is the mapped track, moved sideways onto the right-hand running line (the
game's U line; D runs on the left, as on the other lines) where the line is double, and through each
station onto the mapped U running road. After a 40 m plan smoothing (none in the first 300 m) it is
within 3 m of a mapped track for all but 10 of 2,016 samples (worst 4.2 m, in Coimbatore's
approach). Largest sideways move: 25 m, at Podanur, where the U road swings round a wide island.

**The mapped track decides.** Where the research and the map disagree, the map wins:

- The research (walayar-ghat.md, from Overpass) says the lines "separate again, up to 1.9 km
  apart" between Madukkarai and Podanur. The 1 October extract maps them side by side, 5 m apart,
  all the way: no fourth split is modelled (IRFCA's "end of twin single line" at Podanur is about
  working, not geometry).
- The Pollachi branch at Palakkad and the Pollachi/Irugur lines at Podanur are not built (portals
  for them are the lead's call); the Coimbatore bypass (Podanur–Irugur, OSM "Coimbatore Bypass
  Line") is the third road through Podanur.

## The junction at Shoranur

As the map shows it (game x/z, coast chainage from `kozhikode.json`):

- Two tracks leave Shoranur's east end (OSM 1316519436 from the south platform roads, 1180723011
  from the north) and meet at **node 5996987806, (-2180.3, -87549.1)**, 737 m along the track from
  the station node. The Thrissur line has already curved away south 100–150 m before. **This node
  is chainage 0** (`junctions[0]`: throat R of SRR, coast s -105 295.1, lateral -77.9 m from the
  coast axis, heading (0.994, -0.110), 34.8° off the coast axis, which is curving south; rail
  height 23.57 m, the coast's there).
- From it the Palakkad leg is **single** for 697 m (OSM 827738579; Kerala Kaumudi 2024: single for
  about 1 km) to node 5996297904, where the **B-cabin chord's double line** (OSM 380921196 /
  380920566) joins (`chord_join`, s 697.1); double from there on.
- Shoranur yard, its east throat and the chord: docs/shoranur-junction.md. As built (5 December)
  the axis starts on the leg 40 m beyond the east split and B and A cabins are in `cabins` here
  (see "Integration in the game" below).

## Stations

Heights are the SRTM profile at the station (published ones in brackets). "Faces" are platform
faces modelled; "mapped" how many of them OSM maps (`railway=platform` or `public_transport=platform`
ways in the cross-section). Every road's OSM way id is in `operations.stations[].roads[].osm_way`,
and the raw cross-section in `osm_transect`.

| Code | Station | km (axis) | from SRR | IRI km | NGT km | Height m | Class | State | PF research | Faces (mapped) | Roads | Where reconstructed |
|---|---|---:|---:|---:|---:|---:|---|---|---:|---|---|---|
| MNUR | Mannanur | 5.148 | 5.89 | 5.9 | | 30 (32) | roadside | KL | 2 | 2 (0) | D main, U main, 2 loops | Platforms on the outer loops (the line's pattern at Lakkiti/Ottappalam); OSM maps no platform |
| OTP | Ottappalam | 12.130 | 12.87 | 12.9 | | 33 (33) | roadside | KL | 2 | 2 (1) | 4: mains in the middle, platform loops outside | One face reconstructed. Running lines fixed by way id (all four roads are tagged main) |
| LDY | Lakkiti | 19.648 | 20.39 | 20.4 | | 44 (44) | roadside | KL | 2 | 2 (2) | 4: platform loops outside the mains | none; the open level crossing at the station is in `level_crossings` |
| MNY | Mankara | 27.449 | 28.19 | 28.2 | | 54 (56) | halt | KL | 2 | 2 (0) | mains only | Platforms on the running lines (no loops mapped; halt grade) |
| PLL | Parli | 34.895 | 35.63 | 35.6 | | 62 (63) | roadside | KL | 2 | 2 (0) | 4 | Platforms on the outer loops |
| PGT | Palakkad Jn | 43.518 | 44.26 | 44.2 | 534.47 | 81 (78/84) | large | KL | 5 | 5 (5) | 5 platform roads; 3 sidings (MEMU shed side) as goods lines | none |
| KJKD | Kanjikode | 57.148 | 57.89 | 57.8 | 520.83 | 116 (84 town) | roadside | KL | 2 | 2 (0) | D main 9.7 m from U; the loop between them is the Up main's (as mapped, since 6 December); a Down loop outside; crossovers at both ends | Faces on the outer loop and the U main |
| WRA | Walayar | 68.426 | 69.16 | 70.2 | 509.59 | 213 (214) | roadside | KL | 2 | 2 (0) | lines A (U) and B (D) 25.8 m apart at the station point, a loop beside each; the Down roads stand on line B's own axis (split 7); 4 cement-siding roads as goods lines | Faces on the loops |
| ETMD | Ettimadai | 77.206 | 77.94 | 78.9 | 500.52 | 310 (313) | roadside | TN | 2 | 2 (0) | the two lines only, 5 m apart | Platforms on the running lines (Wikipedia: 2 tracks) |
| MDKI | Madukkarai | 82.383 | 83.12 | 84.1 | 495.58 | 342 (344) | roadside | TN | 3 (IRI) / 2 (Wikipedia) | 2 (0) | 4; 5 yard/cement roads as goods lines | Only 2 faces fit the mapped roads (a third has no room) |
| PTJ | Podanur Jn | 92.090 | 92.83 | 94.0 | | 401 | large | TN | 5 | 5 (5) | since 6 December: D main the middle road and U main the east road (the Irugur bypass road), 4.24 m apart; the west (Pollachi) road round the wide island and the road beyond it are Down loops; one Up loop | none |
| CBE | Coimbatore Jn | 98.216 | 98.95 | 99.9 | | 415 (411) | large | TN | 6 | 6 (0) | 6 roads; 9 coaching-yard roads (west) as goods lines | OSM maps no platforms and no station node (the two stop positions stand for it); all 6 faces reconstructed (road 4 faces both ways, an island with the Up main) |

- Names: Malayalam from OSM `name:ml` (Kerala), Tamil from Wikipedia titles (Tamil Nadu), Hindi in
  `signs`: Palakkad Jn, Ettimadai and Coimbatore Jn from Wikipedia titles, the rest **drafts to check
  against nameboard photos** (`signs[].hindi_checked`). `signs[].script` says which local script the
  board carries (Tamil Nadu boards: Tamil, Hindi, English).
- Not built, listed in `other_stations`: Bharathapuzha (abandoned halt, 1.16 km), Palappuram
  (closed, 15.67 km), Kottekad (block station, no platforms, 50.02 km), Chullimada (abandoned, line A
  only, 63.03 km; Wikipedia gives 178 m, the profile 144 m).
- Road numbers are game ids (1 D main, 2 U main, loops nearest first), not platform numbers.
- Coimbatore is the map's end: **`terminus` = portal** 3 km beyond the platforms on the mapped
  track towards Coimbatore North, and a depot station. Why: Coimbatore Jn is a through junction (the
  main line goes on north to Coimbatore North and east for Peelamedu, Irugur and Erode; the
  Mettupalayam branch leaves at Coimbatore North). Chennai, Bengaluru and the north's expresses run
  through, so they need a way off the map; Coimbatore also starts and ends 36 trains a day and has
  its coaching yard and pit lines beside the station (9 mapped yard roads), so it stables trains too.

## Sections

Double throughout, measured track spacing per section in `measured_spacing_m` (5.0–6.9 m). The first
section carries `single_lead` 0–697 m. The three ghat sections carry `split`.

## The ghat (Kanjikode – Madukkarai)

Two single lines, each its own mapped alignment. The research and the map agree on which is which:
**line A (1861) is the southern, shorter, steeper one beside NH544; line B (1974) the northern,
longer, eased one that loops into the forest** (NGT: A 1 km shorter Kanjikode–Walayar, 1.6 km
Walayar–Ettimadai; mapped: 1.0 and 2.0 km). **A is used westbound, B eastbound** (RoundGlass; IRFCA
saw both used either way). B lies left of A for an eastbound train all the way, so the game's
left-hand lanes fit without a crossing: **U (westbound) = line A on the main axis, D (eastbound) =
line B on its own axis.** (Indian Railways call the Shoranur-bound direction Down here; the game's
D/U stay "direction of chainage".)

| Split | Slot | B leg | A between the same points | Apart up to | Leaves A at (s, lateral) | Rejoins at (s, lateral) | B grade avg / max | B curves (tightest) |
|---|---:|---:|---:|---:|---|---|---|---|
| Kanjikode – Walayar | 7 | 11 513 m | 10 493 m | 2 416 m | 57 782, -9.2 m (0.63 km past KJKD; research 0.7 km) | 68 274, -42.1 m (150 m short of WRA) | 0.85% / 1.01% (cap 1 in 100) | 363 m |
| Walayar – Ettimadai | 8 | 8 127 m | 6 142 m | 1 792 m | 68 794, -27.8 m | 74 935, -6.2 m (2.3 km before ETMD; research 2 km) | 0.93% / 1.27% | 408 m |
| Ettimadai – Madukkarai | 9 | 2 614 m | 2 598 m | 135 m | 77 596, -6.2 m | 80 194, -6.2 m | 1.0% / 1.26% | 790 m |

- At Walayar the two lines pass the station 25.8 m apart, so the splits end and begin 150 m either
  side of the station point, 28–42 m off the axis; the station's D road is line B at -25.8 m.
  Between Ettimadai and Madukkarai the lines run as a plain double line 5–6 m apart except one
  130 m spread (split 9), as the research says.
- Each split carries its own `alignment` (x, rail height, z), `chainage`, `spans`, `bridges`,
  `curves`, `gradients` (every 500 m), `speed_zones` and OSM way ids. Its ends sit exactly on the
  main axis at (`diverge_s`, `diverge_lateral`) and (`converge_s`, `converge_lateral`), at the main
  axis's rail height (self-checked).
- **Gradients.** IRFCA: line A's ruling gradient is 1 in 65 Walayar–Palakkad, 1 in 50 at one point;
  line B 1 in 100. The SRTM profile is limited to 1 in 65 on A in the ghat (it reaches it: A climbs
  0.97% on average Kanjikode–Ettimadai, 1.16% Walayar–Ettimadai) and 1 in 100 on B Kanjikode–Walayar
  (B averages 0.85%, steepest 1.01%), 1 in 80 elsewhere. Unclipped SRTM would ask for 2.6% in
  places (canopy and cuttings): the caps keep the published character.
- **No summit.** The line climbs from 24 m at Shoranur to 213 m at Walayar, 310 m at Ettimadai,
  342 m at Madukkarai and 415 m at Coimbatore (432 m at the portal); the climb is steepest Walayar–
  Ettimadai. Research found no published summit either.
- **Elephant limits** (`speed_zones`, kind `elephant`, with `variants`): 65 km/h by day, 45 km/h
  18:00–06:00 for passenger trains, 25 km/h for goods at night, on both lines from the first split
  (57.78 km) to Madukkarai (82.38 km) on the main axis (lanes U and D) and over every whole B leg.
  The exact board positions are not published (the "13.9 km of A, 19.41 km of B" figures are
  unverified), so the zone covers the whole twin-line stretch, as the research suggests. An
  `alternatives` entry holds the 2022 High Court order (30 km/h at night Kanjikode–Walayar; may not
  be in force). The lead wires time of day.
- **Elephant underpasses:** two on line B between Walayar and Ettimadai (DT Next 2022-23: km
  505A/400-500 and 506/900-506A/00, about 18.3 m wide and 6 m high, composite girders, opened 2023).
  OSM does not map them; they are placed in proportion from the km posts on split 8 (s 4 817 and
  2 896) and added to its `bridges` as unmapped bridges. **Positions approximate.**
- **State border:** line A crosses it on the Walayar river bridge beside NH544's border bridge
  (IRFCA), `ghat.json` `state_border`.

## Bridges

15 mapped bridges on the main axis and one on each of the first two B legs (plus the two
underpasses). What each crosses (OSM features under the span):

| Axis, km | Length | Crosses |
|---|---:|---|
| main 12.63 | 44 m | river (Ottappalam) |
| main 48.00 | 178 m | river between Palakkad and Kottekad (research: about 170 m) |
| main 49.38, 49.72 | 44, 41 m | Malampuzha canals |
| main 55.10 | 16 m | stream |
| main 58.40 | 31 m | road (line A, just past the split) |
| main 68.31 | 28 m | Cement Factory Road (Walayar station south end; line B's twin is at its converge) |
| main 69.22 | 59 m | Walayar Lake outflow: line A's state-border bridge (OSM 961831849) |
| main 82.04 | 27 m | Palghat road SHU52 at Madukkarai (research says 72-77 m: OSM maps 27 m) |
| main 93.43 | 534 m | the Noyyal river and SH162, north of Podanur |
| main 96.66-99.21 | 22-38 m | Coimbatore city roads (Tiruchi Road NH181, Avinashi Road NH948) |
| split 7, 0.46 | 28 m | Velancheri Canal (research: "a pair of short bridges over the Velancheri Canal") |
| split 8, 2.04 | 21 m | Walayar Irrigation Canal (research: 10.865 N 76.831 E; OSM 10.8647 N 76.8308 E) | OSM tags a
2.7 km way north of Podanur `bridge=yes` (way 66068609): it is the embankment past the Coimbatore
tanks, left out (`suspect_spans`). Styles: `data/terrain/bridge_types.json` (sections for the 1862
line, its doubling, and line B; the A-line border bridge and the underpasses individually).

## Lakkidi's loops and its level crossing (6 December)

Mapped: the loops (ways 635723713, 635723714) run from s 19,113 to 20,027, the platforms stand at
s 19,630 to 19,809, the station node at 19,779, and the open level crossing (s 20,064.6) crosses
the two main lines 37 m beyond the loops' east points. `station_overrides/LDY.json` puts the east
fan at the mapped points (`yard_half_R` 248 m), keeps the roads at the game's 1,040 m (west fan
792 m out) and builds no crossovers at the east end (none is mapped; they would stand on the
crossing). The crossing is on plain line again; `build_level_crossings.gd --new-lines` must be
run to build it.

Line B's ends: where it leaves and rejoins line A the builder now uses the split's
`diverge_lateral` / `converge_lateral` (it used the section's spacing: a 3.7 m step at Kanjikode,
1.0 m before Ettimadai, 0.3 and 1.0 m between Ettimadai and Madukkarai). `docs/track-kinks.md`.

## Level crossings

`level_crossings` lists the OSM crossings on each axis (one per road). Onmanorama (July 2025) says
Lakkidi's is the only one still open between Shoranur and Palakkad; the others there are marked
"may be closed" (`status`). One crossing between Kanjikode and Walayar has a "honeybee" sound alarm
(which one is not stated; `ghat.json` takes the first).

## Scenery root `data/routes/kerala_palakkad`

As `kerala_north`: `elevation/` (SRTM, 4096 m tiles, only keys no other root has), `tiles/` (512 m,
OSM land cover, water, roads, buildings, railways, platforms, the tile mask), `index.json`
(`elevation_tiles`, `scenery_tiles`, `feature_counts`, `replaces_kerala_north_tiles`), `ghat.json`
(below). 1,683 scenery tiles, 154 elevation tiles (39 more keys already exist in other roots), 45 MB;
48,638 buildings, 11,954 road ways, 1,051 water bodies, 895 streams, 1,020 land-use areas, 94 forest
polygons, 64 named industrial sites (Malabar Cements at Walayar, ACC Madukkarai, BEML, Instrumentation
Ltd, the Kanjikode steel works, HPCL...). OSM maps no wind turbines in the corridor. The corridor is 1.8 km either side of the main axis **and of every B leg**, so the forest
between the two ghat lines is complete.

**Overlap.** Near Shoranur the line runs inside kerala_north's corridor: those tile keys are listed in
`index.json` `replaces_kerala_north_tiles`: **54 keys, x -8..-1, z -175..-167** (the first 4 km
east of Shoranur). A tile here replaces kerala_north's tile of the same key,
so this root's tiles there also carry the Kozhikode line's corridor (the coast axis' 1.8 km band
within 4.5 km of this line). They do **not** carry the Nilambur branch's or the chord's corridor
beyond that: the shoranur engineer's root must be complete for any key it shares, or the lead orders
the roots.

## What a renderer must do (needed changes; no game script was edited)

1. **Load the root.** `game/geographic_data.gd` reads scenery roots from a fixed list `[INLAND,
   NORTH]`; add `res://data/routes/kerala_palakkad/` after NORTH (later replaces earlier) when
   `palakkad_line` is on, for both scenery tiles and elevation tiles.
2. **Bridges of the new axes.** The line's and each split's `bridges` on their own slot chainage
   (base 800 000; splits 2 800 000, 3 200 000, 3 600 000), styled from `bridge_types.json` sections
   whose `from`/`to` are in those merged numbers.
3. **`ghat.json`:**
   - `forest_kinds` + `forest_stretches` (axis, s range, both sides, `clearance_m` 10–15 m) and
     `forest_polygons` (OSM forest polygon id → kind): plant `kerala_deciduous` (teak, Terminalia,
     bamboo, 12–20 m, cover 0.7, lantana understorey), `tn_dry_scrub` (Prosopis/Acacia, 6–12 m, cover
     0.45, dry grass and rock) or `teak_plantation` (rows, 15–22 m). Seasonal colour: green Jun–Nov,
     yellowing Dec–Feb, largely leafless grey-brown Mar–May. Wet-green west of Walayar, dry-brown east.
   - `earthworks`: cuttings and embankments per axis from SRTM (canopy can deepen cuts) with a
     `material`: `gneiss_rock` (grey rock faces, steep) in the ghat, `red_soil` for shallow ghat cuts,
     `laterite` elsewhere (today's look). Two solar-lit cuttings on line A (lamps both sides).
   - `elephants`: underpasses (a cleared track and stream bed under an 18.3 m composite girder, 6 m
     clear), ramps (3 earth ramps each side over 250 m), fences (`solar_fence_ground` 1.5 m wires on
     posts, `old_rail_fence` rails on rail posts, `elephant_proof_trench` 2.5 m wide), 12 AI camera
     towers (about 15 m lattice masts with two cameras and a solar panel, 500 m apart, 5 on A and 7 on
     B), solar lamps along line B Kanjikode–Walayar, warning and speed boards, the honeybee-alarm
     crossing.
   - `state_border` and `border_boards` ("WELCOME TO TAMIL NADU" / "WELCOME TO KERALA").
   - `industry` (named OSM industrial/quarry sites with a `look`: cement works as preheater tower,
     kiln, silos, conveyors; quarries as stepped benches) and `points` (OSM wind turbines, towers,
     peaks: draw wind turbines on the ridges around Kanjikode).
   - `climate.dust`: a brown/grey cement-dust tint on ballast and ground around Walayar station.
4. **Station boards in Tamil.** `signs[].script == 'Tamil'` for Ettimadai, Madukkarai, Podanur and
   Coimbatore: the nameboard needs a Tamil-capable font (none is in the project; e.g. Noto Sans Tamil,
   OFL, would need an asset-register entry) and the Tamil Nadu order (Tamil, Hindi, English).
5. **Horizon.** `horizon` added 123 distant-hill tiles for the Gap (Nilgiris/Walayar hills north, Anamalai
   and Nelliampathy south); `build_horizon.py` now includes this line for a full rebuild.
6. **Level crossings** of the new axes (`tools/maps/build_level_crossings.gd` reads the coast's).

## Not checked, reconstructed or uncertain

- Not seen rendered: everything (above).
- Reconstructed: platform faces where OSM maps none (table), throats, signal positions, the
  underpass and fence/tower positions, forest kinds and heights, the cut materials.
- Rail heights are SRTM-derived and grade-limited, not surveyed (Kanjikode 116 m against 84 m given
  for the town; Chullimada 144 m against 178 m).
- Madukkarai has 2 faces against 3 (IRI): no mapped road has room for a third. Coimbatore 6 (one island face reconstructed).
- Hindi names other than PGT, ETMD and CBE are drafts.
- The level crossings Onmanorama says are closed may still be in OSM.

## The prepared day

`lines/palakkad.json` is under `data/routes/kerala_coast/`, so it un-seals the shipped day, as
expected for a new line: `node tools/reseal-day.mjs --check` prints "NOT sealed. Railway data
changed since the day was made (a real re-make is needed): data/routes/kerala_coast/lines/palakkad.json"
and `tools/verify-timetable-variants.mjs` fails the same way; with the file moved aside the check
passes ("sealed (replay check)"). The game itself does not read the file yet (the current loader
opens `kottayam.json` and `kozhikode.json` by name), so with `palakkad_line` off nothing else changes.
`node --test tests/day_seal.test.mjs` passes. Godot tests were not run on this PC.

## Integration in the game (rest/core, 4 December)

The line builds and runs behind `palakkad_line` (docs/rest-of-map.md, "M1/M2 as built").
`plan` now makes these changes to what is described above (the tables above are the
mapped facts; these are the game's):

- **Junction (5 December: as mapped).** The axis starts on the mapped single leg 40 m beyond
  the east split (node 5996298187, 597.8 m from SRR; Shoranur's joint is the split, lane `M`
  of its single east end) and follows the leg (1180723011, 827738579, crossover 635768007) to
  the east junction E on the north track, then the double line. The leg is **single**: A cabin
  (`cabins`, SRRA, a plain-line junction at E with the mapped crossover 514576194) splits the
  first section with `single_before`. B cabin (SRRB, on the coast, the Thrissur leg's junction)
  is in this file too, since the real Shoranur end exists whenever this line does. West of E
  the axis runs beside the leg so that the game's leg (lateral eased from 0 to the north
  track by smoothstep) lies on the mapped leg (within 1.1 m). Length 100.898 km. The old
  fan junction with its 300 m arc and the double start are gone. docs/shoranur-junction.md.
- **Walayar (5 December: as mapped).** Walayar's Down roads stand on line B: the station's
  Down lane is on split 7's axis (`lane_axis` in its operations entry, offsets from the Down
  main), split 7 runs on through them to their east fan (`station_end`) and split 8 starts
  there (`station_start`). Line B's roads follow the mapped track within 1.4 m (the loop
  within 1.4 m of its mapped offset); the 1.6 km / 453 m and 2.1 km / 413 m reconstructions
  and the 1 in 80 grade cap on split 7 are gone. Split 7 is 12.14 km, split 8 7.98 km.
  Walayar still has no crossovers (none mapped between the lines at the station).
- **Still reconstructed in the ghat** (`reconstructed_ends`): Kanjikode east, 503 m, at most
  41 m off line B (R 251 m); Ettimadai east (split 9), 212 m, 21 m off (R 266 m). Both legs
  leave line A inside the station's own throat: Kanjikode's Down roads are line B's track at
  -9.7 m with station crossovers at the west end (crossovers between two axes are not built; since 6 December the east crossovers are built on the main axis, see the end of this file),
  and Ettimadai is a two-road halt whose Down road is both legs' meeting point. Putting their
  Down lanes on the split axes (as Walayar) would need crossovers across axes (Kanjikode) or a
  split starting inside a halt's roads (Ettimadai): not done.
- **Platforms against the research.** Coimbatore now has 6 faces (road 4, +20.8 m, faces both
  ways: an island between it and the Up main, as the research's 6 platforms). Madukkarai keeps
  2 of 3: its mapped roads are 3.3-5.2 m apart (no island fits beside any of them); the third
  platform has no mapped track to stand on.
- **Elephant limits** are in force in the sim at the simulated clock (65 by day, 45 from
  18:00 to 06:00) on every track overlapping the zones, station roads included. The
  zone starts at split 7's diverge (57.96 km).
- **Podanur and Kanjikode against the map (6 December, `next/podanur`).** Podanur's running
  lines are the middle road (Down, fed by the west Madukkarai track) and the east road (Up),
  4.24 m apart, with 100 m crossovers; the west road, which is the Pollachi line's, is a Down
  loop (it had been the Down main, 24.29 m from the Up, with 318 m crossovers). Kanjikode's loop
  between the mains is an Up (line A) loop, as mapped, and it has its east crossovers (the Down
  line's points on the main axis before line B leaves, the Up line's on line A: "crossovers
  between two axes" above were not needed); its roads stand 30 m west of the station node,
  clear of the level crossing 372 m west.
  `tools/maps/palakkad_stations.py` writes both into the line file and must be run after
  `plan`. Not built: Walayar's siding links between lines A and B, the Bypass and the Pollachi line. What the map
  shows, what is built and why the rest is not: docs/palakkad-line-junctions.md, "Rebuilt on
  6 December 2026". Tests: `tests/test_palakkad_stations.gd`.
