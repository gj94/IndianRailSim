# Chaos mode: how the parts fit together

26 December 2026. The plan and its reasons: `docs/chaos-mode-plan.md`. This page is the step 0 of it: names, rows and owners, so that
four people can build at once. A change to this page goes through the coordinator.

## Decided (the user: "Take reasonable decisions and proceed")

1. The 30 minutes include the slow running afterwards. 2. Trains are held, not sent past on the other track. 3. Full always gives at least
one event. 4. With chaos on, "Things that go wrong" does not run. 5. A flood may show water over the ballast, there and then only.

First version: track work, signal stuck at red, rockfall, flood, fallen tree, cattle, and since 27 December stuck points (the user's choice).

## Names that are for ever (they stand in saves)

- Mode: `"chaos"`. Levels: `"off"`, `"light"`, `"steady"`, `"full"`: one event per 4.5, 3 and 1.5 hours of the service's booked running time.
- Kinds, one script each in `disruptions/kinds/`: `chaos_works`, `chaos_signal`, `chaos_rockfall`, `chaos_flood`, `chaos_tree`, `chaos_cattle`, `chaos_points`.
  Their `weight()` is 0 outside chaos: "A few", "A bad day" and the short drives never draw them.
- `chaos_signal`, `chaos_cattle` and `chaos_points` extend the kinds that exist (`signal_failed`, `animals_on_line`, `points_stuck`) and hold them to the 30 minutes.

## Core (`disruptions/chaos.gd`, `control.gd`)

```gdscript
const Chaos := preload("res://disruptions/chaos.gd")
Chaos.LEVELS                      # {off = {hours = 0.0, words = "Off"}, light = {hours = 4.5, words = "Light"}, steady = ..., full = ...}
Chaos.ORDER                       # ["off", "light", "steady", "full"]
Chaos.about(minutes, level)       # static: "About 2 on this service", "Perhaps one on this service", "" for off. minutes: booked running time
Disruptions.choose(w, {mode = "chaos", level = "full", seed = int, service = "K1"})   # {ok, reason}, as for the other modes
w.disruptions.chaos               # null unless the mode is "chaos"; else an object with
    .level .service .seed .planned (how many were drawn) .events (plain rows, as saved)
    .scenes() -> Array            # what is to be seen: next section
    .account() -> Dictionary      # for the journey report: {level, planned, came, dropped, events = [{run, kind, title, where, began, ended, held = [train ids], early}]} (run: the run's number)
    .holds(number) -> Array       # trains event `number` holds now, for the desk
    .put(kind, train_id, metres) -> Dictionary   # developer: that kind begins now, about `metres` ahead of the train; {ok, reason}
w.disruptions.choose(w, {mode = "none"})   # ends the chaos of this journey at once
```

Everything that has begun is an ordinary run (`run.gd`), so the driver's card, the desk's page, passengers and the report see it as they
see every other kind. New kinds state their effects, tell people, and offer `card()`, `doing()`, `expected()` where the plain
rows do not say enough (`game/disruption_facts.gd`, head).

## What is to be seen: `scenes()`

Plain rows, made fresh when asked, never saved; the reader changes nothing. One row for each event that has begun and for each that is over, for 40
minutes after. The view asks at most four times a second. **A picture is a function of the row alone**: a loaded
save, or a place come back to after a skip, looks as if one had stayed.

Every row:

| Key | |
|---|---|
| `number` | the event's number: the same row over time |
| `what` | `"works"`, `"signal"`, `"rockfall"`, `"flood"`, `"tree"`, `"cattle"`, `"points"` |
| `stage` | the words below |
| `clock`, `since`, `until` | clock now; when this stage began; when it should end (-1: over, nothing more comes). Seconds of the railway's clock |
| `edge`, `s`, `dir` | the middle of it: metres along that edge, and the way trains run there (0: both) |
| `metres` | how long it is along the track |
| `side` | -1 or 1: the side of the track (right-hand of the edge's own direction is 1) men and heaps are on: away from the other track |
| `seed` | an int for whatever is drawn at random |
| `near` | metres from the front of the nearest train that comes towards it on this track (INF: none within 3 km) |
| `on` | whether a train stands or runs on the place |
| `flags` | men who show something to trains: `[{edge, s, dir, shows = "red" / "green" / "none"}]` |
| `boards` | `[{edge, s, dir, board = "caution" / "speed" / "end", kmh}]`: temporary, for trains running `dir` |

By `what`:

| `what` | stages, in order | more keys |
|---|---|---|
| `works` | `"shut"`, `"slow"` (men stand clear when `near` < 700 or `on`), `"after"` (packing up, heaps) | |
| `rockfall` | `"shut"`, `"slow"`, `"after"` | `done`: 0 (all on the track) to 1 (cleared), rises during `"shut"` |
| `tree` | `"shut"`, `"after"` | `done`: 0 to 1, as above: branches off, trunk cut, pieces rolled aside |
| `flood` | `"rising"`, `"water"`, `"falling"`, `"after"` (mud, wet ballast) | `water`: metres of its surface above the rail head (below 0: under it; sleepers' top is about -0.17, at most +0.03) |
| `signal` | `"failed"`, `"mending"` (the maintainer is there), `"after"` | `signal_id`; `leave`: a train has leave to pass it at red (the man shows green then) |
| `points` | `"stuck"` (nobody there yet), `"by_hand"` (pointsman and fitter at the machine), `"winding"` (he turns the crank), `"after"` | `points`: the node; `edge` / `s` at the blades; `wound`: 0 to 1 during `"winding"`; `clamped`: they lie wound over and locked |
| `cattle` | `"on"`, `"off"` (beside the line), `"after"` (gone from the track for good) | `count`, `leaves_at` (-1), `whistling` (train ids) |

## Drawing (`game/chaos_view.gd`, `game/chaos/`)

- `chaos_view.gd`, a Node3D child of the world beside the work sites: `setup(world, coordinate_origin, geo)`; `prepare()`, called once behind the
  loading screen after chaos is chosen or loaded: makes and draws once whatever the kinds need; `rows_for_test: Array`, used in place of `scenes()` when not empty.
  With no chaos it makes nothing, loads no scene file and does not process.
- One part for each `what`: `game/chaos/<what>.gd`, `extends Node3D`:
  `static func warm(kit) -> Array` (nodes to be drawn once behind the loading screen), `func setup(view, row)` (make it, in small steps if it is large),
  `func show_row(row)` (up to four times a second). No `_process` of its own unless something moves by script and the camera is near.
- `game/chaos/kit.gd`: what the parts share: figures at work, flags, lamps, boards, heaps, and the placing (`beside(edge, s, side, metres) -> Transform3D`, ground height, clear of trains).
- It is reached as `chaos_view` on `geographic_world.gd` (`game.wv.chaos_view`). `prepare()` is called in the frame the journey is set up in, while `wv.loading` is true; the player's camera draws four
  frames behind the screen while `wv._curtain.revealing` is true: what must be drawn once has to be in front of it then.
- The view knows no rule of the railway. The simulation does not know the view.

## Screens

- The level is chosen on "The weather for your journey" (`game/weather_prompt.gd`, `launch.gd`), handed on as the tree's meta `chaos_level`,
  remembered in `user://disruptions.cfg` section `chaos`; Off the first time. Driving, riding and depot starts. Not in Explore by time, short drives, the benchmark, or a loaded save (it keeps its own).
- `game/disruption_screens.gd _begin()` starts it (with `randi()` as the seed, or `--chaos-seed=`), then calls the view's `prepare()` when there is one.
  For tests from the command line: `--dev-chaos=full`, and `--dev-chaos-now=<kind>[@metres]` puts one ahead of the player's train at once.
- Restart keeps the level and draws anew.

## Who owns what

| Who | Owns |
|---|---|
| **core** | `disruptions/`, `tests/test_chaos*.gd`, `tests/disruption_trial.gd`, `tools/chaos_*.gd` (the trials), `tools/find_cuttings.gd`, `data/scenery/` table and its line in `export_presets.cfg`, `docs/chaos-core.md` |
| **screens** | `game/launch*.gd`, `weather_prompt.gd`, `game/disruption_*.gd`, `game/disruption_sources/`, `main.gd`, `game/controller_*.gd`, `journey_*.gd`, `graphics_options.gd`, `docs/chaos-screens.md` |
| **view** | `game/chaos_view.gd`, `game/chaos/kit.gd`, `works.gd`, `signal.gd`, `cattle.gd`, `points.gd`, the one line in `geographic_world.gd`, `tools/look_chaos.gd`, models of men's gear, `docs/chaos-view.md` |
| **nature** | `game/chaos/flood.gd`, `rockfall.gd`, `tree.gd`, their shaders and models, `game/chaos/sounds.gd` and the sounds of all seven, `docs/chaos-nature.md` |

Nobody touches `sim/`, `tools/native/`, `persistence/` or `data/routes/kerala_coast/`: the day is sealed on them. If something cannot be done without, say what and why.
