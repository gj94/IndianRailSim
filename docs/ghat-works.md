# Ghat works: what the railway and the forest department built through the Walayar ghat

The user, 5 December 2026: "Ghats having Ghat like stuff". Research: `docs/walayar-ghat.md`
(sections 1, 3, 4, 5, 8). Data: `data/routes/kerala_palakkad/ghat.json` (read only) and the
Palakkad line file's gradients and level crossings. Rendering only: the simulation, its speed
zones and the sealed day are untouched.

## Where

By global chainage only (`game/ghat_data.gd`): an (axis, s) of `ghat.json` is `400 000 * slot + s`
(`main` = the Palakkad line, slot 2; `splitN` = line B's legs, slots 7-9), the numbers of the
scenery's rail segments. The works stand on the main axis from 57.0 to 83.5 km (the first split
to beyond Madukkarai) and on every line-B leg. Every other tile (the coast, Kottayam, Kozhikode,
the rest of the new lines) returns before reading anything: no mesh, no node, no draw call, and
`ghat.json` is not even loaded. Tamil Nadu (for the rain-shadow dryness of the colours) is by
chainage too: line A east of the border bridge (69.381 km), line B beyond 2.39 km of split 8,
all of split 9.

## Modules

- `game/ghat_works.gd`: the entry, called from `trackside_details.gd` `add()` (so
  `geographic_scenery_chunk.gd` needed no hook), on the scenery builder thread with the tile.
  Two surfaces of its own per ghat tile: `ghat_rock` (`game/shaders/ghat_rock.gdshader`: faces,
  stonework, earth, boulders) and `ghat_sign` (`game/shaders/ghat_sign.gdshader`: board faces,
  solar panels and lamp heads from one atlas). Posts, wires, frames and huts go into the
  chunk's merged `architecture_detail` surface (no draw call where the tile has one). Nothing
  is added to the chunk's occupancy and nothing draws from its random sequence: the planting
  stays as it was.
- `game/ghat_earthworks.gd`: the rock cuttings.
- `game/elephant_works.gd`: the elephant works.
- `game/ghat_boards.gd`: boards and lineside furniture.
- `tools/make_ghat_atlas.gd`: paints `assets/textures/ghat/ghat_boards.png` (windowed, once).

## The rock cuttings (the 26 gneiss cuttings of `ghat.json`)

The terrain already grades a cutting: a 14 m half-width formation, a drain, a 2:1 face of the
ground texture (red laterite) from about 16 m (`game/geographic_earthworks.gd`, not changed). In
the ghat that read as a wide red trench. Every 3 m of chainage, each side, this samples the
graded ground across the cut (toe, crest, depth) and draws, standing in front of it:

- a lined side drain at the foot of the face (concrete lip, floor);
- the face where a single line's rock cut has it: about 6.4 m from the track or the first
  point clear of the other line, masts, signals and boards (+2.4 m), leaning back to the graded
  toe as the cut gets shallow so the ends fade out;
- cuts to 8 m: one steep lift (batter 1:6) to the crest; deeper: a 6 m lift, a 1.8 m bench,
  a second lift to the crest;
- the top: level ground at crest height back to where the graded slope meets the crest (it
  covers the old trench's upper slope), then a lip of soil; the ends of each run of face are
  closed down to the graded ground;
- masonry breast walls instead of rock near the cut ends where it is shallower than 6 m (three
  in four 60 m stretches): the older cuttings' dressed walls holding weathered rock and soil;
- a catch-water drain and its spoil bund along the crest of cuts deeper than 5 m;
- a rock-fall fence (posts, five strands) on the first bench of cuts deeper than 8.5 m;
- fallen boulders in the cess (7% of columns) and, on the open line, rock outcrops on the
  cleared strip, more of them in dry Tamil Nadu.

The rock shader: grey gneiss in large patches, foliation bands, straight joints (sheeting and
cross joints), iron staining, pale weathered rinds, dark water streaks, presplit drill traces
on the steep faces, a gentle bump from the same field; all filtered with distance (no pixel
noise far off). Growth on ledges and tops: green in Kerala, straw in Tamil Nadu. Normals are
smoothed along the cutting (no 3 m panels) and kept sharp across it.

Inside a rock cut (with a margin) nothing else stands beyond the cess: `trackside_details.gd`'s
boundary walls and fences, the solar fences, gang huts, ballast stacks and outcrops all keep out
(`ghat_works.in_rock_cut`). Boards, lamps and boulders stand in front of the face.

The laterite and red-soil cuttings keep the terrain's own laterite faces (they read right).

## The elephant works

- **Solar fences** (`ghat.json` fences): the 12 V ground fence, galvanised posts every 4 m with
  five strands to 1.35 m and a yellow plate every tenth post, at about 10.5 m each side;
  on line A's Kerala stretch the forest (north) side carries the **hanging fence** instead:
  4.6 m poles every 8 m, a sagging top wire at 4.4 m, droppers every 0.5 m to 1.3 m off the
  ground (TNM22 names hanging fences; which stretch is not published: my call).
- **Old-rail fence** (line B in Tamil Nadu, 3 km): old rails standing 1.9 m every 2 m, two rails
  across, rust under grime, about 9 m each side; broken 14 m either side of each underpass.
- **Elephant-proof trench** (near Madukkarai, north side): read from the line as the spoil bank
  heaped on the line's side and the dark cut beyond; on the forest side of both lines (beyond
  line B where split 9 runs alongside).
- **AI camera towers** (12: 5 on A, 7 on B, 500 m apart): a 15 m three-legged galvanised lattice
  braced every 2.5 m, a platform with a railing, a short mast with two camera housings looking
  up and down the line, a solar array on a frame facing south, the equipment cabinet with its
  "AI ELEPHANT EARLY WARNING" plate and a chain-link compound; on the north side beyond the
  clearance (on the crest where the line is in a cut). Tower design is not published: modelled
  on the lattice monitoring masts used for such systems.
- **Solar lamps**: line B Kanjikode-Walayar every 60 m on the forest side; both sides, staggered,
  every 35 m at line A's two lit cuttings (NGT report): 6.2 m galvanised pole, an arm over the
  cess, an LED head that lights at dusk (`train_night_glow`), a panel tilted south, a battery
  box.
- **Underpasses** (the bridges themselves are the bridge code's): a trampled earth approach
  into the opening on both sides, masonry wing walls splaying from the abutments, old-rail guide
  fences funnelling out from the mouth.
- **Project Kaliru's ramps** (3 each side over 250 m on line B, kept clear of the underpass
  bridge): earth ramps up the bank from the forest floor to the cess, and its one watchtower
  (a green steel machan, 6 m, with a roof) beside the middle one.
- **The honeybee alarm** at the first crossing between Kanjikode and Walayar (line B's, at
  Walayar's east end: no line-A crossing lies between the stations): a pole each side with two
  horn speakers, a solar panel, the controller box and the triangle elephant sign.

## Boards and furniture

Boards stand on the left of the train they face (left-hand running), 0.25 m beyond the first
point clear of the track envelope, signals and boards:

- **Caution boards** (yellow, "CAUTION / ELEPHANT CROSSING ZONE / DRIVE SLOW - DO NOT HALT",
  Malayalam "ആനത്താര - ശ്രദ്ധിക്കുക" in Kerala, Tamil "யானைகள் கடக்கும் பகுதி" in Tamil Nadu) at
  each axis's zone ends for the entering train and every 2 km each way, staggered;
- **Night restriction boards** (display only): "ELEPHANT ZONE", 45 in a red ring, "NIGHT
  18.00 - 06.00", "DAY 65 KM/H", "GOODS NIGHT 25 KM/H" at the zone ends and every 4 km. The
  simulation's own elephant speed zones (palakkad.json `speed_zones`, sealed) govern the trains,
  and the yellow speed boards of `track_speed_board_view.gd` are untouched;
- **Whistle boards** (W/L) at the zone ends, 300 m before each underpass and 400 m before the
  alarm crossing, both ways (display only; horn practice reads its own mapped boards);
- **Triangle elephant signs** between the caution boards;
- **Gradient posts** at every change of grade of 1.5 per mille or more in the line's 500 m
  profile inside the ghat (both lines), one plate per direction: "1 IN nnn" or "LEVEL", tilted
  with the grade;
- **Forest boards** (green, "KERALA FOREST DEPARTMENT / WALAYAR RANGE", "TAMIL NADU FOREST
  DEPARTMENT / MADUKKARAI RANGE", "RESERVE FOREST - NO ENTRY") where each forest stretch begins;
- **Gang huts** about every 3 km (ochre, sheet roof, door to the track, a tool rack) and
  **stacked ballast** in measured heaps about every 2.2 km.

Not built: curve boards, catch sidings (none in the research), a forest check post (the NH544
check posts are the highway's: `built`'s), the Gap's wind and dust and the forest's morning mist
(see below), the Nilambur branch's laterite cuttings (the terrain's laterite faces already serve).

## Light and air

Not done. A region-bound fog needs a volume or a per-material tint keyed by position; the
world's fog is global and the ground shader is `flora`'s. From the cab the deciding things are
the cut faces, the boards and the towers; a mist tint would cost a full-screen pass or touch
other agents' shaders. Left for later.

## Cost

Built on the builder thread with its tile: 5-400 ms CPU per ghat tile (the deep cuttings,
fences and towers; most of it sampling the graded ground across the faces), 0 off the ghat.
GPU: two surfaces per ghat tile (`ghat_rock`, `ghat_sign`; the sign surface is invisible
beyond 700 m and casts no shadow); everything else is in the tile's existing detail surface.
See `.local/cosmetic/ghat/NOTES.md` for LOOKGPU before and after.

## Switches

- `TRAIN_GAME_NO_GHAT_WORKS=1` leaves all of it out (A/B pictures with the same code).
- `TRAIN_GAME_GHAT_DEBUG=1` prints the counts and build ms per tile.

## Tests

`tests/test_ghat_works.gd` (`--filter=ghat_works`): the ghat by chainage and the state border,
what `ghat.json` gives (cuttings, 12 towers, 2 underpasses, the alarm crossing), the board plan,
a synthetic gneiss cutting builds faces that stand in front of the graded ground, and the same
ground on the coast's chainage builds nothing.
