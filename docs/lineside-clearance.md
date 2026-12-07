# Lineside clearance

Nothing drawn beside the railway may stand inside a track's clearance: not on the open line,
not in the station yards, and above all not where the railway was relaid in R109 (Kayamkulam,
Shoranur, Thrissur, Podanur and Kanjikode, Ernakulam Junction's north throat and the eased
joins between lines). This page is the rule, the tool that checks it, what it found on
7 December 2026 and what was fixed.

## The rule

The gauge is the Indian Railways Schedule of Dimensions for broad gauge (1676 mm), Chapter I,
the minimum horizontal distance from the centre of a track to any structure, by height above
rail level. The railway relaid in R109 is new work, and the game places everything anew, so
the **new-works** figures apply everywhere (`tools/lineside_clearance.gd` `required()`):

| Height over rail level | Minimum from the track centre |
|---|---|
| 0.5 m below (sleeper bottoms) to 305 mm above | 1905 mm |
| 305 mm to 1065 mm | 1905 mm rising to 2360 mm |
| 1065 mm to 4420 mm | 2360 mm |
| 4420 mm to 4800 mm | 1700 mm (over the vehicle; my call) |
| above 4800 mm | none (the contact wire hangs at 5.5-6.1 m, its fittings and footbridges higher) |

For comparison, existing works allow 1675 mm up to 305 mm and 2135 mm from 305 mm to 4420 mm.
Exceptions and other rules (my calls, each explained):

- **Platforms** are the schedule's own exception: the coping stands 1670-1680 mm from the track
  centre at 760-840 mm. Surfaces of a station up to 0.9 m over rail are allowed from 1.6 m.
- **Below 0.5 m under rail level** nothing is checked: that is the ballast bed, and a culvert
  passes under the track by design.
- **Cess grass** is no structure: a tuft keeps 1905 mm (the gauge at rail level) at any height,
  so no grass grows on a track's ballast shoulder or in its four-foot.
- **People** (platform crowds, the work gangs' lookouts) keep 1.75 m: clear of the widest coach
  (LHB, 3.24 m) with a little to spare. A passenger with an open umbrella near the platform edge
  is no structure.
- **Beyond a buffer stop** (a track end with one edge) the gauge ends.
- **Level crossings** (their road crosses the track by design) and **bridges** (the other PC's)
  are not looked at.

A track is every edge of the railway's graph: running lines, loops, sidings, yard and depot
roads; its centre line is the edge's own polyline, the one the track is drawn on.

## The tool

```
<godot console> --headless --path . --script res://tools/survey_lineside_clearance.gd -- [--at=KYJ,SRR,...] [--radius=1500] [--kinds=...] [--list=200] [--json=<file>]
```

It builds the railway and the game's own builders exactly as the streamer does
(`game/geographic_world.gd`), builds each object's meshes and checks every vertex against every
track centre line near it. Kinds: `signal` (posts, heads, ladders, plinths), `speed_board`,
`lineside` (km posts, location boxes, gradient posts, W/L boards, cess grass, cable route
markers), `ohe` (masts, portals, cantilevers, wires), `station` (platforms, furniture, number and
name boards, sheds, footbridges, buildings, precincts, props), `lamp_post`, `trackside`
(culverts, boundary walls and fences, sleeper stacks, rails, LC huts, the ghat's works),
`work_site`. Each entry: kind, nearest station, chainage, `edge:s` (a run of 10 m pieces is one
object), the distance at its height and what the gauge needs there, and the map position (for
`tools/look.gd --at=xz:x,z`). It ends with counts by kind. The whole map takes about eight
minutes headless; `--at` a few stations, about a minute.

**Headless runs cannot read MultiMesh instances back** (the dummy renderer keeps no instance
transforms: every instance reads as standing at its node's own place, which put whole fields of
grass and every station palm on the track centres in the first survey). The survey reads the
cess grass, the cable markers and the platform lamp posts from their placements; other
MultiMeshes (station props: palms, people, vehicles) are listed as not read. Drop `--headless`
(a small window opens) and they are read too.

`tests/test_lineside_clearance.gd` holds the rule at the six relaid stations and Walayar
(signals, km posts, location boxes, gradient posts, W/L boards, cess grass and markers, speed
boards, platform lamp posts and furniture), at every work site, and the overhead equipment by
a road deck too low to be over the line (a synthetic double line), in about 30 s (most of it
building the railway). It fails on the code before these fixes.

## What was found (7 December 2026, the whole map, before the fixes)

Counted as objects: one per kind and 10 m of the track it stands in (a run of pieces is one).

| Kind | Found | What it was |
|---|---|---|
| Signals | 2,031 at 136 stations | The head's backplate (1.01 m wide, its foot 4.04 m over rail) on a post 2.8 m off its own track stood 6-7 cm inside that track's 2.36 m (about 1,840), and posts kept only 2.2 m from other tracks put it up to 0.76 m inside a neighbour's (about 190, worst 1.60 m from KYJ_TW2_4). |
| Work sites | 10 | The new rails beside a gang (13 m long) lay across the tracks: a rotation set on the heap was overwritten when it was placed (0.61 m from KPY_STKT_D5 at Sasthamkotta); workers stood only 2.4 m off other lines. |
| Cess grass, cable markers | 3,888 and 215 | Not real: a headless run reads every MultiMesh instance at its node's place. From their placements (all 969,000 tufts and 12,365 markers, every vertex): none in any gauge, before and after. |
| Station palms | 24 | Not real (the same MultiMesh reading); read in a window: none. |
| Station nameboards | 22 boards and their posts at 11 stations | Real, not in this agent's files (below). |
| Depot workshop | 255 pieces at all 36 depots | Real, not in this agent's files (below). |
| Platform sheds, seats, display boards at Varkala and Mayyanad | 61 | Real, not in this agent's files (below). |
| Platform ramps at Kayamkulam P3/P4 and Palakkad P1-P3 | 5 | Real, not in this agent's files (below); Palakkad's are at the formation (0.6 m under rail), below the rule's floor. |
| OHE at Chengannur | 2 | A drop tube's base plate 4.3 m over rail, 1.05 m from CGV_CGY_D1: hung from a road deck beside the line, lower than the wire. Fixed. |
| The ghat's works at Madukkarai | 1 | An elephant fence (`elephant_works.gd`, not in this agent's files) 1.86 m from ETMD_MDKI_U2 at 0.28 m over rail, 4.5 cm inside; with TRAIN_GAME_NO_GHAT_WORKS=1 nothing is found there. |
| Speed boards, km posts, gradient posts, location boxes, W/L boards, platform lamp posts and furniture, the trackside details, OHE masts elsewhere | 0 | Their placements already keep 3.05-3.4 m off every track centre (`scenery_clearance.gd`) and 2.36 m is the most the gauge asks. |

People on platforms (read in a window at 17 stations): the closest is a passenger's open umbrella
1.87 m from the track centre at 2.6 m over rail, clear of the widest coach; no person stands in a
track.

## What was fixed

- **Signals** (`game/signal_post_place.gd`): the post stands 2.9 m off its own track (was 2.8)
  and 2.9 m off every other track (was 2.2), = 2.36 m + half the backplate. Distances to other
  tracks are measured to the track's line, not to its samples 2 m apart (those read up to 0.17 m
  long). Where no place within 12 m has that room the post takes the place with the most, and
  its head stands 0.45 m higher so the backplate's foot clears 4.42 m (`head_lift`,
  `game/signal_asset.gd build(parent, lift)`): on the whole map that is one signal, KYJ-N1 at
  Kayamkulam, in a 5.4 m six-foot between the station's roads (room 2.71 m). On Indian Railways
  it would likely be on a bracket; a taller post gives the same clearance. 2,031 -> 0.
  **Superseded the same day** by Indian Railways siting (`docs/signal-siting.md`): no post is
  pushed to "the first clear place" any more; a signal stands on a left post (plain or tall),
  on a right post with the arrow marker, hangs from a gantry or a bracket. KYJ-N1 now hangs
  from a bracket. The gauge survey (`--kinds=signal`) still finds nothing in any gauge.
- **Work sites** (`game/work_sites.gd`): the new rails lie along the line; every gang member,
  lookout and heap stands 2.9 m off other tracks. 10 -> 0.
- **Platform lamp posts** (`game/station_lighting.gd post_positions`): kept on the platform's
  own span; a run measured from the road's middle could reach past a mapped platform's end.
  None stood off a platform on today's map (5,168 posts): defensive.
- **OHE drop tubes** (`game/geographic_ohe_layout.gd _hung`): a tube hangs only from a deck
  whose soffit is at least 0.3 m over the contact wire. A lower deck is a road beside the line
  (an overbridge's approach), not over it; the registration is then held by a mast, a two-track
  cantilever or a mast under a high deck, as for any other row by an overbridge. At Chengannur
  the two rows now hang from a two-track cantilever off the next mast. 2 -> 0.
- **Level crossing booms' red discs** (`game/lineside_furniture_view.gd`): see Night.

None of the fixes moves roads, platforms, OHE masts or the rendered railway. Signals move up to
a few metres sideways (nothing reads them but the view). The OHE change alters only rows hung
by an overbridge (their fittings, not the masts' rows), and the road tool lays its supports out
without overbridges (`road_bridges=false`), so road surfaces need no regeneration for it.

After the fixes (the whole map, 104 million vertices, 8.5 minutes) no signal, work site, OHE
support, speed board, km post, gradient post, location box, W/L board, cess tuft, cable marker,
lamp post or platform furniture stands in a track's gauge. 325 objects were left in files other
agents held then; the second pass (below) fixed them: the whole map now has nothing in a track's gauge (0 objects,
104 million vertices, 4 minutes headless).

## Second pass: the rest (7 December 2026, evening)

The main session handed over the files of what was left. Fixed:

1. **Station nameboards** (`game/geographic_railway_chunk.gd nameboards()`): near each end of
   the platform span (not the road's middle), in the middle of the face (not at its back);
   an island's two faces share one board, but a road with a platform each side keeps one on
   each (their average stood on the road: SRR P8, CLT P4); a board whose 5.6 m keeps less than
   2.4 m from any track is left out (`game/track_room.gd`: the tracks a few nodes round the
   station). `station_lighting.gd` keeps its lamp posts clear of where the boards now stand.
   22 boards on a neighbouring track at 11 stations -> 0.
2. **The depot workshop** (`_add_authored_annexes`, `_workshop_offset`): it stands beyond the
   depot's outermost road (ROAD1, 27 m out from ROAD4) with 6 m to spare, clear of every track
   near it and 28 m clear of the stabled yards' roads (`yard_scenery.gd` YARDS: rakes, pit shed,
   apron), stepping further out where needed. It was 24 m out, over roads 1 and 2. 255 pieces at
   36 depots -> 0. The workshop moved about 21 m outward at every depot.
3. **Kayamkulam's P3/P4 island end** (`station_platform_civil.gd`): the ramp keeps 2.02 m from
   every other track and is left out where even its coping line has no room (the points);
   and an island's half narrows where its two roads close in (`width_at`, used by the face's
   pieces in `geographic_railway_chunk.gd`): at the north end the halves reached over P4's
   coping. Palakkad's P1-P3 findings were a floor at the formation, 0.6 m under rail, below
   the rule's floor: unchanged.
4. **Varkala's and Mayyanad's narrow platforms** (1.64 and 1.92 m strips between two roads):
   the seats round the shed columns run along the platform instead of across it
   (`station_platform_civil.gd shelters`), and the hanging screens hang along it
   (`station_board_screens.gd sites`); either is left out where even that does not fit. The
   sheds themselves fit: their roofs overhang the copings above 4.8 m, as Indian Railways
   canopies do. 61 -> 0.
5. **Madukkarai**: not the elephant fence but a culvert's wing walls. Where the Walayar ghat's
   two lines run side by side, the high-bank culvert of line B had its wing walls, mouth and
   outfall channel on the side towards line A, 1.86 m from ETMD_MDKI_U2. A culvert keeps its
   headwall there but has no wings towards another line within 2.6 m
   (`trackside_details.gd`). The fence code is unchanged.
6. **People**: passengers with open umbrellas stand 1.87-2.2 m from the track centre near
   platform edges (`platform_crowd_plan.gd`); clear of any coach, so left as they are.

**Geometry that moved** (road surfaces to be regenerated by the main session): the depot
workshops (about 21 m further out, all 36 depots); the station nameboards (to the face's middle
and the span; 8 of 584 left out, two each at CLT, VTK, DAVM and TRVL, where a face is too narrow
for a 5.6 m board 2.4 m off every track); the island halves at Kayamkulam P3/P4's north end and the ramps there;
the seats and screens at Varkala and Mayyanad; the wing walls of one culvert at Madukkarai.

## Night: "a board glows at night"

R97 noted "a board glows at night even with no train near"; R98 made the speed boards'
plates retro-reflective (`game/shaders/speed_board_plate.gdshader`: they return a lamp's light
only towards a lamp near the eye). Checked at 22:00 with `tools/look.gd` at three boards
(board#40, #150, #300): with no headlight (low, side and aerial views) the plates are a dim
painted yellow in the moonlight, like the posts; in the cab view with the headlight they shine.
The speed boards no longer glow.

What still glowed with nothing near: the red discs on the level crossing booms, a
StandardMaterial with a light of its own ("so they read in headlights at dusk"). They now use
the speed boards' sheeting shader (red, no night growth): painted red by day, dark at night,
bright in a road vehicle's or the engine's headlight. Pictures: `night-lc/` (before) and
`night-lc-after/`, lc#100 and lc#200 at 22:00.
