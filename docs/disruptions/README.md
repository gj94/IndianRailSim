# When things go wrong

Branch `next/gw-join`, 25 December 2026: failures and delays on the railway, short drives, and a brake and red signals that
matter for the train you drive. It has the work of nine branches; each has its own page with details and proof (last section).

## What the player gets

- **Things that go wrong** (Home → Settings & controls, or Settings in a journey): *none* (as before, and the first choice), *A few*, *A bad day*.
  - *A few*: about one trouble in two and a half hours somewhere on the railway, one at a time; more often than not ahead of your own train. Seldom, a small fault of your own engine.
  - *A bad day*: about two an hour, up to four at once; your engine can fail for good. Trains get very late, and the railway recovers.
  - From the day's beginning there are caution orders for slow stretches as well: 4 or 9 on the whole railway.
- **A card in the cab** says what is wrong, what to do now and what comes next. **Y** (A on the pad) answers or folds it. Do nothing, and
  control or your assistant goes on in time: no trouble waits for a key.
- **The dispatcher's desk** has a page *Wrong now*: what, where, how far they are, which trains it holds, and questions you can answer (send a relief
  engine? let the maintainer have the signal to himself?). The failures stand on the map too. Passengers hear why they wait.
- **The journey report** has *What went wrong*, and never counts that time against you.
- **Short drives** (Home): 69, each 20 to 45 minutes of the real day with a purpose; 20 of them *When things go wrong*, with fifteen of the kinds below.
- **The brake takes time**, and a red signal has consequences: a warning, the protection's brake, control's word and the way back behind the signal.
  Three settings from *Beginner* (the first choice: nothing to acknowledge) to *Strict*.

## The kinds

| Trouble | What happens | It ends when |
| --- | --- | --- |
| **Signals** | | |
| Signal failure | One signal stays red. Stop, ask, pass it at 15 km/h on leave | The maintainer has mended it |
| Signal without a light | A dark signal counts as red; then a man with a hand lamp waves trains past | as above |
| Signals out between stations | One train at a time over the stretch, 25 km/h | as above |
| Signal post without power | All signals of a station dark; points are wound by hand for each train | The power is back |
| **Points and track** | | |
| Points failure | Roads over them as they lie are used; then they are wound by hand, 15 km/h | Mended between trains |
| Track shows occupied | Trains are taken round it, or pass on leave | The relay or joint is changed |
| Cracked rail | One line closed, then 20 and 30 km/h over it | A new rail is in |
| **Overhead line** (diesels run on) | | |
| Power off | Electric trains roll as far as they can, and start again one after the other | Switched on again, or the fault found |
| Lightning | The same two to four times, a few minutes each; with a storm over the line only | The storm is over |
| Line damaged | One or both lines closed to electric trains for longer; diesels pass at 30 km/h | The tower wagon is done |
| **Your train or another's** | | |
| Engine fault | Read the instruments, try what they point to; wrong tries cost time | Mended, or motors cut out and a slower run |
| Engine short of power | Slower, at 90 km/h at most | A fitter at a station |
| Train failed on the line | A relief engine, about an hour; hauled to a station, and a fresh engine there | It goes on. With *A few* it always reaches a stop where others can pass |
| Train may only run slowly | 60 or 75 km/h; faster trains are let past | Put right at a station |
| **Speed held down** | | |
| Speed restriction | 30 to 60 km/h over some kilometres, known from the day's beginning | Its hour comes |
| Heavy rain | Slower; water over the rails closes the line; a patrolman walks it before the first train | The water has gone down |
| **People, animals, crossings** | | |
| Alarm chain pulled | The brake goes on by itself; guard and assistant look | The chain is back, 3 to 10 minutes |
| Animals on the line | Whistle, slow down, stop if they stay. No animal is ever hit | They leave; the caution is taken off |
| Level crossing gate failed | Stop short of the road, wait for the green flag, walking pace (shipped map only) | A fitter has mended it |
| Passenger taken ill | A doctor waits at your next call, some minutes longer there | They have been looked after |

## How a day is drawn

- The clock is cut into 20-minute slots; the seed and the slot say whether, when and which. The same seed gives the same day.
- **Variety.** The kinds are drawn in rounds of eight, none twice in a round, by their weights (`weight()`: rain needs a sky, elephants a forest, chains the day).
- **Near you.** The place is looked for ahead of the player's own train first in 6 draws of 10 (*A few*) or 4 of 10 (*A bad day*).
- **Your own engine** has a draw of its own, 1 slot in 20 or 1 in 10, then at least two hours' rest.
- **What costs much** (`heavy()`: a failed train, heavy rain, slow orders) is drawn seldom with *A few*, and two of them are never on one single line in either.
- **Safety.** No signal, route or lock is ever bypassed. A failed signal is passed only on a leave, once the road is set and proved clear, at a speed the
  train is held to. Points cannot be thrown under a train. Every trouble ends by itself, also when nobody answers.

To choose one by hand (tests, playtests), or to add a kind in one file: `base.md`.

## With nothing chosen

`world.disruptions` is null and one null test skips each hook. A whole day was run and compared with the recorded one: **the
same at all 381 recorded states**. At 16 of them distances differ in the last digits (below 1e-7); three of these were checked against `main`'s own code, which
gives the same three values, so they come from the comparison and not from this work (item 4 below).

## Whole days with trouble

`tools/disruption_day.gd`, 25 December, all on commit `c2e5cbe2` (the code handed over), each set beside the normal day. Every one of the 458 trains finished on every day, and no unsafe state was found.

| | A few, seed 1 | A few, seed 3 | A bad day, seed 1 | A bad day, seed 3 |
| --- | --- | --- | --- | --- |
| Troubles, with slow orders (of 32 hours) | 17 | 22 | 76 | 84 |
| of them slow orders | 7 | 8 | 17 or more | 22 or more |
| Later than normal, all trains, mean | 1.3 min | 1.6 | 4.3 | 3.1 |
| Vande Bharat / superfast | 3.3 / 2.1 | 2.9 / 2.9 | 4.9 / 7.4 | 2.8 / 3.7 |
| Mail and express / local | 1.1 / 1.0 | 2.6 / 0.3 | 6.1 / 2.0 | 4.8 / 1.8 |
| Nine in ten trains less than | 9.7 min | 10.2 | 16.5 | 13.6 |
| Trains more than 30 min later | 5 | 10 | 18 | 14 |
| The latest | 45 min | 54 | 67 | 72 |
| Longest wait (normal day: 34) | 36 min | 42 | 48 | 59 |

- "Or more": the game keeps the last 50 troubles that are over, so the kinds of the earliest ones of a bad day are not known.
- *A few*, seed 1 was first run with a train that failed out on the line: 60 minutes the longest wait, 88 the latest train. That is why the
  failing engine now lasts to a stop where others can pass (`loco.md`). (The two runs are not like for like: the failure hit another train the second time.) In seed 3 it is this kind again that makes the longest wait (M024, the failed train itself) and the latest train.
- Even so a passenger train can wait 36 to 43 minutes at Thiruvananthapuram for the single line to the south: a few minutes' delay changes the order of the
  crossings there. It is no one kind's doing, and was left alone.
- Two more days of the morning, on earlier code (*A few* 2, *A bad day* 2), ended as well: all trains home, latest 57 and 87 minutes.

## Lock-ups looked for

Two small lines full of crossing trains, with several troubles at once (`tools/disruption_lockup.gd`): 250 attempts on the single line, 185 on the small network, each with its own seed.
**None locked up**; the longest wait was 114 minutes. The last 60 ran on the code handed over, the others before the last edits. This is a search, not a proof.

## Tests

The full suite on commit `c2e5cbe2`: 2740 passed, 0 failed. Its log has script errors from `geographic_world.gd` 543 and `line_frames.gd` 588; both files are as on `main`, and the
same tests print them there too. In the real scene, headless, on the same commit: screens 30 checks, own engine 25, cab 14, a short drive with a signal failure 18; none failed.
An hour of a bad day through a save ends in the same state. After that commit only the list of short drives (its tests were run again: 29 passed), three tools and the documents were changed.

## What the main PC must do

1. **Merge** `next/gw-join`. Files of yours are untouched: `main.gd`, `platform_audio.gd`, `geographic_world.gd`, `frame_trace.gd`, `launch.gd`,
   `depot_start.gd`, `door_control.gd`, `hud*.gd`, `world_view.gd`, `simulation_warmup.gd`.
2. **Reseal** the day (`node tools/reseal-day.mjs`): **the full reseal has to be run on the main PC**, because 12 files of `sim/` have changed; until then the check says *not sealed*.
   Here only three windows (03:00, 08:00, 19:00) were replayed and compared, all the same, and nothing was recorded.
   If the day is made again, find and prove the drives again (`drives.md`; about 2 hours).
3. **Hooks in your files**, none needed for it to work, in order of worth:

| Where | What | Details |
| --- | --- | --- |
| `main.gd` (**done**, 25 December) | The HUD's limit takes the train's own limit too (15 km/h past a failed signal, 75 with a bad coach). Without it the HUD shows line speed while the card shows less | `slow.md` 2 |
| `geographic_world.gd` and `world_view.gd`, lamps (**done**: `signal_asset.gd` `shown()`) | A signal without a light looks dark. Without it: red | `signals.md`, For the other PC |
| `main.gd`, `KEY_H` | `Lineside.whistled(world, train.id)`: animals move off when you whistle. Without it they leave in time all the same | `lineside.md` 1 |
| Scenery | `Lineside.scene(world)`: broken gate, gatemen with flags, cattle or an elephant, guard on the ballast. Nothing of it is drawn yet | `lineside.md` 3 |
| Speed boards | Temporary boards for slow orders; the permanent boards must read `disruptions.own_limit(edge)`, or a loaded game shows the lowered speed on them | `slow.md` 1 |
| Train view and sound | Pantograph down, motors silent on a dead line | `power.md` |
| Patrolman | `heavy_rain.gd` `patrolman(run)`, `run.data.water` | `slow.md` 4 |
| `main.gd`, `hud_strip.gd` | The real brake as a second bar; the notice *SHORT DRIVE* | `brakes.md`, `drives.md` |
| `hud.gd` HELP | "Y answers the card that says what is wrong", "K acknowledge a warning" | `screens.md`, `brakes.md` |
| Sounds | Air under the coach, whistles, a tone when a card comes | `lineside.md`, `screens.md` |

4. **Known in `sim/`, left alone:** `receiving_berths.gd` `_arrivals` is static and outlives a railway: a second railway in one process can differ in the last digits of
   some distances. Harmless in play; it makes comparisons in one process differ (`tests/disruption_trial.gd` empties it).
5. A player's save now keeps when services next enter and since when a train gives way to a Vande Bharat. Older saves load. A prepared day's states have no new field.

## Assumed

No source was at hand for the working rules, only what is commonly known. Every page has its list; those that shape play most:
15 km/h past a failed signal and about a minute for leave; stopping at every failed gate; 30 km/h for animals; a relief engine in 30 to 60
minutes, 40 km/h with it; 60, 45 and 20 km/h in rain and water; the brake times by kind of train; how often anything happens at all (more often than on the real railway).

## What nobody has seen on a screen

All of it. Cards, desk page and settings were drawn alone as pictures; the scene was run headless. Not seen: any card over the 3D world by day or night, the red
signal's panel, the short drives' page in play, whether cards hide something, readability on a television, real controllers. Nothing was heard either.

## Playtest, in order of importance

1. **A normal journey with nothing chosen.** Brakes first: does the train stop as you expect after the change? Settings has the protection's three levels.
2. **Short drives → When things go wrong**, one with a signal failure: is it clear what to do from the card alone? Is waiting for leave too long?
3. **A few**, an ordinary hour of driving: did you meet something? Too often, too seldom?
4. **Your engine fails** (Short drives, *Engine fault*): can the fault be found from what the instruments show? Is it fun?
5. **A bad day** from 08:00 at the desk: can you follow what is wrong and where? Do the questions matter?
6. Pass a red signal on purpose in *Standard*: the brake, control, the way back.
7. A power failure in an electric train on the open line; then the same with a diesel.
8. Save in the middle of a trouble, load it, go on.
9. The report after a drive with a trouble: does it feel fair?
10. Heavy rain by night, and the cards' readability then.

## Tools

`tools/disruption_day.gd` (a whole day) and `disruption_day_table.py` (days side by side); `disruption_lockup.gd` (tries to lock the small lines up); `disruption_compare.gd`, `disruption_window.gd`
(a window of the day with and without); `check_disruption_screens.gd`, `check_own_engine.gd`, `check_cab.gd`, `check_short_drive.gd` (the real scene, headless); `prove_drives.gd`.

## Pages

`base.md` (how it works, how to add a kind) · `signals.md` · `points.md` · `power.md` · `lineside.md` · `loco.md` · `slow.md` · `screens.md` · `brakes.md` · `drives.md` · `join.md` (how they were joined)
