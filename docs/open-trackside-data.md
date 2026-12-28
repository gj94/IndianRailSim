# Real houses and trees beside the line

The houses and trees beside the line are built from what really stands there: every building the
satellite pictures show, with its own size and heading, and the trees where the canopy is, as
tall as it is. It began on 24 December 2026 with the 40.6 km between Kollam and Kayamkulam. Since
27 December 2026 the data can be made for every running line (1,371 km with the split roads). Before, the few
buildings OpenStreetMap has were filled up with invented homesteads (`docs/kerala-scenery.md`) and
the trees were scattered by land class. A tile without data is still built so.

`TRAIN_GAME_NO_OPEN_TRACKSIDE=1` starts the game without it. In code,
`game/open_trackside.gd` `enabled` can be turned over at any time; tiles built after that follow it.

## The data

| | Source | Gives | Does not give |
|---|---|---|---|
| Buildings | Google Open Buildings v3 | outline, area, a confidence | height, use, roof |
| Heights | Google Open Buildings 2.5D Temporal, year 2023, 0.5 m | how high the roof is, for about two buildings in three | floors, roof shape; a third of the area has no value |
| Trees | WRI and Meta canopy height map v2, about 1.2 m | height of the canopy at each point | species |
| Coconut | Descals 2023, coconut palm map for 2020, 20 m | closed coconut groves | scattered palms in gardens |
| Roads, water, uses | the game's own OpenStreetMap tiles | what a house must keep off, which is a school, a mosque, a shop | most houses |

Licences and credits: `docs/assets.md` and `assets/open_trackside/README.md` (CC BY 4.0 for the four
new sources; the loading screen and F1 name them, the package's MAP-DATA-LICENSE.md carries them).

## Making it again

`P` is a 64-bit Python 3.13 (Blender's own will do), `D` a folder outside the project. The packages numpy,
rasterio, pyproj and shapely stand in a folder given with `--python=`. Eight commands, in this order:

    P tools/maps/open_trackside_sources.py fetch --data=D   # about 4 GB; goes on where it stopped
    P tools/maps/open_trackside_sources.py check --data=D   # must end with ALL GOOD
    P tools/maps/open_trackside_sources.py clip  --data=D   # the buildings near the lines
    P tools/maps/open_trackside_heights.py fetch --data=D   # 5.2 GB: how high the buildings are
    P tools/maps/open_trackside_heights.py check --data=D   # must end with ALL GOOD
    <godot> --headless --path . --script res://tools/open_trackside_tracks.gd -- --out=D/tracks.json   # every track and platform
    P tools/maps/open_trackside.py --data=D --jobs=6        # about 45 minutes
    P tools/maps/open_trackside_check.py --data=D           # nothing on a track, platform or road; must end with ALL GOOD

`list` instead of `fetch` prints what would be fetched and how big it is. `--only=coast_0,kottayam`
makes some packs again and leaves the others. The alignments are read from `data/routes/`; nothing there is written.

**What is fetched.** Eight whole building files (S2 cells `3b01 3b03 3b05 3b07 3b09 3ba7 3ba9 3bab`). Of the 37 canopy
files only the blocks near a line are read: a file is a zoom-10 map square cut into blocks of 512 pixels (about 0.6 km), and
every block within 2,350 m of a rail is taken (the 1,500 m the game draws, a tile's corner and a margin). They are
written into a sparse copy of the file, and `<file>.blocks.json` lists every block that was asked for.

**What is fetched of the heights.** The whole layer is 156 GB for our 17 squares. Read are only the blocks of 256 m with a building within 500 m
of a line, or one of 350 m² or more within 1,500 m: 39,416 blocks of 168 files, the bands for height and for "is a building".
They are kept in steps of 0.25 m. A block that fails stops the run; a block the source itself has nothing for is kept as "not
measured", never as 0 m, and `check` reads each of those again from the source.

**A failed read cannot become "no trees here".** A block that fails is asked for again and then stops the run; it is never written as
zeros. The builder stops when it needs a block that is not in the list. `check` compares the list with the alignments, reads every
block that came out empty from the source again, and twelve others of each file, and looks for impossible heights. The two files
that are here whole (`1233211203`, `1233211221`) were compared block by block, 1,767 blocks: the same.

## From the data to the game

`tools/maps/open_trackside.py` decides everything that does not need the built railway:

- An outline becomes one rectangle, or two or three when it is an L or a T.
- It keeps 6.5 m from the middle of every loop and yard road. The simulation lays those and the platforms, no file has them:
  `tools/open_trackside_tracks.gd` writes them down. **New tracks or platforms: write them again, then build the packs again.**
  78 houses that stepped back from a road stand 4.5 to 6 m from such a track. The depots of the game are invented and lie where houses stand in
  life: about 7,400 houses give way to depots, loops and yard roads.
- It is dropped in water, on sidings and platforms, on the railway's own land, or inside
  another one. Up to 4.5 m it is moved instead (off a road or railway land), or
  trimmed against its neighbour. OpenStreetMap's plain houses are replaced; its named or
  special buildings (stations, temples, schools) stay, as far as the game draws them (220 m from a rail). Farther out
  the open data's own building stands and takes the use from the map.
- By size, shape and place it is a house, a lean-to or kitchen, a shed, a hall, a shop or a larger
  block; it gets its storeys (below) and a front, towards the nearest road or away from the line.
- Trees are the tops of the canopy raster, highest first, each keeping 2 to 6 m round it. What canopy
  is left without a top gets a tree of its own height, so the cover follows the map. Rubber stands in rows.
- Beside the line (to 40 m) the top of a crown is often its edge towards the cleared strip. There the trunk goes under the middle of
  the crown, and a tree over 6 m stands at least 12.5 m from the track's middle, behind the railway's wall.
- An 8 m grid of cover and height goes with every tile, and a 32 m grid of the kind of land and the coconut
  palms' share.

Tiles within 220 m of a rail get houses to 300 m and all their trees. The rest of their houses, and all those of the tiles up
to 1,500 m out, are "far houses": place, size, heading, storeys. The game draws them as a box with a roof and one pane
(about 14 triangles), in the tile's own mesh.

The result is one file for about 20 km of a line, `assets/open_trackside/<line>_<km>.bin`, and one `index.json`. It is
rendering data and must never go into `data/routes/kerala_coast/`, whose files seal the prepared day. The first stretch's
two files in `data/scenery/open_trackside/` are of the format before; they are used only for a tile the new folder does not have.

At start the game reads the index alone. A tile's data is read by the builder thread that needs it and goes when the tile is built.

### How high a building is

In this order: the floors OpenStreetMap gives (`building:levels`), the measured height, a guess. The map's floors count only for a building that
fills at least a third of the outline that has them: one outline of ten floors lies round forty huts at Coimbatore. A school or a place of worship
without mapped floors gets at most five.

The height is the 80th percentile inside the rectangle, only where the source is sure enough that there is a building; each wing is
measured by itself. Floors are (height - 0.8 m) / 3 m. `open_trackside_heights.py known` compares this with the 4,397 buildings
of our map for which OpenStreetMap knows the floors and the source has a height:

| Footprint | Buildings | Mean error, floors | Within one floor |
|---|---|---|---|
| under 80 m² | 586 | 0.5 | 96 % |
| 80 to 200 m² | 1,815 | 0.7 | 92 % |
| 200 to 400 m² | 956 | 0.9 | 84 % |
| 400 to 1,000 m² | 711 | 1.5 | 70 % |
| over 1,000 m² | 329 | 2.3 | 53 % |

- **From 200 m²** the height says how tall a building is (correlation 0.6 to 0.9), so it is used as it is and goes to the game.
- **Under 200 m²** it hardly tells one floor from two (correlation 0.3), about as well as always guessing the commonest number.
  There it decides only: under 6.5 m one floor, over that two, from 11.75 m more (at most 2 floors under 45 m², 3 under 80, 5 under 200).
- A narrow tower reads too low: the source is about 4 m sharp. Of the buildings with six floors or more, 92 % under 200 m² and 74 % between 200 and
  400 m² are more than one floor short, by three or four floors; over 400 m² it scatters both ways. Where OpenStreetMap gives floors they are always taken.
- Round Ernakulam 86 % are within one floor, Kozhikode 81 %, Thrissur 86 %, Thiruvananthapuram only 42 % (194 buildings, many of
  them narrow towers).
- **Guessed** is what has neither, about a third: from size and how built-up the place is, and within 1.8 km of the main station of
  Ernakulam, Thrissur, Kozhikode, Thiruvananthapuram, Coimbatore and Madurai three to six floors for a big building on a street.

### The file format (version 3)

`index.json`: `packs` names the files; `tiles["x_z"]` is `[pack, offset, packed bytes, raw bytes, 1 = houses and trees, 0 = far]`. Each tile is
packed by itself with deflate. Little-endian, one after another:

| Part | Layout |
|---|---|
| counts | five u16: houses, houses of the next tiles close to the seam, trees, far houses, map buildings replaced |
| a house, 22 bytes | s16 x, z (1/40 m); u16 width, depth (cm); u16 heading (65536 = half a turn); u8 kind; u8 storeys; u8 front (bits 0-1), party walls (2-5), road in front (6-7: none, path, street, main road); u8 town (0-255); **u8 measured height (0.25 m; 0 = not measured, or too small a building to trust it)**; u8 use; u8 part (0 = main block); u8 region; u16 group; u16 spare |
| trees, by column | u16 x[], u16 z[] (1/127 m); u8 height[] (0.2 m), crown radius[] (0.05 m), how far it stands out[] (0.05 m), kind[] |
| far houses, by column | u16 x[], z[] (1/127 m); u8 length[], width[] (0.4 m), heading[] (256 = half a turn), kind x 8 + region x 64, storeys[] |
| replaced | a letter and a u64 for each OpenStreetMap id |
| grids | 64 x 64 cover (0-255), 64 x 64 height (0.2 m), 16 x 16 setting, 16 x 16 coconut share |

Uses: 1 school, 2 hospital, 3 worship, 4 industry, 5 flats, 6 shops, 7 hotel, 8 public, 9 farm. Regions: 0 coast,
1 inland, 2 Palakkad gap, 3 Tamil Nadu. All parts of one building stand in the tile of its main block.
Version 2 differs only in the far houses, whose storeys (up to eight) stood in the bits below the kind; the game still reads it.

### Which kind of tree

No open map names the species of a single tree. What is known and what is guessed:

| | From |
|---|---|
| **Known** | how tall, how wide a crown, how far it stands over its neighbours, water beside it, height and slope of the ground |
| **Known, for closed groves** | coconut, from the 20 m map. It is right for Tirur to Kozhikode, Guruvayur, Nilambur and Pollachi |
| **Guessed from evidence** | coconut elsewhere on the coast: the map shows none in the gardens of Alappuzha and Kayamkulam, though they are full of palms. There a palm is more likely the more the crown stands out |
| **Guessed from region and land** | rubber (Kottayam, the Palakkad and Nilambur foothills), teak (Nilambur), palmyra (Palakkad gap, Tamil Nadu), neem, tamarind and thorn (Tamil Nadu), casuarina (sandy shore), mangrove (backwater edge), areca, banana, jackfruit, mango, cashew, bamboo |

The same tree gets the same kind at every build. `KINDS` in `game/open_trackside.gd` names the models of a kind (their sizes stand in
`game/tree_models.gd`, `docs/trees.md`); of several the one nearest the measured height and width is the likeliest. A model is drawn at 0.7 to
1.4 times its size. Where that is not the measured height a kindred kind stands (`SMALLER`, `TALLER`): a mango of 5 m becomes a
garden tree, a bush of 5 m too. Plantation trees and palms may be smaller, they are planted young. Over 24 m the tallest model is drawn at 1.6.

## In the game

A scenery tile that the data covers (`geographic_scenery_chunk.gd`, `open`) takes its houses
from it in place of the homestead infill and the invented shop rows. What only the built railway
knows is tested there: station sites, yard roads, signals, bridges, ground that falls more than 3.2 m under
a house. `game/open_trackside_houses.gd` then puts up each one. Trees within 42 m of a running line (coconut palms 80 m, 18 m of a yard road) are
models, farther out billboards, bushes too; the height is the measured one. Undergrowth, hedges and the shaded garden floor follow the
cover grid. Tiles farther out scatter billboards by the grids. What was invented for a region (rubber rows, avenues, woods) is left out
where the data has the trees.

Yards, compound walls, washing, people and traffic are the same scenery as before
(`docs/village-scenery.md`, `docs/line-life.md`); they find the new houses by themselves.

## Looking at it, and comparing

    look.gd --at="xz:31526,101950" --views=cab,coach-l,coach-r,aerial --aa
    look.gd --at="KPY;TVC;off!KPY" --views=cab --gpu --drive=20 --speed=30 --trace

`off!` builds that place without the data, in the same run (go somewhere far in between).
`--drive` moves the train and the camera on and prints the frame times. `tools/open_trackside_probe.gd`
builds tiles headless both ways and prints time, houses, trees and triangles.
`TRAIN_GAME_OPEN_TRACKSIDE_DEBUG=1` prints for each tile what was refused and why.
Rules are in `tests/test_open_trackside.gd`.

## Cost, all lines

Running journeys, driven by the AI, cab, clear, 3840x2160, High, RTX 4090 Laptop, 27 December 2026, 37 s each, two runs with the data and two without
(`TRAIN_GAME_NO_OPEN_TRACKSIDE=1`), no other window open. With the new trees and houses of that day.
Measured on the timetable before the whole-map day. V011 07:06 and M069 13:10 are not in the new one: the train past Lakkiti there is V005, about 07:31.

| Frame time | without | with |
|---|---|---|
| V011 07:06 (Ottapalam to Lakkiti): mean | 13.4 / 13.5 ms | 14.2 / 14.3 ms |
| median | 13.2 / 13.4 ms | 14.1 / 14.1 ms |
| 95th percentile | 15.1 / 15.2 ms | 16.9 / 17.5 ms |
| M069 13:10: mean | 11.2 / 11.1 ms | 11.4 / 11.4 ms |
| median | 10.8 / 10.8 ms | 11.0 / 11.0 ms |
| 95th percentile | 13.4 / 13.5 ms | 13.4 / 13.4 ms |

V011's 95th percentile is one place, eight seconds 3.7 km before Lakkiti, where both sides are wooded: 2 to 3.7 ms more. Ten seconds later the data is
1 ms quicker than the old scenery. Standing there (07:06, card's time):

| Part | Costs |
|---|---|
| everything | 13.0 ms |
| tree models | 2.0, of which 0.95 those 40 to 85 m away |
| shadows of trees | 0.65 |
| pictures of far trees | 0.45 |
| houses near and far | 0.05 |

- **Start:** the index of all 18,332 tiles is read in 24 ms and takes 6.4 MB.
- **A tile** is built about as quickly as without the data (six tiles from all over the map: 1.35 s against 1.54 s on the average, headless); the densest, at
  Ernakulam, 2.3 s against 2.7 s.
- **Memory, and driving between Tripunithura and Ernakulam** (`look.gd --drive=20 --speed=30`, 3840x2160, noon, one run with a drive through
  Tirunelveli before each): with the data 10.7 ms on the card (95th percentile 12.4), 2,164 MB of main and 5,905 MB of video memory; without it
  10.8 ms (12.5), 2,172 MB and 5,999 MB. So no difference there. No frame over 25 ms in 20 s, but for the first of each drive.
- **Disk:** 213 MB in 82 packs: 754,138 houses near the line, 3,268,809 farther out, 17,650,762 trees.

## Cost of the first stretch

Measured on 24 December 2026 at 2560x1440 (RTX 4090 Laptop, default graphics), from the cab moving at
110 km/h for 20 s, with and without the data in one run, drawing on a thread of its own as the packaged game
does (`--render-thread separate`; a run from source draws on the main thread without it). Thiruvananthapuram, which
the data does not touch, was driven in between and read 7.6 / 9.6 ms both times.

| near Kollam (xz:35848,118367), the dearest place | without | with |
|---|---|---|
| GPU time, median / 95th percentile | 7.8 / 9.6 ms | 10.5 / 12.9 ms |
| whole frame, median / 95th percentile | 7.4 / 9.7 ms | 10.2 / 13.0 ms |

So it costs 2.7 ms there (3.4 ms at the 95th percentile), and 72 frames a second (13.9 ms) hold for 95 frames in 100. The 1.5 ms
aimed at was not reached. (Figures given before this, 11.0 / 15.6 ms with the data, were taken with `look.gd` before it
kept the trees out of the bounced light as the game does, so they were too high with and without.)

Where it goes, standing at the start of that drive (`look.gd --stages`, each part switched off five times):

| | without the data | with it |
|---|---|---|
| everything (two runs) | 7.2 ms | 9.5 ms |
| tree models | 0.8 | 2.1, of which 1.4 are the few trees nearer than 45 m |
| the sun's shadow maps | 1.2 | 2.1, of which trees 0.7 and houses 0.2 |
| tree billboards, houses | 0.5 | 0.6 |

The near trees are the rest of the cost, and they are what is seen: three palms and a rain tree beside the track cover much of the
picture, and shading them is what takes the time. Drawing them all as the next coarser model gives only 0.3 ms.

What each step gave there (GPU, median / 95th percentile, against the control place of its own run):

- **Trees out of the bounced light:** the new shadow-only copies of the broadleaf trees, and the palms' near ones, were
  taken into it. `game/gi_participation.gd` leaves them out, one light caster a tree stays. Nothing at the median, 0.6 ms at
  the 95th percentile.
- **A fourth level of palm and jackfruit** (4,000 instead of 15,000 triangles, 27,000 instead of 64,000) from 130 m to the
  billboard, and **shadow casters in three steps** (full to 45 m, about half to 100 m, a tenth beyond). Standing, the
  sun's shadow maps went from 2.6 to 2.1 ms with the last of it; over the drive all of it gave about 0.2 / 0.5 ms. No
  difference could be seen in pictures at 2560x1440 from the cab and a coach window.
- **The broadleaf middle level** from about 20 m: north of Karunagappalli it took 1.5 ms off with the data
  and 0.9 ms without it.

`tools/build_tree_middle.gd` derives all of these; `TRAIN_GAME_NO_TREE_MIDDLE=1` turns them off, for comparing.
`look.gd --parts` hides one kind of scenery after another. Below 0.2 ms both are noise. Only time with no other
window drawing, and drive a place the change does not touch as well.

- **Memory:** no measurable difference in main memory; up to 0.25 GB more video memory near Kollam.
- **Streaming:** a tile takes 18 to 26 % longer to build on its worker thread (the densest, at Kollam: 14.4 s
  against 11.4 s, with other work running).
- **Disk:** 9 MB of data, 7 MB of derived meshes.

## Frames that stood still

`look.gd --drive --trace` writes a row for every frame, with what the render thread did in it. None of what follows
came from the data itself.

- **Found and mended: long jobs in the shared pool.** With a render thread of its own the drawing is itself a job in the
  engine's pool, and while it waits for the next frame it can take up another job from there. The picture stands still until
  that one is done: frames of 1,084, 53 and 41 ms, each while a stretch of road lanes was being laid out, with nothing
  uploaded and no pipeline made. Road lanes (up to 10 s a job), underpass roads (up to 15 s), distant hills and yard rakes
  now run on a thread of their own (`game/own_thread.gd`, called like the pool). Not seen again in 19 drives of 20 s.
- **Left: a tile's arrival.** One or two frames of 26 to 50 ms, with 90 to 180 MB of video memory taken in that frame.
- **Left: a station throat's track being built.** The render thread then has 10 to 15 ms of commands to work off at
  once, always at the same places (the ladders of Kollam and Thiruvananthapuram); frames of 15 to 25 ms.
- **Tried, no gain in these frames:** plants handed to the renderer as one buffer for a batch
  (`game/instance_buffer.gd`) in place of two commands for each plant. Kept: the same plants, far fewer commands.

Frames over 25 ms in 20 s near Kollam: 1 and 4 with the data, 3 without, 3 at Thiruvananthapuram.

## In the rain

Looked at in running journeys on 24 December 2026: Stormy at 10:47 from the cab, head out, beside the track near Kollam and on
Karunagappalli's platform, and at 19:36 from the cab, head out and beside the track.

- The houses are drawn with the shader that wets every other building (`house_wear.gdshaderinc`), and the trees are the game's
  own models, so both darken, run and shine as the old ones do. The rain's collider takes in all geometry, so they stop the drops.
- By day nothing is black through the wet windscreen. At night the shrubs beside the lit track were: the milky veil that the
  headlight lays on wet glass was missing over leaves. Mended (`docs/windshield-rain.md`, "Holes in the screen copy").
- What the data costs in the running game at 2560x1440 (S016 south of Karunagappalli, S025 leaving Kollam), GPU median / 95th percentile over 32 s:

| | without | with |
|---|---|---|
| Clear, 10:47, cab | 10.0 / 11.9 ms | 10.4 / 12.8 ms |
| Stormy, 10:47, head out | 11.9 / 14.2 ms | 12.0 / 14.5 ms |
| Stormy, 19:36, cab | 7.6 / 9.7 ms | 7.7 / 9.9 ms |

  Less than in the table above, because the train's own cab or side covers part of the view and because
  S016 was where the old scenery was already wooded.


## Held ready: trees behind other trees

`TRAIN_GAME_TREES_BEHIND=2` (off; `Open.behind`) draws a tree near the line as a picture, not a model, when two others at least three quarters as high
stand before it as seen from the track. None is taken away, and within 15 m of the track nothing changes. In the three tiles of V011's dear
place 953 tree models remain of 1,663.

## Tree trunks

The trunks of the tree models showed hard black and white bands. Each piece of a trunk is a capped cylinder, and
its normals had been smoothed over the caps. `tools/blender/trunk_normals.py` corrects the models in
place; it was run on eleven of them. Run it again after a tree model is rebuilt, then
`tools/build_tree_middle.gd`.

## Limits

- The building tiles have no date for each house. A third of the buildings has no measured height, and under 200 m² the
  height says little (see "How high a building is").
- Roof colour and wall colour are invented (the same at every visit); the kind of tree is mostly a guess (table above).
- The pictures behind the canopy map are some years old. A plot cleared or built on since is
  shown as it was.
- Two sources with a metre or two between them: a house can stand a little nearer a road than in
  life, so 8,800 that touched a road were moved or made smaller and 2,900 were left out. A house nearer than 14.6 m to the
  middle of the line is moved out or dropped, though some really stand there.
- Under a roof of trees Open Buildings misses small houses.
- The ground is still the old one: swept yards, paths and paddy bunds do not follow the data.
