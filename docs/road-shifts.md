# The course and level of the roads (28 December 2026)

The map gives a road as straight pieces between survey points. Drawn like that, lanes turned in sharp corners, streets met
each other in long wedges, roads bent on the level crossing itself, and flyovers bent over the tracks. Every road within
300 m of a line now has its own drawn line, worked out once by a tool. The map data (`data/routes`) is not changed.

## The rules for the course

- **Curves, not corners.** The roads are laid like thin rods held to the map's line by springs. A main road is a stiff rod and
  a lane a soft one. A road leaves the map's line by 6 m at most (main road) or 4 m (lane).
- **Level crossings.** The road is straight over the rails, at least 10 m past the outer ones and past both barriers, and turned as square to the
  track as the houses allow, by 26 degrees at most (wide roads 18).
- **Road overbridges.** Straight over all the tracks and 14 m past them. A bridge gets no tight bend. One half of a road
  with two carriageways stays where it is, beside the other. A bridge with roads joining over the tracks stays as mapped.
- **A bridge over the tracks that turns hard** (more than 12 degrees within 20 m, 40 m or less from the tracks) is one long curve over the tracks and 100 m on both sides of
  them (not one half of a dual road). It may leave the map's line by 7 m for that. A bridge that the map has not is
  curved from 8 degrees. Two bridges are left out by name (`DECK_LEFT`): a hairpin follows close behind them, and one long curve would close it up. The others run straight over the tracks.
- **Side streets** that met their road at less than 58 degrees turn in before they reach it. The corners between two roads are rounded. Where both are raised, the deck goes round the arc too, with footpath, barrier and edge beam, and the barriers of both roads stop at the arc (`road_corners.gd` `raised`).
- **Width.** Where a road goes on as a wider one it widens over 15 m.
- **Off the ballast and the posts.** A road's edge keeps 4.75 m from a track and 0.5 m from an overhead post, eased in over 30 m.
- **A street stops at a ramp.** Where it would join the ramp of a bridge more than 1.5 m up, or run into its wall, it ends 1 m
  before the wall, on the ground. Under what is more than 5 m up it goes through.
- **No lane over the tracks without a bridge or a gate.** Where the map has neither, the lane ends 12 m before the track with a round
  end. (Broad gauge lines have had no open crossings without a gate since 2019.) For tertiary and larger roads see "Wide roads across the rails". A lane that is on a bridge or between gates within 60 m crosses. Pieces of road shut in between tracks, less than 150 m in all, are left out.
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
- Where water lies within 15 m, the floor of a road under a railway bridge is at least 0.3 m over the water. It goes through if 2.5 m are left
  under the girders (`room` in `rail_bridges.json`), with a bar at the clear height and a low wall to the water. If less is left, nothing is dug and the
  road ends on both sides of the line, with the bridge that begins there. Before, these roads lay up to 4 m under the water.
  One goes through: (941, 2724), 2.9 m. It climbs back at 1 in 5, and its cutting goes on along the next road. Ended: 13 ways at 7 bridges: (531, 2276) 1.0 m, (107, 1875) and two lanes beside it 1.0 m,
  (1619, 8560) 2.3 m, (34902, 106727) and (34856, 106607) 0.7 m or less, (3223, -754) and (3310, -770) 0.9 m, (127363, 196564) and (179291, 67100) under 2 m.
  The same rule is in `road_surfaces.py` (`set_underpasses`) and `game/geographic_earthworks.gd` (`underpass_roads`).
- The game digs under the railway also for a road that a tile holds in several pieces. It left out 20 of them; the road data had counted on the cutting.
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

Part of the fall is lanes that are no longer drawn. High steps, over 2 m: 3 now, 5 at first. They are cliffs in the terrain itself: the wall of a cutting or of an underpass. `road_surfaces.py` lists them as "steps left".

The gate, `tools/verify-road-surfaces.mjs`, allows 75 steps, 3 of them over 2 m, and no bridge or ramp that ends more than 3 m up
within 60 m of a track. Farther from the line 15 ramps still end over 2 m up, the worst 10 m at (9676, -23305).

## Gates at railway bridges

Of the map's 584 level crossings 21 stood on the deck of a railway bridge, most of them on lanes beside a canal, and one ran
within a metre of an opening. They were there in R134 too. The map calls them level crossings only because no tag says that
the road passes below. `tools/maps/gates_at_bridges.py` settles each of them; no gate stands on a deck now.

| what | how many | when |
|---|---|---|
| the road runs below | 14 | the map has the bridge, the opening has room, and the road need not sink more than 7 m (8 m beside a stream) |
| the gate is moved | 7 | otherwise. It stands 8 m beyond the opening, on the side with fewer houses in the road's way |
| the gate is gone | 1 | the road ends at the track |

- A sunk road lies 4.6 m under the rails: 3.6 m of air and a shallow girder. That is a limited-height subway, and it has its
  height gauges. A main road (secondary and above) gets 4.4 m of air. **Both figures are our choice**, not from a source.
- It keeps 0.8 m from the abutments under every track, and 2.3 m from the middle of a stream.
- Other roads through the same opening (two) are sunk as deep, or the stream between them would stand over one of them.
- Ramps rise at 1 in 11. Streets that join the ramp are dug with it.
- The stream's bed under and beside the road is dug 0.6 m deeper than the road. It comes up to the land again at 1 in 30, or
  steeper (up to 1 in 8) before the next road over it, so that no bank of that road is dug away.
- Concrete walls hold the land beside the ramps, and a low parapet stands towards the stream (`game/subway_works.gd`).
- The bridge gets its piers, its girders and the hollow to fit: run `tools/build_rail_bridges.gd` and
  `tools/build_bridge_end_banks.gd` after the heights.

A road to a moved gate leaves its own line in one curve, goes straight over the tracks and comes back in another
(`road_course.py` `swing()`). Of several curves it takes the one with the fewest houses in its way and the widest turn.

The earth behind these walls, and behind the walls at bridge ends, is a sheet of the land's own ground (`game/backfill.gd`): the
same shader, tint and dryness as the land beside it. Its rim lies in the drawn ground and has that ground's slope, so no edge shows.

A house nearer than 1 m to the edge of the road that leads up to a gate is left out (`game/open_trackside.gd`, within 60 m of
the gate). That is at most 183 of the 5,996 houses there.

Where the railway is in a tunnel, or within 40 m of its mouth, a road goes over it and is not ended at the track.

Everything is in `assets/models/scenery/crossing-works.json`. The gates in `data/terrain/level_crossings.json` are left as
they are. Boards, hut, lamps, paint and the traffic's stop go with the gate, because all of them read the drawn file.
The railway without its mapped loops keeps the gates of its own file.

## Wide roads across the rails

247 roads of the class tertiary and above crossed the track at rail level although the map has neither a bridge nor a gate
there. What becomes of each (`tools/maps/wide_roads.py`; first match wins; way numbers in `tools/maps/wide_roads.json`):

| the road | roads | what is built |
|---|---:|---|
| a piece of a crossing that has its gate, 25 m at most from it | 15 | nothing: it is right |
| the map has a level crossing within 20 m | 70 | a gate where one can stand (below), otherwise the road ends |
| land 4 m or more over the rails, beside a mapped bridge (12 m) | 5 | a bridge: the other carriageway |
| already 5 m or more over the rails: it goes on from a bridge of the map that is too short for our tracks | 21 | nothing: it stays up |
| a bridge or a gate within 100 m | 28 | the old road: it ends on both sides of the line |
| our railway has a bridge there | 38 | nothing: it runs below |
| the rails lie 3 m or more over the land and have no bridge | 4 | the road ends at the bank |
| land 4 m or more over the rails | 10 | a bridge from bank to bank |
| trunk or primary road, or one of two carriageways | 9 | a bridge with ramps |
| at a station, or over three tracks or more | 19 | a bridge with ramps |
| nothing in the map speaks for a crossing | 28 | it ends on both sides |

**Bridges** (`tools/maps/decks_over.py`, `assets/models/scenery/road-decks.json`). The road is cut 12 m beyond the outer tracks, in a
cutting where the bank begins, and the piece between is called a bridge. All else follows
as for a mapped bridge: height, ramps, piers, barriers (docs/road-bridges.md), and the overhead posts step aside. A bridge is built only
where

- no house (over 20 m2) stands in the strip of its ramps,
- the ramp is down before the next wide road, at 1 in 12 or gentler,
- the deck is not more than 12 m over the land,
- its piers have room beside the tracks: 48 m at most without one.

A road whose gate in the map cannot stand because our land there is a cutting is tried as a bridge too.
That leaves 11 roads with a bridge. 35 end instead: 12 for want of room, 12 for houses, 8 because they run along the tracks, 3 because the rails
lie too high. 1 stays as it was (it is over the rails already), and 5 lie over a tunnel and stay.

**At a gate** the ramp from the deck down to the road follows the road, also where it turns off right behind the barrier
(`level_crossing_view.gd` `ramp_at`); the plants of the verge keep off it (`verge_growth.gd` `_gate_roads`), and a railway bridge
beside the gate has no wing wall in it.

**Gates of the map** (`tools/maps/added_gates.py`, list and reasons in `added_gates.json`). The raw map marks 1,200 level
crossings on our tracks; 516 of the 569 gates we had stand within 15 m of one. A new gate must be clear of platforms and
points (it may move up to 30 m along the line for that), not on a bridge, and its road must reach the rails at 1 in 15 or
gentler. 26 stand. 176 places are left out: 85 with only a footpath or no road, 56 between a
station's platforms, 13 in a cutting, 7 where the road meets none of our tracks, 6 where a road bridge has taken the gate's place,
5 where the rails lie too high or too low, 2 on a railway bridge, 1 on points, 1 where the road runs beside the rails.

## Water beside the railway

The land beside the railway is flattened for the track, often below the level of the lake next to it. A wall held the water
back there: 2,644 m at 146 places by the railway's bridges.

- **The bank comes up to the water** within 10 m of it, also beside the track, where the track lies at least 0.5 m higher
  (`geographic_scenery_chunk.gd` `_ground`). The bed of the track is not touched. Now 186 m at 11 places by bridges are left, and 910 m at 39
  other places within 30 m of a track. At nearly all of them (1,074 of 1,096 m) the track itself lies less than 0.7 m over the water.
- **One lake has one level** (`tools/maps/water_levels.py`, `game/water_levels.gd`). The map draws a lake in pieces, and each had its own level.
  Pieces that touch get the lowest level where they have one name or differ by 2 m at most: 251 of 8,501. The bridges over them follow.
  The heights of the roads are made after the levels: export the scenery context again first.
- **The rivers of the line into Chennai lie level beside the railway** (`tools/maps/river_levels.py`, `river_levels-chennai.json`). A river
  mapped as one area has a level in each 512 m tile, the lowest ground there, and beside the Kaveri's bridge two tiles differed by 3 m: a
  wall of earth across the water. Within two tiles of a track a tile now lies at most 9 cm over the next one, only ever lowered, on 11 rivers.
  The piers of 14 bridge rows go down with it (`rail_bridge_works.gd`). The older lines' rivers are as they were: the Bharathappuzha has
  steps of up to 7 m, 140 to 450 m from the track.
- **No wall between two pieces of one lake.** 102 places had one. 37 are left: ponds more than 2 m apart in height.

**Traffic on roads by water** drives on the drawn ground (`road_traffic_lanes.gd`). It followed the terrain data, which knows no banks: in a
quarter of the tiles, vehicles hung up to 5 m over the road or the water at 187 places. Now at none. A lane ends where the drawn road ends.

A house's base goes down to the ground as it is drawn (`geographic_foundations.gd` `let_down`). Before, 2,197 of the 182,134 houses within
90 m of a line had a base partly in the air, 54 of them beside the road to a gate.

## Where it is

| file | what |
|---|---|
| `assets/models/scenery/road-shifts.json` | the drawn lines and the rounded corners, packed for each tile (form: `game/road_shifts.gd`) |
| `game/road_shifts.gd` | puts them in; `geographic_data.gd` `tile()` passes every tile through it. Surface, junctions, traffic, crossings, houses and planting all read their roads there |
| `game/road_corners.gd` | draws the rounded corners and says how wide a road is towards its ends |
| `tools/maps/road_course.py` | makes the file; its first step, off the posts and the ballast, is `road_shifts.py` |
| `tools/maps/shifted_roads.py` | the same reading for the map tools |
| `assets/models/scenery/level-crossings.json` | the gates of `data/terrain/level_crossings.json`, turned with their roads |
| `assets/models/scenery/road-decks.json` | the bridges the map has not; `game/road_shifts.gd` and `shifted_roads.py` cut the roads there |
| `assets/models/scenery/crossing-works.json` | the gates that stood on railway bridges, and how deep the sunk roads lie |

To compare: `TRAIN_GAME_NO_ROAD_SHIFTS=1` draws the map's own lines, `TRAIN_GAME_ROAD_SURFACES=<folder>` takes other height
files, `TRAIN_GAME_LEVEL_CROSSINGS=res://data/terrain/level_crossings.json` the gates as they stood.

## Making it again

When the tracks, the posts, the houses or the map's roads change (about 15 minutes in all):

1. `tools/export_scenery_context.gd` (tracks and posts; it does not read the moved roads, so the two never chase each other)
2. `tools/maps/gates_at_bridges.py`, then `tools/maps/road_course.py`. When the map's roads change, before that: `wide_roads.py <logs of step 6>`,
   `added_gates.py --wide`, `decks_over.py`; and after step 6 step 1 again, since posts step aside for new bridges
3. `tools/maps/road_surfaces.py --cuts=.local/cuts.json`, and with `--extension --cuts=.local/cuts-extension.json`: which streets end at a ramp
4. `tools/maps/road_course.py --cuts .local/cuts.json .local/cuts-extension.json` (seconds: it reads what step 2 kept)
5. `tools/maps/build_level_crossings.gd -- --fit-only --course=.local/road-course-report.json`: gates, banks and cuttings;
   then `tools/maps/gates_at_bridges.py --cuts`: how deep the sunk roads lie
6. `tools/maps/road_surfaces.py`, and once more with `--extension`; then `node tools/verify-road-surfaces.mjs`. If step 5 run once more
   changes `level-crossings.json` (it drops gates under a new overbridge), do this step again
7. `tools/maps/survey_roads.py --file=assets/models/scenery/road-shifts.json --report=.local/road-course-report.json` counts what is left

`tests/test_road_shifts.gd` holds the file against the map. The Python rules have their tests in `tools/maps/test_road_shifts.py`
and `test_road_surfaces.py`.

The 8 m land-cover mask in the tiles still says "road" in the old place. It only keeps planting off, so a strip some 3 m wide may stay bare.
