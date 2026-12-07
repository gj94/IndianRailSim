# Station crossovers (28 November 2026)

## Why
Until R59 the Up and Down running lines never met at a double-line station: each line
fanned out to its own platform roads and merged again at the far end (for example
Kayamkulam: Down P1/P3/P4, Up P2/P5). An Up train could not use a Down platform, nothing
could turn back, and junctions looked unlike real ones. On Indian Railways every
platform at such a station is reachable from both lines.

## Layout
`sim/layouts/kerala_coast.gd` `_crossovers()` adds two crossovers between the running
lines at every double-line station end, outside the platform fan:

- **outer**: from the arriving line towards the other line (arrivals reach the other
  side's roads);
- **inner**: from the other line back to the arriving line, used by departures leaving
  from the other side's road to regain their own line.

At the L (north) end trains arrive on the Down line, at the R end on the Up line. The two
diagonals never overlap, so there is no diamond crossing. Each diagonal is
`_ladder_span(offset)` long (about 100 m for 5 m track spacing, 190 m at Kayamkulam's
14.6 m) with a 30 km/h limit. Node names: `<CODE>_X<L|R><D|U><0|1>`; diagonals
`<CODE>_XOVER_<L|R><0|1>`. The depot junction (where present) moves outward by the same
amount, measured from the outermost crossover node.

Station ends next to a single-line section need nothing: the single line already
splits to every road. Through halts have no fan and no crossovers. There is no
wrong-line running between stations: plain-line blocks stay one-way.

Result: 72 crossovers; all 87 passenger roads are reachable from both lines and lead
out onto both (`tools/check_crossovers.gd`, which fails the old layout).

## Dispatching
`sim/priority_dispatch.gd`:
- `choose_platform` prefers the train's own side. A road on the opposite line's side
  counts as a loop and costs `OTHER_SIDE_COST` (60) more, so it is used when this side
  is full or blocked, for example a slow train sidelined across the station while an
  express passes on its own main.
- `_passing_road_available` still only counts the passing train's own-side roads: an
  express overtakes on its own side rather than crawling through the opposite main at
  30 km/h.

Interlocking is unchanged: crossover legs are ordinary switches and routes conflict on
shared edges and point positions.

## Timetable
The planner (`tools/timetables/kerala_overtakes.gd`, `path_planner.gd`) now treats a
station whose roads serve both directions as one shared pool (like a single-line
crossing station) instead of two per-direction pools. Re-authored Coastal Overtakes:
booked waiting 20.9 h -> 19.7 h across the day (locals 14.0 -> 12.2 h), planned
overtakes 140 -> 142, no unresolved conflicts.

## Only one timetable ships
From R60 only Coastal Overtakes on the Predictive V2 dispatcher ships
(`persistence/operating_days.gd`). Retired ids in old saves and settings fall back to
it. The data of the retired days was removed with `git rm` (recoverable from local git
history) and dropped from the export filter; their verifiers no longer run in the build.
