# Shoranur: the mapped junctions against the game's (6 December 2026)

The question, after Kayamkulam (`docs/kayamkulam-junction.md`): are the junctions at Shoranur laid
like the real ones? This is research only; nothing in the game is changed. A change here is a
layout change (a re-made day). `docs/shoranur-junction.md` is the generator's own account of
how Shoranur was built on 5 December; this file checks that build against the map, junction by
junction, and says what each difference costs in play.

**Source.** OpenStreetMap only (© OpenStreetMap contributors, ODbL): the Geofabrik Southern Zone
extract of 6 October 2026 (`southern-zone-261006.osm.pbf`), as read into `.local/north/rails.json`
(railway ways with node ids, lat 9.89-11.56). Not checked against imagery, a signalling diagram
or a working timetable. Game track: the shipped day (`Times.load_state(...states[0]).world`),
dumped headless by `.local/srr-research/probe.gd` and `dump_edges.gd`. Positions are metres along
the mapped Down main from the Shoranur station node (east, towards Thrissur, is +) and metres
sideways (+ south). For the game, "from SRR" is coast chainage minus -106033.0.

![Plan: mapped track and the game's](shoranur-junction-plan.png)

Plan, north up, the whole triangle and the branch. Thick colours: the map (green running lines,
blue the Nilambur branch, orange crossovers, purple/violet sidings and yard). Thin lines on top:
the game (white; red = a single-line section).

![The station: mapped track and the game's](shoranur-junction-yard.png)

The station from -1350 to +1000 m, sideways stretched seven times, north up. Grey outlines are
the mapped platforms (PF2-PF4; PF1 is the thin outline at the top).

## Verdicts

| Junction (game) | Verdict | In one line |
|---|---|---|
| Shoranur east end: `SRR_RM`, `SRR_PJ`, `SRR_PS`/`SRR_PLEAD`, the Thrissur leg `SRR_SRRB_M0` | **simplified** | the two single legs are right; the map feeds each leg from its own side of the yard, the game feeds both through one 58 m piece |
| Nilambur: `SRR_NS`, `SRR_NLEAD`, `SRR_NJ`, `SRR_NSTEM` | **wrong** | the real branch is its own track from platform 1; the game hangs it off the Kozhikode Down main 1.1 km out |
| B cabin: `SRRB_LM`, `SRRB_LO`, `SRRB_TLU0`/`TLD0`, `SRRB_XOVER_L0` | **right** | every connection as mapped, within a metre |
| A cabin (E): `SRRA_LM`, `SRRA_LO`, `SRRA_XOVER_L0`; the chord `SRRB_SRRA_D0`/`U0` | **right** | as mapped; only the speeds are unverified |
| The station's roads | **simplified** | real roads are grouped by line (branch north, Down main middle, Up main south); the game's all reach everything through two throats |

## The station: what is mapped

Seven platform faces on four mapped platforms (`railway=platform` ways "Platform-1" to "-4"),
read across the station node, north to south:

| Mapped way | Sideways | Ends | Faces | Leads to |
|---|---:|---|---|---|
| 57373433 (`usage=branch`, maxspeed 65) | -53.8 | starts at +425 (the yard's east end) | PF1 (side platform, station building north of it) | **west: the Nilambur branch**; east: way 635768011 to the Palakkad leg feed |
| 514576193 (siding) | -48.8 | both ends on the branch (+421, -269) | PF2 north face | the branch only |
| 48504974 (siding) | -19.9 | dead end at -275; east end +517 | PF2 south face | east: Palakkad leg feed; west: via 635768026 onto 514576190 |
| 514576190 (siding) | -14.7 | Down main at -413 and +463 | PF3 north face | the Down main, both ends |
| 331726226 (Down main) | 0 | -451 .. the east split at +597 | PF3 south face | Kozhikode Down line; both legs |
| 827738572 (Up main) | +6.3 | -354 .. +585 | PF4 north face | Kozhikode Up line; **the Thrissur leg only** |
| 635768033 (siding) | +23.4 | Up main at -415 and +498 | PF4 south face | the Up main, both ends |

Beyond these, goods and coaching roads to +52 m and a west yard. (`docs/shoranur-junction.md`
names 635768036 as the PF4 south road; on this extract that way is a 182 m stub off the Up main,
and the through road facing PF4 is 635768033.)

The map thus groups the roads by line: **the branch and PF2's north road for Nilambur, the north
roads and the Down main for the Palakkad leg, the Up main and the Down main for the Thrissur
leg.** Which trains really use which platform is not on the map (see "Not known").

**The game** has six platform roads on the coast axis (`station_overrides/SRR.json`): `SRR_P1`
Down main (-5.3), `SRR_P2` Up main (0), `SRR_P4` -17.8, `SRR_P6` -23.1, `SRR_P8` -54.8 (PF1 and
PF2's north face made one road, laddered off the Down side at `SRR_LD1`/`SRR_RD1`), `SRR_P5`
+17.8 (Up side); four storage roads. Every road reaches both ends through the station's two
throats. The day books (audit): Kozhikode-Thrissur trains on P1/P2 (73 calls), Palakkad starts on
P4, **Nilambur starts on P5** (the Up-side loop, the furthest road from the real branch) and
arrivals on P1; `SRR_P8`, the branch's own road, is no service's booked road (five trains that start from the west fan, L131, L199, L133, L137 and one more, are booked on `SRR_P4` and in fact stand on `SRR_P8`: the day's `depot_start` records).

## East end: the Thrissur and Palakkad legs

### Mapped

- The Down main ends at **the split, node 5996298187 (+597)**: way 635768015 runs on to the
  Thrissur leg (91 m), way 1180723011 curves north to the Palakkad leg (172 m).
- **The Up main does not meet the Down main.** It runs on as 827738581/827738582 and joins the
  Thrissur leg at **node 5996987799 (+688)**: from there the leg is single (635768027,
  `passenger_lines=1`, 537 m to B cabin). The only link between the mains here is crossover
  635768018 (Up main +507 to Down main +585).
- **The north roads have their own feed to the Palakkad leg**: from the east end of the PF1 road
  (635768011) and of PF2's south road (node 5996297965, +517), ways 1316519429 and 1316519436 run
  to **node 5996987806 (+736, 77 m north)**, where they meet 1180723011 from the split; from there
  the leg is single (827738579). Crossover 635768016 links the Down main (+478) into that feed.
- So each leg starts where two tracks meet: Down main and Up main for Thrissur, Down main and the
  north roads for Palakkad. The only track both legs share is the Down main up to the split.

### The game

All roads converge on the fans at +440, two 100 m leads (`SRR_RLEAD_D` 60 km/h, `SRR_RLEAD_U`
110 km/h) meet at `SRR_RM` (+540), a 58 m stem (`SRR_PSTEM`, 80 km/h) runs to `SRR_PJ` (+597.8,
on the mapped split within 0.7 m), and from there both legs are single: `SRR_SRRB_M0` (626 m,
80 km/h) to B cabin, `SRR_PLEAD` (40 m, 60) + `SRR_SRRA_M0_C0` (230 m, 70) + `SRR_SRRA_M0`
(599 m, 110) to A cabin. The legs' tracks lie on the mapped ones (`docs/shoranur-junction.md`).

### The differences that matter

| | Mapped | Game |
|---|---|---|
| Thrissur leg and Palakkad leg moves at once | yes: Up main to Thrissur with north roads to Palakkad; or Down main to one leg with the other leg's own feed | **no**: every move on either leg passes `SRR_RM`-`SRR_PJ` |
| Single track | from +688 (Thrissur) and +736 (Palakkad) | from +597.8 (both) |
| Roads to Palakkad | Down main, PF1, PF2 south road (Up side only across the Down main) | every road equally |
| Roads to Thrissur | Up main, Down main (and the PF4/PF3 loops through them) | every road equally |

**What it costs.** The legs themselves are single on the map too, so the real constraint (one
train at a time on each leg) is faithfully there and is most of Shoranur's waiting (the audit's
`SRR_single` and `SRR_SRRB_M0` waits). The simplification adds conflicts between the two legs. In
the shipped day's audit they are few, because the day was planned around them: cross-leg waits
at `SRR_PSTEM`/`SRR_RLEAD_*` total about 2.5 minutes (for example M134, the Venad Express to
Thrissur, held 100 s for M141 coming off the Palakkad leg; L206 held 18 s for V011). They grow
with delay and with manual dispatching: a late Palakkad train and a Thrissur train cannot be
taken in or out together, which the real layout allows.

### If it is rebuilt

- Give each leg its own pair of feeds: the Thrissur leg's junction where the Up main meets it
  (+688), the Palakkad leg's where the north roads' feed meets it (+736), the Down main split
  between them at +597, plus the two mapped crossovers (635768018 Up-Down, 635768016 Down-north).
- The builder's single end is "one lead per lane to one node" (`switch_fields.palakkad_line`
  with `single_lead_R`); this needs a new form: two single-leg junctions, each with two trailing
  feeds. The east fans (+440) and the inner ladders would move with it. New day.

## Nilambur

### Mapped

- **The branch is its own track from Shoranur's platform 1.** Way 57373433 starts at the yard's
  east end (+425), is the PF1 road through the station (-54 m), and runs on west **as a separate
  single line, 11-14 m north of the Kozhikode Down track, from -540 to -2,400 m**; it turns north
  from about -2,700 m. It touches no Kozhikode running line anywhere west of -540.
- Links into it: PF2's north road (514576193) is a loop on the branch; siding 1316519430 joins
  it from the PF3 north road (-355 to -293, for trains running east onto the branch); **way
  635768024 (`service=siding`) from the Down main's approach at -457 onto the branch at -538**,
  the one way for a train on the Down main to leave westward for Nilambur; at the east end the
  PF1 road continues (635768011, 1316519429, 1316519436) into the Palakkad leg feed.
- So a Nilambur train at PF1 or PF2 leaves and arrives without touching the Kozhikode line, and
  a Palakkad-Nilambur train runs straight from the Palakkad leg onto PF1 and out on the branch
  (the timetable's 05:30 MEMU). From the Thrissur leg a Nilambur train needs the Down main and the
  -457 link: it crosses the Kozhikode Down line's path inside the station's west throat only.

### The game

`lines/nilambur.json` is a Kottayam-style single junction on the Kozhikode **Down main**: the
station's outer crossover node `SRR_XLD1` (-1027.5), a 60 m stem `SRR_NSTEM` (130 km/h) to the
joint `SRR_NJ` (-1087.5), a 137 m lead `SRR_NLEAD` (60 km/h) to the junction point `SRR_NS`
(-1225.5, 10.6 m north), then the single line `SRR_VDKS_M*`, which follows the mapped branch
(within 7 m) from there on. Between `SRR_NS` and the station the branch's own track is not built.

### The differences that matter

| | Mapped | Game |
|---|---|---|
| Where Nilambur trains leave the station | PF1/PF2 road, straight onto the branch | any road, through the west throat onto the Kozhikode Down main |
| Kozhikode Down main used by a Nilambur train | none (PF1/PF2); a few metres at -451..-457 from the Down main | 60 m stem against the Down direction (from the Up side via the outer crossover), or 305 m from the Down roads |
| A Nilambur departure and a Kozhikode Down arrival at once | yes | no |
| A Nilambur arrival and a Kozhikode Down arrival | independent | they merge at `SRR_NJ`, one after the other |
| Nilambur departure from the booked road `SRR_P5` | (real equivalent would be PF1) | crosses the Kozhikode Up main's throat as well |
| Palakkad-Nilambur through train | east end to PF1 and out, no conflict | east convergence, a platform road, then the whole west throat |
| Line speed at the junction | branch maxspeed 65 (OSM) | 60 km/h lead |

**What it costs.** 16 Nilambur services a day (8 each way) plus the through trains. In the
shipped day's audit: L207 (a Nilambur start) held 132 s for M139 arriving from Kozhikode; L205
(Palakkad to Nilambur) held 96 s for L117 arriving from Kozhikode; L215 held 24 s for M144
arriving off the branch. None of these conflicts exist on the mapped layout. Small in the planned
day; with a late Kozhikode train, Nilambur departures queue behind it, and every Nilambur move
occupies the Kozhikode line's throat.

### If it is rebuilt

- Lay the branch's mapped track from the PF1 road westward (way 57373433), beside the Kozhikode
  line to where the game's Nilambur line already follows it; drop `SRR_NSTEM`/`SRR_NLEAD`/`SRR_NJ`.
- Split `SRR_P8` back into the two mapped roads (PF1 face on the branch, PF2's north loop), with
  the mapped links: 635768024 (Down main approach to branch), 1316519430, and the east end into
  the Palakkad leg feed (which is the east-end rebuild above).
- The Down-side stabling fan was set back 1,510 m to clear the branch junction
  (`depot_setback`); it would be placed anew. New day; Nilambur and Palakkad-Nilambur services
  re-planned.

## B cabin (the Thrissur leg meets the Thrissur-Palakkad double line)

Mapped and game agree; checked node by node:

- The leg (635768027) ends at **node 571782439**, where the west Bharathapuzha bridge track
  (827738583/101821165, south) and the chord's west track (827738577, towards E) meet: a plain
  three-way turnout. Game: `SRRB_LM`, edges `SRR_SRRB_M0` (leg), `SRRB_TLU0` (south, the Up
  line), `SRRB_SRRA_D0` (chord), 0.74 m from the node.
- The chord's east track (827738575) runs straight onto the east bridge (380920567, from node
  3842161530) without touching the leg. Game: `SRRB_LO` to `SRRB_TLD0`/`TLD1` and `SRRB_SRRA_U0`,
  on the mapped nodes within 1 m.
- One crossover south of the bridges, west track to east track, way 380928876 (nodes 6193886627
  to 3842237171). Game: `SRRB_XOVER_L0` from `SRRB_KLU1` to `SRRB_KLD3`, ends within 0.1 m.
- With left-hand running (inferred: the west track carries northbound trains, the east track
  southbound), the map and the game make the same moves: Thrissur to Shoranur straight into the
  leg; Shoranur to Thrissur along the northbound track over the west bridge and across the
  crossover (so it crosses the path of northbound trains, on the map as in the game);
  Thrissur-Palakkad trains on the double line without touching the leg.
- Game only: the cabin's "roads" (`SRRB_P1`/`P2`, 1,040 m at 85 km/h) are the running lines
  beyond the crossover, given platforms so the dispatcher can hold a train there. A mapped stub
  siding off the leg (827738578, at +988) is not built; it carries no through movement.

## A cabin (E: the Palakkad leg meets the double line)

Mapped and game agree:

- The leg (827738579) leaves itself by a 202 m crossover (635768007) and lands on the north track
  (380921196) at **node 5996297904**; the leg's way runs on 115 m beyond to a dead end. Game:
  `SRRA_LM`, edges `SRR_SRRA_M0` (leg), `SRRA_TLD0` (east), `SRRB_SRRA_D0` (chord), on the node
  within 0.02 m.
- One crossover east of it, south track to north track (514576194, 66 m). Game `SRRA_XOVER_L0`,
  within 0.05 m.
- Moves: Shoranur to Palakkad straight onto the eastbound north track; Palakkad to Shoranur
  crosses from the south track to the north track and runs about 50 m against its direction to
  the leg; on the map as in the game.
- The chord (B cabin to E) is double on the map: west track 827738577/827738576/380921196, east
  track 827738575/827738574/380920566. Game `SRRB_SRRA_D0` 799 m, `SRRB_SRRA_U0` 784 m, within
  3.6 m. Right.

## Speeds (not on the map)

OSM tags `maxspeed` only on the branch (65) and two sidings beside it (65). The game's speeds are
the builder's: legs 80 (Thrissur) and 60/70/110 (Palakkad), chord 70, cabin crossovers 30. One
looks optimistic: **`SRR_SRRA_M0` at 110 km/h includes the 202 m crossover 635768007** onto the
main line, which on Indian Railways would normally be taken at turnout speed (30-50 km/h:
inferred, not mapped). The split's curve (1180723011) has a mapped radius of roughly 170-200 m
(three-point estimate), so the 60/70 km/h there is about right.

## Verified, inferred, not known

**Verified from the map:** every way, node and connection named above; the single legs; the
Up main's separate feed to the Thrissur leg; the north roads' separate feed to the Palakkad leg;
the branch as a separate track from PF1 to -2,400 m; B cabin's and E's turnouts and crossovers;
the game's positions against them (from the dumped edges).

**Inferred:** the direction each double-line track carries (left-hand running); which moves can
be made at once (from the track topology, not from signalling); turnout speeds; the play costs
(from the shipped day's audit, `data/timetables/round_the_clock/audit.json`, a planned day).

**Not known:**
- Signalling and the real routes: whether each feed can be set independently, whether
  635768024 (tagged `siding`) is a running connection for passenger trains, and how platform
  faces are numbered against the roads (the map names only the four platforms).
- Which trains really use which platform (research: PF 1-3 mainly starting and terminating
  trains, 4-7 long distance; nothing ties the Nilambur trains to PF1 except the track).
- Whether the map is current: the extract is two months old and unverified against imagery;
  doubling of the triangle's legs was reported sanctioned (research), and a doubled leg would
  change the east end.
- Speeds through any of the turnouts.

## Files

- Pictures: `docs/shoranur-junction-plan.png`, `docs/shoranur-junction-yard.png`, drawn by
  `.local/srr-research/draw.py` (pure Python PNG, the Kayamkulam drawing adapted; frame in
  `ref.py`, game edges from `dump_edges.gd`).
- Way and node tables: `.local/srr-research/axis.py`, `nodes.py`, `transect2.py`.
