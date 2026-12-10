# Station dressing (night of 10 December 2026, agent "stations")

The stations now look like the ones in the user's own video (Kollam, Kayamkulam,
Chengannur, Kottayam, Cherthala, Turavur; `.local/scenery-agents/reference/`, private).
Before, a platform was a flat grey slab with a yellow line, a grey face wall, cream
columns with a brown sleeve and blue number boards. Nothing moved: every column, bench,
bin, lamp post, board, screen, stair and the walker's obstacles stand where they stood;
only how they look changed, and a few small things were added on columns and lamp posts.

Code: `game/station_dressing.gd` (all choices and the new pieces), hooked from
`station_platform_civil.gd` (floor bands, face paint, sheds), `station_furniture.gd`
(benches, bins, water, stall, number boards), `station_platform_boundary.gd` (picket
fence), `station_lighting.gd` (banded lamp posts), and the shaders
`shaders/station_surface.gdshader` (floor styles 4-7, wear, drains, moss) and
`shaders/station_boundary.gdshader` (peeling face paint). Test:
`tests/test_station_dressing.gd`.

**Off switch:** `TRAIN_GAME_NO_STATION_DRESSING=1` draws the R122 look (for GPU
comparisons). The shader wear (stains, spit, patches, moss in joints, drain gratings)
stays on with it: it costs no geometry.

## What a platform looks like now

From the track outwards:

| | Halt | Crossing station | Town station | Major station |
|---|---|---|---|---|
| Face (track side) | faded pink or red oxide, peeling | red oxide / maroon, peeling | same | same |
| Nose paint | white, orange (Cherthala) or yellow | same | yellow | yellow |
| Band behind the coping | plain cement (one halt in three: red pavers) | red-brown interlocking pavers 1.45 m | red pavers 1.7 m, half with the yellow tactile line | red quarry tiles 1.55 m + yellow tactile line |
| Main floor | pale cement bays | grey cement bays | Kota/granite tiles, one in three black-and-white chequer (Kayamkulam) | grey granite tiles |
| Rear | white picket fence with orange posts | picket fence at one in two, else the cream wall | cream wall | cream wall |
| Benches | orange-topped concrete on pale blue pedestals | same | half red steel benches with backrests | black granite slabs |

- **Floor styles** (`station_surface.gdshader`, UV2.x integer = style): 4 red-brown
  stretcher-bond pavers 22 x 11 cm, 5 red quarry tiles 20 cm, 6 black-and-white chequer
  40 cm, 7 yellow tactile tiles with domes. Bands keep at least 1 m of the main floor.
- **Wear in the floor** (all generated platform floors): bays re-laid in grey cement,
  dark stains where people wait, red-brown betel spit spots, betel and grime round the
  foot of the shed's columns, moss and grass in the joints out in the open, cast-iron
  drain gratings every 15 m along the rear of side platforms.
- **Face**: the paint flakes off in blotches to grey cement and pale primer, with a
  soot band under the coping and algae runs (`station_boundary.gdshader`, UV2.y = peel).
- **Sheds**: blue colour-coated sheet (half the stations), galvanised grey or brick red;
  white steel trusses and columns; white valance boards; gutters along the eaves and a
  downpipe on every third column; column feet on a concrete plinth with a rusty collar
  and black-and-white bands.
- **Column seats**: the old white steel seat round every third column is now the
  station's bench (orange-topped concrete, black granite or red steel) in two halves
  either side of the column, in the same 2.1 x .48 m footprint.
- **On the columns**: fire buckets on a red stand (one column in six), a notice board
  above head height (one in six), the station clock (a double-faced drum) on the column
  nearest the middle (not at halts).
- **Furniture**: number boards in white enamel with black numerals in rust-red frames;
  a number board on a rust-red arm off the first and last lamp posts of each platform;
  stainless funnel drinking-water basins on cement pillars with taps; a tea stall with
  a red, yellow and green signboard band and packets; green bins with yellow lids.
- **Lamp posts**: black-and-white banded foot (Kollam), white lamp heads.

## Walking and placement rules

- Positions other code reads are untouched (benches `bench_lateral` and the lamp-post
  midpoints, columns every 12 m, lamps, boards, screens, stairs, kiosk).
- New things under 1.9 m stay inside the column's own obstacle on the walker's map
  (`platform_navigation.gd`: .16 m + .2 m walker radius): fire buckets reach .25 m from
  the column's centre. Notice boards and clocks are above head height; arm boards 4 m up.
- The picket fence stands on the platform's rear .2 m, which is not walkable.
- Benches, bins, the water stand and the stall stay in their old footprints.
- Nothing new is nearer than 2.5 m to a track centre below 4 m.

## Cost

The new pieces go into the station's existing batch (one mesh per finish per station),
so they add almost no draw calls. Small, dense things (the picket fence, fire buckets,
notice boards, clocks, arm boards, gutters, downpipes, the stall's packets) go into one
extra surface per station, `Railway_station_dressing`, drawn in the furniture finish
**without shadows** and only within 400 m (`station_dressing.gd finish_unshadowed`).
The paving, wear, drains and peeling are shader work on surfaces that were already drawn.

## Measured

`tools/look.gd`-style captures at 1600 x 900 (`--gpu`), dressing off
(`TRAIN_GAME_NO_STATION_DRESSING=1`) and on, back to back, same build, 10 Dec 2026 ~03:00.
Views: `plat` = standing on platform 1, 1.6 m eye, looking along it; `cab` = the
driver 60 m before the station's middle; `aerial` = 45 m out, 40 m up.

| Place | View | Draws off / on | Primitives off / on | Added |
|---|---|---|---|---|
| ERS (major) | plat | 3194 / 3195 | 9,472,149 / 9,570,544 | +98 k |
| ERS | cab | 3191 / 3192 | 9,415,585 / 9,518,328 | +103 k |
| ERS | aerial | 2110 / 2111 | 7,315,672 / 7,414,467 | +99 k |
| EZP (halt, picket fence) | plat | 3338 / 3338 | 9,783,669 / 9,797,413 | +14 k |
| EZP | cab | 3448 / 3449 | 9,874,691 / 9,926,434 | +52 k |
| EZP | aerial | 2189 / 2190 | 11,970,779 / 12,022,702 | +52 k |
| KTYM (major) | plat | 3324 / 3325 | 9,323,524 / 9,421,956 | +98 k |
| KTYM | cab | 3272 / 3273 | 9,523,265 / 9,625,952 | +103 k |
| KTYM | aerial | 1901 / 1902 | 8,972,729 / 9,070,965 | +98 k |

At most +0.11 M primitives and +1 draw call in a dense view (budget for the night:
+1.0 M, +150). The +100 k at the big stations is mostly the column feet (plinth,
collar, three bands: about 50 triangles more per column, through every shadow cascade).
GPU milliseconds were not comparable tonight (five agents rendering); measure on a quiet
PC with the off switch. A first version with the fence in the shadowed batch cost
+430 k at Ezhupunna.


## Round 2 (same night, 02:40-)

- **Red band wear** (shader, styles 4 and 5): tiles a shade apart, one in ten replaced
  in a duller, browner red, a few broken out to the grey bed, dirt in the joints, the
  red worn dull along the line where people walk.
- **Footbridges** (`footbridge_sides`, `footbridge_stair`, `footbridge_roof`, `fob_board`;
  hooked from `station_platform_civil.bridge` and `station_furniture.footbridge_roof`):
  full-depth Warren lattice girders in grey paint along both sides of the deck (2.6 m,
  an X of flats every 1.6 m, kick plate, mid rail) instead of the old picket railing; a
  blue corrugated sheet roof (the shed finish) with a ridge cap and white valance, tube
  lights under it (emissive only); each stair with worn steel nosings, plate stringers,
  pipe handrails on posts and its own blue sheet roof on posts standing on the stringers;
  a yellow "മേൽപ്പാലം ഉപയോഗിക്കുക / USE FOOT OVER BRIDGE" board on each stair. The deck,
  columns, treads and every landing stay where they were; the stair dressing keeps inside
  the stair's obstacle on the walker's map (tested).
- **Platform ends** (`platform_end`): a "passengers must not cross the lines" board
  (Malayalam and English) on a post in the rear .2 m of the platform's last metre, its
  board over the floor above head height, facing back along the platform; a trolley path
  of precast slabs across the face's own track at the ramp's foot, at rail level with the
  flangeways open, left out within 15 m of a signal on that road (the starter stays clear)
  and where another track comes within 4.2 m.
- **Stop markers** (`stop_markers`): a yellow panel painted on the platform face with 12,
  16, 20 or 24 where the head of an LHB rake of that length stops each way (the sim stops
  a train centred between its berth limits, `sim/berth_clearance.gd marker()`), only
  where that train fits. The existing coach-position displays are unchanged.
- **Station building, platform side** (`building_wall`, the Kerala halt and roadside
  buildings of `kerala_station_building.gd`): a painted name board over the way in
  (BOOKING OFFICE) and each platform door (STATION MASTER, WAITING ROOM, PARCEL OFFICE,
  LADIES WAITING ROOM; Malayalam over English, Label3D in the chunk's Nirmala font), the
  station master's brass bell on a bracket with its rope, a first-aid box, a red letter
  box, timetable boards between the windows, ceiling fans under the veranda roof and a
  tube light (emissive) by each bay. All on the wall or the veranda roof, behind the
  platform's rear edge. The large and heritage buildings and the authored ones are not
  dressed.
- **Fans under the sheds**: a ceiling fan from the tie beam in every other bay, clear of
  the hanging boards and screens, behind the column line (not at halts).
- **Walker's map** (`platform_navigation.gd`, now edited): side-platform benches and bin
  pairs, and the water stand and tea stall on every face, are obstacles, from
  `station_furniture.footprints()`, which follows `draw()` exactly. Tested: nobody of
  the planned waiting crowd stands inside one (seated people sit on the benches).

Not done in round 2: water columns and hydrant standpipes between the tracks (they stand
in the six-foot; left for a clearance review), broken coping at the ends.

## References

Judged against the frames of the user's own video (`.local/scenery-agents/reference/`,
private; not committed): 03 (Kollam slabs, banded lamp post), 04 (red paver band, orange
benches on blue pedestals), 05 (concrete bench at a white column), 06 (blue sheet shed,
maroon face), 28 and 44 (halt: pink-maroon face, white picket fence with orange posts),
31 (Chengannur: number board on a rust-red arm, funnel water basin), 41 (big shed: red
face peeling to grey and white, white trusses, black benches), 63 (red steel benches,
green bin), 65 (red edge, orange bench), 68 (Kayamkulam: chequered floor, red tiles,
yellow tactile strip). Pictures: `.local/night/stations/` (before/, final-on/, final-off/).

## Known limits

- The walker's map (`platform_navigation.gd`, not changed) has no obstacle for the
  benches, bins, water stands and stall on side platforms (only on islands); that was so
  before tonight. The new fire buckets stand within the column's own obstacle.
- Not done: the station master's door and board, the pipe railing with the green water
  pipe between the tracks (it stands in the six-foot, a lineside-clearance question),
  Blender models (everything is batched boxes and shader work).
- The shader wear (stains, spit, patches, moss, drains) shows with the off switch too.

## Threads (docs/thread-audit.md)

Station chunks build on worker threads. The dressing adds no library model kinds, no
textures, no fonts measured and no lazily made shared state: `station_dressing.gd` has one
static, `ON`, set when the script loads (it is preloaded by `station_platform_civil.gd`, so
on the main thread) and only read after. Builders write only into their own station's
batch (`MeshBuilder`) and `root`; `finish_unshadowed` reads `materials.furniture` and
makes its own mesh and node. The number-board numerals are `Label3D` nodes like the old
boards' (no text measuring). `_civil()` resolves `station_platform_civil.gd` with `load()`
(already loaded and cached: the chunk preloads it) because a preload back would be a cycle.
The banded lamp-post mesh is made once in `station_lighting.gd` `_init`, on the main
thread, as the old one was.

## How to rebuild

Nothing to import or build: all of it is GDScript and shader code, drawn when a station
chunk builds. `tests/test_station_dressing.gd` holds the placement rules.

### Measured after round 2 (02:50, same method, plat view 45 m past the middle)

| Place | View | Draws off / on | Primitives off / on | Added |
|---|---|---|---|---|
| ERS | plat | 3343 / 3351 | 10,434,901 / 10,528,154 | +93 k |
| ERS | cab | 3203 / 3204 | 9,612,127 / 9,720,989 | +109 k |
| ERS | aerial | 2123 / 2124 | 7,595,273 / 7,704,168 | +109 k |
| EZP | plat | 3384 / 3384 | 10,810,737 / 10,872,653 | +62 k |
| EZP | cab | 3451 / 3454 | 10,439,175 / 10,500,252 | +61 k |
| EZP | aerial | 2210 / 2210 | 12,731,166 / 12,793,083 | +62 k |
| KTYM | plat | 3378 / 3381 | 9,533,970 / 9,642,904 | +109 k |
| KTYM | cab | 3288 / 3284 | 9,727,354 / 9,845,723 | +118 k |
| KTYM | aerial | 1910 / 1906 | 9,167,526 / 9,285,896 | +118 k |

Everything together: at most +0.12 M primitives and +8 draw calls (the Label3D boards
near the camera). The footbridge's lattice is cheaper than the picket railing it replaced.

## What to playtest

- Stop at Kollam, Kottayam and Ernakulam Jn and walk the platform (F9 solo drive, or on
  foot): red tile band, tactile line, peeling face, blue sheds, fire buckets, clock.
- Pass a halt (Ezhupunna, Turavur, Vayalar): pink face, white picket fence with orange
  posts, orange-topped benches.
- Look at a platform end in daylight: moss in the joints, the number board on its arm.
- At night: the boards are lit faintly (the white enamel glows like the old blue ones);
  the tube lights on the station building's veranda and under the footbridge roof glow.
- Walk on foot into a bench, a bin, the water stand and the tea stall on a side platform:
  the walker now stops at them.
- From the cab: the stop markers (12/16/20/24) painted on the platform face, the
  trolley path at the ramp foot, the blue-roofed lattice footbridge.
