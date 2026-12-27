# Disruptions: signal failures

Built 25 December 2026 on the base (docs/disruptions/base.md). Four kinds, each one file in
`disruptions/kinds/`; what they share is `disruptions/signal_working.gd`. Nothing under `sim/` and
nothing of the base was changed. Tests `tests/test_disruption_signals.gd`; costs on the shipped day
`tools/signal_failure_windows.gd`.

| Kind | What happens | The driver | The dispatcher | Lasts |
|---|---|---|---|---|
| `signal_failed` "Signal failure" | a home, starter or automatic signal stays at danger | stops, waits for leave, passes at 15 km/h over the points or to the next signal | the maintainer asks for the signal to himself: 3 to 4 minutes with nobody past it, or refused and 9 minutes between trains | about 12 to 24 min |
| `signal_out` "Signal without a light" | it shows nothing at all, which counts as danger | misses the light after a yellow; by night looks for it at 40 km/h; at a station a man with a hand lamp then shows him past without a stand | leave as above, and the man is out there after 3 to 5 minutes | 10 to 25 min |
| `section_signals_out` "Signals out between stations" | 2 to 5 automatic signals in a row are out (both ways on a single line) | one leave for all of them: 25 km/h to the first that works, no stop between | one train at a time on the stretch; the others wait at its first signal | 15 to 30 min |
| `post_dark` "Signal post without power" | every signal and all points of one station's post | stops at the home and again at the starter; each time his turn must come | one movement at a time in the order the player gives leave; points wound by hand, 45 s and 50 s a set | 15 to 30 min |

## The life of each

- **signal_failed.** "on his way" for 60% of the time drawn; then he waits for a gap (no train
  within 3 km, four minutes at most), asks (`signal_to_maintainer`, given by itself after a
  minute), has the signal for 2.5 to 4 minutes, and it works; one time in four he has to come back
  once more, five minutes later. While he has it, answers "given" are kept, not lost.
- **signal_out.** Stations: a man with a lamp stands there after 3 minutes (starter) or 5 (home).
  From then on a train that comes up at 15 km/h or less gets its road within 120 m of the signal and
  does not stop; one at a platform goes at once. An automatic signal gets no man: a minute's
  stand by day, two by night, then on by himself.
- **section_signals_out.** The first signal's leave sets the roads at all the others ahead that are
  clear. A train already inside when they go out is by the same rule: on when nobody is ahead.
- **post_dark.** The queue goes by the answers; without the player, by who asked first. The first of
  it that the dispatcher has a road for goes. Its points are looked up as he would set them now, those that lie wrong are
  wound, and only then is the road set, by the interlocking as always. The turn is over when
  the tail is clear of the points, or the train stands at the platform. At most 14 signals: a big
  junction worked by one gang would stand for the day.

## What a driver is told: `signal_working.gd` `card(world, train_id)`

`{state, signal_id, title, text, kmh, metres, due}` or `{}`. States: `ahead` (stop before it, so far),
`waiting` (asked; answer by), `refused` (asked again at), `turn` (leave given, his turn or road
has not come: the reason), `road_set` (pass it now, so fast, so far), `caution` (so many metres more, then normal
speed). It reads the base's authority only, so it works for every kind that holds a signal. The
feed says the same in passing: what is ahead, and "Caution over ... Normal speed again".

## For the base to take over

1. `card()` above: from where to where, how fast, when free. The base says nothing when the caution ends.
2. An answer "given" that waits (`QUEUED`), and `queue()`/`allow()`: a kind decides whose turn it is. It rests on
   `authority.update()` leaving an answer it does not know alone.
3. The caution speed and its end as something a run can state (section_signals_out writes
   `control.caution` itself: 25 km/h over several signals), with the words of the answer to match.
4. `run.ask()` for nobody's train: a request whose train does not exist is thrown away in the same
   second, so the maintainer has to borrow a train's name.
5. **A hitch.** `authority._let_past()` asks the dispatcher (`_evaluate`) at the start of a step, where neither the native
   core nor the kept answers help it: 200 to 300 ms on the shipped day, every simulated second while a train has leave
   and no road yet. `signal_working.gd` `quickly()` brings the core to life for the question (14 ms in the middle, 24 at worst, on a busy PC); these four kinds go through
   it and never leave a request to the base while it is shut. In `authority.gd` `update()`, the last line should be
   `if r.answer == "given" and Working.quickly(w, func(): return _let_past(w, control, t, r.signal_id)): requests.erase(r)`.
6. `signal_held` (the example) and `signal_failed` are now nearly the same to the player: give the example `weight` 0
   on the shipped game, or leave it out of `kinds`.

## For the other PC (screens)

A dark signal has to look dark: `game/signal_asset.gd` `apply()` now takes -1 for "no light at all". In
`game/geographic_world.gd`, loop `for sid in signal_lamps`, the line `var aspect:=world.aspect(sid)` becomes

```gdscript
			var aspect: int=-1 if world.disruptions!=null and preload("res://disruptions/signal_working.gd").look(world,sid)=="dark" else world.aspect(sid)
```

(and the same in `game/world_view.gd` `update()`, where the variable is `a`). Without it the signal shows red, which
is right to drive by but not what the words say. The route feathers follow the aspect and are dark already.

The driver's card, in the cab, twice a second while `world.disruptions!=null`:

```gdscript
	var card: Dictionary=preload("res://disruptions/signal_working.gd").card(world,train.id)
	# {} = nothing to show; else card.title, card.text; card.kmh and card.metres for big figures
```

The answers at the desk go through the base's list (`authority.open()`): the maintainer's question
is in it like any other.

## With the brakes branch (next/gw-brakes, `game/cab_protection.gd`)

Read there, not run together. What a hand-driven train needs at a failed signal:

- `passing()` and `_red_ahead()` ask `RailWorld.is_red()`, which is about the road, not the lamp: false as soon as
  the leave has been used and the road is set. So a signal passed on leave is no red signal passed, and
  one passed without leave is, dark or not. That is right for all four kinds: leave both as they are.
- `_warn()` goes by the lamp (`aspect()`), which stays red with leave. At a failed signal without leave
  the warning is right (a dark one too: the signal before it was yellow). With leave it is not, least of all at
  each signal of a dead stretch. After `if ahead.is_empty() or shown == GREEN ... return` in `_warn()`:

```gdscript
	# He has leave to pass it, and the driver's card says how (docs/disruptions/signals.md).
	if w.disruptions != null and w.disruptions.passing.get(ahead.id, "") == t.id: return
```

  and a warning already up for that signal goes when the leave comes: in the first `if` there,
  `shown == RailWorld.Aspect.GREEN or (w.disruptions != null and w.disruptions.passing.get(ahead.id, "") == t.id)`.
- The caution speed needs no watching: above it the base cuts the engine's pull (`max_speed`). If it is
  to be watched all the same, `w.disruptions.caution.get(t.id)` has `speed` (m/s) and `until` (its odometer).
- `signal_out` shows a train past only within 120 m and at 15 km/h or less: the "too fast for a red signal" rule
  lets a train come up like that.
- Its own `refuses()`: while control has the train after a red signal passed, it asks for no leave (the base wants the
  emergency brake off); back behind the signal it stands there as any other and asks.

## Assumed, not looked up

- Leave to pass is there after 40 s at a starter, 80 s at a home (it is walked out), a minute by day and two by night at
  an automatic signal; 45 s for a dark signal, whose road the station can see is set.
- 15 km/h past one failed signal (as the base); 25 km/h over a stretch of them, by day and night alike.
- One train at a time over a stretch without signals, the leave given at its first signal (the real one would be
  handed over at the station before).
- With the post dead: one gang; 45 s to walk, 50 s for each set of points, 40 s to look over points that lie right.
- The maintainer's times; that he gets the signal for himself while trains keep to the rest of the station.

## Proof

25 December 2026, everything headless. Nobody has seen any of it on a screen.

**The shipped day, an hour each, with and without** (`tools/signal_failure_windows.gd`; the failure begins one minute in).
"Lost": minutes over all trains against the same hour without. "Longest stand": of a train that stood longer
than it does without (and its longest without). Every one of these ended, no train was left standing, no safety event.

| Hour, place | Kind | Lasted | Lost | Worst train | Longest stand |
|---|---|---|---|---|---|
| 05:00 Aroor to Ezhupunna, single line | signal_failed | 16.5 | 12.3 | 5.0 | 5.0 (0.1) |
| 05:00 Vayalar to Cherthala, single line | signal_out | 20.6 | 4.4 | 4.4 | 2.0 (1.2) |
| 05:00 Aroor to Ezhupunna, single line | section_signals_out | 19.4 | 15.4 | 7.2 | 4.8 (0.1) |
| 05:00 Kumbalam, single line | post_dark | 19.0 | 15.2 | 13.5 | 6.7 (1.1) |
| 08:00 Tiruvalla to Chengannur | signal_failed | 16.5 | 5.4 | 5.4 | 1.0 (0.1) |
| 08:00 Piravom Road to Vaikom Road | signal_out | 20.6 | 5.6 | 5.6 | 1.0 (0.1) |
| 08:00 Tiruvalla to Chengannur | section_signals_out | 19.4 | 5.6 | 5.6 | 1.0 (0.1) |
| 08:00 Chengannur | post_dark | 19.0 | 9.3 | 5.1 | 1.7 (0.1) |
| 17:00 Amaravila to Dhanuvachapuram, single line | signal_failed | 13.9 | 16.2 | 5.0 | 10.0 (9.0) |
| 17:00 Palliyadi to Eraniel, single line | signal_out | 13.3 | 6.2 | 6.2 | 1.3 (0.5) |
| 17:00 Thiruvananthapuram South to Balaramapuram, single line | section_signals_out | 17.3 | 14.4 | 17.2 | 15.4 (1.4) |
| 17:00 Parassala, single line | post_dark | 24.9 | 39.5 | 14.8 | 21.0 (9.0) |
| 21:00 Chalakudi to Divine Nagar, by night | signal_failed | 16.5 | 26.7 | 9.0 | 9.3 (5.7) |
| 21:00 Pudukad, by night | signal_out | 20.6 | 20.6 | 8.1 | 10.1 (5.9) |
| 21:00 Chalakudi to Divine Nagar, by night | section_signals_out | 19.4 | 54.2 | 16.9 | 14.0 (5.7) |
| 21:00 Chalakudi, by night | post_dark | 19.1 | 24.4 | 8.1 | 6.5 (5.7) |

Time until normal: the last time any train lost another minute because of it, from its end: 8 to 12 minutes at 08:00, 0 to
40 at 05:00, 20 to 44 at 17:00, 34 to 41 at 21:00. Late in it, it is
small change passed on, one to three minutes at a time (05:00), where trains cross on the single line or wait to be overtaken.
At 21:00 and 17:00 that is the length of the window, so it may have gone on after it: a longer window was not finished.

The 17:00 and 21:00 rows (but for signal_out at 17:00) were run before two later changes: a failure waits up to ten minutes for its
first train, and the maintainer looks 3 km back for his gap. And all sixteen were run before the road was asked for
through the native core: the 17:00 post_dark run made again up to 17:27 had the same roads for the same trains, one or two seconds apart.

**Two hours with one after the other**: 17:00 to 19:00, `--mode=bad`, these kinds only: four of them, every train
on its way, no safety event. 08:30 for 90 minutes, seed 5: the same. Both before
the last change.

**Saved and loaded in the middle, on the day**: `post_dark` at Parassala, 17:00 to 17:27, saved at 17:19 while a train had its turn and
another waited, against the same run unsaved, each in a process of its own: the same state after every minute, to the last bit.

**The check that said NO** (`tools/disruption_window.gd --twice`, 08:30, 90 minutes, `--mode=bad --seed=5`) is settled: these kinds
are saved whole; two things under `sim/` are not. The window again, each run in its own process, the state compared every minute:

- Unsaved twice: equal in all 90 minutes. Saved at 09:15: other from 09:16 on. Same notices, same lateness (625.1 minutes); but some
  trains entered up to a second earlier, and what followed from it moved with them (L207 was 18 m further at 09:37).
- First field: the dispatcher's log of 09:15, "L220 ... dwell until 09:17", one second earlier. L220 is no train of a
  disruption. `RailWorld._next_service_entry`, when the world next asks which services enter (once a second), is not in a
  save (`sim/skip_history.gd` does keep it). The loaded railway asks at once: 09:15:00.05 for 09:15:00.25.
- That one value carried over the save by hand: all 90 minutes equal again. And without any disruption the same window is other after a save too, so
  every player's save has this, not only one with disruptions.
- **The mend, ready but not made, as it is under `sim/`**: `docs/disruptions/save-service-entry.patch` (`git apply` it), with a test that
  fails without it. An optional field, written for a player's save and where things go wrong only: the states of a prepared day stay
  byte for byte. Tried from a copy outside the project: its 4 tests pass, and the 08:30 window through it is equal in all 90 minutes.

**Two runs in one process** differ as well, for another reason: single minutes (6 of 90), in the last digit of a distance
(379.120387998737 for ...736 m), and are equal again a minute later, and at the end. `ReceivingBerths._arrivals`
(`sim/receiving_berths.gd`) is static and outlives the railway, so a second one asks fewer distances, and
`RouteDistances` (one answer kept for all markers equal to six decimals, emptied at 96) has another history. With that table emptied before the
run: equal in every minute looked at (26). It is also what the brakes branch saw: 11:30 after 08:30 had 3 of 4 minutes of the day's proof, 4 of 4 with
the table emptied. In the game: a save loaded without a restart can differ in such a last digit, and so can any loaded save, whose store of distances
starts empty (seen once, one minute of the window without disruptions, with the value above carried over); no decision was seen to change by it. If it should go: keep the table on the railway (a field of `RailWorld`) and not on the script. For checks: one process for each run, or
empty the table in `Trial.day()`.

**Seen on the way, by reading only**: `DispatchEngine._vb_yield`, since when a train gives way to a Vande Bharat (240 s at most), is not
in a save either, so the 240 s can begin again after loading. It did not come up in these windows.

**Trying to lock it up**: 60 runs on the single line with six crossing trains and 20 on the double line, each with
up to four at once at different places and moments, 15 to 70 minutes long, two dead posts together among them, and a player
who now and then answers, half of the time with no: every train arrived, no safety event, in all 80. After the last change 30 new ones on the single line and 12 on the double line: the same.

**Tests**: 15 in `tests/test_disruption_signals.gd` (about 4 minutes on a busy PC): each kind on the double line, twice, through a
save in the middle, to the same last bit; three on the single line from two moments; two at once; one train at a time
on the stretch and past the post; points move only after they are wound; the player's answers set the order; the maintainer; the man
with the lamp; the driver's card, which changes nothing; native core and script agree, also on which road a
train would get. The base's 21 still pass.

**Cost** on the shipped day with 95 trains, on a busy PC: one to three milliseconds once a simulated second (the base's own
example: one), and some 15 to 30 in a second in which the road of a waiting train is asked for (every third at most, unless a train has its leave and waits for a road). Choosing a place takes 30 to 50 ms, once for each disruption, the same for the base's example: `Places.signals_ahead()`
looks along the way of four trains. Two would halve the hitch.

**The normal day**: nothing under `sim/` was touched and none of this is loaded until a disruption is chosen; the seal check
answers what it answers for the base. In the game's own drawing two lines changed (`signal_asset.gd`, `weather_reflections.gd`),
both only for a signal without a light, which nothing asks for yet.

## Not proved

- No whole hour of the day was run again after the last change (the road asked for through the native core): only 27 minutes of
  `post_dark`, the 15 tests and the last stress runs.
- The save's mend inside the game, and with the existing save tests: it was only tried from a copy beside the project.
- How long after 40 minutes the last small delays go on.
- A day with these and the other branches' kinds together.
- Nothing of the look or the reading on screen; the dark signal needs the hook above.
- Driving by hand past a failed signal was not driven, only the same rules with the computer driving; not with the brakes branch.
- Big junctions: `post_dark` leaves out posts with more than 14 signals. It was run on the day at five stations of two and
  three roads.
- A dark post does not dim the station or its level crossings.
- `signal_failed` with the player refusing the maintainer was tested on the small line only.
