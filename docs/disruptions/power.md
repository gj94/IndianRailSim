# The overhead line without power

Built 25 December 2026 on the base (`base.md`). Code: `disruptions/overhead.gd` (what all three share) and
`disruptions/kinds/`. Tests: `tests/test_disruption_power.gd`. Measuring: `tools/power_windows.gd`.

## The three kinds

| Kind | What happens | How long |
|---|---|---|
| `power_trip` "Power off in the overhead line" | The breaker trips: every track of one length of line is dead, stations included. The controller switches on again after a minute; if it trips again, he tries again after two more, then after four, and at the end it holds | 1 min (a third), 3-5, at most 9 |
| `storm_trips` "Lightning trips the overhead line" | The same length trips two to four times, one to three minutes each, with power between; the desk is warned four minutes before | 20-40 min in all |
| `wires_damaged` "Overhead line damaged" | Something is caught in the wires, or a wire is down (four in ten). One line between two stations, sometimes both, is out of use for electric trains until the tower wagon has mended it | 25-45 min |

How `wires_damaged` goes: the whole track between the two stations is dead. Something caught: diesels go on. A
wire down: nobody is sent there until it has been looked at. After four to eight minutes the damaged spot
(one block) is found and cut out; the rest has power again, trains on the line get away and roll past the
spot with their pantographs lowered; diesels pass it at 30 km/h. No electric train is let in from outside
until the end. The tower wagon arrives about half way and works till the end.

## What an electric train does

- **Moving when the power goes**: it rolls. On the level (all track is level for the simulation) a train rolls 24 km
  from 108 km/h, 13 km from 60, 4 km from 27. The driver is told what comes first: live wire, his own next stop,
  or, if he reaches neither, the last station he can reach. There an AI driver stops at the signal,
  clear of the points; no road is kept for him beyond it. Where he reaches no station, he stops at the last
  signal he reaches, so not over points.
- **At a stand**: brake on, pantograph down. It does not start. A road that was set for it is taken back, so
  others can use it, and the dispatcher does not count on it to move.
- **Outside**: not let in (`close`, "electric"): it waits at the last station before.
- **Power back**: moving trains take power at once. Standing ones start one after the other, 20 seconds apart (closer if
  more than nine wait: the last one never waits more than three minutes): first those on the line between
  stations, the foremost first, then those in stations. Only then are trains let in from outside.

Diesels do none of this. Which trains are diesels is read from the vehicles of the train that really runs
(`Places.electric`), not from what was booked. **Mended in the base:** a DEMU counted as electric (20 trains of
the day); 140 of the 458 trains are diesels.

## Where the line is divided

The map has no neutral sections and no supply posts (night-effects.md, pway-scenery.md), so `Overhead.feed()` puts them
by rule: along each line's chainage, a post just beyond the home signal of the first station with points
that is 12 km or more from the post before; none within 6 km of the line's end. Both lines and the
stations between two posts are one length; a line that joins at a junction is on its own feed. On the shipped map:
82 lengths, every track in exactly one, most of 12 to 27 km (longer where stations are far apart). A single damaged stretch is the
track between two stations with points, halts on it included (`track_between`), the other track of a double line apart (`track_beside`).

All lines of the map are electrified in the source data, so nothing is left out for want of wires. When a line
without wires is built, no electric train will be booked there; if its tracks lie on the chainage of an
electrified line, leave them out in `feed()`.

## Weather

`storm_trips` is drawn only where there is lightning: with a fixed level "stormy" (weight 1.5) or "heavy" (0.5); with weather
over the map when a running train is under a thunderstorm, and then there. It reads
`game/weather_state.gd` when it is drawn, never after; what comes of it is saved. So the same seed gives the same
day **with the same weather** (its choice and its seed). In dry weather it can still be asked for by name.

## For screens (the other PC)

All in `const Overhead := preload("res://disruptions/overhead.gd")`; cheap enough for every frame but `dead_now` (once a second).

- **Cab, line voltmeter**: `Overhead.line_kv(world, train)`: 25, 0 on a dead line, -1 in a diesel (no meter).
- **Cab, a card that stays**: `Overhead.advice(world, train)`: what to do now, "" when nothing. Every change
  is also a notice in the feed (`driver`).
- **Desk**: `Overhead.dead_now(world)`: per failure `where`, `stage`, `edges` (to draw dead track in another colour),
  `standing`, `rolling`, `diesel`, `kept_out` (waiting outside), `to_start` (the order they start in).
- **Pantograph**: `Overhead.lowered(world, train)`. In `game/ported_train_view.gd`, `_update_pantographs`: `up` and `raised` are
  false when it is true (the view has to be told once when it changes; let it move over some seconds).
- **Motor sound**: an AI driver keeps his handle at full while no power comes, so an AI train that rolls without power would
  sound as if it pulled. `game/train_audio.gd`, where `traction` is worked out: `if train.max_power <= 0.0: traction = 0.0`;
  the same in `game/engine_audio.gd`. The HUD's power bar likewise.

### Notes only: lights, fans, air conditioning

Nothing here was built. On batteries: coach lights and fans of LHB and ICF coaches go on for some hours (dimmer
lights are enough: about half of them), air conditioning stops at once, the engine's blowers, compressor
and hum stop at once. So: `Overhead.line_kv(...) == 0` for a train of electric stock without power cars (tejas,
humsafar, garibrath have power cars with diesel generators: nothing changes in them). For `interior_audio.gd`: the
air-conditioning layer fades out in 5 s, fans go on in non-AC coaches; people's voices are heard more. For `train_night_lights.gd` (window light) and
the saloon lights: half the lamps after 10 s, in a multiple unit only the emergency lamps after some minutes. For `engine_audio.gd`:
blowers and transformer hum out in 3 s, back 5 s after the power, with the bang of the breaker. How long real
batteries last is assumed.

## Assumed, not looked up

- Supply posts every 12 km or more; first try to switch on again after a minute; at most three tries, then it holds.
- Two to four trips in one storm, a minute to three each.
- The damaged piece is cut out within eight minutes and is about one block long; the tower wagon works between the diesels, which pass it at 30 km/h.
- 20 seconds between two trains starting.
- Electric trains outside are not sent through with pantographs lowered, though the real railway does so in long failures; that
  would cost less time, and could be a choice of the player's.
- A train rolls as far as the simulation lets it (no gradients); a real one would not get so far.

## Limits

- A train is given no other road because it rolls without power: the dispatcher takes it for a train that runs on time.
- A diesel behind a dead electric train on the same track waits: nobody pushes it out.
- The player's own train is told, not stopped: without power it cannot start, and the dispatcher gives it no road.

- Two failures that follow each other at once ("a bad day") are independent: the storm does not wander to the next length.

## Mended in the base

- `places.gd` `electric()`: a DEMU is a diesel.
- `places.gd` `touches()`: looks at each plain line once, not once for each of its tracks (a feed has about a hundred).
- `control.gd` `_forget_mirror()`: when a speed limit changes, the native mirror is thrown away, but the distances to stops that it had
  solved were kept in its own form; anybody who asked for one in the same second (an authority at a held
  signal) got an error and a wrong number. Test: `test_a_slow_order_and_a_held_signal_in_the_same_second`.

No file under `sim/` was changed for this part.

## Proof (25 December 2026)

Windows of the shipped day, 75 minutes each, the failure 5 minutes after the start; every train against the same window without it
(`tools/power_windows.gd`). "Later" is the most one train is later at any call. "Normal" is minutes after the end until
the last train that lost another minute. Total lateness counts each train's last call made, so it misses trains still under way.

| Window | Failure | Lasted | Total lateness, with / without | Trains 2 min or more later | Later | Longest wait, with / without | Normal |
|---|---|---|---|---|---|---|---|
| 08:00 Ernakulam Jn, a busy junction (double) | trip | 4.3 min | 542 / 542 min | 0 | 0.0 min | 19.8 / 19.8 min | 0 min |
| 08:00 Ernakulam Jn, a busy junction (double) | wires | 27.0 min | 590 / 542 min | 7 | 22.0 min | 24.4 / 19.8 min | 41.1 min |
| 08:00 Ernakulam Jn, a busy junction (double) | storm | 24.0 min | 542 / 542 min | 0 | 0.3 min | 19.8 / 19.8 min | 0 min |
| 07:40 Ernakulam Jn, five electric trains there (60 min window) | trip | 10.2 min | 548 / 521 min | 7 | 7.8 min | 20.2 / 20.2 min | 43.5 min |
| 12:00 Shoranur Jn, a busy junction (double) | trip | 10.2 min | 898 / 885 min | 7 | 9.3 min | 28.5 / 30.0 min | 55.1 min |
| 12:00 Shoranur Jn, a busy junction (double) | wires | 27.1 min | 893 / 885 min | 2 | 13.6 min | 30.0 / 30.0 min | 22.0 min |
| 12:00 Shoranur Jn, a busy junction (double) | storm | 24.1 min | 885 / 885 min | 0 | 0.4 min | 30.0 / 30.0 min | 0 min |
| 17:00 Tumboli - Ambalappuzha (single) | trip | 9.2 min | 1512 / 1511 min | 1 | 4.2 min | 28.5 / 32.4 min | 25.0 min |
| 17:00 Tumboli - Ambalappuzha (single) | wires | 27.1 min | 1511 / 1511 min | 1 | 14.8 min | 25.8 / 32.4 min | 4.7 min |
| 17:00 Tumboli - Ambalappuzha (single) | storm | 24.1 min | 1511 / 1511 min | 0 | 0.1 min | 32.2 / 32.4 min | 0 min |
| 20:30 Parassala - Palliyadi (single) | trip | 9.5 min | 2279 / 2259 min | 4 | 13.2 min | 34.2 / 34.3 min | 48.7 min |
| 20:30 Parassala - Palliyadi (single) | wires | 27.1 min | 2295 / 2259 min | 3 | 27.1 min | 34.2 / 34.3 min | 16.9 min |
| 20:30 Parassala - Palliyadi (single) | storm | 24.1 min | 2265 / 2259 min | 1 | 7.2 min | 34.3 / 34.3 min | 34.9 min |
| 08:00 Chengannur - Mavelikara, both lines, a wire down (100 min window) | wires | 45.0 min | 685 / 571 min | 7 | 35.0 min | 33.1 / 19.8 min | 45.2 min |

- Two hours from 07:00, `--mode=bad`, only these three kinds: five trips and one damaged line; no train stuck, no safety event.
- Saved and loaded in the middle of a trip at Shoranur (12:07): the same state at the end to the last bit.
- Made-up single line, six trains that have to cross, electric and diesel mixed by chance: 100 failures of all three kinds at random places
  and moments, and 60 railways with two to four at once (held signals too): every train at its last call, no safety event.
- Made-up double line: 24 failures one at a time, 24 railways with two to four at once: the same.
- Native core against the script on the day (12:00, six minutes with a trip in them): no answer differs. On the small line, with damaged wires: none.
- Ten of the sixteen tests were seen to fail with the line they test taken out; the others (whole runs, the train that rolls to live wire,
  the native comparison) were not tried that way.

Not verified: nobody has seen or heard any of it on a screen. The weather over the map was tested only for "a storm over the
trains or not", not in a running game. No full day was run. Together with other kinds of disruption it was run
only on the made-up lines, and only with held signals. In the evening
single-line window (17:00) few trains were near, so it proves little; the crowded single line was tested only on the made-up one.
