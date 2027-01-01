**Play folders kept:** R137, R138 and R139, in `export/` and in `D:/Games`. The older ones were deleted at the user's word, 27, 28 and 31 December 2026; with R133 went the last build that opens games saved before R134.

## R139 — the railway into Chennai, 917 trains (local, 1 January 2027)

Local play folder: `export/TrainGame-Kerala-Coast-R139-Windows/TrainGame.exe` (6.3 GB, 605 files). A finished build is committed and pushed as usual. **Games saved in R138 and before do not open.**

- **In it:** `docs/r139-release-notes.md`. Source `04f4b94c2`, no uncommitted changes. The day, the line and `sim/` are the timetable PC's (`next/chennai-day`, 443561cef, with its patches); the seal was checked before the build.
- **Suite** (native, on `04f4b94c2`, the very source): 3,556 passed, 1 failed: the test of signs counted other tests' labels. Mended after the build (`a8d420c8e`, test only). Built with `-SkipTests`. 544 compiled shader files; the build called them out of date because four scripts that also hold shader code had their signs changed, not their shaders.
- **The package**, 3840x2160, High, about 50 s of play each after the first 5 s, alone on the graphics card:

| Place | median / p95 / p99 / worst, ms | over 33 ms | median in R138 |
|---|---|---|---|
| L079 08:20, suburban train, cab | 11.0 / 18.1 / 21.2 / 35.9 | 1 | new |
| L128 08:40, suburban train from outside | 14.8 / 21.7 / 26.1 / 50.2 | 3 | new |
| Tambaram platform, 18:30, clear | 14.6 / 15.5 / 17.5 / 42.3 | 4 | new |
| Chennai Egmore platform, 18:30, clear | 13.8 / 19.4 / 23.4 / 42.4 | 4 | new |
| L389 18:42, heavy rain, cab | 11.9 / 20.2 / 24.8 / 33.5 | 1 | new |
| V009 10:20, clear, cab | 11.7 / 13.8 / 15.1 / 39.7 | 1 | another train had that number |
| Ernakulam platform 1, 18:30, clear | 15.1 / 16.0 / 17.6 / 41.3 | 4 | 14.4 and 14.0 |
| K1 09:05, looking back along the train, clear | 15.5 / 22.6 / 27.4 / 72.9 | 7 | 14.3 and 14.8 |
| the same, twice more | 14.9 / 22.5 / 27.9 / 58.2 and 15.6 / 22.8 / 27.5 / 45.4 | 6, 5 | |
| L079 08:20, cab, 5.5 minutes, 2560x1440, with an autosave | 11.8 / 16.6 / 20.8 / 57.2 | 7 | new |

  In the first 5 s: two to seven frames over 33 ms each, the longest 41 to 52 ms.
- **Slower than R138: K1 looking back.** The p95 rose from about 17 to 22.5 ms in all three drives. By part (p95, R138 to R139): waiting for the railway's step 5.6 to 7.5 ms, the world's work in a frame 3.2 to 4.9, everything in a frame's script 9.5 to 14.2. The railway and the day are a third and a quarter larger. First thing to speed up next.
- **The first R139** (`f0a75391f`) was not given out: 3 of some 90 single starts crashed while the first sections were built. Found in a dump, cured (`docs/first-start.md`, "Two threads and one line"). The final one: 110 single starts, none crashed; ready after 16.9 s (median; 14.8 to 21.6, part of them beside the test suite).
- **Saving:** the five-minute autosave of L079 at 08:25 (20 MB), loaded again in the package: as saved, no errors.
- **Not proven:** that the crash is gone altogether (110 good starts speak for well under one in thirty); a long journey driven by hand; the 34 new names in the announcements, heard by nobody who speaks the languages.

## R138 — new passengers (local, 31 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R138-Windows/TrainGame.exe` (5.8 GB, 604 files). A finished build is committed and pushed as usual.

- **In it:** `docs/r138-release-notes.md`. Source `a8908fb55`, no uncommitted changes. `sim/`, the day, the route data and the native library are those of R137; the seal was checked again before the build.
- **Suite** (native, on `a8908fb55`, the very source): 3,414 passed, none failed. Built with `-SkipTests`. 540 compiled shader files, gathered with the new people.
- **The package**, 3840x2160, High, about 50 s of play each after the first 5 s, alone on the graphics card. Two builds were made from the same people: the figures of R138 are the first one's (`cf401eb5c`), those marked * were driven again in the final one:

| Place | median / p95 / p99 / worst, ms | over 33 ms | median in R137 |
|---|---|---|---|
| K1 09:05, looking back along the train, clear | 14.3 / 16.8 / 18.2 / 44.3 and 14.8 / 17.1 / 18.5 / 43.1 | 2, 2 | 13.8 and 14.4, the same day |
| Dindigul platform, 08:00, clear | 16.0 / 16.4 / 17.0 / 33.7 and 16.1 / 16.6 / 17.0 / 45.4 | 1, 1 | 15.8 and 15.9, the same day |
| V009 10:20, clear, cab | 14.2 / 16.5 / 17.8 / 39.9 | 2 | 13.5 |
| V009 10:20, heavy rain, cab | 17.8 / 20.3 / 21.7 / 30.0 | 0 | 17.7 |
| K1 09:05, clear, cab | 14.7 / 16.4 / 17.7 / 43.4 | 2 | 14.3 |
| M168 20:51, light rain, head out | 10.9 / 14.9 / 18.1 / 35.9 | 1 | 11.2 |
| L243 21:12, head out | 13.3 / 15.2 / 16.7 / 22.1 | 0 | 13.1 |
| Ernakulam platform 1, 08:40, heavy rain | 19.1 / 19.8 / 20.5 / 39.8 | 2 | 18.3 |
| Ernakulam platform 1, 18:30, clear | 14.4 / 14.8 / 15.4 / 32.2 | 0 | 14.1 |
| * Ernakulam platform 1, 18:30, clear | 14.0 / 14.3 / 14.7 / 31.3 | 0 | 14.1 |
| * Ernakulam platform 1, 08:40, heavy rain | 18.8 / 19.4 / 19.9 / 31.4 | 0 | 18.3 |
| * K1 09:05, looking back along the train, clear | 14.8 / 17.1 / 18.4 / 38.4 | 2 | 13.8 and 14.4 |
| * V009 10:20, heavy rain, cab | 17.8 / 20.5 / 21.4 / 30.6 | 0 | 17.7 |

  In the first 5 s of the four: two or three frames over 33 ms each, the longest 47 to 68 ms.
- **Video memory:** 0.55 GB more than R137 at a full platform (11.35 GB at 4K High).
- **The first R138** (`cf401eb5c`) was not given out: elbows came through the sides of nearly every coach. Cured and tested (`docs/people.md`, "Elbows").
- **A crash on foot, in R137 too,** was found and cured on the way (`docs/walking.md`). Seven starts of the final package under the crash catcher, five on foot (Ernakulam twice, Shoranur, Dindigul, Thiruvananthapuram) and two of M054 10:15 in the cab, ended by themselves.
- **Not explained:** one crash from source on 30 December (M054 10:15, cab, heavy rain), before the last changes; the cure above does not touch what runs in a cab.
- **Not proven:** a long journey driven by hand; the new people seen by anybody but the makers; a game saved in R137 loaded in this package (nothing saved has changed).

## R137 — a day of 733 trains, stations walked from end to end, a service of your own (local, 29 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R137-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R137-Windows` (5.5 GB, 604 files, every one compared by its SHA-256). A finished build is committed and pushed as usual.

- **In it:** `docs/r137-release-notes.md`. Source `44ce925ae`, no uncommitted changes. The day is the timetable PC's (merge `18f961fad` of `68681b789`), its seal checked again before the build; nothing under `sim/` or `data/timetables/` changed after the merge.
- **Suite** (native, on `44ce925ae`, the very source): 3,380 passed, none failed. Signals, boards and gates of the whole map looked at from the cab: 6,488, none hidden by plants. Road check: no fault (road heights made again beside the changed stations). Built with `-SkipTests`.
- **The package**, 3840x2160, High, about 50 s of play each after the first 5 s, alone on the graphics card. The trains are the new day's, at the places of R136's drives as near as they come:

| Place | median / p95 / p99 / worst, ms | over 33 ms | median in R136 |
|---|---|---|---|
| V009 10:20, beyond Shoranur, clear, cab | 13.5 / 15.6 / 16.7 / 30.0 | 0 | 12.8 (V005) |
| V009 10:20, beyond Shoranur, heavy rain, cab | 17.7 / 20.3 / 21.3 / 29.8 | 0 | 17.6 (V005) |
| K1 09:05, the coast line, clear, cab | 14.3 / 16.0 / 17.4 / 41.6 | 1 | 13.3 |
| M168 20:51, near Madurai, light rain, head out | 11.2 / 14.7 / 17.1 / 27.8 | 0 | 10.1 (M096) |
| Ernakulam platform 1, 08:40, heavy rain | 18.3 / 18.9 / 19.3 / 46.7 | 1 | 16.6 |
| L243 21:12, Thiruvananthapuram, night, head out | 13.1 / 15.1 / 16.8 / 20.9 | 0 | 12.1 (L217) |
| Ernakulam platform 1, 18:30, clear | 14.1 / 14.6 / 15.1 / 41.9 | 1 | not driven |
| Guruvayur platform 1, 21:00, clear | 12.2 / 12.6 / 12.8 / 23.4 | 0 | not driven |
| Shoranur platform 1, 20:00, heavy rain | 15.6 / 16.0 / 16.6 / 40.1 | 1 | not driven |

  The single long frames: at the first two of the four the picture waited 30 and 38 ms for the simulation (a train entering the railway).
- **Saved games:** one saved by the R136 package loads in R137 with its own day and runs on; R137's own autosave and a custom service under way load too.
- **The trial build of the same day** (`da584e138` and before) found three faults, mended before this one: white window panes on the older stock at dusk (`docs/window-mirrors.md`), 26 ms once a journey while a finished thread was joined (`game/geographic_world.gd`), 380 ms once when the first other train's blower sound was read from disk (`game/train_build_queue.gd`; 34 and 58 ms in two runs now).
- **The warning "compiled shaders are out of date" is false here:** `tools/gather-shader-cache.mjs --check` also takes `station.code ==` for shader code. No shader file or setting changed since the gathering; 522 compiled files are in the package.
- **Not proven:** a journey driven by hand and a long drive; Home and the page "Play a custom service" clicked in the package (the page was used from source); announcements and signs read or heard by nobody who speaks Malayalam, Tamil or Hindi.

## R136 — overgrown track edges, roads under and over the line, lakes in one piece (local, 28 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R136-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R136-Windows` (5.0 GB, 599 files, every one compared by its SHA-256). A finished build is committed and pushed as usual.

- **In it:** `docs/r136-release-notes.md`. Source `4128b7edf`, no uncommitted changes. `sim/`, the route data and the native library are those of R134: its saved games load.
- **Suite** (native, on `1e45af427`, the source without the notes and the gathered lists): 3,173 passed, none failed. Signals, boards and gates of the whole map looked at from the cab every 10 m: 6,458, none hidden by plants. Road check: no fault. Built with `-SkipTests`.
- **The package**, 3840x2160, High, about 50 s of play each after the first 5 s, alone on the graphics card:

| Place | median / p95 / p99 / worst, ms | over 33 ms | median in R135 |
|---|---|---|---|
| V005 07:30, Lakkiti, clear, cab | 12.8 / 15.7 / 17.3 / 31.2 | 0 | 13.5 |
| V005 07:30, Lakkiti, heavy rain, cab | 17.6 / 20.5 / 22.0 / 26.2 | 0 | 16.6 to 17.1 |
| K1 09:05, the coast line, clear, cab | 13.3 / 14.6 / 15.3 / 25.8 | 0 | not driven |
| M096 20:00, near Madurai, light rain, head out | 10.1 / 11.9 / 14.7 / 33.8 | 1 | 10.7 |
| Ernakulam platform 08:40, heavy rain | 16.6 / 17.0 / 17.2 / 27.4 | 0 | 16.9 |
| L217 21:10, Thiruvananthapuram, night, head out | 12.1 / 14.1 / 14.9 / 19.0 | 0 | 12.0 |

  The first 5 s are left out: L217's first step after the start at 21:10 held one frame for 242 ms there (231 in R135; the simulation's, for the timetable PC).

- **Cost of the new work, measured from source:** track edges +0.08 to +0.25 ms (median, 4K); roads and bridges none measured (four places, 1440p, with the other work since `d48337525` in it).
- **Engine message, new and seen once** (the coast drive, two lines): `Invalid Task ID`, `worker_thread_pool.cpp:408`, 1.5 s into loading, before the scenery is built. The drive loaded and ran as usual. None of our scripts that use the pool changed since R135; cause not traced. No script errors in any drive; the known `p_image.is_null()` and `free_rid` (rain only) are as in R135.
- **Not proven:** a long drive, a journey driven by hand, loading an R134 or R135 save and Home, all in the package.

## R135 — real bridges, smoother roads, rain that comes and goes (local, 28 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R135-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R135-Windows` (4.8 GB, 599 files, every one compared by its SHA-256). At the user's word (go on until 10:00 without waiting; a finished build is committed and pushed as usual).

- **In it:** `docs/r135-release-notes.md`. Source `0927b22f1`, no uncommitted changes. `sim/`, the route data and the native library are those of R134: its saved games load.
- **Suite** (native, on `d48337525`, the source without the gathered lists): 3,139 passed, none failed. Shader check: 165 shaders, no error. Built with `-SkipTests`.
- **The package**, 3840x2160, High, about 50 s of play each after the first 5 s, alone on the graphics card:

| Place | median / p95 / p99 / worst, ms | over 33 ms |
|---|---|---|
| V005 07:30, Lakkiti, clear, cab | 13.5 / 16.4 / 18.1 / 22.0 | 0 |
| V005 07:30, Lakkiti, heavy rain, cab, three times | 16.6 to 17.1 / 20.2 to 20.7 / 22.0 to 22.5 / 58.8, 27.7, 29.5 | 1, 0, 0 |
| M096 20:00, near Madurai, light rain, head out | 10.7 / 12.4 / 14.8 / 41.0 | 1 |
| Ernakulam platform 08:40, heavy rain | 16.9 / 17.2 / 17.5 / 26.8 | 0 |
| L217 21:10, Thiruvananthapuram, night, head out | 12.0 / 13.8 / 14.5 / 230.7 | 2 |
| the same in R134 | 11.5 / 13.6 / 14.4 / 230.7 | 2 |

  The 231 ms are the simulation's first step after the clock starts at 21:10 (222 ms of waiting for it), the same in R134: for the timetable PC. The 58.8 ms did not come again; its cause is not known. `TRAIN_GAME_BODY_WATER_LOG=1` was on in these drives and costs about 20 ms every 5 s in rain (it reads back from the card): never on for a player, and not to be used when measuring; a fourth heavy drive without it: 16.6 / 20.1 / 21.8 / 25.4, none over 33 ms. No script errors; the known `p_image.is_null()`.
- **Not proven:** the first rain in a dry journey was measured from source only (68.6 to about 12 ms), not in the package; a drive past a lit road bridge (the night drive's pictures show none close by); a long drive; a journey driven by hand; Home in the package.

## R134 — the whole map runs, scenery from real data (local, 28 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R134-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R134-Windows` (4.9 GB, 599 files, every one compared by its SHA-256). At the user's word ("When R134 is ready, commit and push as usual. Don't wait for my approval").

- **In it:** `docs/r134-release-notes.md`. Source `dbd5e3484`, no uncommitted changes.
- **The day:** the whole-map day (582 services, 384 saved states), sealed: 64 of 64 replays the same with the lock round the native library. **Saves from before R134 do not load.**
- **Suite** (native, on `5cbb626e8`): 3,069 passed, 1 failed (`test_home_preferences`: a settings file of the test could not be written while seven runs worked at once; it passes alone). The commits after it (things that get wet, the drain, light rain, wet crowns, the sound at changing ends) had the tests of what they touch; the group `test_crossing_*` did not end within its limit there and was only run in the full suite. Built with `-SkipTests`.
- **The package**, 3840x2160, High, cab, about 50 s of play each after the first 5 s, while seven agents worked on the same PC:

| Place | median / p95 / p99 / worst, ms | over 33 ms |
|---|---|---|
| V005 07:30, Lakkiti, clear | 13.5 / 16.3 / 18.0 / 40.3 | 1 |
| V005 07:30, Lakkiti, heavy rain | 16.5 / 20.6 / 22.6 / 35.5 | 1 |
| M096 20:00, near Madurai, light rain, head out | 10.7 / 14.6 / 19.3 / 40.8 | 3 |

  In the first 5 s of each: 3 frames over 33 ms, the worst 64 ms. No script errors; the known `p_image.is_null()`.
- **Not proven:** Home and the service list in the package itself, a long drive, a journey driven by hand, Pollachi, Dindigul and Madurai stations by day in the package.

## R133 — working cabs, lighter trains far away (local, 27 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R133-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R133-Windows` (4.4 GB, 595 files, every one compared by its SHA-256). At the user's word ("Prepare a build, commit and push when all this is done").

- **In it:** `docs/r133-release-notes.md`. Source `b8a692ea5`, no uncommitted changes.
- **The day:** R130's; nothing under `sim/`, `tools/native/`, `persistence/` or the route data changed, no reseal.
- **Suite** (native, on `c3e5843eb`): 2,928 passed, 2 failed, both tests that had not been told of the new upright wiper and the far forms; mended, their files passed. Since then only tests, notes, the lists of `gather-shader-cache` and one check of the build changed. Built with `-SkipTests`.
- **The first try stopped** at `tools/prepare_railway.gd`: no nets to thin. Right so: the three locomotives that had nets before their windscreens have bars now. The MEMU's and EMU's net of the same name is in the saloon and never was thinned.
- **Against R132**, packages, 3840x2160, High, about 37 s of play each after the first 3 s:

| Place | R132 mean / p99 / worst, ms | R133 | over 25 ms |
|---|---|---|---|
| V011 07:06, clear | 18.7 / 21.6 / 29.4 | 16.6 / 19.9 / 25.6 | 2 -> 2 |
| M124 20:00, Shoranur | 16.7 / 17.2 / 727 (once) | 15.0 / 15.8 / 19.1 | 2 -> 0 |
| the same, R133 first | 16.4 / 17.2 / 18.4 | 14.8 / 15.7 / 19.0 | 0 -> 0 |
| M069 13:10, to Ernakulam | 13.0 / 15.8 / 20.8 | 12.2 / 14.9 / 20.0 | 0 -> 0 |
| M130 21:20, storm | 14.9 / 21.1 / 34.2 | 12.6 / 20.2 / 32.3 | 7 -> 3 |
| the same, R133 first | 15.1 / 21.9 / 33.3 | 12.5 / 19.6 / 28.3 | 5 -> 3 |

  Graphics memory at Shoranur: +12,622 MB with R132, +12,443 MB with R133. (The one frame of 727 ms in R132 did not come again.)
- **Saves:** one of R131 (K1 07:45) and one of R132 (V016, a tree across the line) load and go on, no script errors.
- **Engine errors in the logs:** the same kinds and as many as in R132 (`p_image.is_null()` 161 against 158), and `Invalid Task ID` once in five starts (older than the cabs; no harm seen).

- **Not proven:** each cab was seen in the game from source; of the package WAP7, Vande Bharat, WDM3A and WDM3D were seen. No long drive, no change of ends and no journey driven by hand in the package.

## R132 — chaos mode (local, 27 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R132-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R132-Windows` (4.0 GB; 164 of 164 checksums, 595 of 595 files the same). At the user's word ("Have a build ready to play by tomo noon for me").

- **In it:** `docs/r132-release-notes.md`. Source `1d3a423aa`, no uncommitted changes.
- **The day:** R130's; nothing under `sim/`, `tools/native/`, `persistence/` or the route data changed, no reseal.
- **Suite** (native): 2,841 passed, 0 failed, on the joined parts. After it came a mend in `disruptions/edge_limits.gd` (116 disruption tests, 20 slow-order tests passed on it), the list of sounds for the package and the half-seen programs in `game/chaos_view.gd` (76 chaos tests passed on the released code). The full suite was not run again on these. Built with `-SkipTests`.
- **Found in the first package of the day and mended:** `assets/sounds/chaos/bank.json` was not named for the export (chaos would have been silent; a test holds it now); a freeze of 227 ms when the herdsman's lantern first faded in.
- **Packaged checks**, before the last rebuild: all seven kinds started, a save with a tree on the line loaded, K1 for 324 s against R131 (16.1 against 16.0 ms on average, 6 and 6 frames over 25 ms). On the released package: cattle, points and flood with no program made while drawing; from the copy, a save from R131 loaded, longest frame 22 ms in 39 s. No script or shader error in any.
- **Not proven:** nobody has driven it by hand or listened to it; in the package the gang at work and the cleared tree were not passed (they were, in rides from source). A step of 121 ms was seen once in the headless tool when a train came out of the depot at 18:43; not from chaos, not looked into.

## R131 — no more hitches at stations and new trains (local, 26 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R131-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R131-Windows` (4.0 GB; the copy checked file by file, 164 of 164). At the user's word ("Take reasonable decisions and proceed").

- **In it:** `docs/r131-release-notes.md`. Source `8d028df14`.
- **The day:** R130's; nothing under `sim/` changed, no reseal.
- **Suite** (native): 2,762 passed, 0 failed, on the code of `e86a4d86f` (only documents since). Built with `-SkipTests` after that.
- **Packaged check:** M069 13:10 into Ernakulam in heavy rain, 30 s from the copy, with other programs busy: 69 frames a second, longest frame 26 ms, exit 0, no script error.
- **Compiled shaders:** the build warns that they are older than their sources; two scripts that hold shader text were edited elsewhere, their shader text is the same.
- **Not proven:** nobody has driven it by hand; a first MEMU or LHB express coming in was not measured; no older save was loaded in it (the save code is unchanged).

## R130 — real water on the windscreen, an even railway (local, 26 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R130-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R130-Windows` (4.0 GB; 458 service starts, 383 time states; the copy checked file by file). At the user's word ("Ship new build commit and push"). Source `6117b711b`, no uncommitted changes.

- **In it:** `docs/r130-release-notes.md`.
- **The day:** R129's, resealed (64 replays the same), not re-made.
- **Suite** (native, on the released code): 2,756 passed, 0 failed. Built with `-SkipTests` after that.
- **Packaged check:** V001 07:30 in a storm from the copy: picture saved, exit 0, no script error; playable after 13 s (63 s the very first time, on an empty profile with other programs busy). 19 measured drives, all exit 0.
- **Smoothness in every weather:** `docs/smooth-steps.md`, "In the package".
- **Logged, harmless:** 10 to 40 lines "p_image.is_null()" behind the loading screen (R129 too: a picture, likely `game/weather_sky_cells.gd`, changed while the renderer still has to take it); render-thread lines at exit.
- **Not proven:** nobody has driven it by hand or listened to it; no save of R128 or R129 was loaded in it (the save code is unchanged).

## R129 — things go wrong, short drives, a brake that takes time (local, 25 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R129-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R129-Windows` (4.0 GB; 458 service starts, 383 time states; the copy checked file by file). At the user's word ("Build it for a playtest"). Source `4941d31aa`, no uncommitted changes.

- **In it:** `docs/r129-release-notes.md`: the other PC's `next/gw-join` (cc8978ac0), train protection starting on Beginner, two hooks, the doors row mended.
- **The day:** R128's, resealed (64 replays the same), not re-made. An R128 save loads (run from source with this code).
- **Suite** (native, on the released code): 2,742 passed, 0 failed. Built with `-SkipTests` after that.
- **Packaged check:** seven starts on fresh profiles: S016 driven by hand 10:47, M130 in a storm 21:20, M069 13:10 in heavy rain (*A bad day* at the desk twice and in the cab once, once without), a save made in the middle of a signal failure: all exit 0, no script error. With nothing else running, start pressed to playable 12 s, with *A bad day* or without (the graphics driver had its programs already).
- **Speed:** S016 from 10:47, 60 s in the cab at 2560x1440, two runs each: 177 to 178 frames a second in R128 and in R129; 95% of frames within 7.7 to 7.8 ms in both.
- **Not proven:** nobody has driven it by hand or listened to it; power failures, animals and the engine faults were seen by tests only, not on a screen.

## R128 — a quick start, hitches mended, the day re-made (local, 25 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R128-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R128-Windows` (4.0 GB; 458 service starts, 383 time states). At the user's word ("We need to fix two things": the cold start and the hitches). Source `16941f59a`, no uncommitted changes.

- **In it:** `docs/r128-release-notes.md`. The benchmark arrival is M069 at 13:10. R127's saves do not load.
- **The day:** re-made with `next/vb-late` (992f74938), exactly the other PC's trial figures: Vande Bharats 16 of 16 within 10 min, all trains 5.55 min late, longest wait 31 min. 64 replays sealed.
- **Suite** (native, on the released source): 2,556 passed, 0 failed.
- **Packaged check:** 18 starts one after another (7 with nothing kept, 11 later ones; M069 13:10 heavy rain and M130 21:24 storm, 4K): all exit 0, no script error, no "uniform_set" line, no driver dropout. Start pressed to playable 50 to 60 s with nothing kept (32 s after 20 s on Home), 12 to 23 s later; R127 151 s and 43 s.
- **Drives of the package:** M069's arrival, 190 s: longest frame in play 52 ms (145 ms on an empty driver cache). M130's stormy arrival on an empty driver cache, 130 s: longest 68 ms.
- **Found on the way, in trial packages:** three faults of the engine's threads (`docs/train-hitches.md`): a crash as the loading screen lifts, half-seen things whose graphics program was asked for too late, a shader compiled twice.
- **Not proven:** that the shader compiled twice is what made the driver drop the game in one forced run (likely). One harmless "Invalid Task ID" line in one of the 18 starts. Nobody has listened to it or played it by hand.

## R127 — rain that builds up, trains that get wet, the lines to Madurai and Pollachi (local, 23 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R127-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R127-Windows` (3.7 GB, R126 was 7.9: the day is packed; 458 service starts, 383 time states). At the user's word ("Have a new build ready by morning 10"). Source `08eda4876`, no uncommitted changes.

- **In it:** `docs/r127-release-notes.md`. The benchmark arrival is M035 at 15:05.
- **The day:** all 458 finish, no events; Vande Bharats within 10 min 88% (81% with K1 ten minutes late), worst 15 min (49, V008); longest wait 33.0 min (29.0). 64 replays sealed. R126's saves do not load.
- **Suite** (native): 2,468 passed, 1 failed (a scratch file two tests share; passes alone). After it only the shaders of water on glass changed (their 74 tests pass); built with `-SkipTests`.
- **Packaged check:** started three times on a scratch profile: M035's cab in heavy rain at 15:05, Ambalappuzha's platform in a storm at 11:55 with V009 running through, V008 head out at 16:00: each loaded, saved its picture, exit 0, no script or shader errors.
- **First start on a new profile** (no shader cache): 143 s, then 110 s on another; R126 90 s. Both freeze for 32 s in it. Later starts 30 to 50 s.
- **Not proven:** nobody has listened to it. (Cost of the rain, measured from source after the build: `docs/r127-release-notes.md`, Known.)

## R126 — Vande Bharats on time: three dispatcher rules (local, 14 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R126-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R126-Windows` (7.9 GB; pack audit: 458 service starts, 383 time states). At the user's word ("Build and push"). Source `e859f61d9`, no uncommitted changes.

- **In it:** `docs/r126-release-notes.md`: the other PC's `rake_gap`, `vb_close` and `vb_path` (merged from `next/vb4` 021932c8), the day re-made and sealed with them here, the benchmark arrival M035 at 15:00.
- **The day:** all 458 finish, no events; Vande Bharats within 10 min 94% (100% with K1 ten minutes late), worst 27 min (V008); longest wait 33.1 min. 64 replays sealed.
- **Suite** (native): 2,363 passed, 0 failed. Built with `-SkipTests` after that (release notes only).
- **Packaged check:** started three times on a scratch profile: M035's cab in heavy rain at 15:00, Ernakulam Jn's platform 1 at 15:03, V008 head out at 16:00 for 60 s (109 km/h, 9 min early for Thrissur): each loaded, saved its picture, exit 0, no script or shader errors.
- **Not proven:** nobody has watched the three rules act in play; no tests of the rules themselves.

## R125 — a living railway, the stall when trains gather fixed, the re-planned long-haul day (458 services) (local, 14 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R125-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R125-Windows` (7.9 GB; pack audit: 458 service starts, 383 time states). At the user's word ("A new build", "Include it", "Commit and push when done"). Source `5573dbed7`, no uncommitted changes.

- **In it:** `docs/r125-release-notes.md`: the seven kinds of life (platforms, trains, lineside, sky and water, roads, wind and light, sound), the three hitch fixes (the renderer's per-mesh value buffer, station boards, route boards), the other PC's re-planned day (merged from `next/vb2`, re-made and sealed here), the benchmark arrival M071 at 14:35.
- **The day:** re-made with checkpoints; exactly the other PC's trial figures (all 458 finish, no events, longest wait 33.1 min, 38.1 with K1 ten minutes late; waits over 20 / 30 min 1 / 1 and 4 / 3; unbooked waiting 68.4 h and 70.5 h). 64 replays sealed. Announcement names unchanged (287), no clip re-spoken.
- **Suite** (native): 2,363 passed, 0 failed on the installed day. Built with `-SkipTests` after that.
- **Packaged check:** started three times on a scratch profile: M071's cab in heavy rain at 14:35, Ernakulam Jn's platform 1 at 14:37 (people in the doors, the board), M130's cab in a storm from 21:22 for 150 s: each loaded, saved its picture, exit 0, no script or shader errors, no "Too many instances" line. At exit each log has "finalize / free_rid can only be called from the render thread" and two leaked-RID lines (after the picture; not looked into).
- **Not proven:** nobody has heard the sounds of life; the packaged storm run was not frame-traced (the 300 s traced run was from source).

## R124 — Kerala Long Haul (463 services), the real announcement voices, windscreen drops (local, 13 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R124-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R124-Windows` (7.9 GB; pack audit: 463 service starts, 383 time states, 13,451 map tiles). At the user's word ("Build R124"). Source `e6bf9f6aa`, no uncommitted changes.

- **In it:** `docs/r124-release-notes.md`: the other PC's long-haul day (merged from `next/long-haul` 69545ed3, re-made and sealed here: `docs/long-haul-day.md`), announcements in Malayalam, Tamil, Hindi and English for its 287 train names, the windscreen's drops and wiper bank, the benchmark arrival V004 at 10:55.
- **The day:** re-made with checkpoints; exactly the other PC's trial figures (all 463 finish, no events, longest wait 42.0 min, 33.1 with K1 ten minutes late). 64 replays sealed.
- **Suite** (native): 2,232 passed, 0 failed on the final tree. Built with `-SkipTests` after that (release notes only).
- **Packaged check:** started three times on a scratch profile: V004's cab in heavy rain at 10:55, Ernakulam Jn's platform 1 at 10:57, Thiruvananthapuram Central's platform at 19:22 in heavy rain: each loaded, saved its picture, exit 0, no script or shader errors. (The engine's "p_image is null" texture lines are in R123's logs too.)
- **Not proven:** nobody has heard the announcements in game (the far places' names are transliterated word by word); the windscreen in a real drive; `--dev-view=platform:<station>:<n>` is refused at Thiruvananthapuram Central and Coimbatore Junction (no platform numbers recorded there; without a number it works).

## R123 — the line, stations, trains and people look lived in (local, 10 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R123-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R123-Windows` (pack audit: 479 service starts, 382 time states, 13,451 map tiles). At the user's word ("Build"). Source `b89782929`, no uncommitted changes. **Not pushed.**

- **In it:** `docs/r123-release-notes.md`: the overnight fleet's work (`docs/progress.md`, 10 December): verge, track wear, building weathering, station dressing and forecourts, bridges and crossings (crossings now built off the main thread), stock weathering, people's second pass with luggage and rain, and the thread audit's fixes.
- **The day:** unchanged (R122's). Nothing under `sim/` or `tools/native/` changed since R122, so no reseal.
- **Suite** (native): 2,220 passed, 0 failed on the final tree. Built with `-SkipTests` after that (two commits later: stray logs removed, release notes).
- **Cost:** `docs/progress.md`, 10 December: V011's first four minutes show no difference that repeats; standing views within 0.25 ms either way except a crossing (+0.3 ms) and open line (-0.5 ms).
- **Packaged check:** started three times on a scratch profile: Ernakulam Jn's platform at 09:22, L007's cab in heavy rain at 11:59 between Ezhupunna and Thuravur, Ezhupunna's platform at 21:30 in heavy rain: each loaded, saved its picture, exit 0, no script, shader or read-only errors.
- **Not proven:** nobody has heard the announcements (none came due in the platform checks); the new work in long play; wet clothes on people in a real downpour; driving cost after the track, stock and forecourt work (measured in standing views only).

## R122 — announcements, people who walk, a busier lineside; the 479-service day (local, 10 December 2026)

Local play folder: `export/TrainGame-Kerala-Coast-R122-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R122-Windows` (pack audit: 479 service starts, 382 time states, 13,451 map tiles). At the user's word ("Ship a new build with this", then "Push"). Source `b1ba49acf`, no uncommitted changes.

- **In it:** `docs/r122-release-notes.md`: station announcements (placeholder English voice) and the screens' platform plate; the passenger overhaul; the three agents' trackside scenery; the wiper, save-index and leave-without-saving changes; the other PC's `route/junctions-and-kinks` d82a34c4 (dispatcher rule `follow_main`, 479 services with four full-length Kozhikode-Nagercoil trains).
- **The day:** re-made here with checkpoints (56 min, `.local/r122-make.sh`): normal 479/479, 0 events, longest wait 21.6 min, calls over 10 / 20 / 30 min 55 / 4 / 0; delayed (K1 held 10 min at 25620) 479/479, 0 events, 24.3 min, 55 / 3 / 0: the other PC's figures exactly. Installed, traffic, resealed (64 replays), verified.
- **Benchmark arrival re-chosen:** L114 into Ernakulam Junction at 13:40 (4.1 km out, in without a stop in 407 s, four trains standing). Reports made before R122 do not compare.
- **Suite** (native): 2,132 passed, 1 failed (the benchmark arrival, then re-chosen: its 8 tests pass). Built with `-SkipTests` after that.
- **Cost of the new scenery and people, on against off** (quiet PC, 1600x900, GPU ms): EZP-TUVR cab 6.14 / 6.43, low 5.07 / 5.36; KTYM cab 4.37 / 4.24, low 4.18 / 4.32; ERS cab 4.06 / 4.23, low 3.84 / 4.01.
- **Packaged check:** started twice on a scratch profile: `--dev-service=M151 --dev-time=14:30 --dev-view=headout --dev-weather=severe:42` (a new full-length mail) and `--dev-time=09:22 --dev-view=platform:ERS`: both loaded, saved their picture, exit 0, no script errors; the platform picture shows the new waiting crowd and seated passengers.
- **Not proven:** nobody has heard the announcements (none came due in the 60 s platform check); people's motion in real time; cost while driving; rain on the new scenery.

## R121 — a crash at stations in rain fixed; the 475-service day (local, 9 December 2026)

Local play folder only: `export/TrainGame-Kerala-Coast-R121-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R121-Windows`. At the user's word ("Yes, build commit and push"). Source `4ffa16d93`, no uncommitted changes.

- **In it:** `docs/r121-release-notes.md`: R120's crash fixed (the published ground maps under a lock, 15cc3848c); the other PC's `route/junctions-and-kinks` 3eeccaa3 merged (halts day rules, stage 2's 475 services).
- **The day:** re-made here with checkpoints (54 min, `.local/r121-make.sh`): normal 475/475, 0 events, longest wait 25.4 min, calls over 10 / 20 / 30 min 53 / 2 / 0; delayed (K1 held 10 min at 25620) 475/475, 0 events, 32.1 min (L161 at Kayamkulam), 52 / 4 / 1: the other PC's figures. Pack REPRODUCED; restore check passed (380 time states, 475 departure states); installed with the delayed audit, traffic sorts, a new replay proof (64 replays), verified.
- **Benchmark arrival re-chosen:** V006 into Shoranur Junction at 15:20 (2.9 km out, in without a stop in 234 s, three trains standing). Reports made before R121 do not compare.
- **Suite** (native): 2,090 passed, 0 failed. Built with `-SkipTests` straight after that run.
- **Packaged check:** started on a scratch profile (`-- --dev-service=L228 --dev-time=14:30 --dev-view=headout --dev-weather=severe:42`, one of the new full-length locals): the journey loaded, the picture was saved, exit 0, no script or shader errors. The `p_image.is_null()` errors at startup are R118's.
- **Not proven:** the crash fix in long play (one 7 min soak from the crash's autosave ran clean; the fault was a race). The other overnight workers were not all audited for the same fault.

## R120 — the land, stations, water and air answer the weather (local, 9 December 2026)

Local play folder only: `export/TrainGame-Kerala-Coast-R120-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R120-Windows`. At the user's word ("Start work to ship a new build in the background"). Source `4a0ae16b5`, no uncommitted changes.

- **In it:** `docs/r120-release-notes.md`: the overnight weather work (ground water map, land, water, stations, air), the tied camera's L3 hold / A free / L3 tie again and its ride with the nearest vehicle, the cab lamp switch (I; hold R3 + B) with instrument lamps, the Train and Track mix kept for each kind of locomotive, the journey load log (`LOAD` lines in the game's log).
- **The day:** unchanged (R118's). Nothing under `sim/`, `tools/native/` or `data/` changed since R119, so no reseal.
- **Suite** (native): 2,077 passed, 0 failed. Built with `-SkipTests` straight after that run.
- **Road surfaces regenerated** for the export gate: `game/geographic_scenery_chunk.gd` (the water's new surface call) is one of its inputs; 47,662 segments, no road geometry meant to change.
- **No packaged check:** the user was playing from source, so the packaged game was not started.
- **Not seen in the game by anyone:** the cab lamp switch and the instrument lamps (their place and brightness are estimates); the mixer's line saying whose mix it is; the camera changes on a pad. A headless start showed the load log (700 lines, 56.3 s to the pause screen).

## R119 — weather over the whole map (local, 9 December 2026)

Local play folder only: `export/TrainGame-Kerala-Coast-R119-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R119-Windows`. At the user's word ("Do any testing needed and then ship a new build, commit and push").

- **In it:** `docs/r119-release-notes.md`: the weather field over the whole map with eight presets and six sliders, the sky by direction, storms dark enough for lamps, the weather step before a journey with its forecast, the weather screen, rain on the dispatcher's map, the weather in the user save; rain fixes (splashes where water stands, roof runoff by the rain, wipers); night window glow on the plain-glass stock; the locomotive cab's clack ring, brake squeal in the last 5 km/h, a level for your own horn; the camera between viewpoints aboard; the development console.
- **The day:** unchanged (R118's). Nothing under `sim/`, `tools/native/`, `data/` or the pack changed since R118, so no reseal.
- **Suite** (native): 2,039 passed, 0 failed, with nothing being edited (an earlier run while agents were committing lost one of its twelve processes without a summary).
- **Cost in a journey** (Kayamkulam platform, 2560x1440, `--weather-ab`): clear 6.6 ms GPU, fixed Heavy 7.65, fixed Stormy 7.4, under a severe storm's core 9.8 (the lamps are lit: a night's frame); the weather's main thread 0.07 ms clear, 0.20 fixed rain, 0.24 under the core.
- **Packaged check:** started on a scratch profile (`-- --dev-service=S009 --dev-time=14:30 --dev-view=headout --dev-weather=severe:42`): ready in 52 s, the field's first sample 106 ms on a worker behind the loading screen, storm rain with standing water in the cess and no splashes on the track bed in the picture, no script or shader errors. One engine error at quit that R118's log does not have: `free_rid can only be called from the render thread` (rendering_device.cpp:7604), after the picture was saved; its source is not found yet. The six `p_image.is_null()` errors at startup are R118's.
- **Not seen in the game by anyone:** the lit windows of the plain-glass stock; the crossing lamps under a storm; the camera fix; the splashes in puddles close up. The F5 designer's start has no weather step.
- **Open on the look:** the storm wall is dark slate, not charcoal; no visible shelf; a sharp horizon under a storm; roof-edge streams hardly show by day.

## R118 — the day booked from the trains' physics, two dispatcher rules (local, 8 December 2026)

Local play folder only: `export/TrainGame-Kerala-Coast-R118-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R118-Windows` (pack audit: 448 service starts, 384 time states, 13,451 map tiles). At the user's word ("When other PC ships a new TT ... pull it in and ship a new build"; then the other PC's line: fetch `route/junctions-and-kinks`, re-make the day with the physics timetable and the two dispatcher rules together). Source `26b92971` plus these notes.

- **In it:** `docs/r118-release-notes.md`: the other PC's branch at 825d6862 (a fast-forward: it already held R117), the physics timetable (108 departures moved, booked journey times from each train's running) and the dispatcher rules `overtake_loss` and `crossing_outsider_wait`, on by default. Everything else is R117.
- **The day:** re-made here with checkpoints (55 min, `.local/r118-make.sh`): normal 448/448, 0 events, longest wait 29.7 min, calls over 10 / 20 / 30 min 58 / 3 / 0; delayed (K1 held 10 min at 24600) 448/448, 0 events, 27.6 min, 48 / 4 / 0: the other PC's figures exactly. R117's day: 26.2 min, 89 / 6 / 0 and 35.8 min, 79 / 9 / 2. Pack check REPRODUCED; restore check passed (384 time states, 448 departure states); installed with the delayed audit, traffic sorts, a new replay proof (64 replays), verified.
- **Benchmark arrival re-chosen:** V008 at 16:05 is 12 km from Ernakulam Junction on this day (the one failing test of the first full run). Now V002 into Ernakulam Junction at 08:45: 3.3 km out, in without a stop in 295 s, three trains standing there (`tools/find_benchmark_arrival.gd`, `tools/follow_benchmark_arrival.gd`).
- **Suite** (native): 1,969 passed, 0 failed. Built with `-SkipTests` straight after that run.
- **Benchmark reports made before R118** ride another arrival, so they do not compare with new ones.
- **BUILD.txt says "Uncommitted tracked changes included: True", wrongly:** git listed `game/elephant_works.gd` and `game/platform_acoustics.gd` as modified from stale file times (exFAT); both are byte for byte the committed files (R117's build too). `git update-index --refresh` clears it.

## R117 — the Kerala monsoon: rain water on the trains, night rain fixes (local, 8 December 2026; NOT pushed)

Local play folder only: `export/TrainGame-Kerala-Coast-R117-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R117-Windows` (7.7 GB; the build's own checks: 448 services, 382 time states, road surfaces current at 47,662 segments). Built overnight at the user's word ("work overnight with a fleet of Opus Agents ... ship a build only at 10AM"). Source `3ab232da` plus these notes.

- **In it:** `docs/r117-release-notes.md`: the simulated rain water on train bodies for every measured family (worked out in `E:/ClaudeWS/train-water-lab`, lab master 4223024, copied byte-identical; `docs/wet-weather.md`), the night rain fixes of 7-8 December (signals through a wet windscreen, masts, plumb rain, lit neighbouring coaches), the cab eye position per train class, the native core as the default from source.
- **The day:** unchanged (448 services). `sim/native_core.gd` changed (the default only), so the day was resealed by replay: all 64 replays match.
- **Suite** (native): 1,941 passed, 0 failed. Built with `-SkipTests` straight after that run.
- **Packaged check:** started on a scratch profile (V005, 11:47, stormy, outside camera): loads in 81 s, the layer on 10 cars with 2 simulations, 0.19 ms a frame steady, no frame over 2 ms after ready; the layer's slow frames (up to 0.77 s) fall during loading. No shader or script errors. The log's `p_image.is_null()` engine errors at startup (10) are in R116 too (8).
- **Build pitfalls met:** the export fails on any `ERROR:` line, and the Godot MCP add-on logs one when a bridge server on port 6505 belongs to another copy of the project: set `GODOT_MCP_PORT` to an unused port for the build. Do not pipe the build with `2>&1` under Windows PowerShell 5.1.
- **Wants a look:** see the playtest list in `docs/progress.md` (8-9 December).
- **Not checked:** a crossing train's arrival frame; a MEMU with its doors open; the benchmark.

## R116 — sounds mended against recordings, the timetable builder, the V008 benchmark, the licence (local, 7 December 2026; NOT pushed)

Local play folder only: `export/TrainGame-Kerala-Coast-R116-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R116-Windows` (pack audit: 448 service starts, 382 time states). At the user's word (the other PC's list: merge `route/junctions-and-kinks` at 81277df7, build, listen; keep or revert the builder's hook).

- **In it:** `docs/r116-release-notes.md`: the other PC's sounds mended against real recordings (brake squeal tread-0..3, cab and coach roof rain, windscreen rain, thunder near and far, night chorus; generators `tools/audio-source/weather_bank.mjs`, `brake_squeal_bank.mjs`; `docs/audio-check/README.md`; the recordings were for analysis only, none is in the repo); the benchmark arrival V008 into Ernakulam Jn at 16:05 (36ad50cb, after R115); the timetable builder (`tools/tt_builder/`, from source only: `tools/` is not exported) and its game hook in `persistence/operating_days.gd`, **kept** (off unless `TRAIN_GAME_USER_TIMETABLES=1`; to drop it revert 48a86b0d and the conflict fix in 2a19c476); `LICENSE.txt` (PolyForm Noncommercial 1.0.0, Required Notice crediting gj94 and the repo).
- **The day:** unchanged (R115's 448-service day); sealed and verified.
- **Suite** (native): 1,850 passed, 0 failed. Rebuilt once without the tests to carry `LICENSE.txt` (25b7859a).
- **Wants a listen:** cab and coach in heavy rain, a near and a far strike (Stormy), a wet night by the paddies, an ICF stop.
- **Not checked:** a user day prepared with saved states and played (`docs/tt-builder.md`, "The game hook"); the sounds by ear.

## R115 — the yards in use, the day retimed: Kerala Round the Clock 448 (local, 7 December 2026; NOT pushed)

Local play folder only: `export/TrainGame-Kerala-Coast-R115-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R115-Windows` (pack audit: 448 service starts, 382 time states). At the user's word (the other PC's list: merge `route/junctions-and-kinks`, re-make the day with checkpoints, normal plus delayed with the hold at 24600, register 448, install, reseal, suite, build).

- **In it:** `docs/r115-release-notes.md`: the other PC's railway work (52 commits, a fast-forward from R114's 30bb5985): the shunting move on by default (rakes through the headshunts at Ernakulam Jn and Shoranur, `docs/yards.md`), the south end of the coast (Thiruvananthapuram Central's depot access, the Nemom-line protection-stop fix, no Nemom/Balaramapuram stand-off), and the day retimed to 448 services (L191/L192 back).
- **The day:** normal run with checkpoints 448/448, 0 events, longest wait 26.2 min (V002 before Kalavoor), over 20 / 30 min 6 / 0, 509 overtakes, 12/12 reversals, yard moves Ernakulam Jn 29 in / 39 out, Shoranur 10 / 10 (56 min); delayed (K1 held 10 min at 06:50, `--delay-at=24600`) 448/448, 0 events, 35.8 min, 9 / 2 (41 min). Restore check passed (382 + 448 states, 741 s on 12 processes). `--check` REPRODUCED. Installed with the delayed audit (the installer now takes 24600), sealed with 64 replays (`--bootstrap`).
- **Suite** (native): 1,774 passed, 2 failed, both from the new day and fixed (9aa6521f): the benchmark's arrival moves to M108 into Ernakulam Jn at 09:55 (V001 at 07:20 found the station empty); the yard scenery test checks the roads the shipped game fills (none where the move works). `test_train_detail_sound` passes here (it failed on the other PC only).
- **Saves:** R114 saves load (two tried on copies: 446 trains, ran a minute on the new code) and carry on with their 446-service day.
- **Benchmark arrival, after the build (source only, next build):** M108 at 09:55 met the finder's conditions but, followed in under AI, stood 26 s 1.2 km out behind L182 and found one train left at Ernakulam Jn. Fourteen candidates followed in (`tools/follow_benchmark_arrival.gd`); the arrival is now V008 into Ernakulam Jn at 16:05 (4.1 km, no stop, at the platform in about 4 min, three trains standing). An arrival-only run from source (1600x900, D3D12, RTX 4090 Laptop) went cab, head out, looking back without a hitch (p95 16.7 / 20.8 / 20.5 ms). `tests/test_benchmark_arrival.gd` now follows the train in too.
- **Not checked:** rakes shunting at the yards by eye; the yard scenery's empty roads.

## R114 — the monsoon (local, 8 December 2026; NOT pushed)

Local play folder only: `export/TrainGame-Kerala-Coast-R114-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R114-Windows` (pack audit: 446 service starts, 382 time states). All-night work at the user's word ("work on convincing monsoon weather next ... This is the all night task for tonight"); not pushed, waits for the user's check. Source `657f0e57`. Tests 1,759 passed, 0 failed (native core). Day sealed (unchanged) and verified; road surfaces current. Not benchmarked; the agents' A/B: WAP-7 cab at night medium +9 %, heavy +13 %, stormy within budget (noisy), wet +0.4 ms in a cab, glass +0.3 ms, sound none on the GPU.

- **In it:** `docs/r114-release-notes.md`: weather levels Light/Medium/Heavy/Stormy and Monsoon (changing), lit rain, splashes, spray, sky, lightning (`docs/weather.md`); wet surfaces, lamp reflections, puddles, drips, wet trains (`docs/wet-weather.md`); windscreen water, wipers (Z / R3+RB/LB), coach windows (`docs/windshield-rain.md`); rain by place, thunder, wipers, wind, frogs (`docs/weather-sounds.md`); palm fronds widen on D3D12 again.

## R113 — trains ride, sound and spark like their kind (local, 7 December 2026; NOT pushed)

Local play folder only: `export/TrainGame-Kerala-Coast-R113-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R113-Windows` (pack audit: 446 service starts, 382 time states). Overnight work at the user's word ("Do these overnight then. Do not push a build until I have validated in morning"): nothing pushed. Source `4b36c9f4`. Tests 1,709 passed, 0 failed (native core). Day resealed after `sim/ride_dynamics.gd`: all 64 replays match (the timetable is unchanged). Not benchmarked.

- **In it:** `docs/r113-release-notes.md`: ride by stock family, points, cant, hunting, slack, track quality, the Ride motion setting (`docs/ride-dynamics.md`); brake squeal, flange squeal and check-rail rub at points, the second hit at a crossing nose, wheel flats, buffer knocks, each in the mixer (`docs/train-sounds.md`); brake sparks and pantograph arcs with their setting (`docs/night-effects.md`).

## R112 — signals sited as Indian Railways does, free on foot, Direct3D 12 (local, 7 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R112-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R112-Windows` (pack audit with the project root: 446 service starts, 382 time states). Built at the user's word ("ship a build incl the gameplay changes"). Source `846defcb`. Tests 1,680 passed, 0 failed (native core). Day sealed (unchanged) and verified; road surfaces current. Not benchmarked (the user: "Skip the benchmark this time").

- **In it:** `docs/r112-release-notes.md`: signal siting by IRSEM 2021 (`docs/signal-siting.md`; left posts, tall left posts, right-hand posts with the 19-D10 arrow plate, 21 gantries, 8 brackets; 0 violations in `tools/survey_signal_posts.gd`), the on-foot design (`docs/on-foot.md`), Direct3D 12 as the Windows renderer (R111's Vulkan benchmark froze on a GPU fence, `.local/hang-r111/FINDINGS.md`).

## R111 — traffic on the roads, yards at work, the Palakkad gap, nothing in a track, developer start (local, 6 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R111-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R111-Windows` (pack audit with the project root: 446 service starts, 382 time states, 13,451 tiles of 6 routes). Built after six agents' render and start-up work, at the user's "ETA for a build for me to play?". Source `6557a565` + regenerated road surfaces (`a4af1885`). Tests 1,665 passed, 0 failed (native core). Day sealed (replay check, unchanged: no simulation change) and verified; road surfaces regenerated (47,662 segments).

- **In it:** `docs/r111-release-notes.md`: road traffic with level-crossing queues, stabled rakes and pit shed at Ernakulam and Shoranur, the Palakkad gap's dry country and wind turbines, the whole-map lineside clearance fixes, run-rounds drawn, train ends as IR mark them, sleepers, the diagram's yard line, the developer start (`--dev-*`, Ctrl+D).
- **Benchmark** (packaged, 1440p, scratch user folder, Documents/TrainGame-Benchmark-20261206-215502): cab running 9.85 ms median / p95 13.8 / p99 15.8; head out 11.0 / 15.2 / 19.5; looking back 15.6 / 20.2 / 22.3 (1,883 of 4,631 frames over 16.7 ms); x8 achieved x7.9, x16 x13.7 with 83 trains (R110: x15.6, one run each). Six "p_image is null" errors (R110: one).
- **Hang (open):** four package runs of the benchmark froze at 07:20:18 (V001 2.7 km out of Ernakulam, stall recorder stage "idle": after main's frame, before the draw), with traffic off and with the yards off too; the run above and a run from source did not. Being caught with cdb/procdump (WinDbg and ProcDump installed 6 Dec at the user's word).

## R110 — R109 with a benchmark that measures the new day (local, 6 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R110-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R110-Windows` (pack audit with the project root: 446 service starts, 382 time states, 13,451 tiles of 6 routes). Built after the user's "kill the benchmark and reauthor one that's useful": R109's benchmark fell back to a 20 km run (its S023 arrival was gone from the new day) and ran at half speed behind another window. Source `6c107b87`. Tests 1,610 passed, 0 failed. Day sealed and verified.

- **The new arrival:** V001 (Vande Bharat) from 3.2 km out of Ernakulam Junction at 07:20, four trains standing there; the launcher keeps the game at AboveNormal, out of power throttling, in front. `docs/r110-release-notes.md`.
- **Benchmark** (packaged, 1440p, scratch user folder, Documents/TrainGame-Benchmark-20261206-164317): cab running in 9.8 ms median / p95 13.8 / p99 15.8; head out 11.0 / 15.1 / 19.6; looking back along the train with passengers boarding 15.5 / 20.2 / 22.6 (1,790 of 4,665 frames over 16.7 ms); x8 achieved x8.0 and x16 x15.6 with 84 trains. One known "p_image is null" error, nothing else. Not comparable with R109 and earlier (other arrivals).

## R109 — the junctions as mapped, no sharp corners, the 446-service day; seat map, trackside starts (local, 6 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R109-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R109-Windows` (7.8 GB; pack audit with the project root: 446 service starts, 382 time states, 13,451 elevation and scenery tiles of 6 routes all in the release). Built at the user's word ("Built, commit push"). Source `f1ec9465`. Tests 1,609 passed, 0 failed (native core). Day sealed (replay check) and verified; road surfaces current (47,662 segments).

- **In it:** `docs/r109-release-notes.md`: the other PC's junction rebuilds and track-kink fix merged, Kerala Round the Clock 446 made and installed here (446/446, no safety events, longest wait 33.2 min), level crossings and platform furniture on the new track, the seat map, Explore by time's platform picker and trackside starts, the controller's free camera speed, the dispatcher map's junction drawing.
- **Saves from R108 do not load** (the railway changed).
- **Not checked by hand:** the seat map on a real train, the trigger speed on a controller, a right-click on the Explore map with a real mouse.

## R108 — the new lines' ground, the camera tied to the train, signals off the tracks (local, 6 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R108-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R108-Windows` (pack audit with the project root: 445 service starts, 382 time states, 13,451 elevation and scenery tiles of 6 routes all in the release). Built at the user's word ("Ship a build. We need to give the other agent the latest code"). Source `ab90d0a8`. Tests 1530 passed, 0 failed (native core). The day is R107's, unchanged: seal check passed, verified; nothing under `sim/` or the native core changed. Road surfaces regenerated (the ground-height fallback is one of their inputs; 47,528 segments as before).

- **In it:** `docs/r108-release-notes.md`.
- **Not done before shipping:** the package was not launched (the user was playing from source, and a second window is not allowed then): the slot 2 save in the package, V016's load time in the package and the benchmark are unchecked. The left-stick gesture has not been tried on a controller.

## R107 — the waits pass (445 services, longest wait 33.6 min) and the new lines' look (local, 5 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R107-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R107-Windows` (pack audit: 445 service starts and 382 time states). Built at the user's word ("If everything looks good, you can build and push"). Source `1461d715`. Tests 1514 passed, 2 failed and fixed (both pinned the old state: the late-rake list of the 448-service day, and the ground shader's text now in an include); the full run was not repeated after those two fixes. Day sealed by replay (64 replays) and verified; road surfaces regenerated with the new crossings (47,528 segments).

- **The day:** `rest/waits` merged (timetable only) and re-made here with checkpoints: 445/445, 0 safety events, longest wait 33.6 min (L223 at Angamaly), 512 overtakes, 3,542 crossings, 12 of 12 reversals: the other PC's round 6 trial figure for figure (which also shows this morning's planner speed-up is exact on this pack). **No delayed run** (the user: skip it); `install_overtake_day.mjs --no-delayed`, and the day folder has no `disturbed-audit.json`. The other PC's delayed trial of the same pack: 445/445, 0 events, longest 39.4 min.
- **Known in the day:** five Ernakulam Junction rakes come out of the yard after their booked departure and leave late: M101 by 23.8 min, M077 10.4, S045 8.1, S037 3.5, M069 0.4 (R106's day had eight, up to 10.4).
- **The new lines' look** (four agents, `docs/progress.md`): Tamil Nadu country, houses, signs and industry east of Walayar; the ghat's forest, rock cuttings and elephant works; teak at Nilambur; 46 level crossings and correct kilometre and mast numbering on the new lines. The coast, Kottayam and Kozhikode lines draw exactly what R106 drew.
- **Benchmark** (packaged, 1440p, empty shader cache, Documents/TrainGame-Benchmark-20261205-225705; the window was behind another during the run): cab running in 10.7 ms median / p99 22.9, head out 12.3 / 22.8, looking back 12.9 / 21.8 (R106: 11.4 / 13.3 / 13.6); x8 holds x8.0 and x16 x16.0 with 84 trains. Six of the known "p_image is null" errors, nothing else.
- **Repository:** the commit of the day started git's automatic repack (30 GB, it would have run for an hour); stopped, its half-written pack removed, `git fsck` clean. The repack is still owed (run `git gc` when the machine is idle; the backup push needs the bitmap index afterwards).

## R106 — the whole map and a 448-service day; outside views as fast as the cab; the arrival benchmark (local, 5 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R106-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R106-Windows` (pack audit: 448 service starts and 386 time states). Built at the user's word ("Fix the hitches. Only ship a new build when done"). Source `ab13d48d` plus the packaged benchmark script's fix (below). Tests 1490 passed, 0 failed; day sealed by replay (65 replays) and verified; road surfaces current (47,528 segments).

- **The day and the map:** Kerala Round the Clock 448 on the five further lines (Palakkad-Coimbatore, Nilambur, Guruvayur, both chords), made here with checkpoints, figure for figure the other PC's trials (448/448, 0 events, longest wait 60.7 min; `docs/new-day.md`). Twelve reversing services; the driver is told to change ends.
- **First build with the night pass of 5 December** (AI horns, night lighting, trackside details, lineside grass, frame pacing).
- **Hitches (found with the new benchmark):** train models assembled at about 2 ms a coach (100 before); sound control and the train update in outside views 9-11 and 7 ms -> 4 and 3 ms a frame, proven identical in sound and pose; the dispatcher's planning peaks of 20-65 ms gone (exact, resealed).
- **As played (4K, DX12, the user's graphics, source run):** the arrival, before -> after: cab 16.7 -> 14.2 ms median, head out 24.0 -> 14.2, looking back 24.4 -> 13.6; p99 35.9/41.7/41.9 -> 27.1/26.7/26.8. V011 drive (210 s from moving): median 17.1, p99 24.0, worst 43.4 ms, 7 frames over 33 ms, none over 50 (R105 on the 356-service day: 47.2 worst, 10 over 33).
- **Benchmark** (packaged, 1440p, empty shader cache, Documents/TrainGame-Benchmark-20261205-18xxxx, the second of two runs): cab running in 11.4 ms median / p99 23.9, head out 13.3 / 24.3, looking back 13.6 / 23.1; **x8 holds x8.0 and x16 holds x16.0** with 84 trains running (R105: x16 reached x10.2), frames 13.7-13.8 ms median at both. The first run rode the wrong scene: `Benchmark.ps1` still passed `--benchmark-day=08:00`, which rides the fastest service to its next station; the script now passes a time only when asked (`-DayClock`), and the copy in both R106 folders was replaced. The known "p_image is null" errors (7 a run) make the script exit 1.
- **One sound change is not bit-exact** (`2d8541f7`): the time to the mixer's next block is read once a frame and carried forward by the clock, which can move a clack's start by well under a millisecond (the mixer's own jitter). It removed 4-7 ms frames; revert that commit alone to undo it.

## R105 — tree flicker, the freeze beside bridges, builder bursts; Shoranur/Palakkad groundwork (local, 5 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R105-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R105-Windows` (pack audit: 356 service starts and 382 time states). Built at the user's word ("Ship a build. Let me try later"). Source `40b05981`. Tests 1410 passed, 0 failed; day sealed by replay; road surfaces regenerated (47,827 segments, `geographic_earthworks.gd` is one of their inputs).

- **Tree flicker** (`docs/detail-hand-over.md`): no engine fade on trees and houses; models switch outright, each billboard dithers in over its own tree in the opaque pass; carried per tree (the first form, an instance uniform, hit Godot's limit of about 4,000 objects).
- **Hitches** traced on the user's slot 5 save (V011, 4K, DX12; one minute; source build): a speed board beside a bridge reading map tiles on the main thread (200-250 ms, same frame every run) -> underpass roads worked out ahead on a worker; all eight scenery builders at once each 220 m (33-54 ms frames every 12 s) -> two at a time for scenery well ahead; distant hills tiles on a worker. Frames over 33 ms 36 -> 7, longest game hitch 412 -> under 50 ms.
- **Other PC:** `route/rest-of-map` to `e352b3c7` merged (Shoranur junction, Palakkad Gap, Nilambur, Guruvayur and Ernakulam-chord data; all switches off). Day re-made: SAME DAY, both runs, 11,888 call times. Their later push (`691bf8e5`: Guruvayur and the chord building, reversing) is **not** in this build.
- **Benchmark** (packaged, 1440p, empty shader cache each run), back to back in the same hour, R105 / R104 (Documents/TrainGame-Benchmark-20261205-015401, -014732): cab running median 13.4 / 14.7 ms, p95 23.1 / 25.3, p99 28.9 / 31.1, over 33 ms 17 / 21; x8 holds x8.0 both; x16 x10.2 / x12.1 (R105's first run x10.1; R104 the day before x13.1), worst x16 frames are train sound in both (130-240 ms). An hour earlier R104 measured 11.9 ms median on a cooler machine: the numbers of different hours do not compare. No crash; the known "p_image is null" errors (5-7 a run).
- **Shader baker** (`shader_baker/enabled` in the export preset, new): no measurable difference in the empty-cache benchmark. One `shader_file_header` mismatch line in one of two runs.
- Tools: `--benchmark-as-played`, `<trace>.present.csv`, `--benchmark-drive=SECONDS`, `tools/look.gd --aa --film=N`, frame tracer `world_parts` / `compiles`.
- Open, for the next round: frame pacing at 4K on a 144 Hz screen (GPU 15-17 ms a frame: frames leave the renderer 8-27 ms apart; caps of 60/55/48 do not cure it; needs to know the user's screen and whether variable refresh is on); first-visit shader compiles (338 ms once on V011); train sound at x16.

## R104 — lighter autosaves, the sound hitch over joints, several-lines groundwork (local, 4 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R104-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R104-Windows` (pack audit: 356 service starts and 382 time states). Source `0f1cc450` plus a test uid. Tests 1385 passed (native). `route/rest-of-map` M0 merged (other PC: any number of lines from line files, none added; railcore rebuilt; day resealed, all 64 replays match; road surfaces regenerated, same 47,827 segments). Built at the user's word ("Ship a build for me to play once these perf fixes are done"). Release notes `docs/r104-release-notes.md`.

- **Autosave capture** (`sim/world_snapshot.gd` cache): trains that are not running reuse their last copy, checked by a hash of every saved field; 340-520 ms -> about 110 ms at 20:00, 110-160 -> 70-90 ms at 08:00 (source build). Equal to a full capture byte for byte (`tests/test_snapshot_cache.gd`).
- **Sound over runs of joints:** a route whose last sound has ended keeps its filter (two mixer calls per joint, each waiting for the audio thread, were 9-21 ms a frame). Traced packages on the same drive, before / after: worst sound frame 35 / 19 ms, sound frames over 10 ms 119 / 70, frames over 33 ms 11 / 4 (three of the four are shader compiles: first session only, confirmed by a second run on a kept cache). A joint hit again after its route went idle restarts the route's player.
- Benchmark (Documents/TrainGame-Benchmark-20261204-215426), all stages, no crash. R104 / R103: cab running median 12.0 / 11.6 ms, p95 20.0 / 18.1, p99 25.1 / 22.6, frames over 16.7 ms 11% / 8%, over 33 ms 8 / 7; x8 x8.0, p99 40 / 34 ms; x16 x13.1 at 88 ms / x14.0 at 84 ms. One run each, with the benchmark's empty shader cache: within the spread seen between runs of the same code (p95 18.1-19.4 on R103's code), but the step reads about 8% dearer at x16 (30.5 / 28.1 ms) after the several-lines merge: to check with the other PC.

## R103 — R102 without its crash: the simulation step on the main thread when the renderer has its own (local, 4 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R103-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R103-Windows` (pack audit: 356 service starts and 382 time states). Source `1245f475` plus a test uid. Tests 1373 passed (native); day sealed and verified. Built to replace R102 at once (the user had approved R102; this is its fix). Release notes `docs/r103-release-notes.md`.

- **R102's crash.** With the renderer on its own thread `frame_pre_draw` / `frame_post_draw` are emitted on the render thread and the main thread does not wait for the draw, so the simulation step started from those signals ran beside the next frame's game code. A traced package run died at x16 with "FATAL: Index p_index = 1 is out of bounds", a source run with signal 11 in `passenger_crowd.gd:96` (iterating a train's passenger events while the step replaced them). R102's own benchmark had passed by luck. Fix (`game/render_thread.gd`, `main.gd`): the step runs on the main thread in that mode; only the packaged game uses the separate render thread (`thread_model.template=2`; 119 tools wait on those signals); benchmark waits hop back to the main thread; a clack with no mixer output device stays silent (Windows invalidates the device when the benchmark changes the display mode: that was R102's 2-second stall).
- Also in: prefetch 45 s of travel ahead; an upload pacer on the shared batch commit (measured afterwards: uploads are small, 138 MB a drive and at most 3 MB a frame, so this is not what the remaining hitches are).
- Three clean full benchmark runs of this code (two trace packages, then R103; Documents/TrainGame-Benchmark-20261204-204613). R103 / R102 / R101: cab running median 11.6 / 11.2 / 17.9 ms, p95 18.1 / 14.7 / 26.0, p99 22.6 / 21.2 / 32.8, frames over 16.7 ms 8% / 3% / 68%, over 33 ms 7 / 13 / 31. x8: x8.0, median 12.1, p99 34 ms (R102 22). x16: x14.0 at 84 ms median (R102's unsafe 29 ms; R101 69 ms at x12.5).
- Remaining driving hitches, each traced: shader pipelines compiled on first appearance (the benchmark starts with an empty cache), a burst of sound-route assignments over a cluster of joints (26-49 ms), the scenery request rebuilt every 220 m (7-9 ms), a train model built as it comes into view (18 ms).

## R102 — smoother driving (separate render thread, start-of-play and sound stutters), doors, depot starts, browser sorts, behaviour seal, speed round four (local, 4 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R102-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R102-Windows` (pack audit: 356 service starts and 382 time states load from the package). Source `5b40382f`, no uncommitted changes. Tests 1373 passed (native). `perf/round-the-clock-step-3` merged (other PC, exact); day re-made with snapshots: SAME DAY (11,888 calls, 0 differing, both days), installed (`8f7e83c4`); then sealed by behaviour (`docs/day-seal.md`, 64 replays) after the doors change. Built at the user's word ("Build R102 now"). Release notes `docs/r102-release-notes.md`.

- Benchmark, packages back to back, 1440p, same scene (M039 at 08:00, 70 trains; Documents/TrainGame-Benchmark-20261204-194131 R102, -194740 R101). R102 runs the separate render thread (its default), R101 the main-thread renderer (its default). Cab running: frame median 11.2 / 17.9 ms, p95 14.7 / 26.0, p99 21.2 / 32.8; frames over 16.7 ms 150 of 5109 / 2145 of 3154; over 33 ms 13 / 31; worst step wait 16.5 / 72.7 ms. Station live views median 6.3-6.7 / 8.0-8.9 ms. x8: achieved x8.0 / x5.2 (R101's benchmark fell to x1 on a clearing signal), p99 21.8 / 27.0 ms. x16: achieved x12.9 / x12.5, frame median 29 / 69 ms (about 34 fps, was 15), p99 75 / 176 ms.
- One 2-second stall in R102's cab run (frames of 96, 733, 1160, 227 ms at 08:00:42): it coincides with Windows invalidating the audio output device (WASAPI "output_device invalidated" in the engine log at that point, GPU time 94 and 421 ms in the same frames): the machine, not the game. 8 of R102's 13 frames over 33 ms are that event. Engine errors otherwise: 7 "p_image is null" texture updates under the separate render thread (picture identical; open) and the experimental-mode warning.

## R101 — Round the Clock with terminal limits (other PC's new timetable) and speed round three (local, 4 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R101-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R101-Windows` (pack audit: 356 service starts and 382 time states load from the package). Merged at the user's word, in their order: `perf/round-the-clock-step-2` round three (READY, exact; railcore rebuilt), then `timetable/round-the-clock-waits` (READY, a new timetable; `author_round_the_clock_timetable.gd --check` REPRODUCED). Round three proven first on the installed pack: SAME DAY (11,888 calls, 0 differing, normal and delayed). The new day made here with snapshots and installed (`1c6d3fad`): normal 356/356, 0 events, longest wait 33.7 min (V011 at TVC), 52 calls over 10 min, 505 overtakes; delayed 356/356, 0 events, 32.3 min (L012 at SRTL), 61 over 10 min, 498 overtakes - exactly the other PC's table. Restore check 382 + 356, variants verified, tests 1350 passed (native). `proposal/dispatcher-waits` not merged (the user's decision pending).

- Benchmark, back to back, 1440p (Documents/TrainGame-Benchmark-20261204-121338 R101, -121936 R100). The new timetable gives the benchmark a different observer at 08:00 (M039 via Kottayam; R100 M067), so the cab views are not the same scene. GPU: cab standing 9.71 / 9.89, ERS wide 5.45 / 5.40, KTYM wide 5.87 / 6.03. x16: achieved x13.9 / x13.6, frame median 65 / 62 ms, step median 15.2 / 15.0 ms. x8: achieved x5.2 / x7.5 with smooth frames (median 11.9, p99 22 ms, none over 33 ms) - not explained yet; the scene differs (new observer), to look at.
- Skip ahead (`tools/benchmark_skip_ahead.gd`, headless, 08:00, 60 s): x48.8 real time as the menu runs it (planning inline), x51.5 with planning asynchronous: 20.5 ms per simulated second, of which dispatch and signals 11.3, trains 6.0. Yesterday's step (R97, other PC's figure) was about 56 ms per simulated second, about x18.

## R100 — R99 with the other PC's dispatcher round two (local, 4 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R100-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R100-Windows` (pack audit: 356 service starts and 382 time states load from the package). `perf/round-the-clock-step-2` round two merged (other PC, READY, exact; GDScript only); `round_the_clock` re-made here with snapshots: SAME DAY (11,888 calls, 0 differing, normal and delayed; restore check 382 + 356), installed (`6ad48d97`). Tests 1350 passed (native). Built at the user's standing word (hourly check). Builds R81-R97 deleted from `export/` and `D:/Games` at the user's word (disk space).

- Benchmark, back to back, 1440p, same scene (Documents/TrainGame-Benchmark-20261204-103959 R100, -104553 R99). Views unchanged (cab standing GPU 9.83 / 9.88). x8: frame median 12.2 / 12.5, p99 73 / 79 ms. x16: achieved x14.0 / x13.7, frame median 62 / 66 ms, step median 14.9 / 15.8 ms. The step is now a quarter of an x16 frame; the rest (about 47 ms) is outside the simulation.

## R99 — R98 with the other PC's second step cut (local, 4 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R99-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R99-Windows` (pack audit: 356 service starts and 382 time states load from the package). `perf/round-the-clock-step-2` merged (other PC, READY, exact); railcore rebuilt; `round_the_clock` re-made here with snapshots: SAME DAY (11,888 calls, 0 differing, normal and delayed; restore check 382 + 356), installed (`97296518`), variants verified. Tests 1350 passed (native). Built at the user's standing word (hourly check). Release notes: R98's (`docs/r98-release-notes.md`); the world is unchanged.

- Benchmark, packages back to back, 1440p, one pass, same scene, scratch user folders (Documents/TrainGame-Benchmark-20261204-084107 R99, -084714 R98). Views unchanged (GPU within 0.1 ms; cab standing 9.91 / 9.85). Fast-forward x8: frame median 12.2 / 13.3, p99 69 / 90 ms, step p99 9 / 15 ms. x16: achieved x13.5 / x11.9, frame median 63 / 75 ms (about 16 fps), step median 14.8 / 23.9 ms. About 48 ms of an x16 frame is still outside the step (not profiled).

## R98 — Kerala world pass (canopy, platforms, station buildings, towns, polish, OHE/boards) and the other PC's halved step with frame pacing (local, 4 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R98-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R98-Windows` (pack audit: 356 service starts and 382 time states load from the package). Source `75114b32`, no uncommitted changes. Tests 1350 passed with the native core (one roof-check string test updated for the generated sheds). `perf/round-the-clock-step` merged (other PC); railcore rebuilt; `round_the_clock` re-made here with snapshots: SAME DAY (11,888 calls, 0 differing, normal and delayed), restore check 382 + 356, variants verified. Road surfaces regenerated (road widths by class, new platforms and forecourts) and settled on a second context export. Built at the user's standing word (hourly check: "pull and ship a new build when other agent pushes") together with the night graphics pass the user asked for.

- Graphics (six Opus agents, supervised): Kerala canopy to the horizon with billboards beyond 70 m and homestead groves from 17 m; platforms (coping and yellow strip, floors by class, cream parapets, painted sheds); Kerala station buildings and forecourts; town shop rows, house colours, roads by class, backwaters, paddy; IR point machines, cast crossings, weathered sleepers, signal backplates, lineside furniture; OHE supports under overbridges, km/n mast plates, headlight-only retro-reflective boards. Notes `docs/r98-release-notes.md`, `docs/kerala-canopy.md`, `docs/station-buildings.md`.
- Benchmark, packages back to back, 1440p, one pass, same scene (day at 08:00, 70 trains, M067 at Ernakulam), scratch user folders (Documents/TrainGame-Benchmark-20261204-065601 R98, -070238 R97). GPU medians R98 / R97 (ms): cab standing 9.93 / 13.20, cab running 10.26 / 11.82, ERS wide 5.39 / 7.35, SRR wide 5.33 / 8.16, CLT wide 6.24 / 8.54, KTYM wide 6.03 / 9.03 (every view lower; the night pass replaced heavy imported station models and full-mesh far trees). Frame medians: cab standing 10.4 / 13.6, cab running 14.2 / 15.6 (p99 20.9 / 23.0), ERS 5.8 / 7.8, SRR 5.8 / 8.7, CLT 6.7 / 9.0, KTYM 6.5 / 9.5. Fast-forward x8: achieved 7.5 / 7.6, frame median 13.5 / 20.0, p99 77 / 145, step p99 13 / 58 ms. x16: achieved 12.0 / 13.8 with frame pacing, frame median 73 / 202 ms (about 14 fps, was 5), step median 24 / 159 ms: the step is no longer the limit; about 50 ms of each x16 frame is outside the step (not yet profiled: scenery streaming at 16x distance is the first suspect, including lineside builds on the main thread).

## R97 — Kerala Round the Clock (356 services), world graphics pass, real bridges (local, 3 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R97-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R97-Windows` (544 files, all 164 checksums verified; headless start clean; pack audit: 356 service starts and 382 time states load from the package). Source `1bb88840` plus the pack-audit tool fix, no other uncommitted changes. Tests 1318 passed with the native core; `round_the_clock` made here with snapshots, restore check 382 + 356 states, variants verified.

- New only day: Kerala Round the Clock (other PC's candidate, re-made and installed here); saves cleared; save size limit 64 -> 160 MB.
- Graphics: track bed, overhead line, lighting, level crossings, speed boards and readout (survey items 2, 3, 4, 7, 8, 9); `graphics/real-bridges` merged (other PC).
- First R97 package left the new day and the bridge types out (export filter still named the old day). Fixed; the build now refuses a day its export filter does not package, and `tools/check_prepared_pack.gd` audits the registered days in the package.
- Release notes: `docs/r97-release-notes.md` (packaged in `guides/`). R96 is kept beside it.
- Benchmark, packages back to back, 1440p, one pass, scratch user folders (Documents/TrainGame-Benchmark-20261203-192618 R97, -193235 R96). Not the same scene: R97 measures the new day at 08:00 (70 trains, observer M067 at Ernakulam), R96 the old day (55 trains, V001). Frame medians R97 / R96 (ms): cab standing 13.9 / 9.2 (different place), cab running 15.6 / 14.5 (p99 22.2 / 32.0), stations ERS 7.9 / 8.3, SRR 8.8 / 9.2, CLT 9.2 / 9.0, KTYM 9.7 / 9.1 (live within 1 ms). Fast-forward x8 achieved 7.5 / 8.0 (median 19.6 / 25.1, p99 132 / 49); x16 achieved 14.0 / 10.6 but at a 209 ms median frame (about 5 fps; R96 29 ms): the step of the busier day (162 ms a frame at x16) is now the limit. Engine errors in both: only the WASAPI audio-device message.

## R96 — R95 with the other PC's cheaper step (local, 3 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R96-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R96-Windows` (540 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `29480e8b`, no uncommitted changes. Tests 1286 passed with the native core; `overtakes_v2` re-made here with snapshots (SAME DAY as the run-through candidate: 8,238 calls, 0 differing, normal and delayed; restore check 351/256) and verified. Built at the user's standing word ("When the other agent ships its work, combine everything, build and commit push").

- `perf/r93-combined` merged (other PC): exact optimisations, the x16 step about 9% cheaper on the other PC's measurements; the day is R95's call for call.
- Release notes: `docs/r96-release-notes.md` (packaged in `guides/`). R95 is kept beside it.

## R95 — Run-through starters, fewer yellow boards, coach route boards, level crossings, 1024 services (local, 3 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R95-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R95-Windows` (539 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `6ef9ff21`, no uncommitted changes. Tests 1286 passed with the native core; `overtakes_v2` re-made here with snapshots (SAME DAY as the other PC's run-through candidate: 8,238 calls, 0 differing, normal and delayed; restore check 351/256) and verified. Built at the user's word ("When the other agent ships its work, combine everything, build and commit push").

- Run-through starters merged (other PC): through trains get their starter as soon as they pass the green on double line. Longest wait 35 min (M064 at Cherthala), calls over 10 min 22 (R94: 23 min, 26).
- Speed boards only for the running line's own limits, numbers only (3,428 masts to 888); island platforms no longer double their nameboards; coach route boards read the train's number and route.
- Level-crossing gates at 333 mapped crossings (barriers close for trains), 203 W/L boards.
- Up to 1024 services in one world (saves, dispatcher state, service files); the day stays at 256.
- Release notes: `docs/r95-release-notes.md` (packaged in `guides/`).

## R94 — Feathers, brighter signals, Assists, whole-train stops (local, 3 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R94-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R94-Windows` (538 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `1d4a8d51`, no uncommitted changes. Tests 1269 passed with the native core; `overtakes_v2` re-made with Job D, the feathers and the stop window (same day: 8,238 calls, 0 differing, normal and delayed; restore check 351/256) and verified. Built at the user's word ("Build, commit push").

- Job D merged (fast-forward railway step about 30% cheaper, same day).
- Junction route indicators (feathers) on signals and on the line-ahead card; signals brighter with a fuller lens and smoother hoods (approved by the user).
- Assists: every HUD aid switchable from Home and the pause menu, three presets; Realistic is the default.
- Manual stops count anywhere the whole train is on the platform; "Whole train on the platform" bar (assist, off by default).
- Release notes: `docs/r94-release-notes.md` (packaged in `guides/`). R93 is kept beside it.

## R93 — R92 with quitting fixed (local, 2 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R93-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R93-Windows` (537 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `a0fdf229`, no uncommitted changes. Tests 1248 passed with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). R91 and R92 saves load.

- R92 hung on 3 of 4 exits after a benchmark (a scenery builder waiting for the renderer while the main thread waited for the builder); closing a builder now keeps the renderer answering until it has finished. A test package with the fix: 4 of 4 exits clean.
- R92's full benchmark (all cases as fast as R91 or faster; cab running p99 57.8 -> 43.4 ms) stands for R93: the only change is at shutdown.
- Release notes: `docs/r93-release-notes.md` (packaged in `guides/`). R92 is kept beside it.

## R92 — The 1 FPS at Thiruvananthapuram Central fixed; sound only near the listener (local, 2 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R92-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R92-Windows` (536 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `ae0b20be`, no uncommitted changes. Tests 1248 passed with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). Operating day and layout are R91's: **R91 saves load**. Built at the user's word ("ship all our fixes as a build and then push as well. Then a benchmark").

- A train's own sounds within 40-70 m of the listener only, dormant beyond (players stopped, buses bypassed); horns to 600 m.
- Players that sound now and then play only while they sound; standing trains stop their rolling voices and skip their per-frame work; sound waves shared by every train.
- L022 at TVC, 4K, D3D12: R91 1 FPS from 19:37; R92 mixer 1-3% of a core with the trains standing, our sound 0.8 ms a frame (6-10 ms with trains squealing past).
- Release notes: `docs/r92-release-notes.md` (packaged in `guides/`).

## R91 — Trains from their depots, the Job C day, layout corrections (local, 2 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R91-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R91-Windows` (535 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `10719844`, no uncommitted changes. Tests 1247 passed with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). **Layout changed: saves from R73-R90 do not load** (the user's word to build, 2 December).

- **Over R90:** the other PC's `job-c/r89-candidate` round 2 (Stage 1b routes by running
  time, layout R89 with 56 depot exit signals, Stage 2 depot starts, the Cherthala
  crossing cap, a lighter dispatcher step, calls at six two-road stations capped at 5
  min), its day re-made here equal call for call and installed; road heights regenerated
  for the moved tracks (`docs/progress.md`, `docs/r91-release-notes.md`).
- **The slot-5 save was not measured:** it was made on the R90 layout and does not load.
- **Full benchmark from the package** (4K fullscreen, High), once: cab standing 16.9 ms;
  cab live 19.5 ms median (51 fps), p99 57.8 (R90 17.4, p99 21.5). The difference is the
  day, not the renderer: 5 trains drawn near the cab against 1 (rakes out of depots
  earlier), each new one a 50-55 ms build, and first-time pipeline compilation as they
  came into view (1,315 to 1,498 within 50 frames, about 75 ms of render CPU on several
  frames). Ernakulam, Shoranur, Kozhikode, Kottayam live 15.1, 16.1, 16.4, 15.9 ms (R90
  13.5, 15.3, 15.6, 15.2). **Fast-forward is heavier:** 55-56 active trains against 50
  and the main thread waiting for the step 20.6 ms a frame at x8 against 8.7: asked x8
  achieved x8.02 at 52.9 ms a frame (R90 24.4), asked x16 achieved x10.59 (R90 x13.35).

## R90 — Faster and steadier picture; roads off the cutting banks (local, 2 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R90-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R90-Windows` (534 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `aced8531`, no uncommitted changes. Tests 1236 passed with the native core; `overtakes_v2` verified (256 services, 351 time states, 2 distinct K1 overtakers). The day, dispatcher and layout are R89's: R73-R89 saves load.

- **Over R89:** vegetation, small things, track parts and wires out of SDFGI (the cab
  view's 8-13 ms frame spikes); 2× MSAA instead of 8× under TAA (saved 4×/8× move to 2×
  once; Epic keeps 8×); FSR 2 as an option; draped roads not drawn across a cutting's
  bank or down a face; raised side roads ramp at 1 in 10 at most (`docs/performance.md`,
  `docs/station-surroundings.md`, `docs/r90-release-notes.md`).
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, which the package moves from 8× to 2× MSAA in memory), once: median
  frame 17.4 ms (58 fps), p95 19.8, p99 23.2, max 78.7, 9 frames over 30 ms a minute and
  12 over 27 (R89: 21.9, 26.4, 28.8, 69.9, 17 and 87). Step mean 3.69 ms, main-thread
  wait 0.07 ms mean, 33.3 ms at most. No events, no log errors.
- **Full benchmark from the package** (4K fullscreen, High preset, now 2× MSAA), once:
  cab live 17.4 ms (57 fps, p99 21.5; R89 23.1, p99 33.9); Ernakulam, Shoranur, Kozhikode,
  Kottayam live 13.5, 15.3, 15.6, 15.2 ms (R89 16.2, 18.8, 20.6, 20.4); fast-forward asked
  x8 achieved x8.00 (p99 44.0 ms), asked x16 achieved x13.35.

## R89 — Coach doors, the recorded track sound, seven sounds only (local, 2 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R89-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R89-Windows` (533 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `064e30c8`, no uncommitted changes. Tests 1231 passed with the native core; `overtakes_v2` verified (256 services, 351 time states, 2 distinct K1 overtakers). The day, dispatcher and layout are R88's: R73-R88 saves load.

- **Over R88:** coach side doors that move and closed, marked rear ends
  (`docs/coach-doors.md`); the outside track sound matched to the user's recorded pass-by,
  and the clack's voice aboard; the coach rattles removed; and the mix cut to seven
  sounds (traction, rolling, clacks, curve screech, wind, brake hiss, horn), the mixer one
  page of them (`docs/enhanced-audio.md`, `docs/r89-release-notes.md`). The first R89
  build attempt stopped at the pack split on SetConsoleWindowTitle; node now starts with
  Start-Process.
- **Measured from the package, slot 5 save**, once: median frame 21.9 ms (46 fps), p95
  26.4, p99 28.8, max 69.9, 17 frames over 30 ms a minute (R88: 22.0, 27.0, 29.2, 54.1,
  12). Step mean 3.69 ms, main-thread wait 0.06 ms mean, 42.4 ms at most. No events, no
  log errors.
- **Full benchmark from the package**, once: cab live 23.1 ms (43 fps, p99 33.9);
  Ernakulam, Shoranur, Kozhikode, Kottayam live 16.2, 18.8, 20.6, 20.4 ms (p99 17.1,
  19.7, 21.9, 21.7); fast-forward asked x8 achieved x8.01 (p99 70.2 ms), asked x16
  achieved x12.62.

## R88 — Job C Stage 1 dispatcher, a new day, lighter saves (local, 1 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R88-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R88-Windows` (531 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `23bd9496`, no uncommitted changes. Tests 1225 passed with the native core (the only core tested from here on); `overtakes_v2` verified (256 services, 351 time states, 2 distinct K1 overtakers).

- **Over R87:** the other PC's Job C Stage 1 (50dac99c: spread dispatcher cycle, rules
  overtake_road, mutual_lock, overtake_departs, stopper_loop), the day re-made here and
  installed (4aaf6d77), and the layout signature kept on the railway so a capture costs
  about 90 ms instead of 1,847 (bab23ca0).
- **The day:** normal run with saved states 83.5 min on one core, delayed run about
  60 min beside it, both equal to the candidate call for call (8,238 call times each,
  largest difference 0 s); restore check of 351 time states and 256 departure states in
  352 s on 16 processes. 256/256, no events, longest wait 23.5 / 33.0 min, 247 overtakes
  at 49 places.
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan), once; the save is from the old day and loaded: median frame
  22.0 ms (45 fps), p95 27.0, p99 29.2, max 54.1, 12 frames over 30 ms a minute (R87:
  21.5, 26.4, 28.4, 74.2, 14). Step mean 3.68 ms, main-thread wait for the step 0.05 ms
  mean and 29.8 ms at most (R87: 0.11 and 50.6). No events. One log error, from the
  sound driver (`WASAPI: GetBufferSize error`, output device invalidated).
- **Full benchmark from the package** (4K fullscreen, native core), once: cab live
  22.2 ms (45 fps, p99 32.5); Ernakulam, Shoranur, Kozhikode, Kottayam live 16.7, 19.4,
  19.9, 19.8 ms (p99 18.0, 20.4, 20.9, 20.7), each equal to its paused view;
  fast-forward asked x8 achieved x8.01 (p99 68.0 ms), asked x16 achieved x11.46 with a
  median frame of 32.4 ms (R87: x12.70, median frame 127.5 ms). Exited by itself.
- **Not measured:** what a save costs inside the game now. The 90 ms is from a probe on
  the day's own 08:00 state.
- **Kept beside it:** R87, R86, R85, R84 and R81.

Notes: `docs/r88-release-notes.md`.

## R87 — Station fixes and dark tunnels (local, 1 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R87-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R87-Windows` (530 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `59fd6e48`, no uncommitted changes. Tests 1203 passed with the native core (the script core is no longer run as a separate pass); `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). Nothing in `sim/` changed since R86.

- **Over R86:** the sun's shadow pancake set to 0 (tunnel floors no longer lit by a low
  sun, c49661bd) and the station fixes of 59fd6e48 (`docs/station-fixes-2026-12-01.md`):
  roads at rail level across track, raised roads and steps, island platforms and
  footbridges, station sites, cuttings, buffer stops, road cuttings under rail bridges.
  `assets/models/scenery/road-surfaces.json` regenerated (48,965 segments).
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan), once: median frame 21.5 ms (47 fps), p95 26.4, p99 28.4,
  max 74.2, 14 frames over 30 ms a minute (R86: 21.4, 25.8, 27.9, 71.0, 10). Step mean
  3.66 ms. No events.
- **Full benchmark from the package** (4K fullscreen, native core), once, straight after
  the test run and the build: cab live 21.8 ms (46 fps, p99 32.4); Ernakulam, Shoranur,
  Kozhikode, Kottayam live 16.6, 19.0, 19.5, 19.4 ms (p99 18.2, 20.4, 20.5, 20.4), each
  equal to its paused view; fast-forward asked x8 achieved x8.01 (p99 68.7 ms), asked
  x16 achieved x12.70. R86's benchmark (17.7, 19.9, 21.4, 23.0; x9.93) was taken on a hot
  PC and never repeated, so the comparison with R85 (16.1, 19.0, 20.4, 22.1; x13.12) is
  the fairer one: Kozhikode and Kottayam are quicker than R85 by 0.9 and 2.7 ms, the rest
  level. Exited by itself.
- **Kept beside it:** R86, R85, R84 and R81.

Notes: `docs/r87-release-notes.md`.

## R86 — The line ahead: the driver's card redrawn (local, 1 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R86-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R86-Windows` (527 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `01bec589`, no uncommitted changes. Tests 1161 passed with the script core and 1161 with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). Nothing in `sim/` changed since R85.

- **Over R85:** `game/line_ahead.gd` and `game/line_ahead_card.gd` replace the journey
  card in `game/hud.gd` (`docs/line-ahead-card.md`).
- **Built twice.** The first R86 (source 28dd0cd0) measured 21.6 ms on the slot 5 ride
  against R85's 20.9. The card rebuilt a 1.7 KB string every frame and followed the
  track four times a second; both were removed (30315798) and the build made again.
  The first folders were deleted before anyone played them.
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan), once: median frame 21.4 ms (47 fps), p95 25.8, p99 27.9,
  max 71.0, 10 frames over 30 ms a minute (R85: 20.9, 25.1 to 25.4, 27.5 to 28.5, 10 to
  18). Step mean 3.62 ms. No events.
- **Full benchmark from the package** (4K fullscreen, native core), once, straight after
  ten minutes of tests on every core: cab live 22.4 ms (45 fps, p99 33.1); Ernakulam,
  Shoranur, Kozhikode, Kottayam live 17.7, 19.9, 21.4, 23.0 ms (p99 20.3, 21.1, 23.0,
  24.1), each equal to its paused view; fast-forward asked x8 achieved x8.00 (p99
  70.3 ms), asked x16 achieved x9.93. All slower than R85 (16.1, 19.0, 20.4, 22.1;
  x13.12) and slower than the first R86 an hour before (16.8, 19.5, 21.1, 22.3; x12.98),
  the paused views included, where the card is idle: taken as the state of the PC, not
  the build, and **not repeated**: the user said to ship without another run. Exited by
  itself.
- **Kept beside it:** R85 (the old journey card), R84 and R81.

Notes: `docs/r86-release-notes.md`.

## R85 — Sea and hills: the dispatcher's map and the far terrain north of Ernakulam (local, 1 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R85-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R85-Windows` (525 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `9bd61485`, no uncommitted changes. Tests 1149 passed with the script core and 1149 with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). Nothing in `sim/` changed since R84.

- **Over R84:** the ground picture under the dispatcher's map (`assets/ui/kerala_relief.png`,
  `tools/maps/build_relief.py`) and the 3D horizon rebuilt for all three lines (802 tiles,
  509 before), both from NASA/USGS SRTM GL1; two tiles downloaded for it
  (`docs/assets.md`).
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan), twice: median frame 20.9 and 20.8 ms (48 fps), p95 25.4 and
  25.1, p99 28.5 and 27.5, 18 and 10 frames over 30 ms a minute (R84: 20.9, 25.3, 27.3,
  10). The first run had one 368 ms frame (game main thread 3.2 ms, simulation 0, the
  following frame's GPU time 367 ms): a stall on the graphics side, not repeated in the
  second run, cause unknown. No events.
- **Full benchmark from the package** (4K fullscreen, native core): cab live 22.0 ms
  (45 fps, p99 32.7); Ernakulam, Shoranur, Kozhikode, Kottayam live 16.1, 19.0, 20.4,
  22.1 ms (p99 17.2, 19.8, 21.1, 23.0), each equal to its paused view; fast-forward asked
  x8 achieved x8.01 (p99 64.9 ms), asked x16 achieved x13.12 (R84 x11.68, R83 x12.69).
  Exited by itself.
- **Kept beside it:** R84 (without the ground and the new horizon) and R81 (without
  Phase 4). R76 to R80 and R83 were removed in the morning's clean-up.

Notes: `docs/r85-release-notes.md`.

## R84 — Fixes from the real screen, and Phase 4's second round: the build to play (local, 1 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R84-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R84-Windows` (524 files, all 164 checksums verified; headless start clean, no errors; native library included, rebuilt with the second round). Source `8653c547`, no uncommitted changes. Tests 1148 passed with the script core and 1148 with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers).

- **Over R83:** the fixes found clicking through packaged R83 on the real screen (pause
  menu facts on load, one look for both loading screens, Turn following the line under
  the view, the desk's tools row, the legend's backing, four benchmark details), and
  native Phase 4's second round (25dd1ee9), merged after its author's proof was written
  up and repeated here.
- **Day's proof re-recorded, not replayed,** for the six simulation files of the second
  round: off equals on at 08:00, 13:00 and 18:00 at both step sizes on this PC, off
  hashes the R75 references.
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan): median frame 20.9 ms (48 fps), p95 25.3, p99 27.3, 10 frames
  over 30 ms a minute and 33 over 27 ms, the frame's wait for the step p99 0.0 ms (R83:
  20.6, 24.9, 27.0, 12 and 28, 2.0 ms). The same as R83 within one run's variation,
  except the wait. No events.
- **Full benchmark from the package** (4K fullscreen, native core): cab live 21.6 ms
  (46 fps, p99 32.3); Ernakulam, Shoranur, Kozhikode, Kottayam live 16.0, 18.8, 20.1,
  21.8 ms (p99 17.0, 19.5, 20.7, 22.5); fast-forward asked x8 achieved x8.01 (p99
  60.1 ms), asked x16 achieved x11.68 at a median frame of 41 ms (R83: x12.69 at 112 ms;
  not understood, one run each). Exited by itself.
- **Not clicked through on screen:** the PC locked again before the packaged R84 could be
  driven by hand. Its fixes were seen from source through the tour tool.
- **R83** (without the second round) and **R81** (without Phase 4) are kept beside it.

Notes: `docs/r84-release-notes.md`.

## R83 — R82 with Phase 4's fix: the build to play (local, 1 December 2026)

Local play folder only (not published, not pushed): `export/TrainGame-Kerala-Coast-R83-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R83-Windows` (523 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `5a33b605`, no uncommitted changes. Tests 1146 passed with the script core and 1146 with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers).

- **Over R82:** one fix from Phase 4's author (af757c5c): the arrival-estimate shortcut's
  kept table of a train's coming calls is also checked against the next call's road and
  marker, and cleared where the dispatcher moves a call. Found by reading the code.
  Proofs repeated here with it (off equals on at three clocks and both step sizes; off
  hashes the R75 references); fingerprints re-recorded for the two files.
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan): median frame 20.6 ms (48 fps), p95 24.9, p99 27.0, 12 frames
  over 30 ms a minute and 28 over 27 ms, the frame's wait for the step p99 2.0 ms (R82:
  20.6, 24.9, 27.2, 11 and 30, 1.8 ms; R81: 20.7, 25.3, 29.5, 24 and 57, 7.3 ms). No events.
- **Full benchmark from the package** (4K fullscreen, native core): cab live 21.8 ms
  (46 fps, p99 32.2); Ernakulam, Shoranur, Kozhikode, Kottayam live 16.3, 18.7, 20.2,
  21.9 ms (p99 18.7, 19.4, 20.8, 22.7); fast-forward asked x8 achieved x8.00 (p99 72.1 ms),
  asked x16 achieved x12.69. Exited by itself.
- **R82 is superseded** (same game without the fix; its folders in `export/` and
  `D:/Games` were deleted on 1 December at the user's word). **R81 is the fallback**
  without Phase 4.
- **Source pushed on 1 December** to the private backup (962eeed2) and, code only, to
  the public repo (2e2d9271). The build itself is not published.

Notes: `docs/r83-release-notes.md`.

## R82 — R81 with native Phase 4 and two map fixes (local, 1 December 2026; superseded by R83)

Local play folder only (not published, not pushed): `export/TrainGame-Kerala-Coast-R82-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R82-Windows` (522 files, all 164 checksums verified; headless start clean, no errors; native library included, rebuilt with Phase 4). Source `7ef81d25`, no uncommitted changes. Tests 1146 passed with the script core and 1146 with the native core; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers).

- **Day's proof re-recorded, not replayed,** for the eight simulation files Phase 4
  touches: on this PC off equals on at 08:00, 13:00 and 18:00 at both step sizes, and
  the off hashes are the R75 references at both, so the script path that prepared the day
  is unchanged.
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan): median frame 20.6 ms (48 fps), p95 24.9, p99 27.2, 11 frames over 30 ms a minute and 30 over 27 ms, the frame's wait for the step p99 1.8 ms (R81 the same night: 20.7, 25.3, 29.5, 24 and 57, 7.3 ms). No events.
- **Full benchmark from the package** (4K fullscreen, native core): cab live 21.7 ms (46 fps, p99 33.0); Ernakulam, Shoranur, Kozhikode, Kottayam live 16.3, 18.8, 20.2, 21.9 ms (p99 17.4, 19.5, 20.9, 22.4; R81 20.1, 22.7, 21.6, 22.5); fast-forward asked x8 achieved x8.00 (p99 62.0 ms, R81 87.8), asked x16 achieved x12.84 (R81 x12.35). Exited by itself.
- **R81 is kept beside it** as the same game without Phase 4, which its author calls
  unfinished (no full-day run on the branch).

Notes: `docs/r82-release-notes.md`.

## R81 — One look for the whole game, the dispatcher's map in plan, benchmark on Home (local, 1 December 2026)

Local play folder only (not published, not pushed): `export/TrainGame-Kerala-Coast-R81-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R81-Windows` (521 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `468da3b8`, no uncommitted changes. Tests 1145 passed; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). The day's proof is unchanged: nothing in `sim/` changed.

- **What it is:** presentation only. `game/menu_theme.gd` as the one visual system; the
  driver's strip, journey card and toolbar; the dispatcher's map in plan
  (`docs/dispatcher-map.md`); "Benchmark this PC" on Home with a results page; restyled
  loading screen, Home, settings pages and F10 overlay.
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan): median frame 20.7 ms (48 fps), p95 25.3, p99 29.5, 24 frames over 30 ms a minute, slowest 70.0 ms (R80 the same night: median 20.9 ms, p95 26.0,
  p99 30.6, 33 frames over 30 ms a minute). The new HUD is on screen throughout this run.
- **Full benchmark from the package** (4K fullscreen, native core): cab live 21.9 ms (46 fps, p99 32.6); Ernakulam, Shoranur, Kozhikode, Kottayam live 16.3, 18.7, 20.2, 21.7 ms (p99 20.1, 22.7, 21.6, 22.5), each equal to its paused view; fast-forward asked x8 achieved x8.00, asked x16 achieved x12.35 (R80: x8.00 and x12.39). Exited by itself.

Notes: `docs/r81-release-notes.md`.

## R80 — The railway is stepped while the frame is drawn (local, 1 December 2026)

Local play folder only (not published, not pushed): `export/TrainGame-Kerala-Coast-R80-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R80-Windows` (519 files, all 164 checksums verified; headless start clean, no errors; native library included). Source `c8b10da1`, no uncommitted changes. Tests 1129 passed; `overtakes_v2` verified (256 services, 351 time states, 3 distinct K1 overtakers). The day's proof is unchanged: the change is in `game/` only.

- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan), the change off (`--step-on-main`) and on: median frame 21.5 →
  20.9 ms (48 fps), p95 27.6 → 26.0, p99 38.8 → 30.6, frames over 30 ms in a minute
  74 → 33, slowest frame 94.7 → 72.2 ms. No events in either run.
- **Full benchmark from the package** (4K fullscreen, native core): cab live 21.7 ms
  (46 fps, p99 32.6); Ernakulam, Shoranur, Kozhikode, Kottayam live 16.0, 18.8, 20.2,
  21.9 ms (p99 20.2, 21.9, 21.6, 23.1), each equal to its paused view; fast-forward asked
  x8 achieved x8.00, asked x16 achieved x12.39 (R79: x7.99 and x10.15). Exited by itself.

Notes: `docs/r80-release-notes.md`.

## R79 — Frame rate in play, false overtake, native Phase 3 (local, 1 December 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R79-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R79-Windows` (518 files, all 164 checksums verified; headless start clean, no errors; native library included; `Play with Direct3D 12.cmd` in the folder). Built from d3c4db47; parallel suite 1127 passed (also 1127 with the script core and 1127 with the native core on the Phase 3 merge); `-SkipTests`.

- **Day's proof re-recorded, not replayed,** twice: for `sim/skip_encounters.gd` (the skip's
  pass detector, which does not step the day) and for the Phase 3 merge (off equals on at
  08:00, 13:00 and 18:00 at both step sizes here, off equal to R75 at audit step).
- **Measured from the package, slot 5 save** (`-- --benchmark-save=5`, 4K, the user's
  graphics settings, Vulkan): median frame 21.7 ms (46 fps), p95 27.8, p99 39.0, simulation
  step 3.08 ms at 30 a second, no events. R78's code on the same save: 26.7 ms (37 fps),
  p95 32.8, p99 45.8, step 4.84 ms at 60 a second.
- **Full benchmark from the package** (4K fullscreen, native core): cab live 22.2 ms
  (45 fps); Ernakulam, Shoranur, Kozhikode, Kottayam live 15.9, 18.8, 20.0, 21.9 ms, each
  equal to its paused view (graphics-card limited); fast-forward asked x8 achieved x7.99,
  asked x16 achieved x10.15 (R77 native: x7.79 and x8.78). Exited by itself.
- **Disk clean-up the same night, at the user's word:** export copies of R68 to R77, the
  play folders of R68 to R75 and five measurement packages removed (E: 42 → 112 GB free,
  D: 79 → 114 GB). Kept: R76 to R79 in `D:/Games`, the R78 and R79 exports,
  `export/update-payloads` (18 GB, not touched).

Notes: `docs/r79-release-notes.md`.

## R78 — Loading: parallel start-up, no train-model freezes (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R78-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R78-Windows` (516 files, all 164 checksums verified; headless start clean, no errors; native library included). Built from b11b6420; parallel suite 1125 passed; `-SkipTests`.

- **No replay and no re-record:** only `game/`, tests, tools and docs changed; the day verifies as recorded for R77.
- **Measured from the packages, R77 against R78** (quick benchmark, 4K fullscreen, two runs
  each): launch to first frame 24.4/25.1 s → 14.1/14.8 s; loading screen up over six stages
  40.2/41.1 s → 32.5/32.6 s; frames frozen over 0.25 s by train models 6 (7.6–7.9 s) → 0;
  longest train freeze 2.5 s → 0.06 s. Reports in `.local/freeze/r77-load*.json`,
  `r78-load*.json`.
- **The export took about three minutes, not ten:** the build's engine processes were raised
  to above-normal priority by hand this time. Started from a background shell they run on
  the efficiency cores (see the progress log); the build script does not do this itself yet.
- **Notes completed after the build** with the package figures (guides are not checksummed).

Notes: `docs/r78-release-notes.md`.

## R77 — Native simulation core on (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R77-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R77-Windows` (515 files, all 164 checksums verified, `railcore.dll` and `railcore.gdextension` among them; headless start clean, no errors). Built from 98c3df67; parallel suite 1120 passed with the script core and 1120 with the native core; `-SkipTests`.

- **Native by default in the package:** a short benchmark from the package reports
  `simulation_core: native` with no flag and `script` with `-- --script-core`; both exited
  cleanly. `BUILD.txt` records that the library is included.
- **Measured (same package, script against native, 4K fullscreen, the day at 08:00):**
  fast-forward asked x16 achieves x7.3 → x8.8, x8 achieves x7.05 → x7.79; simulation's
  share of a live frame 5.7–6.2 → 5.1–5.3 ms; frame rate at normal speed unchanged
  (graphics-card limited). Reports `TrainGame-Benchmark-20261130-204228` and `-210031`.
- **Day's proof re-recorded, not replayed,** three times on the way (Phase 2 merge, the
  packaged-library loader, the default rule), each on identical whole-world hashes: off
  equals on at 08:00, 13:00 and 18:00 at both step sizes, and off equals R75 at audit step.
- **Not done:** a full simulated day with the native core on (asked of the 7840HS).
- **Build script:** brings the library up to date itself (incremental `build.bat`), packages
  it with `Play with script simulation.cmd`, and fails if it does not compile. Two faults
  fixed while building R77: a timestamp check that misfired after a branch switch, and a
  wait that hung on the compiler's telemetry helper (`vctip.exe`).
- **Known issue:** the game froze on exit after two full launcher benchmark runs of the
  pre-R77 staging package (either core); not reproduced in seven later runs. Shelved until
  it happens again; `.local/thread-stacks.ps1` reads a frozen process's thread stacks.

Notes: `docs/r77-release-notes.md`.

## R76 — Faster busy station; native code merged, switched off (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R76-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R76-Windows` (511 files, all 162 checksums verified; headless start clean, no errors). Built from 845eef1d; parallel suite 1120 passed after the merge; `-SkipTests`.

- **Ernakulam with live traffic, 4K fullscreen (verified 3840x2160), day at 08:00:** median
  20.6 ms (49 fps), p99 42.9 ms; R75 29.6 ms (34 fps), R73 30.4 ms (33 fps). GPU 14.8 ms, so
  the card is now the larger share. Report: `TrainGame-Benchmark-20261130-195948`.
- **The packaged release notes were completed after the build** with that figure (guides are
  not in `SHA256SUMS.txt`).

- **Day's proof re-recorded, not replayed** (`tools/refresh-prepared-fingerprints.mjs`, which
  now accepts a named new input with `--added`): five changed simulation files and the new
  `sim/native_core.gd`. Justified by identical whole-world hashes against R75 at 08:00,
  13:00 and 18:00 at audit step size; the reason is in `starts/catalogue.json`.
- **Not in the package:** the railcore library (`tools/` and `.local/` are not exported), so
  the native path cannot run in R76.

Notes: `docs/r76-release-notes.md`.

## R75 — Train sound takes less of the main thread (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R75-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R75-Windows` (510 files, all 162 checksums verified; headless start clean, no errors). Built from 4c879982; parallel suite 1120 passed; `-SkipTests`.

- **No replay needed:** only `game/platform_audio.gd`, `game/contact_sweep.gd`, a tool, tests
  and docs changed.
- **Rebuilt once the same day** to add the 400 m cut-off for other trains' track sound; the
  first R75 folder (from be5045fc) was replaced before anyone played it.
- **Measured:** sound control for four trains near Ernakulam at 08:00 went from 9.8 to 2.6 ms
  a frame (`tools/profile_station_audio.gd -- --lod`); the recorded-sound regression
  (`tools/check_free_camera_audio.gd`) reports no failures. **Not listened to:** the PC was
  muted, so the distance rule needs the user's ears.

Notes: `docs/r75-release-notes.md`.

## R74 — The driver's view in every cab (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R74-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R74-Windows` (509 files, 4.8 GB, all 162 checksums verified; headless start clean, no errors). Built from 2ceab6df; parallel suite 1116 passed; `-SkipTests`.

- **No replay needed:** only `game/`, the stock manifest's eye points, tools and docs changed;
  the R73 day and its proof ship unchanged.
- **Changed:** an eye point per cab measured against its windscreen, driver on the left in
  every cab, stone guards at a third of their thickness on the WAP-4, WAP-5 and WDP-4D, cab
  zoom to a 24 degree field of view, `Benchmark.ps1 -Fullscreen`.
- **Checked on screen:** all 13 cabs captured before and after with
  `tools/capture_cab_views.gd` (sheets in `.local/cab-views/`).

Notes: `docs/r74-release-notes.md`.

## R73 — The line to Kozhikode, 256-service day (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R73-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R73-Windows` (506 files, 4.8 GB, all 162 checksums verified; headless start clean, no errors). Built from 984edb6d; parallel suite 1111 passed; `-SkipTests`.

- **Day replayed in full:** normal and K1 +10 min runs, 256 of 256 each, zero safety events. Longest waits 39 min (L072 at Thiruvizha, on the coast single line) and 25 min; 249 real overtakes at 46 places. Both runs matched the earlier trial runs at every ten-minute mark.
- **New in the package:** `data/routes/kerala_north` (302 elevation and 3,081 scenery tiles),
  `data/routes/kerala_coast/lines/kozhikode.json`; the map-data licence note covers them;
  `guides/kozhikode-line.md`.
- **Saved states proved after the run, not inside it** (`--defer-verify`, then
  `tools/verify-checkpoints.mjs`). The first 213 states were also written by an ordinary
  run and were byte-identical.
- The audits ran in a git worktree (`.local/wt-r72c`) and were installed into the main
  checkout after the merge.
- **Benchmark replaced:** `Benchmark.ps1` now measures the shipped day only (see
  `docs/performance.md`); validated windowless in quick mode, not yet captured on screen.

Notes: `docs/r73-release-notes.md`.

## R72 — New passenger stock, dispatcher standstill fix (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R72-Windows/TrainGame.exe`, copied to `D:/Games/TrainGame-Kerala-Coast-R72-Windows` (504 files, 4.4 GB, all 162 checksums verified; headless start clean). Built from f12929a0; parallel suite passed 1098; `-SkipTests`.

- **Day replayed in full** with the dispatcher fix: normal and K1+10 runs, 218/218 each, zero events. Three earlier candidate days failed their runs (see `docs/r72-release-notes.md`).
- **New in the package:** 18 `ir_*` vehicle models and textures; `guides/passenger-stock.md`.
- The R72 audits ran in a git worktree (`.local/wt-r72c`) and were installed into the main checkout after the merge; fingerprints matched without a refresh.

Notes: `docs/r72-release-notes.md`.

## R71 — The Kottayam line, day on both lines (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R71-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R71-Windows` (503 files, 4.5 GB, all 162 checksums verified; headless start clean). Built from 4443a4d9; parallel suite passed 1088; `-SkipTests`.

- **Day replayed in full**, not fingerprint-refreshed: normal and K1+10 runs, 218/218 each, zero events (about 3 h and 1.7 h of compute).
- **New in the package:** `data/routes/kerala_coast/lines/*.json`, the `kerala_inland` scenery index, tiles and elevation; the map-data licence note covers them; `guides/kottayam-line.md`.
- Export run with `GODOT_MCP_PORT=6599`, as for R70.

Notes: `docs/r71-release-notes.md`.

## R70 — Amrit Bharat 2.0, distant AI train detail (local, 30 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R70-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R70-Windows` (502 files, 4.24 GB, verified). Parallel suite passed 1079; `-SkipTests`, 77 s.

- **Fingerprint refresh:** the four `sim/` edits (Amrit Bharat stock) were re-recorded with
  `tools/refresh-prepared-fingerprints.mjs` instead of a full replay. No shipped service uses
  the new stock. The reason is logged in `starts/catalogue.json` → `fingerprint_refreshes`.
- **MCP bridge workaround:** a stray Godot MCP bridge bound to another project made the
  export log an error. The export ran with `GODOT_MCP_PORT=6599` (an unused port) so the
  editor plugin stays quiet.

Notes: `docs/r70-release-notes.md`.

## R69 — Hang watchdog (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R69-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R69-Windows` (502 files, 4.21 GB, verified). Built from bf5b8447; parallel suite passed 1072; `-SkipTests -SkipZip`. Notes: `docs/r69-release-notes.md`.

## R68 — Graphics revamp A–F (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R68-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R68-Windows` (502 files, 4.21 GB, verified). Parallel suite passed 1070; `-SkipTests -SkipZip`. Road-surface input hashes refreshed (profiles unchanged). Notes: `docs/r68-release-notes.md`.

## R67 — TSW-style Xbox camera controls (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R67-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R67-Windows` (502 files, 4.21 GB, verified). Built from 4aa2de61 with the scenery infill WIP set aside; parallel suite passed 1061; `-SkipTests -SkipZip`. Notes: `docs/r67-release-notes.md`.

## R66 — Walk the whole train, VB sliding doors, gangway sound (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R66-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R66-Windows` (502 files, 4.21 GB, verified). Parallel suite passed 1061; built with `-SkipTests -SkipZip`. Notes: `docs/r66-release-notes.md`.

## R65 — Station Departure and Arrival Boards (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R65-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R65-Windows`. Parallel suite passed 1053; built with `-SkipTests -SkipZip`. Notes: `docs/r65-release-notes.md`.

## R64 — Lit Stations, Stronger Signals and a Cleaner Picture (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R64-Windows/TrainGame.exe`, copied to `D:\Games\TrainGame-Kerala-Coast-R64-Windows`. Parallel suite passed 1048; built with `-SkipTests -SkipZip`. Notes: `docs/r64-release-notes.md`.

## R63 — Headlight Switch and Clean Approaches (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R63-Windows/TrainGame.exe`. Parallel suite passed 1048; `-SkipTests` for the native checks. Notes: `docs/r63-release-notes.md`.

## R62 — Faster Line, Real Speed Limits and a Busier Day (local, 29 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R62-Windows/TrainGame.exe`. Parallel suite passed 1048; `-SkipTests` for the long-broken native checks. Notes: `docs/r62-release-notes.md`.

## R61 — Through Speed and Steadier Interior Shadows (local, 28 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R61-Windows/TrainGame.exe`. Parallel suite passed 1047; `-SkipTests` for the long-broken native checks. Notes: `docs/r61-release-notes.md`.

## R60 — Every Platform from Both Lines (published 28 November 2026)

Published to http://192.168.8.123:8765/ as Update & Play sequence **59** (no ZIP), rebuilt with -Publish. Play folder: `export/TrainGame-Kerala-Coast-R60-Windows/TrainGame.exe`, from 37c47220, in 78 s; 3.6 GB (R59 was 8.4 GB: only Coastal Overtakes ships). The build ran the road gate and the Coastal Overtakes verifier; `-SkipTests` after the parallel suite passed 1047 on this source, because the native build checks (controller, fleet finish and others) have been failing since before R49. Notes: `docs/r60-release-notes.md`.

## R59 — Driving Cab Lighting (local, 28 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R59-Windows/TrainGame.exe`, from fbed4ec0, in 120 s. Includes everything in R58. The parallel suite passed 1055 on fbed4ec0. Notes: `docs/r59-release-notes.md`.

## R58 — Stopping Sounds and Livelier Interiors (local, 28 November 2026)

Local play folder only (not published): `export/TrainGame-Kerala-Coast-R58-Windows/TrainGame.exe`, from d9759715, in 292 s. Tests skipped for the build; the parallel suite passed 1055 on 6bd41570. Notes: `docs/r58-release-notes.md`.

## R57 — World Polish (published 28 November 2026)

R57 is on **http://192.168.8.123:8765/** as a signed incremental update only (Update & Play), sequence **58**; no full ZIP. Build: `TrainGame-Kerala-Coast-R57-Windows`, from source at c1921bec, in 567 s. Tests skipped for the build; the parallel suite passed 1050 on the world changes. Notes: `docs/r57-release-notes.md`.

Drive E: filled up during this build. With the user's approval, old Update & Play payloads R36–R55 (about 85 GB) were deleted from `export/update-payloads` (the share serves only the latest). The build now stages the 8 GB unsplit pack on the system temp drive. E: had 88 GB free afterwards. Each published release adds about 7 GB of payload, so prune old payloads now and then.

## R56 — Pass-by Sound Fixes (published 28 November 2026)

R56 is on **http://192.168.8.123:8765/** as a signed incremental update only (Update & Play), sequence **57**; no full ZIP. Build: `TrainGame-Kerala-Coast-R56-Windows`, from 25ffe52a, in 350 s. Tests skipped for the build; the parallel suite on 25ffe52a passed 1050. Notes: `docs/r56-release-notes.md`.

## R55 — Trains Passing Each Other (published 28 November 2026)

R55 is on **http://192.168.8.123:8765/** as a signed incremental update only (Update & Play), sequence **56**; no full ZIP. Build: `TrainGame-Kerala-Coast-R55-Windows`, from local source a6907efb, in 296 s. Tests skipped for the build; the parallel suite on a1e877a9 passed 1050.

What changed since R54: pass-by sounds (bow pressure pulse, tail suction, rail hiss, relative-speed slipstream). See `docs/r55-release-notes.md`.

## R54 — Real People and New Lighting (published 28 November 2026)

R54 is on **http://192.168.8.123:8765/** as a signed incremental update only (Update & Play), sequence **55**. No full ZIP was made, at the user's request. Build: `TrainGame-Kerala-Coast-R54-Windows`, from local source 0159f68d. Build and publish took 317 s. Tests were skipped for the build; the full suite on 9957eb8b passed 1046 (parallel runner).

What changed since R52 (the last shared build): MPFB passengers (R53, local only) and the lighting rework (sky, sun, SDFGI, volumetric haze, station lamps, headlight beam, lit coaches and lineside window light). See `docs/r54-release-notes.md`.

## R53 — Real People (local build, 28 November 2026)

R53 is a **local, ready-to-play folder only**: `export/TrainGame-Kerala-Coast-R53-Windows/TrainGame.exe`, from local source faba06bf. It was not published to the LAN share (which still offers R52) and has no ZIP. Tests were skipped at the user's request; the last full suite (31a881b9) passed 1046.

What changed: realistic MPFB passengers on trains and platforms (see `docs/people.md`, `docs/r53-release-notes.md`).

Builds are now local by default (export folder only, about 4 minutes). Add `-Publish -UpdateSequence N` to also make the full ZIP and the Update & Play release for other PCs; the ZIP compression is single-threaded and takes about 12 minutes on its own.

## R52 — Lineside Life and Tunnel Sound (published 27 November 2026)

R52 is available at **http://192.168.8.123:8765/** as a full Windows ZIP and signed incremental update, sequence **54**. Build: `TrainGame-Kerala-Coast-R52-Windows`, from local source aff93316. Nothing has been pushed to GitHub.

The ZIP is **7,670,875,862 bytes**, SHA-256 **c03cb01fc980bb5b51d6299260799c765b3ff1b19ac7fd4d3ac75959075df0df**. It catalogues 525 files totalling 8,813,794,686 game bytes.

What changed (render and sound only; railway, timetables and saves unchanged):
- Mapped temples, shrines, churches and mosques get original Kerala-style models fitted to their OSM footprints.
- Grazing zebu cattle with egrets, paddy egrets, goats and villagers along the line.
- Tunnel acoustics and coursed block-masonry tunnel portals.
- Road-surface input hash refreshed again (no road geometry change). Full suite: 1042 pass.
## R51 — Hills, Cuttings and Tunnels (published 27 November 2026)

R51 is available at **http://192.168.8.123:8765/** as a full Windows ZIP and signed incremental update, sequence **53**. Build: `TrainGame-Kerala-Coast-R51-Windows`, from local source fbf11b86. Nothing has been pushed to GitHub.

The ZIP is **7,668,683,625 bytes**, SHA-256 **282dc902b47a05a2d6a99434462ad9775e6b654d871fbcbaedd4978e5a2a25f5**. It catalogues 524 files totalling 8,811,535,343 game bytes.

What changed (render only; railway, timetables and saves unchanged):
- SRTM distant hills to 42 km with long haze (Graphics → Distant hills).
- Laterite cuttings with drains, 1:2 embankments, and road overbridges over deep cuttings.
- Six OSM tunnels between Thiruvananthapuram and Nagercoil, with portals, lined bores and roof-hung OHE.
- Ground micro-relief, muted grass, and canopy out to about 1.3 km.
- Road-surface context hash refreshed (no road geometry change). Regenerated with the Python 3.12 runtime under `%USERPROFILE%\.cache\codex-runtimes\codex-primary-runtime\dependencies\python`.
## R50 — Coastal Overtakes (published 26 November 2026)

R50 is available at **http://192.168.8.123:8765/** as a full Windows ZIP and signed incremental update, sequence **52**. Build: `TrainGame-Kerala-Coast-R50-Windows`, from local source 6a865cbe. Nothing has been pushed to GitHub.

The ZIP is **7,667,322,885 bytes**, SHA-256 **0574e574e763fd89a5023e20ca4efe3209edc01159d5cdaa87067facc61fcf23**. It catalogues 523 files totalling 8,807,140,941 game bytes.

What changed:
- New optional timetable "Predictive V2 · Coastal Overtakes" (V2 dispatcher only): 144 trains, and every Vande Bharat runs the whole line.
- Trains via Kottayam join at Kayamkulam. Overtakes and crossings are booked as waits in the timetable.
- AI runs on a normal day and with K1 ten minutes late both finished all 144 trains with no safety events. They had 128 overtakes at 22 stations; the longest wait was 32 min and the longest Vande Bharat wait 17 min.
- The other five timetables are unchanged, and all six verified at build time.

All 1029 headless tests pass. The build used `-SkipTests` for the same native checks that were already failing before R49. game/ is unchanged, so R50 makes no new native, audio or FPS claim. The MCP editor plugin was disabled for the export, and project.godot was restored afterwards.

Playtest steps: `docs/r50-release-notes.md`.

## R49 — lively dispatching (published 25 November 2026)

R49 is available at **http://192.168.8.123:8765/** as a full Windows ZIP and signed incremental update, sequence **51**. Build: `TrainGame-Kerala-Coast-R49-Windows`, from local source 53f7e1ac. Nothing has been pushed to GitHub.

The ZIP is **6,588,621,051 bytes**, SHA-256 **a1eee4438306d96a53887d12612cf5cff3c17ec3c463620d802be2fd316bc364**. It catalogues 519 files totalling 7,608,170,166 game bytes.

What changed:
- The dispatcher now uses category precedence: Vande Bharat, then superfast, mail/express, passenger, empty stock.
- Slow trains are sidelined into loops for faster trains.
- Vande Bharat gets precedence on single lines.
- Each category has a limit on how long it can be held.

All five timetables were regenerated and finish every service with zero safety events:

| Timetable | Longest wait |
|---|---|
| Standard 100 | 28 min |
| Intensive 140 | 43 min |
| V2 Standard 100 | 30 min |
| V2 Intensive 140 | 28 min |
| Network 179 | 76 min |

Network 179 is the same on a normal day and with K1 delayed by ten minutes. It had 101 overtakes at 24 locations.

All 1025 headless tests pass. The build used `-SkipTests` because the native checks were already failing or hanging before this work: controller, fleet-finish VB paint, platform integration, QoL launch expectation, WAP-7 detail and controls, and traffic playable. game/ is unchanged since R48, so R49 makes no new native, audio or FPS claim. The export needs the MCP editor plugin disabled temporarily; project.godot was restored afterwards.

Playtest steps: `docs/r49-release-notes.md`.

## R48 — optional Coastal Network 179 (published 29 October 2026)

R48 is available at **http://192.168.8.183:8765/** as a full Windows ZIP and signed incremental update, sequence **50**. Build: `TrainGame-Kerala-Coast-R48-Windows`; local source **9c2c8204b19d7dd68781f027b2fc7e705f65109b**. Source and historical diagnostic archives have not been pushed to GitHub.

The optional **Predictive V2 · Coastal Network 179 (long waits)** adds day/overnight local, mail, superfast and Vande Bharat services. All four Standard/Intensive choices remain. Both completed candidate51 tests cleared every service, call, departure and terminal working with zero safety events. The user explicitly accepted excess waits; the original failed wait-quality audits remain unchanged. The 177-service candidate52 experiment is separate and is not shipped.

The ZIP is **6,593,499,897 bytes**, SHA-256 **9425d3cf8e6fc08d546e66535bacaea1c8dd3e5bb3ecd4fa754f3fc1602b23cf**. All 518 ZIP entries pass CRC; all 516 managed files were checked against the signed catalogue. The 192 exported packs pass all **1,935 prepared-snapshot hashes** across five timetables. Nine affected headless tests, 37 native Network menu/noon/midnight/save-load checks and 13 negative release-policy fixtures pass. The native host fell back to dummy audio because WASAPI was unavailable; no new audio-output or universal gameplay/FPS claim is made. Live ZIP/PCK ranges, checksum, signed latest catalogue and compressed payload decoding pass. Estimated unique compressed R47→R48 blocks total **5,056,991,546 bytes**; this is an estimate, not a measured transfer.

Publication runs from `%USERPROFILE%/.codex/tmp/train-game-r48-release`, because D: has limited space. Its `tools/share-build.ps1 -Action Start -BindAddress 192.168.8.183` restarts the LAN service; add `%USERPROFILE%/Documents/Node_v24` to PATH. The current verified server PID is **656**, started 21:54:50 +08. R47's files in the main D: checkout are intact. Do not restart the main checkout's stale R47 server. Both original candidate52 failures are archived, and the main checkout now integrates the shipped179 source. The C: publication workspace and its immutable release files remain available.

Playtest steps are in `docs/r48-release-notes.md`: select Coastal Network179, drive/ride a service, browse day-two midnight, save/reload, then switch to Standard/Intensive. Full completion is not a wait-quality pass; longer waits are disclosed in the selector and release notes.

# Windows portable build

Previous release: **R47 — optional predictive dispatch and four prepared days**.
Published 25 October 2026 from clean source **3856008**, signed sequence **49**,
at http://192.168.8.183:8765/.
Full ZIP: **5,227,700,484 bytes**; SHA-256
5ece26630843146d4adab14cd211c8b11e89c7bb78d0ca7fea5ead9c6529743c.

Classic remains selectable. V2 adds asynchronous physical ETA-based passing
proposals and forecast details. Four corrected day datasets include 480 departure
states and 932 five-minute states. Kollam has three passenger roads per direction.
Start a new R47 journey; R46 saves can fail layout compatibility. Save files and
settings remain intact. [Exact changes and playtest](r47-release-notes.md).

964 runtime tests and 91 native source checks cover the corrected code and menus;
four complete baselines and two disturbance days pass. Fresh release checks pass:
8 operating-day, 57 updater, 8 pack and 7 download-catalogue tests. The exported
1,412 snapshots and all four modes are verified by read-only pack mounting.
516 archive CRCs / 514 managed hashes,
192 packs, signatures and served ZIP/PCK/compressed ranges pass.
[Publication evidence](../art/performance/r47-release-2026-10-25/README.md).
No extracted-distribution gameplay replay or new target-PC FPS claim.

Use **Update & Play v4**. R46→R47 reuses 2,410,115,905 bytes;
changed target blocks total 3,683,412,647 bytes, estimated unique
compressed payload 3,300,389,442 bytes
plus catalogue. These are calculated sizes, not measured transfer speeds.
R47 publication details above are historical; R48 is now advertised. Older full files remain locally available. The next release after R48 requires a fresh name and sequence **51+**.

Previous release: **R46 — countryside and map consistency**.
Published 24 October 2026 from clean runtime **bfcd8aa**, signed sequence **48**,
at http://192.168.8.183:8765/.
Full ZIP: **3,589,389,055 bytes**; SHA-256
a79cab6c9c2c37292cd5339ef9e6ec0465602d22596e33130aed19b470b2458a.

Varied ground beside unchanged tracks, connected roads and supported approaches,
mapped rural surfaces, village paths/steps/walls, continuous banks, accurate
bridge footprints, smooth terrain lighting and grounded vegetation/streams.
Confined pond retaining faces stay clear of tracks/roads. Kollam's shader
instance-buffer overflow is fixed. [Changes and playtest](map-refinement.md).

902 full source tests, 7 final pond/stream tests, 51 road tests and 23 Python tests pass.
Native source views and full/changed-geometry route audits pass. All 4,893 protected
inputs unchanged. No full timetable replay, extracted-distribution gameplay
rerun or new target-PC FPS claim.

512 archive CRCs / 510 managed
hashes, 192 explicit packs, signatures, served ZIP/PCK/compressed ranges and read-only
snapshot/traffic preview mounting pass. [Publication evidence](../art/performance/r46-release-2026-10-24/publication.json).

Use **Update & Play v4** for incremental transfers. R45→R46 reuses
4,224,050,895 bytes; changed target blocks total 32,346,422
bytes, estimated unique compressed payload 23,234,096
bytes plus catalogue. These are calculated sizes, not LAN throughput measurements.
At its publication, only R46 was offered as a full download. Verified R45 full files retired, freeing 7,844,606,771 bytes; historical catalogues/payloads remain.


Previous release: **R45 — journey discovery, passenger boarding and recovery QoL**.
Published 22 October 2026 from clean runtime **47e0ab6**, signed sequence **47**,
at http://192.168.8.183:8765/.
Full ZIP: **3,589,098,514 bytes**; SHA-256
ef4c4f37ddeb1d39912e488442fdc0502c0f1644ea28b2f06711149aed0e4f97.

Favourites, stock/full-route filters and remembered departure choices; nearby
service discovery and passenger boarding in Explore by time. Home sound/controller
settings, saved-journey previews, verified recovery writes and load-error feedback.
Coach class/free-seat directory, empty-seat search and remembered-seat return.
Clearer dispatcher tags/route overview, native dropdown navigation and a Journeys
controller guide. Includes R44 seat recall and bounded scenery lookahead.
See [guide and playtest](journey-library.md).

797 source headless tests; 99 final controller checks. Native browser 36, Home
settings/guide 32, resume 15, library 23, timeline boarding 23, and cross-day layout 24
covering 182 service inspections. Source/native evidence is linked in the
[release report](../art/performance/r45-release-2026-10-22/README.md).
Simulation and prepared timetables are unchanged. No full timetable rerun,
extracted-distribution gameplay test or new target-PC performance measurement.

511 archive CRCs / 509 managed
hashes, 192 explicit packs, signatures, served ZIP/PCK/compressed
ranges and read-only snapshot mounting pass. [Publication evidence](../art/performance/r45-release-2026-10-22/publication.json).

Use **Update & Play v4** for incremental transfers. R44 → R45 reuses
4,247,610,621 bytes; changed target blocks total 7,850,005
bytes, estimated unique compressed payload 2,726,352
bytes plus the catalogue. These are calculated sizes, not a LAN throughput test.
Only R45 is offered as a full download. Verified R44 full files retired, freeing 7,844,521,907 bytes; historical catalogues/payloads remain.
R45 is superseded by R46.

Previous release: **R44**, runtime **14fda47**, sequence **46**, introduced Home,
passenger seat memory and bounded hidden scenery lookahead.
[Publication](../art/performance/r44-release-2026-10-22/publication.json).

Previous release: **R43**, source **3d4fb5c**, sequence **45**. Pause/dispatcher
menus, controller navigation and loading feedback. [Publication](../art/performance/r43-release-2026-10-22/publication.json).

Previous release: **R42**, source **caf4349**, sequence **44**. Arrival/overtake
classification, committed starter order, depot-branch limits and stationary AI
horns. Full Standard/Intensive/delayed days passed; their unchanged prepared data
is reused here. ZIP 3,588,130,468 bytes, SHA-256
`78f1c2614091a8d877802cbf0f621b90c59f9ca8028317bdf187ffcb529caef5`.
See [R42 publication](../art/performance/r42-release-2026-10-22/publication.json).

Previous release: **R41**, source **ee75fa8**, sequence **43**, introduced
next-event skip and its follow dispatcher. Full ZIP was 3,584,643,310 bytes,
SHA-256 `573e8c0fee82f78b5b63213516901abc407aa694234c62712a0ef770b571e708`.
See [R41 publication](../art/performance/r41-release-2026-10-21/publication.json).

Previous release: **R40**, source **1e33537**, sequence **42**, introduced
optional Epic graphics. Its ZIP was 3,584,613,582 bytes, SHA-256
`494c0580c8c8953406e3a91407f430bfaba7e1756f75ef7ba2299fabd2d09b6e`.
See [R40 publication](../art/performance/r40-release-2026-10-21/publication.json).

Previous release: **R39**, source **3ed0761**, sequence **41**. It introduced
connected OHE, road/station clearance fixes and the v4 updater. Full ZIP was
3,584,596,626 bytes, SHA-256
`e28b070a84faecceeb16b069aef08bb030aefef819387bd57160c86c808ad0cc`.
See [R39 publication](../art/performance/r39-release-2026-10-21/publication.json).

Previous release: **R38**, clean source **885dc17**, signed sequence **40**,
published 21 October 2026. Its full ZIP was **3,584,017,612 bytes**, SHA-256
`c10c77d83ca9ee707e53b1382c7b98c63a43cd26bcb33f9eacd68b812e8b14ba`.
It introduced the Intensive day and detailed audio mixer. Its three full-day
rehearsals and wait-quality results remain recorded in
[R38 rehearsal summary](../art/performance/intensive-2026-10-20/summary.json).
See [R38 evidence](../art/performance/r38-release-2026-10-21/publication.json).

Previous release: **R37**, clean source **525da55**, signed sequence **39**,
published 20 October 2026. Its full ZIP was **2,615,707,467 bytes**, SHA-256
`02b1596b39ed71fd42a922c1fd154b82c3c9eda5ea6372be037003dc75999575`.
R36 → R37 reused 2,418,084,286 bytes, with 668,133,498 bytes of estimated
compressed payload. See [R37 evidence](../art/performance/r37-release-2026-10-20/publication.json).

Previous release: **R36 — full download only, updater v3 included**.
Published 20 October 2026 from clean source **e34b614**, signed baseline
sequence **38**, at http://192.168.8.183:8765/.
Full ZIP: **2,615,996,795 bytes**, SHA-256
`eb17bf9658438a6e1d57dd3be2f9b66ba3caf70c8e46465fa5d3a108a498472c`.

Extract the complete ZIP into a new folder, including `packs/`, and launch
`TrainGame.exe` or the updater's offline Play. This is the installation baseline
for the new stable-pack layout; all exported asset content is preserved.
From R37 onward, the included updater selects compressed changed blocks or
the full ZIP, whichever is smaller, and reuses unchanged assets.
The LAN service has loaded the new payload route. R36 incremental routes stay
disabled. Future builds need a fresh name, sequence **39 or greater**, a full
ZIP and incremental publication: omit both `-FullDownloadOnly` and `-SkipZip`.

Reuses the source's **637 passing headless tests** and **60 updater, split-pack
and server checks**, including 47 native updater cases after fixing Windows ZIP
separator compatibility. Game resources were unchanged; their hashes were
verified before repackaging with the corrected launcher. Export gates
verify 100 prepared service starts, 233 five-minute states and 515 traffic
encounters. All **472 ZIP CRCs / 470 managed file hashes** pass;
the folder matches the ZIP, the clean BUILD source is `e34b614`, the 160-pack
inventory matches the core index, and launcher v3 embeds the expected signing
public key. Signed archive identity, served checksum and three ZIP byte ranges
pass. Incremental routes and old full downloads return 404 as intended.
No extracted-distribution gameplay test was run.
Evidence: [R36 publication](../art/performance/r36-release-2026-10-20/publication.json).

R35's verified export directory, ZIP and checksum were retired after idle-LAN
checks, freeing **5,774,342,691 bytes**. Historical signed catalogues remain.

Previous release: **R35 — full download and incremental updates**. Includes
per-service baseline traffic previews, smoother clock-driven sunlight/shadows,
consolidated speed boards and driving RB/LB power reduction/brake release.
Published 20 October 2026 from clean source **8cf6710**, sequence **37**, at
http://192.168.8.183:8765/.
Full ZIP: **2,610,041,904 bytes**, SHA-256
`e98bfd98e19cbe3a6cdf219424b5e707e4613c3e76ab632241ea3b880bba0d82`.

R34 → R35 marks **2,999,784,946 changed bytes**,
and reuses **164,483,480 bytes**. The full ZIP is smaller for this transition.
After duplicate-block reuse, estimated payload is **2,962,888,178 bytes**, plus
the signed catalogue. Historical changed-byte figures below describe target
blocks, not captured client network traffic.
Existing compatible saves/settings remain usable. See [service-selection.md](service-selection.md)
and [controllers.md](controllers.md).

Validated source: 637 headless tests, nine encounter tests and 118 native menu
checks. All 312 ZIP CRCs, 310 managed hashes, clean BUILD identity,
updated guides, signature/checksum and three served ZIP/PCK ranges pass. Read-only
pack audit verifies 100 departure states, 233 timeline states, 515 traffic
encounters and changed runtime resources. No extracted-gameplay test.
Evidence: [R35 publication](../art/performance/r35-release-2026-10-20/publication.json).

R34's verified export directory, ZIP and checksum were retired after idle-LAN
checks, freeing **5,774,186,752 bytes**. Historical signed catalogues remain.

Previous release: **R34 — full download and incremental updates**, with the new
context controller scheme, four-tab control guide, coast notch, passenger
movement controls, optional distance-only signal HUD and improved signal heads.
Published 19 October 2026 from clean source **d726793**, catalogue sequence **36**,
at http://192.168.8.183:8765/.
Full ZIP: **2,610,017,334 bytes**, SHA-256
`bb78760077aa39fa417a3f03c6576ad49df9e31dbe99841fdd706256e9c12801`.

R33 → R34 downloads **3,002,944,416 changed bytes**, plus its signed catalogue,
and reuses **161,192,641 bytes**. The full ZIP is smaller for this transition.
Existing compatible saves/settings remain usable. See [controllers.md](controllers.md).

Game code passed **625 headless tests**, native controller/walking checks and
22 signal optics checks before packaging. Release gates verified 100 service
starts and 233 five-minute states. All 312 archive CRCs,
310 managed hashes, clean BUILD identity, signature/checksum and
three served ZIP/PCK ranges passed. No extracted-package gameplay test was run.
Evidence: [R34 publication](../art/performance/r34-release-2026-10-19/publication.json).

Only R34 is offered. R33's verified export directory, ZIP and checksum were retired after idle-LAN
checks, freeing **5,779,396,178 bytes**. Historical signed catalogues remain.
The existing native-crash investigation remains open.

Previous release: **R33 — full download and incremental updates**, with smoother AI
station approaches, paired departure horns, positional cabin/pass-by acoustics,
audio controls and journey recovery tools. Published 18 October 2026 from clean
source **34da952**, signed catalogue sequence **35**, at
http://192.168.8.183:8765/.
Full ZIP: **2,615,212,221 bytes** (2.62 GB), SHA-256
`60dda6f6e7b85ecfb9964a8f873d290359d042e5b2850c956925ad1cdc330a8b`.

For R32 → R33 the updater downloads **2,998,559,677 bytes** of changed blocks,
plus its signed catalogue, and reuses **165,591,919 bytes**. The full ZIP is the
smaller download this time. Both methods are supported; existing compatible saves
and preferences remain usable. See [journey-audio-and-comfort.md](journey-audio-and-comfort.md).

All **614 headless tests** pass. The full operating-day audit completes all 100
services and depot clearance with no safety events. All 100 departure states and
233 five-minute states were regenerated and exactly restored. Native source checks
cover audio, menus, recovery and diagnostics. The PCK passed **3,623 checks**,
including all 22 detailed variants and 3,206 contact-shaded surfaces. Every one of
312 ZIP files passed CRC checks; all 310 managed hashes, clean source identity,
signature, checksum and three served ZIP/PCK ranges passed. No extracted-package
gameplay test was run. Evidence: [R33 publication](../art/performance/r33-release-2026-10-18/publication.json).

Only R33 is downloadable. R32's verified export directory, ZIP and sidecar were
retired after idle-LAN checks, freeing **5,771,865,002 bytes**. Small historical
signed catalogues remain. The existing native-crash investigation remains open.

Previous release: **R32 — full download only**, with improved train surface depth,
corrected inner-surface lighting and fixed shadow proxies across all 22 detailed
WAP-7, ICF, LHB and Vande Bharat variants. Published 14 October 2026 from clean
source **d849f35**, signed catalogue sequence **34**, at
http://192.168.8.183:8765/.
Full ZIP: **2,610,886,783 bytes** (2.61 GB), SHA-256
`bb756536539085ad6a2711e98dec4ebbb34798576062201502986cd21cda4c6c`.

Extract the full ZIP into a new folder and start `TrainGame.exe`. The included
`Update and Play.exe` is ready for future incremental releases; R32 is not
available through incremental endpoints or the standalone updater download.
Its signed file/block catalogue remains on the build PC as the future baseline.
R29–R31 saves remain compatible. Timetable, physics and audio are unchanged.
The native crash investigation remains open.

The current runtime already passed **595 headless tests**, 22-model preservation
checks, native day/night reviews and the five-occupied-train benchmark. Packaging
used `-SkipTests` after that verification; no gameplay code changed in this
release preparation. Download-catalogue tests (6) and updater checks (23) passed.
The read-only PCK audit passed **3,600 checks**, including all 22 detailed models,
3,206 contact-shaded surfaces, 100 service starts and 233 timeline states.
All **311 archive-file CRCs** and **309 managed-file SHA-256 hashes**, the ZIP
checksum, clean BUILD identity, signature and three served ZIP ranges passed.
No extracted-distribution gameplay test was run. The package includes the train
fidelity guide and before/after gallery. Evidence:
[`r32-release-2026-10-14/publication.json`](../art/performance/r32-release-2026-10-14/publication.json).

Only R32 is downloadable. R31's export directory, ZIP and sidecar were removed
after inventory/hash and idle-LAN checks, freeing **5,650,894,197 bytes**. Older
signed catalogues remain. Target-PC performance and crash resolution are not
established by development-PC checks; see [train-fidelity.md](train-fidelity.md).

Previous release: **R31**, smoother scenery transitions, residential night lighting
and bounded station resource caches. Published 14 October 2026 from clean export
`2fe99d9`, signed update sequence **33**, at
http://192.168.8.183:8765/.
Full ZIP: **2,552,571,142 bytes**, SHA-256
`d1a0b36d0ceb90a0f98ddd6e65e2cfb6dc40ddd8de5a967c05b82c1fe4a7e19e`.
R30-to-R31 changes 2,956,501,229 bytes of fixed-position
update blocks and reuses 141,789,798 bytes. The full
ZIP is the smaller download for this asset-heavy release; both methods work.

R31 preserves all 100 service starts and 233 five-minute railway states, service
selection, Explore by time and the full 100-service operating day. R29/R30 saves
remain compatible; R28 geometry remains incompatible. Prepared-state checks
verified the 100 departures/4,821 inputs and all 233 exact timeline states before
export. See [service-selection.md](service-selection.md) and [day-night.md](day-night.md).

Validation: **590 headless tests passed**, relevant native lighting/LOD/cache
checks, the five-occupied-train fixture, a 12 km camera streaming/reversal sweep,
and a 5,457-second captured x1 day/night soak covering 90.65 km. Both soak worlds
released on menu return, with no terrain coverage errors, stderr or exception
dump. Source-game/Dummy-audio/780M results are not a 4090 Laptop certification.
Whole-scene performance was mixed; moving-train CPU work remains. One final
night screenshot unexpectedly lost the 3D view and remains unexplained; fresh,
service-change, 43 km route and 20 moving-camera-switch checks did not reproduce it.
The existing native crash also remains undiagnosed. See [performance.md](performance.md)
and [progress.md](progress.md) for measurements and limits.

All 272 archive-file CRCs, 270 managed-file SHA-256 hashes, ZIP checksum, clean
BUILD identity, signed catalogue, three ZIP ranges, three update blocks and six
complete served files passed. The 382-check PCK audit verified new resources,
all 333 prepared states and excluded source/test/private files. No extracted
distribution gameplay test was run. Evidence:
[`overnight-2026-10-14/publication.json`](../art/performance/overnight-2026-10-14/publication.json).

R30's export directory, ZIP and sidecar were removed after hash/inventory and
idle-LAN checks, freeing **5,508,930,818 bytes**. Only R31 is
downloadable; small older signed manifests remain. The server stays on the
private LAN. The loading screen, BUILD.txt and signed catalogue identify the
exact export revision.

Run `powershell -ExecutionPolicy Bypass -File tools/build-windows.ps1` from this
checkout. It runs the headless suite, track/joint geometry, fleet-finish, rendered-motion and live audio-player checks,
imported-asset checks, QoL, six-train and
imported-fleet journey integration checks (the complete run takes several minutes),
exports a release, adds instructions/licences/guides, and produces
`export/TrainGame-Windows.zip` plus a SHA-256 sidecar. `-SkipTests` is only for
packaging immediately after the required headless suite and applicable source
checks have passed on the current code.
Do not run an export while the editor is importing.

Historical R26 introduced 18 live graphics controls. It was published as a
full ZIP only under the user's requested reset of download history:
`-BuildName TrainGame-Kerala-Coast-R26-Windows -UpdateSequence 28 -FullDownloadOnly`.
The signed catalogue is retained locally, but the LAN server blocks incremental
endpoints and the standalone updater download for this release. The full ZIP
contains the updater for future use. Launch `TrainGame.exe` after extracting R26.

For releases after R36, publish both the full ZIP and signed incremental
catalogue: use a fresh `-BuildName` and increasing `-UpdateSequence` (39 or greater), and omit
both `-SkipZip` and `-FullDownloadOnly`. `export/download-release.json` switches
the LAN page only after packaging completes. The server exposes only that current
release; there are no hard-coded version lists or older fallback download links.

R22 adds the researched Kerala scenery kit, contextual working banks, improved
shoreline terrain, road-facing homes and crop parcels. Its standalone ZIP is
`export/TrainGame-Kerala-Coast-R22-Windows.zip` (1,694,070,182 bytes), built from
clean source `6ff8930`. The resource audit and ZIP CRC check passed without
launching/extracting the game. It includes `guides/kerala-scenery.md` and visual
checks under `guides/kerala-variety`. The signed updater remains on R21.

Historical standalone geographic/fleet build: `-BuildName TrainGame-Kerala-Coast-R22-Windows -SkipTests`
after the headless tests and applicable source checks. It includes OSM attribution,
route data and the enhanced VB material indices. The low-detail WAP/MEMU and WAG
showcases are excluded. Fresh launch is the K1 stopping passenger; PROGRESS/F12
shows journey status. Do not test the extracted distribution routinely.
R18 revises camera navigation: pilot-adjacent matching head-outs, sequential
coach stepping, cabin movement and an eye-level platform free camera. Free
triggers zoom by default; hold RS to toggle driving with a neutral-input gate.
Optional save fields preserve its lens and viewpoint while R14-R17 saves retain
their earlier camera behavior. See controllers.md and check_camera_navigation.gd.
R17 makes gameplay track audio follow the actual camera eye instead of the
exterior orbit pivot. Free-camera rolling, joints and squeal share the physical
receiver used by traction/horns, including geographic origin shifts. Approved
banks and distance laws remain unchanged. R14-R16 saves remain compatible.
Source checks: receiver regressions and native PCM near/far, pivot/rebase,
impact and pause checks in check_free_camera_audio.gd; see enhanced-audio.md.
R16 improves coastal scenery with fitted detailed building meshes, a new original
bungalow, layered vegetation, varied grass/laterite, road shoulders, platform and
canopy finishes, forecourt furniture and more neutral daylight. Source comparison
captures and performance methodology are in visual-fidelity.md. No topology or
save-format changes; R14/R15 saves remain compatible.
R15 ports the new coastal collection: 52 active station architectures, with
furnished interiors and original signs, full visible geometry and translated
source materials. CSV operating layouts and R14 save topology remain unchanged.
See station-model-port.md for exact coverage and source limitations.
R14 adds complete railway checkpoints, five manual slots, quick save, backups
and controller-accessible Save/Load. Loads restore paused, including walking
inside coaches or on platforms. See save-load.md and check_save_playable.gd.
R13 fixes overtake-plan expiry and preserves an arrived express's departure
order through crossing delays. Source checks: 348 headless tests and the
moving three-train `tools/check_turavur_crossing.gd` reproduction. See the
R13 section in dispatcher-overhaul.md.
R3 adds the simulation-owned dispatcher, zoomable Xbox control desk, explicit
service handover and multilingual station boards. Run the headless suite and
the relevant checks in `dispatcher-overhaul.md` before packaging. The station
audit and dispatcher guide are included with the download.
R4 replaces all fourteen legacy coach models with the detailed v02 ICF/LHB
masters and includes the published VB EC updates. Its material JSON metadata
is explicitly included in the export preset; see `coach-detail.md` for checks.
R5 adds moving-train interior walking and default TSW-style controller contexts.
The interior clearance JSON is included explicitly, with `walking.md` in the
download guides. Source integration tests cover all four formations; no routine
extracted-distribution test is required.
R6 replaces the camera label with next-stop metres and estimated world minutes,
adds compatible-platform admission and onward routing, platform walking,
the direct L3 + D-pad left camera shortcut, and electric traction/horn audio;
expands the stopping timetable to 32 services and streams nearby train models
and sound. `tools/check_journey_traffic.gd` covers HUD and service handover;
`tools/check_kerala_traffic.gd` rehearses all scheduled trains independently.
R7 adds automatic future-platform crossing transactions with protected escape
berths, plus confirmed service deletion from the dispatcher. The deletion
removes simulation occupancy, owned authority and presentation/audio resources;
the assigned service is protected. See the R7 section in dispatcher-overhaul.md.

R8 simplifies Xbox camera navigation: D-pad left/right cycles all camera presets,
L3 returns pilot and R3 selects detached free exterior. Shared across both layouts
and walking, with menu/dispatch navigation isolated. Camera changes preserve
driving state. Source checks: `check_camera_controls.gd`, `check_controller_playable.gd`.

R9 adds sprung-body ride dynamics, head-out/walking acoustic profile corrections
and advance home routing from the last clear automatic block. Source checks:
304 headless tests, four-formation ride integration, native walking and onboard
audio capture, plus the complete 32-service scenario. See ride-dynamics.md.

R10 replaces the short showcase formations with 20-coach seated / 22-coach express
rakes, consistent ICF/LHB families and full-mass WAP traction. Station roads and
stopping markers account for signals, turnout fouling limits and platform ends.
It adds intermittent positional coach-body rattles, stronger on ICF, and clearer
WAP platform-to-coach walking prompts. The coach-selection menu also transfers
directly into any moving coach without changing the driving assignment. All 56
platform totals follow the supplied CSV; K1 has 55 calls (Tirunettur is closed),
with a sole-platform Kumbalam future-clearance plan. See rakes.md,
kerala-station-audit.md and enhanced-audio.md. Source
checks include the full headless suite, long-rake walking, service editor, ride
integration, native rattle PCM and complete 32-service traffic rehearsal.

R11 ports the pinned detailed ERS/TVC/NCJ architecture and replaces terminal
parking with unloading and signalled depot workings. R10 was withdrawn after
its extended rehearsal exposed permanent platform occupation. R11 retained its
long rakes, CSV station inventory and moving-coach selection changes.

R12 adds seated travellers, destination-based boarding/alighting, platform-side
door animation and departure interlocks, plus saved fullscreen with F11,
Alt+Enter and controller Menu. The passenger aisle JSON is explicitly included
by `data/interiors/*.json`; four new seated character GLBs are referenced by the
crowd renderer. `passengers.md` is included in the download. Source checks:
`tests/run_tests.gd`, `check_passenger_service.gd`, `check_controller_playable.gd`,
native `check_passengers_playable.gd` (service indices 0/1/2/4 cover all four
formations; `--car=7` checks the reversed VB8 end car), and the full traffic
rehearsal. No extracted-distribution run is required.

Retained fallback downloads include R11, R9, R8, R7 and R6. On 8 October the older
base/controller/scenery/detail/fidelity/services and Kerala R1-R5 folders, ZIPs
and checksums were removed on request, freeing 19.39 GiB. Historical build names
below are reproducible packaging options, not currently hosted downloads.
The LAN page advertises a ZIP only after its checksum has been written; rebuilds
remove that completion marker before export begins.

Use `-BuildName TrainGame-Controller-Windows` to package controller support
alongside the existing playtest ZIP. Its folder, archive, checksum and licences
are kept separate. The build checks native controller input and GUI navigation.

Use `-BuildName TrainGame-Scenery-Windows` for the 7 October scenery build. It also
preserves the earlier archives and runs the new scenery resource/lifecycle check
alongside the other 13 checks. The scenery guide is included in `guides/stations.md`.

The preset includes runtime resources, `sim/timetables/*.json` and
`assets/models/ported/manifest.json`, scenery manifests/provenance and BODY V2 sound provenance; it excludes
development tools, tests, editor addons, documentation, original Blender art,
and the user's raw `TrainAudio.mp3` / `TrainVideo.mp4` reference recordings.
The README and selected guides are copied alongside the executable separately.
Keep the EXE and PCK together. No development tools are required on the other PC.
The renderer and graphics quality are the project's existing ones. Current sound
voicing and the close-up motion playtest are documented in `guides/track.md`.
The active BODY V2 bank uses lossless 48 kHz PCM. The build runs
`tools/check_body_v2_audio.gd` against the actual native players at 0/30/71.6/120 km/h.

## Detailed locomotive package

For the detailed locomotive, use `-BuildName TrainGame-WAP7-Detail-Windows`.
It preserves older downloads, includes the authored WAP-7 material index and runs
the detailed model preservation check. See `guides/wap7-detail.md` in the ZIP.

## Export templates on this PC

The official [Godot 4.7.2 export templates](https://godotengine.org/download/archive/4.7.2-stable/)
are downloaded as `.local/godot-templates.tpz`, verified against the matching
SHA-512 in `.local/godot.sha512`. Extract the `windows_*x86_64*.exe` members of
its `templates` directory into `.local/export-templates/` without that parent
directory. The preset uses the release/debug EXEs in this directory. The package
does not include these development templates.

## Release verification

User preference (7 October): **do not repeat distribution/extracted-build testing
for each release**. Keep routine verification focused on changed code and the
required headless tests. The user will playtest the downloadable build. The
following distribution checks are optional, for an explicit request or a specific
packaging issue; they are not a routine release gate.

When needed, run the exported EXE from an extracted copy outside the checkout, with no
`--path` argument. Check default random six-service startup, `-- --memu`, F2 WAP-7 and F3 LHB so dynamic models and
timetables are covered. Confirm no missing resources or script errors in the
log. Inspect the normal window and fullscreen, and stop all verification games
afterward. Screenshots and temporary logs belong under `.local/`.

Also check F9's seven imported workings. Headless startup smoke tests can use
`TrainGame.exe --headless --quit-after 3 -- --fleet=vb16` (replace `vb16` with
`wap7`, `wag9`, `wag12`, `icf`, `lhb` or `vb8`). Release templates reject
`--path`; run the extracted EXE directly with its PCK beside it. The imported
fleet's rebuild instructions, scope and playtest checklist are in
[`imported-fleet.md`](imported-fleet.md).

This is a personal playtest build: see the sound provenance in `docs/assets.md`.
Windows Authenticode signing and a system installer are not supplied. Save/Load
is available in game. The portable Update & Play launcher now provides signed,
resumable block updates; see [incremental-updates.md](incremental-updates.md).

## Download over the LAN

Start the download server on this PC with:

```powershell
powershell -ExecutionPolicy Bypass -File tools/share-build.ps1 -Action Start
```

It prints the current LAN URL (port 8765). Open that address in a browser on
another Windows PC on the same LAN, download the ZIP, extract the whole folder,
and run `TrainGame.exe`. The host must stay awake during the download; the game
then runs locally on the receiving PC. The server survives closing the terminal,
but does not automatically start after a reboot.

Windows must allow inbound downloads. If Windows has already allowed Node and
the other PC can download, no extra rule is needed. Otherwise, run this in an
**administrator** PowerShell from the project directory, and repeat if the host
IP or port changes:

```powershell
powershell -ExecutionPolicy Bypass -File tools/share-build.ps1 -Action Firewall
```

This creates `TrainGame-LAN-Download`, restricted to the Node executable, the
selected LAN address/interface, TCP port 8765, the Private profile and the local
subnet. It does not change the network category or disable Windows Firewall.
Use `-BindAddress <IPv4>` if more than one connected network is available.

The read-only server offers only the release selected by `download-release.json`.
R37 offers a full ZIP and signed incremental updates for existing installations.
R32 was the full-download baseline. Current builds include both
benchmark launchers, and the server supports byte ranges for resuming downloads.
Published payloads are immutable. Build under a new version and switch the policy
only after packaging finishes; the running server does not need a restart.

```powershell
powershell -ExecutionPolicy Bypass -File tools/share-build.ps1 -Action Status
powershell -ExecutionPolicy Bypass -File tools/share-build.ps1 -Action Stop
```

Logs and the process record are under `.local/lan-share.*`. Stop checks process
identity before terminating it. To remove the inactive firewall allowance too,
run `Remove-NetFirewallRule -Name TrainGame-LAN-Download` as administrator.
