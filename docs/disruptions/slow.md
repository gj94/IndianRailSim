# Disruptions: speed held down

Built 25 December 2026 on `docs/disruptions/base.md`. Three kinds (`disruptions/kinds/`):

| Kind | What happens |
|---|---|
| `slow_order` "Speed restriction" | A caution order: 20 to 45 km/h over some hundred metres to 2 km, for hours or the whole day, because of track renewal, new ballast, a weak bridge (only where the map has one) or a flawed rail. The day's orders are known from its beginning. |
| `heavy_rain` "Heavy rain" | Only where the weather over the map really has it. 60 km/h in heavy rain, 45 in a cloudburst, both tracks. At a low place the water rises: 20 km/h when it is at the sleepers, the line closed when it is over the rails. Then a patrolman walks the stretch, the first train goes at 20, the next at 45, then line speed. |
| `train_limit` "Train may only run slowly" | One train at 50, 60 or 75 km/h (broken spring, flat wheel, brakes shut off), until it stands at a station after 35 to 80 minutes. The dispatcher gives it a place behind the expresses, so faster trains are let by. |

Shared code: `disruptions/slow_orders.gd` (an order, when it comes into force, the driver's list and notices, the
boards), `slow_table.gd` (what slow stretches cost each train, for the estimates), `edge_limits.gd` (limits changed
without a pause), `local_weather.gd` (the rain at a place). Tests `tests/test_slow_orders.gd`; the measured hour
`tools/slow_window.gd`.

## How a limit works

It is the elephant limits' way of working: the limit is the track's own `speed_limit`, so every driver, the look-ahead,
the native core, the forecasts, the HUD and the journey report read one number, and a train is held by the lowest limit under
any part of it. It speeds up when its last coach is off.

- **It never begins under a train or just before one.** It waits until no train is on the stretch faster than the
  limit, and none is nearer than 1.5 km or than it needs to brake as usual (`SlowOrders.hold`, each track by itself). So
  nobody is caught by it, an AI train or the player. Taken off, it is off at once.
- It is made of whole pieces of track (125 to 1 000 m on the shipped map).
- Only on plain line, never on a station's roads: there is no other road there the dispatcher could prefer, so the
  base's note (a limit does not change the road preferred) does no harm here.

## The dispatcher and the arrivals shown

- The long forecast (`DispatchForecast`: overtakes) already read every limit; it is told of a change in the same second.
- The short estimate (`DispatchPrediction`: crossings, whom to hold for whom, the desk's next call) and the player's arrival
  (`ServiceProgress`) knew a train only by its cruising speed. They now add what each slow stretch **on that train's booked
  way** costs it: the slower run, its whole length over the end, braking and picking up. A train that turns off
  before the stretch, or runs the other way, is not touched. (Limits that are always there are still not in these estimates, as before.)
- The table is made anew when limits change; without a slow stretch both estimates are the old ones to the bit.

## The pause of 77 ms

Gone. Changing a limit threw away the native mirror and the native forecast, which were then built from 5 000 pieces of track in
script. `edge_limits.gd` keeps the lists that do not change (made 600 pieces a second after disruptions are chosen) and
sends the native side the new speeds. Measured on the shipped map at 08:00: before, 54 to 60 ms in the step and 25 to 32 ms for the
forecast; now 1.9 ms, 2.0 ms and .3 ms for the estimates. The answers equal those of a mirror and a forecast made anew (two tests).
A road given up in the step before a limit
changed left its claim in the mirror at first: a Vande Bharat stood 41 minutes at an automatic signal with nothing ahead of it. Found by the 18:00
window, mended, and tested with a change every second. On the day, 18:00 to 19:00, the new way and the old (`--anew`) end in the same state to the bit.
The native library is unchanged. The elephant limits still use the old way twice a day (06:00, 18:00): `apply_timed_limits`
could call the same code, but that is the normal day and was left alone.

## The weather

`local_weather.gd` reads the game's own field (`game/weather_field.gd`): a pure function of preset, seed, sliders, place and
the railway's clock. A disruption writes those down in its place when it begins, so it is saved with it and repeats exactly. It is the
journey's weather (`WeatherState.field`, or the fixed level) at that moment; `Disruptions.choose(w, {weather = {preset, seed, tuning}})` names another
(tests, replays). So **the same day needs the same disruption seed and the same weather**. If the player changes the
weather in the middle, one going on follows the old weather to its end; new ones follow the new.

- On a dry day it is never drawn. Asked for by name (`mode = "one"`) where it is dry, it makes a storm of its own, which **the sky does
  not show**.
- Low places come from the heights of the rails in the map: a dip with the line rising at least a metre or so both ways
  within some 3 km, or the flat land by the sea (rails under 8 m; the map has none under 4.5 m). On a slope the water runs off: there only
  the speed limits come.
- The water is a simple tank: it rises 1 400 mm an hour for each 1 of rain (the weather's 0 to 1) above .35, falls 480 mm an hour otherwise,
  from 400 mm under the rail's top; at the sleepers at 150 under, off again at 120 under. A storm of .9 has to stand over a place for about half an hour.
- A closure is at most 30 minutes, then the patrolman's walk of 5 to 10 minutes. (40 and up to 20 at first: K1 stood 30 minutes at Alappuzha and a local 63 behind another train.)

## For the other PC

**1. The boards.** `preload("res://disruptions/slow_orders.gd").boards(world, order.edges, order.kmh)` for each row of `SlowOrders.list(world)` with
`boarded` true gives them in the shape of `TrackSpeedBoards.build()`: `{kind, edge, s, dir, limit (m/s), route, source, clearance, temporary = true}`; `edge` and `s` are the exact
place, `dir` the way of the trains they speak to; on the left of the track.
- `caution` (yellow fishtail): 1 200 m before the speed board, 1 230 m before the stretch; on each line where two come together within that.
- `speed` (yellow triangle, the number in km/h): 30 m before the stretch.
- `termination` (yellow disc, T/P): the longest train in the game and 25 m, rounded up to 50, beyond the end (`clearance`).
Draw them from when the order is known (`list()` has rows not yet in force) or from `in_force`; take them down when the row is gone. Heavy rain has none
(`boarded` false): the driver has the paper and the notices. **The permanent boards** (`track_speed_board_view.gd`, `TrackSpeedBoards`) read `speed_limit` when they are built: a game
loaded with an order in force would get them at the lowered speed. Read there `world.disruptions.own_limit(edge)` when `world.disruptions != null`, else `speed_limit`.

**2. The HUD's limit**, `game/main.gd` line 1017: replace `limit = world.speed_limit_for(train),` with

```gdscript
		limit = minf(world.speed_limit_for(train), world.disruptions.train_limit(train.id)) if world.disruptions != null else world.speed_limit_for(train),
```

**3. The driver's paper**: `SlowOrders.list(world, train.id)` gives the orders on the rest of his way in order, `SlowOrders.words(row)` one line each
("30 km/h between A and B, km 34.2 to 35.0: track renewal (06:00 to 14:00)"), `row.ahead` metres to it, `row.in_force`. Without a train: all of them, for the desk. The
notices (list, reminder 6 km before, last coach off) come through the feed for a train at the controls.

**4. The patrolman**: `heavy_rain.gd` `patrolman(run)` gives `{edge, s}` while he walks. `run.data.water` is the water in mm from the rail's top (0: level with it), `run.place.low` the piece it stands on.

## For the journey report (game/journey_record.gd, not changed here)

Track limits need nothing: `_handling` reads `w.speed_limit_for(t)`, which is the limit in force under the whole train, temporary ones included. A limit for
one train (this kind, and the 15 km/h past a failed signal) is not a track limit and is **not** judged today. In `_handling`, replace

```gdscript
	var limit := w.speed_limit_for(t)
	var over := v - limit
	if over > SPEED_TOLERANCE and now - w.timed_changed_at > LIMIT_CHANGE_GRACE:
```
with
```gdscript
	var limit := w.speed_limit_for(t)
	var graced: bool = now - w.timed_changed_at <= LIMIT_CHANGE_GRACE
	if w.disruptions != null and w.disruptions.train_limit(t.id) < limit:
		limit = w.disruptions.train_limit(t.id)
		graced = now - w.disruptions.train_limit_since(t.id) <= 60.0 # he has to come down to it from line speed
	var over := v - limit
	if over > SPEED_TOLERANCE and not graced:
```
To say which limit it was: `SlowOrders.under(w, t)` gives `{kmh, why, where}` of the order holding the train down where it is, or `{}`. `_running` may stay as it is (`t.max_speed` is lowered with the limit).

## Changed in the base

- `kind.gd`: `longest()` (was the constant of three hours), `counts()` (a slow order takes no place of the few that may go on at once), `for_the_day()` (what is known from the
  day's beginning, from the seed and the track alone: "A few" 4 caution orders on the whole railway, "A bad day" 9), `notice()` (each second between warning and beginning).
- `run.gd`: `rank_train(id, priority)`, effect `train_rank`.
- `control.gd`: `train_limit(id)`, `train_limit_since(id)`, `own_limit(edge)`, `slow` (the table), `weather`; the day's orders; saves gain `ranks`, `day`, `weather` (older ones load).
- `sim/dispatch_prediction.gd`, `sim/service_progress.gd`: the slow stretches, skipped by a null test without disruptions.

## Assumed, not looked up

The board distances are the ones already in `docs/speed-boards.md` (with its sources). Assumed: the speeds, lengths and hours of each kind of work; 60 and 45 km/h in rain; 20 km/h with water at the
sleepers and for the first train; closed as soon as it is over the rails; a patrolman before the first train and 45 km/h for the next two; the speeds for each fault of a coach; that it is put right
at a station.

## Proof (25 December 2026)

`tools/slow_window.gd` on the shipped day. Lateness: minutes late of all trains together, with minus without, every five minutes.
"Said": how far the arrival shown for the next call was from the real one, middle of all askings once a minute, for trains with the slow stretch
before that call; for all other trains it is 50 to 58 s on every window (they arrive a little later than said: fixed limits are not in it).

| Window | Where | Lateness, with minus without | Longest wait (without) | Said |
|---|---|---|---|---|
| slow order 05:00, 56 min | 45 km/h, Iravipuram-Mayyanad | -16 to +3 | 8.5 (15.8) | 247 s |
| slow order 08:00, 56 min | 30 km/h, **single line** Alappuzha-Punnapra | -1 to +14, +7 at the end | 12.5 (12.5) | 44 s |
| slow order 13:00, 56 min | 30 km/h, Thiruvananthapuram North-Pettah | -8 to +5 | 19.9 (19.9) | 176 s; without the new estimates 446 s |
| slow order 18:00, 35 min | 20 km/h, **single line** Palliyadi-Eraniel | -13 to +28, **+111 at the end** | 37 (31) | 23 s |
| rain 05:00, real weather | Changanassery-Tiruvalla, closed 20 + 8 min | 0 to +18 | 15.2 (15.8) | 16 s |
| rain 08:00, own storm | **single line** Alappuzha-Punnapra, closed 26 + 14 min | up to +101 twenty minutes after opening | 29.6 (12.5) | 59 s |
| rain 13:00, real weather | Karunagapalli-Sasthankotta, water at the sleepers only | up to +28, +7 at the end | 19.9 (19.9) | 87 s |
| rain 18:00, real weather | Mulanturutti-Kanjiramittam, closed 28 + 10 min | up to +52 when the first hour and a half ended | 46.6 (31.0) | 53 s |
| slow train 05:00 | M059 at 50 km/h, 25 min | -4 to +11, 0 at the end | 8.5 (15.8) | |
| slow train 08:00 | K1 at 75 km/h, 28 min | -1 to 0 | 12.5 (12.5) | |
| slow train 13:00 | M051 at 60 km/h, 40 min | up to +50, -9 at the end | 28.1 (19.9) | |
| slow train 18:00 | 50 km/h, 25 min | -5 to +25, +5 at the end | 31.0 (31.0) | |

In every one: no safety event, no two trains on one block, no train above a limit under any part of it (looked at every second; the two readings at 18:00:07 are the
game's own elephant limits beginning under two trains), and every train on its way but those named. The rain at 05:00, 08:00 and 13:00 was run with the longer closure. The rain at 18:00 was run on to 20:10: every train on its way.

That long window showed one more fault, mended after it: the stretch stayed at 20 km/h for 30 minutes after the line was opened, because it waited for a moment with no train on it, and trains
follow each other then. Now 45 km/h comes when the first train is off it. **The day has not been run with that mend; it makes the recovery quicker.**

Rain "real weather" is a place found by `--wet` in a preset with a fixed seed (`widespread:5`, `coast:3`, `coast:7`). The rain at 08:00 was a storm put on a single line.

Both were run again on 25 December with everything joined (the last form of `heavy_rain`), no unsafe state in either. 08:00: closed 26 minutes, the
longest wait 26 (K1), lateness in all 80 minutes above the day without at 10:30 and falling slowly, on a single line with four crossing trains. 18:00: the longest
wait 46.6 minutes (L116; 31 without), as before.

Small lines (tests, twice each, the second time through a save): every train at its last call, the same state to the bit; on the single line with six
crossing trains slow orders and rain begun after 10, 400 and 900 s, a slow train after 60 and 600 s. The sweep over
several moments was made before the last changes to `heavy_rain`; the tests that stay have one moment each.

Seal: `tools/reseal-day.mjs --check` says "NOT sealed", as for the base; two more files under `sim/` are changed (`dispatch_prediction.gd`,
`service_progress.gd`), both only behind `w.disruptions != null`. The one reseal of the base covers them; the day need not be made anew.

Not proved:
- **How long the busy single line Palliyadi-Eraniel takes to recover from 20 km/h in the evening**: 111 minutes more in all when the window ended, 24 minutes after the order.
- An hour of the shipped day with the last form of `heavy_rain` (closure of 30 minutes at most and the mend above together); the small lines have it.
- The arrival shown does not know when a closed line will open: trains held by one came 17 minutes later than said (middle), some 27. The HUD's own line "the wait can change the arrival time" stands beside it.
- A whole day, and "A few" or "A bad day" with these kinds on the shipped map; a save in the middle of one of them on the shipped map.
- Nothing has been seen on a screen: notices, boards, the HUD's limit.
- The estimate still says too little (3 to 4 minutes) for a long run without a call over a slow stretch: it knows no other limits, as before; and an order that ends before the train
  comes to it is reckoned with all the same (4 to 5 minutes too much).

## Left out

An over-wide load: the day has no goods trains. A driver who is told of a new order at a station on the way by the station master's paper: the notice stands for it.
