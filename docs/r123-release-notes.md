# R123 — the line, the stations, the trains and the people look lived in (10 December 2026, local)

Everything in R122 (`docs/r122-release-notes.md`). The day is R122's (479 services); saves from R122 load.
One night's work by a fleet of agents, judged against frames of a real Kerala train journey.

## Beside the line
- **No more lawn.** The railway's land is rank grass, weeds, sedge and creeper mounds up to the cess,
  thinner out to 30 m, with creepers over boundary walls, trees and poles (`docs/verge-scenery.md`).
- **Track:** ballast fresh in some stretches and fouled brown in others, dark between the rails where
  trains stand; sleepers stained down the middle; rails rust-brown with a polished head on roads that are
  used and rusted over on sidings; weeds in loops and sidings; fouling marks at points
  (`docs/track-wear.md`). Nothing has moved: joints, gaps and points are where they were.
- **Buildings:** faded and patched paint, rain streaks, damp and algae, mossy roofs; the plain mapped
  buildings have frames, doors, balconies, roof tanks and dishes; all of them go dark in rain
  (`docs/house-weathering.md`). Buses have grime and open windows.

## Stations
- **Platforms by kind of station:** red tile bands with the tactile line at big stations, pavers at
  towns, cement at halts; worn, stained, with peeling maroon faces. Sheet sheds in blue, grey or red on
  white steel. Orange-topped benches, water basins, number boards, fire buckets, clocks; white picket
  fences with orange posts at halts (`docs/station-dressing.md`).
- **Footbridges** with lattice sides and blue roofs; boards and stop markers (12, 16, 20, 24) at platform
  ends; name boards, bell, fans and tube lights on the small station buildings.
- **Round the station:** tar approach, packed earth, weeds along the fences; an auto stand, a bike shed,
  taxis, tea stalls lit at night, banners, a parcel cart (`docs/station-forecourt.md`).
- **On foot** you can no longer walk through side-platform benches, bins, water stands and stalls.

## Bridges and level crossings
- **Bridges:** railings in three colour schemes, refuge bays over the piers, guard rails, boards with the
  bridge number and the water's name. **Road overbridges:** parapets, screens over the wires, danger
  plates. **Underpasses:** height gauges.
- **Level crossings:** paver or concrete decks, red-white or yellow-black booms with a hanging grille,
  winches, timber fences, stop-look boards (`docs/crossings-and-bridges.md`).
- **A crossing coming into view no longer costs a dropped frame:** it is built on the builder threads
  (14-28 ms on the main thread before, about 1 ms now).

## Trains
- **Weathering by age:** brake dust over bogies and lower sides, streaks from gutters, roof soot, faded
  paint and rust on older stock. Vande Bharat nearly clean, LHB light, ICF and MEMU heavier, vans
  heaviest (`docs/stock-weathering.md`). Too much or too little? Start the game with the environment
  variable `TRAIN_GAME_STOCK_WEAR` set to `0.6` or `1.4` and say which you prefer.

## People
- **Walking:** feet stay planted setting off and stopping; people turn through corners; nobody stands
  swaybacked.
- **Faces and things:** eyes, brows, moustaches, a pottu; spectacles, wristwatches, a folded paper, a
  towel over the shoulder; some stand talking in pairs or look at their watch.
- **Luggage** is trolley cases, duffels, sacks, bundles, cartons and trunks, not boxes.
- **In rain** people under open sky get wet, and each holds an umbrella over their own head.

## Under the bonnet
- **Fourteen faults of the kind that crashed R120** were found by reading every background worker; three
  were proven to kill the game without a word (station name boards, bridge data, yards). All are fixed
  (`docs/thread-audit.md`).

## Cost
- Driving V011 for its first four minutes: no difference that repeats with the new work on or off
  (measured before the track, stock and forecourt work).
- Standing views, everything on against all of it off: within a quarter of a millisecond either way,
  about 0.3 ms more at a level crossing, half a millisecond less on open line.

## Known
- People close up: glossy hair, dim faces at night with the lamp behind them.
- Forecourt earth is blotchy close up. Locomotive windscreens stay clean.
- Station announcements still use the placeholder English voice; nobody has judged their sound yet.
- Every feature has a switch for comparing: they are listed in `docs/progress.md`, 10 December.
