# What the simulation must learn for Chennai (agent `engine`, from 29 December 2026)

Branch `next/chn-engine`, cut from 68681b78. **Built: lines side by side (three, four or more tracks), and rakes that turn round into the next service.**
Both do nothing until a line file or a timetable uses them. Results in "Findings", what is still open in "Open".

## Line format

For whoever writes line files (`data/routes/kerala_coast/lines/<id>.json`). Everything of `docs/rest-of-map.md` stays as it is; this
is what is added. A file without the new fields builds exactly as before.

### Read this first: a line may be 380 km long at most

Every line has a slot of 400 km on the chainage axis: `LineFrames.slot(s) = floor((s + 20000) / 400000)` (`sim/line_frames.gd`, the same
in the native core, `frame_slot`). Position 380,000 m of a line falls into the next slot, which is another line. Tamaraipadi to Chennai Beach
is about 415 km, so **the chord line must be at least two line files** (cut at a junction station, for example Tiruchchirappalli or
Villupuram), each with its own slot, joined as any two lines are. The coast slot and a line's own start allow 20 km below zero.

### More than two tracks: a second pair is a line of its own, beside the first

A section keeps `tracks: 1` or `2`. Three or four tracks side by side are **two lines side by side**, each with its own axis, its own mapped
alignment, its own slot, its own sections and its own station roads:

**The two real cases:**

- **Four tracks, Tambaram - Beach** (suburban pair west, main pair east): the main pair is a double line, the suburban pair a second double line with
  `parallel`, on its left as the kilometres rise. Fixture `fpa` + `fpb`.
- **Three tracks, Chengalpattu - Tambaram** (shared by all trains, the third worked both ways): the pair is the double line, the third a line with
  `parallel` and `tracks: 1`, **joined to the stations at its two ends by `junctions`** (`single: true`), as any branch is. *(Changed on 29 December: an
  earlier draft had `pair_crossovers` with lane `"M"` and `towards`. That is taken out: trains used it only when booked, and it stood apart from
  the stations.)* The dispatcher then has two ways from station to station and chooses by itself, for every train. Fixture `fpa` + `fpc`.
  - One line file for each stretch between two stations that have points and loops (Chengalpattu, Singaperumal Koil, Guduvancheri, Tambaram), so that the
    third line can carry an Up train in one stretch while a Down train uses the next. In one stretch it works in one direction at a time, for as many
    trains as follow each other: the stretch is one single-line section to the interlocking (`single_line_sections`).
  - Automatic signals both ways (`block_m`). Its stops between the ends are halts (`through: true`, one road with lane `"M"`, `half_m`, `starters`), never
    a station with one road and controlled signals: two trains could meet there with no way past.
  - A halt on it is a station with its own code. A train that has to call at a halt of the pair takes the pair there.

**Lanes are not Up and Down.** D is the track of trains running up the chainage, U the other. On a line whose kilometres rise towards Chennai, lane D
carries the trains the railway calls Up. D lies on the left of the running direction (offset -5.3), so in the west of each pair, as in reality.

In words of the file:

- the main pair is one line; the suburban pair is a second line file with `parallel`;
- a third line worked both ways (Tambaram - Chengalpattu) is a parallel line with `tracks: 1` and junctions at both ends;
- six tracks are three lines.

Why not `tracks: 4`: everything that decides (the dispatcher, the forecast, the platform choice, and the native core's tables) knows two
running lines, D up the chainage and U down it, and takes roads 1 and 2 of a station for their mains. The list is in "Assumptions" below.
Two lines side by side keep every one of those true, and keep suburban and main-line trains apart by themselves, as the railway does; they meet
only where there is a crossover.

New fields of a line file:

| Field | Meaning |
|---|---|
| `parallel: {host: "<line id>"}` | this line lies beside that one (`""` = the coast). It needs no `junctions`, but may have them |
| `ends: {start: {...}, end: {...}}` | what stands at each end that has no junction: the same fields as `terminus` (`kind: "buffer"` with `buffer_m`, or `"portal"`; `depot`, `exits`, `stable_in_place`). `terminus` allowed one end only |
| `pair_crossovers: [...]` | crossovers between this line and another, on plain line (below) |
| section `block_m` | longest block of the section, metres (default 1000). For automatic signals close together |
| station operation `half_m` | half the length of a halt's road (`through: true`), default 500. **Halts nearer than 1 km to each other need it**: with 500 their tracks overlap. For a 12-car EMU 150 to 200 |
| station operation `starters: true` | automatic signals at the platform ends of a halt |
| station `beside: "<code>"` | this station is the other line's part of station `<code>`: one place to passengers, two to the dispatcher |

**Slots.** The whole map uses slots 0 to 21; take free ones above. Small numbers cost less (the table of ways has slots x slots places).

**Codes.** Station codes stay unique. The part of Tambaram on the suburban pair is a station of its own, `TBMS` for instance, with
`beside: "TBM"`, the real platform numbers in its roads' `platform_numbers`, and the name passengers see in `register_name`. A stop only the suburban
line has (Sanatorium) has its real code and no `beside`. No code may contain `_`.

**Roads** at each part are numbered from 1 for that part: road 1 is its Down main, road 2 its Up main, 3 and up are loops and bays.

`pair_crossovers`, one entry for each way a train can cross:

```json
{"id": "TBMX1", "from": {"line": "chord", "lane": "D", "s": 312400.0}, "to": {"lane": "D", "s": 118.0}, "kmh": 30}
```

Only between tracks worked one way (lanes D and U). `clearance` (default
195 m) is how far from the points a train standing on either track is clear.

`from` is where a train leaves its track, `to` where it comes onto the other, both as chainage in that line's own file (no `line`: this line). A train
runs from `from` to `to` in the lane's own direction. Both points must lie on plain line between two stations, outside the station's own points; crossovers inside
station limits are `links` (`cut` and `crossover`), as at D cabin. Stations' home signals and the signals before the points are placed by the builder.
A track that is crossed on the way needs nothing: the interlocking finds tracks that lie too close by itself (`sim/track_fouling.gd`).

Where the two pairs really mix (Chengalpattu, Beach), both kinds of platform may stand in **one** station instead: a `plan` station holds roads of
both, and the suburban line ends at it (`line_end`), as the Kottayam line does at Kayamkulam. Then every rule of that station sees all
trains together, and will hold an EMU for an express behind it. Prefer two parts where the platforms are really apart.

**What the builder does with a crossover.** It cuts both sections there and puts a home signal (controlled, never automatic) before each turnout. Where the
turnout is less than 700 m from the next points or the station's first ones, there is no signal between them and the route runs on over it: no train
may stop with its tail across a crossover. Both ends need 30 m or more between them along the line; at 21 m between tracks and 30 km/h about 150 m is usual.
It stops with an error when an end lies on no plain section of its line.

A train changes to the other pair only if its timetable calls there. The dispatcher does not send a train to the other pair by itself.

## Turnround: a rake goes out again as the next service

In a service pack, on the service that ends: `"forms": "<id>"`, optionally `"turn_minutes": 4` (default 5 for a unit, 15 where a locomotive runs round).
Both must have the same stock, the next must start at the station where the first ends, and the booked time between must be at least the turn.

- The rake stays at its platform, unloads (90 s), changes ends, and the next service takes its place there. No depot move, no second rake.
- It leaves from the platform the rake really came to. The dispatcher lets the first service end only on a road from which the next one can leave.
- A late rake makes the next service late. The next service never starts with another rake while its own is still coming.
- If the player drives the first service, or it went to a depot, the link ends and both do as they do today. **Not solved:** a player who
  drives in cannot carry on under the next number; that needs `game/`, which is the main PC's.
- Code `sim/turnround.gd`, tests `tests/test_turnround.gd`. `sim/reversal.gd` stays for a train that reverses inside one service.

## Findings

### Assumptions: "one Up, one Down"

Lines as of this branch. All of these stay true with lines side by side, because each pair has its own station codes and its own D and U.

| Who | Where | What it assumes |
|---|---|---|
| builder | `sim/layouts/kerala_coast.gd` 1296, 1342, 1535, 1544, 1566, 3078 | ladders, mains and sections are laid for the lanes D and U, or one track M; `tracks` is 1 or 2 |
| | the same, `_station`, `_register_crossovers`, `_lane_marks` | road 1 is the Down main, road 2 the Up main, 3 and up loops; a station's crossovers join these two |
| | the same, 3656 - 3664 | a booked train runs through on road 1 or 2 by its direction |
| block signals | `_section`, `_block_length` 2518 | automatic signals every `block_m` (1,000 m where nothing is said), each lane one way |
| aspects | `sim/rail_world.gd` 14, 423 | red, yellow, green: no double yellow. Trains brake for the red itself, so short blocks do not slow them |
| frames | `sim/line_frames.gd` `tracks_beyond` 595 | the number of tracks beyond a station is 1 or 2; the native core has the same |
| dispatcher, overtakes | `sim/priority_dispatch.gd` 180, 370, 525, 759, 782, 843 | trains of one direction are in one list; to pass takes a loop: three roads or more |
| dispatcher, choice of road | the same, 632, 867, 945, 962, 1041, 1076 - 1097, 1143 | own main = road 1 or 2 by direction, every other road is a loop or the other side |
| planner | `sim/dispatch_planner.gd` 612, 1323 | a road of the other lane keeps the trains of the other direction out |
| depots, ends | `sim/depot_starts.gd` 246, `sim/depot_workings.gd` 11 - 30 | a rake that ends leaves onwards by its own lane |
| forecast, solver | `sim/overtake_solver.gd` 186, `sim/dispatch_forecast_input.gd` 31 | only roads of the own lane, or M |
| berths | `sim/berth_clearance.gd` 99 | the own running line is the lowest road of its lane |
| native core | `tools/native/railcore/src/rail_track.cpp` `network_*`, arrival tables | up and down tables per station; reads crossovers as links between axes without a change |

What follows from it: **a train on one pair is not seen as an obstacle or a possible passing road by the dispatcher of the other pair.** Between the
pairs of Tambaram - Beach every move has to be booked. The third line south of Tambaram is different: it is joined to the stations, and
`sim/side_line.gd` lets the dispatcher use it (next section).

### Three tracks at real density (Tambaram - Chengalpattu)

`tools/three_track_trial.gd`: made-up straight track with the real distances of `docs/chennai/suburban.md` 1.1, eleven stopping places, points and loops at
Chengalpattu, Singaperumal Koil, Guduvancheri and Tambaram, signals 500 m apart (guess), EMUs calling everywhere, express trains without a call, each way, 2.5 hours.
"Alone" an express needs 21.7 min and an EMU 46.2 - 46.7. Middle value of the journeys, minutes (up / down):

| An hour each way | Tracks | Express | EMU | Trains on the third line |
|---|---|---:|---:|---:|
| 11 EMU + 3 express | two | 34.3 / 38.5 | 47.9 / 48.3 | |
| | three, only where the own line is shut | 34.3 / 35.0 | 46.7 / 46.2 | 5 of 68 |
| | **three, with the rule** | **29.0 / 34.5** | 46.9 / 46.2 | 13 of 68 |
| 12 EMU + 4 express | two | 37.2 / 39.5 | 47.6 / 48.1 | |
| | three, only where the own line is shut | 38.1 / 37.3 | 46.7 / 46.2 | 2 of 80 |
| | **three, with the rule** | **28.3 / 36.2** | 48.1 / 46.1 | 14 of 80 |

All trains arrived, no unsafe event, worst late start of an EMU 5.8 min. The real density at Potheri is 6 EMUs an hour at most (`suburban.md` 2.3), so this is twice
what is needed. The up trains gain most: the first train into a stretch sets its direction, and nothing shares it out fairly between the two ways.

The rule (`sim/side_line.gd`): a train goes by the third line where a slower train on ahead would cost it 90 s or more before the next station with points,
and only if the interlocking and the single-line rules let it in at once. It changes no route's safety, only the order in which the ways are asked for. It does
nothing on a railway without a third line. `rules["third_line"] = false` turns it off.
**Limit:** a timetable cannot book a train over the third line without a stop at one of its halts; the dispatcher decides.

Lock-up trial (`tools/parallel_lockup.gd`, random traffic, checked at every step): third line only, 16 runs, 192 trains, none stuck, never two trains
towards each other on it, trains following each other on it in all 16; all kinds mixed over four tracks and the third line, 16 runs, 384 trains, none stuck.

### Keeping the pairs apart

Before the last change an express was put on the suburban pair and back whenever its own next block was taken: 23 of 130 express trains in the mixed trial.
`side_line.gd` `strays` refuses that unless the next call lies on the other pair or no other way leads there: 0 of 130 now. Trains booked across do cross.

### Automatic signals, short headway

They exist (`_section` in the builder): one every `block_m`, 450 m works, finer is only a matter of the number in the file. `tools/headway_trial.gd`: 12-car EMUs (259 m), eleven stops in 19 km, 8 minutes' turn at the far end.

| Offered every | Out | Back | Between trains on the line |
|---:|---|---|---:|
| 180 s | on time (5 s at most) | up to 98 s late | 180 s |
| 120 s | up to 336 s late | up to 440 s late | 158 - 163 s |
| 90 s | up to 669 s late | up to 771 s late | 158 - 163 s |

**So one track carries a train every 2 min 40 s; Chennai needs 3 to 4 minutes.** Signals 450 m or 1,000 m apart make no difference here; what sets the
limit between was not found out (the first stop after the start already shows it). No unsafe event.

### Size

| | Track | Laying the railway | Saved state without trains | Ways table |
|---|---:|---:|---:|---:|
| whole map today | 2,875 km | 10.4 - 13.4 s | 1.20 MB | 9 ms |
| + 2 lines | + 266 km | 20.3 s | | |
| + 4 lines | + 533 km | 25 - 29.5 s | | |
| + 8 lines | + 1,066 km | 40 s | 2.22 MB | 49 ms (25 lines) |

- Most of the added laying time is the table of tracks that lie too close, measured afresh because the new railway has no stored one. The shipped maps have
  one (`data/routes/kerala_coast/fouling/`, read in 0.2 s). **Run `tools/build_track_fouling.gd` for the new railway.**
- Faster than linear grows only the table of ways between axes: with 20 crossovers between lines 101 ms, 40: 191, 80: 419, 160: 2,723 ms.
  Chennai needs some 10 to 30. No change needed.
- Memory: 161 MB of game data today, no problem with 8 more lines (+ 112 MB measured in the same way for the added part and the fouling table).
- **Positions.** Chennai lies about 408 km east and 367 km north of the origin. Edge lengths are right to 0.01 mm everywhere. A place read plainly
  (`graph.position`) has a grain of 2 cm there (0.5 cm near the origin, 5 cm beyond 524 km); read relative to a near point (`position_relative`, as the
  drawing does) it has none. Nothing in the simulation needs better than 2 cm. New drawing code must use the relative read.
- **A line of more than 380 km does not work** (see "Read this first").

### Saved states and limits

- `ServicePack.MAX_SERVICES` is 1,024 (`sim/service_pack.gd`, and `tools/tt_builder/core/document.gd`). 733 + 222 for the South line fits (955); with all 652 EMUs it does not.
- A saved state is 37.6 MB unpacked at 08:30 and 88.3 MB at 18:30; the most allowed is 160 MB (`persistence/save_store.gd`). Every train that has finished keeps
  about 190 KB, of which 163 KB is the list of passengers of its last stop, never read again. With 222 more trains a day the evening state comes to about 130 MB, with
  652 to about 210 MB, which cannot be saved. **Dropping that list when a train has finished cuts the evening state to about a quarter**; it changes the bytes of the
  recorded day's states, not the trains. Trains taken over by a turnround already drop it.
- The EMU in the stock list holds 18 passengers a car; a real one takes over 100. And the table of close tracks takes no body wider than 3.29 m (`track_fouling.gd` HALF); real Chennai EMUs are 3.66 m, 3.81 over everything (`suburban.md`), so it
  needs about 21 cm more on each side for them.

### Cost of more trains

`tools/suburban_load.gd`: three saved states of the recorded day (edition 8) go on in the whole railway, with EMUs added on made-up suburban lines (60 km, a station every 1.9 km, signals 450 m apart, turnround at both ends).
Steps of 1/30 s, so there are 33 ms for one at normal speed. 54 runs in all; other agents used the same computer, so one run differs from the next by up to
half; the middle values are given, and the slope over all runs.

| Added | 08:30 (123 trains) mean / p99 | 18:30 (134) | 20:10 (136) |
|---:|---:|---:|---:|
| 0 | 2.6 / 12.7 ms | 3.1 / 13.7 | 3.4 / 14.3 |
| 26 | 3.8 / 16.7 | 4.2 / 17.3 | 3.9 / 16.6 |
| 40 | 2.9 / 14.9 | 4.8 / 18.7 | 4.7 / 17.6 |
| 65 | 4.7 / 21.3 | 4.7 / 20.7 | 5.0 / 20.6 |

- **One more train costs 0.021 ms a step on average (+- 0.006), and 0.09 ms (+- 0.016) at the slowest hundredth.** 65 more: + 1.4 ms and + 5.9 ms.
- An EMU on a dense line costs no more than a train of today (0.02 ms each); with the suburban trains alone in the world 20 cost 0.38 ms, 80 cost 1.10 ms: 0.012 ms each. The rest is that each is compared with the others.
- Over 33 ms went 0 to 5 steps of 6,000. One of them is there without any EMU: 50 - 80 ms at 20:14 (74 ms of it `service_entry`, a train entering
  service). It is in the shipped day already and should be looked at by whoever works on smooth steps.
- What limits it: half the time is the dispatcher, a third moving the trains. In the slowest hundredth (18.5 ms, with 65 EMUs 23.5) the dispatcher has 14 - 18 ms; the
  part that grows is the search for overtakes (`Policy.scan`: 0.6 ms without, 7.1 ms with 65), since every train standing at a station is compared with every other: it grows with the square.
- Not measured: a drawn game. The trains near the player cost drawing time too, and Chennai's stations will have many. This computer's graphics card is too weak to tell.

**Trains at once by the hour** (most in any minute of the hour; EMUs from `suburban-trains.csv`, a Wednesday; without the new main-line trains Chennai itself brings and without MEMUs, 7 - 12 more):

| Hour | Today | + South line | + all EMUs |
|---:|---:|---:|---:|
| 8 | 127 | 154 | 195 |
| 9 | 131 | 158 | 199 |
| 10 | 133 | 158 | 195 |
| 13 | 124 | 137 | 166 |
| 18 | 134 | 159 | 199 |
| 20 | 137 | **160** | **200** |
| 21 | 129 | 149 | 190 |

The peaks do fall together: at 20 h the South line still has 23 in motion.

**Ideas compared** (20:10 with 65 EMUs, three runs each, middle values):

| Idea | Mean | p95 | p99 | Repeatable? | Judgement |
|---|---:|---:|---:|---|---|
| as it is (the dispatcher's round every second, spread over 8 steps) | 5.1 ms | 15.6 | 20.6 | yes | enough for the South line |
| round every 2 s | 3.4 | 11.5 | 19.1 | yes, but another day | a third cheaper; signals clear up to a second later, which short headways feel |
| round spread over 60 steps | 3.7 | 10.2 | 18.7 | yes, but another day | the round then takes two seconds, so it has the same drawback; smoothest |
| not asking about overtakes where only two roads are | 4.7 against 4.6 | 14.5 against 14.9 | 18.8 against 18.5 | yes, the same day | no gain in the phase it was meant for (6.5 against 6.6 ms): **taken out again** |
| fewer trains (26 instead of 65) | 3.9 | 12.0 | 16.6 | | the surest |
| simpler dispatching far from the player | not built | | | **no** | see "For the owner to decide" |

The first two change when a train is decided, so the recorded day would run differently and have to be recorded again. The interlocking is asked for every route in all of them.
Neither was tried with a whole day. If all EMUs come: make the search for overtakes cheaper in the native core (it compares every standing train with every other); that is a proposal, not built.

## Open

- The rule for the third line and the staying on the own pair are proved on made-up track, not on the real line, which `map` builds.
- The third line's direction is not shared out: an Up express takes a stretch if it asks first.
- A timetable cannot say "over the third line" without a stop there.
- A player who drives an EMU in cannot go on under the next number (needs `game/`).
- "This platform only for EMUs": today by a station part of its own and by `platforms` in the booking. There is no rule for a whole platform.
- No double yellow. EMUs brake for the red itself.
- 4 tests of `test_native_questions.gd` cannot run in this folder: the day's saved states are not in it ("no state").

## For the owner to decide

| Question | Recommendation | What it costs |
|---|---|---|
| How many EMUs | The **whole South line (222 a day, 26 at once)**: it costs 0.5 ms a step more on average, 2.4 ms in the slowest hundredth. All 652 also fit in the step (4.7 - 5.0 ms on average, 21 in the slowest hundredth, of 33), but decide after the South line has been seen drawn on the main PC | 160 trains at once instead of 137 |
| `MAX_SERVICES` 1,024 -> 2,048 | when West and North come | one number in two files; timetable and saves longer |
| Drop the passenger list of finished trains | yes, before the new day is recorded: without it all EMUs do not fit into a saved state | the bytes of saved states change, the trains do not; the day has to be sealed again |
| EMU's real width and capacity | yes, with the EMU's model | the table of close tracks has to be measured again; tracks nearer than about 3.9 m get locked against each other |
| Simpler dispatching far from the player | **no** | the day would depend on where the player stands: recorded states, saves and time skips would not agree |
| `sim/` changed | results are the same bit for bit (below), but the recorded day's seal covers these files | sealing again when merged |

## Proof that nothing else changed

`tools/railway_print.gd`, before (68681b78) and after: the whole railway and R101's railway are equal in every field; the state of 08:30 run on for 10 minutes (18,000 steps, 122 trains) has the same
hash at every minute.
