# Real houses and trees beside the line

From 24 December 2026 the 40.6 km between Kollam and Kayamkulam (chainage 101,022 to
141,660 m on the coast line) are built from what really stands there: every building the
satellite pictures show, with its own size and heading, and the trees where the canopy is, as
tall as it is. Before, the few buildings OpenStreetMap has were filled up with invented homesteads
(`docs/kerala-scenery.md`) and the trees were scattered by land class. Everywhere else that is
still so.

`TRAIN_GAME_NO_OPEN_TRACKSIDE=1` starts the game without it. In code,
`game/open_trackside.gd` `enabled` can be turned over at any time; tiles built after that follow it.

## The data

| | Source | Gives | Does not give |
|---|---|---|---|
| Buildings | Google Open Buildings v3 | outline, area, a confidence | height, use, roof |
| Trees | WRI and Meta canopy height map v2, about 1.2 m | height of the canopy at each point | species |
| Roads, water, uses | the game's own OpenStreetMap tiles | what a house must keep off, which is a school, a mosque, a shop | most houses |

Licences and credits: `docs/assets.md` and `data/scenery/open_trackside/README.md` (CC BY 4.0 for both
new sources; the loading screen and F1 name them, the package's MAP-DATA-LICENSE.md carries them).

Within 300 m of the line the stretch has 36,800 buildings, about 660 for each kilometre within
220 m. The middle one is 9.3 by 6.3 m; one in ten is over 150 m². Six in seven are plain rectangles.
The canopy is over 3 m high on a third of the ground beside the railway and on about 60 % beyond 30 m.
The middle tree is 11 to 12 m, the tallest twentieth 15 to 18 m.

## From the data to the game

`tools/maps/open_trackside.py` runs once, by hand, and decides everything that does not need the
built railway:

- An outline becomes one rectangle, or two or three when it is an L or a T.
- It is dropped in water, on sidings and platforms, on the railway's own land, or inside
  another one. Up to 4.5 m it is moved instead (off a road or railway land), or
  trimmed against its neighbour. OpenStreetMap's plain houses are replaced; its named or
  special buildings (stations, temples, schools) stay.
- By size, shape and place it is a house, a lean-to or kitchen, a shed, a hall, a shop or a larger
  block; it gets one to four storeys and a front, towards the nearest road or away from the line.
- Trees are the tops of the canopy raster, highest first, each keeping 2 to 6 m round it. What canopy
  is left without a top gets a tree of its own height, so the cover follows the map.
- An 8 m grid of cover and height goes with every tile, also the tiles up to 1.5 km out.

The result is `data/scenery/open_trackside/<name>.bin` and an index `.json`: 8.9 MB here, 0.2 MB for
each kilometre. It is rendering data and must never go into `data/routes/kerala_coast/`, whose files
seal the prepared day. `export_presets.cfg` names the folder.

In the game a scenery tile that the data covers (`geographic_scenery_chunk.gd`, `open`) takes its houses
from it in place of the homestead infill and the invented shop rows. What only the built railway
knows is tested there: station sites, yard roads, signals, bridges, ground that falls more than 3.2 m under
a house. `game/open_trackside_houses.gd` then puts up each one:

- about half the houses are the existing models, where one fits without being pulled out of shape;
- the others are drawn to the footprint: the concrete house of today's Kerala, with a flat slab, a
  sit-out in one front corner, sunshades, a parapet and tank, a sheet roof on posts over the terrace, or
  tiles on a sloping slab. Sheds, lean-tos and halls are drawn too. Shops use the shop-houses of
  `kerala_towns.gd`.
- drawn walls go into the tile's one architecture mesh: no new draw calls or materials.

Trees within 42 m of a running line (18 m of a yard road) are models, farther out billboards. The height is the measured one. The kind
is a guess: a crown that stands over its neighbours is more likely a coconut palm, a wide level one a
jackfruit or mango, and whole gardens lean one way or the other. Undergrowth, hedges and the shaded
garden floor follow the cover grid.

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

## Cost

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


## Tree trunks

The trunks of the tree models showed hard black and white bands. Each piece of a trunk is a capped cylinder, and
its normals had been smoothed over the caps. `tools/blender/trunk_normals.py` corrects the models in
place; it was run on eleven of them. Run it again after a tree model is rebuilt, then
`tools/build_tree_middle.gd`.

## Another stretch

1. Download the building tile and the canopy tiles that cover it (below) into a folder laid out like
   the first one: `buildings/*-stretch.csv` cut to the area, `trees/*.tif`, `python/` with 64-bit numpy, rasterio,
   pyproj and shapely. The project's `py` is 32-bit; Blender's own Python runs it.
2. `python tools/maps/open_trackside.py --data=<folder> --name=<name> --from=<m> --to=<m>`, with
   `--line=kottayam` for another line than the coast's. About five minutes for 40 km. A tile that another
   file already covers is left to that file.
3. Look at eight places, by day, from the cab and a coach window. Commit the two files. No game code changes and no
   re-made day.

What the rest of the railway needs, counted from the alignments:

- **Buildings:** the two tiles already here (`3b05`, `3b07`; 1 GB) also cover the coast line south of Kollam,
  the eastern part of the Kottayam line and nearly all of the Nagercoil, Madurai and Dindigul line.
  Alappuzha, Ernakulam and everything north and west of them need the neighbouring tiles, two or three of
  400 to 600 MB.
- **Canopy:** the whole network lies in 32 tiles, two of them here. The other 30 are about 5 GB at the size of these two.
  The coast line alone needs 7 more.
- **In the game:** about 0.22 MB for each kilometre, near 300 MB for all 1,300 km.

Tamil Nadu needs work besides the data: the drawn house and the choice of trees are
Kerala's. `tamil_towns.gd` has the right houses, palmyra and neem would have to be
chosen in place of coconut and jackfruit, and the leaves of those two models are too coarse to stand near the line.

## Limits

- The building tiles have no date for each house and no heights. Storeys are guessed from size and
  how built-up the place is.
- Roof colour, wall colour and the kind of tree are invented (the same at every visit).
- The pictures behind the canopy map are some years old. A plot cleared or built on since is
  shown as it was.
- Two sources with a metre or two between them: a house can stand a little nearer a road than in
  life, so 8,800 that touched a road were moved or made smaller and 2,900 were left out. A house nearer than 14.6 m to the
  middle of the line is moved out or dropped, though some really stand there.
- Under a roof of trees Open Buildings misses small houses.
- The ground is still the old one: swept yards, paths and paddy bunds do not follow the data.
