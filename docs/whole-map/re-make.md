# Switching to the whole-map day

For the main PC. `PACK` is the planner's finished pack, `art/timetables/kerala-whole-map.json`, with its words
beside it, `kerala-whole-map.about.json`. Everything runs from the project's folder. Times marked * are from the
458-service day on the main PC, scaled by services times hours of travel (about 1.35); the others were measured
here. Nothing here has been run to the end: no recording was made on the PC this was written on.

**Room:** 8 GB free for the recording (`.local/day/normal`, about 7 GB*), 0.7 GB for the finished day, 0.7 GB for
the release file. Memory 1.3 GB a Godot process. **Time:** about 5 h of the PC, of which 1 h of the graphics card
for the voices, and 20 min of a person before the playtest.

## 0. Before

0. **The native library is this tree's.** The dispatcher's branch changed `tools/native/railcore` (`rail_track.cpp`); an old
   `railcore.dll` is refused and the scripts do its work, slowly.

       tools\native\railcore\build.bat                     (3 min; close the game and the editor first: a loaded DLL is locked)
       certutil -hashfile .local\native_bin\railcore.dll SHA256

   Two builds of one source have different sums, so the sum only shows that it is **not** the old one (the one of before the
   build: note it first; on the PC this was written on `7bee53a1...`). The game says it itself: a library
   without what the scripts ask of it is refused, with the line `The railcore library is older than the scripts: build it again`, and the
   scripts do the work, right but slowly. So run

       .local\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd -- --files=test_station_approach.gd,test_ring_ways.gd

   with `TRAIN_GAME_NATIVE_CORE=1` (under a minute): 15 passed **and no such line**. The tests pass with an old library too, for then the scripts
   are what is tested; the line is what tells. Tried with the library of before (`7bee53a1...`). It asks for `set_standing` only; a later
   change of the source that adds no call is not noticed.
1. The branches with the dispatcher's rules, the planner, the checks and this are merged; the working tree is clean.
2. The owner has settled the day's **name and words** (`{services}` and the like are filled in from the pack):
   `node tools/install-day.mjs --card --pack=PACK` prints them as the game will show them, with the counts, the
   terminals of the Vande Bharats and `k1_departure_s`. `vande_bharat_faults` must be empty.
3. The pack was planned on this railway: `loops`' stations and the mended platforms are on (`TRAIN_GAME_MAPPED_LOOPS`
   not set in the environment, here or in any step below). A pack planned before them fails to load, saying where;
   `tools/move_calls_to_platforms.gd` repairs one whose platforms moved.
   `<godot> --headless --path . --script res://tools/survey_stations.gd -- --pack=res://PACK` must print no `ERROR`.
   If tracks or platforms moved since 27 December 2026: `survey_scenery_on_railway.gd` too (22 minutes, 3.2 GB; `docs/whole-map/game.md`).
   If a track has moved since: `... res://tools/build_track_fouling.gd` (seconds; the list of tracks too close together), `...
   res://tools/maps/build_level_crossings.gd -- --fit-only` (2 min, 1.1 GB), commit both, and plan the pack on that.
4. The pack is good: `python tools/whole_map/day_quality.py PACK` (seconds), and
   `<godot> --headless --path . --script res://tools/check_day_pack.gd -- --pack=res://PACK` (a minute).
5. The game takes it: `... res://tools/check_service_browser.gd -- --pack=res://PACK` (3 min) must end `BROWSER 0 failures`.

## 1. The pack becomes the day's

    cp art/timetables/kerala-whole-map.json       art/timetables/kerala-round-the-clock.json
    cp art/timetables/kerala-whole-map.about.json art/timetables/kerala-round-the-clock.about.json

The id stays `round_the_clock` (saved journeys, settings and the drives know it by that). No other file says how
many services there are: the count, the name, the description and the benchmark's arrival come from the day's
card, `starts/day.json`, which step 4 writes.

`tests/test_extension_services.gd` compares the older candidate with the day before it and is red from here on: ask the user, then delete it with
`art/timetables/kerala-extension-candidate*.json`; `main-pc.md`, "The older candidate", says who else reads them.

Commit now (`git commit` of `art/timetables`): step 6 notes in the seal whether the timetable and `sim` were committed.

## 2. The two runs (side by side, about 1 h 15*)

    set TRAIN_GAME_NATIVE_CORE=1
    <godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --snapshots --defer-verify --output=.local/day/normal
    <godot> --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --delay=600 --delay-at=K1_DEPARTURE --output=.local/day/delayed

`K1_DEPARTURE` is `k1_departure_s` of the card (26100 on the old day, when K1 left at 07:15; it moves with K1).
Both must end without a stuck train: a run says `ok` in its `audit.json`. If one locks up, stop: nothing is
installed yet, and the present day goes on working.

## 3. Every saved state restores (12 processes: about 10 min*; one process on the PC with weak graphics: 90 min)

    node tools/verify-checkpoints.mjs .local/day/normal

**Memory: 2.0 GB a process** (measured), so 12 processes want 24 GB free; give fewer with `--jobs=N`. It lays the railway out once and
restores every state on that copy, as the packaged game does (`tests/test_prepared_railway.gd`: the copy is the railway). One part of
24 (40 states) alone took 216 s so, and 948 s with the railway laid out anew for each state (`--laid-out`).

With `--resume` it works in 24 parts, keeps those that passed when it is stopped, runs one process unless `--jobs` says more, and starts
one only with 4 GB (`--free=4`) free beside what the ones just started will still take.

## 4. Install, tables, packing (about 25 min*)

    node tools/install-day.mjs .local/day/normal .local/day/delayed data/timetables/round_the_clock
    node tools/service-traffic.mjs .local/day/normal data/timetables/round_the_clock
    node tools/pack-day.mjs data/timetables/round_the_clock --before-proof

The installer refuses a day in which a train is unfinished or the audit found a fault, the Vande Bharats do not start and
end where they are named for, or fewer trains overtake than the old rule asks. It is the only installer now;
`tools/install_overtake_day.mjs` can be deleted once this day is in (the old day's seal holds its checksum, so not
before). Packing also takes away the old day's states.

## 5. The benchmark's arrival (5 to 15 min)

    <godot> --headless --path . --script res://tools/choose_benchmark_arrival.gd

Picks a train that runs into a big station with others standing in it, follows it in, and writes it on the card.
`--station="Madurai Junction"` asks for one there. Before the seal, though the seal does not cover it.

## 6. The seal (about 10 min*)

    node tools/reseal-day.mjs --bootstrap --force
    node tools/verify-timetable-variants.mjs
    node tools/reseal-day.mjs --check

The last must say `sealed (replay check)`.

## 7. The short drives (about 2 h, two at a time)

The old list is for the old day and the game drops it by itself; until this is done it offers drives from booked times.

    <godot> --headless --path . --script res://tools/prove_drives.gd -- --find
    <godot> ... res://tools/prove_drives.gd -- --prove --shard=0/2      (and 1/2 beside it)
    <godot> ... res://tools/prove_drives.gd -- --install

## 8. The voices

    py -3 tools/announcements/build_bank.py --need
    py -3 tools/announcements/build_bank.py --jobs --new
    C:\TrainGameTTS\venv\Scripts\python.exe tools/announcements/render_indic.py
    py -3 tools/announcements/build_bank.py --suspects
    py -3 tools/announcements/build_bank.py --finish --new
    <godot> --headless --path . --import

`--need` with `--pack=PACK` says it before the day is in, so this can be done first of all. If it names words
without a Tamil, Hindi or Malayalam form, put them into `tools/announcements/texts.py`. Without the clips the
game still announces: it leaves out the number or name it has no voice for.

## 9. Tests, and the words in the documents

    <godot> --headless --path . --script res://tests/run_tests.gd
    node --test tests/day_seal.test.mjs tests/pack_day.test.mjs tools/audio-source/coach-rattle.test.mjs

`--import` in step 8 also writes the `.gd.uid` files of the scripts that are new on these branches: commit them.

`README.md` and `CLAUDE.md`: the lines in `docs/whole-map/game.md`, "Lines for the main PC".

## 10. The day's release and the build

    node tools/day-release.mjs pack day-rNNN
    node tools/day-release.mjs publish

then commit `data/timetables/round_the_clock` (with `day-release.json`), and build and publish as always.
Another PC then gets the day with `node tools/day-release.mjs fetch`; or it makes it itself with
`tools/prepare-day.ps1`, which needs no edit for a new day.

## 11. What someone must look at

See "To look at on a PC with a graphics card" in `docs/whole-map/game.md`.

## Going back

The old day is commit `d626770e` with release `day-r128`: `git checkout d626770e -- art/timetables data/timetables`,
`node tools/day-release.mjs fetch`. The railway and the dispatcher's rules have changed since, so go back with the
code too. (`TRAIN_GAME_MAPPED_LOOPS=0` lets the new code load the old day, for a comparison; it is not sealed so.)
