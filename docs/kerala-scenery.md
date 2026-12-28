# Kerala coastal scenery

## References and visual direction

Research checked 9 October 2026. This route follows the coastal lowlands from
Ernakulam through Alappuzha, Kollam and Thiruvananthapuram, then enters Tamil Nadu
on the approach to Nagercoil. A generic tropical forest, or Munnar's tea hills,
would not describe that journey.

| Reference | Detail carried into the scenery |
| --- | --- |
| [Kerala Tourism: Kumarakom's traditional homes](https://www.keralatourism.org/kumarakom/nalukettus-kumarakom.php) | Deep tiled eaves, timber veranda posts, shaded sitting ledges, courtyard wells and domestic compounds. The new house is a veranda house, not a claim to reconstruct a complete nalukettu courtyard plan. |
| [Kerala Tourism: modern houses](https://www.keralatourism.org/kumarakom/modern-houses-kumarakom.php) | Mix traditional tiled silhouettes with contemporary concrete homes, balconies and rooftop services. |
| [Kerala Tourism: Kuttanad](https://www.keralatourism.org/destination/kuttanad-alappuzha/59/) | Open cultivation divided by bunds, coconut planting and waterways. Fields should read as fields rather than scattered trees on the same lawn. |
| [Kerala Tourism: Munroe Island](https://www.keralatourism.org/video-gallery/munroe-island-kollam/1879//) | Small craft, fishing activity and planted canal banks. Used as a regional reference, not an assertion that the railway passes through those photographed locations. |
| [Kerala Tourism: Varkala topography](https://www.keralatourism.org/varkala/varkala-topography.php) | Laterite and local terrain variation. Retain the route's mapped elevation rather than inventing coastal cliffs beside the tracks. |
| [Kanniyakumari district: agriculture](https://kanniyakumari.nic.in/agri/) | Paddy, coconut and banana in the southern landscape; increase the banana mix approaching Nagercoil. |

Reference photographs informed shape and composition only. No downloaded
reference pixels or third-party models were added. The new geometry is original
project work; existing registered CC0 textures retain their provenance.

## Implementation

- Eleven new editable Blender masters and portable GLBs: veranda house, laterite
  cottage, balcony villa, tiled roadside shop, banana clump, country canoe,
  fishing skiff, courtyard well, net rack, green rice and ripe rice.
- Buildings include recessed openings, grills, chajjas, steps, hip and ridge
  tiles, gutters, porch columns, balcony railings and rooftop equipment.
  Candidate fitting tries both footprint axes and faces the closest mapped road.
  Entire measured bounds, including verandas, remain inside the mapped footprint;
  storey height is never stretched. Explicit industrial/tall/irregular envelopes
  still use the mapped reconstruction. A sparse shop mix is inferred only for
  otherwise unclassified low buildings beside a road.
- Dry compound walls and wells require clear land outside mapped buildings,
  roads, water, tracks and station sites. Long walls are rejected on steep ground.
- Boats require their complete rectangular hull envelope to fit inside a water
  polygon, including subtraction of islands/holes, plus obstacle clearance.
  A nearby dry bank must be close to the water level. Planting and net racks give
  these isolated working banks context; at most three boats are added per tile.
- Mapped agricultural land receives green, ripe, wet/seedling and harvested
  parcel treatments. Bund coordinates and crop stage use absolute route metres
  so tile streaming/rebasing cannot move them. Rice geometry appears close to the
  railway; palms and shrubs stay on bunds. These parcel boundaries and stages
  are artistic reconstruction, not cadastral or seasonal survey data.
- Precise water geometry overrides coarse dry land-cover samples. Mixed shoreline
  terrain cells refine from 8 m to 2 m locally, reducing angular bank clipping.
  A spatially indexed 10 m grading band connects the dry bank to the water datum;
  tile clipping edges and protected railway/station ground are excluded.
- New meshes/materials preload before worker threads. Plants use spatial
  MultiMeshes: rice fades at 145 m, banana at 300 m, small working-bank props at
  500 m. Existing distant tree impostors remain in use.

Native asset and route captures are kept under
[`art/scenery/kerala-variety`](../art/scenery/kerala-variety/). Whole-scene
primitive counts depend heavily on nearby detailed trains/station buildings and
camera direction. Nagercoil rice views measured about 16.9–24.1 million primitives
with different camera positions and crop coverage. This is not a frame-rate guarantee for the other PC; use F10
there to check the final build in the same passenger/exterior views.

## Rebuild and check

Use the machine paths in [pc-setup.md](pc-setup.md). Background Blender:

```powershell
& .local/blender/blender-5.2.1-windows-x64/blender.exe --background --python tools/blender/build_scenery.py -- --only=kerala_veranda,laterite_cottage,balcony_villa,coastal_shop,banana_clump,country_canoe,fishing_skiff,courtyard_well,fishing_net_rack,rice_green,rice_ripe
& .local/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --editor --import
& .local/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd
& .local/blender/blender-5.2.1-windows-x64/5.2/python/bin/python.exe tools/check_scenery_assets.py
```

`tools/capture_kerala_scenery.gd` renders the real main scene, pauses the simulation,
waits for streaming, visits requested stations and captures homes, nearby working
banks, rice fields when present, and the wider landscape. Run with
`-- --codes=KUMM,TUVR,NCJ --output=res://.local/kerala-check`.
`tools/inspect_scenery_assets.gd -- --only=banana_clump,kerala_veranda,coastal_shop`
is the isolated geometry/material check. Neither tool modifies a saved run.

## Playtest

1. Start the Kerala Coast route. Open **D**, select **KUMM / Kumbalam** in the
   station picker and choose **VISIT YARD**. Inspect water banks from the
   free camera, then try a passenger window: check the small boats, net racks,
   coconut planting, varied tiled homes and narrow clear rail corridor.
2. Visit **TUVR / Thuravur** for roadside shops, verandas and compounds. Look from
   both street and track sides; entrances should face nearby roads and neither
   walls nor plants should cross a mapped road or platform.
3. Visit **NCJ / Nagercoil Junction** and inspect the cultivated approaches north
   of the station. Check the green/gold/wet field patches, rice rows, open bunds
   and increased banana planting. Do not expect all mapped farmland at Thuravur
   to be beside the track: much of it is around a kilometre away.
4. Move away and return, and visit a distant station before returning again.
   The same buildings, plots and boats should reappear without shifting across
   tile boundaries. Use **F4** to hide the HUD and **F10** to compare rendering
   performance in passenger and exterior views on the target PC.

## Outer canopy (26 November 2026)

The full-mesh tree band still ends 220 m from the line (1,800 attempts per tile). In tests, more full-mesh trees cost too much: tripling them took Neyyattinkara from 22M to 111M primitives. Beyond the band, `_outer_canopy()` plants billboard impostors only (`SceneryLibrary.place_far`), out to about 1.3 km. It plants half of them in garden clumps, coconut-led with mango and rain trees (more mixed south of km 230). It plants none on paddy, water, sand or built land, and it now covers the landscape tiles too. From about 700 m to 1.8 km from the camera, `geographic_ground.gdshader` blends the ground toward the same mottled canopy colour as the distant hills. Measured (1600×900, this PC): Neyyattinkara landscape 22.0M primitives, 3,425 draws, 7.9 ms; Eraniel 24.3M, 3,098 draws, 9.3 ms.

## Places of worship and lineside life (27 November 2026)

- OSM maps about 152 temples, 100 churches/chapels and 32 mosques along the route. `game/geographic_landmarks.gd` replaces their plain extrusions with original models fitted inside the mapped footprint's oriented bounding rectangle, facing the nearest road: `kerala_temple` (laterite compound wall, gatehouse, brass flagstaff and lamp tower, namaskara mandapam, sanctum with a two-tier copper roof), `kerala_shrine` (small sanctum and porch, for the many 6–12 m temple footprints), `kerala_church` (tiled nave, stepped white facade, cross) and `kerala_mosque` (green dome, two minarets). The best-sized model wins, so a small temple is a shrine, not a shrunken compound. Footprints that would need more than 2.6× scale keep the extrusion.
- `game/geographic_life.gd` runs after planting in detailed tiles, with its own per-tile seed. It places up to two cattle herds (1–4 zebu, white/brown/grey, standing or grazing) 30–320 m from the line with attendant cattle egrets, up to three egret flocks in farmland 28–260 m out, occasional villagers at house fronts (2–4 at each place of worship), and a few goats by houses. Everything stands on dry, unoccupied ground (`Kerala.dry_clear`) at least 22 m from the formation.
- Models are built by `tools/blender/scenery_life.py` (through `build_scenery.py`). Cattle and goat bodies are single lofted meshes. Visibility: cattle 480 m, goats/egrets 260 m, villagers 350 m.
- Cost (this PC, uncapped): Neyyattinkara landscape 7.75 ms and 21.96M primitives, the same as without life; +6–11 draw calls.
- Check: `tools/capture_life.gd -- --km=41.77,165.24` frames the nearest cattle, egrets, goats, villagers and landmarks. Tests: `tests/test_lineside_life.gd`.

## Homestead infill and denser gardens (29 November 2026)

OSM maps only part of the lineside houses, so the corridor read as open lawn.
(Between Kollam and Kayamkulam the real houses and trees stand in their place: `docs/open-trackside-data.md`.)
(What the real houses, flats and shops look like since 27 December 2026: `docs/houses.md`.)

`game/kerala_homesteads.gd` adds reconstructed homesteads (tagged
`source=reconstructed_infill`; artistic, not surveyed):

- Along every lane, track and road within the 220 m corridor, plots sit on a 27 m
  lattice in absolute route metres, both sides, about 78% built, 3.5–9 m setback,
  turned to face the lane. Off-lane homesteads fill an absolute 40 m lattice
  (about half the cells), facing the nearest lane when one is close.
- They are ordinary synthetic building features: the same foundations, fitted
  Kerala house models, impostors and night windows as mapped buildings. A footprint
  must lie wholly in its tile, off farmland/water/beach/platform classes, 30 m+ from
  the railway, clear of stations, mapped rails, roads, other buildings and the
  vegetation clearance, on ground with under 1.6 m of fall.
- `gardens()` puts 3–6 coconut, banana, young palm or mango plants round every
  detailed low house near the line.
- Tree planting runs 3,200 attempts per tile (was 1,800); the extra 1,400 plant only
  beyond 75 m from the line. Trees switch to billboards at 95 m (was 175 m;
  broadleaf 75 m, was 115 m). Outer billboard canopy 2,400 attempts per detailed
  tile (was 1,100) and 1,900 per landscape tile (was 900).

Measured at 1600×900 on this PC (GPU ms, median, TAA): KUMM 700 m 12.3 → 10.9,
KUMM 1,600 m 13.9 → 8.8, TUVR 700 m 8.4 → 11.0 (infill houses), TUVR 1,600 m
10.2 → 7.9. Extra full-mesh palms beside the line were tried and dropped
(+6.7 ms at TUVR). Broadleaf trees are about 63k triangles, palms 10k.
Tests: `tests/test_kerala_homesteads.gd`.

## Ground and undergrowth (29 November 2026)

`geographic_ground.gdshader`: bare ground is grey-beige coastal sand (the laterite
texture's luminance, so its grain stays without red blotches); red laterite only in
broad patches and on cut faces. Garden-floor clumps of dark leaf litter, and canopy
shade mottling from 110 m (past the sun-shadow range, where the ground was evenly
lit lawn) until the far canopy blend at 700 m. Values are scaled to the ground's
real albedo (~0.1); brighter "dark" litter washed the land beige in early tries.
Undergrowth: 4,200 attempts (was 2,200), the extra ones only 12–65 m from the line.
Cost: ~+0.3 ms GPU at 1600×900 (same four views as above).

## Lineside furniture (29 November 2026)

`game/lineside_furniture_view.gd`, streamed as `lineside` jobs beside signals and
speed boards: a white concrete kilometre post (route km, black numbers both faces)
at each whole kilometre beside the outermost running line (265 on the route;
none on bridges or within 25 m of a station site), and a grey relay/location
cabinet on a plinth 3 m in rear of each signal (931 items in all). Both use the
speed-board clearance search (3.05 m envelope, vegetation clearance), so they never
stand in the track, on platforms or on decks. OHE masts carry white "km/n" number
plates (n = mast row within the kilometre), turned towards oncoming trains
(`geographic_railway_chunk._mast_numbers`). Labels end at 140–260 m.
Tests: `tests/test_lineside_furniture.gd`.

## Lane life: compound walls, poles, two-wheelers (29 November 2026)

`game/kerala_roadside.gd` (after `Kerala.dress`, detailed corridor tiles):
concrete electricity poles every 36 m (absolute lattice) on one side of every lane,
on the shoulder 1.05 m beyond the carriageway edge, with three sagging lines between
consecutive poles; front compound walls (1.05 m, whitewash/laterite/concrete) just
inside each low house's plot along its lane, split by a 3.2 m gate between two
pillars; a motorcycle behind about one gate in four. Walls need dry, flat, clear
ground and keep 1.2 m from the house. Ten tiles around ERS at start: 462 wall runs,
376 poles, 14 motorcycles. Cost +0.2–0.8 ms GPU at 1600×900.

## Station life: waiting crowd, luggage, bench sitters (29 November 2026)

`game/platform_crowd_plan.gd` plans each platform surface once (island platforms
are deduplicated): 12 groups (26 at major stations, +6 on platforms 6 m wide) of
1–4 people, mostly under the shelter, standing between the yellow line and 0.35 m
short of the centre-line columns (rear band too on platforms ≥4.4 m), facing the
track with some turned to each other; about half the groups have one or two bags;
seated passengers on the open-platform benches. The renderer and the walker's
`platform_navigation.gd` read the same plan, so the people you see are the people
you cannot walk through (previously navigation blocked different, random spots).
Route total over 600 people; GPU cost unchanged within noise.
Tests: `tests/test_platform_crowd.gd`.
Since 9 December 2026 these people are the MPFB figures of [people.md](people.md), drawn by
`game/platform_crowd_view.gd` at three levels of detail with idle movement and different
ways of standing; the plan and its places are unchanged.
