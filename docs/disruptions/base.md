# Disruptions: the base

Built 25 December 2026. Things that go wrong on the railway: chosen by the player, off by
default. This file is for whoever adds a kind. Code: `disruptions/`; hooks in `sim/`
listed below; tests `tests/test_disruptions_base.gd`, helper `tests/disruption_trial.gd`,
window of the day `tools/disruption_window.gd`.

## Add a kind in one file

1. Write `disruptions/kinds/<name>.gd`, extending `res://disruptions/kind.gd`. The folder is
   looked through; there is no list to edit.
2. Write `tests/test_disruption_<name>.gd` (below). Notes go in `docs/disruptions/<name>.md`.

```gdscript
extends "res://disruptions/kind.gd"
## An alarm chain is pulled: the train stands till the guard has looked.
const Places := preload("res://disruptions/places.gd")

func id() -> String: return "chain_pulled"          # used in saves: never change it
func title() -> String: return "Alarm chain pulled"
func weight(_w) -> float: return 1.5                # how often, beside the others

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:   # {} = nowhere sensible now
	var trains := Places.running(w, ctx.train).filter(func(t): return t.speed > 10.0)
	if trains.is_empty(): return {}
	return {train = trains[ctx.rng.randi_range(0, trains.size() - 1)].id}

func minutes(rng) -> float: return rng.randf_range(4.0, 9.0)

func begin(run) -> void:                             # state the effects, tell people
	run.stand(run.place.train, "the alarm chain was pulled", true)
	run.tell(["driver"], "Brake pipe pressure lost: somebody has pulled the chain. Stop.", run.place.train)
	run.tell(["desk"], "%s has stopped: alarm chain pulled." % run.place.train, run.place.train)

func tick(run) -> void:                              # every simulated second, if it develops
	if run.stage == "" and run.train(run.place.train).speed < .1:
		run.stage = "the guard is looking"
		run.data.found = run.chance() < .3           # run.data is saved; run.chance() repeats

func end(run) -> void:
	run.tell(["driver", "desk"], "Chain reset. Go on.", run.place.train, "clear")
```

The shipped example is `disruptions/kinds/signal_held.gd` (a signal stays at danger).

**The one idea: a kind states, the base does and undoes.** A kind only says what is true now
(`run.hold_signal(...)`, `run.lift("signals", id)`). The base puts the statements of all runs
together, makes the railway follow, and puts everything back when no run states it any
more. Never write a signal, limit, brake or hold yourself: it would not be undone, saved, or
shared with another disruption on the same place.

## What a kind can state (`disruptions/run.gd`)

| Statement | What happens | Native core |
|---|---|---|
| `hold_signal(sid, why)` | stays red (also to look at); goes to danger once no train is too close to stop; trains stop, ask, and pass on an authority at 15 km/h | reads the signal's empty route |
| `show_occupied(edge, why)` | no road over it; the signal before it is passed on an authority, unless another way round is open; no plan counts on it | the same |
| `stick_points(node, why)` | only roads over the points as they lie can be set; no throwing by hand; no train is planned onto a road it could not get to, or not out of again (`roads.gd`) | the same |
| `block(edge, why)` | nothing is sent onto it, authority or not; no plan counts on it. With the name of a set of points: no road over them, either way | the same |
| `close(edges, why, who)` | no train is let in from outside: kept at the last signal the dispatcher works, looking on through automatic signals; one inside runs on. `who` "electric": only those | dispatcher only |
| `avoid(road, why)` | the dispatcher plans nothing over a station road (one cut off by stuck points) | dispatcher only |
| `limit_speed(edges, kmh)` | the edges' own `speed_limit`: AI drivers brake for it, forecasts know it. At once, also under a train: use `slow_orders.gd` `hold()` (docs/disruptions/slow.md), which waits for a gap | told the new speeds (`edge_limits.gd`, 4 ms) |
| `limit_train(id, kmh)` | the train's own `max_speed` | reads it |
| `rank_train(id, priority)` | its place among the trains (`dispatch_priority`), never higher | reads it |
| `reduce_power(id, share)` | the train's own `max_power` (0 = none: it coasts) | reads it |
| `cut_overhead(edges, why)` | electric trains whose front is on it have no power | reads `max_power` |
| `stand(id, why, hard)` | brought to a stand and held by its brake; the brake cannot be released; not counted on to go on | emergency trains are the script's turn |
| `unreliable(id, why)` | no new road for it, no plan that needs it to move | dispatcher only |

`lift(effect, key)` takes one back early (effect names: `EFFECTS` in run.gd: `signals`, `points`,
`shows`, `shut`, `closed`, `avoid`, `edge_speed`, `train_speed`, `train_rank`, `train_power`, `dead`, `standing`,
`unreliable`). `why` ends a sentence the player reads at the desk.

**The native core was not changed.** Every means above is state it reads already.

How to choose:
- Dispatcher fooled? State it: a train that will not move is `stand` or `unreliable`; a road that
  cannot be used is `block`, `show_occupied` or `avoid` (roads cut off by `stick_points` are worked out by
  themselves); a line trains should not be let into is `close`
  (use it with `cut_overhead`, and with `block` on the line between stations: with `block`
  alone trains leave the station and stand in the section behind each other).
- A limping engine: `reduce_power` and `limit_train`, not `unreliable`.
- A signal fails at once only if nobody is near: the base waits until no train is within
  its braking distance (`_approach_locked`), so a failure never throws a train past a red.

## A disruption's life

waiting → (warned, if `warning()` gives minutes) → active → over. Times are the railway's
clock. `minutes()` gives the length; `end_in(minutes)`, `finish()` and `can_end()` change it. Whatever a
kind does, it is over after `longest()` (3 hours). `notice()` runs each second between warning and beginning;
`counts()` false: it takes no place of the few that may go on at once; `for_the_day()`: what is known from the day's
beginning, drawn from the seed and the layout alone. `run.stage` is free text for how far it
has come. A kind has no variables of its own: `run.data` is saved.

Order in the second: kinds tick, effects are put together, trains and dispatcher are made to
follow, authorities are looked at; then the railway steps.

## Places (`disruptions/places.gd`)

`signals_ahead(w, ctx, nearest, farthest, sort)`, `track_ahead(...)`: where running trains come soon, so
that somebody meets it (of a few trains drawn by `ctx.rng`, or `ctx.train`). `pick()` runs inside a step of
the game: keep it to some milliseconds, never look along the way of every train. `running(w)`: the trains. `way_ahead(w, t, metres)`, `section(w, edge)` (the plain line between points),
`station(w, edge)`, `stations_near`, `words(w, edge)` ("between A and B"), `exits`, `electric(t)`.
`keeps_a_way(w, edges, points)`: is there another road through each station touched? False on the line
between stations: then it must clear by itself, and soon. `roads.gd` `every_way_stays(w, {points: how they lie}, [roads])`
is the exact form for a station: every way in, out and through, with a road long enough, and a platform where there was one.
`told(w, lie)` puts what stuck points take away in words, `name_of(w, road)` says "platform 2" or "road 5"; `platforms.gd`
`watch()` tells driver and passengers of a changed platform. The base never draws two on the
same station, track or train, if the place names them with the keys in kind.gd (`signal_id`,
`edge`, `edges`, `points`, `station`, `train`).

`signal` is a reserved word in GDScript: hence `signal_id`.

## Authority (`disruptions/authority.gd`)

A train standing ready at a signal kept at danger asks to pass it; the player answers
(`w.disruptions.authority.answer(number, true)`), or after a minute the automatic dispatcher gives it (at
an automatic signal by night two minutes). Refused: asked again after two minutes. Given is not a
green light: the dispatcher still chooses the road, and `RailWorld.set_route` still wants the track
clear of trains, the points set and locked and nothing in the way. Only the failure is left
out of account. Then 15 km/h over the points beyond, or to the next signal at an automatic one.

A kind's own request: `run.ask("go_on", train, "May K1 go on?", wait)` and `answered(run, request)`. It is
always answered: by the player or, after `wait` seconds, "given".

## Choosing

```gdscript
const Disruptions := preload("res://disruptions/control.gd")
Disruptions.choose(world, {mode = "few", seed = 7})     # "none", "few", "bad"; kinds = [...] to restrict
Disruptions.choose(world, {mode = "one", kind = "signal_failed", train = "K1", after = 120, minutes = 12, seed = 7})
world.disruptions.start("signal_failed", {after = 600})    # another, on a railway that has some
```

`world.disruptions` is null with none chosen. Few: about one in 2.5 hours, one at a time. A bad day:
about two an hour, four at most at once. The clock is cut into 20-minute slots; the seed and the
slot's number say whether, when and which, so a day repeats, from whatever time it is
joined. (The place is chosen among what is on the railway then, so a railway the player
has changed can give another place.)

**Which kind comes next** (`control.gd` `turns()`): the draws of a day go in rounds of eight. In each the kinds are shuffled, the heavier
sooner (`weight()`), and each draw takes the next one that finds a place, so none comes twice in a round. `NEAR`: the share of draws whose place
is looked for ahead of the player's own train first. `OWN`: a draw of its own for his engine, only with `own_train`, of the kinds
whose `own_fault()` names the mode; after a trouble of his own train two hours' rest. `heavy()` kinds (`engine_failed`, `heavy_rain`,
`slow_order`) count 0.4 of their weight with "few", and `_fits()` lets no two of them onto one single line. `example()`: no drive is offered with it.

Saved with the railway (`Snapshot.capture`: key `disruptions`, only when there are any). Old saves
load; a save with a kind this build does not have is refused in plain words. Time skips take
a disruption back with them.

## Testing a kind

```gdscript
const Trial := preload("res://tests/disruption_trial.gd")
func test_on_a_small_line():
	return Trial.passes(Trial.small_line, {mode = "one", kind = "chain_pulled", after = 120}, {minutes = 60, save_at = 5, finish = true})
```

`passes()` runs it twice, the second time through a save made at `save_at` minutes (choose it
inside the disruption), and wants: it ended; every train at its last call (`finish`); no train
standing 15 minutes (`patience`); no safety event, no two trains on one block; the same state to
the last bit. When not, the text names each train that stands, where, for how long, the
dispatcher's reason, and the trains it waits for. `Trial.run()` gives the whole report. Note that
`x or "text"` is always true in GDScript: write `true if x else "text"`.

`Trial.single_line` is the harder line: six trains that must cross at stations with two roads each. Run every
kind there too, starting at different moments (`after` 10, 400, 900). It cannot be saved and loaded.

On the shipped day (a minute to load, 5 s a simulated minute):

```
<godot> --headless --path . --script res://tools/disruption_window.gd -- --clock=08:00 --minutes=60 --kind=chain_pulled
```

`--mode=bad`, `--twice` (repeats, through a save), `--script-check` (native core against script: very slow, take five minutes), `--mode=none`
(the same window without, to compare the lateness), `--train=`, `--place='{...}'`.

## Hooks in sim/ (all skipped by one null test without disruptions)

- `rail_world.gd`: `var disruptions`; `step()` first calls `advance()`; `_route_reason` asks `refuses()`; `aspect()`
  shows a failed signal red; `switch_lock_reason`, `release_emergency`; `limits_reset()` after the timed limits.
- `dispatch_planner.gd` `candidates`: `refuses_train()` (closed lines). `_committed_routes`: with disruptions, a train
  just past its starter counts as out on the line on every map (on the shipped map it always did).
- `future_clearance.gd` `owner()`: a road out of use belongs to "@blocked": every plan of the
  dispatcher asks this already (free roads, receiving roads, overtakes, new services entering).
- `dispatch_forecast_input.gd` `claims()`: the same for the overtaking forecast.
- `dispatch_engine.gd` `_evaluate`: the reason the desk shows.
- `world_snapshot.gd`, `skip_history.gd`: saved, loaded, taken back.
- The dispatcher's own tables `inhibited_signals` and `operator_holds` get the value "disruption" beside the
  operator's `true`; the operator's own entries are never touched.

## For the other PC (screens)

- `game/main.gd`, `_ready`, right after `StartupTrace.mark("railway built or restored")`:

```gdscript
	# What goes wrong today (docs/disruptions/base.md); a saved railway brings its own.
	if world.disruptions==null and get_tree().has_meta("disruptions"):preload("res://disruptions/control.gd").choose(world,get_tree().get_meta("disruptions"))
```

  The start screen sets the meta: `{mode = "few", seed = randi()}`. The words for the choice:
  `control.gd` `CHOICES`; for one kind: `registry.gd` `kinds()`, each `title()`.
- Notices: keep the last `seq` shown and read `world.disruptions.feed.since(seq, "driver", train.id)` (or `"desk"`, or
  `"passengers"` with the train ridden) once a second. Rows: `clock`, `level` ("info", "warn", "clear"), `text`.
- Requests to answer: `const Requests := preload("res://disruptions/requests.gd")`: `Requests.open(world)` (rows `number`, `train`,
  `text`, `due`, `yours`); `Requests.answer(world, number, true or false)`. After `due` (railway clock) it is given by itself.
  It has the base's requests (`authority.gd`) and, without any disruptions too, a train that waits for control past a red
  signal; that one cannot be answered (`yours` false: show it without buttons).
- All of this is done: `screens.md`. The line in `main.gd` above is not needed either.
- What goes on now: `world.disruptions.active_runs()`: `kind().title()`, `place`, `stage`, `ends_at()`.
- The desk's "Release operator hold" shows also for a train a disruption holds; releasing it does nothing lasting.

## Assumed, not looked up

15 km/h past any failed signal; about a minute for the written authority, two minutes at an automatic
signal by night; the block beyond must be clear of trains also at an automatic signal (the real rule lets
a driver follow another train at sight); an electric train loses power when its front is under the dead
wire, whatever pantograph it has raised.

## Limits

- The roads the dispatcher prefers (`route_options`, by running time) are worked out once with the limits
  of that moment, so a slow order does not make it choose another road (the same holds for the elephant limits).
- A signal failure turns off the dispatcher's native short cut for approach chains while it lasts (as an operator's
  hold does).
- `way_out` counts a failed train as one that will go on: right, since every disruption ends.
- On a railway the player drives, a train at the controls is told to stop, not stopped, unless `hard`.

## Proof (25 December 2026)

- Nothing chosen: `tools/reseal-day.mjs --only=T010800,T028800,T068400` (03:00, 08:00 and 19:00, ten minutes each at the
  game's step): the world's hash equals the recorded one after every minute. `--check` says "NOT sealed": seven files
  under `sim/` changed. The day needs a reseal (all 64 replays), not a re-make.
- The example on the day: 08:00 for an hour, every train on its way; `--mode=bad` 17:00 for an hour, twice, the second
  time through a save at 17:30 in the middle of the failure: the same state to the last bit.
- Fifteen sorts of effect, each from three moments, on the single line with six crossing trains: all recover.
