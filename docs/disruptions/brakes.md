# Brakes and red signals for the train you drive by hand

"Things go wrong", 25 December 2026. Branch `next/gw-brakes`, from R128.

Both faults named in the brief still held in this build: a train driven by hand went from any
speed to a stand in one step at a red signal (`sim/rail_world.gd` `_step_train`, and the same in
the native core), and the whole brake acted the moment the handle moved (`sim/train.gd`).

## What the player gets

- **A brake that takes time.** It builds up and comes off over seconds: slowly on a long rake
  behind a locomotive, quickly on a MEMU, at once or nearly on a Vande Bharat.
- **A warning at each yellow and red signal** (*Standard* and *Strict*), 400 m before it: a panel low in the middle of the
  screen and a tone. **K**, or **A** on the controller, acknowledges it.
- **The train brakes for you** if you are too fast to stop at a red signal (*Beginner* and *Standard*), or
  if you do not acknowledge a warning within 5 seconds. It stops short of the signal by its own brake.
- **A red signal passed** puts the emergency brake on, and the train stops where that brake stops
  it, beyond the signal. Control tells you to stay; when it has answered and the line behind is
  clear, the train goes back behind the signal at walking pace, and you wait for it to clear.
- **How strict it is** is a choice: Pause → Assists, or Home → Settings → Assists.

| Setting | To acknowledge | Too fast for a red signal | Past a red signal |
| --- | --- | --- | --- |
| **Beginner** (the setting at first) | nothing | the train brakes by itself, in time | can hardly happen; control answers in 2 min |
| Standard | each warning; ignored, the service brake until you do | the train brakes by itself, in time | control answers in 2 min |
| Strict | each warning; ignored, the emergency brake | nothing helps you | control answers in 5 min |

Beginner is the help there was until now, less the instant stop, and there is nothing to acknowledge unless
the player chooses it (the first setting was Standard until R129). P still switches the whole
protection off; then nothing warns, and a red signal passed is only noted, as before.

## The brake (`game/cab_brake.gd`)

How hard a full brake is stays each train's own (0.85 m/s² service, 1.0 a Vande Bharat; 1.3 in
emergency), because the timetable and the AI's driving are made with it. Only the time is new.
The order takes time to run down the train, then the force builds in a straight line.

| Kind | Trains | Nothing for | Then to full service | Off again | Emergency |
| --- | --- | --- | --- | --- | --- |
| Air | a locomotive and coaches | half the length at 200 m/s | 3 s + 1 s per 150 m | 5 s + 1 s per 80 m | half the length at 270 m/s, then 3 s + 1 s per 300 m |
| Electro-pneumatic | MEMU, EMU, DEMU | 0.3 s | 2.5 s | 4 s | 0.3 s, then 1.5 s |
| Electric with electro-pneumatic | Vande Bharat | 0.2 s | 1.5 s | 2 s | 0.2 s, then 1.2 s |

Metres to a stand on level track, the handle put over at a stroke (`tests/test_cab_brake.gd`
holds them to 3 m). "Before" is the old brake, whatever the train's length.

| Train | 100 km/h | 110 | 130 | Emergency, 100 | 110 | 130 |
| --- | --- | --- | --- | --- | --- | --- |
| Before, 0.85 m/s² | 453 | 549 | 767 | 296 | 359 | 501 |
| LHB, 549 m | 563 | 665 | 892 | 380 | 449 | 603 |
| ICF, 511 m | 557 | 659 | 885 | 377 | 446 | 599 |
| Double-decker, 309 m | 527 | 626 | 847 | 359 | 426 | 575 |
| MEMU, 178 m | 482 | 576 | 789 | 318 | 381 | 523 |
| Vande Bharat, 384 m (before: 385, 466, 652) | 404 | 485 | 669 | 313 | 376 | 519 |

### What reads the real brake now, and what still reads the handle

| Reads the force that has built up | Reads the handle, on purpose |
| --- | --- |
| MEMU cab and WAP-7 cab: brake dial, brake lamp, the WAP-7's screen | the handles themselves in both cabs, coast lamp |
| Brake sparks and the light under the train | the driver's strip in the HUD (`hud_strip.gd`, `hud.gd`: the other PC's, see Hooks) |
| Brake squeal at a stop (`stopping_audio.gd`) | the hiss as the lever moves in the old `train_audio.gd` (not in use); diesel smoke and pantograph arcs, which go by power |
| The hiss of the brake coming off, heard inside (`interior_audio.gd`) | |
| Slack running in and out along the train (`vehicle_ride.gd`) | |
| Motor sound (`engine_audio.gd`) and the power dial: no power while a protection or emergency brake is on | |

A train the computer drives has no such brake: for it all of these read the handle, as before.

## The protection (`game/cab_protection.gd`, `game/cab_desk.gd`)

A mixture of what India has: the acknowledged warning of AWS/TPWS, and Kavach's watch on whether
the train can still stop. It is asked in every slice of the railway's step (0.05 s), with the
brake as it really stands:

1. **Warning** once for each signal at yellow or red, 400 m before it, again if yellow turns red.
2. **"Brake now"** 8 seconds before the train would do it itself.
3. **Too fast:** full service brake as soon as nothing less stops the train 3 m short. It comes
   off when the train could stop with 4 s in hand, or stands, or the signal clears; and the handle
   must be off power (in Beginner a cleared signal is enough).
4. **The emergency brake** if even full service would no longer do (a signal put back to red).
5. **Whatever the setting, and with the protection off:** the emergency brake as soon as only it
   still stops the train before a section that is occupied, set the other way, has its points
   against it, or, beyond a red signal, is locked for another train. This is what replaces the
   magic stop at the edge of an occupied section; that stop is still there behind it, as the last
   resort.

### Past a red signal

- The panel's words, here and at a signal that has failed, come from `disruptions/requests.gd` (`join.md`).
- "Control: K1 has passed signal X at danger. Stay where you are." The emergency brake cannot be
  released and the ends cannot be changed.
- After the wait, once every section behind it is free, the train goes back at 3 m/s to 10 m
  behind the signal. Points turned since are turned back, only if nothing locks them. If another
  train comes into the line behind, it stops and waits.
- **Going back, not on, is a choice for the railway's sake.** A train standing beyond a starter
  can block the very train it should wait for, and both would stand for good. Behind the signal it
  is an ordinary train at a red signal, and the dispatcher goes on as if nothing had happened: the
  signal it passed is left exactly as it was, with whatever route was locked from it.
- If the way back stays blocked for 15 minutes, control lets the train go forward instead.
- Handed to the AI (or a time skip) in the middle, all of it runs on, and the brake is released
  at the end, so the train is never left standing.

### The interlocking: what an overrun can meet

| Beyond the red signal | What happens | Test |
| --- | --- | --- |
| Nothing | the train runs in under the emergency brake; the section counts as occupied, so no route can be set over it | `..._stops_the_train_and_brings_in_control` |
| A train, just beyond or further on | stopped by its own brake before that section | `..._a_train_ahead_is_never_run_into` |
| A route locked for another train over the points | stopped before the first section of it; the other signal stays clear and that train runs through | `..._a_conflicting_route_...` |
| A route set towards it on the same line | not entered | `..._an_opposing_route_...` |
| Points against it | stopped before them; never run through | the same obstruction rule |

**The railway recovers.** On the shipped day, one train driven by hand (by a script) past a platform's
starter at danger, then 90 minutes more, against the same train driven well:

| | Passed at danger | Driven well |
| --- | --- | --- |
| 08:30, L093 past VARD-S1: mean lateness after 90 min, 80 trains | 87 s | 84 s |
| 17:30, L009 past TRVZ-S1: the same, 92 trains | 216 s | 214 s |
| Standing over 10 minutes at the end | none | none |
| Longest unbooked stands (the shipped day's own) | 10 and 31 min | 10 and 31 min |

Driven well, the Standard protection never once had to brake in those three hours.

There are no fixed overlaps in this railway (India keeps 120 to 180 m clear beyond a stop signal).
The watch on the first occupied or locked section does their work: it brakes the earlier, the
less room there is. A real overlap would mean more locked track for every train, and so a new day.

**One gap, covered by the last resort only:** a route set for another train over the line just
ahead of a train already sliding past a red signal, in the ten or twenty seconds before it
stands. Then the old instant stop at that section may still act. The interlocking is safe; the
stop would look wrong.

## Trains the computer drives, and the seal

Changed under `sim/`, some 25 lines: `rail_world.gd` (asks `cab`, which is null in every tool and in the
making of a day, whether a train is its to brake; four places), `train.gd` (the field `cab`, empty),
`world_snapshot.gd` and `skip_history.gd` (carry it when not empty). The native core is not
changed: a train driven by hand takes the script's own step, which existed all along, and the
native step keeps the instant stop for a train the computer drives, which must stay the same.

**The seal check answers: NOT sealed** (`node tools/reseal-day.mjs --check`: "Stale day:
sim/rail_world.gd, sim/skip_history.gd, sim/train.gd, sim/world_snapshot.gd changed since the last
seal"). That is a reseal after joining, about 5 minutes on the main PC, **not a re-make**: the
recorded states and the save version are untouched, and the replays match:

- Eight ten-minute windows of the shipped day, from 00:30, 04:30, 06:30, 08:30, 11:30, 14:30, 17:30 and
  20:30 (5 to 96 trains), native core, **with the equipment in the railway**: the hash of the whole
  world after every simulated minute is the one in `replay-proof.json`, 80 of 80
  (`tools/check_cab_unchanged.gd`).
- 11:30 and 17:30 again as the reseal runs them, without the equipment: the same.
- 04:30 on the script core, with the equipment, three minutes (41 trains): the same hashes.
- `tests/test_cab_brake.gd`: a busy coast line with and without the equipment, and the player's own
  train under the AI, native with and without and the script core: equal, byte for byte.

Seen on the way, not from this work: a second recorded state loaded into the same process does not
always replay to the recorded hashes (11:30 after 08:30 differed within a minute, without the
equipment too, and with the code of R128). The reseal gives each state its own process, so the seal is
not touched by it. A cause was not looked for.

## Saves

The brake, a warning, an open report to control: all in the train's `cab`, saved with the railway
as an optional field. A save without it (every older one) loads, and the brake is taken over as
the handle stands. A `cab` that makes no sense is thrown away and made afresh. An older game
ignores the field. A save in the middle of an application, with a report open and while going back
all carry on to the same railway, bit for bit.

## The journey report

- **Signals.** Good: none passed and the protection never had to brake. *Fair:* it braked for you, or
  a warning was not acknowledged, up to twice (twice an hour on a long drive). *Needs work:* more
  often, or its emergency brake, or a signal passed at danger. Before, the instant stop was "Needs
  work" at once; a service brake in time is a smaller fault, so it costs less.
- **The wait for control is the driver's**, not the railway's: it shows among the waits as yours, and
  the time lost there is yours. The wait at the same signal afterwards is the railway's again.
- Stops are judged as before: gentle means under 0.40 m/s² at the end. With an air brake that
  comes off slowly it takes an earlier, lighter application, as on the real thing.
- Rules are now version 2; stored reports keep the result they were given.
- **Timekeeping**, a commit of its own that can be left out ("Timekeeping: time won by speeding ..."):
  time won by speeding or by a stop left out is not counted as won, and with 15 s or more of it
  timekeeping is at best Fair. The rule is in `docs/journey-report.md`.

## Assumed

No source was at hand (no web tonight); all of these are single constants at the head of their
file. Brake times by kind and length. The warning at 400 m and 5 s to acknowledge. The service
brake for a warning ignored (the emergency brake in Strict). 2 and 5 minutes for control's answer:
on the real railway the driver would be relieved and it would take much longer. Going back behind
the signal on control's word. One answer for every line, though few have AWS, TPWS or Kavach yet.

## Gradients

Not part of this. They would come in at two places in `game/`: the speed in
`cab_protection.gd` `brake()` (one more term beside the running resistance) and
`cab_brake.gd` `stop_distance()` (the gradient under the train and ahead of it). For trains
the computer drives, a gradient is a new day.

## Hooks for the other PC

Nothing is needed for it to work. To show the real brake beside the handle, in `game/main.gd`, in the
dictionary given to `hud.refresh`, after `emergency = train.emergency,`:

```
		brake_real = preload("res://game/cab_brake.gd").effort(train),
```

and in `game/hud_strip.gd` the handle's bar can then draw `state.get("brake_real", 0.0)` as a second,
thinner bar under the brake half. The key list in `game/hud.gd` (line 50, "P train protection on /
off") wants one more line: `K acknowledge a warning`. Also `Driving & signals` in the pad's menu could
have an `Acknowledge` entry; A does it already.

## For the joining agent

New: `game/cab_brake.gd`, `game/cab_protection.gd`, `game/cab_desk.gd`; `tests/cab_line.gd`,
`test_cab_brake.gd`, `test_cab_protection.gd`, `test_cab_desk.gd`; `tools/check_cab.gd` (the real game
scene, headless), `tools/check_cab_unchanged.gd`. Their `.uid` files are made by hand in the engine's
format; an import may rewrite them. A few lines each in: `sim/` as above; `game/journey_tools.gd` (makes the desk), `assists_menu.gd`,
`launch_home.gd`, `controller_tsw.gd`; `cab_view.gd`, `wap7_cab_view.gd`, `brake_sparks.gd`,
`stopping_audio.gd`, `interior_audio.gd`, `engine_audio.gd`, `vehicle_ride.gd`; `journey_record.gd`,
`journey_assessment.gd`; `docs/journey-report.md`.

Another branch that drives a train by hand without a player (a test, a tool) must acknowledge the
warnings, or set `game.journey_tools.cab.equipment.level = "beginner"`, or the train will stand.
A branch that changes signals, speed limits or adds restrictions needs nothing: the protection asks
the railway afresh in every slice. A failed signal passed on control's leave is joined in: `join.md`.

What it costs: some 60 microseconds a step for the one train driven by hand.
