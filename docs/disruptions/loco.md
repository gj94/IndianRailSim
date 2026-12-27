# Disruptions: the train itself fails

Built 25 December 2026 on `next/gw-loco`, on the shared base (`base.md`). Three kinds, off unless the
player chooses disruptions. Code: `disruptions/engines.gd` (what they share),
`disruptions/kinds/weak_engine.gd`, `engine_fault.gd`, `engine_failed.gd`; tests `tests/test_disruption_loco.gd`; the measurements `tools/disruption_compare.gd`.

## What the player gets

**Engine short of power** (`weak_engine`). Two of six motors cut out, one of two sets of power
electronics gone, a weak turbocharger, half of a MEMU's motor coaches dead: 50 to 75 % of the power is left. The
train pulls away weakly and keeps to 75 or 90 km/h. The dispatcher puts it last in its class, so sound
trains of its class get past. After 35 to 80 minutes a fitter puts it right, at its next
stand at a booked call.

**Engine fault** (`engine_fault`). The engine gives no power (or the brakes hold). The driver reads his
instruments; what they show points to one of the things he can try. The right one first: a
minute for a breaker, eight for a walk along the train. Each wrong one costs its own time and
changes nothing. Some can be tried while the train rolls; for the others it must stand. AI
drivers think for a minute, then do the right thing at once in half of the cases, try one or two
others first in the rest. A player who tries nothing for two and a half minutes is told that his assistant goes
on by himself: it always ends. With motors cut out the train goes on at two thirds of its power until a
fitter sees to it at a call.

| Instruments show | Mended by | Seconds | Stock |
|---|---|---|---|
| 25 kV, breaker open | closing the breaker | 40 | electric, MEMU, Vande Bharat |
| no line voltage, wire live | the other pantograph | 60 | the same |
| power trips each time, one motor group's lamp | cutting those motors out | 150, standing | electric, diesel, MEMU |
| control computer's screen blank | switching it off and on | 300, standing | electric, Vande Bharat |
| a door does not show closed | finding that door | 240, standing | Vande Bharat |
| relay's lamp, engine runs | resetting the relay | 40 | diesel, DEMU |
| no fuel pressure, engine stopped | priming and starting | 180, standing | diesel, DEMU |
| water too hot | running without load | 360 | diesel, DEMU |
| brake pipe does not fill | walking along the train | 480, standing | all |

**Train failed on the line** (`engine_failed`). The driver lets the train run to plain track clear of points
and stops. The desk is asked: a relief engine from the nearest station with a depot (18 to 50 minutes by its
distance, then 8 to couple up), or fitters by road (35 to 55 minutes, then the train crawls at 25 km/h). Nobody
answers: the engine is sent after a minute. Meanwhile trains are kept at the station behind,
not in the section behind it, and the roads already set for the failed train are taken back so that others can
have the points. Then it is worked at 40 km/h to the first station road with
another beside it, held there, gets a fresh engine (15 minutes) and goes on. If it failed at such a station, the
engine that comes is its new one.

With *A few* the failing engine, on two fifths of its power, lasts to the next booked stop where others can go round the train
(after 40 minutes without one it has held out), and help is asked for there: nothing is closed. Reason: on a whole
day of *A few* (seed 1, 25 December) one train that failed between Varkala Sivagiri and Akathumuri was itself 88 minutes later than
normal and kept three behind it for 30 to 60 minutes. *A bad day* keeps the failure out on the line.

## The relief engine is time, not a train

It is told of, not seen: no engine runs on the map, none is drawn on the failed train, and the way it takes is not
kept free for it. Chosen because the true one needs all of this, and none of it was safe in a night:

- **An engine by itself.** No stock choice is a single engine (`Stock.CHOICES`), so neither views,
  sound nor passengers know one; and a train added to the running day must be known to saves, browser, forecast.
- **Entering occupied track.** One piece of track holds one train everywhere: route checks, the hard stop
  before an occupied block, the native mirror (edge -> train). A relief engine must run up to the failed
  train on a written authority: that needs two trains on one edge, with the distance between them guarded by something
  else than blocks. (Real practice: the section is closed to others and the engine comes in at
  walking pace; interlocking has no part in it.)
- **Two trains made one, and one made two**, in the graph (a longer path, another length and mass), in the
  native mirror, and for the views (whose engine leads).
- **Pushed by the following train**: the same, and both must then fit one station road; two full-length trains do
  not anywhere here, so the pusher has to set back or run through.

## The player's own train

A kind draws it only when the choice names it (`train = "K1"`). With `own_train = true` (what Home and the settings choose) the base has a draw of its own for
it (`base.md`, Choosing): "few" `engine_fault` and `weak_engine`, "bad" `engine_failed` too. Played through in the real scene by `tools/check_own_engine.gd`.
For the short drives: leave it out, or use `engine_fault` with a named train: a driver who reads
the card loses one to nine minutes.

## Added to the base (`disruptions/run.gd`, `control.gd`)

- `run.rank_train(id, priority)`: the train's dispatch priority is no higher than this while it lasts (effect
  `train_rank`). Put back unless it was given another meanwhile (empty stock).
- The option `own_train` of `choose()`, saved. A kind that picks a train itself should ask
  `Engines.draw(w, ctx)`, which keeps to it.

## Screens

Nothing to add in `game/`: the card of `next/gw-screens` (`docs/disruptions/screens.md`) reads `shows`, `offers`, `doing`
and `attempt` of `engine_fault`, and asks the desk's question. (A card of this branch's own, `game/fault_card.gd`, was
taken out again.) `engine_failed.expected()` is -1 until the train stands aside for its new engine.
## Assumed, not looked up

The shares of power, 75 and 90 km/h with motors cut out, 40 km/h with a relief engine, 25 km/h patched up; 12
minutes to get a relief engine ready, 45 km/h on its way over 1.2 times the straight distance; 8 minutes to
couple up, 15 to change engines; the seconds of each check, and which lamp shows what (made plain on purpose, not a
fault-finding manual). That a relief engine can couple to a MEMU and a Vande Bharat (in truth with an adapter).

## Found on the way

- `Places.electric()` took a DEMU for electric; mended on `next/gw-power`.
- `disruption_compare.gd`: see its head for how to measure other kinds the same way.

## Proof (25 December 2026)

Headless, by the simulation only; nobody has seen any of it on screen.

**Small line, single line** (`tests/test_disruption_loco.gd`): each kind to its end, from several moments; saved and
loaded in the middle it goes on to the last bit as without. Script against native mirror: no difference for the
three kinds on the small line. A sweep of the single line, six trains crossing, 200 minutes each, many moments and seeds, some
with several of these at once: 84 runs, none stuck; 26 more moments had no train to fail.
`engine_failed` costs there 123 to 437 minutes of lateness in all, against 71 without.

**The shipped day**, against the same window without. "Others" is the change in the lateness of all other trains together at the
end of the window. In all of them every train was on its way and there was no safety event.

| Window | Kind, train | Lasted | Itself | Others | Longest wait of another (without) |
|---|---|---|---|---|---|
| 05:30, 95 min | failed: M132, electric, single line Vayalar-Cherthala | 58 | +53 | +54 | 17 (17) |
| | weak: M014, electric, double | 50 | +4 | 0 | 17 |
| | fault: V001, Vande Bharat | 9 | +14 | -6 | 17 |
| 09:00, 95 min | failed: L212, MEMU, Nilambur single branch | 71 | +48 | +150 | 37 (21) |
| | failed: M127, electric, double, at Changanassery | 61 | +52 | +120 | 53 |
| | weak: V004, Vande Bharat | 48 | +10 | +1 | 31 |
| | fault: L200, MEMU, motors cut out | (1) | +6 | -1 | 21 |
| 14:00, 130 min | failed: M024, single line Palliyadi-Eraniel | 68 | +63 | +195 | 63 (19) |
| | weak: M067, single line | 56 | +7 | -15 | 19 |
| | fault: V010, Vande Bharat, single line | 9 | +14 | -13 | 22 |
| 18:30, 120 min | failed: M079, diesel, single line, Kulitturai | 59 | +82 | +13 | 15 (17) |
| | failed: V003, Vande Bharat, single line Tirunettur-Kumbalam | 51 | +52 | +26 | 17 |
| | weak: M036, single line | 65 | +8 | -13 | 17 |
| | fault: M011, diesel, single line | 9 | +12 | -5 | 20 |
| 22:00, 95 min | failed: M026, diesel, Kanjikode-Walayar, double | 89 | +70 | +97 | 48 (15) |
| | weak: L215, MEMU, single branch | 37 | 0 | 0 | 15 |
| | fault: S020, diesel | 9 | +3 | -7 | 18 |

M024 was run again on 25 December with everything joined: the same figures. Of the 63 minutes M031 stood at Eraniel, 38 are the failure itself: the
only track is taken. For the other 25 the dispatcher let the train that came the other way over the single line first. That is its ordinary
choice and has nothing to do with the kind; nothing was changed for it. With *A few* this can no longer happen.

(1) Still on reduced power when its window closed, so its end was not seen on the day.

The railway was normal again (the last minute in which any train stood ten minutes that did not without) at once after a weak
engine or a fault, or within the hour; 59 to 88 minutes after the start of a complete failure (05:30, 09:00, 22:00; not measured
the same way at 14:00 and 18:30).

At 08:00 (70 minutes, `engine_failed` on S024) the day was saved and loaded in the middle of the failure and ended the
same as without; the failure was still going on at the close.

**Mended after these windows**: M127 at 09:00 stood short of its place at Changanassery with its tail within the clearance of the
points, so nobody could be taken round it and two trains waited 53 minutes with a free platform beside it. A failing train now
keeps outside the clearance of any points, and runs on to its place when it is on the road of its next
call. The same case again, 22 simulated minutes: M127 stands
at its place and both trains have gone round it and are on their way to Kottayam. After the mend: all tests, 14 more runs of the single line
(none stuck) and the native comparison (no difference) again. The day windows in the table are from before it.

**Not proved**: a whole day; several of these failing at once on the shipped day; the player's own train driven through a failure
outside the small line; anything on screen.
