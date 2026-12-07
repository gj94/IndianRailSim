# The rest of the researched map (other PC, from 4 December 2026)

Branch `route/rest-of-map`, from `route/lines-and-kottayam` at `21ef86f1`. The job, from
`docs/handover-2026-12-04-rest-of-map.md`: build what is researched and not built, each part
behind a layout switch, each leaving the game buildable. The user (4 December, evening): use
several agents to build; research how the ghat really looks and recreate it well; model the
stations on real life.

## Milestones

| # | Part | What it adds |
|---|---|---|
| M0 | Several lines | The layout, the dispatcher's frames and the maps learn any number of lines. Nothing moves: with every new line off, the railway's layout signature and every train's behaviour are what they are today (A/B IDENTICAL) |
| M1 | Shoranur junction | Shoranur yard as it really is; the Palakkad line from Shoranur to Palakkad Jn; the Nilambur branch to Nilambur Road (single line); the triangle chord at B cabin |
| M2 | Palakkad Gap | Palakkad Jn to Coimbatore Jn through the Walayar ghat: two single lines on their own alignments between Kanjikode and Madukarai, real gradients, forest, the elephant limits |
| M3 | Guruvayur branch | Thrissur–Guruvayur (single line, terminus) |
| M4 | Ernakulam chord | C cabin to D cabin, so trains between the north and the Kottayam line need not reverse at Ernakulam Jn |
| M5 | The day | Kerala Round the Clock extended with services on the new lines; trial runs normal and delayed, audit table |

## Inputs on this PC (not committed, `.local`)

- OSM: Geofabrik Southern Zone `southern-zone-261001.osm.pbf` (1 October 2026, MD5
  `ee478a7d5581b887625f8fc792c23fd4`). The 6 October extract the built lines came from is no
  longer served; 1 October is the nearest. User-approved download, 4 December.
- SRTM GL1 (NASA/USGS, public domain) from OpenTopography's public archive: N09E076, N10E075,
  N10E076, N10E077, N11E075, N11E076, N11E077. User-approved, 4 December.
- Map libraries pinned in `tools/maps/requirements.txt`, in `.local/kerala-route/python`.
- `.local/rest/rails.json`: every railway way and station node in (75.55, 9.85)–(77.10, 11.45).
- The user's research: `gj94/route-research-` at `681ff87` (`kozhikode-extension.md` parts 1.4,
  1.5, 3; `station-layouts.md`), cloned in `.local/route-research`.

## What the mapped track says (checked 4 December)

- **Shoranur.** The Kozhikode line enters from the west. The **Nilambur branch leaves the west
  end** beside it, runs alongside for about 1.5 km, then turns north. East of the platforms the
  line runs on about 650 m, then splits: the **Thrissur line** curves south to the Bharathapuzha
  bridge, the **Palakkad line** runs on east. The **chord** is a short curve, about 0.5 km, from
  the Thrissur line about 1 km out (B cabin) to the Palakkad line about 1.5 km east of the
  station. Kozhikode–Palakkad trains run straight through; Thrissur–Palakkad trains use the
  chord or reverse; Kozhikode–Nilambur trains reverse.
- **Walayar ghat.** Two single lines on separate alignments, up to about 2.5 km apart, meeting
  at Walayar and Ettimadai (and at Kanjikode and Madukarai).
- **Ernakulam.** The Kottayam leg leaves the coast line about 0.8 km north of Ernakulam Jn; the
  C cabin chord's two tracks leave about 1.45 and 1.65 km north and all run east to D cabin
  (measured: `docs/ernakulam-chord.md`).
- **Slots** in use: 1 Kottayam, 2 Palakkad, 3 Nilambur, 4 Guruvayur, 5 Shoranur chord, 6 the
  Ernakulam chord's southbound track, 7-9 the ghat's legs, 10 the Ernakulam chord's northbound
  track.

## The several-lines model (M0)

### Axes
- Every line has its own chainage axis in a **slot**: the coast line (with its continuation north
  of Ernakulam) is slot 0, chainage about -197 km to +280 km. Slot k >= 1 starts at
  `base = 400 000 * k` metres; a line's positions are `base .. base + length` (length < 380 km).
- The slot of a position: `0 if s < 380 000 else floor((s + 20 000) / 400 000)`.
- Slots: 1 Kottayam (as today), 2 Palakkad, 3 Nilambur, 4 Guruvayur, 5 Shoranur chord,
  6 Ernakulam chord, 7-9 the ghat's second-line legs (below), 10+ spare.

### Switches
Each new line is behind a static switch on `Kerala` (`sim/layouts/kerala_coast.gd`), like
`north_line` and `branch_lines`: `palakkad_line`, `nilambur_line`, `guruvayur_line`,
`shoranur_chord`, `ernakulam_chord`. A line is built only when the lines it joins are built.
With all of them off the railway is today's, bit for bit.

### Line files (railway-defining, sealed with the day)
`data/routes/kerala_coast/lines/<id>.json`, as `kottayam.json`, plus:
- `slot`; `switch` (the static var's name); `requires` (line ids it joins: `""` is the coast).
- `junctions`: a list. Each joins one end of this line to a station throat on another line:
  `{end: "start"|"end", station, throat: "L"|"R", lane: "D"|"U", stem, other_s, other_lateral,
  heading, tag, single, depot_setback?}`. `tag` names the junction's nodes and is unique per
  line (Kottayam keeps `K`). `single`: the line leaves as a single line (no Down/Up split).
  Junctions on the same throat lane chain outwards (the second starts beyond the first).
- `cabins`: junction cabins inserted into another line where a junction is on plain line
  (Shoranur B cabin, Ernakulam C cabin and D cabin): `{code, name, line, s, yard_half}`. A cabin
  is a block station with only the running lines: signals, crossovers, no platforms, never a
  call. Its position may be moved from the real one where the game's throats need the room;
  say by how much.
- `terminus`: how the far end ends (`buffer` with a depot, or `portal`).
- `splits` (the ghat): `{lane, a, b, slot, diverge_s, converge_s, length_m, alignment,
  chainage, spans, bridges}`. Between stations `a` and `b` the section is an ordinary double
  line to the dispatcher (each track one way), but `lane`'s track follows its own alignment on
  its own slot, joined to the main axis at `diverge_s` and `converge_s`. Bridges and curves of
  that track are on its own axis.
- Stations carry `line`, `class` (`halt`, `roadside`, `large`, `heritage`; see
  `docs/station-buildings.md`), `state` (`KL`/`TN`), `local_name` in the local script
  (Malayalam in Kerala, Tamil in Tamil Nadu) and the Hindi name in `signs`.

### Frames
`sim/line_frames.gd` and its native copy (`RailTrack::frame_seen`) learn several frames. The
Kottayam frame keeps its exact arithmetic (so today's dispatching is unchanged). A position on
any other axis is seen through the shortest path of junction links between the two axes, unfolded
onto the observer's axis: beyond a junction the other line continues the observer's axis.

### M0 as built (rest/core, 4 December): the line file, exactly

The builder is `Kerala._merge_extras` / `_junction` / `_split_lane` / `_terminus`
(`sim/layouts/kerala_coast.gd`); frames are `LineFrames.network` (`sim/line_frames.gd`) and
its native copy `RailTrack::network_seen`. Worked example: `tests/fixtures/lines/*.json`
(made by `make_fixture.mjs`), checked by `tests/test_several_lines.gd`. Decisions where the
plan above left room:

- **File and switch.** `lines/<id>.json`; the switch → file map is `Kerala.EXTRA_LINES`
  (`palakkad_line` → `palakkad.json`, `nilambur_line` → `nilambur.json`, `guruvayur_line`
  → `guruvayur.json`, `shoranur_chord` → `shoranur_chord.json`, `ernakulam_chord` →
  `ernakulam_chord.json`). `switch` in the file is documentation. Every line also needs
  `branch_lines` (the Kottayam line is always there when any further line is).
- **Top level** (as `kottayam.json`): `id`, `name`, `slot` (>= 2, unique), `requires`
  (line ids; `""` the coast, `"kottayam"`; a required line must have a lower slot),
  `length_m`, `alignment` (`[x, height, z]`) and `chainage` (0 .. `length_m`, line-local,
  rising), `stations`, `sections`, `operations.stations` (same order as `stations`),
  `spans`, `bridges`, `signs`, `junctions`, `cabins`, `terminus`, `splits`. All chainages
  in the file are **line-local** (the builder adds `400 000 * slot`), except `other_s` and a
  cabin's `s`, which are local to the line they name (coast chainage for the coast).
- **Stations**: as the Kottayam line's (`code`, `name`, `s`, ...); the builder sets
  `line` = the file's `id`. `km` (the line's own kilometre post at the first station, in
  km) sets the kilometre posts (`km_offset`); default: line chainage / 1000. A line may have
  no stations (a chord between two cabins).
- **Sections**: `{a, b, start, end, tracks, parallel_offset, down_offset, up_offset}`, in
  line order. The first and last section name the junction station (on the other line) as
  `a` / `b`; the builder then starts them at the junction's nodes. Junctions sit on double
  throats only (lane `D`/`U`); the joining line itself may be single (`single: true`).
- **Junctions**: a list of `{end: "start"|"end", station, throat: "L"|"R", lane: "D"|"U",
  stem, other_s, other_lateral, heading, tag, single, depot_setback?}`. `other_s` is where
  the junction point lies on the other line (that line's local chainage) and must be at
  least about 100 m beyond the station's outer crossover plus `stem` (the lead from the stem
  joint to the point is built along the other line's alignment); the line's `alignment` starts (`end: start`) or ends there. **`tag` is unique per
  station** (node names are `<station>_<tag>J/STEM/LEAD/S/TURN_D/TURN_U/D/U`): two lines may
  use the same tag at different stations. Several junctions on one throat lane chain outwards
  in slot order (the second's stem starts at the first's joint). A `single` junction has no
  turnout: the single line starts at the junction point. The frames read `throat` for the
  sense: a line leaving an L throat runs on from the other line against its chainage.
- **Cabins**: `{code, name, line, s, yard_half}`, listed in the file of the line that joins
  there (the chord's). `line` is the host (`""` coast). The cabin is put between the host
  stations either side of it and splits that host section (it must be double); it has the
  section's Down and Up lines as roads 1 and 2, no platform (`passenger_open` false, so a
  train can never be booked to call there), crossovers at both ends, `cabin: true`. It
  needs `yard_half + 245 m` of room each side before the neighbouring stations' throats
  (about 850 m with `yard_half` 600). On the coast north of Ernakulam it inherits `north`.
- **Terminus**: `{kind: "buffer"|"portal", depot?: bool, exits?: [...]}` for the end of the
  line that has no junction (a line with junctions at both ends ignores it). `buffer`: buffer
  stops 300 m beyond the throat, as at the coast's ends; `depot: true` adds the station to
  the depot stations with fans at that throat, `exits` the depot groups with exit signals
  (default the throat's two, e.g. `["RD","RU"]`). `portal`: a boundary portal with
  `Kerala.build(true)`, else buffers. The terminus station needs two roads.
- **Splits**: `{lane, a, b, slot, diverge_s, converge_s, length_m, alignment, chainage,
  spans, bridges}`; `a`/`b` consecutive stations of this line (a section of it, double),
  `diverge_s`/`converge_s` on this line's local chainage, outside both stations' throats.
  `chainage` is 0 .. `length_m` on the split's own axis (base `400 000 * slot`). Blocks:
  station throat to `diverge_s` along the line's alignment, then about 1 km blocks on the
  split's axis, then `converge_s` to the next throat. Edge names stay those of the lane
  (`<a>_<b>_<lane><n>`), nodes `<a>_<b>_<lane>SPLIT0/1` and `..._<lane>S<n>`.
- **Frames.** A railway with any further line carries one frame per axis (lines and
  splits, slot order) `{base, length, slot, net}` (the Kottayam frame keeps `north` and
  `south`). Fewest junction links between the two axes; among several links between the
  same two axes (a line with both ends on one line: Kottayam, a split) the position on the
  line they hang on picks the link: at or beyond the higher link point through it, else
  through the lower (the Kottayam rule, which keeps its arithmetic to the bit). With every
  new switch off the frames are the single Kottayam frame as before.
- **Frames across split legs** (5 December): a split leg carries its host's lane (line B,
  the Down) on its own axis, longer than the host's stretch. The legs' frames carry
  `split: {host, diverge, converge}` and the packed network starts with -2, its last number
  the offset of a group table per host (`LineFrames._pack_groups`, mirrored in
  `RailTrack::network_seen`). A position on a leg, and any position seen from one, is
  compared on the lane's **chain**: host chainage up to the first leg, each leg adding its
  own length instead of the host stretch it replaces (`delta = length - (C - D)`); legs that
  meet at a station (Walayar: C of leg 7 = D of leg 8) chain leg to leg. A host position
  beside a leg (between its D and C: line A, Walayar's Up roads) counts at the leg's nearer
  end (the stretch's middle is a side threshold); a position on another line is brought
  onto the host through the first D. Exact against the track (`tests/test_split_frames.gd`:
  0.00 m on every pair; before: 1.98 km leg 7 <-> host, 1.09 km leg 8 <-> host behind,
  3.05 km leg 9 <-> host behind, 1.96 km leg 7 <-> leg 9, Walayar 22 km). Host positions
  seen from the host stay the identity: the host axis follows line A, so a Down train
  before the ghat sees host positions beyond it up to 3.05 km near (a gap; the chain is
  only used where a leg is involved). **`LineFrames.station_s`**: a `lane_axis` station's
  position for a train on a leg or running the Down way (priority_dispatch's conflict
  ETAs, the overtake solver's stations ahead). Schematic strips draw a leg on its host's
  strip between the stations it joins.
- **Dispatcher.** The single-line exit station and receiving roads see a junction station
  on another axis through the frames, and use the sense on its roads (a single line that
  leaves an L throat, as Nilambur's does, arrives reversed).

### M1/M2 as built (rest/core integration, 4 December)

The Palakkad line (slot 2, splits 7-9), the Nilambur branch (3) and the Shoranur chord (5)
build and run with their switches on, in every combination `requires` allows (palakkad;
nilambur; palakkad+chord; all three). The switches stay off. Tests:
`tests/test_rest_of_map.gd`; trial: `tools/trial_new_lines.gd`. Schema additions the
builder now reads:

- **Station overrides** `station_overrides/<code>.json` (`applies_with`: switch names):
  the station's roads (with `platform_numbers`, `platform_sides`), `yard_half_R`/`_L` (one
  end's fan distance), `register_platforms`, `building_side`, `depots` per switch
  (`build: false` leaves a stabling fan out, `depot_setback`, `exits`). Applied only when a
  named switch builds its line (Shoranur's real yard).
- **Junction `anchor: "fan"`**: the joint `stem` m beyond the station's lane fan node,
  before the crossovers (whose chain then starts at the joint); no stabling change. A
  train that comes in through it may terminate on that lane's roads
  (`depot_workings.terminal_road_compatible`, `fan_leads`).
- **`crossovers`** on a cabin or on a station's operations entry: the ends with Down-Up
  crossovers (default both). B and A cabins have them at their far end only; Walayar has
  none, Kanjikode had them only at its west end until 6 December 2026 (both ends now, docs/palakkad-line-junctions.md; the ghat legs leave and rejoin the main axis
  outside the throats, see docs/palakkad-line.md).
- **Cabins** take their `yard_half` exactly (520 m for SRRA/SRRB: shorter roads leave no
  room to wait and the dispatcher will not route into them). A cabin may stand on a
  further line's axis before its first station (SRRA, between the junction and Mannanur).
- **Per line**: `capacity_loops: false`; `line_speed`/`line_speed_kmh` (and a section's
  `line_speed`) caps the sectional 130/110; `speed_zones` with `limit` are fixed
  restrictions on the line or a split (lanes optional); zones with `variants` are
  **time-of-day limits** (below). Stations' `class` picks the building type.
- **Time-of-day limits** (the ghat's elephant limits): every edge of the zone's axis that
  overlaps it goes in `RailWorld.timed_limits`; `RailWorld.apply_timed_limits()` (each
  step, only when the list is not empty) sets each edge's `speed_limit` to its base
  lowered by the variant in force at the simulated clock (65 km/h 06:00-18:00, 45 km/h
  18:00-06:00) and rebuilds the native mirror, so every train, the look-ahead and the
  route-ahead read it. The layout signature reads `static_limit` (the loosest variant),
  so saves do not depend on the clock. Goods variants (25 km/h) stay data: the sim has no
  goods trains. The 30 km/h court-order `alternatives` are unused.
- (Superseded 5 December, below:) the Palakkad line left Shoranur double and A cabin split it.

### Plain-line junctions, single legs and stations on two axes (rest/core, 5 December)

The user: "as close to real life as we can do ... add support in dispatcher for reversing and
changing parts of the current map". Where the layout rules forced a departure from the mapped
track at Shoranur and Walayar, the builder now holds the real thing (docs/shoranur-junction.md,
docs/palakkad-line.md). Schema additions (all only read with further lines on):

- **Cabin `throat`** (a plain-line junction at the cabin's L end; B and A cabins):
  `{end: "L", leg_lane: "U"|"D", junction_s, lanes: {D: [[s, lateral], ...], U: [...]},
  crossover: {near, far}}`, s on the host's local chainage. The host's single line ends at
  `<code>_LM`, the junction point on `leg_lane`'s first knot; each lane is built through its
  knots (nodes `<code>_K<end><lane><k>`, edges `<code>_T<end><lane><k>`) to the fan; the one
  crossover `<code>_XOVER_L0` joins the leg lane's knot at `near` to the other lane's at
  `far`. No station crossovers at that end. Without a through line the other lane starts at
  the crossover.
- **Cabin `single_before: true`**: the host section from the station before is single (a leg);
  **`roads: {D, U}`**: the cabin roads' laterals (default the section's offsets). A cabin with a
  throat still has 2 x `yard_half` roads (520 m: a train must be able to wait); they are the
  running lines beyond the crossover, and its `s` is their middle.
- **Junction `kind: "through"`**: `{end, station, throat, kind: "through", other_s, leg_lateral}`:
  the line runs on through a cabin's throat, its Down line from the junction point
  (`<code>_LM`, aliased onto this line at `leg_lateral`) and its Up line from the other lane's
  first knot (`<code>_LO`). No turnout of its own; the junction point is a switch (trunk the
  leg lane towards the cabin, normal the through line, reverse the leg). Frames link it like
  any junction (`other_s`, `throat`).
- **Junction on a single end, lane `"M"`** (Shoranur's Palakkad leg): the joint `stem` m beyond
  the station's single-line node `<code>_RM`; the single section on then starts at the joint
  (`_outer(st, "R", "M")`).
- **Station override `switch_fields`**: `{switch: {field: value}}` merged into the station's
  operations entry when that switch builds its line (Shoranur: `yard_half_R` 440,
  `single_lead_R` 100 with `palakkad_line`). **`single_lead_L/R`**: fan to single-line node
  (default 200 m).
- **Section `down_profile`**: `[[s, lateral], ...]` (line-local s): the Down line's lateral
  along the section where it is not a constant spacing (the chord's west track).
- **Station `lane_axis`** (in the operations entry): `{D: {slot, s, ref}}`: that lane's roads,
  fans and ladder stand on another axis (a split's), around point `s` there, offsets measured
  from `ref` (the lane's main road's offset). Walayar's Down roads on line B.
- **Split `station_end` / `station_start`**: the split runs on through that station's lane
  roads (to their near fan) / starts at their far fan (the node aliased onto the split's
  start). `diverge_s`/`converge_s` are then the main-axis points abeam those fans (for the
  frames).
- **Chainages across axes**: a section, block or edge between nodes on different axes uses
  the aliases that bring both onto one axis (`_pair_s`); with every switch off it is the
  old rule.
- **Single-line groups** are unique per leg when several single lines leave one station
  (`SRR_single`, `SRR_SRRA_single`, `SRR_VDKS_single`).
- **Dispatcher**: a single section's exit station is looked for on the section's own axis
  first, then through the frames (`dispatch_planner.gd _exit_station`; only with further lines
  on): unfolded through Shoranur's junction, A cabin had seemed nearer to the Thrissur leg
  than B cabin.

### M3/M4 as built (rest/branches, 5 December)

The Guruvayur branch (slot 4) and the Ernakulam chord (slots 6 and 10) build and run with their
switches on, alone, together and with the three M1/M2 lines (`tests/test_branches.gd`). Details
and the "still departs from the map" tables: `docs/guruvayur-line.md`, `docs/ernakulam-chord.md`.
Schema additions (all inert with the switches off; also in `C:\w\shared\builder-notes.md`):

- **Junction `plain: true`**: a junction on plain line between two stations of the host line,
  at the mapped turnout: `{end, plain, station (names the nodes and is the joining section's
  end), tag, throat (the sense), single: true, lane (host lane), turnout_s, other_s,
  other_lateral, lead_kmh?, crossover?: {lane, s, to_lane, to_s}, both_ways?: [{lane, from,
  to}]}`. The host section's lanes are cut at the turnout and crossover nodes
  (`Kerala._marked_lane`): the piece leading into a junction node has a controlled signal, pieces
  between junction nodes none, `both_ways` pieces are direction 0; the joining line's block into
  the junction is controlled even where the named station is a through halt. A through halt on
  another line named as a single section's `a` no longer puts its road in that line's group.
- **Junction `anchor: "road"`**: a line's track runs into a station's fan node (`<st>_<throat><lane>`)
  through a lead of `other_s`/`other_lateral` (D cabin takes the chord's tracks so).
- **Section `one_way: 1|-1`** (single-track further line): one track of a double line on its own
  axis, signals one way, not in `single_line_sections`; `edge_prefix` names its blocks.
- **`companions`**: line files built with this one (the chord's second track).
- **`depot_rules`** in a line file: `{code: {no_depot, setback, exits}}` merged into the station's
  stabling rules.
- **`kottayam_north`** in `lines/ernakulam_chord.json`: a switched replacement of the Kottayam
  line's first `cut_old` metres (alignment, stations put first, first section, spans, north
  junction); everything beyond moves by `cut_new - cut_old`. The Kottayam junction passes
  `single`, `anchor` and `lead_kmh` through.
- **Station operations `single_lanes`**: the single line at a station end feeds only these lanes.
  A single end's split node now stands 200 m beyond that end's fan (`yard_half_L`/`_R`), as before
  where a station has none.
- **Terminus `buffer_m`** (default 300) and **`stable_in_place`**: rakes that end there stand on
  their road and go to storage after the storage time (`sim/depot_workings.gd`,
  `sim/service_lifecycle.gd`).

### Ernakulam real track (rest/branches, 5 December, ernakulam-real)

The main line north of Ernakulam Jn, Ernakulam Jn's roads, a yard and D cabin's west end on the
mapped track (`docs/ernakulam-chord.md`). Schema additions (inert with the switches off):

- **`coast_north`** in `lines/ernakulam_chord.json` (`Kerala._coast_north`): `{from_s, to_s,
  alignment, chainage}` replaces the continuation's alignment points with chainage from_s..to_s
  (the relay's own chainage keeps both ends, so nothing else moves). `branch_common.coast_axis
  (relay)` gives generators the same axis.
- **Mapped yards** (`yards` in a line file, `Kerala._yard`): `{station, group, name, turn, slot,
  cut: {edge, s, lateral, piece}, nodes: {name: [x, y, z, s, lateral]}, edges: [{id, a, b,
  points, kmh, road?}]}`. Stabling roads on their mapped polylines, hung off a running edge cut
  for the turnout (`Kerala._cut_edge`: the piece at the edge's b end keeps its id). Every edge
  runs from the far end (a) to the near (b): roads are entered running -1, gates are switches
  facing the station. Roads are depots `<station>_DEPOT_<group>_ROAD_<n>` (`mapped: true`);
  `turn: true` lists them in `w.scenery.turn_yards`.
- **Change of ends for the yard** (`sim/yard_turn.gd`, a 3-line hook in `depot_workings.update`):
  a rake whose station has a turn yard behind it changes ends at its platform and works out to
  it. Nothing runs where `turn_yards` is empty.
- **`links`** in a line file (`Kerala._links`, after every track exists): `{cut, slot, s, node,
  piece}` cuts an edge with a new node; `{edge, a, b, kmh}` adds a track; `{crossover, a, b, kmh}`
  a crossover diagonal.
- **Junction `anchor: "road"` with `profile`** (`[[s, lateral], ...]`, host-local): the lead
  follows the mapped lateral; a cut keeps it.
- **Two-sided ends** (6 December, Shoranur, `docs/shoranur-junction.md` "The ends as mapped"):
  station fields `road_ends_L` / `road_ends_R` (road -> `{node, s, link?, clearance?, signal?,
  platform?}`: a platform road that ends on a turnout of its own instead of its ladder's node;
  the edge carries `platform_ends` for `Berth.platform_span`, the station `own_roads` for
  `terminal_road_compatible`); `lead_profiles` / `lead_kmh` (`"RD"`: `[[m from the station,
  lateral], ...]`: the leads of a single end as curves); junction `anchor: "lead"` (the turnout
  cut into a lane's lead of a single end, `stem` from the fan; no stabling fan beyond);
  `anchor: "road"` with `node` (the lead ends on a named node, e.g. a road's own end); `links`
  also `{place, slot, s, lateral, alias?}` (a node, with where it stands on another axis),
  `{edge, ..., profile, slot, free, class}` (a track on a lateral profile whose ends are the
  nodes' laterals; `free` ends run on as another line's track; `class: "running"` for the kink
  survey) and `{switch, normal, reverse}` (which road is which at a turnout a link makes). A cut
  edge's signals stay with the piece that keeps its id, as far from its exit end as they stood.
- **Station operations `yard_half_fixed`**: the station's half length when an override sets its
  fans (Ernakulam Jn with the chord); with `single_lanes: []` a single end feeds no lane (D cabin:
  the leg joins over a link instead).
- **Yards beside the platforms** (Shoranur's roads 9-12, Ernakulam's coaching yard): built
  on 5 December (`next/yards`, `docs/yards.md`: `yards/<code>.json`, `Kerala._shunt_yard`,
  `sim/shunt.gd`). What follows is how it stood before. A road hung inward off a station ladder can only be entered by an arriving
  train; a rake at a platform reaches it only by drawing out onto the throat or a headshunt and
  propelling back, i.e. a second reversal inside the empty working (a stop on the headshunt with
  `reverse: true`, which the dispatcher's road offers and berths would have to accept for depot
  edges). `_cut_edge` and `yards` already build the track; the empty working is what is missing.

### Track without corners (next/kinks, 6 December)

`docs/track-kinks.md` has the survey, the causes and the test. What changed in the rules above:

- **Alignments are eased when merged** (`_ease_alignment`): the corners of the mapped polyline
  that the map tools left near a line's ends (no smoothing over the first 300 m) are spread into
  the curve they stood for. Every further line's axis, the splits, and the `kottayam_north` and
  `coast_north` blocks; ends, heights and chainages kept. A line file's `alignment` is therefore
  not exactly what `Kerala.merged()` and `point()` use near its ends (by up to 0.9 m; 2.2 m at the
  Shoranur chord's A cabin end).
- **Splits**: the split's `diverge_lateral` / `converge_lateral` are the alias laterals of
  `<a>_<b>_<lane>SPLIT0/1` (the section's spacing was used: 3.7 m out at Kanjikode).
- **A block that ends on another axis** (leads, a split's legs, the chord's lines at B and A
  cabins, D cabin's leads) runs into the node itself along the node's own line (`_block_law`): a
  cubic in the lateral over its last 160 m at most. Edges with such a law carry it (`law`);
  `_cut_edge` and the pieces of `_plain` follow it.
- **Profiles** (`down_profile`, a road junction's `profile`) are cubic splines through their knots
  (`_profile_curve`: [s, lateral] -> [s, lateral, slope]), their inner knots eased; **a junction
  throat's lane** is one spline through its knots to the fan, its knots' nodes carrying the
  curve's `slope`, so the mapped crossover leaves along the lane.
- **A lead from a stem** may start up to `stem - 20` m nearer the fan than `stem` (`_toe_back`)
  when it is too short for its lateral and angle: Shoranur's Palakkad junction, 14.0 m.
- **Mapped yards**: an edge's points are eased (`_ease_points`) and hung on its nodes (`_hung`):
  the lead runs into the turnout cut for it, along the edge it is cut into.
- **No sample within 0.5 m of a node** (`END_GAP`) on a railway with further lines.
- All of it is off without further lines: that railway is bit for bit what it was.
- For a new builder (yards, shunting roads): class the roads for the survey by id (`_DEPOT_`,
  `_YARD_`, `_SHUNT`, `_STORAGE` are yard; `XOVER`, `_LADDER_`, `LEAD`, `TURN_`, `_FAN` turnout) or
  set `kink_class` on the edge; `tests/test_track_kinks.gd` then holds them to their class.

### Station plans (next/kayamkulam, 6 December, docs/kayamkulam-junction.md)

Kayamkulam Junction on its mapped track. Inert unless `Kerala.kayamkulam_junction` is on and a
further line is built (`todays_railway()` turns it off; `TRAIN_GAME_OLD_KAYAMKULAM=1` only it).

- **Station `plan`** (`Kerala._plan_station`, the schema is its header comment; given in a station
  override's `switch_fields`): the station's whole track from data, no fans, ladders or standard
  crossovers. `tracks` (each one `_profile_curve` through knots `[s, lateral, node?]`; named knots
  are nodes `<code>_<node>`; `speeds`, `turnout`, `line_end`), `roads` (which piece is
  `<code>_P<n>`, its mapped `platform` extent, its starters' offsets), `crossovers`
  (`<code>_XOVER_<id>`), `clearance` per switch, `outer` {LD, LU, RD, RU}. `_register_plans`
  registers the switches (reverse: the crossover, or the last piece of a track that ends on another).
- **Junction `kind: "plan"`**: a line's two tracks end at plan nodes (`nodes: {D, U}`); the plan's
  `line_end` puts those nodes on the line's own axis with an alias, so the plan's track runs in
  along the line (`_block_law`).
- **`kottayam_south`** (`station_overrides/KYJ.json`, `Kerala._kottayam_south`): the Kottayam
  line's alignment beyond `cut_old` replaced, with its length, south junction and last section's
  end; applied before `kottayam_north`.
- **`platform_span`** on an edge ([from, to], metres along it): `Berth.platform_span` returns it
  (a mapped platform instead of the middle of the road). `game/station_furniture.gd` still has
  its own copy of the old rule.
- A plan's switches carry their own clearance (`switch_clearance`) instead of 195 m.
- `_depot_exit`: at a planned station a stabling fan's side is the one away from the other
  lane's outer node.
- Timetable planner (`tools/timetables/kerala_overtakes.gd` `_off_line`): a road's `serves` (a
  line id, `""` the station's own line) costs 50 when the train belongs on the other pair.
- Tools: `tools/maps/kayamkulam_junction.py` (writes the override), `tools/dump_station_tracks.gd`
  and `tools/maps/draw_station_plan.py` (laid track over mapped track, any station),
  `tools/trial_kayamkulam.gd`, `tools/survey_plan_map_joins.gd --build`.
### Station overrides: a moved axis, a crossover left out, placed storage roads (next/thrissur, 6 December)

Three additions to `station_overrides/<code>.json`, read only when the override applies
(Thrissur's, `docs/punkunnam-junction.md`):

- **`axis_shift: {knots: [[s, metres], ...]}`** (`Kerala._shift_axis`): s from the station point,
  rising. The alignment points of the station's own axis between the first and last knot are
  moved sideways (positive as a road offset) by the amount at their chainage, eased from knot
  to knot (flat at each, so the axis leaves and rejoins itself without a corner). For a station
  whose mapped tracks lie to one side of the surveyed axis (at Thrissur the axis runs on the west
  main to the north throat and on the east main from the platforms on). Chainages, heights and
  every station, section and junction position stay; roads, crossovers, plain line, bridges and
  everything else laid from the axis there move with it. Keep the knots clear of other lines'
  junctions (map tools read the line files' axis, not the moved one) and of curve restrictions.
- **`no_crossover: ["R1"]`**: end, then 0 (inner: other lane to the arriving lane) or 1 (outer):
  that station crossover is not built; its two nodes stay as plain joints (`<code>_X<end><lane><k>`
  keep their names). `crossovers` (the ends that have any) is now taken from an override too.
- **`storage_span: [from, to]`** on a `storage: true` road: where the unconnected road lies,
  from the station point (default -350 to 350).
- A block boundary within 120 m of a curve restriction's end folds the short piece into its
  neighbour at the lower limit (`_plain`): after moving a station's fans or stabling junctions,
  look at the limits of the first blocks beyond (Thrissur's `yard_half_why` and `depots_why`).
### A station end as mapped (next/ersthroat, 6 December)

`docs/ernakulam-junction.md` has what it is used for (Ernakulam Jn's north throat).
- **Station override `throat`** (in `switch_fields`; `Kerala._mapped_throat`): one end of a
  station laid from data in place of the fan, the ladder and the two reconstructed crossovers.
  `{end, nodes: {name: [s, lateral, slope]}, edges: [{id, a, b, kmh, class?}], switches: {node:
  [trunk, normal, reverse]}, roads: {road number: node}, outer: {lane: node}, fan_leads: [lead]}`.
  `slope` is the track's lateral change per metre of chainage through the node; whatever joins
  there leaves along it (the block law of "Track without corners"), so a ladder or a yard line
  laid at an angle has no corner at its turnouts. A junction with `anchor: "fan"` at that end
  finds its joint (`<code>_<tag>J`) among the throat's nodes. An edge with a sloping end carries
  `oblique` (for views that spread tracks sideways from the axis).
- **Roads at such an end** (`Kerala._throat_road`): each begins at its node, leaving along the
  track through it, and reaches its lateral over 195 m (sooner where it is already running
  across faster: 2.7 times the distance to go over the slope). Platforms and berths are centred
  on a road's middle, so a road that begins `d` metres inside the nominal fan ends `d` metres
  short of the far one at a plain joint `<road>_J`, with a stub `<code>_ROAD<n>_<R or L>` beyond.
- **Mapped yard `join`**: a yard (`yards` of a line file) hung from a node that exists, in place
  of `cut`.

### Scenery
`data/routes/kerala_<line>/{elevation,tiles,index.json}`, as `kerala_north`. A tile there
replaces any earlier tile of the same key, so near a junction it must hold every corridor's
features. Rendering data never goes in `data/routes/kerala_coast/`. Researched bridge types go in
`data/terrain/bridge_types.json`.

## Stations on real life

For every new station: the mapped tracks at the station (running lines, loops, sidings, goods
lines, their spacing) from an OSM transect as `tools/maps/station_operations.py` does; platforms
from `railway=platform` ways (which roads they face, their length); platform counts and track
counts from the research and Wikipedia as checks; evidence recorded per road. Junctions with
the real arrangement (which end each line leaves, which side). Real station classes, sheds and
yards where the game can hold them. Where the game cannot hold the real thing, reconstruct and
say so in the line's doc.

## The ghat

The look is researched first (`docs/walayar-ghat.md`): forest type and density, cuttings and
their rock, streams and bridges, elephant underpasses and ramps, the reservoir, the state border,
Kanjikode industry, Madukarai cement works, the climb and the Western Ghats on both sides. Then
recreated from data: both real alignments, the real gradient, land cover from OSM, structures.

## Rules for the agents

- Each agent works in its own git worktree on its own branch (`C:\w\rest-<name>`, branch
  `rest/<name>`), commits there, never pushes. The lead merges.
- Heavy steps (reading the whole OSM extract with areas, scenery tiles, a full test run) take the
  lock: `mkdir C:\w\locks\heavy` succeeds -> run -> `rmdir`; otherwise wait.
- Native core only for tests and proofs (`TRAIN_GAME_NATIVE_CORE=1`); CPU only; no snapshot runs.
- Map pipeline: `.local/kerala-route/python` libraries with any 64-bit Python 3.12
  (`%USERPROFILE%\.pyenv\pyenv-win\versions\3.12.0\python.exe`); `KERALA_ROUTE_CACHE` points a
  worktree at the main checkout's `.local/kerala-route` (read only: write your own work files
  under your worktree's `.local/`).
- Don't edit `game/main.gd`, `game/platform_audio.gd`, `game/geographic_world.gd`,
  `game/frame_trace.gd`, `game/launch.gd`, `game/depot_start.gd`, `game/door_control.gd`,
  `game/hud*.gd`, `game/world_view.gd`, `game/simulation_warmup.gd` (the main PC's).
