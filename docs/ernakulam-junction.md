# Ernakulam Junction, the Kottayam leg, the chord and D cabin: the mapped layout against the game's (6 December 2026)

**Since 6 December (`next/ersthroat`) the north throat and the yard line are built as mapped:
the next section. The rest of this page is the research as it stood before, kept for the
"before".**

## The north throat rebuilt (6 December 2026, `next/ersthroat`)

Checked against the map again before building (the 1 October extract, the same ways and nodes;
`.local/ersthroat/mapped.py` in the sandbox prints every way and junction node in the game's
frame). The research holds, with these differences:

| Research | Found |
|---|---|
| Mains 4.1 to 4.9 m apart ("4.5 m") | 3.9 to 5.1 m: about 4.0 m north of the leg's turnout, 5.0 m south of it; mean 4.45. Built 4.5 |
| Five crossovers | Five tagged crossovers and a sixth link, 514137867 (untagged), from the east main's continuation to platform 1's road: counted here as L0 |
| Platform 5 reaches the west main and the leg | Yes, but only through a link the research did not name: 514137866, from platform 4's lead (+216) to the yard line (+278). The east side is a ladder: 1453154556 from the leg's track (+90) to +153, where platform 3's and platform 4's roads part |
| Yard line 6 to 10 m east of the leg | 4.5 to 10 m |
| A rebuild needs the fans moved and empty workings that reverse ("yard beside the platforms") | Neither: the yard line runs through to D, so a rake runs straight up it; the south fan stays |

**What is built** (with `ernakulam_chord`; `station_overrides/ERS.json` `throat`, made by
`tools/maps/ernakulam_chord.py`, laid by `Kerala._mapped_throat`). Chainages are the mapped
ones (to 0.1 m); the tracks are laid straight and parallel where the mapped ones wander.

| Track | Game | Mapped | Lateral | Off the map |
|---|---|---|---:|---:|
| West main, into platform 1's road | `ERS_XLD2..0`, from -240 to +177.6 | 743768356 | 0 | 0.85 m |
| East main, into the through line | `ERS_XLU4..0`, -240 to +89.6 | 747371312, 1453149442 | -4.5 | 0.81 m |
| The leg's track, to platform 2 and the ladder | `ERS_XLA2..0`, -53.1 to +89.7 | 1453149440 | -9.8 | 0.39 m |
| Ladder to platforms 3, 4 and the yard line | `ERS_LADDER_LU0..3`, turnouts at +153.1, +216.4, +277.5 | 1453154556, 49015817, 514137866 | -9.8 to -42.8 | 2.07 m (platform 3's turnout; the others 0.5 m) |
| Yard line, platform 5's road to D | `ERS_YARD_Y0..4` from -110 to +277.5, then `ERS_DEPOT_LY_LEAD0` to D | 640487681 | -16.2 to -42.8 | 0.79 m in the station; 1.19 m at D, where the game's leg leaves the mapped one |
| The leg | `ERS_KLEAD` from `ERS_KJ` (-53.1 on its own track) | 640487672 | | 1.2 m at the mapped polyline's corners (was 4.3 m) |

| Crossover | From | To | Length (mapped) | Way |
|---|---|---|---:|---|
| `ERS_XOVER_L5` | west main -223.4 | east main -148.6 | 74.7 m (74.7) | 514137862 |
| `ERS_XOVER_L4` | east main -139.3 | the leg's track -53.1 | 86.4 m (86.4) | 640487655 |
| `ERS_XOVER_L3` | west main -95.4 | east main -24.6 | 71.0 m (70.9) | 640487657 |
| `ERS_XOVER_L2` | yard line -90.7 | the leg's track -14.6 | 76.4 m (76.3) | 514137861 |
| `ERS_XOVER_L1` | the leg's track -4.9 | east main +82.9 | 87.9 m (87.8) | 640487660 |
| `ERS_XOVER_L0` | east main +89.6 | platform 1's road +177.6 | 88.2 m (88.2) | 514137867 |

All at 30 km/h; the mains 130, the leg's track 50, the ladder 25, the yard line 30.

- **Roads.** Platform 1 begins at +177.6 (on the west main), the through line at +89.6 (the
  east main runs into it), platform 2 at +89.7, platform 3 at +153.1, platform 4 at +216.4,
  platforms 5 and 6 at +288 (on the yard line; the fork is the game's own, as before). Each
  leaves along the track it begins on and reaches its own lateral over 195 m, or sooner where it
  would swing past it (platform 4 over 89 m, platform 5 over 74 m: both then lie within 0.5 m of
  the mapped roads). Their south ends are untouched.
- **Platforms did not move.** Platforms, berths and benches are centred on a road's middle
  (`berth_clearance.platform_span` and the views). A road that begins later than the builder's
  fan would have begun it ends as much earlier, at a plain joint (`ERS_P1_J` .. `ERS_P5_J`), and
  a stub (`ERS_ROAD1_R` .. `ERS_ROAD5_R`, 54 to 226 m) runs on to the south fan: every road's
  middle is where it was. The southbound starters of roads 1 to 5 stand 54 to 226 m further north
  for it (at the joints, 210 m in); trains stop where they did.
- **Gone:** `ERS_XOVER_L0/L1` as reconstructed (-256 to -73, -460 to -276, 183 m each),
  `ERS_KSTEM`, `ERS_DEPOT_LY_J`, `ERS_KLEAD_LEG`, the fan nodes at -48 (`ERS_LD`, `ERS_LU` are now
  the through line's and platform 2's turnouts) and the ladder turnouts at +90 and +162.
- **The Kottayam line's first 300 m** follow the mapped leg from its own track (they were moved
  4.3 m sideways to leave platform 2's road). They are 1.3 m longer in arc; their chainage is
  scaled (300 m for 301.3) so that D cabin and everything beyond keep chainage and place (D
  cabin's node: 5 cm).
- **The yard at D** hangs from the yard line's own node (`ERS_YARD_N`, -110), not from a turnout
  on the leg's lead; its line is the mapped one throughout.

**What it gives in play.**

| From | Reaches (before) | Reaches (now, as mapped) |
|---|---|---|
| Kottayam leg | platforms 2 to 6 | every road: platform 1 and the through line too |
| Yard at D | platforms 2 to 6, over the leg's first 40 m | every road; platforms 5 and 6 on its own track |
| Platform 1, the through line, northbound | the west main | the west main, the leg, the yard |
| East main, southbound, to platform 1 or the through line | over the west main (-73) | straight on, clear of the west main |

Set together (tested on the interlocking): a yard move from platform 5 or 6 and a Kottayam train
either way; an arrival from the north into platforms 2 to 5 and a departure from the through
line; an arrival into the through line and a departure from platform 1. Departures from
platforms 2 to 5 for the north take 86 m, 9 m and 75 m of crossover and main where they ran
228 m against the east main and a 183 m crossover.

**Still departs from the map.**

| What | Game | Mapped |
|---|---|---|
| The through line and platform 2's road north of +290 | ease across from their turnouts (+90) over 195 m | run straight for 110 m and 80 m first: up to 3.2 and 2.6 m apart there |
| Platform 3's turnout | 2.07 m east of the mapped node (the ladder is an arc of 326 m radius and a straight at 1 in 5.1, so that nothing turns at a point) | as drawn the ladder bends 9 degrees at the node |
| Platform 6's road | forks from platform 5's at +288 | hangs off the pit spine at +533 and +1,083; not reached from the north at all |
| The yard line beside platform 5 | ends in platform 5's road | runs on (the pit line 640552570 leaves it at +342) |
| Siding 514137864, the west siding 640552558, the nine coaching-yard stubs north of platform 6 | not built | mapped |
| The south end, the fans' places, the headshunt | as `docs/yards.md` and `docs/ernakulam-chord.md` | |
| Speeds, signals | the game's | not mapped |

**Elsewhere for it.** `sim/priority_dispatch._highest_platform`: a rake out of a depot takes a
road of its first call's booked platforms first (the planner allows it no other while one is
free; with platform 1 reachable from the yard a rake preferred its own side for good and never
came out). `sim/yard_turn.gd`, `sim/depot_workings.choose`: the yard road is kept for a rake
while it changes ends (a hauled rake on platform 1 turned for the one road that holds it, lost it
during the run-round and ran empty to Thrissur). `tools/maps/yards.py`: the pit lines are 12 and
10 m longer (708.4, 665.0 m: platform 6's road clears them sooner); the yard's lead and the
headshunt leave their turnouts without a corner.

**Tests:** `tests/test_ernakulam_throat.gd` (positions against the mapped points, spacing, every
crossover's place and length, how every set of points faces, what reaches what, moves set
together, platforms where they were, nothing turning at a point, today's railway without it, and
a play proof). Plots: `docs/ernakulam-north-throat-built.png` (red the game's track, green the
mapped running lines, purple the yard's, orange the crossovers; sideways stretched eight times).

**For the main PC, by eye** (nothing was seen rendered): the throat from -240 to +290 (four
tracks 4.5, 5.3 and 6.4 m apart where there were two 14 m apart: overhead masts and portals
between them, signal posts, the ballast shoulders); platform ends against the turnouts at +153 to
+288; the leg's first 300 m (moved up to 4.3 m west) and the yard line beside it (up to 2.8 m);
scenery that stood between the old mains (-460 to -48) or on the old ladder (+0 to +290 east of
platform 2). The dispatcher's map (`game/dispatch_plan_map.gd`, not edited) folds short tracks
laid at an angle when it spreads them (`ERS_LADDER_LU3`, 10.6 m, by 170 degrees at any scale;
the ladder and yard line by up to 115 degrees at the widest): those edges carry `oblique` so that
it can draw them from node to node as it does a track between two lines (`across`).

## The research (6 December, before the rebuild)

The question after Kayamkulam (`docs/kayamkulam-junction.md`): are Ernakulam's junctions laid
like the real ones? They were re-laid on the mapped track on 5 December
(`docs/ernakulam-chord.md`, `tools/maps/ernakulam_chord.py`); this checks that work against the
map and looks at how the station's roads are shared between the lines. Research only; nothing
is changed. A change here is a layout change (a re-made day).

**Short answer.**
- **The Kottayam leg, the chord and D cabin are right.** Unlike Kayamkulam, the real Kottayam
  line *does* come into Ernakulam Jn on a **single** line (the leg), and the game's leg, chord
  turnouts, chord crossover and D cabin's west end all lie on the mapped track, within about
  1 m (3 m at worst) of it, with the mapped topology.
- **Ernakulam Jn's north throat is simplified.** The real leg ends on its own approach track
  to platforms 2-5, which the east main joins by a crossover, and a further crossover takes it
  on to the through line and platform 1. The game joins the leg directly onto the east main
  5 m outside the station and lays the throat as the standard two-crossover ladder, 14 m wide
  where the real mains are 4.5 m apart. In play: **Kottayam trains cannot reach platform 1 or
  the through line**, and some moves that run side by side on the real throat cross in the
  game's.
- **The yard line is simplified**: the real one is a separate track (platform 5's road, running
  on to the marshalling yard at D); the game hangs it off the leg's lead.

**Source.** OpenStreetMap only: the Geofabrik Southern Zone extract of 6 October 2026
(`.local/kerala-route/rails.json`, and the same ways read from the pbf,
`.local/junctions/rails-osm.json`, identical to 0.000 m), © OpenStreetMap contributors, ODbL. The
generator used the 1 October extract (`ernakulam_chord.py`); the way and node ids are the same.
Not checked against imagery or a railway diagram. The game's track is the shipped day's
(`Times.load_state(...states[0]).world`, headless, `.local/junctions/probe.gd`). Distances
between the two: `.local/junctions/match.mjs` (each game track sampled every 10 m against the
nearest mapped track). Which roads a train reaches: `.local/junctions/reach.mjs` (a search
through the track without reversing, on the map and on the game's track, the latter honouring
each edge's allowed direction).

Frame: the game's coast chainage (0 is 744 m north of Ernakulam Jn's station node, negative
further north, positive south) and lateral (positive west; Ernakulam Jn's platform 1 road at
0). Left-hand running: southbound trains use the east main, northbound the west.

![Ernakulam Jn and the junctions north of it](ernakulam-junction-mapped.png)

South to north left to right, sideways stretched eight times, west up. Thick green: mapped
running lines. Orange: crossovers. Blue: sidings. Purple: yard roads. Grey outlines:
platforms. Yellow dots: mapped switches. Thin red: the game's tracks, white squares at its
nodes. Ticks: metres north of Ernakulam Jn's station node. The steep curves at the right are the
leg (leaving about 800 m north) and the chord's two tracks (leaving 1.45 and 1.65 km north)
turning east and back south-east.

![Ernakulam Jn's north throat](ernakulam-north-throat-mapped.png)

The north throat close up (sideways stretched eight times; dotted lines at 0, -4.5, -9.8 and
-14.1 m).

![Ernakulam Jn, C and D in plan](ernakulam-triangle-plan.png)

In plan, true scale (scale bar 500 m), north up: Ernakulam Jn at the bottom, C (the chord's
junctions on the main line) at the left, D cabin and the marshalling yard at the right.

## What is mapped

**North of the station, four tracks come in** (west to east): the west main (743768356), the
east main (747371312), the Kottayam leg (640487672, single, 1,107 m to D) and the yard line
(640487681, `service=yard`, from the marshalling yard at D; it is platform 5's road in the
station and runs on south to a headshunt). The mains are 4.1-4.9 m apart.

**The north throat** (chainage -224 to +178), five crossovers:

| Way | From | To | What it does |
|---|---|---|---|
| 514137862 | west main, -224 | east main, -149 | south on the west main to the east; north from the east main to the west |
| 640487655 | east main, -140 | the leg's track, -53 | the east main into platforms 2-5's approach (1453149440) |
| 640487657 | west main, -95 | the east main's continuation, -25 | the through line and platform 1 to the west main |
| 514137861 | yard line, -91 | the leg's track, -15 | the yard line to platforms 2-5's approach |
| 640487660 | the leg's track, -5 | the east main's continuation, +83 | the leg to the through line and platform 1 |

- **The leg's turnout** (node 6033674355, -53.1, lateral -9.8) is not on a main line: it is the
  start of 1453149440, the approach to platforms 2-5, which the east main joins at the same
  node through 640487655.
- **The east main runs straight on** (1453149442) to the through line (1311408254) and, through
  514137867, to platform 1's road; the **west main runs straight into platform 1's road**.
- **Roads** (laterals in the station's middle, as `station_overrides/ERS.json` records): PF1 0,
  through line -8.5, PF2 -14.1, PF3 -30.3, PF4 -34.7, PF5 -48.7 (the yard line), PF6 -66.1
  (a yard road off the coaching yard), the coaching yard east of them.
- **South end**: the roads funnel into one track by about +1,205 (461 m south of the station
  node): the coast line south (86689079, `passenger_lines=1`), with the yard line's headshunt
  beside it and the harbour line (827738559) leaving west.

**C (the chord's junctions on the main line, 1.4-1.7 km north of the station node)**: the
chord's southbound track leaves the east main at -909 (640487634); its northbound track joins
the east main at -708 (640487631 + 640487666); crossover 640487629 takes northbound trains from
the east main (-844) to the west main (-913), so they run 136 m north on the east main first.

**D cabin**: the leg and the chord's two tracks meet the double Kottayam line; the leg joins the
chord's (and double line's) Up track through crossover 640487664; crossover 640487670 (Up to
Down) just east of the meeting; the yard line runs into the marshalling yard south of the line.

**What reaches what, mapped** (no reversing; `reach.mjs`):

| From | Reaches |
|---|---|
| Kottayam leg, towards the station | every road: PF1, the through line, PF2-PF6; the line south |
| East main, southbound | every road; the chord towards D |
| Any platform road (PF1-PF6, through line), northbound | the west main, and the leg |
| The line south, northbound | every road but PF6 (as mapped; PF6 joins only the coaching yard's lead) |
| The double line at D, westbound (either track) | the leg and the chord's northbound track (and its southbound one, against its direction) |

## What the game builds

Measured against the map (`match.mjs`; "off" = largest distance from the nearest mapped track):

| Game | Mapped | Off |
|---|---|---|
| `ERS_KJ` leg turnout, -53.1, on the east main (lateral -14.1) | node 6033674355, -53.1, on the PF2-5 approach (-9.8) | 4.3 m sideways, tapering |
| `ERS_KLEAD` (40 m) + `ERS_KLEAD_LEG` (60 m), 50 km/h | the leg's first 100 m | 1.2-3.2 m |
| `ERS_ERSD_M0`, single, 879.5 m, 65 km/h | leg 640487672 | 3.2 m (mean 0.7) |
| `ERSD_LJOIN` 88 m, 30 km/h, to `ERSD_X664` | crossover 640487664 | 0.6 m |
| `ERSD_XOVER_C` | crossover 640487670 | 0.7 m |
| `ERSD_CDLEAD*`, `ERSD_CULEAD*`, `ERSD_P1/P2` | the chord's tracks and the double line into D | 0.4 m (cabin roads 1.7 m) |
| `ERS_C1J` -909.2 + `ERS_C1LEAD` 80 m, 50 km/h | 640487634's turnout, -909 | 0.5 m |
| `ERSC_ERSD_D_M0/M1`, southbound only, 55 km/h | 640487634 | 0.8 m |
| `ERS_C2J` -708.2 + `ERS_C2LEAD` 80 m | 640487631's turnout, -708 | 1.4 m (lead 4.9 m) |
| `ERSC_ERSD_U_M0`, northbound only, 55 km/h | 640487631 + 640487666 | 1.1 m |
| `ERS_C2XOVER` -844.4 -> -913.1, 30 km/h; `ERN_ERS_D2` both ways | 640487629 | 0.6 m |
| `ERS_DEPOT_LY_LEAD0` from `ERS_DEPOT_LY_J` (-93.1, on the leg's lead), 25 km/h | yard line 640487681 | 2.7 m |
| `ERS_DEPOT_LY_ROAD_1..4` | marshalling yard roads at D | 0.0 m |
| West main `ERN_ERS_U0/U1`, `ERS_XLD*` | 743768356 | 0.1-1.4 m |
| East main `ERN_ERS_D3`, `ERS_XLU0/1` (-708 to -53) | 747371312 | **10.1-10.4 m** (it widens to the PF2 road's lateral, -14.1, by -276; the mapped main stays 4.5 m from the west one to -140) |
| North crossovers `ERS_XOVER_L1` (west -459.6 -> east -276.3), `ERS_XOVER_L0` (east -256.3 -> west -73.0), 30 km/h | 514137862, 640487657, 640487655, 640487660, 514137861 | a different ladder |
| Roads `ERS_P1..P7` at the mapped laterals; fans 792 m from the node | fans at about +90..+180 north, +1,111..+1,205 south | `docs/ernakulam-chord.md` |
| South: both fans' leads merge at `ERS_RM` (+1,736), single on | single from about +1,205 | 530 m |

**What reaches what, game** (`reach.mjs` on the game's track):

| From | Reaches |
|---|---|
| Kottayam leg, towards the station | P2 (PF2), P4-P7 (PF3-PF6), the line south; **not P1 (PF1), not P3 (the through line)** |
| East main, southbound | every road; the chord |
| Every road, northbound | the west main |
| P2, P4-P7, northbound | the leg; **P1 and P3 do not** |
| The line south, northbound | every road |
| D cabin, westbound (either road) | the leg and the chord's northbound track |

## The differences that matter

| | Mapped | Game |
|---|---|---|
| Kottayam line into the station | single leg | single leg (**right**) |
| Where the leg joins | its own approach to PF2-5, which the east main joins by a crossover | the east main itself, 5 m outside the fan |
| Kottayam trains to PF1 and the through line | yes (640487660) | no |
| East main to PF1 and the through line | straight on, not touching the west main | crossover `L0` onto the west main at -73, then the west roads' fan |
| Departures from PF2-5 to the north | 87 m crossover to the east main, 9 m on it, 75 m crossover to the west main | 228 m north on the east main against its direction (`LU` to `XLU1`), then a 183 m crossover |
| Mains just north of the station | 4.5 m apart, five crossovers in 400 m | 14 m apart from -276, two crossovers over 390 m |
| Yard line | its own track: PF5's road through the throat to D | off the leg's lead, 40 m beyond the leg's turnout |
| Chord at C, D cabin | as built | as mapped (**right**) |

**What it costs in play:**

- **Kottayam trains are held to five of seven roads** (PF2-PF6); a rake on PF1 or the through
  line cannot leave for Kottayam or the yard at D without reversing (the game sends it south to
  the reconstructed fan `RK` instead, `docs/ernakulam-chord.md`). On the map every road reaches
  the leg.
- **Southbound coast trains for PF1 or the through line cross onto the west main** at -73 and
  share the west roads' fan with northbound departures from PF1 and the through line; on the map
  they come in on the east main's own continuation and meet a PF1 departure only at PF1's road
  end.
- **Northbound departures from PF2-PF6 hold the east main longer** (228 m against its direction
  plus a 183 m crossover, at 30 km/h), so a southbound coast arrival waits longer behind them than
  it would on the real throat. The same departures and every Kottayam train pass `ERS_LU` and
  `ERS_KJ`, as on the map they pass node 6033674355.
- **Empty rakes to and from the yard at D use the leg's first 40 m and `ERS_KJ`**, so they
  conflict with Kottayam trains; on the map they can run from PF5 straight up the yard line.
- **Speeds**: the game's throat crossovers and `ERSD_LJOIN` are 30 km/h, the leg's lead 50, the
  leg 65, the chord 55, the yard 25. The map has no speeds; not checked.
- The leg, the chord and D cabin cost nothing the real ones would not: the chord's northbound
  trains run 136 m against the east main's direction before crossing (`ERN_ERS_D2`, both ways),
  as mapped.

## If it is rebuilt

Only the north throat (and the yard line's start) would change; the leg, the chord and D cabin
stay.

- Lay the mains at their mapped spacing up to the throat, and the five mapped crossovers in
  place of `ERS_XOVER_L0/L1`. The leg's turnout moves off the east main onto a separate approach
  track to the PF2-PF6 ladder (1453149440, lateral -9.8), which the east main joins at -140
  (640487655); the east main runs straight on to the through line and PF1 (1453149442,
  514137867); 640487660 links the leg's track to them.
- The yard line as PF5's road running on north to D (with 514137861), instead of a turnout on
  the leg's lead. This is the "yard beside the platforms" case that the game cannot work yet
  (`docs/rest-of-map.md`, "Yards beside the platforms"): a road hung off a station road needs
  empty workings that reverse.
- Ernakulam Jn's fans at their mapped places (the north one 140-230 m and the south one
  330-425 m nearer the station node), which `docs/ernakulam-chord.md` already lists, would come
  with it: today both stand 792 m from the node so that the game's ladder fits.
- Tools: `tools/maps/ernakulam_chord.py` (`ers_override`, the links) and `branch_common.py`
  already take mapped ways; the station pattern in `sim/layouts/kerala_coast.gd` has no throat
  with a separate approach track, so the throat would need a mapped-links block like D cabin's
  (`links` in `lines/ernakulam_chord.json`). It moves every service that calls at Ernakulam Jn,
  so it is a new day, not an exact change.

## Not known

- Signalling and the routes each signal sets; which pairs of moves the real throat lets run at
  once depends on it, so the conflicts above are what the track allows, not what the
  interlocking does.
- Speeds over the leg, the chord, the crossovers and the throat.
- Which platforms each line's trains use in practice (the map gives roads, not working).
- Whether PF6 really has no link to the south line (the map joins it only to the coaching yard's
  lead), and whether the harbour line (827738559) carries any trains (not built).
- Whether the map is current: the extract is two months old and unverified against imagery.
