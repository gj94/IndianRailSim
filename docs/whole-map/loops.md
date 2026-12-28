# The passing loops the real railway has

The lines north of Ernakulam and by Kottayam were first laid from platform *counts*, so a
station's loop without a platform of its own was missing, and the others stood at template
distances. These stations are now laid from their mapped tracks (OpenStreetMap, extract of
1 October 2026, (c) OpenStreetMap contributors, ODbL).

- Generators: `tools/maps/station_spacing.py`, `running_lines.py` (below), and `tools/maps/station_loops.py` (its `LAYOUT` says which mapped track is which road
  and why; every distance is read from the map). It writes
  `data/routes/kerala_coast/station_overrides/<code>.json`. Nothing is edited by hand.
- Switch: `Kerala.mapped_loops`, on by default, off with `todays_railway()`,
  `TRAIN_GAME_MAPPED_LOOPS=0` leaves the loops out.
- Tests: `tests/test_mapped_loops.gd` reads the same files, so a new file is tested by itself.

## What each station had and has

Metres from the line's axis, + is the right hand of a southbound train. "Points" are the
loop's two turnouts, metres from the station point, - is north.

| Station | Before | Now | Points of the loops | Doubt |
|---|---|---|---|---|
| ERN | -5.3, +0.0 (halt) | 4 Down loop -10.4 (platform), 1 Down main -5.1, 2 Up main -0.2, 3 Up loop +4.7 (platform) | 3: -748 and 312; 4: -759 and 162 |  |
| IPL | -5.3, +0.0 (halt) | 4 Down loop -9.8 (platform), 1 Down main -5.1, 2 Up main +1.1, 3 Up loop +6.1 (platform) | 3: -214 and 686; 4: -302 and 581 |  |
| KLMR | -5.3, +0.0 | 3 Down loop -11.5 (platform), 1 Down main -6.1, 2 Up main -0.3 (platform) | 3: -405 and 491 | No platform is mapped. A yard road is mapped 5 m west of the Up main, where the game keeps the Up platform. |
| AFK | -5.3, +0.0, +12.5 | 4 Down loop -5.3 (platform), 1 Down main +0.1, 2 Up main +5.4 (platform), 3 Up loop +15.9 (platform) | 3: -573 and 456; 4: -518 and 387 |  |
| IJK | -5.3, +0.0 | 1 Down main +0.0 (platform), 2 Up main +5.6, 3 Up loop +10.3 (platform) | 3: -247 and 685 |  |
| PUK | -5.3, +0.0 | 4 Down loop -5.1 (platform), 1 Down main -0.4, 2 Up main +4.7, 3 Up loop +9.4 (platform) | 3: -435 and 434; 4: -488 and 434 |  |
| OLR | -5.3, +0.0 | 4 Down loop -4.7 (platform), 1 Down main +0.7, 2 Up main +5.4, 3 Up loop +10.1 (platform) | 3: -374 and 282; 4: -375 and 519 | The Up loop is mapped 240 m shorter than the Down one. |
| WKI | -5.3, +0.0 | 4 Down loop -8.4 (platform), 1 Down main -3.6, 2 Up main +1.7, 3 Up loop +6.7 (platform) | 3: -313 and 583; 4: -382 and 605 |  |
| CKI | -5.3, +0.0, +12.5 | 1 Down main +0.0 (platform), 3 Down loop +5.5, 2 Up main +10.8 (platform), 4 Up loop +20.7 (platform) | 3: -454 and 586; 4: -264 and 704 |  |
| AWY | -5.3, +0.0, +12.5 | 1 Down main +0.1 (platform), 3 Down loop +4.8 (platform), 2 Up main +18.6 (platform), 4 Up loop +23.9, 5 Up loop +28.6 | 3: -547 and 456; 4: -357 and 522; 5: -357 and 522 |  |
| KRKD | -5.3, +0.0 | 4 Down loop -10.2 (platform), 1 Down main -5.3, 2 Up main +0.0, 3 Up loop +5.2 (platform) | 3: -345 and 572; 4: -345 and 574 |  |
| PTB | -5.3, +0.0 | 1 Down main -11.4 (platform), 3 Down loop -6.1, 2 Up main -0.8 (platform) | 3: -714 and 234 |  |
| PUM | -5.3, +0.0 | 4 Down loop -10.7 (platform), 1 Down main -5.5, 2 Up main -0.1, 3 Up loop +5.3 (platform) | 3: -358 and 571; 4: -358 and 571 |  |
| KTU | -5.3, +0.0 | 4 Down loop -11.2 (platform), 1 Down main -4.3, 2 Up main +1.6, 3 Up loop +7.2 (platform) | 3: -526 and 626; 4: -509 and 642 |  |
| TUA | -5.3, +0.0 | 4 Down loop -15.3, 1 Down main -5.1 (platform), 2 Up main -0.0, 3 Up loop +6.0 (platform) | 3: -494 and 418; 4: -494 and 463 | which Down track has the platform (10 m lie between them); kept at the main, as before |
| TIR | -5.3, +0.0, +12.5 | 1 Down main -18.0 (platform), 3 Down loop -5.1 (platform), 2 Up main -0.0 (platform) | 3: -246 and 780 | no platform is mapped; the island stands where the Down main and the loop lie 13 m apart |
| TA | -5.3, +0.0, +12.5 | 1 Down main -18.4 (platform), 3 Down loop -4.8 (platform), 2 Up main +0.4 (platform) | 3: -402 and 752 | no platform is mapped; the island stands where the Down main and the loop lie 13 m apart |
| PGI | -5.3, +0.0 | 4 Down loop -11.2 (platform), 1 Down main -4.9, 2 Up main +0.0 (platform) | 4: -270 and 696 |  |
| KN | -5.3, +0.0 | 1 Down main -11.8 (platform), 3 Down loop -5.6, 2 Up main +0.5 (platform) | 3: -665 and 291 |  |
| FK | -5.3, +0.0 | 4 Down loop -5.4 (platform), 1 Down main -0.4, 2 Up main +4.4, 3 Up loop +10.3 (platform) | 3: -307 and 610; 4: -255 and 673 |  |
| KUL | -5.3, +0.0 (halt) | 1 Down main -0.4 (platform), 2 Up main +9.5 (platform), 3 Up loop +14.2 | 3: -273 and 723 | one platform is mapped, between the mains; the Down face is kept outside, as before |
| TRTR | -5.3, +0.0 | 4 Down loop -11.2 (platform), 1 Down main -5.3, 2 Up main -0.0, 3 Up loop +6.0 (platform) | 3: -813 and 177; 4: -822 and 329 |  |
| MNTT | -5.3, +0.0 | 4 Down loop -5.3 (platform), 1 Down main +0.3, 2 Up main +5.6, 3 Up loop +10.6 (platform) | 3: -331 and 579; 4: -387 and 518 |  |
| PVRD | -5.3, +0.0, +12.5 | 4 Down loop -1.2 (platform), 1 Down main +3.9 (platform), 2 Up main +15.6 (platform), 3 Up loop +20.4 | 3: -390 and 465; 4: -409 and 490 |  |
| VARD | -5.3, +0.0, +12.5 | 4 Down loop -5.0 (platform), 1 Down main -0.0 (platform), 2 Up main +13.9 (platform), 3 Up loop +19.0 | 3: -300 and 607; 4: -248 and 649 |  |
| KRPP | -5.3, +0.0 | 4 Down loop -12.2 (platform), 1 Down main -7.1, 2 Up main -0.2, 3 Up loop +4.7 (platform) | 3: -449 and 463; 4: -427 and 448 |  |
| ETM | -5.3, +0.0, +12.5 | 4 Down loop -25.9 (platform), 1 Down main -20.3 (platform), 2 Up main -4.4 (platform), 3 Up loop +0.3 | 3: -502 and 683; 4: -480 and 603 |  |
| CGV | -5.3, +0.0, +12.5 | 1 Down main -9.1 (platform), 2 Up main -0.1 (platform), 3 Up loop +5.1 (platform) | 3: -533 and 306 | no platform is mapped; the island stands where the mains part to 10 m, the third face outside the loop |
| CGY | -5.3, +0.0, +12.5 | 4 Down loop -20.6, 1 Down main -14.2 (platform), 2 Up main -0.1 (platform), 3 Up loop +4.7 (platform) | 3: -399 and 506; 4: -485 and 560 |  |
| TRVL | -17.8, -5.3, +0.0, +12.5 | 4 Down loop -5.7 (platform), 1 Down main -0.2 (platform), 2 Up main +12.1 (platform), 3 Up loop +17.4 (platform) | 3: -587 and 460; 4: -501 and 444 |  |
| CNGR | -5.3, +0.0, +12.5 | 1 Down main -0.2 (platform), 3 Down loop +4.5 (platform), 2 Up main +18.5 (platform), 4 Up loop +24.6 | 3: -542 and 486; 4: -451 and 416 |  |
| MVLK | -5.3, +0.0, +12.5 | 4 Down loop -8.6, 1 Down main -0.3 (platform), 2 Up main +13.6 (platform), 3 Up loop +18.3 (platform) | 3: -567 and 371; 4: -428 and 460 |  |
| AAY | -15.5, +0.0 (halt) | 3 Down loop -20.0 (platform), 1 Down main -15.3 (platform), 2 Up main -0.1 (platform) | 3: -449 and 449 |  |

## How it is laid

- **Turnouts** are 1 in 12 on a 441 m curve, 35 km/h into a loop; crossovers 30 km/h, as before.
  A train is clear of the points where the two tracks are 4.265 m apart.
- **The second main** stands at its mapped distance inside the station only. The axis, the
  kilometres and the line between stations are as they were; the change of distance is taken
  up in the first kilometre outside. No line has a new speed limit. A few running times change
  by a second or two, because blocks begin elsewhere.
- **A middle loop** (`road_ends_L`/`_R` with `other_link`) is entered from both mains, each by its
  own turnout, without a crossover: Pattambi, Tirur, Tanur, Kadalundi, and the north ends of
  Aluva and Chengannur.
- **A main that swings aside** (`fan_lateral`, `ease`) follows the map where it runs beside an
  island in the station and back towards the other main at the points.
- **Platforms** stand where the map draws them. Where it draws none, they stand where the
  tracks leave room: outside the loops where the mains are a track's width apart, on the
  island where they are 10 m apart. They are 600 m long, or as long as the loop allows.
- **Faceless roads**: a loop with no platform is only a place to stand. A stopping train goes
  to a road with a face; a through train may use its own main although no face is there
  (dispatcher rule `short_main`, `Berth.passes`).

## Tracks that lay too close or crossed

Found with `tools/check_track_spacing.gd` (next/wm-game). All of these are in today's game too:
**for the main PC**, they come right only with this switch on.

- **Leads of the middle loops** (Aluva, Kadalundi, Pattambi, Tirur, Tanur, Chengannur; the code
  KN is Kadalundi). The loop's points lead to both mains, and were free again 12 m out, where a
  train on the other lead would still be touched. They are now held until the leads are 4.2 m
  apart (`_apart_from`). A train standing on the loop keeps its whole length: `standing` on the
  switch says how close it may stand (sim/berth_clearance.gd). (These came with the loops.)
- **Vadippatti - Kodaikkanal Road.** The Down and the Up line crossed twice on the level. Both
  now lie on the two mapped formations and change over by easy curves (tightest R 825, 110 km/h
  allowed), left-hand running throughout, at least 47 m apart in between. The Up line is up to
  25 m from the mapped track at the exchange, the Down line about 20 m. The Down line has blocks
  of about 1 km there. Generator `tools/maps/running_lines.py`, data
  `data/routes/kerala_coast/line_overrides/dindigul_VDP_KQN.json`. Every file in that folder replaces
  parts of a line's own file with its switches on; read a line with `Kerala.line_file(path)`.

- **Station roads too close together.** One rule in the builder (`_set_apart`): two roads less than
  4.0 m apart are laid 4.27 m apart. A loop without a platform gives way inward if there is room,
  else the outer road goes out, with its platform. Moved, metres: Palakkad 1 (1.0), Madukkarai 3
  (1.0), Naraikkinar 3 (1.1), Gangaikondan 4 (1.5), Lakkiti 4 (0.7), Mannanur 4 (0.5), Sattur 1
  (0.5), Tamaraipadi 3 (0.6), Tirumangalam 3 (0.3), Samayanallur 3 (0.2).
- **Stations laid whole from the map** (`tools/maps/station_spacing.py`, data
  `line_overrides/<line>_spacing.json`). There two platform tracks are drawn as little as 1.1 m apart
  in the middle of the platform: a fault of the drawing. Moved, at most: Madurai 3 (2.2), 5 (1.5),
  6 (1.6), 7 (0.2), 2 (0.7); Tirunelveli 1 (2.2) and the Down main south of the points (2.5);
  Maniyachchi 4 (0.4); Dindigul 3 (0.3) and 2 (0.8).
  Starters stand further in where two roads close up: Madurai 2, 3, 6; Dindigul 2, 3; Tirunelveli 3;
  Pollachi 1. Usable for a passenger train afterwards: Madurai 2 598 m (was 665), Dindigul 2 597 m
  (was 610); all others as before. A full express (565 m) still fits every one of them.
- **Loops whose lead crossed a main without points** now belong to the other line, as the map
  joins them: Gangaikondan 3 is a Down loop, Kodaikkanal Road 4 and Ambaturai 3 are Up loops.
  (Ambaturai 3 joins the Down main at its south end in reality.) The full roads at Gangaikondan
  and Ambaturai are shorter by that (the ladder has one step less): Gangaikondan 1 1,309 m usable
  (was 1,717), Ambaturai 1 and 2 609 m (were 810).
- **Open line.** No double section has its two lines nearer than 4 m any more
  (Parli - Palakkad - Kanjikode, Madukkarai - Podanur and Melappalaiyam - Tirunelveli had).
- **Podanur flyover.** The Pollachi line passes over the two Coimbatore mains. **Mapped:** OSM way
  550735680, "Podanur - Pollachi", `bridge=yes`, `layer=1`; it crosses ways 128964717 and 369420114 and
  shares no point with them. The game had the bridge, at the height of the rails below. **Assumed:**
  the height, 8.5 m rail over rail, which clears the wires below (6.1 m), their cable and the
  bridge's deck (`tools/maps/running_lines.py podanur`). The line comes from its long bank to the
  bridge at 2.2 in 1000 and goes down to Podanur at 12.2 in 1000 for about 450 m. Ruling grade of the
  stretch: 12.5 in 1000 (1 in 80), as before, at 37.3 km; no curve or speed changes.
  Starting there: the game's trains know no gravity, so they start anywhere. By hand: the
  heaviest and longest train (24 LHB coaches, 1,419 t, 323 kN) needs 174 kN against 12.5 in 1000 and
  some 56 kN to start rolling (assumed 4 kg a tonne), and has 90 kN over.
- **Nagercoil and its bypass.** The Down main moved 8 m aside just where the bypass runs beside it, so
  the two lay on each other for 350 m. Both mains now keep their own line until the bypass has
  turned away (NCJ's two northern depot joints are set back by 221 m instead of 220, which puts them on
  the plain line): 6.0 m between the mains, 5.2 m from the bypass to the Down main, as mapped.
  Two home signals are gone, NBPA_NCJ_D0-H and NCJ_NBPB_D0-H (`no_home`): a train at them had its
  tail over the junction behind and shut the other way. It waits one signal earlier, at the
  cabin or in the station. Data `line_overrides/nagercoil_bypass_junction.json`.

**Left as they are**, for the interlocking (`dispatch`, `game`'s list of close places): the throats of
Podanur (road 4 and the lead to 5), Palakkad (road 5 over the Pollachi line's points), Nagercoil
(NCJ's own throat; at the two cabins only the first metres beyond the points), Ernakulam (ERSC/ERSD), Madurai's north throat, Dindigul's crossovers, and at Aluva and
Chengannur the outer loop's lead beside the middle one. Trains really are in each other's way there.

**Open:** in reality one line passes over the other there: OSM way 102199916 (layer 1) over way
550504347, at 266,938 m of the Dindigul line. The game has no flyover there. The map gives the
running direction only north of it; which line carries the Up trains south of it is not known.
With that known the exchange could be moved to the flyover itself.

## Looked at and left alone

- No loop is mapped at Vallikunnu, Mullurkara, Punkunnam, Nellayi, Divine Nagar, Koratti
  Angadi, Karukutty and Chovvara.
- Vallathol Nagar, Shoranur, Thrissur, Mulankunnathukavu, Kayamkulam, Palakkad, Lakkiti,
  Podanur and Ernakulam Junction were already laid from the map. Mulankunnathukavu's second
  siding (+13.4 m) is not laid.
- Kozhikode is one platform road short of the map (-34.3 m). It needs a station plan of its own.
- Kottayam: the map still shows the station before it was rebuilt, so the game's stays.

## How it was proved

`tests/test_mapped_loops.gd` holds, for every station file: roads and distances as the file
says, a 565 m train clear of points and signals on every loop (short in reality as well: Ollur's
Up loop, Aluva's two outer ones), every road reached from and leading out to both sides, a
middle loop entered from both mains, no main slower than before, no other station changed.
Two runs with trains: a local on Ollur's loop passed by an express, and Pudukad, where the
dispatcher holds the local by itself. `tests/test_track_kinks.gd` finds no sudden turn.

Next to a relaid station the two mains go over to their new places along the same metres
(`_together` in `sim/layouts/kerala_coast.gd`). Up to 98da69af each did so on its own length, and
they came within 2.5 m of each other between Kozhikode and Kallayi (2.7 m
on KPTM-PVRD, 2.8 m on CWR-AWY). A test now holds them 4.2 m apart.

Besides, a 548 m train called at every one of these stations, in both directions, with an
express after it; no safety event in any run. The express passes at line speed where the
stopping train is on a loop and it has its main. It passes at 29-34 km/h where it has to go
round a train that stands on the main.

## For the timetable

- **Up trains at Tirur and Tanur** can call at road 3, the middle loop: it leaves the Up main
  directly, so an express behind keeps the main at line speed. By itself a train takes the
  main's platform; book it on road 3 when it is to be passed.
- **Parappanangadi and Aralvaymozhi** have no Up loop in reality, Irinjalakuda no Down loop,
  Kalamassery no Up loop. A train that is passed there stands on its main and the express goes
  over the other line at 29 km/h. Better to pass elsewhere. At Parappanangadi one crossover is
  mapped, at the north end: an Up train could leave the Down loop by it but not enter it.
- The game keeps its two standard crossovers at each end of every station. The map has none at
  many of these stations. They were left as they are, since the dispatcher uses them.
- Aluva's outer Up loops hold 467 m: a full-length express cannot be given one.

## What others must know

- Saves and timetable packs made before do not fit (track and signals differ). The game says so
  and refuses them. The present day runs with `TRAIN_GAME_MAPPED_LOOPS=0`; tests that load the
  installed day need that too until a new day is installed.
- `data/prepared` has to be built again.
- `data/terrain/level_crossings.json` is fitted to the track with the loops on, so with the
  switch off some gates stand a little off. After any change of track run
  `tools/maps/build_level_crossings.gd -- --fit-only`. A gate whose track has moved is now
  taken to the nearest track its road crosses instead of being dropped.

## To look at on a screen

- Aluva and Chengannur: the island narrows where the Up main swings in, and the two platform
  surfaces may overlap near its ends.
- Tirur and Tanur: the long Down link across the head of the island.
- Aluva's outer loops (+24 and +29 m), Chengannur (+25), Ettumanur (-26), Changanassery (-21),
  Chalakudi (+21): houses, trees and roads of the baked scenery beside the new tracks.
- Kallayi: the Up platform is now between the mains.
- Vehicles, palms and people at the stations: the survey cannot read them without a window.
