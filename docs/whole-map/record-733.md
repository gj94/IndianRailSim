# Recording edition 8 on PC A (28 December 2026)

**Done in the night to 29 December 2026: sealed at 00:01.** What it took is under "How it went" at the end; the times in the table are the estimates made before.

The chain from the accepted plan to a sealed day, for the tree `C:\w\wm-join`, branch `next/tt4-join`. **It starts only on the coordinator's word, after the seven days.**
Pack: `art/timetables/kerala-whole-map-8.json` (sha256 `84df0fea...`, 733 services). `re-make.md` is the manual when a step fails.

**From the first run to the install nothing under `sim/`, `data/routes/`, `tools/` or `art/timetables/` may change in this tree**: the installer compares every file with the run's.

## Before

- **Disk:** 216 GB free on C:. At most about 35 GB is wanted for a time (recording 10, the installed copy 10, packing 11, delayed run 0.3, release 0.9). **Nothing has to be cleared.**
- **Memory:** 14 GB free is wanted for four processes with 4 GB left; 28 December 14:30, with four trial days running: 4.7. So the seven days must have ended.
- **What the tools take away by themselves**, all inside this tree:
  - the installer and the packing replace the saved states of the day of before: `data/timetables/round_the_clock/{starts,times}/*.bin`, 966 files, 0.67 GB, not in git. The coordinator has allowed it (28 December), **but only
    after the copy made in step 1 has been compared file by file**. The copy and the old recordings stay. They are also the release `next-whole-map-day`, and unpacked in `.local/day/normal`;
  - `day-release.mjs pack` empties `.local/day-release` (empty now); `run-tests-parallel.ps1` empties `.local/test-shards`.
- **Could go some day, not needed now:** `.local/day/normal`, `normal-first`, `normal-1798342179` (7.2 GB each, recordings of the 582-train day) and the small `ed8-mini`, `ed8-mini-white` (0.1 GB).
- **New names for what is made**, so that nothing old is mixed in: `.local/day/ed8`, `.local/day/ed8-delayed`, `.local/drives-ed8`. (`prove_drives.gd` goes on with proofs it finds: the old folder holds the old day's.)
- **The passing times** are no file of the game. They belong to the checks (`day_quality.py --passing=`, `day_run.gd`) and stay beside the plan.

## Before every recording: the tests that read the timetable

**With the new pack in place as `kerala-round-the-clock.json` and before the runs start**, run the 9 test files that read the pack itself. It takes a few minutes. This was missed for edition 8: `test_full_length_trains`
and `test_operating_days` were red only after the day was sealed. Both could be settled without a new recording; the next one might not.

    $G --headless --path . --script res://tests/run_tests.gd -- --files=test_day_seal.gd,test_full_length_trains.gd,test_light_engines.gd,test_line_rings.gd,test_operating_days.gd,test_reversing.gd,test_short_drives.gd,test_station_calls.gd,test_track_fouling.gd

Red then without being a fault: what also reads the installed lists, which are still the old day's (`test_short_drives`, parts of `test_day_seal` and `test_operating_days`). Read every red line.

**Right after step 6, before the packing**, run the other 20, which read the installed lists, and the 9 once more (29 files, about 10 min in two processes):

    $G --headless --path . --script res://tests/run_tests.gd -- --files=test_benchmark_arrival.gd,test_dev_launcher.gd,test_journey_library.gd,test_native_questions.gd,test_on_foot.gd,test_platform_life.gd,test_prepared_railway.gd,test_prepared_scenery.gd,test_prepared_state.gd,test_railway_times.gd,test_service_facts.gd,test_service_starts.gd,test_service_traffic.gd,test_snapshot_cache.gd,test_start_question.gd,test_station_announcements.gd,test_step_lists.gd,test_ttb_core_hook.gd,test_weather_prompt.gd,test_yard_scenery.gd

The list was made by searching for `kerala-round-the-clock` and `timetables/round_the_clock` in `tests/`, `game/`, `sim/`, `persistence/` and taking the tests that name them or load a script that does. Make it again when tests are added.

**Train numbers written down elsewhere.** `tools/gather-shader-cache.mjs` starts the build's game with trains by number and time. They have to be chosen anew for each day (`test_dev_launcher` says so), or the build stops at its end.

## The steps

In Git Bash, in `/c/w/wm-join`. Times marked * are reckoned from the 582-train recording (27 December) and from the trial days of this pack up to 16:30; the others were measured.

    export TRAIN_GAME_NATIVE_CORE=1 APPDATA='C:\w\appdata\wm-join' MSYS_NO_PATHCONV=1
    G=.local/godot/Godot_v4.7.2-stable_win64_console.exe; A=art/timetables; D=data/timetables/round_the_clock

| | Step | Command | Time | Processes, memory each |
|---|---|---|---|---|
| 1 | Old states aside; the pack becomes the day's; commit | `mkdir -p /c/w/appdata/wm-join/work/day-582 && cp -r $D/starts $D/times /c/w/appdata/wm-join/work/day-582/`<br>`for d in starts times; do diff -rq $D/$d /c/w/appdata/wm-join/work/day-582/$d && echo same; done` (must say `same` twice and nothing else)<br>`cp $A/kerala-whole-map-8.json $A/kerala-round-the-clock.json`<br>`node tools/install-day.mjs --card` (733 services, no faults, `k1_departure_s` 20100)<br>`git commit` of `art/timetables` | 5 min | |
| 2a | **Recording** | `$G --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://$A/kerala-round-the-clock.json --predictive --network --lively --native-core --snapshots --defer-verify --output=.local/day/ed8` | 2.5 h* | 1, up to 2 GB* |
| 2b | Delayed run, beside 2a | the same without `--snapshots --defer-verify`, with `--delay=600 --delay-at=20100 --output=.local/day/ed8-delayed` | 2.4 h* | 1, up to 2 GB* |
| 3 | Is it the accepted day? | `python tools/native/railcore/compare-day.py .local/day/ed8/audit.json <the calm day's audit.json of checks>`; both audits say `ok`, 733 finished, no events | 1 min | |
| 4 | Do the states run on? | `$G --headless --path . --script res://tools/check_resume.gd -- --dir=res://.local/day/ed8/times --shard=0/3` (1/3, 2/3): each must say `0 differ`. **It passes over a missing state without a word**, so the numbers looked at must add up to one less than the time states | 3 h* of one process, 1 h* with three | 1 to 3, 2 GB* |
| 5 | Every state restores | `node tools/verify-checkpoints.mjs .local/day/ed8 --resume --jobs=2` (goes on where it stopped) | 2 h* of one process, 1 h* with two | 2, 2.0 GB |
| 6 | Install, tables | `node tools/install-day.mjs .local/day/ed8 .local/day/ed8-delayed $D`<br>`node tools/service-traffic.mjs .local/day/ed8 $D` | 5 min | |
| 7 | Packing | `node tools/pack-day.mjs $D --before-proof --jobs=4` | 1 h* with four, 2 h* with two | 4, 2 GB |
| 8 | The benchmark's arrival | `$G --headless --path . --script res://tools/choose_benchmark_arrival.gd` | 1 to 5 min | 1 |
| 9 | **Seal** | `node tools/reseal-day.mjs --bootstrap --force --jobs=4`<br>`node tools/verify-timetable-variants.mjs`<br>`node tools/reseal-day.mjs --check` (must say `sealed (replay check)`) | 20 min* with four | 4 |
| 10 | Commit the day's lists | `git commit` of `$D` | 1 min | |
| 11 | Short drives | `prove_drives.gd -- --find --out=res://.local/drives-ed8`, then `--prove --shard=0/2` and `1/2`, then `--install`, all with that `--out`; commit | 3 h* with two | 2 |
| 12 | **All tests**, 432 files; `test_short_drives.gd` once more after step 11 | `s4b-tests.py all 24` with `JOBS=2`; `node --test tests/day_seal.test.mjs tests/pack_day.test.mjs tools/audio-source/coach-rattle.test.mjs`; `python tools/whole_map/test_checks.py` | 1.7 h* with two | 2, 2.5 GB |
| 13 | The states' release | `node tools/day-release.mjs pack next-tt4-day` | 2 min | |
| 14 | **Upload** | push of the branch, `node tools/day-release.mjs publish` | 10 min* | only on the coordinator's word |

Red on purpose in step 12: `test_station_announcements.gd` until the voices are made. Red until step 11 has ended: `test_short_drives.gd`, `test_the_day_ships_a_list_that_fits_it`.

## Side by side

| Hours from the start | What runs |
|---|---|
| 0:05 to 2:40 | 2a and 2b; from 1:15 on step 4 in one or two processes on the hours already recorded (`--from=` and `--to=` in **seconds**, `--to` at least 600 behind the last state written: nearer, it takes the last one for the day's end), while 4 GB stay free |
| 2:40 to 3:45 | 5 with two processes, the rest of 4 beside it |
| 3:45 to 5:20 | 6, 7, 8, 9, one after another: each needs the one before. **No tests meanwhile**, they read the day |
| 5:20 to 8:30 | 11 and 12 side by side, two processes each |

**Reckoned: about 5.5 h to the sealed day, 8.5 h to the end**, if nothing else runs here and nothing fails. A difference in step 3 is not a fault by itself but must be explained before step 6; one in step 4 or 5 stops the chain.
Until step 6 the day of before is untouched. After it: copy the states back from `day-582` and `git checkout` the commit before step 1 for `art/timetables` and `data/timetables`.

## Dry runs made on 28 December

| What | Result |
|---|---|
| The day's card from the pack | 733 services, 13 pairs of Vande Bharats, 193 stations, no fault |
| The game takes the pack; the browser (`check_service_browser.gd`) | accepted; `BROWSER 0 failures` |
| `check_day_pack.gd --booked` | no error, 2 warnings (a start whose road is soon wanted). Without `--booked` it guesses the roads and says 3 trains are too close; as booked they are not |
| `survey_stations.gd` | no error, the 27 gaps known before |
| `day_quality.py` | 0 fail, 9 look, 18 pass |
| The chain itself on seven trains of the pack (K1, four orange Vande Bharats, two light engines) | recorded, 7 of 7, no events; 215 of 215 states restore; 15 of 15 looked at run on byte for byte |
| `reseal-day.mjs --check` | the day of before is **not sealed** for this code, as expected: the rules changed |
| `pack-day.mjs --dry-run`, `day-release.mjs check` | the day of before is packed, 966 states in place |

Not tried: installing, packing and sealing 733 trains; the memory of a recording of this size in the evening.

## If V012 and V020 become orange (`vb8` to `vb8o`)

Services 26651 and 26652, KSR Bengaluru - Ernakulam. It has to be decided **before step 1**; later, everything from step 1 on is made again.

- **What it touches:** two words in the pack, so its checksum and the edition (`planner`: two lines more in the list `kinds`, a new edition number). Not the plan, the passing times, the card's words, the voices or the patches.
- **No repeat of the seven days.** The kind is only a name to the simulation: same cars, length, mass, power, brakes, seats and troubles. Tried: seven trains recorded twice, once with `vb8o` and `vb16o`, once
  with `vb8` and `vb16`: every train at the same place every 2 s for the whole day, every arrival and departure the same (`compare-day.py`: SAME DAY); only the name and the checksums differ. The game accepts the whole pack with both changed.
- `day_quality.py` counts orange with white, so no kind falls under four trains.

## How it went

Night of 28 to 29 December 2026: 19:49 to 00:01, then drives and tests side by side.

| Step | Measured | Result |
|---|---|---|
| Recording and delayed run, side by side | 2 h 3 min and 2 h 1 min; 11 GB of states | both 733 of 733, no events, longest wait at a station 19 min, at most 136 trains at once |
| Is it the accepted day? | 1 min | 20,064 call times, 0 differ; 23,729 values of the stricter comparison, 0 differ. `compare-day.py` prints DAYS DIFFER all the same: the calm day's file has no `maximum_station_wait` |
| Do the states run on? | beside the recording | 404 of 405 time states (the last has nothing after it): 0 differ |
| Does every state restore? | 38 min 32 s with four processes | 1,138 of 1,138 |
| Install, traffic | 5 min | 733 services, 771 overtakes at 94 places |
| Packing | 65 min 54 s with four | 10,045 MB to 971 MB |
| Benchmark arrival | 1 min | 08:00, M075 at Dindigul Junction |
| Seal | 17 min 39 s with four, 68 replays | **sealed (replay check), 00:01 on 29 December** |
| Short drives | 1 h 44 min in three to eight processes | all 128 found were driven: 72 kept, 27 dropped (late, or the promised trouble or crossing did not come), 29 spare |
| All tests, 432 files | 56 min in up to three processes | 3,169 passed, 7 failed; all seven explained and dealt with, see `main-pc-733.md` |
| The states' release | half a minute | `next-tt4-day`, one part, 971,571,712 bytes, SHA-256 `6069fcbcde52e1ad96168e001550650df6b7b0517453fc877336a83d329c7603` |

Learned: give Python `C:/...` paths, not `/c/...`, when Git Bash's path conversion is off. The old day's states are kept beside the repository on PC A until the user says otherwise.
