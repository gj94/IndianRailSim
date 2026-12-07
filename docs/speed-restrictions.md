# Speed restrictions: curves and work sites (R62)

## Line speeds
Double line 130 km/h, single line 110 (`DOUBLE_LINE_SPEED`, `SINGLE_LINE_SPEED` in
`sim/layouts/kerala_coast.gd`). Timetabled services carry a booked maximum speed
(`speed_limit_kmh`): Vande Bharat 130, every other train 110. Turnouts 60, loops 35,
crossovers 30.

## Permanent restrictions on curves
`curve_zones()` measures the real alignment every 10 m (radius from a 100 m chord)
and applies the Indian Railways broad-gauge formula

    V = 0.27 * sqrt((Ca + Cd) * R) = 4.18 * sqrt(R) km/h   (cant 165 mm + deficiency 75 mm)

posted down to 5 km/h steps, minimum 30. Each curve run is extended 40 m at both
ends for its transitions, and curves less than 200 m apart are merged at the lower
limit. Example: the 204 m radius curve south of Kollam (inside the yard) gives
55 km/h on every Kollam road; the reverse curves around Ambalathumukku/Varkala
are 75-80; most of the route has 85-120 curves between 130 km/h tangents.

## Temporary restrictions at work sites
`WORKS` lists nine engineering sites (track and rail renewal, deep screening,
sleeper renewal, bridge strengthening, formation repair) at 30, 45 or 50 km/h over
700-800 m. A site restricts one line of a double line, or the single line.

## How the railway carries them
Plain-line blocks are split into pieces at restriction boundaries (`_plain()`);
pieces shorter than 120 m are folded into a neighbour at the lower limit. Signals
stay where they were: the piece carrying a block signal keeps the block id
(`<A>_<B>_<lane><n>`), other pieces are `..._C<k>` with nodes `..._N<k>`. Station
roads, leads and crossovers take the lowest curve limit along their length.
Each piece records `restriction` ("curve", "works:<work>" or ""). The usual
speed boards (`sim/track_speed_boards.gd`) appear automatically: caution boards
ahead, the limit at the start, termination after the tail clears.

`w.scenery.curve_zones` and `w.scenery.works` expose the zones to tools; the
timetable planner books slower running through them plus the braking and
acceleration loss.

## Work gangs
`game/work_sites.gd` renders each site: high-visibility workers with helmets and
tools in the cess, stacked concrete sleepers, ballast and new rails, and a
flag-man lookout at each end. When a train is within 700 m the lookouts raise
their red flags and the gang stands back from the track.
`tools/capture_work_sites.gd` captures the sites.

## Single-line crossing stations
`_capacity_loop()` (`sim/layouts/kerala_coast.gd`): every halt on a single line
becomes a two-road crossing station, as on Indian single lines. The loop goes on
the side whose main road has no platform outside it (5.3 m spacing) and gets its
own platform. Stations that already had two or more roads keep their mapped
layout. Signalling follows the ordinary station rules: a starter on each road in
each direction and a home signal on each approach; the halt's automatic block
signals are gone. Added roads carry `added: "capacity loop"`. Tests written for
the mapped roads (dispatcher scenarios and the station-register checks) count
themselves in `mapped_roads_requests`, which turns the loops off while they run.

## Dispatcher: exchanges at two-road crossing stations
Many two-road crossing stations exposed a standoff in the single-line escape
check (`sim/dispatch_planner.gd` `_escape_capacity`): train A at Kumbalam would
not enter Aroor while an opposing train at Ezhupunna might need Aroor's last road,
and counted Aroor's occupant B as permanent, although B was bound for the very
berth A was leaving. `_vacating()` now recognises that exchange: B (standing at the
station, running against A) is assumed to leave once A arrives if B's next station
is the one A is leaving and B fits a berth there. The rule applies both while A
stands at its platform and once A is in the single line, so A is never admitted
into the section and then refused at the home signal. The delayed R62 audit, which
locked up at 11:30 without it, now completes.
