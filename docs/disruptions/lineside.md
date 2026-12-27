# Disruptions: people, animals and level crossings

Four kinds on the base of `docs/disruptions/base.md` (which is changed nowhere: no file under `sim/`, no
file of the base, no data). Code: `disruptions/kinds/chain_pulled.gd`, `animals_on_line.gd`,
`crossing_fails.gd`, `passenger_ill.gd`; what they share: `disruptions/lineside.gd`. Tests
`tests/test_disruption_lineside.gd`; windows of the day `tools/lineside_windows.gd`.

## What happens in each

| Kind | The driver | The desk | The passengers |
|---|---|---|---|
| **Alarm chain pulled** | "Brake pipe pressure is falling by itself": the train brakes to a stand and cannot be released. He is told where he stands, that his assistant and the guard walk along the train, what they found and in which coach, then "The guard shows green: whistle and go on." | Which train, where, whether it stands across points or on a bridge, about how long; the cause; how long it took | Told, and told when all is well |
| **Animals on the line** (cattle; an elephant in the forest) | The first to come sees them 1,200 m off (1,000 by headlight): whistle, slow down, stop short if they stay. Trains after him have a caution order some 4 km ahead: 30 km/h over 400 to 900 m, whistling, ready to stop. One warned train in five finds them back on the line | The first driver's report (or the forest watchers', for an elephant). When the time is up: "K1 has come over the stretch and seen no animals. Take the caution order off?" Kept on, it is asked again ten minutes later, twice at most | "We are waiting for cattle to leave the line." |
| **Level crossing gate failed** | A caution order 4 km ahead; whistle, stop short of the road, wait for the gateman's green flag (lamp by night), over at a walking pace | Which crossing, why, that a fitter is coming; a second man after ten minutes; mended | Why they wait |
| **Passenger taken ill** | Which coach, and that help is at the next call: run there as booked; wait there | Call a doctor to that station, keep its road clear, a few minutes longer | "Is there a doctor on the train?"; thanks for waiting |

Chances (`weight`, beside a signal failure's 1): chain 1.5 (0.5 from 23:00 to 05:00), likelier the more calls a
train has in the next hour, a fifth of that in a Vande Bharat; three times in four as it draws away from a station.
Animals 1.0 by day, 0.5 in the dark; open line only, never a station, a bridge or a tunnel. An elephant only on
track that has the railway's own elephant limits (`timed_limits` whose name begins with "elephant"): one in three of
the draws in the dark, one in seventeen by day. Crossing 0.9 (0.3 at night), busier roads more often. Ill 0.7.

## What is certain

- **An animal is never where a train is.** It comes onto the line only while every train on its way there is farther off
  than it is seen from, and than it needs to stop with 300 m to spare. It has left before a train could reach it: at
  the latest when a train is at 1.3 times its full-brake distance and 4 s, or at 90 m, whatever the driver does. The tests look at it every second.
- **No train of the computer's crosses a road that is not stopped.** Only a driver at the controls can go over too soon;
  the notice then says that the road had been stopped in time and that the gateman reports it.
- No word of harm in any notice (a test looks for them).
- A driver at the controls is only told; his train is never slowed or held, except by the chain itself and while the ill
  passenger is looked after (the brake, by the base's `stand`).

## How it works

`lineside.gd` works out once, at the start, the track of 4 km that leads to the place (`leading`), so that each second a
train is asked for with one look in a table; only those on it are followed along the points as they lie (`metres_to`).
An AI train is slowed by its own speed limit, which follows a braking curve second by second (`slow`), and brought to a
stand at a point that has no signal (`stop`: a crawl, then the base's `stand`). Between those the train is left
alone, so the dispatcher's forecasts see a slow train only while it is one. The level crossings come from the file
they are drawn from (`data/terrain/level_crossings.json`), found by crossing the road's line with the tracks; no station, line or crossing is named in the code.

**Level crossings and the signals.** The interlocking knows nothing of the 585 crossings: they are drawn, and their
gates follow the trains (`game/level_crossing_view.gd`). So a failed gate is worked as at one that is not
interlocked: a caution order to every driver. No signal is held, which would stop trains up to a kilometre short of
the road.

## Hooks for the other PC

1. `game/main.gd`, in the keys, at `KEY_H:` beside `audio.horn()` (and where the pad sounds the horn, if not by the same key):
   `preload("res://disruptions/lineside.gd").whistled(world,train.id)`. Animals ahead then move off sooner. Without it they still leave in time.
2. The cab: `Lineside.orders(world, train.id)`, once a second: `[{metres, kmh, text}]`, the nearest first: "in `metres` run at
   `kmh`" (0: stand there; `metres` at or below 0: from here). A line such as "Stop short of level crossing 138 · 1.2 km".
3. `Lineside.scene(world)`: what is to be seen and heard, once a second or oftener. It is empty with nothing going on.

| Row | What to show | What to hear |
|---|---|---|
| `{what="crossing", id, number, tracks, boom, road_stopped, flag, men, whistling}` | The crossing `id` is the key of `level_crossings` in `geographic_world.gd`. Its barriers stay about half down, one bent, whatever `crossing_state()` says, and its road lamps flash. `road_stopped`: road vehicles wait at the STOP lines as at a closed gate (they may cross, slowly, while it is false). `men` (1 or 2) gatemen beside the track at the gate on the side the train comes from; `flag`: "red", "green" or "": what the man holds towards the train, a hand lamp of that colour by night | Trains named in `whistling` sound long blasts; bicycle bells and horns of the waiting road |
| `{what="animals", animal, count, edge, s, tracks, metres, on_line, leaves_at, side, whistling}` | `count` cattle (or one elephant) at `graph.position(edge, s)`: standing on the tracks of `tracks` while `on_line`, else grazing 8 to 15 m beside the line on `side` (+1 right of the edge's direction, -1 left). When `on_line` turns true they walk on over some 10 s (a train is a kilometre off or more); when it turns false they walk off to `side`, **within 8 s**, and are never faded out or overlapped by a train. Trees within the stretch may hide the elephant before and after | Lowing, or one trumpet far off, when a train whistles; `whistling` trains sound their horns every ten seconds or so |
| `{what="chain", train, stage, car, hiss, assistant_at, guard_at}` | `car`: the place in `Stock.formation`: a man at that coach's end, outside. `assistant_at`, `guard_at`: metres behind the front of the train where the two walk on the ballast, with torches by night. Windows and doors with heads looking out | `hiss`: air escaping under coach `car` from the pull until the chain is put back; the brake going on hard; then the pipe charging |
| `{what="ill", train, stage, car}` | On the platform beside coach `car` while `stage` is "with the doctor": two people with a wheelchair or a stretcher bag, one in white, and a small group. No picture of the passenger is needed | Nothing but the platform |

AI trains' horns are the other PC's (`game/horn_practice.gd`); `whistling` lists the trains that ought to sound them.
Notices, requests and the start choice come through the base's hooks; no more are needed.

## Assumed, not looked up

The gate: trains stop at every failed gate, 30 m short; 1 to 2 minutes to stop the road alone, half that with two men; 8 km/h
until the engine is 20 m past it. Animals: 30 km/h, resumed when the front of the train is past the stretch. The chain:
45 s to set out, 1.2 m/s beside the train (0.9 by night), 1 to 2.5 minutes to put it back; both men are back aboard
by then. A Vande Bharat's alarm is told of in the same words as a chain. The ill passenger waits for the
next booked call: a train that runs on for more than 20 minutes is not chosen, and no extra stop is made.

## Limits

- A train whose road through a station is not set yet is told of the place only when it is (it is
  followed along the points as they lie).
- Standing at a gate, a train can block a junction behind it for one or two minutes.
- The computer's drivers do not sound a horn for these places by themselves yet (above).

## Where to see each

- **Level crossing gate failed: only on the shipped map.** The made-up lines have no level crossings, so there `pick()` finds
  no place and `weight()` is 0. On the day, `{mode = "one", kind = "crossing_fails", train = "S067", after = 30, seed = 1}` from
  the 08:00 state fails number 110 between Kalavur and Tumboli (single line; `lc:3028:48406`, 642 m along `KAVR_TMPY_M3`); S067
  is the first to come to it, L005 and L081 are among those after it. At 13:00, train M007: number 295 between Mavelikara and
  Kayamkulam Junction. For a picture without a crossing, a made-up line takes a place given by hand
  (`tests/test_disruption_lineside.gd`, `_road()`): notices, `orders()` and the stop are then the same, and there is no gate to draw.
- Any crossing: `Lineside.crossings_on(world, edge)` gives those on a piece of track, `kind.place(world, row, edge)` the place for `choose`.
- An elephant: `Registry.kind("animals_on_line").elephant(world, {rng = rng, train = ""})` gives a place in the forest if a train is on its way
  there; at 21:30, `WRA_ETMD_D5` between Walayar and Ettimadai.

## Proof (25 December 2026)

- **Nothing chosen**: `git diff 5fa22add -- sim game data persistence` is empty; nothing of this is loaded until a disruption is chosen.
  `tools/reseal-day.mjs --check` names the same seven files under `sim/` as the base does, and no other: no reseal or re-make for these kinds.
- **Small line and single line**, 191 runs, one disruption each, from 10, 400 and 900 s: gates at 9 places (27 runs), animals at 18 (54), the
  chain for 74 pairs of a train and a piece of track (it was pulled in 31; in the others that train never came there), the ill passenger in
  each train (36; held in 21, the others were nearly at their last call). Every train at its last call, no safety
  event, no animal within 85 m of a train, no train on a road that was not stopped. (The animals' runs on the first piece of the
  single line failed at first: they could step on behind a train's engine, beside its coaches. Mended.)
- **Tried to lock it up**: 40 runs of the single line with six crossing trains, five disruptions in each at random moments and places (two or
  three chains, a gate, animals, often at the same time): every train finished. The last four also with the script asked beside the native core: 0 differences.
- **Saved and loaded** in the middle of each kind: the same state to the last bit (`test_saved_and_loaded_in_the_middle_of_each`).
- `tests/test_disruption_lineside.gd` 11 of 11, `tests/test_disruptions_base.gd` 21 of 21.
- **The day**: windows of 75 minutes with and without (`tools/lineside_windows.gd`), below. In every one: the disruption ended, no train stood 20 minutes at the
  end, no safety event.

"Late" is the base's sum over the railway, in minutes, of each train's lateness at its last call made; the difference is what the
disruption cost. "Later by 2": trains more than two minutes later at the end of the window than without. "Longest wait": of a
train that waited half a minute or more longer than it would have.

| From | Where | Kind | It lasted | Late without | with | Later by 2 | Longest wait |
|---|---|---|---|---:|---:|---|---|
| 08:00 | single line, Alappuzha | cattle | 08:00:31-08:47:14 | 542 | 542 | S067 +2.2 | S019 2.9 min at Mararikulam from 08:54:08 |
| 08:00 | single line, Alappuzha | chain, across the points | 08:00:31-08:08:01 | 542 | 549 | L005 +6.2, S067 +2.6, L081 +2.6 | L005 7.1 min at Kalavur from 08:09:51 |
| 08:00 | single line, Alappuzha | gate | 08:00:31-08:37:58 | 542 | 548 | L005 +6.1, S067 +2.2, L081 +2.1 | L005 4.3 min at Kalavur from 08:09:51 |
| 08:00 | single line, Alappuzha | ill | 08:00:31-08:09:49 | 542 | 558 | S067 +8.8, L081 +5.1, L082 +2.2 | S067 9.3 min at Alappuzha from 08:03:30 |
| 10:30 | single line, Alappuzha | gate | 10:30:30-11:02:56 | 736 | 741 | M114 +2.4, L007 +2.4 | L007 2.8 min at Alappuzha from 10:56:07 |
| 13:00 | Kayamkulam Junction | cattle | 13:00:30-13:45:17 | 956 | 963 | M007 +2.3 | L017 6.8 min at Ochira from 13:48:12 |
| 13:00 | Kayamkulam Junction | chain, across the points | 13:00:30-13:17:43 | 956 | 970 | M067 +4.4, L083 +3.5, M007 +3.2, L084 +2.0 | L083 2.9 min at Mararikulam from 13:39:14 |
| 13:00 | Kayamkulam Junction | gate | 13:00:30-13:37:58 | 956 | 961 | M007 +2.3 | L017 6.8 min at Ochira from 13:48:12 |
| 13:00 | Kayamkulam Junction | ill | 13:00:30-13:15:25 | 956 | 962 | M007 +2.1 | M007 5.6 min at Kayamkulam Junction from 13:09:53 |
| 17:30 | Shoranur Junction | cattle | 17:30:30-18:09:46 | 1614 | 1616 | none | M096 10.4 min at Shoranur 'A' Cabin from 18:01:25 |
| 17:30 | Shoranur Junction | chain, across the points | 17:30:30-17:51:33 | 1614 | 1615 | none | M116 2.9 min at Shoranur 'B' Cabin from 17:48:41 |
| 17:30 | double line, Thrissur | gate | 17:30:30-17:52:17 | 1614 | 1616 | V013 +2.2 | V013 1.6 min between Thrissur and Ollur from 17:37:43 |
| 17:30 | Shoranur Junction | ill | 17:30:30-17:47:50 | 1614 | 1615 | none | M116 2.0 min at Shoranur Junction from 17:45:54 |
| 21:30 | forest, Walayar | elephant | 21:30:30-22:12:05 | 2387 | 2389 | M031 +2.3 | M031 1.5 min between Walayar and Ettimadai from 21:42:55 |
| 21:30 | Palakkad Junction | chain, across the points | 21:30:30-21:49:43 | 2387 | 2387 | none | S017 3.1 min between Palakkad Junction and Kanjikode from 21:46:38 |
| 21:30 | Palakkad Junction | ill | 21:30:30-21:46:22 | 2387 | 2387 | none | S017 2.2 min at Palakkad Junction from 21:44:18 |

The chain and the ill passenger "last" from the choice, before the moment came. No gate had a train near at Palakkad, Shoranur and Kottayam in those
windows, and no train came near Nagercoil or Kulitturai early: no place, not a failure.

The times until normal are not a clean number here: after a disturbance other trains cross and overtake in another
order, so single calls differ by some minutes either way until the end of the window, with the total hardly changed.

## Not proved

- A day drawn from a seed (`few`, `bad`) with these kinds. An hour from 17:00 as a bad day (seed 4) drew one chain in an express that made no
  call, and it was never pulled: nothing went wrong, and nothing was shown. Since then such a train has it pulled on the way after 8 minutes
  (tested on the small line, not on the day). The windows above were run before that change; none of them had such a train.
- A failed gate at night on the day: its four windows are 08:00, 10:30, 13:00 and 17:30.
- Whole days, and these kinds together with the others' (the joining agent runs them).
- Nobody has seen or heard any of it: the notices were read as text; `scene()` has been looked at by no picture.
- A run at the controls was tried only by tests on the small line (one who does not slow down, one who whistles, one who stops at the gate).
- The cost in the game: a tick of one of these takes about half a millisecond a simulated second (PC full); the choice of a
  place about 50 ms once, 35 of them the base's look along the trains' ways.
