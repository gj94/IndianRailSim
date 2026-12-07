# Ernakulam–Thrissur–Shoranur–Kozhikode (R73, in progress)

The coast line continued 192 km north of Ernakulam Junction, from the same 6 October 2026
OpenStreetMap extract. Kozhikode becomes the north end of the map.

**Status (30 November 2026):** track, stations, signals, terrain, scenery and the
timetable are built and tested headless. Still to do before it ships: full-day runs on the
final track heights, road surfaces for the new tiles, and a look at every station.

## Terrain and scenery

- **Rail profile** from SRTM GL1 (tiles N10E075, N10E076, N11E075, N11E076, downloaded
  30 November with the user's approval): 4.5 m at Ernakulam to 61 m near Mullurkara, ruling
  grade 1.25%. Station heights agree with the published ones within 3 m (Mullurkara 47 m
  against 49, Wadakkanchery 39 against 41, Shoranur 26 against 29, Aluva 15 against 14).
- **302 terrain tiles and 3,081 scenery tiles** in `data/routes/kerala_north`: about 97,000
  buildings, 42,000 road pieces, 2,600 water bodies. 80 MB.
- Near Ernakulam a northern tile replaces the coast's and the Kottayam line's tile of the
  same key and holds all three corridors' features.

## How it joins

- **Not a second axis.** The mapped main line runs straight on from Ernakulam's north
  throat, so the coast line's chainage continues below zero: Ernakulam Town is at -1.8 km,
  Thrissur -73.3, Shoranur -106.0, Kozhikode -192.0. The dispatcher, planner and frames
  need no new junction logic.
- **Stations come first** in `w.stations` (Kozhikode is index 0), in chainage order.
  Code that meant Ernakulam by `stations[0]` now finds it by code. A station of the
  continuation carries `north = true`; `Kerala.coastal(station)` is true for the original
  Ernakulam–Nagercoil stations only.
- **The first 2.2 km is the straight the game already had** north of Ernakulam, with the
  stabling fans beside it. The mapped track is within 39 m of it (11 m for the first 2 km).
  A reconstructed curve then joins the mapped track 4.5 km out, at most 126 m from it,
  clear of the west stabling roads.
- **Each track takes the stem in front of it.** Ernakulam's own lane names are mirrored
  (its Down stem is the west track). The continuation runs left-handed like the rest of the
  map, so its Down line (southbound, east track) ends on Ernakulam's Up-side stem and its
  Up line starts from the Down-side stem. No track crosses another. Ernakulam keeps its
  "every road serves both directions" platform rule (`north_join`).
- **North portal at Kozhikode**, with 4.7 km of mapped track beyond the station.
- `Kerala.north_line = false` builds the R71/R72 two-line map exactly (signature test).

## Stations

34, platform counts from the route research: Ernakulam Town, Idappally, Kalamassery, Aluva
(3), Chovvara, Angamali (3), Karukutty, Koratti Angadi, Divine Nagar, Chalakudi (3),
Irinjalakuda, Nellayi, Pudukad, Ollur, **Thrissur (4)**, Punkunnam, Mulankunnathukavu (3),
Wadakkanchery, Mullurkara, Vallathol Nagar (4), **Shoranur Junction (7)**, Karakad, Pattambi,
Pallippuram, Kuttippuram, Tirunavaya, Tirur (3), Tanur (3), Parappanangadi, Vallikunnu,
Kadalundi, Feroke, Kallayi, **Kozhikode (4)**.

- Platforms on the running lines only (no loops or crossovers): Ernakulam Town, Idappally,
  Chovvara, Koratti Angadi, Divine Nagar, Nellayi, Punkunnam, Mullurkara, Kallayi.
- Distances agree with the published ones within 0.6 km (Kozhikode 192.75 km against 193.3).
- Seven bridges over 150 m, including the Periyar at Aluva (263 m), Bharathapuzha
  (298 m), Thoothapuzha (341 m), Kadalundi (200 + 282 m) and Chaliyar (255 m).

## Not built

- Shoranur's Palakkad and Nilambur lines and the B-cabin chord; the Guruvayur branch;
  the Vallarpadam line; the chord from the Kottayam line to Ernakulam Town.

## Stabling

Kozhikode, Shoranur and Thrissur are depot stations (`DEPOT_STATIONS`): four stabling
roads off each lane at each end, as at Ernakulam. Without them a train ending at Shoranur
could reach no depot at all, and the search for one (the way to every stabling road on the
map, on every step) slowed a trial run to a crawl. The search is now repeated every
30 seconds and measures the train's own station first (`sim/depot_workings.gd`).

## Kilometres

Kilometre posts, mast plates, the skip map and event locations count outwards from
Ernakulam north of it ("73.3 km north of Ernakulam").

## The day

`tools/author_north_timetable.gd` builds it from the R72 day
(`art/timetables/kerala-coast-overtakes-r72.json`):

- **Every R72 train keeps its times at and south of Ernakulam.**
- **52 trains that used the old portal** gain a leg to or from the Kozhikode portal,
  booked against each other only and pinned to their Ernakulam arrival or departure.
  Calls by class: `N_VB`, `N_SUPERFAST`, `N_MAIL`.
- **Trains due at Ernakulam soon after midnight** join the day at the furthest station
  they can leave after 00:10 (`NORTH_ORIGINS`), or start at Ernakulam.
- **38 new trains** of the line itself: MEMUs and DEMUs Kozhikode–Shoranur,
  Shoranur–Ernakulam and Thrissur–Ernakulam, and three intercity pairs
  Kozhikode–Ernakulam (Double Decker, LHB, Tejas). At Ernakulam they use roads 5 and 6.
- **Trains named for Kozhikode, Shoranur and Thrissur start and end there**
  (`NORTH_TERMINALS`); 30 trains run through the Kozhikode portal.
- 256 services, none unresolved by the planner.
- **Full-day runs:** normal and K1 +10 min runs, 256 of 256 each, zero safety events. Longest waits 39 min (L072 at Thiruvizha, on the coast single line) and 25 min; 249 real overtakes at 46 places. Both runs matched the earlier trial runs at every ten-minute mark.
- Earlier trial runs on flat track (before the SRTM heights) also completed 256 of 256
  with zero events; their longest wait was 50 minutes at Cherthala.

## Simulation cost

One 1/60 s step, serial, machine otherwise quiet (i9-13980HX):

| Map | Signals | 03:00 | 08:00 | midday |
|---|---:|---:|---:|---:|
| Two lines (R72) | 1,004 | 1.7 ms, 13 trains | 3.4 ms, 39 | 3.4 ms, 38 |
| With Kozhikode | 1,465 | 2.3 ms, 16 trains | 4.7 ms, 50 | 4.8 ms, 46 |

The 99th percentile is 8–23 ms on the Kozhikode map (5–21 ms on two lines). Building the
railway takes 2.3–2.9 s. These figures are from before R73's route index change:
`reservation_index` cost 0.9–1.0 ms a step whatever the traffic (0.6–0.7 ms on two lines)
because it re-indexed every signalled route each step. R73 keeps the index until a route
changes (`sim/rail_world.gd`, `tests/test_route_index.gd`): 0.01–0.03 ms on two lines.

## Saved states of a prepared day

A day has 544 saved states (a state every five minutes and one at each departure). On this
map each costs about 2 s to capture and 7 s to prove (restore into a fresh railway, capture
again, compare). `prepare_timetable_variant.gd --snapshots --defer-verify` writes them
without the proof and marks the folder `verify-pending.json`;
`node tools/verify-checkpoints.mjs <folder>` proves them afterwards in twelve processes and
removes the mark. `install_overtake_day.mjs` refuses a marked folder.

## Pipeline

`tools/maps/kozhikode_line.py`: `extract` (wider map box), `plan` (alignment, stations,
sections, bridges to `data/routes/kerala_coast/lines/kozhikode.json`), `terrain`,
`features`, `tiles` (scenery to `data/routes/kerala_north/`). `KERALA_ROUTE_CACHE` points a
git worktree at the main checkout's downloads.
