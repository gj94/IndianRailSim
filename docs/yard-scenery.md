# Yards that look used: stabled rakes, the pit-line shed, masts (6 December 2026)

R109 laid two yards behind a headshunt (`docs/yards.md`): Ernakulam Jn's coaching
yard (two pit lines between the platform roads `ERS_P6` and `ERS_P7`) and Shoranur Jn's
three yard roads south of the Up main. The shunting move that would use them is off
(the user parked it), so they stood empty. This pass makes them look worked. **All of
it is scenery: nothing is simulated, and nothing stands on a track the simulation uses.**

Code: `game/yard_scenery.gd` (plan, streaming, geometry), `game/yard_stock.gd` and
`game/shaders/yard_stock.gdshader` (the stabled stock), `tools/bake_yard_stock.gd`
(its pictures, `assets/textures/yard_stock/`). Test: `tests/test_yard_scenery.gd`.
Hook: three lines in `game/geographic_world.gd` (`yards`, made after the work sites,
rebased with them). `TRAIN_GAME_YARD_SCENERY=0` leaves the yards empty (A/B).

## What stands there

| Yard | Road | Stock (from the dead end) | Length |
|---|---|---|---:|
| Ernakulam Jn coaching depot | `ERS_DEPOT_CY_ROAD_1` (pit line A, 4.3 m from `ERS_P6`) | 22 LHB coaches: 2 GS, 10 SL, 6 3A, 3 2A, 1 GS (an express rake on the pit, being examined) | 528 m, 16 .. 544 m of 708 |
| | `ERS_DEPOT_CY_ROAD_2` (pit line B) | 16 ICF coaches (2 GS, 7 SL, 5 2S, 2 GS) with the WDM-3D shunter that placed them at the turnout end; the first 140 m left clear | 375 m, 140 .. 515 m of 665 |
| Shoranur Jn yard | `SRR_DEPOT_SY_ROAD_1` (4.5 m from the platform road `SRR_P5`) | 16 LHB coaches and a WAP-7 at the turnout end, turned to face the throat | 405 m, 22 .. 427 m of 540 |
| | `SRR_DEPOT_SY_ROAD_2` | an 8-car MEMU (four two-car units, cabs outward) | 178 m, 46 .. 224 m of 435 |
| | `SRR_DEPOT_SY_ROAD_3` | a WAG-9 light engine, a gap, 10 ICF coaches | 12 .. 290 m of 442 |

**The filled edges:** `ERS_DEPOT_CY_ROAD_1`, `ERS_DEPOT_CY_ROAD_2`, `SRR_DEPOT_SY_ROAD_1`,
`SRR_DEPOT_SY_ROAD_2`, `SRR_DEPOT_SY_ROAD_3`. Not filled, and nothing stands on them:
the headshunts (`*_NECK`), the leads and ladder (`*_LEAD`, `SRR_DEPOT_SY_LADDER`), every
running line, platform road, depot fan and reconstructed depot road. Each rake stops
short of its road's fouling point (where any other track, the yard's own included,
comes within 4.0 m: the turnout), worked out from the laid track
(`YardScenery._usable_end`).

Beside them (`YardScenery._furnish`, every piece checked against the laid track):

- **Ernakulam:** a **washing apron** over the dead-end part of both pit lines (10 .. 236 m
  of road 1): the track on concrete between and outside the rails, a grated drain down
  the middle of each road and along each walkway, **water standposts** every 23 m on both
  walkways (blue risers, gooseneck, red valve). **The pit-line shed** over 262 .. 478 m:
  25 steel frames on one line of columns between the two pit roads, a rafter each way,
  knee braces, purlins, a gabled sheet roof (eaves 9.7 m, ridge 10.4 m over the
  formation), gutters, ridge cap, X-bracing every third bay, an LED high-bay fitting
  over each pit road in every frame; under it the **inspection pits** (dark pit between
  the rails, its coping, concrete floor to the walkways). A walkway outside pit line B,
  oil drums and worn brake blocks beyond it, three **high masts** in the gap between pit
  line B and the `ERS_P7` road.
- **Shoranur:** a walkway along the outer road, standposts between the roads, three high
  masts on the field side, the **yard office** (a C&W / TXR cabin: cream walls over a
  maroon dado, flat roof with parapet, sunshades, a yellow board) with **stacked
  materials** beside it: PSC sleepers, rails on timber, spare wheelsets on a stub of
  rail, oil drums, brake blocks.

## Calls made (opinionated, as the brief asked)

- **One line of shed columns, between the pit roads.** Pit line A lies 4.3 m from the
  `ERS_P6` road: no column fits outside it (Indian Railways' schedule of dimensions
  wants 2.36 m from a track centre to a structure). So the shed is an umbrella frame
  on the centre line (2.65 m from each pit road), its roof 4.85 m each way: the eave
  over pit line A's side ends 2.1 m from the `ERS_P6`'s centre, 9.7 m up.
- **The shed stands over the overhead line.** The yard roads are wired (the OHE layout
  wires every road, not mine to change) and the station portals cross them at 8.2-9.0 m.
  The roof sits above the portal girders and its columns keep 2.2 m clear of every
  support row, as in a MEMU car shed with the wire inside. Masts keep 3 m clear of the rows.
- **No office at Ernakulam.** North of the pit lines' dead ends the `ERS_P7` road swings
  across (it is the mapped yard line to D cabin) and between the running roads there is
  nowhere 3.3 m clear for a cabin; a hut between pit line B and the `ERS_P7` road would
  stand 1 m from passing trains. Ernakulam gets drums and brake blocks; Shoranur's
  field side takes the office and the stacks.
- **A diesel shunter at the pit lines, an electric at Shoranur.** Pit lines are worked by
  a diesel (the WDM-3D, of the Ernakulam diesel shed); Shoranur's roads are wired, so a
  WAP-7 waits on its rake and a WAG-9 stands light.
- **Variety, not a full yard:** pit line B's dead-end part and the far ends of every road
  are left empty, so the apron, its drains and the buffer stops show.
- **Night:** the masts' lamp heads and the shed fittings glow (the station lamps' own
  lens and glow materials, so they switch on with them); the light on the ground is a
  decal's emission (a pool under each mast, aimed into the yard, and along the shed),
  and the stock shows a tenth of its own colour as emission. No light sources at all.

## The stabled stock (`game/yard_stock.gd`)

Each fleet model is drawn as a low hull, about 70 triangles, wearing the model's own
picture: `tools/bake_yard_stock.gd` renders the model (its game materials, interiors
hidden, unlit) with orthographic cameras from the side (two halves), from above and
from both ends into one 1024 px atlas, BPTC with mipmaps (11 models, 7.5 MB of PNG,
about 1.4 MB of video memory each). Alpha: 0 cut out, 0.7 window glass (glossy in the
shader, so it reflects the sky), 1 the vehicle.

The hull is the vehicle's cross-section (`PROFILES`: bogies and underframe set in, body
side, eave, roof; a walkway and narrower hood for the WDM-3D) extruded along the body;
the far side takes the near side's picture turned end for end; flat cards beyond the
body ends carry couplers, buffers and bellows; a card along the roof carries
pantographs. Its back faces are the dark inside, seen through windows and gangway
openings. Every vehicle of a model in a yard is one instance of one MultiMesh.

Rebake (windowed, about two minutes; then import under the lock):

```
<godot> --path . --resolution 1280x720 --script res://tools/bake_yard_stock.gd [-- --only=icf_gs,...]
```

## Why nothing the simulation runs ever meets it (`tests/test_yard_scenery.gd`)

1. **Only shunt roads are filled**: depots marked `shunt` (`Kerala._shunt_yard`), which
   `DepotStarts.exits` (depot starts) and `DepotWorkings.choose` (every stabling search)
   pass over, and which no service may call at (`Timetable` refuses depot berths). The
   test checks every filled road is such a depot, a dead end (no route runs through it),
   not a turn-back yard road (`sim/yard_turn.gd`), and absent from every station's
   depot-start exits either way.
2. **The shunting move is off** on the installed day (no yard in `w.scenery.shunt_yards`).
   If it is ever turned on (`TRAIN_GAME_SHUNT_MOVES=1`), the plan leaves that yard empty:
   the yard is the simulation's then (tested).
3. **The installed day's own run**: `data/timetables/round_the_clock/audit.json` (446
   services: booked calls, first roads, 327 depot starts) and `service-traffic.json` name
   no filled road anywhere (tested, string search included).
4. **Stabling**: a 180 m and a 420 m rake ending either way on `ERS_P6`, `ERS_P7` and `SRR_P5` is sent to another road by `DepotWorkings.choose`.
5. **Clearance**: every vehicle stays 4 m from any other track over its whole length;
   standing furniture 2.6 m (masts 3.4 m, the office 3.3 m) from any running track;
   aprons and floors clear of other tracks' sleepers; the shed's eaves 1.9 m (tested).

## Cost

Each yard is one node, built on a worker thread when the camera comes within 3.4 km
(at once behind the loading screen), freed beyond 4.6 km. Its geometry: the stock (one
MultiMesh per model: 8 at Ernakulam, 9 at Shoranur), the works merged by material (a
handful of batches), the small details merged likewise, a glow MultiMesh: at most 32
drawn instances a yard (tested), plus their shadow draws. Everything fades by distance
(dithered, `VISIBILITY_RANGE_FADE_SELF`): stock to 2.4 km, shed and masts 2.6 km, works
1.5 km, details 520 m, so nothing pops. Main thread: a distance check four times a
second; no per-vehicle work. Plan: 95 ms once, at start-up (spatial index).

LOOKGPU, 1600x900, noon, the same views back to back without (`TRAIN_GAME_YARD_SCENERY=0`)
and with the yards (`.local/agents-1206/yards/ab1`, the final code). Draw calls and
primitives are exact:

| View | Draws without | with | | Primitives without | with |
|---|---:|---:|---:|---:|---:|
| Ernakulam, cab on `ERS_P6` passing the pit lines | 3,088 | 3,140 | +52 (+1.7%) | 10.44 M | 10.47 M |
| Ernakulam, low on the platform | 3,114 | 3,171 | +57 (+1.8%) | 11.21 M | 11.24 M |
| Ernakulam, aerial | 1,863 | 1,914 | +51 (+2.7%) | 7.69 M | 7.72 M |
| Ernakulam, wide | 2,460 | 2,488 | +28 (+1.1%) | 4.66 M | 4.68 M |
| Shoranur, cab on `SRR_P5` beside the yard | 4,100 | 4,147 | +47 (+1.1%) | 10.52 M | 10.54 M |
| Shoranur, low (between the yard roads) | 4,089 | 4,138 | +49 (+1.2%) | 10.53 M | 10.54 M |
| Shoranur, aerial | 2,484 | 2,544 | +60 (+2.4%) | 9.16 M | 9.18 M |
| Shoranur, wide | 3,392 | 3,424 | +32 (+0.9%) | 4.67 M | 4.68 M |

Before the details lost their shadows the cab views took +80 draws (+2.6%). Night: cab
+32 (+1.0%) at Ernakulam, +35 (+0.8%) at Shoranur. GPU milliseconds could not be settled:
other agents shared the GPU. Two more back-to-back pairs (`ab2r1`, `ab2r2`, median GPU ms,
without / with): Ernakulam cab 7.91 / 6.48 and 4.65 / 12.23, Shoranur cab 6.01 / 4.91 and
4.85 / 9.18: the sign flips between rounds, so the difference is inside the noise. With
+0.3% primitives, alpha-tested hulls, no lights and no new full-screen work the cost is
expected to be well inside +3%; to be confirmed on a quiet machine (R110's benchmark
arrival at Ernakulam Jn passes the pit lines).

## Pictures

In `.local/agents-1206/yards/` (not in git). Before: `before/` (day `-1200-`, night
`-2200-`). After, same names: day `ab1/1200-r2-yards1/`, night `ab1n/`: `ERS_P6_456-*`
(a cab on `ERS_P6` passing the pit lines, the platform, aerial, wide) and `SRR_P5_616-*`
(cab beside the yard, between the yard roads, aerial, wide); `final/`: the pit roads from
above (`ERS_DEPOT_CY_ROAD_1_354-*`), the apron from pit line B's dead end
(`ERS_DEPOT_CY_ROAD_2_40-1200-cab.png`), the WDM-3D (`ERS_DEPOT_CY_ROAD_2_500-*`), the
WAP-7 (`SRR_DEPOT_SY_ROAD_1_420-*`), Shoranur's office and stacks (`xz_-3083_-87597-*`).

## Not done / for later

- The yards empty themselves when the shunting move is turned on; a rake the move puts
  there is the simulation's own.
- Rake choice is fixed; it could follow the day (which rakes end where), later.
- The overhead line over the pit lines is drawn by the OHE layout as over any road; real
  pit lines are usually not wired.
- No office at Ernakulam (above).
