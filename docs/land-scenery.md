# Working land and water beside the line (agent `land`, 9 December 2026)

What a rider should be able to read from the window: which part of Kerala this is. Added
by `game/land_scenery.gd`, models from `tools/blender/scenery_land.py`.

## What was added

| Model | What it is | Triangles |
|---|---|---|
| `land_hyacinth_mat` | a floating mat of water hyacinth (about 6 x 3.5 m): rounded light-green leaves on a dark water-logged edge, a few mauve flower spikes | 1.6 k |
| `land_areca_palm` | arecanut: ringed grey trunk 12-16 m, green crownshaft, arching pinnate fronds, a nut bunch | 1.9 k |
| `land_areca_pepper_palm` | the same palm carrying a black pepper vine to about 6.5 m | 2.9 k |
| `land_rubber_tree` | Hevea as tapped in a smallholding: grey trunk, the half-spiral tapping cut white with latex over brown renewed bark, spout, cup, polythene rain-guard skirt; forks at 3.6 m into a high crown of leaf whorls | 2.4 k |
| `land_rubber_smokehouse` | smallholder's smoke shed (laterite, blackened tiles), latex sheets drying on bamboo rods, a hand sheeting roller | 2.0 k |
| `land_cheena_vala` | Chinese fishing net: deck on posts at the bank, cantilever spar on an A-frame, king post and stays, net raised on four bamboo arms, stones on ropes | 3.5 k |
| `land_kettuvallam` | an 18 m rice barge: dark planked hull with coir seams, high ends, arched woven-mat roof on hoops | 3.1 k |
| `land_hay_kuna` | a straw stack (vaikkol kuna) round a pole on a stick platform, the cap weathered grey | 0.6 k |
| `land_pump_shed` | a Kuttanad paddy pump house on the bund: shed, asbestos roof, outlet pipe over the bund to the canal, supply pole | 0.6 k |
| `land_scarecrow` | stake, crossbar, old shirt and mundu, whitewashed pot head | 0.2 k |
| `land_duck_flock` | about forty ducks, mostly brown (Chara, Chemballi), some white | 3.7 k |
| `land_laterite_stack` | cut laterite blocks stacked by a house plot | 1.6 k |

The three trees are tree kinds of the library (`SceneryLibrary.TREES`): models with LOD
nearer than 60 m from the line (rubber 42 m: only a holding's nearest rows; at most 300 model
trees a tile), eight-view impostors (256 px views, 1024 x 512 atlases,
`assets/models/scenery/impostors/land_*`) beyond and for the hand-over. The props are one
architecture surface each, drawn in 128 m MultiMesh batches with their own ranges
(`PROPS` in `land_scenery.gd`); only the big ones (nets, barges, sheds, straw stacks) cast
shadows.

## Where it appears

Regions come from the merged chainage of the nearest line (`line_of`, `line_km`), with soft
bands (`rubber_country`, `kuttanad`, `net_country`, `barge_country`, `areca_share`,
`hay_share`, `laterite_country`), and from the tile's land cover, water polygons, mapped
canals, houses and ground.

- **Water hyacinth** (first priority after the user's own train video: it shows hyacinth,
  ponds and wet land again and again): bank-to-bank carpets on about half the small ponds and
  mapped canal polygons, long narrow mats along the canals, drains and ditches mapped as
  lines, and a fringe hugging the still banks of everything but the sea and rivers. Up to 120
  mats a tile, drawn to 210 m. **Since 28 December 2026 these are drawn by `game/water_mat.gd` instead
  (`docs/track-edges.md`); the old mats return with `TRAIN_GAME_NO_WATER_MATS=1`.**
- **Areca in homestead groups**: beside houses 26-200 m from the line, two to four rows of
  three to six palms 2.7 m apart on one side of the house, with a banana clump among them now
  and then; pepper on 40 % of them in the midland (Kozhikode line, Kottayam line, Nilambur),
  20 % on the coast. Shares 35-55 % of houses (none in Tamil Nadu's open country, fewer as the
  Palakkad gap dries).
- **Rubber** (modest, where it really grows): Kottayam line from Piravam Road (half) and
  Ettumanoor to past Chengannur; Kanyakumari's hills (Parassala-Kuzhithurai-Eraniel), lighter
  round Neyyattinkara; the hills by Wadakkanchery. Holdings on an absolute 64 m lattice, 30 %
  of eligible cells, only on midland ground (above 4 m, not open flats, not paddy, water or
  town), within 170 m of the line; rows 6.4 x 3.4 m along the contour; a fifth young. The block
  is reserved in the tile's occupancy, so no garden tree or undergrowth grows between the rows.
  A smoke shed at the edge of some holdings, its sheets facing the line.
- **Paddy**: straw stacks in the yards of houses beside paddy (the Palakkad plain most);
  pump houses where a canal, drain or stream runs past paddy, on the bund between, the outlet
  over the bund (Kuttanad most); scarecrows in growing rice; duck flocks (with a herder under
  an umbrella) on flooded or harvested Kuttanad fields (coast Alappuzha-Haripad, Kottayam line
  Chingavanam-Chengannur, Vaikom).
- **Backwater**: Chinese nets on wide water off a low bank at Kochi (Ernakulam-Aroor,
  Tripunithura), Vaikom, Kollam (Ashtamudi, Paravur), at most five a tile, 22 m apart, the
  whole net over open water; one rice barge at a bank in Kuttanad, Vembanad and Ashtamudi.
- **Laterite**: cut-block stacks by a few house plots in the midland.

## Rules (tests: `tests/test_land.gd`)

Trees: 18 m (rubber) / 20 m (areca) or more from the line, off stations (12 m), mapped rails
(9 m), the lineside clearance, roads and houses (occupancy), water and paddy. Props: the
shared yard rules (`kerala_scenery.dry_clear`: 22 m + radius from the line, off water,
roads, houses, stations, the clearance) and level ground. Floating things: their whole
footprint inside the water polygon, 14 m + radius clear of the line (bridges), off stations.
Everything is seeded from absolute map positions, so a rebuilt tile is identical and a tree
on the seam belongs to one tile. Nothing writes shared state on the builder threads.

## Cost

`tools/look.gd --gpu --aa` at 1600x900 on this PC, the same build run on / `TRAIN_GAME_LAND_OFF=1`
/ on again, back to back (three other agents were rendering at the same time, so single GPU
numbers jump by up to 5 ms; the second on run is the quiet one). Primitives are exact.

| View | GPU ms on (2nd run) | GPU ms off | Primitives on | Primitives off | Draws on / off |
|---|---|---|---|---|---|
| KTYM-CGV cab (rubber over the cutting) | 5.45 | 6.74 | 9.88 M | 14.05 M | 3035 / 3079 |
| KTYM-CGV low | 6.11 | 7.96 | 10.11 M | 15.87 M | 3059 / 3155 |
| KTYM-CGV side | 5.02 | 6.57 | 8.18 M | 12.54 M | 1795 / 1779 |
| Vaikom Road pond (xz 19482,20063) cab | 5.81 | 6.41 | 8.79 M | 11.72 M | 2850 / 2923 |
| pond low | 5.62 | 5.03 | 9.03 M | 8.66 M | 2718 / 2670 |
| pond side | 6.69 | 5.51 | 11.39 M | 8.69 M | 1489 / 1454 |
| SRTL-TRVZ cab (areca, coast) | 5.56 | 5.42 | 7.58 M | 7.87 M | 3110 / 2955 |
| SRTL-TRVZ low | 4.75 | 4.63 | 7.35 M | 7.49 M | 2954 / 2853 |
| SRTL-TRVZ side | 4.35 | 4.27 | 4.84 M | 4.95 M | 1396 / 1385 |

Over the nine views: 49.4 ms against 52.5 ms, 77.2 M primitives against 91.8 M, +0 to +155
draws. The one worse view (pond side, +2.7 M, +1.2 ms) is not the cost of these models: with
every land tree a billboard (`TRAIN_GAME_LAND_SKIP=models`) or with no land billboards
(`=far`) it is unchanged (11.37 / 11.38 M); only leaving the rubber holdings out
(`=rubber`) brings it to 9.2 M. The reserved holdings move where the chunk's own random
planting puts its trees, and a heavy scanned broadleaf (jackfruit, 345 k triangles at LOD0) can
land in or out of a view; at Kottayam the same reshuffle saves 4-6 M. Detailed tile build
(headless, 16 tiles round KTYM, KUMM, AMPA, KZT, CGY): 45.1 s against 44.4 s, about +40 ms a
tile (+1.5 %), on the builder threads.

## Rebuild

```
blender --background --factory-startup --python tools/blender/build_land_scenery.py [-- --only=land_hyacinth_mat] [--no-bake]
<godot> --headless --path . --import
<godot> --headless --path . --script res://tests/run_tests.gd -- --filter=test_land.gd
```

`TRAIN_GAME_LAND_OFF=1` leaves all of it out (paired measurements);
`TRAIN_GAME_LAND_SKIP=rubber,areca,houses,fields,waters,models,far` leaves parts out.

## References

Judged against general photographs and descriptions of Kerala's lineside and working land
(no pixels copied): the user's own train video frames (private working reference: hyacinth on
a canal near Cherthala, areca behind a fence on the coast, wetland and homesteads);
Kerala Tourism's Kuttanad page
(https://www.keralatourism.org/destination/kuttanad-alappuzha/59/, also cited in
`docs/kerala-scenery.md`) and commonly published photographs of Kochi's and Kollam's Chinese
fishing nets; the Rubber Board's
descriptions of smallholder tapping, cups, rain guards and sheet smoking
(https://rubberboard.gov.in/); kettuvallam and pump-house descriptions of Kuttanad's
padasekharams.

## Playtest

1. Kottayam line, Ettumanoor to Chengannur (cab and a coach window): rubber holdings in rows
   behind the boundary, grey trunks with the white tapping cut, cup and polythene skirt at
   chest height, a smoke shed with sheets now and then. They should be occasional, not a wall.
2. Any coast stretch (Cherthala, Thuravur, Kumbalam): slender areca in tight groups behind the
   houses, some wrapped in pepper, a banana among them.
3. Ponds and canals near the line (Vaikom Road, Kumbalam, Alappuzha, Kollam): hyacinth along
   the banks and carpeting some ponds and canals; nothing floating above a road or on a bridge.
4. Kumbalam-Aroor and Kollam's lakes: Chinese nets at the bank, the net raised over the water.
5. Alappuzha-Haripad: straw stacks in yards by the paddy, scarecrows, a duck flock with its
   herder; a rice barge at a bank now and then.
6. Night and rain: no prop should glow or float.

## Not done / next

- Coir retting and yarn frames, stake nets, lotus, temple ponds with stepped ghats, laterite
  quarry faces, tapioca and pineapple plots.
- Pump houses are rare: mapped canals seldom run beside paddy (or the open flats drawn as
  paddy) within reach of the line. Mapped paddy near the line is almost absent, so paddy
  props use the open wet flats as well.
- The straw stack still shows its facets close up (the unified prop export hardens normals).
- Tree billboards seen from above (aerial views) read pale; from the train they are right.
- The wet rank verge and creepers on trees (the video's most constant sight) belong to the
  lineside growth (`coastal_vegetation.gd`, not this agent's files).
- Nilambur's rubber blocks (`regional_flora.gd`) still use the narrowed teak model; they
  could take `land_rubber_tree`.
- Ground under rubber is the garden floor's shade, not leaf litter.
