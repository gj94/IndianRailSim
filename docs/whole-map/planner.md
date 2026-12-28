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
