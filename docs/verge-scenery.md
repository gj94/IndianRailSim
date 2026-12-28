# The verge: rank growth beside the line (agent verge, 10 December 2026)

**Replaced on 27 December 2026** by a closed verge (`docs/ground-as-it-is.md`). The fields, the creepers on walls and
`TRAIN_GAME_NO_VERGE` below still hold; the clumps, their rows and their picture do not.

The user's own video shows, more than anything else, tall wet rank grass and weed bushes
massed right up to the cess, creepers over the bushes, taro in the wet hollows, red earth
where it is trodden: never a lawn. The cab view showed a smooth green lawn with sparse
blade tufts between the houses and the track, the one thing that most made it look like a
game. This replaces it on the railway's own land and thins it out into the gardens.

Code: `game/verge_growth.gd` (placement, mesh, fields), `game/shaders/verge_growth.gdshader`
(the cards), `game/shaders/verge_ground.gdshaderinc` (the same fields for the ground) and the
railway-strip part of `game/shaders/geographic_ground.gdshaderinc`. Painting:
`tools/blender/scenery_verge.py` -> `assets/textures/verge/verge_atlas.png`. Test:
`tests/test_verge.gd`. Hook: `game/coastal_vegetation.gd` `groundcover()` (no hook in
`geographic_scenery_chunk.gd`); main-thread preparation: one line in
`game/geographic_world.gd` after `trackside_assets.gd prepare`.

## What it is

- **Clumps of crossed cards, not blades.** Each clump is three crossed vertical cards
  (6 triangles, cull disabled, alpha-tested with alpha-to-coverage) showing one cell of a
  1024 x 1024 painted atlas. Many large cards cost fill, not primitives: about 7,000 clumps
  in a tile with 2 km of line are 42,000 triangles, where the blade patches they replace
  were 650-860 triangles each.
- **Eight plants** (cells of 512 x 256, painted from code: Bezier blade strokes and analytic
  leaves, no photographs): rank guinea grass; rank grass with yellowing tips and seed
  stalks; dry straw grass; a Chromolaena / Lantana weed bush; a creeper (Mikania) mound;
  low cess weeds; taro (colocasia) in a wet hollow; wet sedge and fern. Each card shows a
  different 72 % window of its cell, some mirrored, so neighbours do not repeat.
- **One mass, not cards:** the normals lean out of the clump's middle and the shader uses them
  on both faces; light comes through the blades (backlight); the foot sits in the clump's
  own shade. They sway in the wind (`weather_wind`) and wet, darken and gloss in the rain
  (`land_plant.gdshaderinc`, the same as the trees).
- **Rows from the cess to the boundary.** Along every running line's reference alignment,
  both sides, rows 1.05 m apart from just beyond the tracks' clearance envelope to the
  railway boundary (11.3 m from the alignment), a clump every 1.1 m along each row with
  the rows staggered and wandering (a ragged edge against the cess). Only low weeds on the
  boundary walls' line (11.3-14.6 m), then a thinner band in the gardens to 30 m (every
  other clump along the rows, 90 % kept, a fifth larger).
- **Variety in absolute map position** (fields, the same functions in GDScript and in the
  ground shader): *wet hollows* (58 m and 17 m noise) take taro, sedge and creeper and a
  deeper, bluer green, and gather water in the rain; *dry stretches* (93 m) yellowing and
  straw grass; *cleared ground* (37 m and 11 m: by houses, lanes, where it is cut or grazed)
  thin out to short weeds over trodden red earth; *vigour* (29 m) how tall it stands
  (0.3 m low weeds to about 2.4 m creeper mounds, head-high at most). Nothing tiles.
- **The cess path** is the same in both: its width (0.1-1.7 m beyond the cess shoulder,
  31 m and 7 m noise) is drawn by the ground shader and kept clear by the placement.
- **The ground under it** (`geographic_ground.gdshaderinc`, railway strip only): the lawn
  grain is broken by a finer mottle at the scale of clump feet and gaps; shaded darker
  under the growth to the boundary; the rank colouring reaches 28 m, fading out by 46 m
  (was 16 / 30 m); cleared patches show trodden murram and leaf litter; wet hollows are
  deep green and hold a little more water. The garden floor under trees keeps its own look.

## Round 2 (after review, same night)

- **Colour.** Round 1's weed bushes were lime and self-lit (sampled in the cab picture:
  HSV hue 82, saturation .65-.71, value .45, against palms and mango at hue 108-136,
  saturation .23-.35, value .30-.42). Now: an olive / bottle-green / grey-green palette with
  dead brown stalks in the painting; the shader desaturates by a fifth and darkens by 15 %,
  darkens the inside of the mass (where the coarse mip is solid) and the foot (AO .4,
  applied to direct light too), backlight cut from .32 to .10, normals lean up far less.
  Each clump its own hue (towards blue-green or yellow-brown) and value (+-20 %). Sampled
  after: hue 69-79, saturation .38-.40, value .32-.36, at the trees' value.
- **Shape.** Mostly rank grass going to seed (rank 48 %, seeding 30 %, bushes 8 %, creeper
  6 %, sedge 8 % on ordinary ground); the grass cells painted as fewer, peaked tussocks
  with dead, snapped and leaning stalks and seed heads (`dead_stalks`), blade tips
  thicker so they survive the mip levels; cards lean out 23 degrees so the clump shows its
  top from the cab. Heights from ankle to head-high in drifts (an 11 m noise with the
  vigour field, 0.55-1.4 times); irregular gaps (a 6.5 m noise, `gap_at` / `verge_gap`)
  where the ground shader draws dark damp soil and leaf litter; single tall seeding stems
  standing out of the cess edge.
- **Creepers.** Sheets hanging over the track side of the boundary walls and fences of
  `trackside_details.gd` (its own choice of wall or fence repeated from its hashes and
  checks, only inside a run, half the 6 m panels, 2.6-4.6 m wide), and up one in three
  trunks and poles (coconut, mango, rain tree, small tree, utility pole) within 30 m of the
  line: the creeper cell hung upside down (dense along the top, a ragged hem), in the same
  MultiMeshes (`INSTANCE_CUSTOM.r` + 1 = hanging).
- **Neighbours.** The village items (litter, dumps, hoardings, yards: `village_scenery.gd`
  adds each footprint to the tile's occupancy) now keep the clump's whole card clear
  (radius 0.95 x half-width + their 0.2 m margin; was 0.7).

## Rules it keeps

- **Clearance.** A clump's half-width (its card across the line at worst, less the turn) is
  its radius against `vegetation_clearance` (3.15 m round every track centre, platforms,
  1.2 m round signal posts): nothing reaches into the structure gauge, and nothing stands
  between the cab and anything nearer the track (km posts, location boxes, speed boards and
  signals all stand nearer the track than the growth starts).
- Off water, sand, roads, buildings and platforms (land-cover mask, tile occupancy), station
  sites, bridges, the Walayar ghat; paddy only to 8 m beyond the envelope (the embankment);
  clear of the gang huts, rest shelters, ballast heaps and cabinet rows of
  `pway_scenery.gd` (read from its `pway_placed` meta).
- **The regional lines keep their look:** in the ghat forest nothing; in the dry country
  (`regional_flora.gd` dry / Tamil Nadu weight over 0.45) no cards at all, thinner where the
  weight is lower, and the ground shader's new shade and cleared earth are scaled out by
  the regional shader's own dry / fallow weights (checked at Palakkad and Coimbatore: the
  same as before).
- **Deterministic:** every draw is a hash of absolute chainage (two 32-bit hashes, a byte per
  draw) or of absolute map position; nothing reads or advances the chunk's random sequence.
  A clump belongs to the tile its centre stands in (pieces crossing the tile are all walked).
  The blade patches of `coastal_vegetation.gd` keep out of every 4 m cell with a clump,
  after drawing their random numbers, so the rest of the planting is unchanged.
- **Threads:** placement runs on the tile builders; the mesh and its ShaderMaterial are made
  on the main thread before they start (`verge_growth.gd prepare()` from
  `geographic_world.gd`); a builder arriving first would build its own copy outside the lock
  and only the assignment is locked. No library kind is used (no `Kerala.ASSETS` entry
  needed): the module adds its own MultiMeshInstance3D nodes to the tile.
- **Distance:** one MultiMesh per 40 m cell, visible to 115 m with a 30 m self-fade; beyond,
  the ground's rank colouring carries the look. No shadow casting.

## Cost

Measured with `tools/look.gd --gpu --aa` at 1600 x 900, same build, `TRAIN_GAME_NO_VERGE=1`
for off. Several agents rendered at once, so GPU ms are not comparable tonight; primitives
and draw calls are exact.

Paired runs back to back after round 2 (`.local/night/verge/r2_off.log`, `r2_on.log`), cab
views (`cab` = 60 m before the place, `cab@n` = n m before), `low` = 1.7 m beside the track:

| View | Off: primitives / draws | On: primitives / draws | Change |
|---|---|---|---|
| Ezhupunna-Thuravur cab | 13,864,094 / 2,959 | 13,382,270 / 2,971 | -481,824 / +12 |
| Ezhupunna-Thuravur cab@400 | 9,560,238 / 3,215 | 9,332,088 / 3,233 | -228,150 / +18 |
| Ezhupunna-Thuravur cab@1500 | 12,080,721 / 4,023 | 11,776,143 / 4,038 | -304,578 / +15 |
| Ezhupunna-Thuravur low | 10,430,106 / 2,796 | 10,099,284 / 2,814 | -330,822 / +18 |
| Kottayam cab@400 | 9,464,693 / 3,180 | 9,457,421 / 3,193 | -7,272 / +13 |
| Kottayam cab@1500 | 7,830,353 / 2,972 | 7,586,219 / 2,986 | -244,134 / +14 |
| Kayamkulam cab@400 | 13,890,120 / 3,313 | 13,814,454 / 3,326 | -75,666 / +13 |
| Kayamkulam cab@1500 | 14,526,716 / 3,821 | 14,120,108 / 3,834 | -406,608 / +13 |

Primitives fall (the blade patches the cards replace cost more than the cards); draw calls
rise by 12-18 (one per 40 m cell in range). Inside the stations (Kottayam and Kayamkulam
`cab`, `low`) nothing changes (+1 to +5 draws, a few hundred primitives). The cost to measure on a quiet PC is fill: the
alpha-tested cards cover much of the lower half of a cab view within 115 m (GPU ms tonight
were noise from five agents rendering at once).

Tile build (builder thread, `TRAIN_GAME_VERGE_DEBUG=1` prints `VERGE tile`): about 280 ms
for a synthetic tile with 512 m of double line and 10,000 clumps on a quiet core
(`.local/night/verge/tools/bench.gd`); 35-890 ms on the real coast tiles measured under
tonight's load (most 250-500 ms). No main-thread work besides the MultiMesh nodes'
adding with the tile.

Off switch: `TRAIN_GAME_NO_VERGE=1` (no clumps, the blade patches back where they were; the
ground shader's changes stay).

## Rebuild

```
"C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup --python tools/blender/scenery_verge.py -- --out=assets/textures/verge/verge_atlas.png --preview=.local/verge_preview.png
<godot> --headless --path . --import
<godot> --headless --path . --script res://tests/run_tests.gd -- --filter=verge
```

## References

Judged against the user's own video frames (`.local/scenery-agents/reference/`, private):
12 (creeper mat to the ballast, cabinets in the weeds), 16 (weedy grass and shrubs on a
low bank), 17 and 38 (banana, shrub and a continuous weed carpet at the cess), 19 and 20
(red laterite verge), 34 (cabinet standing in tall grass), 56 and 64 (wet low ground).
Plants: Chromolaena odorata and Mikania micrantha are the commonest lineside weeds of
Kerala; guinea grass (Megathyrsus maximus) and colocasia in the wet.

## What the user should playtest

- From the cab at noon between Ezhupunna and Thuravur, out of Kottayam and near Kayamkulam:
  rank grass, weed bushes and creeper mounds massed to the cess path on both sides, wet
  stretches with taro, dry yellowing stretches, cleared red-earth patches by houses.
- At speed: no popping as the growth hands over to the ground at about 115 m, no shimmer.
- Rain (the growth darkens and glistens) and night (it reads in the headlight).
- Signals, boards and km posts all still in plain view.
- F10 in a dense view: the GPU time with and without `TRAIN_GAME_NO_VERGE=1`.
