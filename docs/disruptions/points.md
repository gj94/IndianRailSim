# Points and track that fail

Built 25 December 2026 on the base (docs/disruptions/base.md). Three kinds, all the dispatcher's sort of
trouble: which train goes to which road, which are held where. Code: `disruptions/kinds/points_stuck.gd`,
`track_occupied.gd`, `rail_fracture.gd`; what is lost and what still works: `disruptions/roads.gd`; changed
platforms: `disruptions/platforms.gd`. Tests: `tests/test_disruption_track.gd`.

## What happens

**Points failure** (`points_stuck`, 25 to 50 minutes). A set of points at a station will not move.
Trains run over them as they lie, at full speed; the other side is cut off. The desk reads which:
"Trains from Ezhupunna cannot get to road 1 and platform 3; platform 2 can still be reached. No way out to
Ezhupunna from road 1 and platform 3." The dispatcher takes trains to the roads that are left. After 4 to 8 minutes a
pointsman is there with the crank handle and says what is wrong. From then on, when a train cannot go on
otherwise, the desk is asked: "May the pointsman wind them over by hand?" (answered yes after 45 s when nobody
does). That takes 2.5 minutes, nothing runs over them meanwhile, and then trains run over them at 15 km/h until
they are mended. The player may have it done unasked: `Registry.kind("points_stuck").order(run)` gives {ok, reason}.

**Track shows occupied** (`track_occupied`, 18 to 40 minutes). A station road shows a train that is not there. Trains
go to other roads; one that has none is let onto it on a written authority at 15 km/h (the base's). After 4 to
9 minutes somebody has looked: the road is clear, and what the cause is.

**Cracked rail** (`rail_fracture`, about 40 to 75 minutes). The keyman reports what may be a crack on one line of a double
line. Nothing passes for 9 to 15 minutes; trains that way are kept at the station before, or run up to the signal before
it if they are out already; the other line works as usual. One time in five it was only a mark, and all is over. Otherwise the rail is
clamped, and those held go one after another at 20 km/h over that block. For the new rail the trackmen
need the line once more, 8 to 11 minutes: the desk is asked, when the queue is gone or after 25 minutes at most, and may say
no (asked again after 5 minutes). Then 12 minutes at 30 km/h, and it is over.

Changed platforms are told to the driver and to those who ride in the train ("comes in on platform 2 at Turavur today, not
platform 3, because a set of points has failed").

## Where

- Points and roads: only where every way through the station keeps a road, from each signal outside to each signal beyond,
  as long as the longest train, and with a platform where there was one (`Roads.every_way_stays`). If the points lie
  otherwise when their time comes, up to 30 minutes are waited for them to lie well; a road fails when it is clear of trains, within 40 minutes. Else nothing happens at all.
- A cracked rail: only on double line, and only where the station that has to hold the trains has no single line at it. On a
  single line, or behind a crossing station, a queue would shut the other way too.
- Among what lies ahead of a few trains drawn by the seed, most often the place most trains are booked over soon (by its square).

**No working both ways over the other line.** The plain double line here is signalled one way only (`allowed_dir`; no
signals for the other way), and the interlocking refuses it. So: held, and let through in batches.

## What the dispatcher had to be told

The base refused the road itself, but plans still counted on roads that stuck points cut off. Now, only on a railway with
disruptions:

- `sim/receiving_berths.gd` (every plan for a single line and an overtake asks it): roads a train cannot get to, or not out of again
  towards its next call, are left out; all are kept when that would leave none.
- `sim/dispatch_planner.gd`: no waiting for a booked platform that is cut off; roads kept free for crossings and the count of a station's
  roads leave out those out of use.
- `sim/way_out.gd`: the same, and what it remembers is dropped when it changes.
- `disruptions/control.gd` `refuses_train()`: no train onto a road it could not leave. `block()` takes points too.
- `disruptions/authority.gd`, two mends of the base. An authority for a road that shows occupied was given, but the dispatcher went on
  refusing the road, because every plan counts it as taken: the train stood until the failure was over. And a train that has waited
  three minutes asks although another way round looks open. A kind may ask without a train.

A train in the single line that can only be received on the cut-off road, facing one that waits to come out, is a
standstill for as long as the points are stuck; the pointsman is what ends it (`waits_for_points()`).

## Assumed, not looked up

The pointsman's times, 150 s to wind, clamp and padlock, 15 km/h over points worked by hand, with the signals
clearing for them as usual (on the real railway each train would get a written authority). 20 km/h over a clamped rail and 30
over a new one, over the whole signal block, not only the spot (about 800 m on the day's railway). Causes are general ones.

## For the other PC

Nothing beyond the base's hooks. If the desk shows running disruptions: for `points_stuck` in stage "worked by hand" a button "Wind over"
can call `Registry.kind("points_stuck").order(run)`.

## Proof (25 December 2026)

**Nothing chosen**: `tools/reseal-day.mjs --only=T010800,T028800,T068400` (03:00, 08:00 and 19:00, ten minutes each): the same
hashes as recorded. `--check` says "NOT sealed": the base's seven files under `sim/` and two more, `receiving_berths.gd` and
`way_out.gd`. One reseal covers both; no re-make.

**Lock-up tried**: the made-up single line with six crossing trains, every one of its eight sets of points and ten roads, each from three
moments (0:30, 8:20, 16:40), alone and with a second failure of these kinds started elsewhere: 108 runs, every train at its last call, no
safety event. Lateness of all six together: 71 minutes without, 312 at worst with two roads gone at once.

**Windows of the shipped day** (each with and without; lateness: minutes of all trains on the railway together, also what a
train is late by that has not arrived yet; from 08:05, 12:35, 18:05; the disruption 40 to 50 minutes of the 60 to 90):

| Kind | Place | Without | With | Longest wait it made | Normal after its end |
|---|---|---|---|---|---|
| points | Alappuzha 08:00, single line | 572 | 605 | K1, 14 min | 1 min |
| points | Turavur 08:00, single line, two of three roads cut off | 555 | 555 | none | at once |
| points | Shoranur Junction 12:30 | 996 | 1002 | none | at once |
| points | Eraniel 18:00, end of the single line | 1685 | 1699 (28 more at the worst) | L026, 18 min | at once |
| road shows occupied | Turavur 08:00, single line | 542 | 542 | none | at once |
| road shows occupied | Palakkad Junction 12:30 | 996 | 998 | none | at once |
| road shows occupied | Palliyadi 18:00, single line, one of two roads | 1685 | 1678 (17 more at the worst) | none | 2 min |
| road shows occupied | Cherthala 08:00, single line | 552 | 553 | none | at once |
| cracked rail | Aluva-Angamali 08:00 | 555 | 536 | M059, 18 min | at once |
| cracked rail | Kayamkulam Junction-Mavelikara 08:00 | 542 | 605 | L004, 25 min | at once |
| cracked rail | Kayamkulam Junction-Cheppad 18:00 | 1723 | 1760 | none | 26 min |
| cracked rail | Kollam-Paravur 18:00 | 1710 | 1749 | none | at once |

"Longest wait it made": only the twelve longest waits of each window were kept, so "none" means none among those, most of them 13 minutes
and more; the plain day has waits of 20 to 30 minutes of its own at booked stops.

Every train got on its way in every window; no safety event in any. (Aluva, Cheppad and Turavur with points were measured with lateness
counted on arrival only.) "Normal": no more trains standing five minutes than in the window without, and the lateness no longer growing. The day
is generous: with two of three roads gone at a crossing station the dispatcher mostly finds another order of trains. The trouble grows in the
evening south of Thiruvananthapuram.

Found on the day and mended: at Eraniel the points could not be wound over for ten minutes because the train waiting before them stood
within their clearance (102 minutes of lateness at the worst); and they were wound for a train that then had to wait for one
already on the single line (56 minutes). With both mended, 28.

## Not proved

- `mode=bad` with these kinds together on the day, and whole days: left to the joining agent.
- Saved in the middle on the shipped day: proved on the small line only (all three kinds, same state to the last bit).
- Nobody has seen or read any of it on a screen; the player's own train at failed points has not been tried.
- `pick()` takes 30 to 110 ms on the loaded PC when it comes in a step of the game, nearly all of it in the base's
  `Places.track_ahead` (`_towards`); once or twice an hour on a bad day.
