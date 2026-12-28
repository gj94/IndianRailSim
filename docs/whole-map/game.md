# The game around the whole-map day

What the game needed so that trains, passengers and the player can use Nagercoil - Tirunelveli - Madurai -
Dindigul with its stubs, Palakkad - Pollachi - Palani - Dindigul and Pollachi - Podanur. How to switch to the new
day: `re-make.md`. Everything here was checked without a picture; what someone must look at is at the end.

## A day says about itself what it is

`<day>/starts/day.json`, the day's card, is written by `tools/install-day.mjs`: the name, the description, the
count of services, the figures, and the arrival the benchmark rides (`tools/choose_benchmark_arrival.gd`). The
words are beside the pack (`<pack>.about.json`), with the figures as `{services}`, `{vb_pairs}` and so on
(`tools/lib/day-card.mjs`). `persistence/operating_days.gd` and `game/performance_benchmark.gd` read the card; for
the day of R121, which has none, they say what they said before. The Vande Bharats are checked by their own
names (start and end where they are named for, as many each way) instead of a list of terminals and a number.
`tools/prepare-day.ps1` and the tests name no count and no service of the day (except K1, V001).

## Stations

`tools/survey_stations.gd [-- --lines=dindigul,pollachi --pack=res://<pack> --table --out=<json>]` asks of every
station what the old ones have: names in three scripts, name boards, screens, platforms with their length and side,
starting signals, footbridge, building, staff, waiting people, lamps, and that all of it stands on the
platform. With `--pack` every call is checked: a road without a platform is an `ERROR` and the tool fails; whether the train fits is
looked at too. It also counts each line's speed boards and level crossings.

Mended:

- **Platforms that lie off the middle of their road.** Sheds, people, lamps, screens, boards and the walking area were laid
  about the road's middle; a station laid from the map has its platforms up to 340 m from it. At Maniyachchi 25
  shed columns stood past the platform's end, at Tirunelveli 36 people. All of them now start from one place,
  `Furniture.middle_of(edge)`. 190 of 199 stations are as they were; DG, KYJ, MDU, MEJ, PGT, POY, PTJ, SRR, TEN changed.
- **Five platforms squeezed between two tracks** (0.85 to 1.67 m wide). Pudunagaram, Kollengode, Minatchipuram and
  Kinathukadavu have the running track in the middle and a loop 4.9 to 5.7 m off on either hand; the map shows
  tracks, no platforms. The generator put the second platform beside the running track, where there is no
  room. It now goes on the outer side of the other loop (`PLATFORM_ROOM`, `tools/maps/pollachi_line.py`): **calls
  there are on roads 2 and 3; road 1 is for trains that run through.** At Nanguneri the mapped platform is drawn over
  the Up track and was given to the Down one; a platform drawn over a track is now that track's
  (`tools/maps/palakkad_line.py station_roads`). No track moved. Part of `mapped_loops`: without it the platforms are as they were up to R130 (`until_r130` in the
  line files), for that railway's day and saves; take those keys out when no such day is wanted any more.
  `tools/move_calls_to_platforms.gd` moves the calls of a finished pack.

Left, as on the old lines or by nature:

| Station | What |
|---|---|
| AAY | no place for a footbridge (the four with moved platforms have one now) |
| THX, AAY, VLY, DYS, NNN, SGLM, MP, TAY, IVL, NLL, KGD, SVK, KYR, VO | halts on the running line: nobody waits or works there, like the 38 old ones |
| VDK, ANM, MDKM, CVM, NLPM, CIM | small halts without staff, like the old ones |
| MEJ 3 (435 m), MDU 7 and 8 (447, 450 m), POY 3 (541 m) | too short for some trains: only MEMU, DEMU, Vande Bharat and Tejas fit all; POY 3 takes no LHB express or Amrit Bharat |

- **Halts that became stations.** Ernakulam Town, Edappally and Kallayi were halts where trains only ran through. With
  their loops passengers wait there, but they kept the mark `halt`, so nobody worked there and they had a halt's sheds.
  The mark goes when a station's file lays its loops (`kerala_coast.gd`, two lines).

## Scenery on the new tracks

`tools/survey_scenery_on_railway.gd [-- --at=<codes>]` builds the landscape tiles round every station whose roads or
platforms were laid anew, and looks at each triangle and each thing placed: is it within a track's structure gauge, or
over a platform's surface? Level crossing gates and lodges are looked at too.

**No tile has to be made again.** The tiles hold the map's data; what is drawn is decided when a tile is built,
against the railway as it is (`game/vegetation_clearance.gd`, `geographic_road_reservations.gd`). `--blind` hides the
railway from the builders, to see that the tool sees: at Pudunagaram and Chalakudi 254 places on tracks and 9 on platforms;
with the railway shown, none.

The run over all 38 stations laid anew (210 tiles, 14,376 houses, 22 minutes, up to 3.2 GB; 27 December 2026) found 14 spots:

| What | Where | Done |
|---|---|---|
| utility poles, 9 | Ettumanur 8, Changanassery 1 | the roadside builder measured to the main line's index, which leaves out loops near it; now it asks for every real track and platform (`kerala_roadside.gd _open`, and the festoon poles in `village_scenery.gd`) |
| ground, 3 | Aluva 2, Ettumanur 1 | 0.38-0.49 m under the rail top, under the ballast (its top is 0.22 m under the rail top): not seen; the tool passes ground more than 0.25 m down |
| grass, 2 | a tuft 1.36 m from the track's centre at Ettumanur, one 0.15 m over the platform at Parappanangadi | left |

On the last map (ea7e77cf) once more, over 67 stations, all those relaid since included (378 tiles, 27,711 houses, 35 minutes, 2 GB): ten spots.

| What | Where | Done |
|---|---|---|
| a ridge of earth across a track | Dindigul `DG_TM6_4` (1.6 m high), Pollachi `POY_TM2_0` (2.3 m), and by a check of every track Tirunelveli `TEN_CLEAD` (0.3 m) | mended: the nearest line in the ground's index was another one, whose axis ends there with a narrow formation (`geographic_data.gd install_railway`). Those tracks now make their own ground. The old railway had them too. |
| a road's guardrail and coping across three tracks | Vadippatti, level crossing at the end of the canal bridge | mended: they stop at a track on the level (`geographic_road_surface.gd on_a_track`). The old railway had them too. |
| something of concrete, 1.90 m from the middle, 2.8 m over the rail | Tirunelveli `TEN_TM2_1` at 330 m | left: 0.25 m clear of the widest train, inside the structure gauge; what it is was not found out |
| earth 0.28 m under the rail | Aluva, depot ladder | left, under the ballast |
| grass 0.15 m over the platform | Parappanangadi | left |

`tests/test_ground_under_tracks.gd` asks the first of every track beside its line's middle, every 4 m.

No house, road, pond, tree, wall, crossing gate or lodge. Not read without a picture: the things in the forecourts
(their code tests each footprint against the same index), people and animals (the same), birds, smoke and mist.

## Driven by machine

`tools/drive_services.gd -- --services=<ids> [--pack= --depot --save-every=900]` drives a service of a pack alone on the
railway, as a careful player would: the AI brings it to the second call, the hand takes over at speed (or, with
`--depot`, on the depot road behind the red signal). It watches the signals, the speed, the cab's protection at
*Standard*, the stop marks, the doors and their side, room for a walker to step out, the driver's card (does it
name the next stop and its platform), changes of end, and saves and loads every 15 minutes: the
railway must be the same after a load.

| Service | From - to | Train | Calls (by hand) | Changes of end | Saves | Latest |
|---|---|---|---|---|---|---|
| K1 | Ernakulam Junction–Nagercoil Junction Passenger | icf | 55 (52) | 0 | 30 | 3.0 min |
| L043 | Coimbatore Junction–Palakkad Junction MEMU | memu3 | 15 (12) | 1 | 9 | 0.7 min |
| L237 | Tirunelveli Junction–Madurai Junction MEMU | memu3 | 18 (3) from the depot, first three | 0 | 0 | 0.0 min |
| L242 | Tiruchirappalli–Madurai Junction MEMU | memu3 | 12 (9) | 0 | 5 | 2.9 min |
| L247 | Coimbatore Junction–Palakkad Junction MEMU | memu3 | 15 (12) | 1 | 7 | 4.3 min |
| L248 | Palakkad Junction–Coimbatore Junction MEMU | memu3 | 15 (12) | 1 | 8 | 2.7 min |
| L250 | Palakkad Junction–Coimbatore Junction MEMU | memu3 | 15 (12) | 1 | 8 | 2.7 min |
| L253 | Palakkad Junction–Madurai Junction Passenger | icf_wdm3d | 28 (25) | 0 | 16 | 4.1 min |
| L255 | Tirunelveli Junction–Tiruchendur Passenger | icf_wdm3a | 3 (0) | 0 | 1 | 1.4 min |
| L256 | Tiruchendur–Tirunelveli Junction Passenger | icf | 3 (0) | 0 | 1 | 2.6 min |
| L263 | Tirunelveli Junction–Sengottai Passenger | icf_wdm3a | 3 (0) | 0 | 1 | 2.1 min |
| L264 | Sengottai–Tirunelveli Junction Passenger | icf | 3 (0) | 0 | 1 | 1.9 min |
| L271 | Tuticorin–Madurai Junction MEMU | memu3 | 16 (13) | 0 | 9 | 0.5 min |
| L272 | Madurai Junction–Tuticorin MEMU | memu3 | 16 (13) | 0 | 8 | 0.0 min |
| L272 | Madurai Junction–Tuticorin MEMU | memu3 | 16 (3) from the depot, first three | 0 | 0 | 0.0 min |
| L275 | Madurai Junction–Rameswaram Passenger | icf | 3 (0) | 0 | 1 | 1.9 min |
| L276 | Rameswaram–Madurai Junction Passenger | icf | 3 (0) | 0 | 1 | 1.9 min |
| S003 | Rameswaram–Kanniyakumari Rameswaram Superfast Express | lhb | 7 (2) by hand from before the first call, to the third | 1 | 3 | 2.1 min |
| S003 | Rameswaram–Kanniyakumari Rameswaram Superfast Express | lhb | 7 (4) | 0 | 12 | 2.0 min |
| S039 | Chennai Central–Palakkad Junction Chennai Superfast Express | lhb | 9 (2) by hand from before the first call, to the third | 1 | 3 | 0.9 min |
| S039 | Chennai Central–Palakkad Junction Chennai Superfast Express | lhb | 9 (6) | 0 | 11 | 0.8 min |
| S085 | Palakkad Junction–Chennai Central Chennai Superfast Express | lhb_wap5 | 7 (4) | 1 | 11 | 0.0 min |
| S086 | Chennai Central–Palakkad Junction Chennai Superfast Express | lhb_wap4 | 6 (3) | 0 | 10 | 1.5 min |

**On the final timetable and the joined tree** (580 services, 27 December 2026), all without a fault; the same five
driven again on the third edition (582 services) with R131 to R133 merged: 0 faults, latest 3.2 min (K1):

| Service | What it was driven for | Calls (by hand) | Changes of end | Saves | Latest |
|---|---|---|---|---|---|
| K1 | the owner's train, second call to the end | 55 (52) | 0 | 32 | 3.2 min |
| S039 | the change of ends at Dindigul | 9 (2) | 1 | 3 | 1.4 min |
| L056 | out of the depot at Tirunelveli, first three calls | 18 (3) | 0 | 1 | 0.0 min |
| L127 | Coimbatore to Madurai over the Pollachi line, taken over on Podanur's flyover | 26 (23) | 0 | 15 | 0.7 min |
| M047 | Madurai to Coimbatore by Pollachi and the flyover | 21 (18) | 0 | 16 | 1.5 min |

In the first table no fault in any but one: K1 ran 34 km/h over the crossover at Kayamkulam where 30 is allowed. That was the test's hand, whose brake
handle moved at half the proper rate; S039 had the same at Dindigul and none once the hand was mended. Driven again on the
final timetable K1 has none. L255, L256, L263, L264, L275 and L276 have three calls: the hand took them over after the second and brought
them to the end. Most drives were on maps before the last corrections of the tracks (27 December 2026).

`tools/ride_past.gd -- --pack= --pairs=L072/V009+3` lets two booked trains pass (the second three minutes late) and gives the least room
between two bodies. Between Vadippatti and Kodaikanal Road at 109 km/h each: 2.14 m *into each other* before the lines were mended,
6.9 to 8.4 m of room after.

Not covered: other trains on the line (that is the dispatcher's trials), the sound, the picture.

## Browser, desk, words

- `tools/check_service_browser.gd -- --pack=`: a pack's services put into the real browser. 550 services: the list
  in 85 ms, a search 50 ms, no title wider than the list at 1280 x 720 (widest 491 of 873 px), all 193 stations
  found by name, 61 calls and 10.7 h shown whole. `tests/test_many_stops.gd`: 72 calls in the browser, the driver's
  card, the journey record, the report and the logbook.
- `tools/check_desk_reach.gd [-- --quick]`: the dispatcher's desk. Every station is in the picker, found by name and
  named when chosen, and each of the 3,325 signals can be pressed, in the map and in the track diagram. On the widest view
  seven principal stations had no name. A name now goes to the other side of the line, below, above or a little aside where
  its place is taken. Two are still without one there: Guruvayur (map and diagram) and Nilambur (diagram); at 90 km
  across they have it. `--quick` leaves the signals out; it wants a pack made for this map (`--pack=`).
- `game/map_words.gd`: "no trains are timetabled there yet" goes by itself once a train calls there.
- The service editor takes as many stops as the pack reader (`ServicePack.MAX_STOPS`).

## Announcements

`py -3 tools/announcements/build_bank.py --need [--pack=<pack>]` lists what a day needs that the bank has not. The
present day: nothing. **The final timetable (582 services): 1,796 clips**, 449 in each of Malayalam, Tamil, Hindi and English
(119 numbers and 330 names in each), about 130 minutes of speech, about 45 minutes of the RTX 4090, none that `texts.py` cannot
say. Before that, the 550-service candidate: 656 clips, about 38 minutes of speech. The planner's
589 services of 27 December 2026: 1,832 clips (504 numbers, 1,328 names), about 132 minutes of speech, none that `texts.py`
cannot say; about an hour of the RTX 4090. The 597-train list of
`services`, with invented numbers: about 3,460 clips, 198 minutes of speech, about 85 minutes of the RTX 4090
(estimated from 2,880 clips in 70). Clips keep their numbers for good, so only new ones are spoken and an old
recording can never be paired with another name; before, one new name would have shifted all that follow it. A clip
that is missing is left out of the sentence, as it was before. 55 place and train names in Malayalam, Tamil and Hindi
in `texts.py` are my own transliterations: they want a native ear.

## Lines for the main PC

`README.md` line 11-12, for "(built to be explored; no trains are booked there yet). One operating day ships: **Kerala Long
Haul**, 458 services from midnight to midnight:":

> . One operating day ships, from midnight to midnight, over all of it:

`README.md` line 56, for "458 services round the clock, booked from each train's own running": "services round the
clock, booked from each train's own running". `CLAUDE.md` line 24, for "Kerala Long Haul (458 services since 13 Dec 2026, 463
from 12 Dec; planned afresh with long routes, `docs/long-haul-day.md`;": "the whole-map day (`docs/whole-map/`; its name and
count are on its card, `starts/day.json`, never in the code; before it Kerala Long Haul, 458 services, `docs/long-haul-day.md`;".

None of the main PC's own files (main.gd, platform_audio.gd, hud*.gd and the others) needs a change for the new day.

## To look at on a PC with a graphics card

Most important first. Nothing here has been seen on a screen; what the checks could say is in brackets.

1. **Frame rate** at Madurai and Dindigul in the evening, when most trains run there (`--benchmark-day=18:00`, then the same
   near Madurai), against the present build. (Never measured on these lines.)
2. **Podanur's flyover**, from a train on the Coimbatore line below and from one on the Pollachi line above. World place 74851, -109692.
   - The bridge: its piers and ends, and the wires passing under it. (By numbers they are clear.)
   - The bank: the ground changes from the upper to the lower line's level in a steep face. Does it need a wall?
     A little earth is 2.2 m from the lower track's middle. (Trains reach 1.65 m.)
   - The level crossing 510 m before the bridge, 75215, -109334. The road climbs to it on a bank of its own, 1 in 10: does the
     road lie on the bank, do the houses and the side road beside it look right, do cars follow it?
3. **Stations where platforms and their furniture moved**, by day and by night: Maniyachchi (platform 3 above all), Tirunelveli, Madurai, Dindigul,
   Pollachi. Sheds, lamps, boards and people along the whole platform, none past its end.
4. **Platforms on the outer sides**: Pudunagaram, Kollengode, Minatchipuram, Kinathukadavu, Nanguneri. No house, tree or road
   on the new platform; the footbridges at the first four are new.
5. **Playing it**: drive out of Madurai's and Tirunelveli's depot; change ends at Pollachi and Dindigul; walk through the
   train and out onto a new platform; take over a running train near Palani and compare the driver's card with the
   platform boards.
6. **Announcements** at Madurai in Tamil, Hindi and English: is the pronunciation right?
7. Dindigul, Pollachi: the throats, where a ridge of earth was taken off a track; Vadippatti's level crossing at the canal bridge, now without
   railings across the rails. And Vadippatti - Kodaikkanal Road, from the cab with a train coming the other way: the two lines were laid apart there.
8. The dispatcher's desk, map and diagram, over the whole railway with trains running: names readable, none on another. On the widest view
   Guruvayur has no name, nor Nilambur in the diagram.
9. The browser with the new day: the description, the longest names, a journey past midnight.

## Tracks that foul each other

`sim/track_fouling.gd`, `of(graph)`: every two tracks on which two trains could touch, with the metres on each
(`{a, a0, a1, b, b0, b1, apart}`, one row a place). The interlocking, the planner and the map's check read this
one list. It counts the widest body in service (3.29 m, an LHB-type coach), 0.15 m beside each for gutters,
handles and sway, and what a 23.54 m coach swings out on the curve: 3.59 m between the centres on straight track. The
suburban EMU is 3.67 m wide and left out, no service runs one; one chosen by hand may pass everything but another EMU.
Left out: places where both trains are within the fouling distance of the same points.

It is stored in `data/routes/kerala_coast/fouling/`, one file for the railway with the mapped loops and one
without. **After every change of the tracks run `tools/build_track_fouling.gd` again**; a file of another
railway is never read (its name is a key of the tracks), the game then works the list out itself, about 3 s.
`tools/check_track_spacing.gd` prints the same faults by how tight they are, `tests/test_track_fouling.gd` holds the
list to that slower search.

Two roads of one station that foul each other over more than 100 m are an error of the map (`roads_too_close`): the
interlocking would close one of them whenever a train stands on the other. There were nine such pairs; `loops` moved them, none is left.
22 pairs remain in junction throats where trains really are in each other's way: those the interlocking has to keep apart.

## A railway over the railway

`game/rail_over_rail.gd` finds where one track passes 4 m or more over another. Such a bridge is a deck to the wires below
(`geographic_ohe_layout.gd`): no mast, arm or portal stands in it or under it; and its piers stay 2.6 m from the middle of any track below
(`geographic_bridge_deck.gd`). Before, both knew road bridges only. The list is kept with the prepared scenery. The wires need
about 8.4 m from rail to rail: 6.1 m to the contact wire, up to 0.7 m of cable between the masts, 1.35 m of slab, some air;
`tests/test_rail_over_rail.gd` measures it. Podanur's flyover is the only one so far.

## Level crossings where the line moved

`tools/maps/build_level_crossings.gd -- --fit-only` takes a crossing up or down with its rails. Where the line was raised by 1 m or more,
the road gets a bank of its own (`banks` in the sites file, `game/crossing_banks.gd`, part of the ground): 1 in 15 if the land allows, else as
gentle as the road's end does. Only Podanur's has one: 1 in 10 over 46 m, because a junction lies 60 m from the rails.

The railway without the mapped loops reads `level_crossings_without_loops.json`, the file as it was up to R130. 112 of the
585 crossings had been fitted to the loops' tracks. That file is never rebuilt; it goes when the switch goes.

Steep road ends are common elsewhere: 222 of 1,139 sides change by more than 1 in 3 within 7 m. Left as they are.
