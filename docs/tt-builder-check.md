# Timetable builder: the checks

The timetable builder (`docs/tt-builder.md`, `docs/tt-builder-app.md`) asks one
question of a timetable: can the game's railway run it? The checks answer it in
two ways, both from the game's own simulation:

- **Instant checks** (`quick()`), run on every edit: each service routed over the
  railway, its running times against the technical minimum of its own train, its
  dwells against the passengers' own time, its platforms, and the services
  against each other (a platform used twice at once, opposing trains on a single
  line, a train due into a block before the one ahead has cleared it).
- **Simulation** (`simulate()`): the services run on the sim itself, native core,
  alone on the railway, with the game's own Predictive V2 dispatcher, and what
  each train did at each call.

Everything is in `tools/tt_builder/check/` (new files only; nothing in the game or
the sim is changed). Tests: `tests/test_ttb_check_*.gd`.

## The interface (`tools/tt_builder/check/checker.gd`)

Preload by path (no `class_name`).

| Call | Returns |
|---|---|
| `quick(doc, cat)` | `[finding]`, in service and call order |
| `minimum_run(stock, stations, stop_at_start, stop_at_end, options := {})` | `{ok, seconds, by_section: [{from, to, seconds, length_m}], error}` and `run_seconds`, `start_seconds`, `length_m`, `top_kmh`, `speed_cap_kmh`, `rake`, `roads` |
| `simulate(doc, cat, on_progress)` | `{ok, services: [{id, calls: [{station, sched_arr, sched_dep, sim_arr, sim_dep, late_s, dep_late_s, platform}], holds, finished}], findings, seconds_taken, error}` and `timing` |
| `start_simulation(doc, cat)` | a job: `poll()` gives `{done, progress}`, `cancel()`, `result` (as `simulate()`) |
| `suggested_dwell(stock, station)` | seconds to book for a stop there (-1 if unknown) |
| `prepare()`, `ready()`, `finish()` | read the railway on a thread ahead of the first `quick()`; `ready()` joins the thread once it is done, `finish()` waits for it (call it before quitting) |

A **finding** is `{service, call_index, severity, kind, message, suggestion,
detail}`. `severity` is `error` (the game cannot run it as booked), `warn` (it
can, but not as booked, or only just) or `info`. `call_index` is the call the
finding is about (-1: the whole service). `suggestion` is `{}` or the fields of
that call to set, to apply with one click: `{"arr": 22140, "dep": 22200}`,
`{"dep": 24060}`, `{"platform": "ERS_P2"}`, `{"pass": true}`, `{"pass": false,
"arr": ..., "dep": ...}`. Suggested times are whole minutes. `detail` has the
numbers behind the finding (`minimum_s`, `recommended_s`, `booked_s`,
`exchange_s`, `other` (the other service), ...).

`quick()` reports only what the core's `Document.validate()` does not: a service
with an unknown station, stock or platform, or missing or misordered times, gets
one `not_checked` note, and its faults are `validate()`'s (the app shows both
lists; `check_cli.gd` prints both).

`simulate()` blocks: the app runs it on a thread, or polls `start_simulation()`'s
job from `_process` instead. `on_progress` is called with `{fraction, clock, text,
wall}`; returning `false` cancels. The run happens in a child Godot process
(`sim_runner.gd`, headless, native core), so the app never waits on it and a
cancel stops it at once (the process is killed).

## The railway model (`network.gd`)

The checks never build the railway while they run (it takes about 5 s). The
first time they are used on a PC (or after a change to `sim/` or the route
data), `network.gd` builds the shipped railway (every further line on, as
`catalogue_build.gd shipped_world()`, whatever a test switched) and writes a
road-level model of it to `user://tt_builder/check/network-<key>.bin`
(`TTB_CHECK_CACHE` overrides the folder): about 4 s, then 50 ms to read.

The model has every road of every station (`platform_tracks`): its length, speed
limit, the directions it is worked, where a stopping train stands on it
(`Berth.limits`: clear of signals, points and the platform ends; the train is
centred, as `Berth.marker` places it), whether it has a passenger face, and how
long a train it holds. For each road and direction it has the fastest track route
to every road of the next stations reached: the edges between, with their
lengths, limits (the timed limits of the Walayar ghat with their variants), their
single-line section, and the signals facing the train (block signals marked).
The key is a SHA-256 of every `sim/*.gd`, the route data (`route.json`,
`operations.json`, the line, override and yard files), `network.gd`,
`catalogue_build.gd` and the engine version. Nothing names a station: the model
is read from whatever railway the sim builds.

## Routing (`routing.gd`)

A service's calls are routed over the model by a layered search: at each call,
every road it may use (the one asked for; else, for a stop, every road with a
platform face long enough for the train; for a pass, every road), and between
calls the quickest way, at the train's own speed cap. A train turns back at a
stop only if the next call cannot be reached running on (`reverses`, and the
dwell must cover the reversal time). The cost of a route counts each lower limit
as the time it really costs: braking down, pulling away again (by the train's
own braking and traction) and holding the limit until the tail has passed, so a
loop behind a 30 km/h turnout is not taken for the main line. Where the stops'
roads are left to the dispatcher, `minimum_run()` and a too-fast finding also try
the other roads with the physics itself.

## Minimum running time (`running.gd`)

The train is a real `Train` configured by `sim/stock/ported_stock.gd`, with its
rake and its speed cap as the core's export gives them (`export_game.gd`: the
class's 110 km/h, a Vande Bharat's 130, or the service's own `speed_kmh`, never
above the stock's). So its mass, tractive effort (`Train.traction_acceleration`),
running resistance (`Train.running_resistance`), service brake and top speed are
the sim's. The track is the speed-limit profile of its route, as the edges carry
it: line speeds, curves, permanent restrictions and turnouts (the sim has no
vertical gradients: running resistance is the same everywhere).

The driving follows `sim/automatic_control.gd`: the train runs `LIMIT_MARGIN`
under the lowest limit of every edge it occupies (holding a restriction until its
tail clears it), brakes for each lower limit ahead on that file's comfort curve
with its anticipation, and keeps the station approach ceiling (`arrival_target`:
once it brakes inside a station's approach zone, or is on the stopping road, it
no longer speeds up). The speed profile is worked out on a 10 m grid (full power
up to the envelope); about a millisecond for 10 km.

Two parts are not a profile but the sim's own driver:

- **The stop.** The driver steers towards its curves with a lag (it asks for half
  the speed difference a second, `RESPONSE_SECONDS`, and moves the handle at
  `HANDLE_RATE`), so it runs a little above them all the way in. Each stop is
  corrected by replaying it with `AutomaticControl.drive` itself at the sim's
  0.05 s slices (once for each train and half metre a second of approach speed).
  Without this the minimum was 6.5 s too long at every stop.
- **The start.** From the booked departure: the two horn calls of
  `sim/departure_cues.gd` and the slices before the brake is off (4.9 s), and the
  handle coming up to full power (`ramp_seconds`, 1.4 s).

A pass is timed where the head passes the middle of the road. `minimum_run()`
with `stop_at_start = false` starts at the highest speed the track allows there.

### Validation

`measure_runs.gd` books one train at a time impossibly early (as the game's own
physics probes do, `tools/lib/timetable_physics.gd`), runs it alone on the native
core with the game's dispatcher, and compares every leg between its timed calls
with the minimum for the same train on the roads the sim used.

12 trains, 81 legs (7 December 2026): local stoppers (ICF, MEMU, DEMU, a WDM-3A
with ICF coaches), expresses passing timed stations (LHB, Vande Bharat 8 and 16, Amrit
Bharat, Tejas, Garib Rath, WDP-4 and LHB over the Walayar ghat at its day limits,
Vande Bharat at its night limits), on every line (coast, north, Kottayam,
Palakkad, Nilambur, Guruvayur), both ways:

| | |
|---|---|
| sim less minimum, seconds | min -5.2, median -0.2, mean -0.8, max +3.5 |
| as a share of the leg | -0.77% to +0.27% |

Then against the game's own day (`compare_shipped_day.gd`): every run between two
stops of the shipped Round the Clock day as it was made (full traffic, native
core; `data/timetables/round_the_clock/audit.json`), against the minimum for the
same train (its stock, rake, booked family and speed cap) on the same roads, or
the quickest roads where the dispatcher gave it others. 6565 runs of 429
services (19 services are left out: their record starts with a move out of a
yard, so it is not of their stops):

| actual run / minimum | |
|---|---|
| lowest | 0.970 |
| 1st percentile | 0.983 |
| median | 1.000 (the AI drives flat out and waits at stations) |
| 90th percentile | 1.221 |

43 runs (0.65%) took more than 6 s and 1% less than the minimum, at most 8.3 s
(3.0%), all of locals and expresses booked as another family. One of those
services repeated alone on the sim ran within 1.5 s of the minimum at every
stop, so the difference is in that day's conditions, not in the physics. The
checks allow for it: a booking is an error only when it is more than 10 s and 3%
under the minimum; no run of the day was.

The game's own day is booked faster than its trains can run on a fifth of its
runs (its planner books by a share of line speed,
`tools/timetables/kerala_overtakes.gd` `RUNNING_SHARE`, and its trains make the
time up where they are booked to wait). `quick()` on the whole day (its stops as
calls, platforms left to the dispatcher) finds 779 runs too fast, 6 single-line
meets, 48 headway conflicts and 15 stations full at times.

## The instant checks (`quick.gd`)

**Running time** between each pair of timed calls (a stop's departure to the
next stop's arrival, or to a pass): the minimum for the service's own train and
roads, the passes timed on the way. Booked more than 10 s and 3% under it:
`run_too_fast` (error), with the time to book: the minimum plus a 7% recovery
margin, rounded up to the minute (the stop's dwell kept). Under the recommended
time: `run_no_margin` (info). More than half as long again as the recommended
time and over 10 min more: `run_too_slow` (warn).

**Dwell**: the sim releases a train no earlier than its passengers are done
(`sim/passenger_service.gd`: doors, alighters then boarders, by coach and door,
from the train's seeded riders). `dwell.gd` replays that exchange for the
service, call by call, without a railway. A dwell 15 s or more shorter: `dwell_short`
(warn), with the dwell to book; smaller shortfalls adding up to 30 s or more for
the service: `dwells_short` (info). Boarding at the origin begins a minute before
departure; longer than that: `origin_boarding` (info).

**Platforms** (stops): a road too short for the train (`platform_short`, error,
with a road that fits); a platform the train cannot reach from the call before or
that does not lead on to the next (`platform_unreachable`, error, with one that
does); a station with no platform for the train the way it runs (a halt with a
platform on one line only: `station_no_platform`, error, suggesting a pass); a
reversal with less than the stock's reversal time (`reversal_time`, error).

**Platform clashes**: where a call names its platform, the road is held from the
train's head entering it (or, for a train that starts there, from when its rake is
out of the depot: the lead of `sim/depot_starts.gd` that way less 5 min, 2 min before
departure where no depot leads out that way; one from beyond the map from when it runs in) until its tail
clears it (or, at the end, 90 s of unloading and 2 min to clear). Two holds
overlapping: `platform_clash` (error), with a free road that suits; less than
2 min between them: `platform_tight` (warn). More trains standing at a station
at once than it has platforms (all stops, chosen platforms or not):
`station_full` (warn).

**Single lines**: each service's time on each single-line section (the sim's
`single_line_sections`, between crossing stations), from its head entering to
its tail leaving, by its booked times stretched over the minimum-time profile.
Two services the opposite way on one section at once: `single_line_meet`
(error), with the hold for the one that enters later (its departure from the
crossing station after the other has come off, plus a minute); less than a minute
between them: `single_line_tight` (warn). The same way onto a section with no
block signals before the one ahead has left it: `single_line_follow` (error).

**Headway**: at each block signal of the plain line, the following train's head
must not pass before the train ahead's tail has cleared the next signal
(`headway`, error); and it should not reach its braking point for that signal
before then, or it sees a restrictive aspect and slows (`headway_checked`,
warn). Either suggests how much later the follower should leave its last call.
A train overtaking another between stations shows as a headway error.

## The simulation (`sim_runner.gd`, `sim_job.gd`)

The document becomes the game's service pack by the core's export
(`export_game.gd to_pack()`, as the game would play it), and the pack the
railway by `sim/service_pack.gd build()` on the shipped railway. The services
run alone on it, every train automatic, with the Predictive V2 dispatcher as the
game's day runs (`configure(true, false)`, four workers, as
`tools/prepare_timetable_variant.gd`), in steps of 1 s (0.05 s slices inside),
until every train has finished and gone to its depot or off the map, or the sim's
own trial gives up (`sim/service_trial.gd`: nothing moving for five minutes, or
two hours past the last booked arrival).

Each call reports the booked and simulated times (`sim_dep` is when the train
moved: the horns after its release), `late_s` (arrival late, or departure late
at the first call) and the platform it used (the dispatcher may choose another).
A pass is timed where the head passes the middle of its road. `holds`: each
stand outside a booked call or past the booked departure, where, from when, how
long and the dispatcher's reason. Findings: `late` (more than 2 min late; where
it begins and at the end), `held` (a hold of a minute or more; warn from 5 min),
`not_reached`, `safety` (the sim's own events), `stalled`.

## Speed (this PC)

Measured while other agents' test suites ran on the same PC, so the numbers are
upper bounds:

- `quick()` (`bench.gd`, services booked at the minimum plus 12%): 10 services,
  first call 0.2-0.5 s, after an edit 9-57 ms; 50 services, first call 0.43-0.67 s,
  after an edit 36-113 ms (`tests/test_ttb_check_quick.gd` measures it too). The
  first call works out every leg; each run is kept, so an edit costs only the legs
  it changed and the cross checks. The whole shipped day (447 services, 6900 legs):
  first call 38 s, again 1.5 s.
- `simulate()`: about 10 s to build the railway twice (once for the export's
  routing, once in `service_pack.gd`), then the stepping, which costs much the same
  for every simulated second whatever the number of trains (most of it is the sim's
  automatic block signals, updated every 0.05 s slice). Stretches with no train on
  the railway are skipped (the export starts the world an hour before the first
  departure). 4 services over 2 h: 19-31 s; the core's sample (8 services, 4.7 h):
  43 s; 10 services over 4.7 h: 62 s (140 s before the skipping, with more load);
  50 services over 15 h: 228 s (317 s before).

## Tools

- `check_cli.gd -- --file=<doc> [--simulate] [--json]`: the document's own
  checks, the instant checks, and with `--simulate` the simulation. Exit 0 with
  no errors, 1 with errors, 2 when the file cannot be read.
- `measure_runs.gd [--cases=0,3]`: the validation against lone trains.
- `compare_shipped_day.gd [--limit=N]`: the validation against the shipped day.
- `bench.gd [--services=50] [--simulate]`: the speeds above.
- `examples/sample.ttb.json`: a small document with mistakes on purpose.

## Not done

- Portal calls (trains entering or leaving at the map's edges) cannot be
  written in a ttb/1 document, so they are not checked.
- The dispatcher's own choice of platform for a call left open is not predicted:
  the instant checks take the quickest road; the simulation shows what it chose.
- The game's own day is not a fair input for the instant checks (its runs are
  booked faster than its trains can run and its trains wait at stations).
- `simulate()` builds the railway twice (about 10 s): the core's export routes on
  one, and `sim/service_pack.gd build()` makes its own. A child process started
  ahead and kept waiting would save the first; the second is the game's own.
- `quick()` while `prepare()` is still reading the railway returns one
  `model_loading` note; the app asks again when `ready()` turns true.
