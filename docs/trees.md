# The trees

The palms, broad-leaved trees, bushes, bananas and bamboo beside the line are made here, by script. No downloads.
`TRAIN_GAME_OLD_TREES=1` starts the game with the trees before them, to compare.

## What there is

| Models (`tree_...`, height as made) | Stand for |
|---|---|
| Coconut: `tf3_KL_LS_Coconut_Tall_A` 15.4 m, `..._Leaning_B` 12.5 m, `..._Juvenile_C` 4 m, `Coconut_Garden_E` 9 m, `Coconut_Old_D` 20 m | `coconut_palm`, `young_palm` and the three older names |
| `Areca_A` 14 m, `Palmyra_A` 18 m | `land_areca_palm`, `palmyra_palm` |
| `Pepper_A` 8.3 m, a column of leaves about an areca's trunk | the vine of `land_areca_pepper_palm`, and of about every fourth other areca |
| `Mango_A` 10.5 m (young leaves are copper red), `Mango_B` 14.2 m, `Jackfruit_A` 12.4 m (fruit on the trunk), `Forest_A` 17.3 m, `Rain_A` 13.3 m, `Tamarind_A` 12.2 m, `Cashew_A` 5.9 m, `Banyan_A` 14.6 m (hanging roots) | `rain_tree`, `mango_tree`, `tf3_KL_LS_Jackfruit_Tree`; each also by its own name |
| `Rubber_A`, `Rubber_B`, `Teak_A`, `Casuarina_A` | `land_rubber_tree`, `teak_tree`; casuarina by its own name |
| `Neem_A`, `Neem_B`, `Thorn_A`, `Thorn_B` | `neem_tree`, `thorn_scrub` |
| `Garden_A`, `Garden_B` about 5 m; `Bush_A`, `Bush_B` (red flowers), `Bush_C` about 2 m | `tree_small_02`, `shrub` |
| `Banana_A`, `Banana_B`, `Bamboo_A` | `banana_clump`, `bamboo_clump` |
| `Taro_A`, `Taro_B` (elephant-ear), `Fern_A`, `Fern_B`, `Screwpine_A`, `Screwpine_B` | the three older names of colocasia, fern and pandanus |
| `Weed_Heap`, `Hump`, `Mat`, `Shrub`, `Broad`, `Thorn`, `Cane`, `Tuft`, `Pear`, `Palmyra`, `Cut`, `Climb` | the overgrown edge of the line (`docs/track-edges.md`); by their own names only |

Still the older model: the tree that falls on the track (`game/chaos/tree.gd`).

## How one is chosen

`game/tree_models.gd` `choose(kind, position, scale, far)`. Planting code asks for a kind and a scale as before. The scale is
read as a height (and a width, for broad crowns). Among the models that may stand for the kind the one nearest that shape is
the likeliest; a number of the place's own decides. The model is then scaled to the height asked for, so a tall palm is an
old one with a bare trunk, not a young one stretched. The same place always gives the same tree. A model's own name
(`tree_Coconut_Old_D`) is taken as it is.

## Light

`game/shaders/leaf_light.gdshaderinc`, for palms and broad crowns alike. A leaf lets light through, yellower than it throws it
back. In Godot `BACKLIGHT` is multiplied by the leaf's colour afterwards: put no colour in it, or nothing comes through. It also
goes with the shadow map, so `crown_glow` gives the leaves in shade the part of the sun that wanders from leaf to leaf.
How dark it is inside a crown is in the vertex alpha; use it for `AO`, hardly for the colour. In both, and in the light coming
through, it counted three times and the lower half of every crown was black.

Measured in the private reference frames (a mango in one, linear light): lower against upper quarter of the green 0.21 to 0.33,
lower half of the crown against upper 0.45. The darkest twentieth is nearly black there too: gaps. `tools/tree_stand.gd
--measure` prints the same for the models.

A billboard takes no shadow, not even its own crown's. `leaf_through` and `skyward` (how far a point's normal leans to the sky:
it is the mean of many leaves) are set so that it gets lighter and darker with its model through the day; `CARD_LIGHT` in
`game/tree_models.gd` is the factor left over, a kind at a time. Measure it again when a tree's model or picture changes, side on
to the sun, into it and with it behind: `--time=12:00,07:06,07:06@-90,07:06@90,17:45,17:45@90`.
The factor is no plain share: of a thin crown far away most measured pixels are sky, so a palm answers to only a part of it.
`--measure` puts a card and its model in the same place, one shown at a time. Side by side, the sun's glow lay on one of them.
The billboards have a shader of their own, `tree_card.gdshader`: the body is that of the far houses, but the sun leaves no gloss on
them. Leaning to the sky they threw a low sun back flat, and woods against the light had tan patches like rock. The sky's own
sheen stays. Without it too, broad crowns were a fifth short of blue at noon: too vivid a green.
Against the sun a model glows towards the eye, and so does its picture (`against_sun` in `scenery_impostor.gdshaderinc`).
In the pictures the leaves deep in a crown are darker than in the model, so that the seams between its masses last
(`tools/bake_tree_cards.gd`): a picture's one flat light washed them out.
What is left, 28 December 2026: at noon, side on in the morning and into the sun, most kinds are within 7 %. With the morning sun
right behind the camera a broad crown's picture is 5 to 25 % darker than its model (a flat picture cannot tell the leaves in
front from those behind); side on in the evening it is 5 to 26 % lighter. Shrubs and the smallest coconut are worse.
The sun's gloss on a leaf is half of what a flat leaf would throw back: with the sun behind the camera whole boughs were pale
grey, like dead leaves.
What is leaf and what is wood in a picture goes by its hue. By how much greener it was in plain numbers, a mango's dark leaves
were taken for wood, and its billboard was half as light as the tree at noon.

A broad-leaved tree's shadow shape stays out of the bounced light (`gi_out`), or the ground under it is black.

## Under cloud and in the rain

**Cloud.** Under cloud the light comes from the whole sky and gets in between the leaves and through them. So by day, the more
the cloud covers the sun, the lighter a crown is kept (`game/shaders/crown_wet.gdshaderinc`). With the sun behind it a crown
glows towards the eye (`crown_forward` in `leaf_light.gdshaderinc`). Without both, shade on shade was nearly black. A leaf under cloud leans to the
sky for its light, because the light that comes through it from above counts too: seen from below a crown is green.

**Seen close under cloud** (28 December 2026) one looks in between the leaves, and those deep inside were nearly black. They now
get more of the sky's light within 25 m, less and less out to 100 m (`crown_inner` in `tree_leaf.gdshader`, 0.6). At 1.5 small thin
trees stood out as if lit.

**A crown fills and drains.** `game/crown_water.gd` steps four numbers on the railway clock, from the rain at the camera, and
hands them to the shaders as `crown_weather` (all 0 on a dry sunny day). After a jump of the clock it goes through the rain of
the last two hours.

| What | In heavy rain | After the rain |
| --- | --- | --- |
| Leaves darken and begin to shine, one here and one there, the open ones first | 1 to 4 minutes | dry with the crown, about half an hour |
| The crown holds water: boughs and fronds hang lower and swing wider | full in about 5 minutes | a quarter is left after 15 minutes |
| Water runs down the trunk in streaks, from the top | 5 to 10 minutes | dries last, over an hour |
| The earth under the crown gets wet | dry for about 2 minutes, wet after 6 | dries with the soil |

In light rain all of it takes several times as long; a short shower does not wet the earth under a crown at all. Beyond 150 m the
leaves follow the ground water map alone, which knows the rain at each place.

**Drops** (`game/crown_drips.gd`) fall out of the crowns within about 30 m once these hold water, and for 15 to 30 minutes after
the rain, from fewer and fewer places, a few more in a gust. They are those of the station eaves (`weather_drip.gdshader`); the
places come from `near_trees.gd`. None while the camera is faster than 12 m/s.

**The earth under a crown** (`game/crown_shelter.gd`). A map of 128 x 128 m round the camera says where crowns stand. A worker
draws it, again after every 20 m, and only while something is wet. A ground shader includes `crown_shelter.gdshaderinc` and calls
`crown_shelter(scene_xz,eye_xz)`: 1 the crown keeps the rain off, 0 open sky or it lets the rain through, -1 the rain is over and it
still drips. It ends 42 m from the camera.

## How they are drawn

- Leaves are cards with a painted picture of a spray: `palm_leaf`, `twig`, `garden` (2048 pixels, `assets/models/scenery/trees/`).
  A spray is many separate tufts with sky between them. Drawn as one full fan, each card looked like a single huge leaf.
- Hard edges in the opaque pass (`tree_frond`, `tree_leaf`), so there are no black holes through the wet windscreen
  (`docs/windshield-rain.md`).
- A broad-leaved crown is many small clumps. Each card's normals look out of its clump, and it is dark at the clump's heart.
- The clumps are drawn together into eight to fourteen masses (`gather` in `broadleaf.py`), each with its own tone, dark where it
  looks into the crown or at the next one. Between them are seams, and gaps with limbs and sky. An even shell of clumps looked
  like a clipped ball; the trees in the reference frames never do.
- Four levels, changing 30, 60 and 110 m from the eye (what trees cost is covered pixels, not triangles: 40, 85 and 140 cost 0.4 ms more at Lakkiti at 4K); the billboard from about 230 m on. Level changes overlap by up to 1 m
  (`scenery_lod.gd` `joined`): with a gap there, a tree could be missing until the train moved.
- **The near levels and shadows are made when the camera comes** (`game/near_trees.gd`), 60 m before they can be seen, within
  0.3 ms a frame (1.5 ms when some are needed at once), and mostly from the nodes and buffers of those dropped behind the
  train. A tile's far trees are billboards alone, in 256 m batches. Reason: every batch has a graphics buffer of its own of at
  least 64 KB, and 25 tiles of Kollam held 15,900 of them for 26 kinds of tree, most with one to three trees in them.
- A MultiMesh that holds places must not be given another mesh: the renderer then reads its buffer back from the card, 17 ms a
  set. So a dropped set serves its own kind only. Buffers come in a few sizes, so that it fits most woods of that kind.
- After a jump of the camera the billboards stand until the models are there: the shader global `near_trees_radius` says how
  far from the eye all models are made.
- The player's vegetation density leaves the same trees standing near and far (`density_counts`).
- Twenty coconut palms at 4K cost 2.0 ms at 16 m (the palms before: 6.1), 0.5 ms at 45 m (2.2) and 0.1 ms at 85 m (1.3).
- Levels 1 to 3 with less leaf area (0.6, 0.5 and 0.4 of the first) were tried on 28 December 2026: no faster in motion at
  Lakkiti at 4K, and holes in the crowns.
- The shadow is a solid, position-only mesh of its own, three steps (0, 45, 100 m).
- The billboards are pictures of the near model in the game's own light-free pass, 16 to 64 views round.
- Wind: palms as before (`tree_wind.gdshaderinc`), other crowns sway as one (`tree_crown.gdshaderinc`).

## Plants of damp ground

Taro, ferns and screwpine, the plants closest to the track (28 December 2026). `game/damp_plants.gd` says where they stand.
`TRAIN_GAME_DAMP=0` gives the old even spread, to compare.

- **Where.** Taro: along mapped ditches, streams and pond edges, and in the wet ground past the path beside the line (the same
  field that paints the verge wet, `verge_growth.gd`). Ferns: shade, steep banks and ditch sides. Screwpine: low ground by water,
  so mostly the coast and the backwaters. All three fade out with the dryness of the country. Within 900 m of Dindigul station
  36 plants are left; near Alappuzha there are 1,132.
- **How.** In groups of different size: taro in strips of 3 to 9 and dense strips along a ditch, ferns 2 to 5, screwpine 1 to 3. Where a place suits
  none of them the ground growth stays alone; a hedge gets a bush there, so that it has no gap.
- **Where never.** Nearer than 7.4 m to a track, on a road, in a station, in the water itself, or where the line's view is kept clear.
- **How drawn.** As the trees, with shorter distances (`DAMP` in `tree_models.gd`): levels at 15, 34 and 64 m, billboard from 90 m to
  420 m, shadow to 70 m. Wind, wet leaves and cloud light are the bushes'. The back of a taro leaf is paler (`pale_back`).
  Low plants and bushes glow less against the sun than trees (`crown_forward`): other crowns shade them.
- **Cost.** Triangles at the nearest level: taro 1,170 and 630, ferns 800 and 1,152, screwpine 3,680 and 3,528. The older models had
  8,190, 20,076 and 10,944 and one level only. All plants of these kinds within reach of an eye at the line, counted headless with
  the old models and places and with the new: KYJ-OCR 725,058 and 20,126; CGV-KTYM 420,438 and 6,566. On the card at 4K, two runs
  each at two places in two views: the new places cost the same as the old even spread of the same models (within 0.2 ms, which is
  no more than two runs of one differ). Eight tiles at Cherthala took 8.96 s to build and 8.81 s before, on the workers.
- **Where it falls short.** From the train they are mostly half hidden: the ditches lie behind the first trees. The far pictures are
  up to a fifth darker than their models at noon (ferns). No flowers or fruit, and no taro in standing water.

## Making them again

1. Pictures: Blender's own Python runs `tools/blender/trees/palm_maps.py`, `twig_maps.py`, `garden_maps.py`.
2. Shapes: `palms.py`, `broadleaf.py`, `garden.py` write plain triangles to `.local/trees/`.
3. `<godot> --headless --path . --script res://tools/build_trees.gd` makes the meshes. A changed height or width goes into
   `MODELS` in `game/tree_models.gd`; `tests/test_trees.gd` compares them.
4. `<godot> --path . --script res://tools/bake_tree_cards.gd -- --only=<file or broad>` (needs a window), then `cards.py`,
   then the import.

The damp plants: `damp_maps.py`, `damp_plants.py`, then `cpu_cards.py [name start]` (draws the billboards without a graphics card)
and `cards.py`, all in Blender's own Python in `tools/blender/trees/`; then `build_trees.gd -- --only=Taro` (or `Fern`, `Screwpine`)
and the import. `picture.py` draws a model without a graphics card.

To look at them alone: `tools/tree_stand.gd` (its header has the options).
