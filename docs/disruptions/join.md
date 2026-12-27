# The disruptions joined: step 1

Branch `next/gw-join`, 25 December 2026: the base (`base.md`), the brakes (`brakes.md`), the short drives
(`drives.md`) and the screens (`screens.md`) in one game. The six branches of disruptions come in step 2; what is known
for that is at the end.

## What the player gets

- **At a failed signal, by hand.** You stop at it as at any red signal, and the card at the left says what is wrong. **Y** (A) asks
  control for leave; if you do nothing control is asked all the same and answers within a minute. With leave and your road set, the
  card has the speed and the metres; as you go up to the signal the cab's panel warns once more, *PASS SIGNAL X AT DANGER · Control has
  let you past it: 15 km/h at most*, with its tone for five seconds, nothing to acknowledge and **no brake**. The engine does not pull beyond
  15 km/h, and a train that is over it all the same (by 5 km/h) is braked down to it.
- **Without that leave** it is a red signal passed: the emergency brake, control, the way back behind the signal, as
  `brakes.md` says; and there you stand at a failed signal like any other train, with the card.
- **One way of asking and being answered.** Stand; control is told by itself; a time by which it answers; nothing moves before. The desk's page
  *Wrong now* lists both kinds of request (after a red signal passed: only on a railway that has disruptions, else the cab's panel alone).
  Leave to pass a failed signal can be given there; the answer after a red signal passed cannot: that wait is the driver's own
  doing, so the row has no buttons.
- **Short drives on which something goes wrong**: Home → Short drives → *When things go wrong*. Two in the shipped
  list now (six stops to Aluva; four long bridges to Tirur), with the example kind, "Signal at danger".
- **The journey report** counts what a disruption costs as the railway's (`screens.md`), but not the wait after a red signal passed, whatever else
  is wrong then. A stop made by a disruption's brake is not judged.

## How it is made

| File | What |
| --- | --- |
| `disruptions/requests.gd` (new) | `open(world, train)`, `answer(world, number, give)`: one list for a desk, of the base's requests (`authority.gd`) and of a train that waits for control past a red signal (`yours` false). `passed(train)`: that driver's words |
| `game/cab_protection.gd` | Leave: warned once (not at each further signal of the same leave), no brake; the caution speed watched; `too_near()` |
| `disruptions/control.gd` | A signal does not fail in the face of a driver whose real brake needs more room than the computer's (`too_near`); a train that waits for control is not let go by the rule for AI trains after a safety stop; `choose({mode = "one"})` without a kind only makes ready |
| `game/disruption_facts.gd`, `disruption_board.gd`, `disruption_screens.gd` | The desk's list is `requests.gd`'s; Y and N answer the first that is the player's to answer |
| `game/journey_record.gd` | One account of what a disruption costs, the screens' (`disruption_account.gd`); I had made another and took it out |
| `persistence/drive_troubles.gd` (new) | The drives with a trouble: which are offered, where it lies, when it begins |
| `tools/make_uids.py` (new) | `.uid` files for scripts that have none, without an import (`--check` only lists them) |

**Who says what.** The card at the left: what is wrong, leave, caution, faults. The cab's panel low in the middle: warnings, the protection's brake,
a red signal passed. Neither repeats the other.

**Where the base and the brakes met in `sim/rail_world.gd`** there was one conflict, in `release_emergency`: both refusals stand. The rest fits by
itself: `is_red()` asks for a road, not for the lamp, so a failed signal passed on leave is no red one for the protection
or the record, and one passed without leave is.

## A drive with a trouble

`drive_troubles.gd` names no kind, station or train.

1. **Offered.** Of the day's drives, those that promise no other train, do not end at the edge of the map, have two stops or
   more and take 38 minutes at most. Each kind the registry has gets some, spread over trains, hours and rakes.
2. **Placed** when the drive starts (`Drives.prepare`): the kind's own `pick()`, asked with the player's train and a seed, up to 24
   times, until the place lies between 12% and 70% of the way. It begins 4 minutes before the train should be there and lasts at
   least 5 minutes after. The same seed gives the same trouble every time.
3. **Proved.** `tools/prove_drives.gd` drives two with each kind and keeps those where the trouble was met (the driver was told and lost 20 s, or it was
   the train's own), cost no more than 15 minutes, and every goal was met. So whether a kind is fit for a short drive is measured, not
   declared: a kind that holds a train for an hour drops out by itself.
4. **A day nobody has driven** (a user's own, a day made again) offers only kinds that were proved on the shipped day.
5. **Fair.** The time asked is the drive's own; later than that it is met all the same when the player's own loss is within the
   allowance (`drive_goals.gd`, unchanged). The page then says where the trouble was and what it cost, *none of that counts against you*.

A choice of disruptions made on Home does not come into a short drive (`disruption_screens.gd` `_begin`).

## Proof

(This section is of the first step, before the six kinds came in; `signal_held` is now an example for tests only. The proof of the whole, on commit `c2e5cbe2`: `README.md`.)

- **Nothing chosen, the day is as recorded**: `tools/reseal-day.mjs --only=T010800,T028800,T068400` (03:00, 08:00, 19:00, ten minutes each): the world's hash
  is the recorded one after every minute, 30 of 30; and 08:00 again with the cab equipment in the railway, 5 of 5
  (`check_cab_unchanged.gd`). `--check` says NOT sealed: eight files under `sim/` (the base's and the brakes'; none changed further here). A
  reseal of all 64 windows, no re-make. Run before the screens came in; they change nothing under `sim/`, `disruptions/` or `data/routes`.
- **Saves of each part**, made by each branch's own code and loaded here: the base's in the middle of a caution (it ended, six trains went on), the brakes' under the emergency
  brake past a red signal (sent back after five minutes, no lock-up), the drives' six minutes into a drive (driven to its end, both goals met).
- **The drives with the new brake**, protection at Standard: 22 of the 49 driven again, all those that had less than three minutes in hand, and one more.
  All in time, every goal met, every overtake and crossing as promised, and the protection never braked. No time asked had to be
  changed. The most a train came later into a loop was 43 s (K1). The other 27 had three to six minutes in hand and keep their proof with the old brake
  (marked in `drives.md`).
- **The three drives with a failed signal**: it cost 198, 275 and 361 s; the driver's own loss was below nought in all three; all goals met, one of
  them two minutes after the time asked. The two best are in the list. (Driven before the screens' account took the place of mine.)
- **One of them in the real game scene**, headless, with everything joined (`check_short_drive.gd -- --drive=L133-11-17-stopping+signal_held`, 18 checks, none
  failed): chosen on Home, the trouble on its railway, driven at Standard, there two seconds late, *the railway's delay, not yours*, *Done, and well driven*, and the next one loads
  with one press.
- **The real game scene**, headless: `check_disruption_screens.gd` 30 checks with the protection on, `check_cab.gd` 14, none failed.
- **Tests**: `test_disruptions_join.gd` (10, new); with the files that touch the same code (base, cab, journey record and book, short drives, screens, report, controller) none
  fails. Not the whole suite.

**Not verified:** nobody has seen any of it on a screen: the card, the cab's panel and the drive's card together above all.

## Step 2: all kinds together

**What was changed for it** (beside the merges):

| Where | What |
| --- | --- |
| `disruptions/control.gd` | `turns()`, the player's surroundings and engine, `_fits()`: `base.md`, Choosing. The roads worked out once are kept in `roads` |
| `disruptions/run.gd`, `post_dark.gd` | Points that are wound by hand are `by_hand`: they do not move from the panel, yet trains still plan roads over them. Before, a station with its post dark lost all its roads for the dispatcher |
| `disruptions/places.gd` | `_road()`: the way to the next call by a search that ends there. 1 ms a train instead of 15; choosing a place was 30 to 370 ms in one step, now 1 to 50, a cracked rail or a damaged wire up to 100 with the PC full. The day's orders 690 ms, now 100 |
| `disruptions/overhead.gd` | It took an alarm chain for a dead line (both kept something called `stood`) and the driver's card failed |
| `game/cab_protection.gd` | No warning at a signal this train has leave to pass: the card has said it |
| `game/disruption_facts.gd`, `disruption_sources/` | Cards that agree: one card for a dead line, not two; no limit announced beyond a line that is closed; *normal speed again* not said while another limit holds; *stay at a stand* only from what holds the train; a signal kept so that the train stands aside has not *failed*; no distance in words that stay on the screen |
| `game/journey_record.gd` | A limit of the train itself is judged, with a minute's grace |
| `disruptions/kinds/engine_fault.gd` | The assistant of a player who tries nothing does the right thing at once |
| `disruptions/slow_orders.gd` | No paper for an order that begins half an hour after the train is home |
| `sim/world_snapshot.gd` | A save keeps when services next enter and since when a train gives way to a Vande Bharat (only a player's save, or with disruptions) |

**Found by reading every card of every train** in the lock-up runs (`tools/disruption_lockup.gd --screens`): do that again after adding a kind.
