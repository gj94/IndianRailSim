# The ground beside the line as it is (27 December 2026)

Beside a real line in Kerala the ground is closed: creepers, weeds and grass from the ballast's edge to
the fence, knee-high, bright, with orange laterite where people walk or a bank is steep. The game had
grass cards standing in rows on a smooth lawn. This page says what stands there now. It replaces the
clumps of `docs/verge-scenery.md`; its fields, its switch and its creepers on walls are kept.

Judged against the frames of the user's own video (private, not in the repository).

## Three layers, one colour

| Layer | What | Where |
| --- | --- | --- |
| The ground | the same leaves, grass, fallen leaves and soil, flat | everywhere (`geographic_ground.gdshaderinc`) |
| The raised carpet | the ground's own surface lifted by the height of the growth | 3.2 to 24 m beyond the outer track, on a cutting's face to 40 m; drawn to 145 m |
| The plants | whole plants standing out of it | the same places, drawn to 98 m; thinner over the open land |

- **All three take their colour from one file**, `game/shaders/carpet.gdshaderinc`: the same pictures, the
  same tint of the place, the same drying from green to straw. So no border shows where plants end.
- **The raised carpet is closed and opaque.** It costs no overdraw. It is made of 2 m squares on the
  terrain's own points, so it lies on the drawn ground exactly, also on a cutting. The vertex shader lifts
  it. Where nothing grows, and beyond 100 to 145 m, it sinks under the ground, which looks the same: no
  pop.
- **The plants are photographs of modelled plants**, one whole plant a card with air round it. No card's
  edge is seen. Between 38 and 98 m each shrinks into the carpet at its own distance.
- **Slopes up to 45 degrees** are grown over, with the picture laid from the side.
- **Steeper faces are bare laterite** with a little moss. Ferns, creepers and now and then a shrub stand in
  the gullies, which run from top to foot, half of each in the face, and along the top edge. Nothing grows
  in the open face. (Curtains of creepers laid on the face looked cut out, and were taken out.)
- **Drifts.** Every 4 m or so plants of a kind stand together, tall in the middle. Between them lies a low
  mat, a third as high.
- **The green is measured.** In the private frames a verge in sun is about 108-131 red, 130-150 green,
  69-90 blue. It changes over 10 to 40 m: dark creeper, fresh green, pale grass, brown patches.
- **Laterite** has the colours of the real frames: orange where it is trodden, browner in old faces. The
  soil picture gives only its grain.

## What grows where

`game/verge_growth.gd` has the fields (wet hollows, dry stretches, cleared patches, vigour, the trodden
path, gaps). They are functions of the absolute place, the same in GDScript and in the shader
(`verge_ground.gdshaderinc`), so the ground and the plants agree and a rebuilt tile is the same.

| Place | Plants |
| --- | --- |
| Kerala, most places | creepers, broad weeds, guinea grass |
| Wet hollows | taro, ferns, now and then elephant grass |
| Grass stretches (a fifth to a half of the line) | grass clumps, short grass, some weeds |
| Farther than 7.5 m from the track | also wild shrubs and lantana |
| Cutting faces | ferns, creepers |
| By houses and lanes ("cleared") | low tufts between trodden earth |
| Tamil Nadu and the dry gap | dry grass in patches, thorn scrub, red or black soil between |

Round the coconut palms that stand near the line on even, open ground lies a basin with a rim
(`Verge.basins`, `palm_basin.gdshader`).

Where a wall stands before a real house (`railway_walls` in the tile's root) the growth ends 0.3 m before
it. Half of its 6 m panels are grown over: creepers heaped on the coping and climbing from the foot.
(Curtains hung over the wall looked cut out.)

`game/verge_carpet.gd` works out, at each point 2 m apart, how high it grows and what. It keeps off tracks,
the cess path, roads, buildings, water, sand, station sites, bridges, the Walayar ghat, gang huts and
heaps. The tufts at the ballast's toe (`lineside_furniture_view.gd`) are the same plants, and so are the
tufts out in the gardens and fields (`coastal_vegetation.gd` through `Verge.scatter`).

## Paddy

Rice stands in rows, `game/paddy_rice.gd` and `paddy_rice.gdshader`, placed by `kerala_scenery.gd`
`crops()`. Before, one plant stood every 2 m.

- One instance is 2 m square: eight rows 25 cm apart, three tufts of many blades along each. They are the
  grass pictures of the verge.
- The rows run the way the field draws them. Height and colour follow the plot's stage: young, tall green,
  green-gold with ears. Which plot is at which stage has not changed. Plots under water, just planted out
  and cut have no rows.
- Every second row goes between 38 and 64 m, the rest sinks into the field between 95 and 139 m. The
  field (`kerala_paddy.gdshader`) takes the crop's colour from the same file, `paddy_crop.gdshaderinc`.

## Station ground

The earth round a station (`station_forecourt.gd`) ends before cells of 2 m that something blocks. Often
that is only a tree or a track's margin. There it now frays out; before, the ground beside it showed in
squares with ruled edges. Tar and concrete still run up to walls and kerbs.

## Swept yards and paths

Round a house a yard is swept bare, 3 to 7.5 m deep before its front, 1 to 3 m on the other sides
(`game/yard_ground.gd`). A path 1.2 m wide leads from it to the nearest road, if one lies before the front
within 45 m and no other house stands between. The houses are real where the open data has them. The
yard's size and the path's way are made up. Shops, halls and sheds have none, nor has a house farther than
170 m from the line.

Yards and paths are one picture a tile, a metre a pixel, that only the ground's shader reads. So they
cost no triangles and cannot flicker. The picture holds distances to the edge, not the edge itself, so it
stays sharp between the pixels. No growth and no tufts stand there. A full tile takes 15 to 130 ms on the
builder. `TRAIN_GAME_NO_YARDS=1` leaves them out.

## Dry country

- East of the Ghats the growth is dry grass. Before the earth is bare it thins and turns to straw, over a
  metre or two. Beyond 35 to 80 m the ground there takes the mean of growth and soil: the hollows between
  the tufts showed as a dark net from bridges and from above.
- Steep faces carry dry grass and thorn there, not the creepers and ferns of the wet side.
- The ground's 2 m cells beside roads, water and earthworks carry the regions' values like the 8 m cells
  (`_ground_quad` in `geographic_scenery_chunk.gd`). They were drawn as the wet coast's ground before, as
  emerald patches with edges along the 8 m grid.

## The pictures

`assets/textures/carpet/`, made by `tools/blender/scenery_carpet.py` from plants modelled in code: a
2.56 m square of creepers, of grass and of fallen leaves that repeats without a seam (colour, height in
the alpha channel, normals), and 16 plants (`sprigs`). About two minutes:

    blender --background --factory-startup --python tools/blender/scenery_carpet.py -- --out=<project>/assets/textures/carpet --size=2048 --samples=32

The creepers' picture is levelled (`level()`): broad hollows and humps in it came back every 2.56 m, as
dots in ranks from above.

Give `--out` as an absolute path. `--only=leaf,grass,litter,sprigs` makes some of them.

## What it costs

Frame time in the running game, 4K, High, on the RTX 4090 Laptop, against the old ground in the same turn
(27 December 2026):

| Drive | More than before |
| --- | --- |
| V011 07:06, cab | +0.1 ms at the median, one run a side |
| V011 07:06:27, head out, past the rice | +0.2 ms, two runs a side |
| V016 11:35 before Kollam, head out | +0.4 ms and -0.7 ms, one run a side each |

Single runs differ by about a millisecond, so Kollam says only that it is not much dearer. Most of the cost is
the plants close to the eye; the raised carpet costs almost nothing, as it hides the ground under it.

With and without the growth and the yards (`TRAIN_GAME_NO_VERGE=1`, `TRAIN_GAME_NO_YARDS=1`) on the 582-train
day, head out, medians of 4 s steps (28 December 2026):

| Drive | More than without |
| --- | --- |
| V005 07:31, Lakkiti, heavy rain | +0.3 and +0.6 ms (one run with, two without; a second run with it was disturbed) |
| M037 10:50 before Kottayam, clear | -0.05 ms, two runs a side |

Late frames were the same on both sides.

The yards cost 0.0 to 0.1 ms on the card (three places, cab and coach window, two runs each with and
without). The softer dry borders and the paddy's bunds cost nothing (0.0 to -0.16 ms, three places, three
views, two runs each).

## Where it falls short

- Kerala's fallow is only the harvested plots. In Tamil Nadu it is a patchwork by plot, without furrows.
- Rubber plantations have no floor of their own (1.3 % of the trees beside the lines are rubber).
- Foot paths lead only from houses to roads, not across the land or along the line.

## Rules for changing it

- The map's origin moves by 1,024 m. Every period in these shaders divides 1,024, and they read the
  rebased place. An absolute coordinate has steps of a centimetre 140 km out.
- A change to a field in `verge_growth.gd` needs the same change in `verge_ground.gdshaderinc`.
- What grows (`kind`) is worked out also at corners where nothing stands: the squares and plants beside them
  read it. Left at nought it made every edge of the dry growth bright green.
- `TRAIN_GAME_NO_VERGE=1` leaves the carpet and the plants out (for comparison). The ground stays new.
- `TRAIN_GAME_VERGE_DEBUG=1` prints what each tile got and how long it took.
- The tufts at the ballast's toe are built between two frames, 256 m of line at a time. What grows is asked
  once for each 8 m. Asked for every tuft it took 20 to 25 ms, and every strip was a hitch.
- A leaf smaller than a pixel has no normal: `carpet_growth` does not read it. Below .13 it reads only the
  leaves, above .78 only the grass.
- A plant's card ends where the plant ends in its picture (`AIR` in `verge_growth.gdshader`). Only 9 to
  33 % of a card is leaf, and air costs as much to draw. New pictures need new values there.
- The ground works out the path, gap and field noises only within 50 m of the track. Beyond they are nothing.
- Test: `--filter=verge`.
