# R129 - things go wrong, short drives, a brake that takes time (25 December 2026, local)

Everything in R128 (`docs/r128-release-notes.md`), with the changes below. The timetable is the same made day:
**saves from R128 load** (checked with one: S016 at 10:52).

## The brake and red signals (`docs/disruptions/brakes.md`) - this is in every journey
- **The brake takes time** on the train you drive: it builds up and comes off over seconds, slowly on a long express, quickly on
  a MEMU, almost at once on a Vande Bharat. From 100 km/h a 549 m LHB express needs 563 m instead of 453. The computer's trains brake as before.
- **A red signal:** the train no longer stops dead at it. If you do not brake in time the train does it for you, short of the signal.
- **How strict it is** is yours: Pause or Settings, Assists, *Train protection*. **Beginner** is the first setting: nothing to
  acknowledge. *Standard* wants each yellow and red signal acknowledged (K, or A on the controller); *Strict* helps you with nothing.

## Things that go wrong (`docs/disruptions/README.md`) - off until you choose it
- **Settings, Things that go wrong:** *None* (the first setting), *A few*, *A bad day*. Also in the pause menu, where it counts at once.
- **21 kinds:** signals, points, track, overhead line, engines, slow stretches, rain, animals, an alarm chain, a passenger taken ill.
- **A card in the cab** says what is wrong, what to do and what comes next. **Y** (A on the controller) answers or folds it. Nothing waits for a key.
- **The dispatcher's desk** has a page *Wrong now*, and the failures stand on its map.
- **The journey report** has *What went wrong*, and never counts that time against you.
- **A signal that has gone out is dark**, and the speed limit on the driver's strip is the lower one when your train may only run slowly.

## Short drives (`docs/disruptions/drives.md`)
- **Home, Short drives:** 69 drives of 20 to 45 minutes from the real day, each with something to do; 20 of them *When things go wrong*.
  The report comes at the end, with the next drive one press away.

## Also mended
- **Taking over a train that stands with its doors open** (every short drive starts so): the doors row said "Closed early: stop not
  counted" although nothing was closed early. It now says that the doors are open and how many people are still moving.

## Known
- **While you run at a caution speed the arrival time is too late:** it is worked out as if you kept to 15 km/h all the way to the station. It comes right afterwards.
- **Not drawn yet:** the broken gate, gatemen with flags, cattle and elephants, temporary speed boards. The card tells of them.
- **Not joined yet:** the horn does not move animals (they leave in time all the same).
- A game loaded while a speed restriction is in force shows the lowered speed on the permanent boards there.
- With things going wrong a train can wait 36 to 59 minutes for the single line south of Thiruvananthapuram.

## To playtest, in this order
1. **A normal journey with nothing chosen**, for the brakes: S016 from 10:47 (long express), then a MEMU and a Vande Bharat. Do you stop where you mean to?
2. **Run at a red signal once** in the same journey, handle left in power: the train warns, brakes and stops short of it by itself.
3. **Short drives, *Signal failure on the way to Kaniyapuram*** (L045): the card, the wait, the leave to pass, 15 km/h, the report.
4. *A few* in Settings, and a journey of your choice.
5. Short drives, *Engine fault on the way to Turavur* (L087).
6. *A bad day* at the dispatcher's desk from 08:00: the page *Wrong now* and the map.
7. *Standard* in Assists, and pass a red signal.
8. A power failure, once on an electric train (short drive *Power off in the overhead line on the way to Vaniyambalam*, L213) and once on a diesel.
9. Save in the middle of a trouble, and load.
10. Heavy rain at night with a failed signal: can you see that it is dark?
