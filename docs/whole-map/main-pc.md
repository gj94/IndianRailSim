# What the main PC does for the whole-map day

**This page is of the 582-train day (R134). For the day of 733 trains: `main-pc-733.md`.**

This branch, `next/whole-map-day`, holds main as of R133 (1362f7de) and the finished day: 582 trains, recorded, checked, packed and
sealed on PC A. After the merge of R131 to R133 every sealed state was replayed with the merged code (`replay-proof.json`), and the tests
were run again. So nothing of the day has to be made again on the main PC; what is left are the native library, the states' download, and
what needs a graphics card.

In this order. `re-make.md` says the same at length and is the manual when something fails. PC A is the one with weak graphics,
where everything that needs no picture was done; its times are given, the main PC should need less.

| | Step | Command | Time | Graphics card |
|---|---|---|---|---|
| 1 | **Build the native library.** The dispatcher's branch changed it; with an old one the scripts do its work, slowly. Close the game and the editor first. | `tools\native\railcore\build.bat` | 3 min | no |
| 2 | **Check that it is the new one** (below). | `certutil -hashfile .local\native_bin\railcore.dll SHA256` | 1 min | no |
| 3 | The day: fetch it, or make it (`re-make.md` steps 2 to 7). | see below | a few minutes to fetch; about 2.5 h* to make | no |
| 4 | **The voices**: 1,796 clips, 449 in each of Malayalam, Tamil, Hindi and English (119 train numbers, 330 names each). About 130 min of speech. | four commands below | about 45 min* | **yes** |
| 5 | Import, and commit the `.gd.uid` files it writes for new scripts. | `<godot> --headless --path . --import` | 5 min* | no |
| 6 | README.md and CLAUDE.md. | `git apply --ignore-whitespace docs/whole-map/main-pc.patch` | 1 min | no |
| 7 | **Ask the user**, then delete the older candidate and its test ("The older candidate" below). Until then `test_extension_services.gd` is red: it compares that candidate with the day of before, which is no longer the game's. | | 5 min* | no |
| 8 | All tests. | `powershell -File tools\run-tests-parallel.ps1`, `node --test tests/day_seal.test.mjs tests/pack_day.test.mjs tools/audio-source/coach-rattle.test.mjs` | about 3 h of one process on PC A, all 407 files | no |
| 9 | Look at the list in `game.md`, "To look at on a PC with a graphics card"; frame rate first. | | 1 h of a person* | **yes** |
| 10 | The day's release, the build. | `re-make.md` step 10 | as always | shaders |

Times marked * are estimates; nobody has measured them for this day.

## What comes with the branch, and what is made there

"Take" means: it is in git on this branch and is right on the main PC as it stands. It stays right only while nobody changes `sim/`,
`data/routes/kerala_coast` or `tools/native/railcore/src` in a later merge; if one of them changes, see the last line of this section.

| Result | Size | Main PC |
|---|---|---|
| The timetable and the day's words (`art/timetables/kerala-round-the-clock*.json`) | 1.4 MB | **take** |
| The day's lists, audits, traffic table, card with the benchmark's arrival, seal (`data/timetables/round_the_clock/**/*.json`) | 15 MB | **take**, only together with the saved states below: the lists hold their checksums |
| The saved states (`data/timetables/round_the_clock/{starts,times}/*.bin`) | 669 MB, 966 files, one `.tar` | **fetch** from the release `next-whole-map-day` (below); if that fails, make them again (steps 2 to 6), which writes new lists too |
| Where rocks can fall (`data/scenery/cuttings.json`), made again for the new tracks | 134 pieces of track instead of 165 | **take**. With the new loops switched off PC A makes main's list to the last row, so the ground data are the same |
| The list of short drives (`starts/drives.json`) | 0.1 MB | **take** |
| Tests' results | | take as a hint; **run again** there: another PC, another library build |
| The native library (`.local/native_bin/railcore.dll`) | 1 MB | **make**: a build of its own, not in git |
| The voices (`assets/sounds/announcements`, 1,796 clips) | about 65 MB, as the 3,197 of now | **make**: they need the graphics card; then commit them |
| `.gd.uid` files, `.godot/imported` | small | **make**: `--import`; commit the `.uid` files |
| The prepared railway and scenery (`data/prepared/*.bin`) | 32 MB and more | **make**: the build does it by itself (since R133 `train_shapes.bin` too) |
| README.md, CLAUDE.md | | **apply** the patch |

If `sim/` or the library's source does change before the build: `node tools/reseal-day.mjs --jobs=N` proves by replay that the day is still the same and
seals it again. If it says the day is another, or if the map changed, the day must be made again.

## What is known in this version

- **Stops on the far side:** some trains call at the loop across the other main line though one on their own side stands empty: of 8,073 calls in one day (older code than this) 35 as booked, 16 of them for no reason found, and about 25 more moved there on the way; the mend is for the next version (`dispatch.md` section 16).

- **Fewer kinds of train than before.** The day has 10 kinds where the day before had 14. All 385 trains of LHB and ICF coaches run behind a
  WAP-7. No train at all has a WDM-3A, WDM-3D, WDP-4 or WDP-4B, the DEMU or the Vistadome coach (190 of the 458 trains of the day before had one
  of those, or LHB coaches behind a WDP-4D, WAP-4 or WAP-5). WAP-4 (Humsafar, Garib Rath: 14 trains), WAP-5 (Tejas, Amrit Bharat: 11) and WDP-4D (Antyodaya: 8)
  are still there. Nowhere is it written that this was meant. Another locomotive is another train to the simulation, so changing it means
  recording the day again.
- **Flatter banks beside the new loops.** The game levels the ground as wide as a station's outermost track, over the station's whole
  levelled area (about 1.25 km each way), and along any piece of track with one end more than 6 m off the line
  (`game/geographic_earthworks.gd`, an older rule). The loops widen both, so at 35 of the 196 places where main had a bank by the line the
  ground is level now, also where the loop itself is further on. A mend belongs in a later version, with `cuttings.json` made again.

## Tests that are red on purpose

| Test | Why | Green when |
|---|---|---|
| `test_station_announcements.gd`, `test_the_shipped_bank_says_every_service_of_the_day_in_each_language` | the new trains' numbers and names have no clips yet ("S001 arriving in ml ...") | the voices are made (step 4) |
| `test_extension_services.gd`, `test_the_days_own_services_are_as_they_were` ("K1 is not as the day has it") | it compares the older candidate with the day of before | it is deleted with the candidate (step 7); nothing else turns it green |

All 407 test files were run on PC A on the merge with R131 to R133: 3,012 passed; red were these two, and three that this branch has mended since
(the list of short drives, the two about the locals over the whole map). Any other red test is a fault. Both are green on main at 1362f7de with main's own day.

## The older candidate

**Deleted on the main PC on 27 December 2026** with its words and its test, as the user said ("We will build on top of this full TT going forward"); it stays in git's history. The tools that read it
read the day itself now, and `check_catalogue.py` has lost its candidate column. In `tools/whole_map/test_checks.py` three of 18 checks are red with the day: two were red with the candidate too
(the wait at a signal names trains of an older day's audit; the disturbed days compare a later map), and "all the overtakes found are booked": some overtakes the day makes, as M116 by M119 at AFK, are not in
the timetable's `passers`. For the PC that makes the next timetable to look at. What follows is as it was before.

Not made on this branch and not deleted here. What each file was for:

- `art/timetables/kerala-extension-candidate.json`: a trial day of before, the 458-service day with trains of the Madurai and Pollachi lines added
  (`docs/extension-plan.md`, section 13). It was never the game's day; the whole-map day takes its place.
- `art/timetables/kerala-extension-candidate.about.json`: the name and words that trial day would have had.
- `tests/test_extension_services.gd`: that the tool which wrote the candidate (`tools/author_extension_services.gd`) left the day's own trains alone.

Others still read the candidate. With it, change:

- `tests/test_track_fouling.gd`, `test_no_service_is_a_suburban_emu`: take its path out of the list, or the test fails.
- `tools/check_desk_reach.gd`, `check_service_browser.gd`, `drive_services.gd`: their pack when none is given; always give `--pack=`, or name the day's.
- `tools/whole_map/disturbed_days.py` (where the line is busy), `tools/whole_map/test_checks.py` and `tools/timetables/whole_map/check_catalogue.py`:
  they compare with it, and do not run without it. Keep the `.json` as long as these are wanted.

## The native library

Two builds of the same source have different sums, so there is no one right sum. Note the sum before the build; after it, it must be another.
Known sums: `7bee53a1...` is the old library (R130), on PC A; `e35b99e6...` and `9ca49f60...` are two builds of the new source.
The game says it itself: a library
without what the scripts ask of it is refused, with the line `The railcore library is older than the scripts: build it again`, and the
scripts do the work, right but slowly. So run

    .local\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd -- --files=test_station_approach.gd,test_ring_ways.gd

with `TRAIN_GAME_NATIVE_CORE=1` (under a minute): 15 passed **and no such line**. The tests pass with an old library too, for then the scripts
are what is tested; the line is what tells. Tried with the library of before (`7bee53a1...`). It asks for `set_standing` only; a later
change of the source that adds no call is not noticed.

## The day

**Fetch it** (a few minutes, no graphics card). The saved states made on PC A are a release of the private repository
`gj94/Train-Game-Work`, named **`next-whole-map-day`**. With this branch checked out and `gh` signed in:

    node tools/day-release.mjs fetch

That is all. It downloads the release's `.tar` files, compares each one's SHA-256 with `data/timetables/round_the_clock/day-release.json`
(in git, on this branch), takes the old day's states away only when they agree, unpacks the new ones into
`data/timetables/round_the_clock/starts` and `.../times`, and counts them. Then:

    node tools/day-release.mjs check          "next-whole-map-day: 966 states in place"
    node tools/reseal-day.mjs --check         "sealed (replay check)"

By hand, if `gh` will not do it: download the files into an empty folder, `certutil -hashfile NAME.tar SHA256` against `LIST.txt` of the release (or
`day-release.json`), delete the old `.bin` files in the two folders, and
`C:\Windows\System32\tar.exe -xf NAME.tar -C data\timetables\round_the_clock` for each. Several parts are whole tar files of their own: nothing has to be joined.
The release and the commit belong together: another commit's `day-release.json` names another release.

**Or make it**, `re-make.md` steps 2 to 7. Measured on PC A for the 582 trains, with other work beside it:

| Step | PC A | Memory a process |
|---|---|---|
| 2. Normal run with saved states | 128 min | 1.3 GB, more towards the end |
| 2. Delayed run (beside it) | 107 min | 1.3 GB |
| 3. Restore check, 966 states, one process | 83 min | **2.0 GB** |
| 4. Install | 2 to 4 min | |
| 4. Traffic table | 30 s | |
| 4. Packing, two processes (6,968 MB become 668 MB) | 88 min | |
| 5. The benchmark's arrival | 1 min | |
| 6. The seal, two processes | 31 min | |
| 7. The short drives, two at a time | 2.4 h for 112 drives, four processes most of the time | |

The restore check starts as many processes as `--jobs` says (12 unless told otherwise): 12 want 24 GB free. A recorded day takes 7 GB of disk,
and as much again when installed, until it is packed.

## The voices

    py -3 tools/announcements/build_bank.py --jobs --new
    C:\TrainGameTTS\venv\Scripts\python.exe tools/announcements/render_indic.py
    py -3 tools/announcements/build_bank.py --suspects
    py -3 tools/announcements/build_bank.py --finish --new

The second one speaks them; it can be stopped and goes on with what is left. `--suspects` names clips that came out too short: speak
those again. `--need` before and after says what is missing (now 1,796, then 0). All 1,796 can be said from `texts.py`. If the
timetable changes again, run `--need` again: the numbers of clips change with it.
