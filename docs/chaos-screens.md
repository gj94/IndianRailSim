# Chaos mode: what the player sees and touches

26 December 2026. Step 5 of `docs/chaos-mode-plan.md`, to `docs/chaos-contract.md`. What chaos does on the railway: `docs/chaos-core.md`;
what is to be seen at the line: `docs/chaos-view.md`. The cards, the desk and the report themselves: `docs/disruptions/screens.md`.

## Choosing it

"The weather for your journey" has a row under its three columns: **Chaos on your route: Off, Light, Steady, Full**, one sentence for the
level, and on the right how many to expect on this service ("About 2 on this service"). It stands wherever a service is chosen: driving,
riding, a start in the depot. Explore by time, a change of weather in the journey, short drives and the benchmark do not ask.

| | |
|---|---|
| Mouse | click a level |
| Keyboard | down past the last weather (or the last slider), then left and right; up goes back. Tab goes round |
| Controller | the same with the D-pad; RB: weather, sliders, chaos; LB the other way, so one press of LB is there at once |

Start is the same key as before. Off the first time; after that the last choice (`user://disruptions.cfg`, section `chaos`, beside the choice of
"Things that go wrong"). With chaos on, "Things that go wrong" rests for that journey, and the sentence says so when something is chosen there.

## Starting it

`launch.gd` puts the level in the chosen row, and at the hand-over in the tree's meta `chaos_level`. `disruption_screens.gd _begin()` reads
it once and removes it: a new journey gets `Chaos.begin()` with `randi()` as the seed (or `--chaos-seed=`). A loaded save keeps its own,
whatever was handed on. **Restart** goes by the start page and takes the level of the journey along (`launch_chaos`); what happens is drawn
anew. A journey whose chaos was ended restarts without.

`_begin()` runs in the frame the journey was set up in, for a new one and a loaded one alike, with the loading screen up. There it calls the
view's `prepare()`. The screen lifts only when the scenery is in and the player's camera has drawn four frames behind it. The load log has
the line "chaos made ready in … ms, the loading screen up"; it reads "NOT up" if that ever changes.

For developers: `--dev-chaos=<level>`; `--dev-chaos-now=<works|signal|rockfall|flood|tree|cattle|points>[@metres]` puts one ahead of the train at once
(3000 m; nothing else is drawn then; Light when no level is given); `--chaos-seed=<n>` repeats a drawing. All with a start (`--dev-service=K1`), not with a save.

## In the journey

- **Settings** in the pause menu reads "Chaos: Steady, for this journey". Its page has two buttons: leave it as it is (first, so that a
  double press ends nothing) and "End the chaos". Afterwards the ordinary page is back. The remembered level stays.
- **The driver's card, the desk, passengers and platforms** show it as they show every other disruption. The desk adds the trains chaos
  itself counts as held (`holds()`).
- **Stuck points** have rows of their own for the driver (`game/disruption_sources/points.gd`): that he waits for them, how far the men are,
  with "Ask control" while the desk is asked; and, as he comes to the station, another platform than booked. The slower way there is not
  charged to him. Another platform is said once to each: to the driver by his card alone (the same words of control are kept back), aboard by
  one announcement, on the platform of that station by one line until the train is in. The desk's offer "Have them
  wound over now" is the one of `hand_work.gd`.
- **A signal stuck at red** names what the maintainer does and one time that is kept: when he is let past, or when it works again
  (`game/disruption_sources/signals.gd _chaos()`). Leave the desk gives at once waits until the man has been there a minute; the card says so.
- **The line-ahead card** has a small diamond where it lies among the stations, with what it is and how far: gold to go slowly, red to
  stand. It comes from the rows of the driver's own card (`on_the_line()`), so it is never there before he has been told.
  Points and cattle are marked at their own place (`Facts.metres_to()`), and the mark goes when the front of the train is past it.
- **The time to the next stop** (`game/journey_estimate.gd`) is not shown as a number while the train is held or kept at next to nothing:
  the card, F12 and the desk's inspector say "waiting", or "held until 07:13" with the time on the driver's card. A limit for a short way
  only (cattle ahead, the caution past a failed signal) is not taken for the whole way. More than three hours late is "not known".
- **The horn** (H, or B on the controller) is told to `disruptions/lineside.gd whistled()`: cattle go sooner. It counts for the report too.
- Nothing there says "chaos". The word stands on the start page, in Settings and in the report.

## The journey report

The record's `chaos` is `account()` as it stands when the report is made, or when chaos was ended (`stopped`). The page says the level, how
many were drawn, came and were left out, and how many trains were held on the whole railway. Under "What went wrong" each has its trains held;
one the player's train had nothing of is listed as well.

`troubles[].handled`, for chaos only, is how the player dealt with it (`disruption_account.gd _handling()`, once a second while he drives):

| | |
|---|---|
| `asked`, `fastest` | km/h asked of him and his own, at the worst moment. Up to 3 km/h over counts as kept |
| `whistled` | the horn while it concerned him; not doing so is told only for cattle |
| `clear`, `moved` | when he could go after standing for it, and the seconds until he did. Not counted while the signal ahead is red, or a call's time is not over |

These are facts, not marks. The time lost was never his, as with every disruption.

## Tests and pictures

`tests/test_disruption_chaos_screens.gd`: the row by mouse, keys and controller, the hand-over, the flags, the mark, the report.
`tests/test_disruption_chaos_time.gd`: whose time is lost, another platform said once to each, the signal's time.
`tools/chaos_words.gd`: every kind on the shipped day, driven by hand, with all that is said of it; headless.
`tools/check_disruption_screens.gd -- --only=chaos`: the whole game scene, headless. `tools/capture_chaos_screens.gd`: pictures of the start page
and the report. All of them write settings and saves: give them their own `APPDATA`.
