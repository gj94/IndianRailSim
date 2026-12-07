# Timetable builder

A small companion app for making custom timetables for the Kerala railway: pick the
stations and platforms, set arrivals and departures, choose the train, check against
the game's own simulation that the times can be run, and play the result in the
game. It is not meant to make days as large as the shipped one (no planned overtakes,
no rostering of rakes round the clock): a few to a few dozen services, made quickly.

It is new files only, in `tools/tt_builder/`, `tools/tt-builder.*` and
`tests/test_ttb_*`, apart from one hook in `persistence/operating_days.gd` that is
off unless asked for ("The game hook", below).

| Part | Folder | Document |
|---|---|---|
| Core: the file format, the catalogue of stations and stock, structural checks, the bridge to the game | `tools/tt_builder/core/` | this one |
| Checks: whether the times can be run, by the game's train physics and its simulation | `tools/tt_builder/check/` | `docs/tt-builder-check.md` |
| App: the window, and the launchers | `tools/tt_builder/app/`, `tools/tt-builder.ps1`, `tools/tt-builder.cmd` | `docs/tt-builder-app.md` |

## Launching it

`tools/tt-builder.cmd [timetable.ttb.json]` (or `tools/tt-builder.ps1`) opens the
builder's own window, never the game or its 3D world: its first frame 1.0 to 1.2 s
after the process starts on this PC under load (median 1.1 s, the app agent's
`tools/tt-builder.ps1 -MeasureLaunch`), the catalogue 0.05 s after it, and the
checks and the export loaded on the catalogue's thread with the window already up
(`docs/tt-builder-app.md` has its options, keys and measurements).

The core also runs from the command line, headless (`$g` is the Godot console exe):

```
& $g --headless --path . --script res://tools/tt_builder/core/cli.gd -- <options>
  --stations                every station: code, name, kind, lines, platforms
  --find=<text>             station codes for a search ("thri", "ern town")
  --path=A,B[,VIA...]       the way from A to B (VIA! turns round there)
  --stocks                  the stock
  --validate=<file>         structural findings (exit 1 on errors)
  --export=<file> [--out=<pack.json>]
  --prepare=<file> [--out=<folder>] [--snapshots] [--install-after]
  --install=<folder>        a prepared folder as a user timetable
  --cache=<dir> --rebuild --timing
```

Without `--out`, exports and preparations go to `.local/tt_builder/`.

## The file format

A timetable is one JSON file, extension `.ttb.json`
(`tools/tt_builder/samples/ernakulam-thrissur.ttb.json` is a whole one):

```json
{ "format": "ttb/1", "name": "Ernakulam - Thrissur sample", "notes": "",
  "services": [
    { "id": "S201", "name": "Ernakulam Junction - Thrissur Express", "stock": "icf", "class": "mail",
      "calls": [
        {"station": "ERS", "platform": "ERS_P1", "arr": -1,    "dep": 25500, "pass": false},
        {"station": "ERN", "platform": "",       "arr": 25800, "dep": 25860, "pass": false},
        {"station": "AWY", "platform": "",       "arr": -1,    "dep": 26700, "pass": true},
        {"station": "TCR", "platform": "TCR_P3", "arr": 29760, "dep": -1,    "pass": false} ] } ] }
```

- **Times** are whole seconds after midnight of the timetable's day; -1 is no time.
  A service's first departure is before midnight; later times may run past it
  (86400 and on, shown "00:30+1"), up to 48 hours.
- **Calls**: the first has a departure, the last an arrival; every stop between has
  both. `pass: true` is a station the train runs through; its time is optional and
  is a passing time.
- **station** is the railway's station code; **platform** one of the station's
  platform ids from the catalogue (the road's id in the railway, `ERS_P1`), or `""`
  to let the dispatcher choose.
- **stock** is the game's train family (`memu3`, `icf`, `lhb`, `lhb_wap5`, `vb8`,
  `vb16`, ...: `sim/stock/ported_stock.gd`).
- **Optional** service keys: `class` (`local`, `mail`, `superfast`, `vande_bharat`:
  the dispatcher's priority, 30 / 55 / 75 / 95; by default the stock's, and `local`
  for a passenger rake), `rake` (`express` or `passenger` for ICF and LHB families;
  by default the passenger rake for a local, else the express), `speed_kmh` (the
  service's speed cap; by default 110 km/h, a Vande Bharat 130, never above the
  stock's), `notes`. Other keys are kept as they are.

`document.gd` reads and writes the format (`load_file`, `save_file`, `new_document`,
`new_service`, `new_call`), and `validate(doc, cat)` lists what is structurally
wrong: unknown stations, platforms, stock, rakes or classes; missing times, times
going backwards, a departure before an arrival; repeated or bad ids; a first or last
call that is a pass; the game's own limits (2-64 stops, 1024 services, 48 hours); a
service starting at a halt, where there is no starting signal; a stop at a cabin or
at a road without a platform, where the game's trains do not stop. Each finding is
`{service, service_index, call_index, severity, kind, message}`.

## The catalogue

`catalogue.gd` `load()` gives the stations (code, name, kind, lines, platforms), the
links between neighbouring stations, the lines and the stock, made from the railway
the game builds:

- **Stations** are the railway's (`RailWorld.stations`): 135 on the shipped map,
  junction cabins included (`kind` `cabin`, not open to passengers; a train can pass
  them only). `halt` is a stop without signals (no service starts there).
- **Platforms** are the station's platform roads, by their ids in the railway
  (`ERS_P1`). `label` uses the real platform numbers where the railway has them
  (Ernakulam Junction, Shoranur, Thrissur, Kayamkulam), otherwise the numbers on the
  game's platform boards. `length_m` is the longest train that can stop there, clear
  of signals, points and the platform's ends; 0 on a road without a platform.
- **Links** come from a walk over the track from every platform road, each way it
  can be run, to the first platform road of another station; `path(from, to, via)`
  is the shortest way over them that never turns the train round (unless a via is
  written `CODE!`), with every station passed, its length and the time at line speed.
- **Lines**: `north` (Kozhikode - Shoranur - Ernakulam), `coast` (Ernakulam -
  Alappuzha - Thiruvananthapuram - Nagercoil), `kottayam`, `palakkad`, `nilambur`,
  `guruvayur`; a junction lists every line it is on.
- **Stock**: every family the game's timetables can book, with its rakes, length,
  top speed, kind and the class it is booked as.

It is kept in `user://tt_builder/catalogue.json`. The cache's key is the SHA-256 of
every `.gd`, `.json` and `.csv` file under `sim/` and `data/routes/kerala_coast/`
(without `tiles/` and `elevation/`, which are scenery), of `catalogue_build.gd` and of
the engine's version. A launch hashes those files (about 90) and reads the cache;
only when the key differs does `catalogue_build.gd` build the railway (the shipped
one, every further line on, whatever a test or tool had switched; the switches are
put back) and write the cache again. The cache is written beside itself and moved
into place, so two processes never read half of one.

Measured on this PC (Ryzen 7840HS), headless:

| | |
|---|---|
| Catalogue, first build (railway built) | 5.2-5.9 s |
| Catalogue, later loads | 46 ms (40 ms of it hashing the sources) |
| The command line from start to exit, warm (`--find`) | 0.6 s |
| Loading `export_game.gd` (the simulation's scripts are loaded when first used) | 23 ms |
| First export of the sample (railway built, its signature, the game's own check) | 12-14 s |
| Later exports in the same process | 7 s (the game's own check is 6.9 s of it) |
| Preparation of the sample, the whole day without saved states | 40 s |

## Is it realistic?

Three layers, from instant to slow (the checks' own document,
`docs/tt-builder-check.md`, has the rules and their reasons):

1. **Structure** (`document.gd` `validate()`, above): what the file itself and the
   catalogue can tell.
2. **Quick checks** (`check/checker.gd` `quick()`, on every edit): each service routed
   over a road-level model of the game's railway; its running times against the
   technical minimum of its own stock, worked out with the game's own train physics
   and automatic driver, with a recovery margin; its dwells against the game's
   passenger exchange; its platforms; and the services against each other: a
   platform road used by two trains at once, opposing trains on a single line, a
   train due into a block before the one ahead has cleared it. Findings carry a
   suggested fix (a time, a platform).
3. **Simulation** (`checker.gd` `simulate()`, on request, in a child process): the
   services alone on the railway under the game's Predictive V2 dispatcher on the
   native core, as the game's preparation runs a day; each call's simulated arrival
   and departure against the booked ones, lateness and the holds that caused it.

"Realistic" is therefore: the game's own trains, driven by its own driver and
dispatcher on its own railway, keep the booked times. The checks' minimum running
times are validated against lone trains in the simulation and against every leg of
the shipped day (`docs/tt-builder-check.md`, "Validation"). The game's preparation
(`--prepare`, below) is the last word: its audit says whether every service finished,
whether anything unsafe happened and how long trains waited.

## Playing it in the game

`export_game.gd` turns a document into the game's portable service pack (format
`train-game-services`, `sim/service_pack.gd`), for the shipped railway with its
boundary network and the Predictive V2 dispatcher, the settings the shipped day
uses:

- every call that is not a pass becomes a booked stop, on a road of its station
  that takes the train at a platform, in the direction it runs. The roads are a
  chain joined by track (the topology the game's own route distances use), chosen
  by the rule the shipped day's roads were booked by (`kerala_overtakes.gd`
  `_route_road`): the road on the train's own side of the line, a loop to start
  from and the main line to call at, then the lowest road number; at a terminal
  with a depot, a road its empty stock can leave by. A booked platform is the only
  candidate for its call and is passed on to the dispatcher as the platform it
  prefers (`platforms`, as the shipped day books them); with `""` the road in the
  pack is only the booking the train starts from, and the dispatcher chooses as it
  does for any train.
- between two stops the game's trains take the shortest way. A pass that way would
  miss (Ernakulam to Kollam passing Kottayam) becomes a short technical stop there,
  with a warning: the game has no passing points.
- where a train cannot run on, it turns round at a stop (a reversing call), with a
  warning; when it stands less than the game's reversal time (5 minutes for a train
  that changes ends, 15 for an engine that runs round), that is an error.
- each service enters from its depot as the shipped day's do (`scheduled_entry`);
  its class gives its priority, journey category and speed cap; the day starts on
  the five-minute mark an hour before the first departure.
- the game's own check of a pack (`sim/service_pack.gd` `build()`, what the service
  designer's Import runs) is run on the result, and its reason reported if it fails.

There are then two ways to play it.

**At once, with no change to the game.** The service designer (F5 in a journey,
Menu, Service designer / import / export) imports the pack: Import, choose a service,
Play selected service. Its Rehearse AI traffic runs the other trains under AI. The app's
Export writes the pack to `user://tt_builder/exports/<name>.pack.json` and says so.

**As a day in the game's list (the hook).** The game's own preparation
(`tools/prepare_timetable_variant.gd`) runs the whole day on the pack and saves each
service's start and a state every five minutes, which is what the Home's day list,
the service browser and Explore by time play from. Then `install()` copies the folder
to `user://timetables/user_<name>/` with a `day.json`:

```
& $g --headless --path . --script res://tools/tt_builder/core/cli.gd -- --prepare=<file>.ttb.json --out=user://tt_builder/prepared/<name> --snapshots --install-after
```

`--prepare` without `--snapshots` runs the same day without saving states: a
rehearsal that writes `audit.json` (services finished, safety events, waits) and
`traffic.jsonl`. On this PC only that rehearsal has been run (the rule here is no
runs with saved states); the sample's: 8 of 8 services finished, no safety events,
the longest wait 2.4 minutes, the latest arrival 1.7 minutes late, 40 s.

## The game hook

The one change outside `tools/` and `tests/`, for the main PC to accept or reject.

`persistence/operating_days.gd`: the shipped day moves to `const SHIPPED` (the same
entry), and `DAYS` becomes `static var DAYS := SHIPPED + user days`, where the user
days are listed **only when the game runs with the environment variable
`TRAIN_GAME_USER_TIMETABLES=1`**: each folder `user://timetables/user_<name>/` with a
`day.json` (`{format: "ttb-day/1", id, name, description, count, dispatcher}`),
giving `{id, name, description, starts, times, count, dispatcher, user: true}`.
Without the variable `DAYS` is `SHIPPED`, the shipped day alone, as before; nothing
else in the file changes. The folders are read once, when the game starts: a day
installed while the game runs appears at its next start. `game/launch.gd`, `launch_timeline.gd`,
`journey_library.gd` and `dev_launch.gd` already read the day list and each day's
folders through this file, so a user day is listed, checked (`available()`: its
catalogues valid and complete, service count and dispatcher as `day.json` says) and
played as the shipped one is, without any change to them.

- Tested (`tests/test_ttb_core_hook.gd`): the shipped entry is unchanged and is the
  whole list without the variable; a folder with a valid `day.json` is listed, others
  (no `day.json`, an id that is not the folder's, not `user_`, the shipped day's id)
  are not; an installed day is `available()` like the shipped one;
  `install()` refuses a folder without complete saved states. The existing
  `test_operating_days`, `test_journey_library` and `test_service_facts` pass.
- Not tested here: a day prepared with saved states, listed and played in the game's
  window (no saved-state runs and no game window on this PC). On the main PC: prepare
  and install the sample as above, start the game with
  `TRAIN_GAME_USER_TIMETABLES=1`, choose "Ernakulam - Thrissur sample" in the day
  list, and start S201 from the service browser.
- To accept it for every player, the switch can become a setting or be dropped
  (`DAYS = SHIPPED + user_days()`); to reject it, revert the hook's commit: the builder
  still exports packs for the service designer.

## Limits

- One timetable is one day from 00:00; the first departures must fall before
  midnight. No running round the clock, no rostering of rakes (each service enters
  from and returns to a depot, as the game does for a day's services), no planned
  overtakes: the dispatcher decides crossings and overtakes as it runs.
- Passing times are not booked in the game (it has no timing points); a pass off the
  shortest way becomes a technical stop.
- Trains stop only at platforms, as the game's do: not at cabins or roads without a
  platform face. No services from beyond the map's ends (the shipped day's portals).
- A booked platform is a preference the dispatcher may overrule when it is occupied.
- The catalogue and the export are for the shipped railway; a pack made before the
  railway changes is refused by the game (its signature differs): export again.

## Open points and follow-ups

- A call left to the dispatcher still needs a road in the pack (the format has no
  "any road"). The checks agent saw a MEMU start from Kottayam's road 3 (a loop,
  the shipped day's rule for a start) and stand about 56 s at a signal until its
  route out was set, with other trains about; alone it leaves on time (the checks'
  simulation, 7 Dec). Whether the dispatcher should re-choose a starting road as it
  does a calling one is dispatcher work, not the builder's.
- `checker.gd simulate()` builds the railway twice (about 10 s of each run): once in
  the export, to choose the roads, and once in `service_pack.gd build()`, which
  makes its own world. The export could hand its world to the run (a
  `build()` that takes a world, or the export decoding the pack onto a copy); not
  done here, as it touches `sim/`.
- `.uid` files for the new scripts are not committed: the editor makes them the
  first time it opens the project.
- The day hook (above) and a day prepared with saved states need the main PC.

## The core's API

Preloaded by path, no `class_name` (they stay out of the game's class cache).

- `document.gd`: `new_document(name)`, `new_service(id, name, stock)`,
  `new_call(station, arr, dep, platform, passing)`, `load_file(path)` and
  `from_data(json)` (`{ok, doc, error}`; times made whole numbers, unknown keys kept),
  `save_file(doc, path)` (`{ok, error}`), `validate(doc, cat)` (findings; kinds:
  `format`, `name`, `empty`, `bad_id`, `duplicate_id`, `unknown_stock`,
  `unknown_rake`, `unknown_class`, `too_few_calls`, `too_many_calls`,
  `too_many_services`, `unknown_station`, `unknown_platform`, `same_station`,
  `bad_time`, `missing_time`, `time_order`, `time_range`, `pass_at_end`,
  `pass_times`, `no_dwell`, `no_run`, `ignored_time`, `start_at_halt`,
  `no_passengers`, `no_platform`), `errors(findings)`, `time_text(sec)`,
  `parse_time(text)` (reads `06:30`, `6:30`, `06:30:15`, `06.30`, `0630`,
  `00:30+1`, `24:30`; -1 when it is not a time), `first_time(call)`, `last_time(call)`.
- `catalogue.gd`: `load(cache_dir := "", rebuild := false)`, then `stations()`,
  `station(code)`, `platform(code, id)`, `find(text)` (codes, best first),
  `path(from, to, via := [], from_dir := 0, to_dir := 0)` (`{ok, stations,
  length_m, error, dirs, run_s, reverses}`), `lines()`, `links()`, `stocks()`,
  `stock(id)`, `classes()`; fields `ok`, `error`, `info` (`built`, `key_ms`,
  `read_ms`, `build_ms`, `total_ms`, `path`). Station keys: `code`, `name`,
  `platforms`, `lines`, `line`, `kind`, `passenger`, `halt`, `lat`, `lon`. Platform
  keys: `id`, `label`, `length_m`, `through` (can be left at both ends), `platform`
  (has a face), `main`, `numbers`, `number`, `lane`, `dirs` (+1 is increasing
  chainage, a road's `a` end to its `b` end, the same for every road of a station),
  `room_m`, `storage`. Stock keys: `id`, `label`, `kind` (`memu`, `mail`, `express`,
  `superfast`, `vande_bharat`), `rakes` (`[{id, label, length_m, max_kmh, cars}]`),
  `length_m`, `max_kmh`, `reversible`, `class`, `base`.
- `export_game.gd`: `to_pack(doc, cat, world := null, verify := true)` (`{ok, pack,
  findings, error, calls: {service id: [stop index of each call, -1 for a pass]},
  start}`), `write_pack(doc, cat, path, ...)`, `export(doc, cat, path := "")` (`{ok,
  messages, path, findings, error}`, for the app), `world()` (the shipped railway,
  built once and kept), `service_class()`, `service_rake()`, `train_for()`,
  `prepare(pack, output, snapshots := false)` (`{ok, exit_code, output, audit, log,
  command}`), `prepare_args()`, `read_audit(output)`, `install(prepared, pack, root
  := "user://timetables")`, `day_id(name)`. Export findings add the kinds
  `technical_stop`, `reverses`, `reverse_time`, `no_route`, `no_road`,
  `platform_short` and `game_rejects`.
- `cli.gd`: the command line above.
