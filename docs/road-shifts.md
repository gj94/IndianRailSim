# The course and level of the roads (28 December 2026)

The map gives a road as straight pieces between survey points. Drawn like that, lanes turned in sharp corners, streets met
each other in long wedges, roads bent on the level crossing itself, and flyovers bent over the tracks. Every road within
300 m of a line now has its own drawn line, worked out once by a tool. The map data (`data/routes`) is not changed.

## The rules for the course

- **Curves, not corners.** The roads are laid like thin rods held to the map's line by springs. A main road is a stiff rod and
  a lane a soft one. A road leaves the map's line by 6 m at most (main road) or 4 m (lane).
- **Level crossings.** The road is straight over the rails and at least 10 m past the outer ones, and turned as square to the
  track as the houses allow, by 26 degrees at most (wide roads 18).
- **Road overbridges.** Straight over all the tracks and 14 m past them. A bridge gets no tight bend. One half of a road
  with two carriageways stays where it is, beside the other. A bridge with roads joining over the tracks stays as mapped.
- **Side streets** that met their road at less than 58 degrees turn in before they reach it. The corners between two roads are rounded.
- **Width.** Where a road goes on as a wider one it widens over 15 m.
- **Off the ballast and the posts.** A road's edge keeps 4.75 m from a track and 0.5 m from an overhead post, eased in over 30 m.
- **A street stops at a ramp.** Where it would join the ramp of a bridge more than 1.5 m up, or run into its wall, it ends 1 m
  before the wall, on the ground. Under what is more than 5 m up it goes through.
- **No lane over the tracks without a bridge or a gate.** Where the map has neither, the lane ends 12 m before the track with a round
  end. (Broad gauge lines have had no open crossings without a gate since 2019.) Not so for tertiary and larger roads: those are only
  counted. A lane that is on a bridge or between gates within 60 m crosses. Pieces of road shut in between tracks, less than 150 m in all, are left out.
- **Nothing is moved for a road.** Where the new line would meet a house, a platform, a post, a track or water, the road stays on
  the map's line there. `.local/road-course-report.json` counts the places and says why.

## The rules for the level (`tools/maps/road_surfaces.py`)

- Over the railway the road lies 9.6 m above the track's line: 7.4 m of room and a girder of 2.2 m. It is level over all the
  tracks and 12 m past them.
- Ramps rise 4 in 100 on main roads and 5 in 100 on others. Where the road meets another before it can be down, up to 8.3 in 100,
  and 11 in 100 where nothing else would bring it down.
- A road as big as the ramp's own road stays joined to it and rises to meet it. Smaller ones end at its wall.
- Crests and feet are rounded: over 44 m on big roads (radius about 1,100 m) and 24 m on others.
- **No steps.** From one point to the next a road climbs 11 in 100 at most. Beside a level crossing or under a railway bridge the raised road
  comes down to it; elsewhere the low one is ramped up. `node tools/verify-road-surfaces.mjs` fails above 88 steps:
  more than 0.3 m from one point to the next, and steeper than 13 in 100.
- A bridge has no dip between two things it crosses. The two halves of one road have one level.
- A foot bridge over the railway has no rows here: it is built on its own (`game/road_bridge_works.gd`).
- A deck that ends in the air over the tracks is left out. A road with no bridge in the map that ends between the tracks stays on the ground.
- At a level crossing the road is at the height of the rails, also beside a flyover.
- Under a railway bridge a road is on the ground, whatever stands near it.
- A road that falls steeply from the rails at a gate goes down on an earth bank, unless the bank would fill the opening of a railway bridge.
- Where the railway lies in a cutting, a road at a level crossing has a cutting of its own, at most 1 in 11
  (`cuts` in `level-crossings.json`, `game/crossing_banks.gd`).
- A lane that leaves the end of a bridge comes down before its own end, at up to 11 in 100.
- A bridge over the railway from which no road reaches the ground is left out with all its raised roads. So far one:
  the Uppidamood Bridge at (71700, 163020). The real one stands on a hill that the terrain does not have.
- A lane that would drop more than 2 m down the side of a cutting or into an underpass ends at the top and at the foot.
  Wide roads keep the drop.

## Counted (`tools/maps/survey_roads.py`; roads within 220 m of a line)

| | the map's lines | now |
|---|---|---|
| lanes: corners sharper than 25 degrees | 20,116 | 97 |
| wide roads: corners sharper than 12 degrees | 3,065 | 90 |
| zigzags | 1,264 | 8 |
| streets that join at less than 45 degrees | 1,257 | 474 |
| road on the ballast | 77.5 km | 19.6 km |
| level crossings under 45 degrees | 43 | 7 |
| level crossings with a bend of the road within 10 m | 241 | 170 |
| level crossings with no road through them | 3 | 3 |
| bends on a deck within 25 m of a track (mostly foot bridges) | 134 | 138 |
| bridge ends in the air near a line, over 3 m | 40 (any height) | 0 |
| steps in a road (over 0.3 m and 13 in 100) | 90 | 69 |

Part of the fall is lanes that are no longer drawn. The 7 high steps left, over 2 m, are cliffs in the terrain itself: the wall of a
cutting or of an underpass. `road_surfaces.py` lists them as "steps left".

The gate, `tools/verify-road-surfaces.mjs`, allows 88 steps, 7 of them over 2 m, and no bridge or ramp that ends more than 3 m up
within 60 m of a track. Farther from the line 15 ramps still end over 2 m up, the worst 10 m at (9676, -23305).

## Still to do: 193 wide roads across the rails

193 roads of the class tertiary and above cross the track at rail level where the map has neither a bridge nor a gate. Real ones
have one or the other. How to tell which, first match wins (a proposal, not tried yet):

1. The same road has a bridge or a gate within about 100 m: this is the old road. End it on both sides of the line.
2. The railway has a mapped bridge there, or the land on both sides lies 3 m or more under the rails: the road goes under. Make
   an underpass.
3. The land on both sides lies 4 m or more over the rails: a road bridge from bank to bank, without ramps.
4. Trunk and primary roads, and roads with two carriageways: a road bridge with ramps, if there are 120 m of free road on each
   side. Where houses or a junction leave less, an underpass.
5. Within a station's limits, with three tracks or more: a road bridge. A gate there would be closed most of the day.
6. All others, secondary and tertiary: a level crossing with gates.

Look at each of the first three kinds in the map before building: a missing tag is more likely than a road without a bridge.
The list comes from "wide roads cross with no bridge and no gate" in the output of `road_surfaces.py`. It holds about 60 more, which
pass over or under.

## Where it is

| file | what |
|---|---|
| `assets/models/scenery/road-shifts.json` | the drawn lines and the rounded corners, packed for each tile (form: `game/road_shifts.gd`) |
| `game/road_shifts.gd` | puts them in; `geographic_data.gd` `tile()` passes every tile through it. Surface, junctions, traffic, crossings, houses and planting all read their roads there |
| `game/road_corners.gd` | draws the rounded corners and says how wide a road is towards its ends |
| `tools/maps/road_course.py` | makes the file; its first step, off the posts and the ballast, is `road_shifts.py` |
| `tools/maps/shifted_roads.py` | the same reading for the map tools |
| `assets/models/scenery/level-crossings.json` | the gates of `data/terrain/level_crossings.json`, turned with their roads |

To compare: `TRAIN_GAME_NO_ROAD_SHIFTS=1` draws the map's own lines, `TRAIN_GAME_ROAD_SURFACES=<folder>` takes other height
files, `TRAIN_GAME_LEVEL_CROSSINGS=res://data/terrain/level_crossings.json` the gates as they stood.

## Making it again

When the tracks, the posts, the houses or the map's roads change (about 15 minutes in all):

1. `tools/export_scenery_context.gd` (tracks and posts; it does not read the moved roads, so the two never chase each other)
2. `tools/maps/road_course.py`
3. `tools/maps/road_surfaces.py --cuts=.local/cuts.json`, and with `--extension --cuts=.local/cuts-extension.json`: which streets end at a ramp
4. `tools/maps/road_course.py --cuts .local/cuts.json .local/cuts-extension.json` (seconds: it reads what step 2 kept)
5. `tools/maps/build_level_crossings.gd -- --fit-only --course=.local/road-course-report.json`: gates, banks and cuttings
6. `tools/maps/road_surfaces.py`, and once more with `--extension`; then `node tools/verify-road-surfaces.mjs`. If step 5 run once more
   changes `level-crossings.json` (it drops gates under a new overbridge), do this step again
7. `tools/maps/survey_roads.py --file=assets/models/scenery/road-shifts.json --report=.local/road-course-report.json` counts what is left

`tests/test_road_shifts.gd` holds the file against the map. The Python rules have their tests in `tools/maps/test_road_shifts.py`
and `test_road_surfaces.py`.

The 8 m land-cover mask in the tiles still says "road" in the old place. It only keeps planting off, so a strip some 3 m wide may stay bare.
