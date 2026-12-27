# The ground round a station and what stands on it (agent forecourt, 10 Dec 2026)

The verge growth, the village items and the planting all keep out of station sites
(`coastal_station_sites.gd`, the 136 precincts of `station_precinct_plan.gd`), so the land
round a station building and behind its platforms was left as bare lawn: what a passenger
looks at while the train stands. This dresses it.

Code: `game/station_forecourt.gd` (placement, the ground skin's mesh, drawing),
`game/shaders/station_forecourt_ground.gdshader` (the skin), models from
`tools/blender/scenery_forecourt.py` (`assets/models/scenery/forecourt_*.glb`). Test:
`tests/test_station_forecourt.gd`. Hooks (shared files, one line each):
`game/kerala_scenery.gd` `dress()` calls `station_forecourt.gd add(c)` on each detailed
scenery tile, and the nine model kinds are in `Kerala.ASSETS` (preloaded on the main thread
before the builders start: docs/thread-audit.md). `geographic_scenery_chunk.gd` is not
touched.

**Off switch:** `TRAIN_GAME_NO_FORECOURT=1` (nothing of this is built).
`TRAIN_GAME_FORECOURT_DEBUG=1` prints per tile what was placed and why a spot was refused.

## The ground

Not the ground shader: a thin skin (2 m lattice, draped on the tile's rendered ground with
`geographic_road_support.gd surface_height`, 3 cm up and drawn 0.12 % of the distance nearer
the eye so it never fights the terrain) with its own shader. The ground shader has no
per-station data, and giving it some needs a global uniform (`project.godot`, not ours) or a
new vertex attribute in the terrain builder (`geographic_scenery_chunk.gd`). The skin costs
two triangles a cell and one draw a tile.

Per vertex the skin carries weights (tar, packed earth, weeds, concrete) and how much of it
covers the ground; the shader breaks every edge up with noise, so it ends raggedly in the
lawn and runs straight up to walls, kerbs, platforms and houses.

- **Tar** on the approach from the entrance to the road (a lane 8-11 m wide, ragged), and a
  strip along the road edge before the compound at town and major stations: faded grey,
  repair patches, potholes showing earth and gravel, crumbling edges.
- **Packed red earth and gravel** where vehicles stand (the ends of the site, the road
  edge): laterite browned and trodden, stones, darker wheel lanes, oil stains.
- **Concrete apron** before a halt's building.
- **Weeds and rank grass** along the outer edges of the station's ground, in drifts at the
  ends towards the tracks, and in a band **behind the platforms** (both sides, where the
  verge's own growth does not reach: it keeps 6 m off the sites and stops 9.5 m out): a
  trodden red-earth path by the platform wall, then weeds to 6-13 m. The weeds are the
  verge's own clumps (`verge_growth.gd mesh()`, its atlas, sizes, fields and hash), in this
  module's own MultiMeshes (40 m cells, to 115 m, no shadows).
- **Rain:** the skin darkens and turns glossy, water stands in the potholes, the wheel lanes
  and the low corners (the land's own water map, `land_wet.gdshaderinc`), with rings in the
  rain and the lamps reflected at night.

Where: round each site (the building and the precinct are left to `station_precinct_view.gd`)
a region 14 / 22 / 30 m beyond the building's or the precinct's ends (halt / town / major)
and 14 / 16 / 22 m before the entrance side, but never beyond the first mapped road or house
before it (`zone_limit`: the station's ground ends at the road); not on tracks or platforms
(`vegetation_clearance`), buildings, the paved precinct or a stand-in's apron, access roads,
houses and roads (the tile's occupancy) or water.

## The things

| Model | What | Where |
|---|---|---|
| `forecourt_auto_stand` | the prepaid auto stand: the AUTO STAND board (Malayalam and English, the village sign atlas, lit at night) on GI posts, painted kerb stones, the drivers' bench under a small blue tin roof | facing the road, 3-6 `auto_rickshaw` side by side before it (town and major) |
| `forecourt_bike_shed` | a 10 x 4.6 m two-wheeler shed: GI posts, rusty corrugated roof, back sheet, 11 + 6 scooters and motorcycles parked close, a helmet, the attendant's table and red chair, a pay-and-park board | at an end of the site, long side along the line (one; two at a major station); casts shadows |
| `forecourt_bikes_loose` | five two-wheelers in a ragged row | before the entrance side or at an end |
| `hatchback` (taxis) | 2-3 | the other side of the gate (major stations, one town in two) |
| `forecourt_tea_stall` | plank and tin stall, glass jars, a tea boiler, shelves of packets, banana bunches, snack strips, a striped tarpaulin awning on bamboo, a bench, a drum and a bin; its name board from the village sign atlas, lit at night, and its inside lit (a window at night) | 1-2 at a town station, 2-3 at a major one, facing the way in (may stand across the road) |
| `forecourt_cart_stall` | push cart: two cycle wheels, glass case of fried snacks, stove, striped umbrella, lit case | one stall in three; the halts' stall one time in two |
| `forecourt_banner` | flex banner on a bamboo frame, plain colour blocks (no text, no faces) | by the gate, facing the station |
| `forecourt_parcels` | flat steel hand cart with gunny parcels and cartons, more stacked beside, a crate, a sack truck | by the building's end on the entrance side (may stand in the precinct, never in the building) |
| `forecourt_tree_platform` + `rain_tree` | laterite and plastered ring platform with a red-oxide band, a little shrine stone and lamp | at an end of the road edge (major stations, one town in three); the tree casts shadows |
| `forecourt_water_tank` | the quarters' cement tank on four legs | beyond the site (major stations); casts shadows |

Halts get almost nothing: one or two motorcycles by the building, a stall or a push cart
facing the way in, a banner one time in two.

### Placement rules (tests/test_station_forecourt.gd)

- Every spot is a function of the site (absolute map metres from `geo.station_sites`) and a
  hash of its id: streaming, rebuilds and origin shifts never move anything.
- A thing tries its spots in order (rows before the entrance side, then the end ground
  between the road side and the platforms, the preferred end first). The first spot whose
  centre lies in another tile ends the search, so a thing is placed by one tile or none.
- A footprint lies wholly in its tile, on ground falling at most 0.6 m, clear of tracks and
  platforms (`vegetation_clearance.clear_polygon`, 0.8 m), the station's buildings (all
  sites), the paved precinct and access roads (except the parcels, which may stand in the
  precinct), roads and houses (the tile's occupancy, 0.3 m) and water; then it goes into the
  occupancy, so the planting, village things and the weeds keep off it.
- Vehicles, sheds and bikes stay on the station's side of the first road; stalls and
  banners may stand across it.

## Threads (docs/thread-audit.md)

Runs on the tile builders. Reads only shared read-only data (`geo.station_sites`,
`vegetation_clearance`, segments, the library's preloaded meshes and the village sign
material) and the tile's own occupancy. The skin's `ShaderMaterial` is a static made when the
script loads (preloaded by `kerala_scenery.gd`, on the main thread); the weed mesh is
`verge_growth.gd mesh()`, made by its own `prepare()` before the builders. Every model kind is
in `Kerala.ASSETS`; a kind not in the library's tables is skipped, never loaded from a builder.

## Cost

Models: 216-1,632 triangles each, the bike shed 5,580 (17 two-wheelers). Drawn as MultiMesh
batches in 128 m cells per kind, ranges 170-300 m (the tank 800 m); only the shed, the tank
and the rain tree cast shadows (the autos and taxis here do not, unlike the precinct's). The
skin is one mesh a tile (two triangles per 2 m cell, a few thousand cells), no shadows, to
450 m; boards and the lit stall insides one or two merged meshes to 260 m; weeds 40 m cells
to 115 m.

Measured with `tools/look.gd --gpu --aa` (through `.local/night/forecourt/flook.gd`, which
adds views in a site's own frame) at 1600 x 900, `TRAIN_GAME_NO_FORECOURT=1` off against on,
two alternated pairs, 10 Dec ~08:10 (`.local/night/forecourt/gpu_on|gpu_off`). Views: `cab`
120 m before the station's middle; `plat+` / `plat-` standing on the platform 6 m past each
end of the building, 2.9 m over the ground, looking out across the end ground.

| Place | View | Draws off / on | Primitives off / on | Added |
|---|---|---|---|---|
| EZP | cab | 3517 / 3558 | 12,310,223 / 12,458,303 | +148 k, +41 |
| EZP | plat+ | 1585 / 1616 | 6,893,912 / 7,003,026 | +109 k, +31 |
| EZP | plat- | 2448 / 2496 | 9,253,239 / 9,428,515 | +175 k, +48 |
| CNGR | cab | 3188 / 3208 | 6,201,993 / 6,229,513 | +28 k, +20 |
| CNGR | plat+ | 1309 / 1318 | 4,888,182 / 4,910,474 | +22 k, +9 |
| CNGR | plat- | 1314 / 1327 | 5,191,661 / 5,206,233 | +15 k, +13 |
| TVC | cab | 2459 / 2461 | 7,331,264 / 7,334,202 | +3 k, +2 |
| TVC | plat+ | 1139 / 1132 | 6,859,748 / 6,798,782 | -61 k, -7 |
| TVC | plat- | 954 / 951 | 5,728,604 / 5,757,356 | +29 k, -3 |

At most +0.18 M primitives and +48 draw calls (budget +0.4 M, +60). GPU ms were noisy (three
agents rendering); the quietest pairs read EZP plat+ 4.78 / 4.56, CNGR plat- 3.49 / 3.50,
TVC plat- 3.51 / 3.51 ms off / on: nothing measurable. Fewer primitives at TVC: the planting
keeps off the new footprints. Tile build on the workers: 70-1,100 ms for a tile with a station
(`TRAIN_GAME_FORECOURT_DEBUG=1`), most of it the draped heights and clearance tests of the
skin; nothing on the main thread but adding the nodes.

## Rebuild

```
mkdir .local/scenery-agents/import.lock   # (the agents' lock)
"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/blender/scenery_forecourt.py
<godot> --headless --path . --import
<godot> --headless --path . --script res://tests/run_tests.gd -- --filter=station_forecourt
```

## Pictures

`.local/night/forecourt/` (private): `gpu_off/` and `final2/` are before/after pairs from the
same cameras; `final/` day, night (20:30) and cab views at EZP, CNGR, AROR and TVC;
`r6/rain-platform-*.png` heavy rain. `flook.gd` there is the capture wrapper.

## References

Judged against the user's own video frames (`.local/scenery-agents/reference/`, private) for
the stations' colours and the red earth and weeds at the lineside (frames 19, 20, 28, 31,
44, 67), and against what Kerala station forecourts generally hold (prepaid auto stands with
their boards, two-wheeler parking sheds, tea stalls facing the entrance, a big tree with a
platform round it, parcels on hand carts by the parcel office). No pictures were downloaded.

## What to playtest

- Stop at Chengannur, Ezhupunna, Aroor and Thiruvananthapuram Central and look out from the
  platform and from a passenger window beside the building's ends: red earth and gravel,
  weeds along the fences and behind the platforms instead of lawn; a two-wheeler shed, an
  auto stand with its board and autos, stalls facing the way in, banners, parcels on a hand
  cart by the building's end.
- Run in from the cab: the band behind the platforms is weedy, with no green lawn strip
  between the platform wall and the road.
- Heavy rain: the earth darkens, water stands in potholes and wheel lanes.
- Night: the stall and auto stand boards and the stalls' insides are lit.
- Nothing stands on a road, in the precinct's car park, in a building or on a platform; the
  same things are there when you come back.
- F10 with and without `TRAIN_GAME_NO_FORECOURT=1` at a station.

## Known limits

- Where a mapped road runs right along the entrance side (Chengannur), there is no ground
  before the entrance to dress: the things go to the ends of the building instead.
- At the large authored precincts (TVC, ERS) the precinct itself covers most of what is seen
  from the platform; this adds the ground and things beyond its ends and the weeds behind the
  far platforms within 45 m.
- The skin is not lit by the station's own lamps beyond what the shader's wet reflections
  give; the street lamps are station_lighting.gd's.
- Rain on the skin was not seen in a picture: `tools/look.gd` has no weather and the dev
  launcher's platform view looks along the platform. The rain branch compiles and runs (no
  shader errors in heavy-rain dev launches at Ezhupunna and Chengannur).
- The red earth inside a compound (beside the building, Ezhupunna) is a large even area; it
  could take a parked bike row or a hand pump in a later pass.
- Station classes come from the site (`halt`, `major`): most coast stations have a precinct and
  count as town stations.

## Where no train calls

At a station no train of the day calls at (`docs/platform-life.md`, "Stations with no trains") the
stand keeps its board and one auto; the taxis, the loose rows of two-wheelers and the tea shop's
regulars are left out. The shed, stalls and banners stand as they are.
