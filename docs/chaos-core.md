# Chaos mode: the simulation side

The plan and its reasons: `chaos-mode-plan.md`. How the parts fit together: `chaos-contract.md`. This page: how the core works, its
rules, how to add a kind, how it is proved.

## Files

| File | |
|---|---|
| `disruptions/chaos.gd` | Levels, the plan of a service, when each begins, who is held, `scenes()`, `account()`, `put()`, its part of a save |
| `disruptions/chaos_kind.gd` | What a chaos kind has beside the methods of every kind (`disruptions/base.md`) |
| `disruptions/blocked_line.gd` | One track of a double line shut and opened again: works, tree and rockfall share it |
| `disruptions/kinds/chaos_*.gd` | The seven kinds |
| `data/scenery/cuttings.json` | Where rocks can fall; made by `tools/find_cuttings.gd` |
| `tests/test_chaos.gd`, `test_chaos_saves.gd`, `test_chaos_single.gd` | Small lines |
| `tools/chaos_lots.gd`, `chaos_run.gd`, `chaos_many.gd`, `chaos_steps.gd`, `chaos_prove.mjs` | The shipped day |

`control.gd` makes a `Chaos` only in the mode `"chaos"`. Without it nothing here runs, and the weights of the chaos kinds are 0, so
"A few" and "A bad day" never draw them.

## The plan

Drawn once, in `begin()`, from the seed and the service.

1. **How many**: booked running time by the hours of the level (4.5, 3, 1.5), the rest by chance. Full always has one. Under 45
   minutes: one at most, over in 15.
2. **When**: the journey without its first 10 and last 12 minutes is cut into as many parts as there are events, one in each; at
   least 60 minutes apart on Full, 90 on the others.
3. **Which**: by weight (rain makes flood, tree and rockfall likelier), never the same twice running while another fits.
4. **Where**: a piece of the service's way that suits the kind, and up to five more within ten minutes after it.
5. **Lead**: how many minutes before the train it begins, never under 4: so that he should wait about 12 minutes at most.

On the way (`step()`, once a second): when the train, by where it really is, is as far off as the lead says, the kind's `hinders()` is
asked. If the place will not do, it is asked again each second; under 4 minutes it goes to the next place; with none left it is
dropped. `account()` tells how many were.

## Rules that hold for every kind

- **30 minutes** from the first effect to the last, slow running included. `longest()` makes the base end it.
- **25 minutes**: a train that chaos holds and that has stood so long opens the line ("cleared early").
- **What was said is kept.** It lasts longer than was said only while his train is still coming and is not held: once in each stage,
  to a time that is told once (`Chaos.longer()`). A train that is held has met it: its time is only ever brought nearer, once, when it
  is held, so that it does not wait over 12 minutes (`Chaos.enough()`).
- **One at a time**, and never while anything else goes on.
- Trains are held, never sent past on the other track.

| Kind | Place | Minutes |
|---|---|---|
| `chaos_works` | Double line; trains can wait at the station before, and a road is free there | Shut 8-18, then 20 km/h 6-12 |
| `chaos_tree` | The same | Shut 8-18 |
| `chaos_rockfall` | The same, in a cutting of 2.5 m or more, on the side away from the other track | Shut 10-20, then 20 km/h 5-10 |
| `chaos_flood` | A low place, single line too; over every track there, and every one is fit for it | 15-27 at 20 km/h (10 on short pieces of double line) |
| `chaos_signal` | Any main signal out on the line, single line too | 12-24; see below |
| `chaos_cattle` | Open country, single line too | 10-25, 27 at most |
| `chaos_points` | A station with more than two roads and no single line at it; points that cut off the road he is booked on, and leave every way through the station a road | 15-27, pointsman there after 3-5 |

**Points** begin only if they lie, or are free to be put, against him (`hinders()`), so that he gets another platform, waits, or runs at
15 km/h over clamped points. They move only at the end of the winding, with no road set over them and no train near, so an end in the
middle of it has nothing to undo.

**The signal** has a maintainer at it two minutes before his train, or 45 seconds after it stopped if it came sooner. By the seed he is
let past at 15 km/h while the man works on, or it is mended while he stands there. Both come three to six minutes after he stopped, at
a time that is told once, and never before the man has been there a minute, also when the desk gives leave at once. Trains before his
are let past as at any failed signal.

## Saves

The whole plan is in the save, places included (`save()`), beside the runs. `wrong()` refuses a damaged one with a reason before
anything is changed. The roads from a signal are worked out before the limits of the save are put on the track, because which road is
quickest goes by the limits of that moment (`control.gd _roads_first()`).

## A new kind

A file `disruptions/kinds/chaos_<name>.gd` that extends `chaos_kind.gd` or `blocked_line.gd`, its name in `Chaos.KINDS`, and a row in the
contract. It says: `id`, `title`, `what`, `odds`, `site` (with `edge, s, dir, metres, side, seed, where, minutes, lasts`), `hinders`,
`begin`, `tick`, `can_end`, `end`, `open_early`, `expected`, `waits_for`, `sight`. A kind that is not on plain line has `on(w, leg)`.
One more name in `KINDS` changes what every seed draws.

## Proving it

A run fails when something is unsafe, a train does not finish, a train stands over 45 minutes that does not in the twin, the delays grow
in the second hour after an event instead of dying away, or a promise to the player is not kept (his wait, 30 minutes, not missed). Other
trains over 15 minutes later an hour after are to be explained; 5 to 15 minutes is only counted: chaos may affect them. The measure is
a twin: the same railway without the events, with creeping trains let go as below (`--judge`), because that alone moves single trains
by 10 to 25 minutes both ways. An explanation follows a late train back to whom it stood behind, six steps at most: because of the
event, order fell out differently (the first one was on time; chaos may still have changed the order), or not known. `--to-end` goes on until every train is home, `--twin` is
the same journey without its events, and `--trail=<file>` writes what every train does and whom it waits for, to lay the two beside
each other.

```
node tools/chaos_prove.mjs --runs=A,B,C,D,E --jobs=3        # goes on where it was stopped
node tools/chaos_prove.mjs --runs=B --first=12              # the first dozen
node tools/chaos_prove.mjs --runs=F --jobs=2                # one of each kind in the rush, until every train of the day is home
node tools/chaos_prove.mjs --report                         # the table of what is there
<godot> --headless --path . --script res://tools/chaos_run.gd -- --service=K1 --seed=1 --say     # one journey, told
<godot> --headless --path . --script res://tools/chaos_steps.gd -- --profile                     # how long the steps take
```

## What the trials have shown (27 December 2026)

- **Lock-up**: 200 railways, 100 single-line and 100 small, all seven kinds, up to three at once: none locked up.
- **To the end of the day**, one event each, until every train was home: nobody missing in any. "Others" by the plain day, minutes later on average.
  By their twins all passed too: the others between -0.1 and +0.2 at the end, no train over 15 minutes later (V007 was not taken to its
  twin beyond the morning).

| Kind | Train, place | Lasted | He waited | He at his end | Others | Longest stand |
|---|---|---|---|---|---|---|
| works | V002, Aluva | 20 | 4.2 | 0.0 | -0.2 | 38 |
| tree | M130, Perunguzhi | 12 | 3.5 | +3.4 | -0.1 | 38 |
| rockfall | S053, Lakkiti | 25 | 11.0 | +8.9 | -0.2 | 38 |
| flood | M110, Ernakulam | 26 | 0 | +2.9 | -0.2 | 33 |
| signal | M117, Tirunettur | 12 | 3.6 | +2.4 | -0.2 | 38 |
| cattle | L026, Thiruvananthapuram | 18 | 0 | -13.4 | -0.2 | 33 |
| points | V007, Kollam | 22 | 0 | 0.0 | -0.6 | 34 |
| points | S053, Aluva | 21 | 0.4 | +13.6 | -0.2 | 38 |

- **Whole journeys at Full**, six, each judged by its twin: 25 events drawn, 25 came, none unsafe, none opened early, nobody stood over 35
  minutes. The player waited 12.1 minutes once, else 12.0 at the most. S066 passed. M013, M027, M076 and S067 passed with trains over 15 minutes
  later to be explained. M021 failed by "still growing in the second hour": S013 alone, at an hour with 40 trains; the others were at -1.0
  in the third hour.
- **The heaviest is S067**, 05:55 from Thiruvananthapuram into the morning peak: works before Kollam at 06:36 held it 11 minutes, M047 stood behind it
  and lost 22, M127, S019, S005 and M005 behind that one up to Ernakulam. The others were +1.1, +1.3 and +0.5 an hour after the next events
  and +0.1 at the end. By the plain day it would have failed; by its twin it did not, with little to spare (+1.1, then +1.5).
- **The player's own train** ends 11 to 64 minutes late after such a journey (M013: stood 27 minutes in all at five events; the rest is slow
  running and lost places).
- Not done: the other journeys of run B, a whole day of players (C), twenty seeds of each kind (A), the shipped day saved and loaded at its middle.

## What it costs

**The train right behind the player's.** It meets every event made for the player, and what it loses it never wins back: the timetable has
almost no spare time (M072 won back 2 minutes in an hour). On a long journey at Full it ends 45 to 60 minutes late: M072 behind M076
+47, of which 14 from the events themselves and 33 from crossings and overtakings lost by being late; S013 behind M021 +58, 28 and 29.
More time between events would help only by making fewer of them. All others together stay where they were. Accepted.

**Letting a train past the failed signal** takes 9 to 18 ms of one step on a loaded PC, once for each train: about 1 ms to bring the native
core to life, 3 to 4.5 for the dispatcher's judgement of that train, the rest for setting the road. Asked twice it costs nearly the same,
so nothing is won by asking beforehand, and it is one decision that cannot be cut in two from outside `sim/`.

## Creeping arrivals: to be mended in the shipped game

The user wants this mended in the game, with the day made afresh, after chaos mode is finished. What is known:

**The rule.** `sim/automatic_control.gd arrival_target()`, and the same in C++ in `tools/native/railcore/src/rail_track.cpp` ("AutomaticControl
.arrival_target"). Once a train has braked within the station's zone (the platform's length + 250 m, 900 m at least), or is on the
platform's track, `t.station_approach.ceiling` holds it to its lowest speed since, 2 m/s at the least. Only a complete stand (under .08
m/s, over 60 m from the berth) frees it: `restarting`, until it brakes again above 2.5 m/s. If the signal before the station clears
when the train is nearly but not quite standing, it creeps at 7 km/h to the platform, up to 20 minutes over 2.4 km.

**On the undisturbed day**, 06:25 to 11:30, longer than three minutes at 3 to 12 km/h. The rest of the day was not looked at.

| Train | From | Minutes | Before |
|---|---|---|---|
| L103 | 07:20 | 8 | Ochira, km 59.7 of its way |
| M042 | 07:48 | 8 | WKI |
| S016 | 08:56 | 10 | Aluva |
| L033 | 10:11 | 7 | CYN |
| M100 | 10:25 | 7 | PNQ, before Thrissur |
| M041 | 10:39 | 11 | Coimbatore |

They were found by the shape of the movement, not each followed to its cause. In the same hours of V007 with chaos and its remedy there were none.

**The remedy in chaos mode**: `disruptions/chaos.gd _roll_on()`, every 5 seconds from the first event on. A train under 5 m/s with such a
ceiling, over 150 m from its berth, with no red signal before the berth and not driven by hand, is given `restarting`. The native core
reads it from the same dictionary: S019 went on at 54 km/h. When `sim/` is mended this goes.

**What it does to the day**: with no event at all, by 11:27 one train was 17 minutes later and one had been 26 earlier (M042). So the day has to
be made afresh and compared.

**Tests to take over**: `tests/test_chaos.gd test_a_train_does_not_creep_the_last_kilometres` and `test_starting_afresh_is_safe` (a red signal before
the berth, a berth 152 to 200 m away, a train driven by hand). The real case: V007 at Kollam, `chaos_run.gd -- --service=V007 --at=QLN --seed=1
--single-too --short --trail=<file>`, S019 at 07:30:30.
