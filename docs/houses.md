# Houses, flats and shops beside the line

The data says where a building stands, how large it is, which way it is turned, how many storeys it has and
sometimes its use (`docs/open-trackside-data.md`). No source says what it looks like. That is drawn here, to
look like today's Kerala and Tamil Nadu. It is a likeness of the kind of house, not a survey of that house.

## Where it is

| file | what |
|---|---|
| `game/house_styles.gd` | the families of houses, flats, offices, sheds and halls |
| `game/shop_styles.gd` | shops and shop buildings |
| `game/house_mesh.gd` | the pen they draw with: whole boxes and plates at once |
| `game/open_trackside_houses.gd` | which footprint gets what |
| `game/kerala_towns.gd`, `game/tamil_towns.gd` | shop rows and plots where there is no building data |
| `game/tamil_sign_words.gd` | the names on the boards; `tools/make_tamil_sign_atlas.gd` draws them |
| `game/shaders/scenery_architecture.gdshader` | walls, windows, stone, sheet, shop fronts |

## The families

| Kerala | |
|---|---|
| tiled | the old house: hipped roof of clay tiles, a veranda on pillars, laterite or plaster |
| slab | the concrete house of the 1980s and 1990s: sit-out, sunshades, often a sheet roof on posts over the terrace |
| sloped | from about 1995: tiles on sloping slabs, gables across the front, a porch |
| box | today's villa: white and grey boxes, stone, wide glass, a car porch |
| small | one or two rooms of block or laterite under sheet or tile |

| Tamil Nadu | |
|---|---|
| plain | flat roof with a parapet, an open stair up the side, strong colours |
| village | the raised seat (thinnai) before the door, tiles or thatch brought low over it |
| row | narrow houses wall to wall |

Both: **lodge** (three and four storeys), **tower** (flats of five storeys and more, on stilts), **office**.

Shops: **old** (tiles, a pent roof over the pavement on posts), **plain** (concrete, rooms or a gallery above)
and **new** (coloured panels and glass).

## How one is chosen

- The seed is the building's place, so it looks the same at every visit.
- Size and storeys come first: small footprints are small houses, five storeys are flats.
- A slow drift over about 150 m makes whole lanes older or newer. Towns have fewer tiled houses.
- Tamil Nadu begins where `scenery_regions.gd` says, mixed over the border villages, or where the data says so.
- Parts of one outline (`group`, `part`) take the colours and family of the main part.
- A wall that stands against a neighbour (`party`) has no windows.
- A measured `height` (metres to the roof) gives the storeys, at 3 m each, less 0.8 m for the parapet. A very small roof takes no
  more than two or three: there it is a tree that was measured. `what()` in `open_trackside_houses.gd` decides, and
  `tests/test_house_styles.gd` holds it to made-up heights.
- Five storeys and more are flats, or offices when the map says so (and now and then where it says nothing, more often in a town
  centre). A wing takes its own height and the look of its main block.
- 6 to 13 m high, over 420 m2 and more than 13 m deep, with no use known: mostly a hall, in a town centre seldom.
- Flats stand on pillars over the parking, on a busy street often over shops. Balconies run up in columns; above ten floors and
  beyond 135 m slab and rail are one piece. Stair, lift room and tanks stand on the roof. Every other window is in the shader.
  Blocks go up to 45 floors (the tallest mapped has 40; heights measured from above stop at 63 m, 21 floors). Windows are counted by
  the floor, so they never stretch. Forty floors take 3,400 triangles and 1 ms of the worker's time near the line, 600 far from it.
- A part of a tower less than 9 m wide or deep is drawn plainly: walls with windows from the ground up, a band every fifth floor and a
  parapet. The map draws many towers in such parts; pillars, balconies and the lift room belong on the main one.
- About one small Kerala house in six is one of the older models.
- One paint, with white or another tone of the same paint. A second strong colour comes on about one house in fourteen.

A height of 0 is one that was not measured. Fields that are missing are read with defaults.

## How near, how much

- To 80 m from the line: everything (grilles, drain pipes, air conditioners, goods before the shops).
- To 135 m: windows, sunshades, posts and roofs in full.
- Beyond: the walls carry their windows in the shader (category 5) and small parts are left out.
- Past 300 m, and in the tiles away from the line: `distant()`, a box with its roof in at most 28 triangles, called from
  `far_houses()` in `game/open_trackside.gd`. `look()` says which colours the full house has; a test compares the two, so nothing
  changes colour where they meet.

Everything joins the tile's one architecture mesh. A house has no draw call or material of its own. Name boards are one
surface a tile, as they were.

## The shader's categories

The category is in the vertex alpha, times 15. New ones:

| | |
|---|---|
| 5 | a wall with its windows; for flats also balconies, air conditioners, washing |
| 6 | stone slips, or laterite blocks where the paint is reddish |
| 7 | ribbed roofing sheet |
| 12 | one window: painted grille, timber shutters, or wide modern glass |
| 13 | a painted wall that knows its height |
| 14 | an open shop: one looks into a room with shelves, a counter and a tube light |

5, 6 and 13 carry the building's slot (1 to 61) in the texture coordinate. Slots 1 to 12 are freshly painted and show
little wear, 13 to 40 more, 41 and above are flats.

## At night

- **Homes.** Each room has its own seed (`_room()`). At 19:30 most homes have one to three rooms lit, some also the lamp at the
  door; between ten and midnight most go dark; a few burn all night.
- **The bulb at the back.** About 60 % of the houses within 120 m of the line have one more, on the wall towards the line, where that is
  not the front. It counts among the same lamps.
- **The lamp at the door.** A house leaves the place in `s.porch`, an open shop the place over its pavement. They join the
  sites of `game/residential_lighting.gd`: at most 224 glowing lamps are drawn, each with a soft patch of light round it, and 8 within
  62 m really give light, without shadows. More houses mean more places for these lamps, never more lights.
- **Shops** are open and lit until between about nine and eleven and open again between five and seven. About one in nine stays
  shut. One tube hangs under the ceiling and the light falls off to the back and the corners. A board carries its shop's seed in
  its alpha, so it is lit only while that shop is open.
- **Glass with no room behind it** (balcony rails, solar panels) uses the colour `SHEER`: a red of 1 is never lit.
- **Bounced light.** SDFGI sees the world in coarse cells. A lit window filled a whole cell and the wall beside it glowed orange.
  The shader now lets windows count a quarter there (it knows that pass by its camera without perspective).

## Names on the boards

All invented. No real brand. Kerala's are in Malayalam, English or both, Tamil Nadu's in Tamil. Each name has
its trade, and the trade decides what is on the shelves and what stands outside. To change them: edit
`tamil_sign_words.gd`, run `tools/make_tamil_sign_atlas.gd` in a window, import.

## Walls along the line

Beside the real line in a town one compound wall follows another for hundreds of metres, and roofs and bananas show over them.

- `game/trackside_details.gd` draws walls 12 to 13.6 m from the line by its own rule. `village_scenery`, `line_life`, `pway_scenery` and
  `verge_growth` repeat that rule to paint those walls and to put people, pillars and creepers on them, so the rule stays as it is.
- `game/railway_walls.gd` fills what the rule leaves open, only where the real houses are mapped: runs without a wall, long gaps, and places where
  a street takes the 12 m line. There the wall stands between the street and the line, 4.35 m or more from the middle of the nearest track.
- A wall needs a house within 40 m behind it, on its own side of the line, and another within 80 m: one hut in a field has no wall. This
  goes for the old rule's walls too, where houses are mapped. The way from the wall to the house may cross no track, so no wall stands
  between two lines. The tracks are asked of the running game, because its loops and yard roads are in no map file.
  `tests/test_railway_walls.gd` holds walls and fences beside a station of every line against them: 3.5 m from the middle of any track, on
  no platform, between no two tracks. A run is at least three panels (18 m) long; at a tile's edge it may be
  shorter, because the next tile may carry it on.
- In Tamil Nadu outside the towns (fewer than nine houses within 60 m) 85 % of them are a fence instead: three wires on posts.
- One owner builds one wall: the make changes only at a plot's border, 24 to 60 m apart. Grey cement plaster, white or painted, rubble,
  laterite; 1.55 to 2.15 m high. Mud is splashed up its foot, moss grows there, and black streaks run from under the coping
  (`scenery_architecture.gdshader`, building slots from 100 on). On longer plastered ones an advert is painted (`game/village_signs.gd`,
  twelve invented ones; Tamil words in Tamil Nadu), more often in towns.
- No wall crosses a road, lane or path, none stands within 20 m of a level crossing or 25 m of a station's ground, on water or on paddy.
  A tile beside each station of the map (27 December 2026, the whole-map day): 8,978 panels in 198 tiles, none on the railway's ground
  (`TRAIN_GAME_WALLS=all`, four and a half minutes; the ordinary test takes one tile a line). The old rule's pieces of two panels are left out where houses are mapped.
- No wall hides a signal: the ground under it is at most 1.2 m over the rails, so its top stays under 3.6 m; the driver's eye is at 3.9 m. In those
  24 tiles every top is under 2.5 m.
- `c.root` meta `railway_walls` holds every panel for whoever dresses the walls. Trees and yards keep off them through the tile's occupancy.

## What it costs

Measured on 27 December 2026 at 2560 x 1440 with the game's anti-aliasing, new houses against the old ones on the same data, one run
each. Milliseconds, new / old:

| noon | GPU standing | GPU driving at 25 m/s | draws |
|---|---|---|---|
| Kollam stretch, `xz:35848,118367` | 7.76 / 7.89 | 8.81 / 8.87 | 4,033 / 5,115 |
| densest Ernakulam tile, `xz:-1792,-4352` | 6.12 / 6.20 | 7.27 / 7.40 | 2,564 / 3,086 |
| Ernakulam Junction, `xz:-256,256` | 6.91 / 7.06 | 7.14 / 7.36 | 2,975 / 3,563 |

At 19:30, with the merged map data (28 December 2026). New: mean of two runs that agree within 0.2 ms. Old: one run.

| 19:30 | GPU standing | GPU driving at 25 m/s | draws | house lamps drawn |
|---|---|---|---|---|
| Kollam stretch | 6.26 / 6.33 | 6.41 / 6.49 | 4,100 / 4,990 | 189 / 52 |
| densest Ernakulam tile | 5.51 / 5.72 | 5.70 / 5.93 | 3,082 / 3,836 | 224 / 55 |
| Ernakulam Junction | 5.69 / 5.85 | 5.62 / 5.84 | 3,218 / 3,889 | 224 / 36 |

224 is the most lamps the game draws. The walls, fences, lamp glow and back bulbs are in the new side only; far houses, trees and ground
are the same on both. Two more old runs do not count: another program was loading the processor (render thread 12 to 19 ms instead of 3).
In one place of the second it was quiet: Ernakulam Junction, 5.82 standing, 5.77 driving. The walls alone were not timed.

A tile builds 23 to 43 % faster than with the old houses (first runs in turn, headless; 908 houses in 1.6 s against 2.5 s).
Triangles, architecture and detail together: about a quarter fewer.

## Looking at them

    <godot> --path . --resolution 1600x900 --script res://tools/house_catalogue.gd -- --kinds=tiled,shops --time=19:30

It stands each family in a row in the game's own light and prints the time and triangles a house takes. For places,
use `tools/look.gd`. Rules are in `tests/test_house_styles.gd`.
