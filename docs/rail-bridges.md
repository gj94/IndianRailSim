# The bridges that carry the railway

Since 28 December 2026. The user: "Ensure that flyovers and bridges look like those in real life in India. Not those skinny things."
Before, 284 of 457 bridges were one 1.35 m plank on a wall pier, the others had one steel box for a girder.
251 lay in the ground, for the survey's 32 m grid runs over a stream's valley.

## The parts

- `game/geographic_bridge_styles.gd`: which bridge stands where, and its decks, piers and seats.
- `game/rail_bridge_mass.gd`: solid parts (blocks, lofts, sweeps, walls, pitching), all in the one kind `bridge_structure`.
- `game/shaders/bridge_structure.gdshader`: stone, painted steel and concrete in one material, so a bridge is one draw call.
  Streaks from every edge that drips, moss on ledges, laterite at the foot, the river's dark band, rain.
- `game/rail_bridge_works.gd` with `assets/open_trackside/works/rail_bridges.json`: where the piers stand, how they are turned,
  the room for the girders, the hollow below. `tools/build_rail_bridges.gd` writes it. Then run `tools/build_bridge_end_banks.gd`.
- `game/bridge_end_banks.gd` asks for the hollow first, so every way to the ground gives the same land.

## The rules

- **Deck.** One a running line. A concrete trough 4.84 m wide holds the ballast. Lines nearer than 6.6 m lie on one deck: no wall and no railing
  between them, their ballast goes across. Wider ones have a deck each, and nothing lies between (also not the ballast that joins two tracks on land).
  Tracks that come together on a bridge (less than 6.6 m apart at one place, more at another) share one deck up to 9 m (`meet` in the rows: 23 bridges), so no stub of railing stands between them.
- **Girders.** Two riveted plate girders 1.9 m apart, a depth of 1/11.3 of the span (18.3 m: 1.62 m; 24.4 m: 2.16 m; 30.5 m: 2.7 m).
  Three prestressed girders, 1/11.6. A box girder, 1/12. A slab to 15 m, 1/14. A Warren truss 8 m high.
- **Room.** Less deep only where water or a road leaves no room: 0.4 m over the water, 4.4 m over a road, 2.4 m over a path. Never below 0.8 m.
- **Piers.** At equal distances, on the same chainages for both lines (a new bridge beside an old one has its piers in line).
  Moved out of a road: the pier's middle keeps 1.3 m or more (2.5 m where there is room) from the edge of every road below, along its whole length;
  the tool writes the distance as `clear`, a test reads it. No room: no pier, the girders reach over. Turned to the stream when it runs askew, 35 degrees at most.
  Stone: 2 m thick at the top, one in sixteen, cutwaters, a string course, a bed block. Concrete: columns of 1.5 m or 1.9 m with a tie beam,
  portals, a hammerhead, or a wall 1.7 m thick; caps 1.15-1.6 m deep. In water the wider footing shows.
- **Ends.** A wall across the bank, a seat with a bed block under the girders, wing walls back into the bank, stone pitching before it where water runs below.
  Behind the walls lies earth in the land's own colour (finish .14 of the material), not stone.
  A road beside it makes it thinner; it never takes it away.
- **Hollow.** The land under the deck goes down to a bed 1.5-3.2 m under the girders, with slopes of 1 in 1.5 up to the abutments.
  Beside the deck it goes over into the land, at most 44 m out. It stops before a house, another road, a track without a bridge.
- **Stream.** Its water and flood margin lie on the ground, but under a bridge at most 0.3 m over the bed (`flood` in `rail_bridge_works.gd`):
  before, the margin stood as a green wedge against an abutment (4422976).
- **Road and stream in one opening.** The bed lies 0.8 m deeper than the lowest road there (roads down to 6.5 m under the rails), so the water stays below it.
  The road has ground of its own through the hollow, 0.5 m wider than it on each side (`roads` in the row's bed, `_ledge` in `rail_bridge_works.gd`).
  A short opening's walls go down farther, for its slopes meet before they are that deep. 17 bridges on the road heights of 28 December.
- **Box.** An opening shorter than 22 m for a road alone has upright walls from the road up.
- **Arch.** A bridge shorter than 15 m on the older line, with no road through it, is two or three arches of dressed stone of about 5 m,
  with a ring standing out and piers of 1.1 m. The newer line beside it has a slab on wall piers in line with them.
- **Over other tracks** (Podanur's flyover): no pier within 2.6 m of a track below, 5.9 m of room for its wires.
  The tracks below do not count as neighbours, so the footway and its railing run through. The flyover's long walls wear the same material.
- **Depots.** A depot's own roads beside the line lie on the ground and keep their bank; the road that leads there leaves the line on the bridge.
  A depot's road that crosses the river itself has its own bridge (`over` in the rows, with the water's level): Alappuzha, Kozhikode, Tirunelveli, Madurai.
- **No earth on a deck.** The strip of laterite beside the ballast (`track_view.gd`) stops at a bridge: before, it stuck out through the girders.
- **Roads the survey did not see.** A road without a level of its own lies on the land, and at a bridge the land was the railway's bank:
  it seemed to run at rail level. It goes through on the hollow's floor, 4.6 m under the rails, or 0.3 m over the water beside it (docs/road-shifts.md).
- **Paint.** Grey, dull grey or red oxide by bridge; the researched ones as they are. Stone and concrete: the photographs' grain on the brightness of the real thing.
- **None.** A bridge guessed from a stream that runs over the rails (a cutting) is left out: ten of them.

## What is sure and what is a guess

- Sure: the fourteen researched bridges (`docs/real-bridges.md`), the span lengths in use (12.2, 18.3, 24.4, 30.5 m), the girders' depths for them.
- A guess after the line's age: `MORE` in `geographic_bridge_styles.gd`. Old lines (Tirunelveli-Madurai-Dindigul 1875, Dindigul-Pollachi-Palakkad 1898-1932,
  Nilambur 1927): plate girders on stone. Nagercoil-Tirunelveli 1981, Guruvayur 1994, Podanur-Pollachi 2017 and every second line: prestressed concrete.
- A guess: which bridge is grey and which red.
- A guess: that the short old bridges are arches (common on these lines, not checked one by one).
- A guess: the bed's depth, and the stream's course below.

## To check

`tools/survey_rail_bridges.gd`, then `py tools/maps/rail_bridge_faults.py <file> --rows=assets/open_trackside/works/rail_bridges.json`.
Tests: `test_rail_bridges.gd`, `test_bridge_styles.gd`. `TRAIN_GAME_RAIL_BRIDGES=0` leaves the rows out.

## Counts

457 bridges. Before, and after the final roads of 28 December:

| Fault | Before | After |
|---|---|---|
| one plank, no type | 284 | 0 |
| deck lies in the ground | 251 | 2 |
| deck lies in the water | 51 | 9 |
| over 32 m without a pier | 70 | 7 (32-38 m over a road) |
| stream askew, piers square | 57 | 11 (arches) |
| no abutment at an end | 28 | 0 |
| road runs through the deck | 25 | 2 |
| no headroom for the road | 15 | 8 |

After a change of the roads run `build_rail_bridges.gd`, then `build_bridge_end_banks.gd`, again.
