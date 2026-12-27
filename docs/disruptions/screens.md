# Disruptions on the screens

Built 25 December 2026 on the base (`base.md`): what a player sees of a disruption and how he answers. It works for
whatever kinds are in `disruptions/kinds/`; none is named in the screens.

## What the player gets

- **Choosing.** Home → Settings & controls → *Things that go wrong*: None (at first), A few, A bad day, a sentence under each.
  Remembered on this PC (`user://disruptions.cfg`) for the next journeys. In a journey: Pause → Settings → *Things that go
  wrong*, which counts at once ("None" ends what goes on) and is remembered too. A saved journey keeps what it was begun with; a short drive
  and a benchmark get none.
- **At the controls:** a card at the left edge, under the driver's strip (and under the dispatcher's notice and the event
  history when they show): what is wrong, why, the speed to keep to and how far, what to do now, what comes next. Up to two
  more things stand under it in a line each. It is not there when nothing is wrong. The other places stay free: the line ahead,
  the line-ahead card at the right, the messages at the top, the warnings of the train's protection low in the middle
  (`next/gw-brakes`), the short drive's card at the bottom left (`next/gw-drives`).
- **One key: Y. On the controller A;** at a stop, where A works the doors, R3 + A. It does what the card says beside it: ask control; choose from a
  list (a page with the railway paused, arrows / D-pad and Enter / A); or "Seen", which folds the card to one line until something
  changes. A warning of the protection has A first.
- **At the desk (D):** a page *Wrong now* beside Attention and Decision log. Left, what waits for an answer: yes, no, and what happens if nobody
  answers, counting down. Right, each disruption: what, where, since when, until about when, how far it has come, which trains it
  holds, *Map* (goes there), and what the desk may order. Y and N answer the first question; LB / RB reach the page, then the D-pad and A.
  On the map (in plan and the diagram) the track, signals and trains concerned are amber, with the number of the list.
  The page comes up by itself the first time something is wrong. In the cab the Dispatch button says "1 to answer".
- **In a coach:** what the kind says to passengers, 25 seconds, in the card's place. **On a platform:** under the platform's panel, a line for each of the
  trains listed there that is held up: "K1 is held up at X: signal failure. It should go on at about 08:20."
- **In the journey report:** *What went wrong*: each disruption the train met, what the player did, how it ended, how long the train stood and about what it cost.
- Nothing flashes, nothing moves, no sound.

**Time lost** to a disruption goes to the railway's side of the ledger, a fault of the player's own train included: while it stops or slows the
train (against what line and train allow without it) and while the train regains speed. An emergency brake that a disruption puts on is not the
driver's. (`game/disruption_account.gd`, asked once a second by the journey's record, only on a railway with disruptions.)

## No hook in main.gd

`game/disruption_screens.gd` is a child of the journey tools, as the journey book is. After `main.gd` has set the journey up it gives a new
railway what was chosen (so the line in `base.md`, "For the other PC", is **not needed**; if it is there all the same, the railway
has its disruptions already and nothing is chosen twice). With none it does not process and has made no card, page or mark.
Whoever chooses disruptions for a railway that runs (a short drive) calls
`preload("res://game/disruption_screens.gd").of(game).wake()` afterwards.

## Files

| File | |
|---|---|
| `game/disruption_facts.gd` | everything the screens say, as plain values from the base and from what kinds offer; `answer()` |
| `game/disruption_sources/*.gd` | what several kinds share, turned into the same rows (below) |
| `game/disruption_card.gd`, `disruption_board.gd`, `disruption_marks.gd` | the card, the desk's page, the marks: they draw what they are given |
| `game/disruption_screens.gd` | joins them to the game: when, where, keys |
| `game/disruption_choice.gd` | the choice, its words, its page on Home |
| `game/disruption_account.gd` | the journey report's part |

Edited, a few lines each: `journey_tools.gd`, `launch_home.gd`, `pause_menu.gd`, `controller_tsw.gd`, `controller_camera_shift.gd`,
`dispatch_desk.gd` (LB / RB onto the new page); in a commit of their own `journey_record.gd` and `journey_pages.gd`.

## What a kind may offer

All optional; without any the base's effects, stage and notices make the card and the page.

| Method | For |
|---|---|
| `shows(run)` | what the driver's instruments show |
| `offers(run)`, `attempt(run, id)`, `doing(run)` | things the driver can try, as in `engine_fault.gd` |
| `card(run, train_id)` | a driver's row of its own; the fields: `ROW` in `disruption_facts.gd` |
| `desk_offers(run)`, `desk_do(run, id)` | what the desk can order: `[{id, text}]` |
| `choices(run, request)` | the words for its question: `{yes, no, otherwise}` |
| `expected(run)` | the clock when it should be over, -1 when nobody can say |

A question of a kind's own is shown at the desk; in the cab only when the disruption is that train's own.

**The six branches** offer their words through files several kinds share. `game/disruption_sources/` has one small file for each of them; it
says nothing while the other file is missing, so nothing need be done when they are joined:

| Source | Reads | Gives |
|---|---|---|
| `signals.gd` | `signal_working.gd` `card()` | the row about the signal ahead |
| `slow_orders.gd` | `slow_orders.gd` `list()`, `under()` | the words of the caution order |
| `overhead.gd` | `overhead.gd` `advice()` | what to do without current |
| `lineside.gd` | kinds with `order(run, train_id)` | animals, gates, the alarm chain |
| `hand_work.gd` | kinds with `order(run)` while "worked by hand" | the desk's order to wind points over |
| `questions.gd` | what is asked: `wind`, `work`, `relief`, `clear`, `signal_to_maintainer` | words for the answers ("Send the engine" / "Send fitters by road") |

**Tried with each branch's own files** (25 December, a copy of its `sim/` and `disruptions/` with these screens, the made-up double line, every kind once
to its end, all rows and pages drawn): post_dark, section_signals_out, signal_failed, signal_out, points_stuck, rail_fracture, track_occupied,
engine_failed, engine_fault, weak_engine, power_trip, storm_trips, wires_damaged, heavy_rain, slow_order, train_limit, animals_on_line, chain_pulled,
passenger_ill. `crossing_fails` has no level crossing on that line and was not seen. The six together were not tried.

**What nobody has noticed is not shown.** A run is on the desk's page once its kind has told the desk of it (or, when it tells nobody anything, once it
has an effect); on the driver's card once he was told or his train feels it. So animals no train has met, or a chain that will be pulled in ten minutes, stay hidden.

## For the joining agent

- **Leave out `game/fault_card.gd`'s hook** (`loco.md`): this card shows the same fault and takes the same answers.
- `next/gw-brakes` and `next/gw-drives` touch `journey_tools.gd`, `launch_home.gd`, `controller_tsw.gd`, `journey_record.gd` and `journey_pages.gd` too, in other lines.
- `slow.md` has a mend for `journey_record.gd` `_handling` (a train's own limit is watched): it stands beside this, untouched.
- The wait for control after a signal passed at danger (`next/gw-brakes`, `t.cab.incident`) stays the driver's: a train that does so stands beyond the signal, where this finds nothing.
- `engine_failed` draws 170 minutes and ends itself much sooner, so both screens say "until about" a time hours away. One line in the kind mends it:
  `func expected(_run) -> float: return -1.0` ("until it is mended").
- `signal_held` and `signal_failed` look alike to a player; see `signals.md` 5.

## For the other PC

Nothing is needed. Worth having in `game/hud.gd` `HELP`: "Y answers the card that says what is wrong · at the desk Y yes, N no".

**Where a sound would fit** (none made): one soft tone when the card comes up or a question arrives for the player's own train (`disruption_screens.gd`
`_driving`, where a folded card opens again); the station's chime before the words on a platform; the crew's voice on the radio for "you have leave".

## Assumed

Asking control gives the leave at once; unasked it comes after the base's minute. The player at the controls answers for his own train only; everything else is the desk's.

## Proof

- **The real game scene**, headless (`tools/check_disruption_screens.gd`, 30 checks, none failed): with nothing chosen nothing is made and nothing
  processes; chosen on Home it is there in the next journey; the pause page ends it at once; a signal fails ahead of the player's train, the card comes
  up 3 km before it, D shows the desk on it with the signal and the train it holds, LB reaches the answers, a save in the middle goes on, Y asks control, the leave comes, the
  caution counts down, Y folds the card and A on the controller opens it, the failure ends, and the report has it with "You asked control for leave", timekeeping and signals both Good.
- **Tests:** `tests/test_disruption_screens.gd` (11), `tests/test_disruption_report.gd` (1): a fault of the train's own that holds it 14 minutes charges the
  driver less than 5 s and is no emergency brake of his; without the account's line in the record it charges him 583 s and the test fails. The tests of the journey record and book, the
  controller, Home, on foot, the wipers and the map pass as before.
- **The day is untouched:** no file under `sim/`, `data/` or `tools/native/` is changed; the seal check names the same seven files as the base alone.
- **What it costs**, shipped day at 08:00, disruptions going on, seven simulated minutes: the driver's facts 0.04 ms (one in twenty over 0.11), four times a second; the
  desk's 0.75 ms while it is open; the platform's 0.5 ms every two seconds. Nothing chosen: nothing.
- **Pictures** of cards and pages alone (`tools/capture_disruption_screens.gd`, 1280x720 and 1600x900). **Nobody has seen them over the 3D world**, by day or night, nor used
  them with a real controller.

## Limits

- "Until about" is the kind's own end, which it may move; a kind with `offers` says "until it is mended".
- "Holds" names trains the disruption stops, those that ask, those whose reason at the desk is its own, and those that wait for one of these. A train merely slowed is not named.
- After a time skip only notices of the last two minutes are read out; the desk's page has all that still goes on.
- The report counts the shortfall of speed in full while a disruption slows the train, so a player who dawdles just then is not charged either.
- The numbers over the map can lie on a train's name when both are at one place.
