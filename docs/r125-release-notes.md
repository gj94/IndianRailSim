# R125 — a living railway; the stall when trains gather fixed; the long-haul day re-planned, 458 services (14 December 2026, local)

Everything in R124 (`docs/r124-release-notes.md`), with the changes below. Saves from R124 and earlier
were made on another day's timetable.

## A living railway
Seven kinds of life, each with its own off switch (`docs/progress.md`, 13 December):
- **Platforms** (`docs/platform-life.md`): the station master and a pointsman flag a train through or
  away (a green lamp at night); tea, snack and drinks sellers along a standing train; porters; people
  waving a train off; dogs, crows, pigeons, sleepers at night, turning fans, clocks on the railway's time.
- **Trains** (`docs/train-life.md`): people in the open doors of sleeper, general and second-sitting
  coaches, faces at windows, the guard's flag and lamp, crew in other trains' cabs, lit saloons at night,
  diesel exhaust.
- **Lineside** (`docs/line-life.md`): track gangs standing clear with a lookout's flag, the keyman,
  wavers, schoolchildren at school hours, people in fields and at water, cattle, goats, dogs, hens.
- **Sky and water** (`docs/sky-water-life.md`): egrets going up ahead of the train, drongos on the
  catenary, kites, terns, roost flights, flying foxes; boats with wakes, net casters; fireflies.
- **Roads** (`docs/road-life.md`): a queue behind a shut gate that grows with the minutes it is shut, a
  gateman with a flag at every crossing, walkers, cyclists, buses calling at stops.
- **Wind and light** (`docs/world-motion.md`): wind in palms, paddy and verge, the train's slipstream in
  lineside growth, washing and pennants, kitchen smoke, dawn mist, rooms lighting up a few at a time at dusk.
- **Sound** (`docs/life-sound.md`): vendors' calls, platform murmur, crossing bells and horns, fellow
  passengers; three new mixer rows. **Nobody has listened to these yet.**

Cost, all seven off against all on (1920x1080): driving V011 the frame median goes 9.46 to 9.70 ms;
at Ernakulam Junction with trains running 11.5 to 12.6 ms.

## Hitches
- **The stall when several trains gather** (230-300 ms, once a full second): the renderer's buffer of
  per-mesh shader values was full (4,096 meshes); it is eight times the size now. A stormy night arrival
  at Ernakulam Junction: worst frame 300 ms before, 88 ms after, none over 100 ms.
- **Station boards and the announcer** no longer walk every train's timetable every two seconds (13 and
  9.5 ms a time at Ernakulam).
- **A coach's route boards** are found on the worker thread (115-245 ms on the main thread before, for
  five LHB coach types).

## The day: Kerala Long Haul, re-planned
- **458 services** (222 locals, 150 mails, 70 superfasts, 16 Vande Bharats; `docs/long-haul-day.md`):
  loops are counted when a hold is planned, no hold is booked over 31 min, and a Vande Bharat more than
  15 min away is judged as any other train. Five locals of R124's day are left out.
- **As run:** all 458 finish with no events; the longest wait is 33 min (42 in R124), one wait over
  20 min (five in R124). With K1 ten minutes late: 38 min, four over 20.

## Benchmark
- The arrival is now the express M071 into Ernakulam Junction at 14:35, three trains standing there
  (R124's Vande Bharat is held outside on this day). Reports made before R125 rode another train and are
  not comparable.

## To playtest
1. **Listen first:** stand on a platform at Ernakulam Junction with a train in: vendors' calls, murmur,
   and the three new mixer rows. Keep, quieten or remove?
2. K1 from Ernakulam at 07:15: the flag at the first stations, sellers, the crossing about 4 minutes out
   with its queue and gateman, gangs and wavers, egrets and boats over the backwater.
3. The same at dusk and in heavy rain; a platform as an express draws in (people in the doors, the
   guard's flag).
4. A night storm arrival at a busy station (M130 into Ernakulam Junction from about 21:20): does it
   still stall?
5. Home, "Benchmark this PC".
