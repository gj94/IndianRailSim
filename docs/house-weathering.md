# House weathering, mapped-building facades and road grime

Agent `houses`, night of 10 December 2026. From the train the buildings looked freshly
rendered: clean pastel boxes, bright orange roofs, grey extrusions with flat window decals,
toy-clean vehicles. Kerala buildings after a few monsoons look nothing like that (the
user's own video frames, `.local/scenery-agents/reference/INDEX.md` "Houses and backyards"
and "Shops and roads"; Kerala Tourism's modern and traditional house pages listed in
`docs/kerala-scenery.md`): black-green rain streaks under every eave, sill and slab edge,
algae up from the ground and on the shaded faces, faded and patched distemper, flaking
plaster, clay tiles gone dull brown-red to near black with moss, rusty tin, exposed
concrete frames with brick infill, black plastic tanks and stair-head rooms on flat roofs,
grilled windows and wooden shutters.

Everything here is drawn in the shaders that already draw those things, so it costs no
draw calls and no textures. The few parts given to plain mapped buildings go into their
tile's existing merged batches.

## Off switch

`TRAIN_GAME_NO_HOUSE_WEAR=1` turns all of it off and gives the old look exactly: the
shader wear (`house_wear` 0), the impostors' match (`building_wear` 0), the vehicles'
grime (`grime` 0), the mapped buildings' facades and parts (the old quad and box tank),
and the kit buildings keep their StandardMaterial3D. `TRAIN_GAME_HOUSE_WEAR=<0..1>` scales
the shader wear for comparisons.

## What is drawn

### 1. Monsoon wear on every building (`game/shaders/house_wear.gdshaderinc`)

Included by `scenery_architecture.gdshader` (the catalogue houses, shops, the town
shop-houses, Tamil towns, landmarks, mapped extrusions, foundations), by
`scenery_surface.gdshader` for the library's `masonry`, `roof`, `metal` and `wood` finishes
(models built with separate materials, and every model or prop that uses those finishes:
walls, concrete poles, sheds) and by the new `house_wear_standard.gdshader` (the textured
kit buildings, below). World-space and
per building (the instance seed for models, the facade seed for mapped buildings, an 11 m
cell otherwise). Detail finer than the pixels (flakes, lichen, hairline runs at about 10 cm;
streak lanes and single tiles at about 25 cm) fades to its average with distance (metres
per pixel from the screen derivatives), so distant houses do not sparkle.
`TRAIN_GAME_HOUSE_WEAR=debug` paints the covered surfaces in flat colours by material (red
plaster, green tile, blue metal, yellow timber, magenta mapped walls) to check coverage.

| Surface | Wear |
|---|---|
| Painted plaster (categories 1, 10, 11), walls | paint faded towards chalk grey by 25-75 % per building and dulled by road dust and soot (more on older buildings); uneven brushwork; repainted patches; flaking paint showing grey cement with a dark rim, ragged (four-octave noise), only on painted (light) walls; rain streaks hanging from every storey line and eave (each 25 cm lane its own length, 0.35-2.7 m, with hairline runs between) and from every window sill; a dark damp line under each slab and chajja and a grey curtain of old runs fading 1-2 m down the wall below it; algae (black-green) up from the ground and on north faces; rising damp with a ragged tide line, a dark plinth band below 0.45 m, splash mud at the foot (models and mapped buildings, which know their floor) |
| Flat concrete tops (terraces, copings, sunshades) | blackened by monsoon mould in blotches, near black on old roofs |
| Soffits | damp and dark |
| Clay tiles (2) | every tile its own fired colour, a few burnt dark; the roof darkened and dulled together from orange to brown-red by age (65-100 % per building; strong in albedo because the tone mapping hides a mild darkening, and duller as well as darker because a darkened orange alone only turns redder); black moss runs down the slope and in blots, more on north slopes; small grey-green lichen spots |
| Tin and steel (3) | rust breaking through in patches |
| Timber (9) | silvered by the sun, dark at the foot |
| Windows (4) | steel grills (bars every 11.5 cm and a mid rail, dark or painted blue-green) on three quarters of the houses; about one window in six behind closed planked shutters, varnished or painted; both cut the lit rooms at night |

### 2. Mapped buildings (the extrusions) get a facade (`game/house_wear.gd`, category 11)

`geographic_scenery_chunk.gd` `_building` now draws each wall with
`HouseWear.wall`: the wall carries category 11 and its facade coordinates in UV (x: 256 per
building plus the window-column coordinate, whole numbers on the column lines; y: height
above the floor). The shader draws an exposed concrete frame (columns on the window-column
lines, a beam and slab edge on every 3.1 m storey) in white or a darker shade of the wall,
the wall in one of nine Kerala colours (cream, pink, green, sky blue, yellow, lavender,
salmon, bare cement grey; one building in eight never painted at all), plaster grain, and on about a quarter of
the buildings bare brick infill in some upper bays. Then the wear above.

Parts, within 420 m of the line (the same reach as the window frames), all in the tile's
existing `architecture`/`architecture_detail` batches:

- a front door (a timber leaf, or a shop's rolling shutter with its drum box on a quarter
  of road-side buildings) on the ground floor of the wall that faces the nearest road, with
  frame, concrete step and sunshade, instead of the window there;
- balconies (slab, solid parapet painted like the wall, 0.9 m deep, inside the metre the
  chunk keeps clear of roads) on upper floors of a third of the road-facing walls;
- on flat roofs: a stair-head room with its slab on most buildings of two storeys or more
  (kept inside the footprint), and a black plastic tank (eight-sided, with its lid) on a
  short stand, or on the stair-head room's roof; and on three roofs in four a 0.6 m
  satellite-TV dish on a short pole near a corner, looking high to the south-east (where
  the DTH satellites stand from Kerala, about 145 degrees and 72 degrees up).

### 3. The textured kit buildings (`tf3_BLD_*`, `house_wear_standard.gdshader`)

The kit houses and sheds have glTF StandardMaterial3D surfaces. They are many of the
houses seen from the train: `kerala_veranda`, `laterite_cottage` and `coastal_shop` resolve
to `tf3_BLD_Home_Verandah_01`, `tf3_BLD_Cottage_Hipped_01` and `tf3_BLD_TeaShop_Open_01`
(`trackside_assets.gd` ALIASES), and `tf3_BLD_Home_Concrete_01` is one of the six homestead
houses. `HouseWear.standard()`, called from the
library's `_collect` for their plaster, lime, concrete, laterite, red-oxide, tile, aged
metal and timber materials, gives each source material one ShaderMaterial that draws it
as before (albedo texture x colour, normal map, ORM roughness/metallic, UV scale) plus the
wear. Same surfaces, same draw calls. Glass and shutters keep the night-window materials.
Their billboards (from 180 m) take the same `building_wear` as the catalogue houses'
(one line in `trackside_assets.gd` `prepare`). In `TRAIN_GAME_HOUSE_WEAR=debug` they show
cyan.

### 4. Road vehicles (`game/shaders/road_vehicle.gdshader`)

Road dust thrown up on the lower body in blotches, rain runs down the painted sides,
dusty roofs, a dark mud band along the sill, sun-faded paint (per vehicle, from its paint
colour), and on the buses' side windows the seat backs in the lower third and a shutter in
the body's colour let down in about one bay in five (Kerala buses run with open windows);
a let-down shutter is dark at night. The buses' tyres now stand just proud of the body in
dark wheel arches, with a black rubber skirt along the sill (`road_vehicles.gd` `_bus`, 16
triangles more; the old bus with the switch off). Same footprints.

### Distant houses (`scenery_impostor.gdshader`)

The impostor atlases were baked from the clean models. Building impostors (the
catalogue houses from 220 m, the kit houses from 180 m) now take
`building_wear`: their roofs (red texels) are darkened as the near roofs average and
their walls a little, so the hand-over does not brighten. Checked
in three `--film` runs (60 frames, 250-300 m approaches at the coast cutting, the town row
and a homestead lane): no visible jump.

The homestead houses drawn by `scenery_surface.gdshader` (`masonry`) had a photographed
plaster texture that read as a teal speckle; with the wear on, its contrast is halved
under the distemper, and the wear paints the wall's real marks on top.

### In the rain (agent wetqa, 10 Dec 2026)

Until then every building drawn with the wear (houses, shops, mapped buildings, kit
buildings, gang huts, the lineside cabinets and boundary pillars) stayed dry and matte in a
downpour while the ground, platforms and station buildings beside it went dark and glossy.
`house_wet()` in `house_wear.gdshaderinc`, called at the end of `house_weather()`, reads the
ground water map at the wall as `kerala_station_building.gdshader` does: plaster (porosity .8)
and clay tile (.6) darken most, tin hardly; plastered walls wet in runs under the storey lines
that grow with the soaking, roofs all over, soffits stay dry, a splash band at the foot while
it pours; roughness falls with the film. A uniform branch: nothing in dry weather. Distant
impostors (`scenery_impostor.gdshader`, building_wear) take an average darkening from the
same film so the 220 m hand-over does not brighten in the rain. (`weather_ground.gdshaderinc`'s
parameter `world_normal` was renamed `face_normal`: it clashed with these shaders' varying.)

## Not done

- No Blender model was rebuilt and no impostor was rebaked: the wear made the models'
  own materials look used, and the time went to the mapped buildings (the grey boxes) and
  the kit buildings instead. The next step would be the `tiled_house` and
  `kerala_veranda` roofs (Mangalore tile ridges) and a proper sit-out with clutter.
- Wet weather on buildings (darker walls and roofs in the rain, as the station
  buildings have): `tools/look.gd` cannot show rain, so it was left for a session that can
  look at it.
- Vehicle geometry is otherwise unchanged (the cars, autos and lorries keep their
  proportions); the bus's arches are the only new parts.

## Cost

Exact draw calls and primitives from `tools/look.gd --gpu` at 1600x900, the same cameras
with `TRAIN_GAME_NO_HOUSE_WEAR=1` (off) and without (on), 10 December 2026 (GPU
milliseconds not comparable tonight: five agents rendering; measure them in the morning
with the switch). Draw counts move by up to about 20 between any two runs at the same
camera because road traffic differs; the wear adds no node, surface or material.

| View | Draws off | Draws on | Primitives off | Primitives on | Change |
|---|---:|---:|---:|---:|---:|
| Kottayam (KTYM) aerial, dense town | 1,919 | 1,919 | 9,122,826 | 9,137,106 | +14,280 |
| Kottayam side | 1,537 | 1,532 | 7,768,492 | 7,785,042 | +16,550 |
| Chengannur (CNGR) side | 1,308 | 1,313 | 5,470,108 | 5,488,926 | +18,818 |
| Coast cutting xz 25436,47294 cab | 3,132 | 3,135 | 9,075,335 | 9,086,597 | +11,262 |
| Town row xz 47191,134860 cab | 3,250 | 3,245 | 10,576,768 | 10,563,608 | -13,160 |
| Level crossing lc#138 road | 1,692 | 1,681 | 6,479,585 | 6,479,279 | -306 |

Over 29 cameras at seven places at most +19 k primitives (the doors, balconies, stair-head rooms, tanks and dishes of the
mapped buildings, within 420 m), against the night's budget of +1.0 M and +150 draws.
The shader work is ALU only: about 25 value-noise lookups per building pixel near the
camera, fewer with distance (flakes and lichen are skipped where the pixels cannot show
them); no texture reads were added. The GPU milliseconds are for the morning's quiet
measurement with the switch.

## Tests

`tests/test_house_wear.gd`: the switch; the mapped wall's category and facade coordinates
and the switched-off wall being the old quad; building slots small enough for exact
column lines; one front door per building on the road side, none on upper floors; no parts
when switched off; doors, steps, sunshades and balconies within a metre of the wall;
stair-head rooms and tanks inside the footprint and on the roof; the switched-off roof
being the old box tank; the same parts from four threads at once; the kit buildings'
materials (plaster and tile converted, one per source; glass, leaves, other kits and the
switched-off game left alone); the shaders carrying the wear, the include bringing no
textures. Also run: `--filter=homestead`, `night_window`, `impostor` (no tests match),
`scenery`, `road_traffic`, `thread_audit`.

## Playtest

1. Ride any stopping service on the coast line in daylight and look out at the houses
   20-80 m from the line: streaks under the eaves and sills, damp plinths, faded and
   patched paint, roofs dull brown-red with black moss rather than orange. Tell me if it
   reads as overdone (one number: the strength, `TRAIN_GAME_HOUSE_WEAR=0.6` to try less).
2. The plain mapped buildings in the towns (Kottayam, Ernakulam, Thrissur): concrete frame
   and beams, pastel walls, a door on the road side, balconies, black tanks, stair-head
   rooms and dishes on the roofs instead of grey boxes.
3. Watch a house as the train approaches from 300 m: it should not brighten or change
   colour where it turns from the billboard into the model (about 220 m).
4. At night (after 19:00): windows still lit room by room, now behind grills, a few
   behind closed shutters.
5. At a level crossing: buses and lorries with road dust on the lower body and a dark
   mud band at the sill, buses with open windows, seat backs and a few shutters down;
   the bus's tyres in dark wheel arches.
6. Frame rate: none expected (no new draws); compare with `TRAIN_GAME_NO_HOUSE_WEAR=1`.
