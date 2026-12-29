# The planner of the whole-map day (branch `next/wm-planner`)

It turns the catalogue of trains (`tools/timetables/whole_map/catalogue.json`) into one planned day,
`art/timetables/kerala-whole-map.json`, all trains together, best class first.

## The day in plain words
What the trains of the day are, written from the third edition (`kerala-whole-map-3.json`) by `tools/timetables/whole_map/day_summary.py`. The numbers with a letter are
the ones the game shows.

<!-- day summary: begin -->
582 trains a day, 123,986 train-km.

| Class | Trains | Average journey on the map | Longest |
|---|---|---|---|
| Vande Bharat | 24 | 350 km | 698 km: Madurai Junction–Mangaluru Central Vande Bharat (V004) |
| Superfast | 152 | 287 km | 555 km: Tirunelveli Junction–Bilaspur Bilaspur Superfast Express (S023) |
| Mail and express | 150 | 309 km | 676 km: Guruvayur–Chennai Egmore Guruvayur Express (M006) |
| Stopping | 256 | 100 km | 481 km: Kozhikode–Nagercoil Junction Passenger (L195) |

**The longest journeys**, by class:

- V004 Madurai Junction–Mangaluru Central Vande Bharat: Madurai Junction 05:58 to Kozhikode 13:55, 698 km, 11 calls
- V014 Mangaluru Central–Madurai Junction Vande Bharat: Kozhikode 12:37 to Madurai Junction 20:41, 697 km, 11 calls
- V013 Tirunelveli Junction–Kannur Vande Bharat: Tirunelveli Junction 11:49 to Kozhikode 18:18, 553 km, 9 calls
- S023 Tirunelveli Junction–Bilaspur Bilaspur Superfast Express: Tirunelveli Junction 03:08 to Coimbatore Junction 11:00, 555 km, 14 calls
- S108 Bilaspur–Tirunelveli Junction Bilaspur Superfast Express: Coimbatore Junction 17:43 to Tirunelveli Junction 02:24, 552 km, 16 calls
- S062 Tirunelveli Junction–Gandhidham Gandhidham Humsafar Express: Tirunelveli Junction 10:03 to Kozhikode 17:23, 541 km, 12 calls
- S100 Gandhidham–Tirunelveli Junction Gandhidham Humsafar Express: Kozhikode 16:19 to Tirunelveli Junction 23:46, 541 km, 11 calls
- M006 Guruvayur–Chennai Egmore Guruvayur Express: Guruvayur 00:40 to Tamaraipadi 11:24, 676 km, 36 calls
- M115 Chennai Egmore–Guruvayur Guruvayur Express: Tamaraipadi 18:56 to Guruvayur 05:41, 672 km, 37 calls
- M105 Rameswaram–Thiruvananthapuram Central Amritha Express: Madurai East 17:27 to Thiruvananthapuram Central 03:16, 616 km, 27 calls
- L195 Kozhikode–Nagercoil Junction Passenger: Kozhikode 18:23 to Nagercoil Junction 04:22, 481 km, 67 calls
- L217 Nagercoil Junction–Kozhikode Passenger: Nagercoil Junction 19:36 to Kozhikode 06:09, 481 km, 66 calls
- L039 Tiruchendur–Coimbatore Junction Passenger: Palayankottai 06:36 to Coimbatore Junction 15:35, 465 km, 52 calls
- L086 Coimbatore Junction–Tiruchendur Passenger: Coimbatore Junction 09:18 to Palayankottai 17:54, 458 km, 52 calls

**The lines beside the main one.** A train counts for a line when it goes over at least half of it:

| Line | Vande Bharat | Superfast | Mail | Stopping | First and last stopping train |
|---|---|---|---|---|---|
| Dindigul | 8 | 30 | 42 | 10 | 06:45 and 02:18 |
| Kottayam | 8 | 34 | 49 | 33 | 03:51 and 00:16 |
| Pollachi | 0 | 2 | 14 | 4 | 10:43 and 15:31 |
| Palakkad | 8 | 70 | 52 | 23 | 03:25 and 22:10 |
| Nilambur | 0 | 0 | 4 | 11 | 03:10 and 20:45 |
| Podanur | 0 | 0 | 6 | 6 | 06:20 and 21:00 |

**Trains of the Dindigul line**, over at least half of it:

- Vande Bharat (8): Chennai Egmore–Nagercoil Junction Vande Bharat and back; Chennai Egmore–Tirunelveli Junction Vande Bharat and back; Coimbatore–Nagercoil Junction Vande Bharat and back; Madurai Junction–Mangaluru Central Vande Bharat and back.
- Superfast (30): Chennai Central–Nagercoil Junction Chennai Superfast Express and back; Chennai Egmore–Kanniyakumari Kanniyakumari Superfast Express and back; Chennai Egmore–Kollam Junction Ananthapuri Superfast Express and back; Chennai Egmore–Nagercoil Junction Chennai Superfast Express and back; Chennai Egmore–Tiruchendur Chendur Superfast Express and back; Chennai Egmore–Tirunelveli Junction Nellai Superfast Express and back; Chennai Egmore–Tuticorin Pearl City Superfast Express and back; Coimbatore–Nagercoil Junction Coimbatore Superfast Express and back; Hazrat Nizamuddin–Kanniyakumari Thirukkural Superfast Express and back; Howrah–Kanniyakumari Cape Howrah Superfast Express and back; Kanniyakumari–Rameswaram Rameswaram Superfast Express and back; Nagercoil Junction–Tambaram Antyodaya Superfast Express and back; Nagercoil Junction–Tambaram Tambaram Superfast Express and back; Purulia–Tirunelveli Junction Purulia Superfast Express and back; Thiruvananthapuram Central–Tiruchirappalli Tiruchirappalli Intercity Express and back.
- Mail and express (42): Banaras–Kanniyakumari Kashi Tamil Sangamam Express and back; Charlapalli–Nagercoil Junction Amrit Bharat Express and back; Chennai Egmore–Guruvayur Guruvayur Express and back; Coimbatore–Nagercoil Junction Coimbatore Express and back; Dadar–Tirunelveli Junction Chalukya Express and back; Erode–Sengottai Sengottai Express and back; Hyderabad–Kanniyakumari Hyderabad Express and back; Kacheguda–Nagercoil Junction Kacheguda Express and back; Kacheguda–Tuticorin Kacheguda Express and back; Kollam Junction–Madurai Junction Punalur Express and back; Mangaluru Junction–Tirunelveli Junction Mangaluru Express and back; Mettupalayam–Tuticorin Tuticorin Express and back; Mumbai CSMT–Nagercoil Junction Mumbai Express and back; Mysuru–Tuticorin Tuticorin Express and back; Nagercoil Junction–New Jalpaiguri Amrit Bharat Express and back; Nagercoil Junction–SMVT Bengaluru Nagercoil Express and back; Okha–Tuticorin Vivek Express and back; Palakkad Junction–Tiruchendur Tiruchendur Express and back; SMVD Katra–Tirunelveli Junction Navyug Express and back; Tambaram–Thiruvananthapuram Central Amrit Bharat Express and back.
- Stopping: L004 Nagercoil Junction 02:14 to Madurai Junction 06:15; L039 Palayankottai 06:36 to Coimbatore Junction 15:35; L061 Thiruvananthapuram Central 07:53 to Madurai Junction 13:26; L086 Coimbatore Junction 09:18 to Palayankottai 17:54; L108 Tamaraipadi 11:34 to Nagercoil Junction 17:00; L115 Nagercoil Junction 11:46 to Tamaraipadi 17:28; L138 Madurai Junction 13:56 to Thiruvananthapuram Central 19:43; L153 Tamaraipadi 15:06 to Pandiyapuram 18:38; L176 Pandiyapuram 16:37 to Tamaraipadi 20:16; L243 Madurai Junction 22:11 to Nagercoil Junction 02:19.

**Trains of the Pollachi line**, over at least half of it:

- Superfast (2): Chennai Central–Palakkad Junction Chennai Superfast Express and back.
- Mail and express (14): Coimbatore Junction–Madurai Junction Madurai Intercity Express and back; Mangaluru Central–Rameswaram Rameswaram Express and back; Mangaluru Junction–Tirunelveli Junction Mangaluru Express and back; Mettupalayam–Tuticorin Tuticorin Express and back; Nagercoil Junction–New Jalpaiguri Amrit Bharat Express and back; Palakkad Junction–Tiruchendur Tiruchendur Express and back; Rameswaram–Thiruvananthapuram Central Amritha Express and back.
- Stopping: L039 Palayankottai 06:36 to Coimbatore Junction 15:35; L086 Coimbatore Junction 09:18 to Palayankottai 17:54; L127 Coimbatore Junction 13:02 to Madurai Junction 16:58; L141 Madurai Junction 14:11 to Coimbatore Junction 18:16.

**First and last trains at the large stations**, from 3 in the morning. Expresses run all night on the main line, so the
stopping trains are given by themselves:

| Station | Trains that call | First train | Last train | First stopping train | Last stopping train |
|---|---|---|---|---|---|
| Alappuzha | 69 | 03:16 to Chennai Egmore | 02:55 to Guruvayur | 05:36 to Ernakulam Junction | 00:52 to Kollam Junction |
| Coimbatore Junction | 148 | 03:06 to Hatia | 02:52 to Chennai Central | 06:01 to Palakkad Junction | 22:10 to Kozhikode |
| Dindigul Junction | 132 | 03:11 to Mettupalayam | 02:51 to Nagercoil Junction | 04:52 to Madurai Junction | 21:26 to Tiruchirappalli |
| Ernakulam Junction | 162 | 03:05 to Thiruvananthapuram Central | 02:59 to Shoranur Junction | 03:47 to Kollam Junction | 02:59 to Shoranur Junction |
| Guruvayur | 12 | 03:50 to Thiruvananthapuram Central | 00:40 to Chennai Egmore | 06:25 to Ernakulam Junction | 20:55 to Thrissur |
| Kayamkulam Junction | 145 | 03:12 to Thiruvananthapuram North | 02:16 to Thiruvananthapuram North | 04:31 to Alappuzha | 01:46 to Kollam Junction |
| Kollam Junction | 191 | 03:12 to Charlapalli | 02:55 to Thiruvananthapuram North | 03:32 to Alappuzha | 01:19 to Nagercoil Junction |
| Kottayam | 132 | 03:12 to Thiruvananthapuram North | 02:26 to Thiruvananthapuram Central | 05:00 to Kollam Junction | 01:15 to Kozhikode |
| Kozhikode | 130 | 03:03 to Mangaluru Central | 01:39 to Mangaluru Junction | 04:36 to Thrissur | 22:57 to Shoranur Junction |
| Madurai Junction | 160 | 03:00 to Nagercoil Junction | 02:46 to Nagercoil Junction | 04:10 to Tirunelveli Junction | 22:11 to Nagercoil Junction |
| Nagercoil Junction | 97 | 03:01 to Kanniyakumari | 02:39 to Kanniyakumari | 03:58 to Tirunelveli Junction | 02:14 to Madurai Junction |
| Nagercoil Town | 50 | 04:04 to Bilaspur | 02:28 to Nagercoil Junction | 07:06 to Kollam Junction | 02:28 to Nagercoil Junction |
| Palakkad Junction | 161 | 03:02 to Patna | 02:54 to Murdeshwar | 04:17 to Coimbatore Junction | 23:21 to Kozhikode |
| Palani | 20 | 03:55 to Mettupalayam | 00:50 to Tirunelveli Junction | 12:06 to Coimbatore Junction | 16:10 to Coimbatore Junction |
| Podanur Junction | 56 | 04:04 to Mangaluru Central | 00:59 to Kollam Junction | 05:27 to Coimbatore Junction | 22:17 to Kozhikode |
| Pollachi Junction | 24 | 03:38 to Rameswaram | 00:03 to Tirunelveli Junction | 07:01 to Palakkad Junction | 20:48 to Coimbatore Junction |
| Shoranur Junction | 176 | 03:14 to Mangaluru Central | 02:52 to Mangaluru Central | 04:28 to Kozhikode | 00:16 to Kozhikode |
| Thiruvananthapuram Central | 133 | 03:03 to Nagercoil Junction | 02:36 to Hazrat Nizamuddin | 03:03 to Nagercoil Junction | 01:02 to Nagercoil Junction |
| Thiruvananthapuram North | 88 | 03:19 to Thiruvananthapuram Central | 02:48 to Nagercoil Junction | 04:26 to Kollam Junction | 02:48 to Nagercoil Junction |
| Thrissur | 220 | 03:04 to Kollam Junction | 02:48 to Nilambur Road | 03:49 to Kozhikode | 02:34 to Coimbatore Junction |
| Tirunelveli Junction | 130 | 03:08 to Bilaspur | 02:58 to Kanniyakumari | 03:34 to Madurai Junction | 01:01 to Nagercoil Junction |
| Vallathol Nagar | 31 | 03:21 to Coimbatore Junction | 23:26 to Shoranur Junction | 03:21 to Coimbatore Junction | 23:26 to Shoranur Junction |
| Vanchi Maniyachchi Junction | 48 | 03:04 to Tuticorin | 02:46 to Kollam Junction | 04:07 to Madurai Junction | 00:24 to Nagercoil Junction |
| Virudhunagar Junction | 102 | 03:01 to Charlapalli | 02:58 to Tirunelveli Junction | 04:54 to Tirunelveli Junction | 23:00 to Nagercoil Junction |
<!-- day summary: end -->

### What is not in it
15 of the 597 trains of the catalogue have no place (17 in the first edition; since the second, 56315 and 56116 run, at other times than their own). All trains marked as having to run are in. The other real ones, and what is in the way:

| Train | Own time | In the way |
|---|---|---|
| 16329 Nagercoil–Mangaluru Amrit Bharat | 13:46 | 13 trains along the coast; no place within three hours |
| 56101 Kollam–Nagercoil | 16:06 | the single line south of Trivandrum with 8 trains, the Mangaluru–Madurai Vande Bharat among them |
| 56304 Trivandrum–Kollam | 18:03 | 5 expresses in the evening peak; no place within three hours |
| 56309 Nagercoil–Trivandrum North | 18:18 | 8 trains on the single line; would fit 85 minutes later |
| 56317 Guruvayur–Ernakulam | 13:48 | 8 trains between Thrissur and Ernakulam; no place within three hours, none even without any one of them |
| 56318 Ernakulam–Guruvayur | 20:01 | 5 expresses towards Thrissur; fits only without one of two others |
| 56605 Shoranur–Thrissur | 22:21 | 16337 and 16344 at Shoranur; would fit 98 minutes earlier |
| 56608 Nilambur–Palakkad | 16:33 | 16325 on the single line from Nilambur; no place within three hours |
| 56706 Kanniyakumari–Kollam | 15:38 | 11 trains on the way to Kollam; no place within three hours |
| 66306 Kollam–Kanniyakumari | 11:49 | 16366 and 19578 on the single line south of Trivandrum |

Left out as spare: 11098, 16334, 19260, Z06B and Z32A.

## How to use it

    <godot> --headless --path . --script res://tools/author_whole_map_day.gd               the whole day, 2 to 4 minutes
    ... -- --check          plans again and says REPRODUCED when it is the committed file to the byte
    ... -- --keep           trains whose rows have not changed stay as last planned here; --redo=<key,key> names more to do again
    ... -- --fresh          exports the railway again in any case (it does so by itself when the map or a train changed)

It needs Node on the path besides Godot, and TRAIN_GAME_NATIVE_CORE=1. In `.local/work/whole_map` it leaves
`report.json` (trains without a place and why, trains moved further than their rows allow, overtakes by class and line),
`plan.json` (the plan as laid down) and `model.json` (the railway).

| file | what |
|---|---|
| `tools/export_plan_model.gd` | writes the built railway and the fleet for the planner: roads with lengths, faces and sides, links, signals, single lines, depots, portals. **A changed map needs nothing but a new run.** |
| `tools/timetables/whole_map/plan.mjs` | the order of work: lay down, make room, go over it again, write |
| `planner.mjs` | one train's best path between the others; what may not be at one place at one time |
| `runs.mjs`, `physics.mjs` | one run from stand to stand: its time, signals, single lines, junctions, roads. The timetable checks' own physics |
| `settings.mjs` | every margin, limit and price, by class. No station, line or train is named |
| `trains.mjs`, `pack.mjs`, `figures.mjs` | rows to trains; the plan to the game's file, with what the loader refuses; counts |
| `sides.mjs` | the last look: stands across the other main go to the own side where that is free |
| `test_plan.mjs`, `selftest.mjs` | tests (seconds): `node test_plan.mjs <model.json>`, `node selftest.mjs <model.json>` |
| `carried_out.py`, `run_events.mjs` | what a day run did other than booked: overtakes and crossings, by class and place |
| `stays.json`, `stays.mjs` | how long an ended rake keeps its platform, measured, and what makes the table |
| `stock.mjs` | rakes that must stand overnight where there is no depot |
| `fit.mjs` | how each row's given times compare with the time the train needs |

## Where the 62 minutes went
The old planner tests every pair of trains again after each change, tries up to 37 departures for every train with up
to 400 repairs each, and does it in GDScript. The new one asks once for each run at which moments it may start (from the
trains laid down along it) and then finds the best whole journey in one search. 600 trains take about half a minute; going over
them again and making room takes the rest.

## The rules a plan keeps
- **Never two trains** in one block, on one single line against each other, over one set of points, or at one road (two
  minutes between). The other way over single line: a train leaves a minute and more after the other is in.
- **Speed limits by the clock** count where the train is just then (`Runs.at()`), the lower one for a piece on which it is when
  the limit changes. Until 27 Dec the limit at the last stop held for the whole run: three trains were booked over the ghat after 18:00 by
  day minutes and lost up to 10 min there every day. The room a train is looked for in was laid out by night minutes too, whatever the hour.
- **Tracks that foul each other** without points between them exclude each other (`sim/track_fouling.gd`, the list the
  interlocking reads; it comes with the export). A train shuts such a place from when its way over it is set until its tail is off,
  and all the while it stands over it; half a minute is left between the two. Two roads that foul each other over the length of the trains
  are so one road at a time. The metres count, not the whole track: a short train may stand clear where a long one does not.
- Three minutes between trains one behind the other, eight before a Vande Bharat behind another class.
- **Stands** beyond the time a call needs: none at halts; at a small station with loops up to 3 to 5 min for no reason but
  the line ahead, up to 9 to 12.5 for being passed or met; at a major station up to 10 and 20. Major and small are worked out from
  the railway (`PhysicsBooking.majors`). A place is widened by at most a third when a train has no room otherwise.
- Standing in all: at most 7 % of the journey for a superfast, 13 % for a mail, 19 % for a stopping train; a train over it is
  planned again with standing dearer.
- **No slower train goes past a faster one that stands**, neither with a stand of its own nor running through. So no train is
  passed twice by the same one either. Trains passing one of their own class are left alone.
- **Recovery time** before major stations and before the end, 2 to 4 % of the way since the last, besides 4.5 to 6 % spread.
- A passed or met train's stand is a gain, so overtakes are looked for, not only suffered.
- A start where nothing else goes for a long time is a gain too, and after the first round movable trains are sent into the
  hours in which a line has nothing by day, and at half the weight into nights of over three hours on a line with 20 trains a day
  or more that way.
- **How far from its own time** (the middle of the journey): a published train 60 min at most, one after a pattern 90, an
  invented one freely. A train that fits only further off is left out and reported.
- **Every booked stop is on a road with a platform**, a stand for another train too: the game takes no other.
- **A train that must run** and finds no room gets it from the others: some are taken up, it is laid down, they are laid down
  again, and the new state is kept when it is better. A must train without a place counts far more than any other.
- A road across the running lines costs three minutes. Which roads those are is read from the track (`Railway.ownSide`): a loop
  between the mains that both lead into is on the side of both. An express is never booked to pass over the other main; where
  the train to be passed can only stand on the passer's own main, no pass is booked. A train too long for the platforms on its own side of a small station
  does not call there.
- **The first platform** is kept for the rake as the game brings it: `lead` of `sim/depot_starts.gd` less five minutes on the way
  (7 or 15 min), 3 min where no depot leads out that way. Measured in the run wm1: 4 to 9 min when platforms are short,
  mostly 13 to 15, 1.9 without a depot.
- **The rake may come sooner**: with other platforms free the game brings it up to 20 min before departure, and it stood there 13 min
  or more before in half of the starts from a usual depot, over 15 in one of ten (three whole days). A train that must have its own road, because it has few to choose from or comes
  off a single line, is booked clear of that. Any other train pays for standing on a road in the 20 min before a start from it; the
  dispatcher is to count on it (rule `start_road`, in trial).
- **After the end** of a journey the rake keeps its platform for the measured time and two minutes more, eight at least
  (`stays.json`, by station, way and kind of rake). Where nothing was measured: 8 min for a unit, 18 behind a locomotive.
- **One road to spare**: where rakes come out of a depot onto three or more roads one way, one of these is free at every
  moment, counted for every length of rake (a long one does not fit every road). Where there are fewer, one rake at a time
  stands before its journey or after it, at the whole station. By plan the few roads of such a station can still all be
  taken for some minutes, by trains that only call.
- **A road that is free when the train sets out for it.** On single line the dispatcher lets a train into the last section only
  while a road for it is free at the far end. A train that can use only one or two roads there (by the way in, the way
  out, its length and a platform) has its road held from the moment it enters that section: half an hour for the last one before Shoranur
  from the Nilambur line. A train with more roads to choose from has its own held only over a short last section, up to 7 min: held for all, it cost
  the plan trains that must run.
- **Roads others depend on**: at a large station a train with a choice pays for standing on a road that is the only one, or one of
  two, for the trains of another line. The trains of such a branch are laid down before all others.
- **Rakes overnight** at a station without a depot (`stock.mjs`): the day repeats, so a train that comes in after midnight came in
  last night too. Where more rakes would have to stand there at midnight than there is room for, a start that goes out
  just before its rake comes in waits for it.
- **A pass is worth its wait** while the waiting train stands under about 10 minutes: every minute of a stand costs, those beyond
  eight four times as much again.

## Measuring the platform stays
`tools/measure_platform_stays.gd` runs the last few calls of every train that ends on the map, all at their times, and notes
when each rake is off its platform (a whole day in about 20 min); `stays.mjs` makes the table from it. Do it again
when depots, yards or their rules change. Measured on the map with every loop, 344 trains: 3 to 4 min at nearly every station,
up to 10 at Kollam, 8 for units at Ernakulam Junction from the north, 12 at Guruvayur. Trains that start were left out, so stays
can be longer in a full day; that is what the two minutes and the least of eight are for.

## Times
The game's trains run to the speed of the line; a long journey takes them two thirds of the published time or less. A train keeps the
middle of its journey and the difference is shared between its ends. How far a start is from that is in the report.

## A whole day with the dispatcher
`tools/whole_map/day_run.gd` runs a pack; `carried_out.py <pack> <run> <model.json>` then says which booked overtakes and meetings were done
(it reads the run's `audit.json`, or `traffic.jsonl` where there is one).

As booked, nothing disturbed (27 Dec 2026): the 586 trains of 4f8f1d2e, on the map before every loop was laid, dispatcher 434836fb.
- All 586 finished, no lock-up. The longest single wait was 21.9 min, at Shoranur about 08:25.
- Delay at the end, half of the trains / nine of ten / the worst, in minutes: Vande Bharat -1.8 / 1.2 / 10.0, superfast -0.6 / 1.0 / 18.7,
  mail -0.6 / 3.2 / 22.0, stopping -1.2 / 2.8 / 31.0. 15 trains ended more than 10 min late, five of them stopping trains that
  start or end at Shoranur.
- 529 overtakes were booked: 484 done where booked, 32 elsewhere, 13 not at all. Of 224 meetings on single line 195, 24 and 5.

This day is not the final one: it says that a plan made this way can be run, not that the next one is. Not tried: late trains.
Tried only on paper so far: the later rules (a road held from the last single-line section, roads others depend on, tracks that foul
each other).

## The day on the map of ea7e77cf (27 Dec 2026)
- 580 of 597 trains, all that must run among them; 537 overtakes (525 by `day_quality.py`, which counts otherwise); 67.1 h of booked waits;
  112 trains at once at most, at 18:40. No stand over 15 min at a small station or over 20 at a large one, but for the two trains that turn
  round at Palakkad (24 min). No line flagged as empty by day.
- Written, accepted by the game and REPRODUCED. Instant checks: no error, two warnings: M088 leaves Palakkad 10 s too close behind M064, and
  platform 4 at Tamaraipadi is free 1 min 28 s before L170 needs it instead of 2 min. `day_quality.py`: 0 fail, 3 to look at: 8 stands of 5 to 9 min
  at small stations with no reason found, 5 stocks with more starts than ends somewhere, 4 stations with few calls or with calls one way only.
- In 11 of 369 starts another train is booked on the starter's road in the 20 min before.
- Tried with the dispatcher as booked (next section); not yet with late trains.
- 56313 was made a train that must run, at the lead's wish, and has its place. 56317 found none in any trial.
- The same rules give another day for every order of trials (`BOOK.seed`) and every small change of a price: of ten trials on this map 577 to 583
  trains, 511 to 561 overtakes and 63 to 69 h. This one was taken because it is the only one that keeps all the aims at once.

## The final day with the dispatcher (27 Dec 2026, a trial and not the acceptance)
Day 6622f779 as booked, dispatcher 1b2f8e5e (own_road and start_road on, the net over close tracks in), beside the first plan's trial (wm2n above;
another map and dispatcher, so the difference is not the timetable's alone).

| | final day | first plan |
|---|---|---|
| Finished | 580 of 580 | 586 of 586 |
| Safety events, lock-ups | none | none |
| Longest single wait | 18.4 min | 21.9 min |
| Waits over 15 min / over 10 min | 1 / 8 | 7 / 20 |
| Held at stations / at signals (`audit.json`) | 22.5 h, 8.1 h | 27.3 h, 10.3 h |
| Late at the end, nine of ten / worst: Vande Bharat | 0.4 / 2.3 min | 1.2 / 10.0 |
| superfast | 0.5 / 21.0 | 1.0 / 18.7 |
| mail | 0.4 / 15.5 | 3.2 / 22.0 |
| stopping | 1.6 / 9.0 | 2.8 / 31.0 |
| Trains over 10 min late at the end | 5 | 15 |
| Overtakes as booked / elsewhere / not done | 491 / 27 / 7 of 525 | 484 / 32 / 13 of 529 |
| Meetings on single line, the same | 247 / 8 / 1 of 256 | 195 / 24 / 5 of 224 |
| Starts over 4 min late | 10 of 369, 81 min in all | 29 of 376, 296 min |

Worse than the first plan: the latest superfast (S069, 21 min against 18.7).

What the late ones came from (`audit.json`; `undone.py` for the overtakes):
- **Aluva** (S069 8 min, and S052, S077, S150): a long southbound train standing in the middle loop kept the loop's points locked, since a train may stand
  12 m from them but they were let go only at 81 m. Not the plan's; `dispatch` mends it.
- **Shoranur, S046, 18.4 min:** L063's rake stood on 5 from 07:44 instead of its booked 8, which the yard seems not to reach that way (all four starts booked so
  ran from 5 or 2). The planner's model took it that the yard leads to every road; see "The second edition".
- **Kottayam, L027, 16 min:** M016 had time in hand, came 7 min early and took the road before L027's rake was there: at a station without a depot a rake is on
  its road only two minutes before it leaves. The plan had looked at booked times alone. **Palakkad, M044, 16 min:** S042 came early, found its own road
  taken and was given M044's.
- **Nagercoil, M078:** S057 came to the junction early, M078 lost 6 min there, then its crossing at Eraniel, and was 20 min late from there to Kollam.
- **Four expresses held 9 to 13 min at their last call but one** (M056, M072, M107) or at their last major station (M065) for an overtake nobody had booked. M056 would have been at
  Coimbatore before the train it waited for reached Podanur. For the dispatcher, after the acceptance.

## The second edition (27 Dec 2026)
`art/timetables/kerala-whole-map-2.json`, beside the first, which stays the committed day until the lead says otherwise. It is not a new plan: the first is planned
as before and then `tools/timetables/whole_map/edition2.json` is worked off (`amend.mjs`). That list is timetable work like the catalogue: it names trains. No rule does.
Every train it does not name is untouched, and the trains keep their numbers.

    <godot> --headless --path . --script res://tools/author_whole_map_day.gd -- --edition=2            writes it (8 min; with --keep in seconds, from the last plan)
    <godot> --headless --path . --script res://tools/author_whole_map_day.gd -- --edition=2 --check    says REPRODUCED

582 trains: 557 of the 580 to the byte as they were, 23 changed, 2 new.

| What | Change |
|---|---|
| S046 before Shoranur | not itself changed: L063 leaves at 08:18, not 08:02, from 5, so its rake comes only when S046 has gone. S046 cannot have road 1: the train from Nilambur can go nowhere else and keeps it for its whole last section |
| L027 at Kottayam | starts from 6, not 1; now passed by M016 at another place; at Kollam 07:56, not 07:49 |
| M044 at Palakkad | S042 is booked on 3, not 5, so that it does not need M044's |
| M078 at Nagercoil | S057 leaves Valliyur 2 min later (it stands at Nagercoil Town for another train anyway). Three minutes would hit other trains. It may not be enough |
| Guruvayur | L254 07:20 to Thrissur 07:46 and L255 20:55 to 21:23 (56315 and 56116) |
| Rakes that end without a way to the yard | 12 trains at Ernakulam and 3 at Shoranur go to a road with one. 18 stay (10 and 8): no other road is free then, or, for the four from Nilambur, none leads there |
| Starts from a road the yard does not reach (Shoranur) | L041, L046, L105, L171, L245 to 5 or 6. L212 stays on 8: it would hit two trains |
| S069, S052, S077, S150 at Aluva | nothing: mended in the interlocking |

What it costs: one overtake less (536), 0.1 h more of booked waits. And one new thing to look at: L254 needs a second set of coaches at Guruvayur overnight, and there is room for one.
The coaches of the evening trains pair well (L223 in at 20:41, L255 out at 20:55).

New checks: `plan.mjs` prints START AT RISK for a start at a station without a depot whose road an early train may take, and the instant checks warn of it for any
timetable (`start_road_wanted`, tools/tt_builder/check/quick.gd). The planner names two in the first edition, L027 and L140 (Shoranur 14:06; it left on time in the trial), and L140 in the
second; the instant checks count two and one as well.

For the next full plan: the model's `ends` (roads from and to which a rake can go) should be asked of the yard itself (`tools/export_plan_model.gd`), so that the lists of
roads in edition2.json are not needed.

### The second edition with the dispatcher (27 Dec 2026)
One whole day as booked on dispatcher e6b22079 (the same code as 187b2e45), from a clean copy. The first edition's day beside it ran on 1b2f8e5e, so the gain is that of the pack and
of the dispatcher's mends together; it was not measured apart.

| | first edition, 1b2f8e5e | second edition, e6b22079 |
|---|---|---|
| finished | 580 of 580 | 582 of 582, no safety event, no lock-up |
| longest wait | 18.4 min | 13.2 min (M056, Podanur) |
| waits over 15 / over 10 min | 1 / 8 | 0 / 7 |
| held at signals / at stations | 8.1 / 22.5 h | 7.0 / 22.2 h |
| late at the end, worst: V / S / M / L | 2.3 / 21.0 / 15.5 / 9.0 min | 2.3 / 8.0 / 15.5 / 9.0 min |
| over 10 min late at the end | 5 | 4 (M065, M072, M056, M107) |
| overtakes where booked / elsewhere / not | 491 / 27 / 7 of 525 | 501 / 19 / 4 of 524 |
| meetings where booked / elsewhere / not | 247 / 8 / 1 of 256 | 249 / 6 / 1 of 256 |
| starts over 4 min late | 10 of 369, 81 min in all | 11 of 371, 81 min in all |

- **Worked:** S046, L027 and L063 are on time; S069, S052 and S077, S150 pass at Aluva where booked. M078 is 15 min late at Eraniel, not 20, and 2 min at Kollam.
- **Did not work: Palakkad.** M044 still starts 17 min late. S042 was given road 4 again (07:13 to 07:25) although booked on 3. Not proved why: the first saved state is 07:30.
  What fits: road 5 was taken until 07:09 by M036, road 3 is on the other line's side behind the roads M014 and L035 came in on just then, and a road a start needs is only made dearer,
  never refused. The third edition moves M044 to 07:05, see below.
- **Guruvayur:** L034 leaves at 06:25 and L254 at 07:20, both within 1 min; L223, L255 and the evening and night expresses all had their booked roads. In the game no coaches stand
  there overnight: a rake is on the platform from 2 min before it leaves to about 1 min after it ends. "Room for one" is a point of realism, with no effect on the running.
- **Overtakes not made:** S073/M085 Tirunelveli 14:28, S069/L143 Karunagapalli 15:38, V021/M099 Shoranur 17:59, S105/M113 Vanchi Maniyachchi 18:39.
- **Not run yet:** the days with late trains.

## The third edition (27 Dec 2026)
`art/timetables/kerala-whole-map-3.json` (day 7ad693428c66), made with `--edition=3` from `edition3.json`: the list of the second edition and one line more. **One train differs from the
second edition: M044 leaves Palakkad for Tiruchendur at 07:05, not 07:13.** All 581 others are the same to the byte. The first two packs are untouched.

- **What it costs:** M044 now meets L030 at Kollengode, standing there 8 min (booked wait 7), and stands 7 min at Minatchipuram for S039 instead of 4; the wait at Vadakannikapuram goes.
  From Dindigul on its times are the old ones; it reaches the edge at Palayankottai at 13:39 as before. 536 overtakes as in the second (537 was a trial on the first edition), 67.3 h
  of booked waits instead of 67.2.
- **Can S042 still take its road? By the times of the second edition's day, no.** S042 passed Kanjikode at 07:05:18. The way in to road 3 or 4 uses the same points as M014's to road 2, and
  M014 came to a stand only at 07:06:16. M044's rake is on road 4 from 07:03 and leaves at 07:05. On road 3 S042 does not touch M044's way at all. If M014 or S042 is late, S042 comes later still.
- **Is anything in M044's way at 07:05? Nothing found.** Road 4 was empty from before 06:20 until S042 came at 07:13. From road 4 M044 goes straight onto its own single line to Palakkad Town and shares no track with
  M036 (road 5, away at 07:08), M014 (road 2) or L035 (in to road 1 at 07:10). The next train the other way on that line is L030, which it meets at Kollengode.
- **Checks:** accepted by the game, 582 services; `--edition=3 --check` says REPRODUCED; instant checks no error, the same 3 warnings; station survey the same 27 gaps; `day_quality.py` 0 fail, 4 to
  look at, as before; tests of the planner and of the checks pass.
- **Not run with the dispatcher:** the calm day of the acceptance is its trial. To look at there: M044 away from Palakkad at 07:05, and its meetings with L030 and S039.

## For the next plan
- **Loops across the other main without need** (list from `dispatch`, 27 Dec 2026, on the 582-train pack; nothing is changed in the third edition for it). Booked road > road of the train's own side,
  empty in the day2 recording from 5 min before the train until it left:
  L128 PUK 3>4, OLR 3>4 | L014, L119 TMP 4>5 | L074, L168 TRTR 4>3 | M033 TRTR 3>4 | L122 ERN 3>4 | M119 ERN 4>3, AFK 4>3 | L134 VAK 4>3 | L150 HAD 4>3 | L184 NCJ 6>5, TVCN 4>3 |
  L201 IPL 4>3 | L238 IPL 4>3, AFK 4>3 | L226 AFK 4>3 | M021, M036 CBE 5>4 | S042 CBE 6>4, PGT 3>4 | M028 MDU 5>4 | M059 OTP 4>3 | M081 KPY 4>3 | M114 KVU, PVU, TRVL 4>3, STKT 3>4 |
  M146 SDN 3>4 | M148, S052 CLT 3>4 | M151 PGT 5>3. Own road left under 5 min before: L013, M033, M043 ERN 3>4, M059 CBE 5>4, M145 ERN 4>3.
  To leave as they are: Shoranur 5 southbound (own loops too short), Palghat 4 and Podanur 4 (the own loop does not lead on), Madurai 3 and 4 southbound, Kayamkulam 3 and 4.
- **Cause.** The side was priced all along (`acrossRoad`, 3) and the exporter has it right. Of the 38 calls, by the third edition's plan:
  - 15: the own road was taken when the train was laid down; the train on it later went to another time, and nobody looked again. Solved anew at the same minute, most of them choose their own road by themselves.
  - 6: the own road was free, but at a train's **first** station the side was not priced (L014, L119, L184, M021, M036, S042 at Coimbatore).
  - 17: another train stands on the own road or comes within the margin in the plan (L168: 14 s later). In the day2 run it was gone. S042 at Palakkad is among them; it was put on 3 by the list of the second edition.
- **Mend** (`sides.mjs`, called by `plan.mjs` when all trains are laid down): each stand across the other main goes to a road on the train's own side where one is free now. Every departure and every other road stays.
  Not where the train would then stand longer than any may (the straighter way in brings it there sooner), nor onto a road a start needs soon after. The first station counts here too.
- **What it does.** The full plan with today's catalogue: 580 trains and 537 overtakes as before, 54 stands moved (406 across the other main before, 352 after), booked waits 67.9 h instead of 67.1:
  the trains come in sooner and leave as booked. Tried on the third edition: 59 stands, among them 20 of the 21 calls of the list whose own road is free; L184 at Nagercoil stays, 22658 starts from there soon after.
- **The 352 that stay:** 189 have another train in the way, 96 cannot make the times by the own road, 33 would take a road others have no choice but to use, 31 have no usable road on their side, 3 are held by the two limits above.
- **Tried and left:** pricing the first station while the day is laid down. 309 stands across and 64 h of waits, but 498 to 514 overtakes at three prices, and no train more.
- **On this branch `--check` no longer says REPRODUCED for the first three editions:** they were planned without the last look. They reproduce on `next/wm-planner`. `plan.mjs --from=<plan> --sides=1` does the look on a kept plan in seconds.
- Nothing of this has run with the dispatcher.
- **Also for the next plan:** the exporter's `ends` asked of the yard itself (see the second edition).
- **Empty trains across the ladder** (from `checks`, acceptance round 2). M063 is booked away from Ernakulam (road 4) at 13:23:42; the empty train for S081 (road 5, away 13:42) may come out of the yard from 13:22 and
  holds the south ladder. In the calm day2 run too M063 left only at 13:28. It then came to Aroor 3 min after M066 instead of 1.5 min before it and still caught up. In two days of round 2 it left 1 to 2 min later still, lost
  its place in the meetings with M066 and S062, was 16 min late from Cherthala, and L143 stood 20.3 min at Sasthankotta for it and V014.
  - Cause: the planner keeps the platform for an empty train, not its way there from the yard. Over the whole of day2 such waits come to 1.8 h at most, in 55 places (Kollam 26 min, Ernakulam 21, Tirunelveli 12); counted by
    the names in the reasons, so roughly.
  - Cheapest for this case: M063 leaves Ernakulam 3 min earlier, 13:20:42, before the empty may come. Tried in the planner: no other train changes, no overtake lost; but it stands 16.6 min at Aroor, over the 15 for a small
    station. S081 at 13:45, 13:46 or 13:47 has no place (M066, 12201 and others).
  - As a rule: the exporter gives the ways from yard to platform, and a departure or arrival over them in the minutes an empty train may be on them costs something. Not begun.

## The next timetable (branch `next/tt4-planner`, 27 and 28 Dec 2026)
### What counts as an overtake
- **The table in the game was wrong, and older than this day.** `tools/lib/traffic-encounters.mjs` works out the line from the chainage. North of about Angamaly the chainage of the coast line is below -20 km, which gave
  the number that means "cannot be compared", so everything between there and Kozhikode was left out. The recorded third edition has **555 overtakes and 4,830 meetings, not 397 and 3,307**. Mended in a0c70d97, with a test.
- **Three numbers.** 555: the game's count from the recorded positions. 549: the same day by the station recording; 547 events are the same in both. 520 of 524: how many of the *booked* overtakes took place, as `undone.py` counts them.
- **The plan foretells the game's count.** 536 planned against 555; for 526 of 582 trains the count is the same, for the others nearly always one apart.
  `node counts.mjs <report.json> [<day folder>]` gives both for each train; `plan.mjs` prints the trains with eight or more.
- **What reads the table** (`starts/traffic.json` and `service-traffic.json`): the numbers and the three sortings "traffic met", "overtakes", "overtaken" in the browser (`game/launch.gd`, `persistence/service_facts.gd`);
  the choice of short drives "Overtaking", "Let the express by" and "Crossings on single line" (`persistence/drive_finder.gd`). The benchmark's arrival does not use it.
  So with the mend the numbers go up north of Ernakulam, and drives are found there that were not before: the list must be made and proved again.
- The third edition as handed over still has the wrong numbers. The day's files hold a checksum of the tool, so the mend and new traffic files belong together.
- **L150's ten:** 72 min of booked waiting in 476 min, about 7 min for each; no stand over 11.4 min. A train needs some 6.5 hours on a busy line, or 40 min of waits in 3 hours, to be passed so often.

### What is new in the planner
- **Ways between platform and yard** are exported by the game's own rules (`yard` of each station: which yard road, how long a rake, by which track; by the headshunt and with a change of ends too). A journey starts and ends
  on a road its rake has a way from or to. In the third edition 14 ended on one without: Shoranur 1, 6 and 8, Kollam 6.
- **Not planned for: empties in the way of booked trains.** Tried on the third edition: by the plan's times 252 trains meet an empty's way, 46 waited for one in the calm run (107 min in the whole day), and only 18 of these
  were among the 252. When an empty goes is the dispatcher's choice at the moment. Told to `dispatch`.
- **Trains that overtake ten and trains that are overtaken ten times** (`many.mjs`, after the day is laid down): the trains nearest to it, not two of a sort the same way at the same hours; others about them are moved, within
  their rows and the limits for standing. A move that costs the day overtakes is taken back, and a train that does not get there leaves the day as it was.
  On the third edition: five overtake ten, three are overtaken ten times, 554 overtakes instead of 536, waits 69.8 h instead of 67.9.
- **Who goes first when the day is full** (`grades.mjs`): the real daily trains, four of every kind of rake (the goods engines count by engine), five stopping trains each way on every piece of line; then real trains of some days or a season,
  by `worth`; then fillers. They are laid down in that order too, each part from the fastest class to the slowest, and before the fillers come room is made for the real ones without a place, all in turn. The made-up Vande Bharats come
  with the first part: the user's choice of 28 Dec 2026. It saves ten of them and costs two to four weekly trains.
- **A limit for single line** (`crowd.mjs`): no piece in use for more than 60 % of the day, both ways together (the usual figure for lines with trains of many speeds). Beyond it the last by worth gives way, with its way back.
- **At most 135 at once**, standing rakes counted (`thin()`); and no more rakes overnight than a station without a yard has room for.
- **A train that is overtaken ten times stands no longer in all for it** than it did before the look for tens.
- **Engines alone** run as stopping trains with two stops. Their platform is kept from 16 minutes before the start, as `game` measured; they are no service to anyone and no overtake counts that is made on them.
- **Where there is room:** `node room.mjs --model= --catalogue= --plan= [--ways=NCJ-TEN-VPT-MDU,...]` lists the trains a day on each line, how full its fullest piece is, and how many more trains could be laid down there, by the hour.
- Made-up trains with seats alone keep within 60 min of their hours. No journey is ever shortened. `day_quality.py` fails a day with fewer than four of any kind (not the suburban EMU: too wide).

### The day (edition 4, order (b), seed 20261226)
`art/timetables/kerala-whole-map-4.json`; `author_whole_map_day.gd --edition=4`, `--check` for the repeat. **Plan only: nothing of it has run with the dispatcher.**

| | edition 3 | edition 4 |
|---|---|---|
| Trains (Vande Bharat / superfast / mail / stopping) | 582 | 733 (26 / 190 / 236 / 281) |
| Overtakes planned | 536 | 732 |
| Booked waits | 67.3 h | 112 h, a third at major stations |
| Longest stand, small / major station | 15 / 20 min | 15 / 20 min |
| Most at once, standing rakes counted | 112 | 133 |

- **What more trains cost** (planned, overtakes, waits, most at once): 440, 294, 35 h, 89; 511, 405, 47 h, 99; 578, 537, 67 h, 114; 658, 662, 98 h, 132; 721, 720, 111 h, 132; 733, 732, 112 h, 133. The limit of 135 at once and the junctions by
  day are what ends it, not the open line.
- **Seeds.** Six days were planned with this code, differing only in `seed` (7, 5, 1, 2, 3 and this one). 732 to 735 trains each; they differ in the trains at ten, in 56608 and 56611, and in stands without visible reason. This is the one with three trains
  that overtake ten, three that are overtaken ten times, both Nilambur trains and no failed check.
- **Overtake ten:** S058 12081 Kannur Jan Shatabdi, S074 12202 Garib Rath to Mumbai, V017 Vande Bharat Mangaluru - Madurai. **Overtaken ten times:** L031 Nagercoil - Coimbatore Passenger (14), L077 Kozhikode - Nagercoil
  Passenger (13), L177 66316 Kollam - Nilambur (11). The first three have no booked wait at all; the others stand 137, 145 and 85 min in 13.2, 12.8 and 8.5 hours, no single stand over 16.2 min.
- **56608 Nilambur - Palakkad** leaves at 17:09, 49 min after its published 16:20; **56611** leaves Shoranur at 17:28, 32 min before 18:00. In edition 3 only 56611 ran. They share the single line and at Shoranur the one road that
  is long enough. The made-up Vistadome back from Nilambur gave way (X-VISQLN), so its train out (X-VISNIL) has no way back in the plan.
- **56721 and 56722** have no way at Maniyachchi: no track joins the Tuticorin road with the line to Tirunelveli. A crossover is needed.
- **Light engines:** L001, L009, L017, L279 (WAG-12B), L005, L024 (WAG-9).
- **To watch in a trial:** the throats of Kollam (104 starts and ends a day, 9 in the hour from 10:43) and Thiruvananthapuram Central (97, 10 from 05:42); five rakes overnight at Palakkad Town for three roads, three at Guruvayur for
  one; Kottayam road 1 at 18:35 (66315 starts 5.6 min before a Vande Bharat may want the road); Nilambur from 17:00 to 19:00.

**Weekly and seasonal trains left out** (the last column is the nearest path that is free in this day; nothing of it is applied):

  | number | train | days | wanted | some that have its path | nearest free path |
  |---|---|---|---|---|---|
  | 12660 | Gurudev Superfast Express, Shalimar - Nagercoil | Fr | 12:09 | 16649 (daily), X-CLTNCJ (ours), 06082 (We), 07237 (Th) | no path at any hour |
  | 12511 | Raptisagar Express, Gorakhpur - Thiruvananthapuram North | Tu Sa Su | 08:05 | 20631 (Mo Tu Th Fr Sa Su), X-CBENCJ (ours), X-CLTNCJ (ours), 66609 (Mo We Th Fr Sa Su) | no path at any hour |
  | 15608 | Aronai Express, Silchar - Thiruvananthapuram Central | Su | 13:05 | 07237 (Th), Z33A (ours), 56317 (daily), 66624 (Mo Th Fr Sa Su) | no path at any hour |
  | 12217 | Kerala Sampark Kranti Express, Thiruvananthapuram North - Chandigarh | Mo Sa | 10:00 | V-MDUMAQ (ours), 16650 (daily), 10216 (Mo), Z34B (ours) | no path at any hour |
  | 12218 | Kerala Sampark Kranti Express, Chandigarh - Thiruvananthapuram North | Fr Su | 05:06 | K1 (ours), X-SRRQLN (ours), Z31A (ours), 66319 (daily) | no path at any hour |
  | 22660 | Rishikesh Superfast Express, Yog Nagari Rishikesh - Thiruvananthapuram North | We | 07:11 | 12081 (Mo Tu Th Fr Sa), X-CBENCJ (ours), 07313 (Mo), Z32A (ours) | no path at any hour |
  | 22659 | Rishikesh Superfast Express, Thiruvananthapuram North - Yog Nagari Rishikesh | Fr | 10:36 | 16346 (daily), 12202 (Th Su), 16650 (daily), X-NCJCBE (ours) | no path at any hour |
  | 20910 | Porbandar Superfast Express, Porbandar - Thiruvananthapuram North | Sa | 07:46 | X-CLTNCJ (ours), 16308 (daily), 17041 (We), Z32A (ours) | no path at any hour |
  | 12284 | Nizamuddin Duronto Express, Hazrat Nizamuddin - Ernakulam Junction | Mo | 11:00 | 22644 (Sa Su), 06083 (Tu), X-CLTCBE (ours), 56624 (daily) | -8:33 h, 02:28 to 05:05 |
  | 12223 | Lokmanya Tilak Duronto Express, Mumbai LTT - Ernakulam Junction | We Su | 15:27 | V-CBETVC (ours), 07331 (Tu), 16324 (daily), 16650 (daily) | -13:00 h, 02:28 to 05:05 |
  | 12643 | Swarna Jayanti Express, Thiruvananthapuram Central - Hazrat Nizamuddin | Tu | 15:38 | 20632 (Mo Tu Th Fr Sa Su), 12624 (daily), 06524 (Tu), 66316 (daily) | -14:54 h, 00:44 to 07:09 |
  | 22641 | Shalimar Express, Thiruvananthapuram Central - Shalimar | Fr Su | 18:10 | 16316 (daily), 16342 (daily), 12696 (daily), 16334 (Mo) | -17:25 h, 00:45 to 07:09 |
  | 22642 | Shalimar Express, Shalimar - Thiruvananthapuram Central | Tu Th | 12:25 | 22504 (daily), X-CLTNCJ (ours), 16311 (Fr), 07237 (Th) | no path at any hour |
  | 12484 | Amritsar Superfast Express, Amritsar - Thiruvananthapuram North | Tu | 06:50 | V-CANTEN (ours), 22639 (daily), X-SRRQLN (ours), 07313 (Mo) | no path at any hour |
  | 20932 | Indore Superfast Express, Indore - Thiruvananthapuram North | Th | 09:45 | 20631 (Mo Tu Th Fr Sa Su), X-CLTNCJ (ours), 16308 (daily), 22647 (Mo Fr) | no path at any hour |
  | 22634 | Nizamuddin Superfast Express, Hazrat Nizamuddin - Thiruvananthapuram Central | Su | 12:00 | X-CLTNCJ (ours), 16311 (Fr), 22504 (daily), 07237 (Th) | no path at any hour |
  | 12483 | Amritsar Superfast Express, Thiruvananthapuram North - Amritsar | We | 11:05 | 20923 (Th), 16382 (daily), X-NCJCBE (ours), 17422 (Th Sa) | no path at any hour |
  | 12521 | Raptisagar Express, Barauni - Ernakulam Junction | Th | 07:20 | 66609 (Mo We Th Fr Sa Su), 17041 (We), X-CBENCJ (ours), Z32A (ours) | -5:29 h, 01:52 to 05:11 |
  | 06084 | Sabarimala Special, Kollam Junction - Chennai Central | Tu | 20:18 | 18568 (Fr), 07240 (Tu), 22838 (Th), 56304 (daily) | -18:32 h, 01:46 to 07:18 |
  | 22645 | Ahilyanagari Superfast Express, Indore - Thiruvananthapuram North | We | 08:22 | 20631 (Mo Tu Th Fr Sa Su), X-CBENCJ (ours), X-CLTNCJ (ours), 66609 (Mo We Th Fr Sa Su) | no path at any hour |
  | 22646 | Ahilyanagari Superfast Express, Thiruvananthapuram North - Indore | Sa | 07:42 | 12512 (Tu We Su), X-NCJCBE (ours), V-TVCCBE (ours), 16650 (daily) | -6:55 h, 00:47 to 07:37 |
  | 16336 | Gandhidham Express, Nagercoil Junction - Gandhidham | Tu | 16:22 | 16313 (Mo), 12696 (daily), 15607 (Tu), 12431 (Tu Th Fr) | +5:42 h, 22:04 to 06:36 |
  | 16707 | Mangaluru Express, Mangaluru Junction - Tirunelveli Junction | Fr | 20:41 | S-CBENCJ (ours), 16528 (daily), S-CBERMM (ours), 07314 (Mo) | no path at any hour |
  | 16312 | Sri Ganganagar Express, Thiruvananthapuram North - Sri Ganganagar | Sa | 17:10 | 12624 (daily), 20632 (Mo Tu Th Fr Sa Su), 66316 (daily), 16366 (daily) | +3:55 h, 21:05 to 04:11 |
  | 01171 | Lokmanya Tilak Special, Mumbai LTT - Thiruvananthapuram North | Fr | 15:26 | 16301 (daily), V-CBETVC (ours), 12075 (daily), 07231 (Sa) | no path at any hour |
  | 01172 | Lokmanya Tilak Special, Thiruvananthapuram North - Mumbai LTT | Sa | 16:02 | 12624 (daily), 20632 (Mo Tu Th Fr Sa Su), 66316 (daily), 16366 (daily) | +5:05 h, 21:07 to 04:11 |
  | 19260 | Bhavnagar Express, Thiruvananthapuram North - Bhavnagar | Th | 16:17 | 12624 (daily), 20632 (Mo Tu Th Fr Sa Su), 66316 (daily), 16366 (daily) | +4:51 h, 21:08 to 04:11 |
  | 07113 | Sabarimala Special, Charlapalli - Kollam Junction | We | 14:21 | 12626 (daily), 07231 (Sa), 16605 (daily) | -11:21 h, 03:00 to 09:03 |
  | 06556 | Bengaluru Special, Thiruvananthapuram North - SMVT Bengaluru | Su | 14:56 | 12778 (Th), 16329 (Tu), 66316 (daily), 22633 (We) | +5:45 h, 20:41 to 04:33 |
  | 06547 | Bengaluru Special, SMVT Bengaluru - Thiruvananthapuram North | Th | 05:12 | 12257 (Mo We Fr), V-CANTEN (ours), 18567 (Fr), Z05A (ours) | no path at any hour |
  | 06018 | Bengaluru Special, Bengaluru Cantt - Nagercoil Junction | Tu | 03:09 | 16526 (daily), 12623 (daily), K1 (ours), Z31A (ours) | no path at any hour |
  | 16331 | Mumbai Express, Mumbai CSMT - Thiruvananthapuram Central | Mo | 00:10 | 22207 (Tu Fr), 12695 (daily), 06119 (Th), 12685 (daily) | no path at any hour |
  | 08539 | Srikakulam Special, Srikakulam Road - Kollam Junction | Mo | 13:37 | 12626 (daily), 16318 (Fr), 22113 (Th Su), 16605 (daily) | +9:24 h, 23:02 to 06:11 |
  | 22629 | Lokmanya Tilak Superfast Express, Mumbai LTT - Coimbatore Junction | Fr | 16:05 | 16324 (daily), 20924 (Tu), X-NCJCBE (ours), S-NCJKOV (ours) | -11:20 h, 04:46 to 07:14 |
  | 07233 | Sabarimala Special, Kakinada Town - Kollam Junction | Fr | 13:19 | 12626 (daily), 07231 (Sa), 16318 (Fr), 16605 (daily) | no path at any hour |
  | 07174 | Sabarimala Special, Kollam Junction - Hyderabad | Sa | 20:37 | 15607 (Tu), 18568 (Fr), 16319 (Fr Su), 06118 (Fr) | +1:35 h, 22:12 to 04:31 WITHIN 3 H |
  | 06555 | Bengaluru Special, SMVT Bengaluru - Thiruvananthapuram North | Sa | 06:38 | 17041 (We), X-CBENCJ (ours), 12081 (Mo Tu Th Fr Sa), 66327 (Mo Tu We Th Fr) | no path at any hour |
  | 06017 | Bengaluru Special, Nagercoil Junction - Bengaluru Cantt | Mo | 16:48 | 16316 (daily), 16342 (daily), 12696 (daily), 15607 (Tu) | +5:15 h, 22:03 to 06:55 |
  | 11098 | Poorna Express, Ernakulam Junction - Pune | Mo | 19:42 | 20632 (Mo Tu Th Fr Sa Su), 12082 (Mo We Th Fr Su), 22815 (Tu), 16337 (Tu Su) | -15:24 h, 04:18 to 07:16 |

- **In edition 3 and not in this one:** 12217, 12218, 12483, 12484, 12511, 12521, 12643, 12660, 15608, 16312, 16336, 16707, 20932, 22634, 22641, 22642, 66320, 66326, Z66B, Z66A, Z35B, Z50A, Z65A, Z65B, 07113. 66320 and 66326 run joined, as 66316 in the catalogue; Z65 and Z66 are no longer in it.
- **The first three editions** are reproduced at 4863a065 only.
- **Checks passed (28 Dec 2026):** accepted by the game here and on `next/tt4-join` (e0f9f718) with 733 services; `--check` says REPRODUCED; `check_day_pack` no error, two warnings (a start whose road is soon wanted); the survey has
  the same 27 gaps as edition 3; `day_quality.py` 0 fail, 9 look, 18 pass; `test_plan.mjs` and `test_checks.py` passed.
- **Not looked at by `check_day_pack`:** S066 and S140 (20683 and 20684). The catalogue has them only between Tirunelveli and the edge of the map, one station each, and that check leaves out trains with a single call: it counts 731.

### Editions 5 and 6 (28 Dec 2026): repairs after the two trial days

Edition 4 finished both trial days (`checks.md`, last section). **Edition 5** is the same 733 trains with repairs; **edition 6** is edition 5 with 16 of the 18 weekly and
seasonal trains put in, and is only prepared: the owner has not decided. Lists: `edition5.json`, `edition6.json`; packs `kerala-whole-map-5.json`, `-6.json`. Both begin with
edition 4 planned again (`"base": "4"`), so they are reproduced from the same seed. Neither has been run with the dispatcher.

**How many are there at once.** A run showed 140 where the plan had counted 133. Three things were missing: the rake is out of its yard 21 min before its start, a train from beyond the map is there
2 min before its time, and one that has ended is there for 23 min more, until its rake is in the yard. `counted()` in `mend.mjs` counts so. The three times were fitted on the calm and the
evening day (root mean square 1.9 and 2.0 trains; at single marks the run was up to 6 higher, at its peak about 3), so it is not yet tried on a day it was not fitted on. The old count in
`many` stays as it was, or edition 4 would not come out again.

**What was repaired.**

| | edition 4 | edition 5 |
|---|---|---|
| L146 at Madukkarai | booked away 22:49, 12697 comes the other way at 22:51:53, then three more | 12697 comes at 22:42:49; the next after L146 is 8 min behind |
| 12697 (real) from Coimbatore, published 22:20 | 22:40 | 22:29 |
| L178 (56101) from Kollam | 15:16 | 15:08 |
| L127 | 11:29 | 11:11 |
| M104 (06004), published 08:55 | 09:52 | 09:38 |
| L180 (66608) from Palakkad Town, published 15:13 | 15:22 | 15:07 |

12697 runs the way faster here than in life: 8 to 20 min late at Coimbatore, Palakkad and Thrissur, 26 min early at Ernakulam, 111 min early at the end.
For 16362, X-NCJTEN, Z23B, Z07A and Z52B another minute was found; 20636, 16730, Z22A, 66624, 17422, 56302, 06118 and 06122 found nothing better and stay as they are.
The other half of the late starts is the dispatcher's (`sim/depot_starts.gd` brings the rake 12 min before the start, its way took 8 to 15 min at Kollam).

**Fewer at once.** Made-up trains are moved, one at a time, by up to 150 min; nobody is left out. The first version did only that: 132 at once, but it took evening trains away from several
lines (Tirunelveli to Madurai 178 min without a stopping train became 339). So `fine()` is asked: between two stopping trains no gap that touches 06-10 or 16-20 may grow beyond
150 min (`BOOK.commuterGap`), or at all where it was longer, and none may go into 00:45-04:15. That gives **136, for 3 minutes at 18:30**, against 139-140. What is left at 18:30 are through trains
with no other path, and stopping trains whose move would open a gap of 2 to nearly 10 hours. A limit of 120 min gives 137, and moves of up to 240 min change nothing.

**V017** makes ten: all ten took place on the calm day. `trial_board` counts a pair only where both come from the same station before; V017 comes to Kayamkulam by Alappuzha, two of the ten by
Kottayam. The list in the pack names nine, for the tenth waits less than its threshold.

**Edition 6.** Each of the 18 gets the free time nearest its own at which nobody else is moved and nowhere more than 131 are there because of it. 12521 and 22641 have no free path at any hour.
Fifteen of the sixteen run more than 3 h from their real time, and most by night. That is what "where they fit" costs on a day as full as this.

**A fault of the tool, found by `--check`.** The first check of edition 5 said DIFFERENT. Edition 4 had come out again in full, but the repairs that followed it in the same process moved other trains than
when they start from the plan as written (which inner state does it was not looked for). Now the repairs always start from the written plan: without `--keep`, edition 4 is planned
and written to `plan4-again.json` first. A check also writes its own plan and passing times (`plan5-check.json`), where it used to write over those beside the pack.

Both editions come out again to the byte: edition 5 from the seed, with edition 4 planned again on the way (the same plan as before, to the byte), edition 6 from that plan.

### Edition 7 (28 Dec 2026): edition 5 with the orange Vande Bharat

The owner wants the orange train on the services to Kasaragod and Mangaluru: V001 (20634), V024 (20633), V023 (20632), V010 (20631). All four ran as `vb16`, so they are now `vb16o` and no
length changes. Each two are a pair of their own (V010 comes to Thiruvananthapuram at 14:26 and V023 leaves at 16:29; V024 comes at 22:09 and V001 leaves at 05:43), so a rake keeps its colour
all day; the other six `vb16` services stay blue. In the game every service has a rake of its own anyway.

`edition7.json` is edition 5 with a list `kinds`. `repaint()` in `pack.mjs` changes the name of the kind in the pack only: the four are planned as `vb16`, and the catalogue keeps that. So the plan
and the passing times are those of edition 5 to the byte, and the pack is too, but for the four names. That the two kinds run alike was measured on `next/tt4-join`: every value of the two
trains is the same but the name of the kind and the shown name.

**The pack needs a game that has `vb16o`** (`next/tt4-join` from 4b3e6577). On this branch alone the game refuses it, and so `author_whole_map_day.gd --edition=7` cannot write it here;
`--check --keep` works.

### Edition 8 (28 Dec 2026): edition 7 with L178's old start

`dispatch` ran edition 5 to 16:30: L178 (56101), started 8 min earlier for edition 5, stood 21.7 min at Paravur for V013 (limit 20). The earlier start had been a way round its long hold at Kollam, which the
rule `ends_anywhere` (2f254f1a) has now done away with. In the runs of edition 4 with that rule it left Kollam at 15:21, V013 passed it at Varkala as booked, and it waited 3.6 min at most. So
`edition8.json` puts its start back to 15:16, as a change after everything else (`last` in the list), and no other train moves: the pack differs from edition 7 in L178 alone, the passing times too.
**Without those rules L178 stands about 27 min at Kollam again:** this pack belongs with 2f254f1a or later. From reading `priority_dispatch.gd`, not traced: a Vande Bharat more than
15 min away (`VB_HOLD_AHEAD`) does not hold a stopping train; V013 came within that while L178 stood its booked 5 min at Paravur.

L111 stands 19.0 min at Paravur for V006, 1 min inside the limit. It stays: 2 min later already brings it too near V006 at Varkala, and no other start between 10:03 and 10:36 has a path.

**Can an ending train be shut out for ever?** `dispatch` found that a train bound to platforms none of which the game takes for a last call waits outside for good. The game's own question
(`terminal_road_compatible`, and the platform's length) was asked for all 451 last calls of this pack: 31 are bound to named platforms, and each has at least one it may use. 26 trains are *booked* on a road
it refuses; they are not left without one, and on both trial days of edition 4 they came to another and all their rakes were stored. It costs nothing in the running, but their end platform in the timetable is not the one they
use. For the next plan: `leading()` in `pack.mjs` and the choice of the last road should ask that question. The ways into the yard (`yard.end` of the model) leave out 15 trains at Shoranur whose rakes did get to the yard
on both days, so that list is too strict there.

**The run** (`dispatch`, 28 December, from its saved 14:00 state to 17:15, with the three rules, without the orange trains; edition 5 beside it): V013 passes L178 at Varkala at 16:01 as booked; L178's longest wait
2.0 min instead of 21.7, 2.0 min late from Kollam, 0.6 early at Thiruvananthapuram North. No events. 18 of 1,450 arrivals and starts change, 7 min earlier in sum; one train is more than 3 min later: L175, 4.6 min
at Perunguzhi. The longest wait in both runs is M103's, 18.2 min at Kollam for V017.
