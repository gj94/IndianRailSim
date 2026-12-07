# The Ernakulam chord (M4), the Kottayam line's real north end and Ernakulam's real track

Status (5 December 2026, ernakulam-real, branch `rest/branches`): **builds and runs** behind
`Kerala.ernakulam_chord` (off in committed code) on the mapped track. With the switch off the
railway is today's, to the bit (A/B against base5, layout signatures). Tests:
`tests/test_branches.gd`; trial: `tools/trial_new_lines.gd --on=ernakulam_chord`. **Nothing here
has been looked at in pictures: this PC cannot render.**

```
python tools/maps/ernakulam_chord.py plan
# -> lines/ernakulam_chord.json (kottayam_north, coast_north, yards, links, depot_rules),
#    lines/ernakulam_chord_up.json, station_overrides/ERS.json
```
(`KERALA_ROUTE_CACHE` at the main checkout's `.local/kerala-route`; 64-bit Python 3.12 with `-I`.)

**Since 6 December (`next/ersthroat`): Ernakulam Jn's north throat is the mapped one
(`docs/ernakulam-junction.md`, "The north throat rebuilt").** The leg leaves its own mapped
track (lateral -9.8, not platform 2's road at -14.1: its first 300 m are no longer moved 4.3 m
sideways), the yard line is the mapped track from platform 5's road to D (`ERS_YARD_Y0..4`, then
`ERS_DEPOT_LY_LEAD0` from the node `ERS_YARD_N`; no turnout on the leg's lead), and every road
reaches the leg and the yard at D northwards, so no rake goes south to `RK` for want of a way
north. Where this page says otherwise below, it describes 5 December.

## What the map says (OSM, Geofabrik Southern Zone 1 October 2026)

On the game's coast axis (chainage negative north of 0, which is 744 m north of Ernakulam Jn's
station node; lateral positive west). Chainages are those of the re-laid axis (see below).

| Mapped feature | OSM | Coast chainage | Notes |
|---|---|---:|---|
| Kottayam leg leaves Ernakulam Jn's east platform track | way 640487672 | **-53.1** | single, 1,107 m, R about 196 m |
| Chord's southbound track leaves the east (Down) main | way 640487634 | **-909.2** | 1,232 m, R about 199 m |
| Crossover, east (Down) end -> west (Up) end | way 640487629 | **-844.4 -> -913.1** | northbound trains off the chord |
| Chord's northbound track joins the east (Down) main | ways 640487631 + 640487666 | **-708.2** | 1,052 m, R about 193 m |
| Leg and chord meet the double Kottayam line | ways 640487672 / 640487634 / 640487666 end | 884 m east | the chord's tracks continue as the double line |
| The leg joins the chord's Up track | crossover 640487664 | Kottayam 879.5 -> 967.0 | the leg itself runs on into the yard |
| Up -> Down crossover east of the meeting | crossover 640487670 | Kottayam 1,027.0 -> 1,118.7 | |
| Ernakulam D Cabin | node 9924628170 (`ref=ERSD`) | Kottayam 1,581.6 | 68 m south of the line, in the yard |
| The main line north of Ernakulam Jn | Up 743768356/747371313/381192053, Down 747371312/59264622 | -150 .. -4,100 | the Up main is up to 125 m west of the game's old axis at -2,700 |
| Ernakulam Jn's platform roads | 1311408253, 1453149441, 285881585, 49015817, 640487681, 640552573 | | PF1-6 at 0, -14.1, -30.3, -34.7, -48.7, -66.1 (through line 1311408254 at -8.5) |
| The yard line, Ernakulam Jn to the marshalling yard at D | 640487681 (3,005 m) | | PF5's road, north along the leg 6-10 m east of it, into the yard at D |
| The coaching yard | pit lines 640552570, 285881579, stubs 640552579-600 | +0 .. +1,135, -45..-153 | between PF5 and PF6 and north of them, entered from the south throat |
| The marshalling yard at D (south half) | spine 49015814, lead 640487690, roads 640533716-724, 640487692-694 | | about 10 roads either side of the Kottayam line |

Left-hand running: the east track is the Down (southbound) line, the west track the Up.

## What the game builds (`ernakulam_chord` on)

- **The main line north of Ernakulam Jn on the mapped track** (`coast_north`, applied by
  `Kerala._coast_north`): the coast axis from -4,100 to -150 is the mapped Up main (within
  0.91 m, mean 0.05 m; 300 m blends at both ends). The game's Up line is that axis, its Down line
  5.3 m east (the mapped Down main is 4.8-5.5 m east). The old axis (a 2.2 km straight and a
  reconstructed curve round the west stabling fan) was up to 125.3 m off. The new points'
  chainage is their arc length scaled by 0.9959 so that both ends keep theirs: every station,
  section and junction keeps its chainage, Idappally and beyond do not move (test), and Ernakulam
  Town's roads now lie on the mapped mains (within 1.3 m).
- **C: two junctions on plain line** (`plain: true`) on the Down line at the mapped turnouts
  (**-909.2**, **-708.2**) with the mapped crossover (**-844.4 -> -913.1**), now within 1-1.5 m
  of the mapped points (they were 5-7 m off on the old axis). Controlled signals as before.
- **The Kottayam line's north end re-laid** (`kottayam_north`): the leg from Ernakulam Jn's
  Up-side fan (`ERS_KJ` -53.1, as mapped) on the mapped leg to D cabin, then the mapped double
  line; 312.7 m shorter than today's, everything beyond moves 312.7 m along the axis and not at
  all in space (test).
- **Ernakulam Jn's roads at their mapped laterals** (`station_overrides/ERS.json`): seven roads,
  six platform faces with the real platform numbers (PF1 0.0, PF2 -14.1, PF3 -30.3, PF4 -34.7,
  PF5 -48.7, PF6 -66.1) and the through line between PF1 and PF2 (-8.5, no platform). Today's
  six roads are 8 m apart (0 .. -44.5). Both fans stay where they are (792 m from the node):
  the Up-side ladder takes 494 m with the mapped spacing, so PF5 and PF6 are 596 m between their
  ladder nodes (mapped about 600-650 m).
- **D cabin's west end as mapped** (`links`, `Kerala._links`): the chord's two tracks run on
  their mapped tracks to just short of crossover 640487664 and from there in leads that follow
  the mapped double line (`profile`) into the cabin's roads; the leg ends at the crossover's
  leg end (`ERSD_LM`, 0.9 m from the mapped point) and joins the Up track over it
  (`ERSD_LJOIN` to `ERSD_X664`); crossover 640487670 (`ERSD_XOVER_C`, ends within 1.5 m) takes
  the Up track to the Down. The cabin's roads begin 35 m beyond it (427.8 m west of the node,
  948 m long); the east-end crossovers stay.
- **The chord as two one-way lines** on their own mapped tracks: `ernakulam_chord` (slot 6,
  southbound, 1,097 m) and `ernakulam_chord_up` (slot 10, northbound, 917 m), line speed 55.
- **Ernakulam Jn's yard** (`yards`, `Kerala._yard`; below).
- **Ernakulam Town stays the through halt it is**, now on the mapped mains.

## The yard

Real rakes that end at Ernakulam Jn go to the coaching yard east of the station: its pit lines
and stabling roads lie between PF5 and PF6 and north of them, and are entered from the south
throat with a shunting move that reverses on a headshunt (the yard line south of the station,
dead-ended at +1,850). **Since 5 December (`next/yards`, `docs/yards.md`) the coaching yard's
two pit lines and the headshunt are built and worked that way** (`yards/ERS.json`,
`sim/shunt.gd`): locomotive-hauled rakes from the north go into the pit lines, hauled rakes of
northbound services come out of them, and the east side's ladder is re-laid at the yard line's
pitch (PF5 and PF6 from +288 to +1,200). The tracks below are still used by multiple units,
by rakes from the south or for the south, and whenever the headshunt or both pit lines are
taken:

- **The yard line (640487681)** from a turnout on the Kottayam leg's lead (`ERS_DEPOT_LY_J`,
  coast -93.1; the mapped one is crossover 514137861 off the Down main 60 m south), along the
  leg to D: off the mapped yard line by up to 2.8 m in its first 1,000 m (it keeps 6 m from the
  game's leg, which starts 4.3 m east of the mapped leg), then within 0.94 m.
- **Four roads of the marshalling yard's south half at D**: the spine 49015814 (825 m of
  1,673), 640533716 (740 m), 640533722 (695 m), 640487692 (720 m), each cut short where it
  rejoins another road; on the mapped tracks (within 1 m). They are depot roads of Ernakulam Jn
  (group `LY`, `ERS_DEPOT_LY_ROAD_1..4`, exit signals), entered away from the station.
- **Changing ends at the platform** (`sim/yard_turn.gd`): a rake that came in from the north or
  off the Kottayam leg finds the yard behind it; it changes ends where it stands (5 min a
  multiple unit, 15 a run-round) and runs back out to the yard, as real rakes are drawn back.
  Rakes from the south run straight on. Services that start at Ernakulam Jn southbound come out
  of the yard to their platform. Rakes on the west roads (1, 3) cannot reach the leg northwards
  (the station's crossovers lie beyond the leg's turnout) and still go south to the
  reconstructed Kottayam-line fan (`RK`), which also serves northbound starts.
- The reconstructed north fans (`LD` on the real main line, `LU` across the chord) are not built.

Tests: three trains end at Ernakulam Jn (from the north, off the leg, from the south) and stable
on `ERS_DEPOT_LY_*`; a fourth starts there later and comes out of the yard.

## Laid without corners (6 December, `docs/track-kinks.md`)

The chord's two turnout leads north of Ernakulam Jn met the chord's tracks at 20 degrees (the
northbound track) and 3 degrees: they ran out parallel to the main line. Each is now one curve
from the turnout, leaving along the main line, into the chord's track along its own direction
(the northbound lead a 222 m radius, the mapped turnout's). The same at the Kottayam leg's point
(9 degrees), at D cabin's west end (the leads follow the mapped laterals as splines; the leg's
join and the crossover leave along the tracks they join) and for the yard's lead, which hangs
from the turnout cut into the leg's lead. The first 100 to 300 m of the chord's tracks and of the
Kottayam line's re-laid north end were mapped polylines with their corners; eased (by up to
0.6 m). The yard's roads are eased inside; its gates stay as mapped. The line names in the two
files were garbled text ("C–D", "D–C"); restored.

## Still departs from the map

| What | Game | Mapped | By |
|---|---|---|---:|
| Coaching yard beside Ernakulam Jn | the two pit lines (696 and 655 m) and the headshunt (645 m), `docs/yards.md` | pit line 740 m, pit spine 1,150 m, headshunt 555 m, a loop and nine stubs of 46-449 m | see the table in `docs/yards.md` (headshunt 351 m south with the game's fan; the stubs and the loop not built) |
| Ernakulam Jn's north and south fans (where the roads converge) | 792 m from the node both ways; the east side's ladder turnouts at +90, +162, +288 and +1,200, +1,326, +1,398 since `next/yards` | north about +90..+180 (650 m), south about +1,111..+1,205 (370-460 m); the yard line's links +278/+338 and joints +980..+1,135 | fans 140-420 m; the east side's turnouts 10-220 m |
| Its siding 514137864 (3-4.6 m west of the through line) | not built | mapped | too close for the game's tracks |
| Ernakulam Jn's east road the leg leaves | (5 Dec) lateral -14.1 (PF2's road); since 6 Dec the leg's own track, -9.8 | -9.8 | none now |
| The yard turnout | (5 Dec) on the leg's lead, coast -93.1; since 6 Dec the yard line is its own track with crossover 514137861 as mapped | crossover 514137861 between the yard line and the leg's track, -91 .. -15 | none now (the yard line within 0.8 m in the station, 1.2 m at D) |
| The first 80 m of each chord track, 100 m of the leg | a lead on the coast axis | the mapped curve | < 1 m at its ends |
| D cabin's station point | the middle of its roads | the cabin node in the yard | (label only) |
| D cabin's east-end crossovers | at its east fan (Kottayam 2,100-2,350) | 640533735 at about 3,100 | about 0.8 km |
| The marshalling yard's other roads (north half, 6 of the south) | not built | mapped | no goods traffic; their ends are too close for depot roads |
| Ernakulam Town's sidings (640487618 west, 640487624 east) | not built | mapped | would run through the game's platforms there (the real platform faces the east siding) |
| A level crossing at (-1150, -3423) (`data/terrain/level_crossings.json`, rendering) | drawn on the old alignment | none there | the file is not per switch; `game/level_crossing_view.gd` needs to skip crossings with no track (not edited here) |

## Data

- `lines/ernakulam_chord.json`: slot 6, `requires ["", "kottayam"]`, `companions
  ["ernakulam_chord_up"]`, the one-way section ERS -> ERSD, junctions `[plain at C (tag C1), road
  into ERSD_LD (tag CD, with `profile`)]`, `mapped`, `kottayam_north`, `coast_north`, `yards`,
  `links`, `depot_rules` (ERS: no `LU`, no `LD`; exits `LY`, `RK`), `reconstruction`.
- `lines/ernakulam_chord_up.json`: slot 10, junctions `[plain at C (tag C2) with the crossover and
  the both-ways piece, road into ERSD_LU (tag CU, with `profile`)]`.
- `station_overrides/ERS.json` (`applies_with: ernakulam_chord`): the roads, `yard_half_L/R` and
  `yard_half_fixed` 792.
- Heights: SRTM-derived, pinned to both lines; the re-laid coast axis takes the old axis' height
  at the same chainage; the yard the Kottayam axis' height abreast.
- Scenery: no new root. The tiles (`kerala_north`, `kerala_inland`, `kerala_coast`) hold every
  OSM feature within 1.7-1.8 km of the lines, independent of where the game lays its track, so
  the re-laid line (at most 125 m from the old one) runs through features already there; OSM has
  no buildings on the real formation. Not visually checked.

Sources: OpenStreetMap contributors (ODbL 1.0), Geofabrik Southern Zone extract of 1 October
2026; SRTM GL1 (NASA/USGS, public domain); the user's route research (`station-layouts.md`) and
`C:\w\shared\research\stations.md` section D; Wikipedia, Ernakulam Junction railway station (six
platforms); Deccan Chronicle 17 Sep 2021 (marshalling yard 10 lines, coaching depot 8).
