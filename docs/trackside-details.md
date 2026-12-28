# Trackside details (5 December 2026)

The user: "You can search for photos of Indian trackside scenery and implement them as
well." What real Kerala photos show is in `docs/trackside-reference.md`. This note ranks
what the game lacks against them, says what was built, and what is left.

## What is missing, ranked by how much it shows from the cab at speed

Judged on look.gd cab, low and aerial pictures of the game at KYJ-OCR, the paddy at
xz:20999,82756, level crossings lc#60/#150/#240, Thuravur (TUVR), Aroor (AROR), ERS, CLT,
KTYM and TVC (`.local/night2/trackside/before/`) against the photos.

1. **Rank grass and weeds to the ballast toe** (the lineside is a mown lawn with tufts;
   every photo shows 0.6-1.5 m rank grass and bushes on the cess and banks). The largest
   single difference, but it is ground cover: the trees agent's files tonight
   (`coastal_groundcover.gd`, `scenery_library.gd`). Left for that work.
2. **The railway land boundary**: house compound walls (laterite or limewashed plaster)
   and the railway's concrete post-and-wire fence, 12-16 m from the line. They are the
   long horizontal lines that frame the view in every village and town; the game had open
   lawn up to the shrubs. **Built.**
3. **Culverts**: a pair of low parapets every few hundred metres, whitewashed or damp grey
   concrete with a painted number, the most frequent structure on the line; the game had
   none (only mapped bridges of 6 m and more). They pass close beside the cab, so they
   give the sense of speed that open lawn does not. **Built.**
4. **Permanent-way material on the cess**: concrete sleeper stacks and released rails.
   Close to the track, seen on every IR line. Cheap. **Built.**
5. A wider, worn red-earth cess path beside the ballast (the game's red strip is too
   narrow and too clean). Ground texture: earthworks/railway chunk files, not mine.
6. Relay huts by level crossings (small brick huts, flat roof, beside the line near
   interlocked gates). **Built** (at crossings only; station relay rooms are in the
   station buildings).
7. Level-crossing lodge in the newer Kerala style (flat roof, sky-blue and white, water
   tank, raised winch platform). The game's tiled-gable lodge is a real older type: a
   matter of variety, not an error. Not built.
8. **Whistle boards** (W/L): already drawn at the mapped positions (296 of 299
   crossings, mostly 600 m out; `docs/horn-practice.md`). Against the IRPWM drawing they
   lack the bilingual pair (Hindi, and in Kerala usually Malayalam), the black-and-white
   banded post, and W boards before the six tunnels. From the cab they are a small yellow
   square that already reads; the banding shows only inside ~100 m. They are built on the
   main thread with the lineside furniture (no additions allowed tonight), and banding in
   a second colour would add a surface (a draw call) to each board's batch. Not built;
   if done later, keep the positions (the horn practice reads the mapped ones).
9. Concrete side drains in station throats and cuttings; hoardings and wall adverts
   facing the line; shrines; people and cattle on the cess (the chunk has some life).

## What was built: `game/trackside_details.gd`

Built per detailed 512 m scenery tile on the builder thread, called from
``geographic_scenery_chunk.gd build()` (two lines, after `trackside_dressing.gd`, before
the tile's merged geometry is finished and before planting). Build time 4-90 ms a tile
on a builder thread (mostly emitting the walls' boxes; measured with
`TRAIN_GAME_TRACKSIDE_DEBUG=1`, which also prints where each culvert, hut, stack and
rail stands, as `xz:` places for `tools/look.gd`); nothing on the main thread. Everything goes into the
tile's existing `architecture_detail` surface (one merged mesh per tile, already
present wherever there are buildings), so it adds no draw call where the tile already
had that surface and no new material; it ends with that surface at 650 m. Positions come
from route chainage hashes, never from the chunk's random sequence, so tree placement
is not reshuffled and the same place always shows the same things. It reads only data
the tile build already has (alignment segments, track clearance, land-cover mask, tile
features); no file reads.

- **Culverts.** At every mapped stream that crosses the running line off a bridge, and
  one per 320 m bin at 82% chance otherwise (about 2.5 a kilometre). Both headwalls or
  none, but a headwall that would stand between two tracks is not drawn (within 14 m on its far
  side; 575 of 4,832 on 28 December 2026, first seen at Kovilpatti). The rain water keeps
  its mouth there. Each wall stands where the track clearance (`vegetation_clearance`, 3.15 m round
  every track centre) leaves 1.05 m more, i.e. from about 4.2 m off the outer track
  centre: clear of OHE mast footings (3.1 m), signals and speed boards (in the same
  clearance). Top 0.25 m over rail, 4.5-7.5 m long, 0.36 m thick with a coping; old
  rubble masonry (45%) or old concrete, both dark with damp, streaked under the coping and
  mossy at the foot, with a small black number on a greyed white patch. Where the bank is more than 1.3 m high: splayed wing walls, a dark
  culvert mouth at the toe, a dark wet outfall. Not within 60 m of a station site or 25 m
  of a bridge.
- **Boundary.** Along each side in 6 m pieces at 12.0-13.6 m from the alignment (about
  9.5-11 m beyond the outer track, nearer than full-size trees are planted at 14 m), in
  runs of up to 150 m broken by 6-27 m gaps.
  (Where the real houses are mapped, `game/railway_walls.gd` fills the gaps of this rule: `docs/houses.md`.)
  Compound walls only where houses stand within 48 m (laterite 62%, limewashed or
  painted plaster 28%, none 10%), 1.3-1.7 m high, level 6 m panels stepping with the ground, pillars every 3 m, coping,
  a damp dark foot. In open land
  without houses, the railway's precast-post fence with three strands on 30% of runs,
  nothing elsewhere (the chunk's boundary hedges remain). Never on paddy, water, beach,
  platforms, roads (tile occupancy), within 25 m of a station site, on a bridge, near a
  mapped yard track, or more than 3.5 m above or below the track. Nothing here is added
  to the tile's occupancy: the chunk's planting is one random sequence, and any change
  to what it may plant reshuffles every tree of the tile (measured: +1.1 M primitives at
  KYJ-OCR from different trees, not from these details). Undergrowth (from 8 m) can
  stand against a wall or a stack; full-size trees start at 14 m.
- **Relay huts.** At 70% of the roads that cross the running line at grade in the tile
  (OSM roads of vehicle classes, not bridge, tunnel or layered): a 2.6 x 3.2 m brick hut,
  2.9 m high with an overhanging roof slab, cream with a brown dado, steel door away from
  the track and a louvred vent towards it, 22-34 m along the line from the road and from
  2.4 m beyond the track clearance; never on the road (occupancy), within 40 m of a
  station site or 30 m of a bridge. The gate lodge stands within some 10 m of the road,
  so the two do not meet.
- **Cess material.** Per 700 m bin: a sleeper stack (55%: 4-8 layers of 4-7 PSC
  sleepers on timber packing, at least 2.2 m beyond the track clearance) and released
  rails (45%: 2-4 rusty 13 m rails lying in the cess).

`TRAIN_GAME_NO_TRACKSIDE_DETAILS=1` leaves all of it out (before/after pictures and
measurements with the same code).

Tests: `tests/test_trackside_details.gd` (clear of both tracks, walls only with homes
behind them, relay huts off the crossing road, rebuilt the same, the switch).

## Night

Nothing here carries a light. Limewashed walls, parapets and relay huts catch the
headlight (`.local/night2/trackside/final-night-on/`). For the night agent, if wanted: a
relay hut has a small bulkhead lamp over its door in reality (warm, weak, on all night);
it would go through the night-lights files, not here.

## Roads and railway geometry

Nothing stands on a road (the tile's occupancy includes every mapped and border road with
a metre's margin) or moves one; the level-crossing geometry, the railway and precinct
geometry are unchanged. **Road surfaces need no regenerating for this work.**
