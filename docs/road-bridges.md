# Road bridges, flyovers and footbridges

How the bridges that carry a road or a path over the railway are made (28 December 2026).

## What was wrong

- A deck was only as wide as its asphalt, and 0.4 to 1.15 m deep. From the cab it was a dark ribbon.
- Every pier was one box, square to the road. A pier that had no room was left out, so a deck could hang over 80 m.
- The concrete was nearly black.

## How it works now

`tools/maps/road_bridges.py` looks at every raised road as a whole and writes
`assets/open_trackside/works/road_bridges.json`: how wide each side is, what is deck and what is ramp, how deep the
girders are, and where every pier and abutment stands. `game/road_bridge_works.gd` draws it, piece by piece, into the
tile's own mesh. The heights are not in the file: they are read from `road-surfaces*.json`.

The rules:

- **Width.** Half the deck: trunk road 6.0 m, primary 5.75, secondary 5.25, tertiary 4.25, smaller 3.75, footbridge 1.6.
  Two carriageways side by side meet in the middle.
- **Depth.** Over the railway 2.2 m from the road to the underside of the girders. Elsewhere it follows the span, and
  short low spans are solid slabs.
- **Girders.** Four to six side by side, of concrete or of painted steel (about 3 in 10), with cross beams.
- **Piers.** Two or more round columns under a cap beam, one column with a hammerhead, or a wall. Within 26 m of a track
  the pier stands along the track, not square to the road. Its face is at least 2.9 m from the middle of any track.
- **Portals.** Where a road or a platform lies under the deck, two columns stand beside it with a longer cap beam.
- **Arches.** A span over 40 m, and a few of the shorter new ones, hang from two arches.
- **Barriers.** Newer bridges have the solid concrete barrier, older ones posts and rails. Over the tracks there is a mesh.
- **Ramps.** Up to about 5 to 7 m high they stand between walls of concrete panels 1.5 m square. Higher up they are open spans.
- **Abutments.** One at each end of the open spans. None where a road leaves another bridge in the air.
- **Lamps.** On about three in four of the bigger roads street lamps stand on one side, about 28 m apart, evenly on each
  stretch of road. At night they shine and throw pools of light on the road (`game/shaders/bridge_lamp_light.gdshader`):
  one more draw for a tile that has them, and nothing by day.
- **Houses** keep off the whole width of decks, walls and stairs (`reserve()`), not only off the road on them.
- **Where two roads meet on a deck** the barrier is open only on the side where the other road leaves.
- **Footbridges.** The map's line of a footbridge wanders and has no stairs, so it is not followed. The bridge goes straight
  over the tracks at right angles, 3.2 m wide, floor 8.2 m over the rail, steel trusses on four-legged trestles. At each
  end is a landing, and a stair in two flights runs down beside the line, on the side where nothing is in its way. About
  half have a roof. The rows are under `foot` in the same file. No footbridge is made where the station has its own
  (`station_platform_civil.gd`), or where the path is only the footpath of a road bridge.

The poles of the overhead wire leave room for the wider decks (`game/geographic_ohe_layout.gd`: `DECK_HALF`, `GIRDER`).
The rows of poles are set one after another, so a row that steps aside for a deck shifts the rows after it, too, up to the
next fixed place. Any change of a road's height over the line does the same.

## What is sure and what is a guess

Sure (Indian standards and common practice): 7.5 m of road for two lanes, the barrier's shape and height, piers along
the track, the panel walls, spans of 18 to 36 m, a girder about one sixteenth of its span, 6.5 m clear over the rails.

A guess: which bridge has steel girders, which kind of pier, which is old, and which has an arch. The map does not say.
These are drawn by lot from the road's number, so a bridge always looks the same.

## Making the file again

After any change to the roads' courses or heights:

    py tools/maps/road_bridges.py

It needs `.local/scenery-context.json` and shapely, and takes about 45 seconds. It prints how many decks still have a
pier in the way and how many road ends hang in the air; those are listed in `.local/road-bridges-loose.json`.
The test is `tests/test_road_bridges.gd`.

## Known faults

- One deck (at 2755, 51588) still has a pier too near a track.
- Three road ends within 60 m of a track still hang in the air (37 before), at (154879, -57533), (156034, 133168) and
  (156135, 133151), and 83 further away. That is the road's course, not the bridge.
- 224 overhead posts stand in the lane of a road on the ground. The poles know only the raised roads.
