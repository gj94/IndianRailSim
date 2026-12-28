# R135 - real bridges, smoother roads, and rain that comes and goes (28 December 2026, local)

Everything in R134 (`docs/r134-release-notes.md`), with the changes below. Saved games from R134 load; older ones do not.

## Bridges
- **The railway's own bridges** are built as Indian Railways builds them: plate girders and concrete girders of the right depth on stone and wall piers, abutments with wing walls, a deck with kerbs, walkways and yellow railings, bearings, stains under the joints. Steel in grey, dull grey or red oxide. Two lines close together share one deck. No pier stands within 1.3 m of a road (`docs/rail-bridges.md`).
- **Road bridges and footbridges over the line:** decks of real depth on wide piers, solid parapets, screens over the wires, stains and weeds, lamps that light the deck at night. Footbridges in steel, with stairs on both sides (`docs/road-bridges.md`).

## Roads
- Every road near the line has its own smooth course and level: sharp corners from over 23,000 to fewer than 200, zigzags from 1,264 to 8, crossings straight over the rails (`docs/road-shifts.md`).
- No half bridges over the tracks any more, and no lane over the rails without a bridge or a gate: such a lane ends before the line, as it does in India.

## Cabs
- **The Amrit Bharat trains** (M096 for one) have a working cab of their own: speed dial with recorder, gauges, driver's display, brake and throttle handles that move with yours, lit dials at night.
- The WAG-9 and the WAG-12B have working cabs too. No service uses them and the list of trains does not offer them yet, so they cannot be driven in this build.

## Rain that comes, stands and goes
- **Platforms, roads, roofs and walls:** first patches that join, a dull film in light rain, granite that goes darker, water in the hollows; after the rain the high spots and the wheel tracks dry first. Runs on walls outlast the film. A dry roof starts to drip only after some minutes and goes on for a quarter of an hour.
- **People, road vehicles and trains** are mirrored in a wet floor.
- **Standing water** beside the line fills the hollows with an uneven shore; stems and grass stand in it, creepers go under. It drains and dries over an hour, and fills sooner in a second shower. The earth under a crown stays dry for the first minutes.
- **Red earth** stays dark for long after rain and keeps no pale mark after a light shower.
- **The light:** under heavy rain cloud there are no hard shadows any more; light rain keeps a faint one.
- **Trees** take the rain up: leaves darken over minutes, boughs hang, water runs down the trunks, and all of it dries again. Single drops fall from the crowns while it rains and for a quarter to half an hour after.

## Trees
- A near crown glows when the sun is behind it; before, it was nearly black. Under cloud a crown is green from below too. The far pictures of trees match the models in most light.
- Pepper climbs on about every fourth areca palm.

## Smoother
- In heavy rain at a busy station, the water on each new coach made the game wait up to 5 ms for the graphics card's thread; it no longer waits. Behind the loading screen the same work's worst frame went from 21 to 6 ms.
- The drops under wet crowns are worked out beside the game and over several frames, no longer in one.
- Choosing rain during a journey that began in fixed dry weather held one frame for about 65 ms; the rain is now ready before the journey starts.

## Known
- 25 of 584 level crossings stand on or beside a railway bridge, 21 of them on the deck, with a steep ramp up to the gate (in R134 too). In the next build the roads go under, or the gate moves.
- 193 wide roads still cross the rails with neither gate nor bridge, as in R134. Each needs one or the other.
- Seven railway bridges leave too little height for the road below, two decks still touch the ground, nine the water. A few road ends near the line still hang in the air.
- About 200 overhead posts still stand in a lane on the ground (261 in R134).
- Earth stands rough in front of the wing walls of one bridge, and the footings of the piers at Kadalundi look like black lids.
- Dark vertical bands on red cuttings are an old way of drawing water stains, not shadows.
- The ground can be pure black on a cloudy night.
- Once in more than fifty starts the three lit dials of the Amrit Bharat's cab had no faces. The cause is not known; the pictures are now bound again on entering the cab.

## What to test
1. A drive between Shoranur and Ernakulam by day: bridges under and over the line, roads beside it, crossings.
2. A journey in dry weather, then choose heavy rain, let it rain for some minutes and choose clear: how it starts, stands and dries. The game must not stop when the rain begins.
3. Ernakulam in heavy rain, on the platform and from the cab.
4. M096 at night: the cab's dials and lamps.
5. A drive at night over or under a lit road bridge.
