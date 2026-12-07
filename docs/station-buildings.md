# Kerala station buildings (night graphics pass, 4 December 2026)

The survey found Ernakulam as white boxes, Thrissur as a godown and Ezhupunna as a
portakabin. Every station building is now drawn by `game/kerala_station_building.gd`
in the Southern Railway Kerala idiom, as one mesh surface per station chunk with its
own shader (`game/shaders/kerala_station_building.gdshader`).

## What a building is
- Lime-plastered walls, cream or ochre (by station), with monsoon streaks; a maroon
  plinth up to platform level and a maroon dado band; white cornice and corner pilasters.
- Mangalore-tile hipped roofs (Poly Haven `roof_tiles`, already in the register),
  ridge and hip tiles, teak fascia boards and a dark soffit so the eaves read from below.
- Arched windows in white surrounds with glazing bars; timber doors to the platform;
  glazed, lit entrance doors. Windows light up after dusk (`train_night_glow`).
- An entrance porch with a Kerala gable (the "mukhappu": teak boarding, barge boards,
  finial, the station clock) on columns, steps down to the forecourt, and the big yellow
  board with the station name in Malayalam/local script, Hindi and English
  (`station_nameboard.gd` lines and font).

## Types
| Type | Stations | Envelope (along x across) |
| --- | --- | --- |
| halt | through halts | 12-18 x 11.2 m, single storey, platform veranda |
| roadside | other stations | 26-46 x 15.6 m, single storey, platform veranda |
| large | major stations, ERS east | 64-118 x 21.5 m, two-storey centre, tiled wings, 14 m porch |
| heritage | Thiruvananthapuram Central | 90-170 x 20 m, coursed granite, two storeys, arcade, clock tower, parapets |

Nagercoil Jn (Tamil Nadu), Viranialur's open shelters and the ERS depot workshop keep
their imported models (`KEEP_MODEL`). The other imported assemblies under
`assets/models/ported/station_*` stay in the repository; they are neither loaded nor
mounted (`authored_station.instanced()`), and their provenance still gives the
surveyed site where the building's back stands.

## Sites
`station_precinct_plan.gd` sizes each site from the building envelope
(`envelope()`), keeping the back on the outer platform's rear edge, so the forecourt
follows the new front. Stations without a surveyed assembly (the Kozhikode and
Kottayam lines) now also stand on the rear edge of the outer left platform, with a
paved apron in front (10 m; 4 m at a halt): an auto rank by a coconut palm, parked
two-wheelers and a tea shop with its regulars. Forecourts of the surveyed stations get
a prepaid auto rank, cars, a tea shop with two regulars and coconut palms in the
planting pockets. Palms rather than rain or mango trees: a palm is 10 600 triangles,
a broadleaf tree 63 000, and forecourts sit close to the cab.

The building platform side is the way in: when a building stands on the rear edge of
a fenced platform, `station_platform_boundary.building_entrance()` returns a
`through` entrance (platform, glazed doors in the middle of the back wall, booking
hall, porch) and no steps are drawn; the wall is open along the building.

## Platform extras
- Footbridges carry a pitched sheet roof on posts (`station_furniture.footbridge_roof`).
- Coach position indicators show their position number in amber seven-segment digits.
- Luggage is muted and shaped: upright cases with wheels and a telescopic handle,
  holdalls with a strap, a zip band on each.

## Cost
One extra draw surface per station chunk (plus its shadow pass), a few thousand
triangles for a roadside station, about 20 000 for a large one, in place of imported
models of 9 000 to 730 000 triangles with several materials each. Numbers from the
night pass are in `.local/night/buildings/NOTES.md`.

## Measuring
`TRAIN_GAME_IMPORTED_STATIONS=1` switches back to the imported models (and drops the
footbridge roofs) for back-to-back GPU comparisons with `tools/look.gd --gpu`.
