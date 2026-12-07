# Kayamkulam Junction on its mapped track (6 December 2026)

The user, looking at the dispatcher's map: "Is this how the real world line joins the
mainline? Both tracks into side?" It was not. The research (main PC, 6 December) found the
station wrong; this is what the map shows when read again on the other PC, what is built now
(`next/kayamkulam`), and where it departs from the map.

**Source.** OpenStreetMap, Geofabrik Southern Zone extract of 1 October 2026
(`southern-zone-261001.osm.pbf`; the research used the 6 October extract). © OpenStreetMap
contributors, ODbL. The only source: not checked against imagery or a railway diagram.
`tools/maps/kayamkulam_junction.py --extract` writes the railway ways round the station to
`.local/kyj/rails.json`; without the flag it writes `station_overrides/KYJ.json`.

Positions below are metres **south** of the station node along the coast axis (north is
negative); laterals are metres from the axis, **west positive**. The axis runs along the
Kottayam line's west track through the platforms.

![Before](kayamkulam-junction-before.png)
![Built](kayamkulam-junction-built.png)

Grey: the mapped track and platform outlines. Colour: the laid track (green running lines,
yellow platform roads, orange crossovers and turnouts, purple stabling). `tools/dump_station_tracks.gd`
and `tools/maps/draw_station_plan.py` draw these for any station.
(`kayamkulam-junction-mapped.png` is the research's drawing, in a straight frame.)

## What the map shows

Kayamkulam has **four through roads, a pair for each line, and a loop**: five platform faces.

| Road | Mapped way | At the platforms | Platform face | Straight on to the north | Straight on to the south |
|---|---|---:|---|---|---|
| coast, west | 661604977 | +18.7 m | west side (platform 1) | the coast line's west (Up) track | ends on the next road at +268 |
| coast, east | 827739544 | +14.1 m | island, west face (platform 2) | the coast line's east (Down) track | the Kollam line's west (Up) track |
| Kottayam, west | 661604985 | 0 | island, east face (platform 3) | the Kottayam line's west (Up) track | the Kollam line's east (Down) track |
| Kottayam, east | 520212088 | -5.5 m | east island, west face (platform 4) | the Kottayam line's east (Down) track | ends on the road before at +331 |
| loop | 640935828 | -19.5 m | east island, east face (platform 5) | off the road before at -820 | back onto it at +175 |

- **Platforms** (`railway=platform` areas): west of the west road, -472 to +121 (593 m); the
  island between the pairs, -467 to +121 (588 m); an island between the Kottayam pair's east
  road and the loop, -576 to +63 (639 m).
- **North of the platforms, seven crossovers** (their two ends):
  N1 -690 / -613 coast east road to coast west road; N2 -812 / -724 Kottayam west road to coast
  east road; N3 -893 / -829 Kottayam west to Kottayam east; N4 -978 / -904 coast Down line to
  Kottayam Up line; N5 -1035 / -942 Kottayam Down line to Kottayam Up line; N6 -1072 / -987
  coast Up line to coast Down line; N7 -1296 / -1217 the same, further out. With them every
  road is reached from, and leads to, both tracks of both lines.
- **South of the platforms**: the west pair closes to one track at +268, the east pair at +331;
  two crossovers between the Kollam line's two tracks, S8 +282 / +381 and S9 +393 / +484.
- **The Kottayam line** runs in from the north-east as a double line of its own; its two
  tracks are 5 m apart at -1142 and run straight into the east pair. It is **not** reduced to
  one track anywhere.
- Also mapped, **not built**: a goods loop east of the loop (520212087), a 180 m stub north of
  it (827854367), a 290 m stub south of the west road (827738562, to a buffer stop), and 76 m
  of the Kottayam east road beyond its turnout (to a buffer stop).

### Against the research

The research's reading holds: four through roads in two pairs, the Kottayam line double all
the way in, the crossovers where it put them. Where this reading differs:

- **Seven crossovers north of the platforms, not eight** (the research's own list names
  seven; the eighth switch pair there is the loop's north turnout at -820), **and two south**
  besides the two turnouts that close the pairs (the research: "three crossovers").
- **The east platform is an island, and the "siding" beside it is the fifth platform road**
  (the loop: both ends on the Kottayam east road, a platform face along its length). The
  research had a side platform with a siding beyond it.
- **The pairs are 14.1 m apart along the platforms** (inner road to inner road); the research's
  "11 to 15" is right, 11.7 to 12.5 being the spacing at the platform ends where the Kottayam
  pair has begun to curve.
- **The west road is drawn with five points in 2.4 km.** Between -266 and +189 the map's
  straight line brings it within 1.9 m of the next road, which cannot be: it is built parallel
  to its neighbour there (4.6 m, the spacing where both are drawn with care).
- **Which platform is which** stays unsettled: the map's `ref` tags are "2;3" on both the west
  platform and the island, and "4;5" on the east island. The override numbers the faces 1 to 5
  from west to east (`platform_numbers`), which fits the island's "2;3" and the east island's "4;5".
- The 1 October extract, not the 6 October one. The R101 station's five road positions (from
  the 6 October extract) are these five tracks: within 0.6 m, the loop 2 m.

## What was wrong (the R101 station, still built with the further lines off)

- Five roads on the standard pattern (three Down-side, two Up-side) with a fan and the
  standard pair of crossovers at each end, 620 m either side of the station node.
- The Kottayam line's two tracks merged 100 m short of the junction into **a single lead of
  188 m** at 60 km/h onto the coast line's Down track only, 486 m beyond the fans, then a 60 m
  stem and the 30 km/h crossovers: one Kottayam train at a time, each departure across the
  coast line's throat.
- The last 990 m of the Kottayam line was a reconstructed curve up to 144 m from the mapped track.

## What is built (`Kerala.kayamkulam_junction`, on with the further lines)

`data/routes/kerala_coast/station_overrides/KYJ.json` (written by
`tools/maps/kayamkulam_junction.py`; never by hand) carries the station's **plan** and the
Kottayam line's re-laid south end. The switch is on by default; `TRAIN_GAME_TODAYS_RAILWAY=1`
(and `Kerala.todays_railway()`) builds the R101 station, `TRAIN_GAME_OLD_KAYAMKULAM=1` turns
only this off. It needs at least one further line built (the plan is laid by their geometry
rules, `docs/track-kinks.md`); with the switch off the railway is what it was, bit for bit
(the day's pack authored with it off is REPRODUCED against the pack before).

### Roads

Road ids are the game's and stay on the same tracks as before; the lanes changed, so that
each line has a road each way.

| Road | Track | Lane | Platform | Lateral | Length (points to points) | Platform | Holds | Speed |
|---|---|---|---:|---:|---:|---:|---:|---|
| `KYJ_P5` | coast west | U | 1 | +18.7 | 733 m (-613 to +121) | 593 m | 583 m | line speed |
| `KYJ_P2` | coast east | D | 2 | +14.1 | 957 m (-690 to +268) | 588 m | 578 m | line speed |
| `KYJ_P1` | Kottayam west | U | 3 | 0.0 | 1,143 m (-812 to +331) | 588 m | 578 m | line speed |
| `KYJ_P3` | Kottayam east | D | 4 | -5.5 | 995 m (-820 to +175) | 639 m | 629 m | line speed |
| `KYJ_P4` | loop | D | 5 | -19.5 | 997 m (-820 to +175) | 639 m | 629 m | 30 km/h |

Each road's platform is where it is mapped (`platform_span` on the edge, read by
`sim/berth_clearance.gd`; elsewhere a platform is the middle of its road). A road carries
`serves` (`""` the coast pair, `"kottayam"` the east pair and its loop): the timetable planner
books a train on its own line's pair (`tools/timetables/kerala_overtakes.gd` `_off_line`).

### Tracks, crossovers, switches

- Five **tracks**, each one curve through knots on the coast axis (30 m apart, from the mapped
  track smoothed over 20 m): `W1` the coast Up line through road 5 to the south turnout; `W2`
  the coast Down line through road 2 to the Kollam Up line; `E1` the Kottayam Up line through
  road 1 to the Kollam Down line; `E2` the Kottayam Down line through road 3 to its south
  turnout; `LP` the loop. Edges `KYJ_TW1_0..4`, `KYJ_TW2_0..8`, `KYJ_TE1_0..7`, `KYJ_TE2_0..4`
  (the numbers the roads take are left out) and the five roads.
- **Nine crossovers** `KYJ_XOVER_N1..N7`, `S8`, `S9` at 30 km/h, their ends within 1.6 m of the
  mapped switches (nodes `KYJ_N1E`, `N1W`, `N2K`, `N2C`, `N3K`, `N3E`, `N4C`, `N4K`, `N5E`, `N5K`,
  `N6W`, `N6E`, `N7W`, `N7E`, `X8U`, `X8D`, `X9D`, `X9U`); the two south turnouts `KYJ_RU`,
  `KYJ_RD` and the loop's `KYJ_NL`, `KYJ_SL`; `KYJ_SW` is road 5's south end (the platform's end).
  The turnout pieces `KYJ_TW1_4` and `KYJ_TE2_4` are 30 km/h.
- **Clearances** are each switch's own: how far along the track the diverging one is still
  within 4 m, plus 8 m (55 to 115 m; the reconstructed stations' 195 m is their long fans').
  Starters stand 15 m beyond (road 5's south starter at the platform end).
- The station's own lines run on from `KYJ_LD` (-1456), `KYJ_LU` (-1410), `KYJ_RDO` (+450) and
  `KYJ_RUO` (+560).

### The Kottayam line

`kottayam_south` in the same file replaces the line's alignment beyond 111,304 m by the mapped
Up track (way 608429017, 40 m smoothing as the line was made, blended in over the 400 m before
111,700), to the point 1,142 m north of the station node where the mapped pair is 5 m apart.
The line is 94 m longer (112,853 m); nothing before the cut moves. Its two tracks end at
`KYJ_KU` and `KYJ_KD` (a junction `kind: "plan"`), which are the first knots of `E1` and `E2`:
no turnout, no lead. In from Kottayam is straight onto road 3; out to Kottayam is straight off road 1.

### Removed

Edges `KYJ_KLEAD`, `KYJ_KSTEM`, `KYJ_KTURN_D`, `KYJ_KTURN_U`, `KYJ_XOVER_L0/L1/R0/R1`,
`KYJ_XLD0/1`, `KYJ_XLU0/1`, `KYJ_XRD0/1`, `KYJ_XRU0/1`, `KYJ_LADDER_LD0`, `KYJ_LADDER_RD0`;
nodes `KYJ_KJ`, `KYJ_KS`, `KYJ_LD0`, `KYJ_RD0`, `KYJ_XLD0/1`, `KYJ_XLU0/1`, `KYJ_XRD0/1`,
`KYJ_XRU0/1`. (`KYJ_KD`/`KYJ_KU`, `KYJ_LD`/`KYJ_LU` and `KYJ_RD`/`KYJ_RU` are still node names,
for other things: the Kottayam line's ends, the outer nodes, the mapped south turnouts.)

### What it gives in play

- Two Kottayam trains at once, and neither touches the coast pair: in from Kottayam by
  `KYJ_TE2_*` to road 3, out to Kottayam from road 1 by `KYJ_TE1_*`.
- The coast Up train runs straight by road 5 and touches nothing else; the coast Down train
  by road 2 and the south crossover S8.
- `tools/trial_kayamkulam.gd` (native core): an arrival from Kottayam, a departure to
  Kottayam (its rake out of the south stabling fan) and coast trains both ways were all four
  moving inside station limits for 40 s, no event. On the R101 station Kottayam trains took
  the lead one at a time.
- Through roads at line speed: a train via Kottayam is 18 s quicker through the station in
  the planner's reckoning.

## Departures from the map, and why

| | Mapped | Built | Why |
|---|---|---|---|
| Stabling | a goods loop and two stubs | the game's four reconstructed fans, as at every depot station | terminating and starting rakes need them; a yard beside the platforms cannot be worked yet (`docs/rest-of-map.md`, "Yards beside the platforms") |
| Fan junctions | - | the north-east and both south ones where they were (-1805, +1075, +1265); the north-west one 555 m further out (-1630) | it must stand beyond crossover N7 |
| West road, -266 to +189 | a straight line that comes within 1.9 m of the next road | parallel to it at 4.6 m, closing from +121 | the map's line cannot be the track |
| Track spacing | down to 3.6 m where two ways are drawn loosely | at least 4.3 m | trains must pass |
| Mapped track | polylines with corners | curves within 1 m of them (crossover ends within 1.6 m) | `docs/track-kinks.md`: no turn over 1° on a running line |
| Loop ends | a corner 60 m from each turnout | a turnout curve | the same |
| Coast lines beyond the plan | 4.5 m apart | the section's 8.8 m further north (as it was) | the section's own data; not touched |
| Not built | the goods loop, the stubs, 76 m of road 3 beyond its turnout | - | no use to the timetabled trains |
| Speeds, signals | not mapped | line speed on the four through roads, 30 km/h over crossovers and turnouts and on the loop; one starter each way on every road | the game's rules |

## The builder (general, for other stations)

- **Station `plan`** (`Kerala._plan_station`; schema in its header comment): a station's whole
  track as `tracks` (curves through knots, named knots are nodes), `roads` (which piece is
  which platform road, its mapped platform, its starters), `crossovers`, `clearance` per switch
  and `outer` nodes. Given in a station override's `switch_fields`. No fans, ladders or
  standard crossovers are built for such a station.
- **Junction `kind: "plan"`**: a line whose two tracks end at nodes of a station's plan
  (`line_end` on the plan's tracks puts those nodes on the line's own axis).
- **`kottayam_south`** (`Kerala._kottayam_south`): the Kottayam line's alignment beyond a cut
  replaced, as `kottayam_north` does at the other end.
- **`platform_span`** on an edge: `Berth.platform_span` returns it.
- Stabling fans at a planned station go on the side away from the other line's outer node.
- Timetable planner: a road's `serves` (above). Roads without it are chosen as before.

## For the main PC (nothing was seen rendered here)

- **A new day**: the layout signature changed. The pack is re-authored
  (`art/timetables/kerala-round-the-clock.json`, `--check` REPRODUCED); the installed day and
  its checkpoints must be re-made.
- **Rendering data that must follow the track** (none of it is in `data/routes/kerala_coast/`):
  - the level crossing on the Kottayam pair about 190 m short of the station plan (OSM nodes
    5070846785 / 5070846814; the old link ran about 95 m from it), the one further out
    (7867895571 / 572) and the one on the coast pair at -1350 (707728497 / 5070875328), now
    under the plan's `KYJ_TW1_0` / `KYJ_TW2_0`: `tools/maps/build_level_crossings.gd`;
  - scenery tiles along the Kottayam line's last 1.5 km (the track moved up to 144 m, onto the
    mapped formation) and round the north-west stabling fan (555 m further north);
  - `game/station_furniture.gd` keeps its own copy of the platform span rule ("no world
    needed"): benches at Kayamkulam will stand about the middle of each road, not along the
    mapped platform, until it reads the edge's `platform_span`.
- **By eye**: the five roads and three platforms (the east island between road 3 and the loop
  is 14 m wide: both faces are 3.43 m wide in the data); the platform ends against the
  starters; the nine crossovers on the dispatcher's map; the Kottayam pair's curve in; road 5's
  south turnout (147 m) and road 3's (156 m); the overhead line over the short pieces between
  crossovers (9 to 14 m: `KYJ_TW2_2`, `KYJ_TE2_2`, `KYJ_TE1_2`, `KYJ_TE1_6`, `KYJ_TW2_6`).

## Not known

- The platforms' real numbers, and which side the main building stands.
- Signalling, speeds over the crossovers, and whether every mapped crossover is in use.
- Whether the map is current: the extract is two months old and unverified against imagery.
