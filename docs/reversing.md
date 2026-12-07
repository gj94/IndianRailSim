# Reversing services: a train that changes direction at a call

Branch `rest/shoranur` (4 December 2026). The user: "I honestly want as close to real life
as we can do. This might mean we need to add support in dispatcher for reversing and changing
parts of the current map."

In real life many trains reverse at a station and carry on as the same train: at Shoranur Jn
(SRR) Kozhikode-side and Nilambur trains, and Thrissur-side and Palakkad-side trains that call
there (the station hangs off the Thrissur-Palakkad line on two legs); at Ernakulam Jn (ERS)
trains between the north and the Kottayam line that call there (the Kottayam line leaves the
north end, `docs/kottayam-line.md`); at Palakkad Jn trains for Palakkad Town and Pollachi (not
built). Not at Thrissur for Guruvayur: the branch leaves at Punkunnam north of Thrissur, so
trains from Ernakulam run straight on (`C:/w/shared/research/stations.md` C; trains from the
Shoranur side would reverse at Thrissur, none are known).

## What the sim did before (found 4 December, at `b392b9c2`)

- **No service ever changed direction.** `ServicePack.build` refused it ("no forward route
  ... automatic reversals are not supported"); the AI could not turn a train.
- **A call's `direction`** is the direction on that call's own road. It can change from call
  to call where a line joins with its sense reversed (leaving Ernakulam northwards is -1 on
  the coast and +1 on the Kottayam line, `LineFrames.sense`), but the train always runs
  towards its head: that is not a reversal.
- **Ernakulam today.** Every Kottayam-line service of Kerala Round the Clock starts or ends at
  ERS (`k_*` patterns, the "via Kottayam" trains start there); the north's services end
  there. Nothing runs north to the Kottayam line through ERS.
- **Terminating trains** unload (90 s), then an empty-stock working (a second, internal
  timetable made by `depot_workings.gd`) takes them forward to a stabling road; the terminal
  road is chosen so its outgoing lane stays free (`terminal_road_compatible`). Depot starts
  (`depot_starts.gd`) bring an empty rake forward from a depot to its origin. Neither turns a
  train; a rake is stored after its working. **No service continues as another.**
- **Changing ends existed for the player only**: `Train.reverse` swaps head and tail at a stand
  (the path reversed, the head at the old tail) and flips `cab_end`, the physical driving end
  that every view reads (leading car, cab interior, lights, pantographs, sound axles). Its
  command, `RailWorld.reverse_train` (key R in `game/main.gd`), was allowed only once the
  timetable was complete, and dropped the timetable; a locomotive-hauled rake
  (`can_change_ends` false: ICF, LHB, IR rakes) was refused ("needs a locomotive run-round").
- `trial_services.gd` already booked a call "after a reversal there, the other way" when no
  forward route existed, which the sim then could not run.

## The design

### Timetable format (backward compatible)

A call may carry:

| Key | Meaning |
|---|---|
| `reverse: true` | the train changes ends at this call: `direction` is the direction it **arrives** in; it leaves the other way |
| `reverse_minutes` | the least time the turn takes (also on the service, for all its calls); default from the stock |
| `platforms: [n, ...]` | the real platforms this train uses there (the station's platform numbers); the dispatcher prefers them (any call) |

A reversing call's dwell is at least its reversal time: without `dwell_minutes` it takes it,
with less it is refused. Not at the origin or the destination; the road must be worked both
ways. `ServicePack.build` checks the following call is reachable **the other way** from where
the train's new head will stand, and a direction change without `reverse` is refused with a
message saying so. Files without these keys load and behave exactly as before.

Reversal times (`sim/reversal.gd`): **5 min** to change ends (a MEMU/EMU, push-pull, Vande
Bharat: the driver walks to the other cab, brake test), **15 min** for a locomotive run-round
(`can_change_ends` false). Real practice is about 5 and 15-20 minutes.

### The simulation (`sim/reversal.gd`)

`Timetable.configure` marks a reversing call with `arrive_direction`/`arrive_s` (the marker),
`depart_direction`/`depart_s` (the way out, and where the new head stands: a train's length
back from the marker, the old tail) and `reversed: false`, all saved with the stop.

- **AI train**: on arriving (`RailWorld._timetable_turn`, after `Timetable.observe`) it changes
  ends at once (`Reversal.change_ends`): `Train.turn_back` reverses the path; a multiple unit
  flips `cab_end` (driver changes cab); a locomotive-hauled rake keeps `cab_end` (the
  locomotive has run round and leads at the new front). The call's `direction` and `s` become
  the departure's, so everything that reads the call while the train stands there (doors and
  platform side, departure routes, the forecast, the line-ahead card) sees the way out. The
  dwell (at least the reversal time, from the actual arrival) holds it; then it leaves as any
  train does.
- **Player's train**: it does not turn by itself. `reverse_train` (key R) at a reversing call
  changes ends and keeps the timetable; moving off before that is not a departure
  (`Timetable.observe`). Handed to the AI (or a time skip) while the turn is still to make, the
  AI makes it.
- The native mirror's copy of the train is brought up to date (`RailWorld.reversed_train`,
  `RailTrack.sync_trains`). The native turn (`RailTrack.run_trains`) hands a train standing at
  a turn still to make to the script (one dictionary lookup for a train at a call).

### The dispatcher

- **Receiving road for a reversing call**: worked both ways, the train fits, and the following
  call reachable the other way from where its new head will stand (`Reversal.serves`), in the
  planner's candidates (`dispatch_planner.gd`), the platform choice (`priority_dispatch.
  choose_platform`) and the single-line receiving rule (`receiving_berths.gd`).
- **Exits**: the single-line escape and crossing-capacity checks look at the way the train
  will leave (`Reversal.out_direction`), not the way it came in.
- **Platforms**: a call with `platforms` takes another road only when every booked road is
  held by a standing train (`_booked_platform_ahead`); a booked road that is only being
  crossed or entered is waited for. Shoranur: Nilambur trains on PF 1-3, Thrissur-Palakkad
  turns on PF 4-7 (research: PF 1-3 starting/terminating and Nilambur, 4-7 long distance).
- A platform change by the dispatcher moves the reversal's marks with it (`Reversal.moved`).

### Estimates and the forecast

- `dispatch_prediction.arrival_seconds` (and its native table): a target beyond a turn still to
  be made is not on the train's way (INF), so a train heading into Shoranur to reverse is not
  taken for a train running on south.
- `DispatchForecast.arrival` follows the train through the turn: after the reversing call the
  next leg starts from `depart_s`, the other way, from a stand, after the call's dwell; call
  order is judged in the new sense from the reversal. The native leg (`RailForecast.leg`)
  already takes a direction, so the C++ needed no change for this.

### Time skip, saves

The skip steps the real world with every train on the AI: a turn is made as in stepping (test).
A save captures the stops with their reversal keys and `cab_end`; nothing new in the format.

### In a headshunt (5 December, `next/yards`; `docs/yards.md`)

The shunting move into and out of a yard behind a headshunt (`sim/shunt.gd`) is a working
with a reversing call in the neck. The call carries `propel: true` besides `reverse`: the
rake is propelled back, so `Reversal.change_ends` flips `cab_end` for any stock (the consist
stays as it stands; no locomotive runs round) and the time is 3 min for a hauled rake, 5 for
a multiple unit (`Shunt.neck_minutes`). Everything else is the reversing call's: the marks
(`arrive_*`, `depart_*`, `reversed`), the AI changing ends on arrival, the native driver
handing the turn to the script, the dwell holding the rake, saves.

## Tests and trial

`tests/test_reversing.gd`; `tools/trial_new_lines.gd --reversing` (or `--reversing-only`)
books the reversing patterns (CLT-SRR-Nilambur and back, Thrissur-SRR-Palakkad and back,
Thrissur-ERS-Kottayam and back) and prints one audit line per reversal.

## What the off-limits files need (not done)

- `game/main.gd` (KEY_R): after a successful change of ends it sets `train.destination` to
  "Kadalur"/"Chennapuram" (the first line's names). At a booked reversal it must keep the
  destination: skip that line when `train.timetable != null`.
- `game/hud*.gd`: at a reversing call before the driver changed ends, show "Change ends (R):
  booked reversal" (`Reversal.pending(train.timetable)`); the progress panel could mark the call
  as a reversal (`stop.reverse`, `reversed`).
- `game/door_control.gd`: nothing (doors read `stop.direction`, the train's own direction).
- `game/service_editor.gd` (allowed, not done): a "reverse here" toggle per call.
- Rendering of a run-round (`ported_train_view.gd`, `lhb_train_view.gd`): the locomotive is
  drawn at the new front (cab_end kept); the coaches are drawn in their old order from it,
  where the real rake is the other way round behind the locomotive.

## Gaps

- The run-round is time only: the locomotive's own movement over a parallel road is not
  simulated (the road it would use is not reserved). The same holds for a rake propelled
  into its platform out of a headshunt: its train locomotive appears at the front there.
- (Fixed 5 December, `docs/new-line-dispatch.md`, several lines only:) a non-stopping train
  whose next call is a halt inside a single section before the exit station found no receiving
  road there; its way out is now judged towards its first call beyond the station.
- **Turning round at a terminus** (Guruvayur, Nilambur Road, Coimbatore) works as one working
  with a reversing call at the terminus: `[..., ["GUV", 1, "R"], ["AMLR", -1], ...]`; the rake
  arrives, changes ends and works back (`trial_new_lines.gd --turnaround`, test
  `test_rake_turns_round_at_guruvayur`). The return runs under the same service; a link from one
  service to a differently numbered return ("forms") is not modelled.
- Kerala Round the Clock is unchanged: no authored service reverses yet (that is a new day).
