# Village and roadside life seen from the train

Agent `village`, 9 December 2026. Coastal Kerala is densely settled: from a train window
you rarely see empty lawn. You see the backs of houses, with washing on the lines,
firewood and husks for the hearth, a tank on a stand, a lean-to shed and a blue tarp over
something. On the lanes you see a petty shop, a bus waiting shed, a kurishupalli or a
small shrine, the panchayat tap and a transformer on its poles, and near the towns, hoardings turned to the line. The
existing homesteads (`kerala_homesteads.gd`), lane walls and poles (`kerala_roadside.gd`),
town shop rows (`kerala_towns.gd`), places of worship (`geographic_landmarks.gd`) and
animals and villagers (`geographic_life.gd`) stay as they were. This adds the clutter
between them.

## What is added (`game/village_scenery.gd`)

Called once per detailed tile from `geographic_scenery_chunk.gd` (after the trackside
details, before the tile's merged geometry is finished; the gardens' trees and the
animals and villagers then keep clear of it). Reconstruction, not survey.

| Where | What | Models |
|---|---|---|
| Backyards: every fitted house 20-140 m from the line, 1-2 vignettes (none at about 7 % of houses), first on the side the house turns to the railway, never in front of its gate | a washing line between an areca pole and a GI pipe with a mundu with its kasavu border, a sari, shirts, a towel and a nightie, the granite washing stone on its laterite base, a wet apron, a standpipe tap, bucket, mug and pots; a second, longer line with sheets and a lungi; split firewood stacked under a rusty tin sheet with dry fronds leaning on the post and a heap of husks and shells; a black 1000-litre tank on a brick stand beside a blue tarpaulin heap held down with stones and a tyre; a lean-to shed with asbestos sheets, sacks, a ladder and a red plastic chair; laterite blocks, sand, broken stone and steel rods for an extension | `village_yard_wash`, `village_yard_line`, `village_yard_fuel`, `village_yard_tank`, `village_shed`, `village_materials` |
| Empty plots of the homesteads' own lane lattice (the 22 % they leave empty), under 160 m from the line | about one in five has a two-storey house going up (plinth, columns with starter bars, the slab on eucalyptus props, laterite walls part-way, a bamboo ladder); another one in seven has building material waiting | `village_halfbuilt`, `village_materials` |
| Lanes and roads under 160 m from the line, on an absolute 38 m lattice; busiest within 28 m of a junction and in the towns | a petty shop with its top flap propped up as an awning, sweet jars, banana bunches and snack strips, a bench and a painted name board; a panchayat bus waiting shed with its board; a wayside shrine (laterite platform, small sanctum, brass lamp, stone lamp post, offering box); a kurishupalli (a whitewashed cross chapel with a glazed arch behind a grille, a cross on the pediment and a candle stand); a lottery seller's striped umbrella; the street tap with pots; a pole transformer with its fence; 2-4 autos at an auto stand by a shop near a junction, under their board; plain-colour festoons across the road near a junction (two bamboo poles just off the shoulders, 5 m along from the slot, so a shop at the slot never blocks them) | `village_petty_shop`, `village_bus_shed`, `village_shrine`, `village_kurishupalli`, `village_lottery`, `village_public_tap`, `village_transformer`, the existing `auto_rickshaw` |
| Near towns (town weight from `kerala_towns.gd`), absolute 110 m cells, at most 4 a tile | a 6.6 x 2.5 m hoarding on steel stanchions 22-48 m from the line, facing it or angled up to 20 degrees toward one direction of travel, with a catwalk and lamp arms; lit at night | `village_hoarding` |
| The homesteads' and the railway's own boundary walls that `trackside_details.gd` builds 12-13.6 m from the line (found by its own rule, read-only: `_plastered_runs` walks its `_boundary` hashes and tests, so the paint lands exactly on its walls) | on the side facing the track: adverts in Malayalam and English panel by panel (twelve invented ones: a matrimony service, tiles, a school, coconut oil, a driving school, paints and others), or plain colour blocks under white; plastered walls more often than laterite ones; more in towns | `village_signs.png` wall-advert cells, plain painted quads |
| The verge beyond the cess and drains, 4.6-11.5 m from the line, on an absolute 18 m chainage step | litter strewn thin in the grass along the track, about 7 x 1.6 m a patch, flat and faded (dirty white, grey, dull blue and pink, brown paper, black bags, the odd brighter fleck), only near houses, lanes or in towns (none in open country) and patchy by 150 m stretches; backyard dumps where homesteads back onto the line (a low grey-brown heap of leaves, earth and ash with coconut shells, a few scraps and a broken bucket) | `village_litter`, `village_dump` |

The user's own footage of the coast and Kottayam lines (a private working reference, not in
the repository) corrected the first design: the frontage beside the track is mostly painted
boundary walls with big adverts and Malayalam lettering, and the verge is littered, with
backyard dumps. Without that the lineside looked too clean. Both were added after the
first pictures, and the shrine took the orange ribbed dome of the lane shrines in that footage.

Not in Tamil Nadu (`tamil_towns.gd` country and tn weights over 0.5): no Malayalam boards
or hoardings, no husk heaps; Tamil Nadu has its own stalls, shrines and adverts there.

### Signs (`game/village_signs.gd`)

Malayalam with English, as Kerala boards are, in one 1024 x 1536 atlas
(`assets/textures/village_signs.png`, drawn by `tools/make_village_sign_atlas.gd` with
Godot's text shaping and Nirmala UI). Four hoardings: a jewellery shop, a silk shop with
kasavu, a hospital and an entrance coaching academy. Eight boards: two stores, a tea
stall, a bakery and cool bar, a lottery agency, fruits and vegetables, the panchayat bus
waiting shed and an auto stand. The names are invented. There are no brands, logos,
real people, parties or party colours. `game/shaders/village_sign.gdshader` fades the
faces a little in the sun, streaks them with grime and lights most hoardings and shop
boards at night (`window_night`, driven by `night_windows.gd` like the house windows).

### Placement rules

- Every position is a hash of absolute map metres. Nothing uses the chunk's random
  sequence, so streaming and origin shifts never move anything and the trees stay
  where they were.
- A footprint lies wholly inside its tile, with every corner at least 16.5 m from the
  nearest running line (the homesteads' and railway's boundary is 12-13.6 m out).
  Roadside things keep 18.5 m, hoardings 20 m and half-built houses 30 m. Footprints
  stay off paddy, water, beach and platform cells and out of mapped water. They keep
  clear of the tile's occupancy (roads at half width + 1 m, houses, walls, poles, wells
  and each other), mapped roads and rails, station sites (+4 m) and the lineside
  vegetation clearance. Ground may fall at most 0.5 m under a vignette (0.9 m for a
  building plot, 1.2 m for a hoarding). The exceptions are the flat litter and dumps on the
  verge, which stay 4.6 m or more from every line, off bridges and station sites (+20 m),
  and clear of the signals' and lineside furniture's ground (the vegetation clearance).
  Paint goes only on the walls that are already there.
- Each footprint goes into the tile's occupancy as it is placed. Hoardings are
  oriented by the gradient of the distance to the line. Backyards follow the house's
  own axes, and roadside things face their road.

## Cost

Models: 448-1,884 triangles each, the half-built house 9,080. They are drawn as MultiMesh
batches in 128 m cells per kind, with short ranges (200-420 m small things, 600 m the
half-built house, 750 m hoardings). Only the building-sized pieces (shed, half-built
house, hoarding, kurishupalli, petty shop, bus shed) cast shadows. Signs, wall paint and flags go into
one or two merged meshes per tile, without shadows, ending at 300 m. Litter ends at 130 m. No new textures
beyond the 1024 x 1536 atlas.

Measured with `tools/look.gd --gpu --aa` at 1600 x 900 on this PC, the game as it is
with `TRAIN_GAME_NO_VILLAGE=1` (off) and without it (on), back to back. Other agents were
rendering on the same GPU, so single runs vary. The quietest pair is shown; a noisy pair
read 7.6 against 13.7 ms at VAK-AMY, and that was other programs.

| View | GPU ms off / on | Draws off / on | Primitives off / on |
|---|---|---|---|
| between EZP-TUVR, cab | 7.12 / 7.23 | 2,917 / 2,966 | 13.33 M / 13.49 M |
| between EZP-TUVR, low | 5.77 / 5.97 | 2,785 / 2,831 | 10.57 M / 10.26 M |
| between VAK-AMY, cab | 7.61 / 7.74 | 3,399 / 3,375 | 14.21 M / 13.98 M |
| between VAK-AMY, low | 7.09 / 6.58 | 3,054 / 3,064 | 12.00 M / 11.99 M |
| Thuravur, painted walls (xz:1802,21524), cab 35 m | 6.34 / 6.51 | 3,742 / 3,683 | 12.23 M / 12.19 M |
| Thuravur, painted walls, low | 8.85 / 9.49 (noisy) | 3,374 / 3,407 | 9.90 M / 10.71 M |

So the cost is about +0.1-0.2 ms GPU, at most +50 draw calls and at most +0.8 M primitives.
Primitives sometimes fall, because garden trees keep off the new footprints. That is within
the budget of +0.4 ms and +1.5 M. Building cost on the tile workers is 20-160 ms a tile
(`tools/village_probe.gd`, mostly the backyard search, of 1.8-4.7 s for the whole tile).
`TRAIN_GAME_VILLAGE_PROFILE=1` prints the phases.

## Rebuild

```
mkdir .local/scenery-agents/import.lock   # (the agents' lock, if others are working)
"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/blender/scenery_village.py
<godot> --path . --script res://tools/make_village_sign_atlas.gd      # windowed; only when the words change
<godot> --headless --path . --import
<godot> --headless --path . --script res://tests/run_tests.gd -- --filter=test_village_scenery
<godot> --headless --path . --script res://tools/village_probe.gd -- --at=TUVR,KYJ    # counts per tile
```

`TRAIN_GAME_NO_VILLAGE=1` builds without any of it (before/after pictures).

Tests (`tests/test_village_scenery.gd`, synthetic tile: a straight line, a lane, a side road,
two rows of houses):
- every footprint lies inside its tile, at least 16.5 m from the line, off the lane, out of the
  houses and clear of every other footprint;
- backyards are never in front of a house's gate;
- hoardings stand 20-60 m out, facing the line;
- the same tile gives the same placements when rebuilt, and no two tiles place the same thing;
- wall paint lies on the boundary wall's line and faces the track; litter and dumps stay
  4.6-11.5 m out;
- the atlas cells don't overlap.

On 28 Dec the dump was rebuilt: it was a smooth pale dome that read as a flat disc from a coach window.
Now it is a low uneven heap of leaves, earth and ash. Its lobed rim has the soil's colour, runs under
the ground and is hidden by strewn leaves.

After review (9 Dec, evening): the litter was redone (above; it read as bright confetti
mounds); the washing lines hang from a weathered wooden pole and a rusty GI pipe of the same
height (or a forked prop), clothes in strips with a ripple, an uneven hem and a lean, the
colours a little washed out; the washing stone, tank and street tap stand in a patch of
trodden wet mud instead of a raised dark slab. Festoons were placed nowhere (their poles fell
inside the shop just placed at the same slot); they now stand 5 m along and appear at a few
junctions a tile (TUVR 1, VAK 1-3 per tile). Re-measured: between EZP-TUVR, cab, 7.38 ms GPU,
2,951 draws, 13.85 M primitives (with other agents' changes in the same build since the
first measurement).

Coupling: `_plastered_runs` copies `trackside_details.gd` `_boundary`'s walk. If that changes,
copy the change, or the paint will hang where no wall stands. The test of the wall paint will
catch most such changes.

## References

Judged against photographs of the Kerala coast lineside and village lanes (nothing
downloaded):
- [Kerala Tourism: village life gallery](https://www.keralatourism.org/photo-gallery/village-life/)
- [Kerala Tourism: high-resolution village life](https://www.keralatourism.org/highresolutionimages/village-life)
- [A Kerala village home backyard, Cheruthana, Alappuzha](https://www.meghnaunni.com/2018/07/kerala-village-home-backyard-cheruthana-alappuzha/)
- [Rural India Online: along the coconut trail](https://wagtail.ruralindiaonline.org/en/articles/along-the-coconut-trail/), where husks are kept as fuel
- [Vattal Kurishu Palli](https://mdwiki.org/wiki/Vattal_Kurishu_Palli) and
  [the open-air granite cross of Arakuzha](https://syrianchristianmonumentskerala.blogspot.com/2022/05/21-open-air-granite-cross-of-arakuzha.html), for roadside cross chapels

## Playtest

1. Drive or ride from Ernakulam toward Alappuzha (Thuravur, Ezhupunna). Watch the walls
   beside the track. Some carry painted adverts in Malayalam and English, or colour blocks.
   Watch the verge for litter and the odd dump where houses back onto the line. Look past it
   for washing lines, firewood under tin, husk heaps, tanks on stands, blue tarps and
   lean-to sheds behind the houses.
2. Near towns (Thuravur, Kayamkulam, Varkala, Kottayam), look for hoardings facing the
   line. At night most of them are lit.
3. At level crossings and lanes near the line, look for the petty shops with their boards,
   bus waiting sheds, a kurishupalli or a small shrine with an orange dome, the street tap,
   lottery umbrellas, pole transformers and auto stands.
4. Check that nothing stands in a road, a house, a platform or the track, and that nothing
   floats or sinks on sloping ground. Check that the signs read the right way round from the
   train, and that the same things are there when you come back.
5. Use F10 to compare frame times with the previous build in a passenger view along the coast.

Not checked: rain (the sign shader has no wet look; the models take the scene's wetness
like other kit models), the Kozhikode line, and the Palakkad line in daylight pictures. Those
tiles build the same way, and the probe ran Kottayam's.
