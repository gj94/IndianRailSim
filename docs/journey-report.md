# Journey report and logbook

A driven journey ends with a report: what was booked, what happened, how it was driven and
who lost the time. The logbook keeps every one.

## The design, and why

Settled from the code of R126 before building.

1. **A recorder beside the railway, not in it.** `game/journey_record.gd` reads the world
   between steps and writes only its own data. Nothing is under `sim/`: a file added there
   breaks the prepared day's seal (`docs/day-seal.md`), and the recorder needs nothing from
   inside a step. The timetable already keeps every booked and actual time, `world.events`
   every signal passed at danger, and `dispatch_holds` why a train waits.
2. **It samples once a frame, and once a second for the dearer questions.** Speed against the
   limit and the braking of a stop are read each frame. The signal ahead, waits and other
   trains are asked once a simulated second or less. The railway is touched by one thread at a
   time and the step runs only while the frame is drawn (`main.gd`), so a node's `_process`
   may read it.
3. **It needs no line in `main.gd`.** `game/journey_book.gd`, the node that owns the
   recorder, is a child of the journey tools (`game/journey_tools.gd`), which `main.gd` already
   creates before a save's view is restored. Its page's buttons reach it through the HUD's own
   `action_requested`.
4. **One record for each train the player is aboard.** Every second of it is one of three
   kinds: driven by the player, driven by the AI, or skipped. A time skip runs on a worker, so
   the recorder does not look during one. Afterwards the calls come from the timetable and the
   whole gap is "skipped". Nothing done by the AI or in a skip is judged as the player's.
5. **Lateness is divided, not blamed.** Between two calls the change in lateness is known
   exactly. What the signals cost comes off first (the railway's), then the share of the time
   the AI drove; only the rest is the driver's. The parts always add up to the change, so
   a train handed over late, or held for an overtake, cannot count against the driver.
6. **Facts are stored, and the assessment with them.** The rules are in one file,
   `game/journey_assessment.gd`, and below. A stored report keeps the result it was given,
   with the version of the rules.
7. **The logbook is one small file for each journey**, in `user://logbook`, beside the saves.
   Finishing a journey never rewrites an older one, so no failure can lose more than one file.
   Totals and bests are worked out from the files, never stored.
8. **A journey in progress is saved in the session** (`save_load.gd`), an optional field, as
   the weather is. The railway's save format is unchanged, so old saves still load.

## What is recorded

- **Each call:** booked and actual arrival and departure; made, missed, or doors not open
  long enough; how far the front of the train stood from its mark (the mark centres the train
  on the platform); how hard the stop was; who drove to it: you, the AI, a skip, or before you
  joined. The edge of the map is a timing point, not a stop.
- **Time and distance** driven by you, by the AI, and skipped.
- **Speed** more than 3 km/h over the limit (the HUD's own allowance), while you drive: for how
  long, the most, and where. Not for 30 s after a limit changes by the clock under the train.
- **Signals passed at danger**, and whether control had to send the train back; how often the
  protection had to brake, a warning was not acknowledged, or its emergency brake came on
  (`docs/disruptions/brakes.md`); points run through, buffer stops, emergency brake.
- **Waits** of 30 s and more, with the place, the reason and whose they are:

| Whose | Reason |
| --- | --- |
| The railway's | a named train overtakes, crosses, or clears the line ahead (from the dispatcher, or seen to overtake meanwhile); or just a red signal |
| Yours, not as driver | the train is held from the dispatcher's desk by your order |
| Yours | doors opened late, standing with a clear signal, standing beyond a call that did not count, waiting for control past a signal at danger |

  Standing out the booked time, or while passengers change, is not a wait.
- **Overtakes** both ways: a train going the same way on the same line that was wholly behind
  is now wholly ahead, or the reverse. Trains going the other way are not listed.
- **Passengers** carried: those aboard at the start and all who boarded.

## How lateness is divided

At each call the change in lateness since the last (being early counts as nought) goes, in this
order, to:

1. **the railway:** time standing at red signals; running below the line's speed because the
   signal ahead is red or yellow, and regaining speed afterwards. A signal beyond the next
   booked stop does not count, nor does getting away from a stop. And whatever a disruption
   takes: a slow stretch, the caution past a failed signal, a lack of power, a train that is held
   (`docs/disruptions/screens.md`; told under *What went wrong*, not among the waits);
2. at a stand, **you**: doors opened after more than 15 s, or standing more than 20 s with the
   way clear;
3. of what is left of a run, **you** and **the AI** by the share of its time each drove;
4. what is left of a stand is **station work**.

Time won back is counted the same way. The parts add up to the change exactly
(`tests/test_journey_record.gd`).

## The rules of the assessment

`game/journey_assessment.gd`, version 2 (25 December 2026: the protection's braking; time won by breaking the rules). No station, train or line is named. Nothing is judged
under five minutes of driving with no stop made. Areas are Good, Fair or Needs work:

| Area | Good | Fair | Needs work |
| --- | --- | --- | --- |
| Timekeeping | ended within 1 min of time, or you lost no more than 4 min for each hour driven (2 min at least) | up to 10 min an hour (6 min at least); or left a call over 30 s early | more |
| Stops | every one made, three in four gentle, none hard | one missed or unserved, or a hard one | two or more missed (or the only one), or over a quarter hard |
| Speed | over for up to 10 s, by up to 6 km/h | up to 60 s an hour, by up to 12 km/h | more |
| Signals | none passed at danger, and the protection never had to brake | it braked for a red signal, or a warning was not acknowledged, up to twice an hour (twice at least) | more often, or its emergency brake; one or more passed at danger; or run through points, into a buffer stop or onto occupied line |

The loss in timekeeping is what you lost less what you won back. Time won by speeding, or by a stop
run through or left before it counted, is not won: the seconds gained above the limit, the stop's
booked time and a minute for the braking and getting away are added to your loss and to the
lateness, and with 15 s or more of it timekeeping is at best Fair.

A stop is **gentle** when the mean braking over its last second or two is at most 0.40 m/s² and
no second of the braking was over 0.75; **hard** over 0.65 or 1.0, or with the emergency
brake; **firm** between. (The AI's stops are 0.10 to 0.12 at the end, 0.58 at most before it, for
nine in ten of 296 stops at 14:00; full service brake held to a stand is about 0.75.)

The headline follows from the areas: all good is *A well-driven run*, with *held up by the
railway* or *of a late train* when it ended five minutes late or more for that reason; one or
more fair is *A good run, with something to tidy up*; one poor names it; two or more is *A
rough run*.

**Where the allowance for time comes from.** The AI drove 77 trains for an hour from 14:00 on the
shipped day, each recorded as if by hand: the loss put down to the driver was under 60 s an hour
for nine in ten, under 156 s for nineteen in twenty, 226 s at worst. So 240 s an hour is
what even perfect handling can be charged with, and a good driver stays Good.

## The pages

`game/journey_pages.gd`, all from `game/menu_theme.gd`: the headline and one line on the train,
the four areas, every call in a table, and beside them the choices, who drove, where the time
went, the waits and the overtakes.

- **Off the map:** `game/boundary_arrival.gd` moves the camera as before, then opens the report
  in place of the plain page (which stays for a train with no record).
- **At its last call:** once the passengers are off (10 minutes at most) the report opens by
  itself, if you drove and no menu or desk is open.
- **In a time skip:** the page that ends the skip offers *Journey report*.
- **Any time:** Pause → Journey → *Journey report* (so far, or the last one) and *Logbook*;
  Home → *Logbook*.
- Up / Down and Enter, or D-pad and A; Esc or B back; PgUp / PgDn or the right stick scroll the
  calls and the facts beside them; the wheel scrolls what it is over.

A train you leave after driving it stays on record: come back and it is the same journey; if it
ends without you its report goes to the logbook with a short notice. A ride of five minutes or
more is kept too, not judged.

## The logbook on disk

`user://logbook/<date>-<time>-<service>-….journey`, beside `saves`: a marker line, the SHA-256 of
the rest, then JSON. Copy the folder to move it to another PC.

- **Written at the moment the journey ends**, beside its place, read back, then moved in. A
  report whose move was interrupted is found at the next look.
- **If the disk refuses**, the report is kept in memory and in every save, a notice says so, and
  it is tried again every 30 s and on leaving.
- **Quitting** at the last call before the passengers are off files it.
- **Damaged:** the file is left where it is, counted on the page, and nothing else is affected.
- **Older version:** missing fields are filled, and a report without a result is judged by
  today's rules. **Newer version:** left alone and counted.
- **Finishing the same journey again** from an earlier save adds a second report; totals and bests
  count the journey once, by its newest finish.

## Saves

`save_load.gd` adds an optional `journey_records` to the session; `restore_view` gives it back.

- A save made **before this existed** loads as it always did. Its record begins at the load:
  earlier calls show the timetable's own times, marked *before you joined*, are not judged, and the
  report says why.
- A record that cannot be read is dropped, a new one begins, and the report says so.
- An older game loads a newer save and ignores the field.

## For the other PC

**Nothing in `main.gd`, `hud*.gd` or the other files listed as yours is changed, and no line in
them is needed.** The files changed outside the new ones, a few lines each: `journey_tools.gd`
(makes the book), `save_load.gd`, `boundary_arrival.gd`, `time_skip.gd`, `controller_input.gd` (B and the
right stick on the page), `pause_menu.gd` (two choices), `launch_home.gd` (Logbook).

One limit follows from needing no line there. The recorder looks once a frame, so at high
fast-forward its looks are far apart; over 0.7 s of railway time between them, a stop made by hand is
listed without a word on how gentle it was.

**What it costs** (one train on record, the shipped day, 1/30 s steps): 16 to 19 microseconds for the
middling look, 31 to 37 on average, against 2.5 to 3.5 ms for the railway's own step.

Nothing under `sim/`, `data/` or `tools/native/` changed: the day needs no reseal. The new scripts'
`.uid` files are made here by hand in the engine's format; an import may rewrite them.

## Tests and tools

- `tests/test_journey_record.gd`: three runs of K1 (good; ten minutes late and held eight more; badly
  driven), the same railway with the recorder on and off, skips, saves, the edge of the map,
  overtakes, the rules, the logbook.
- `tests/test_journey_book.gd`: filing, the pages with the real HUD, the report off the map, a disk that
  refuses, quitting.
- `tools/check_journey_report.gd`: the real game scene, headless, start to finish.
- `tools/capture_journey_report.gd`: pictures of the pages alone.
