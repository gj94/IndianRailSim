# Recording the day of 917 trains into Chennai

Prepared on 30 December 2026 on `next/chennai-day`, after `docs/whole-map/record-733.md`.
Condition: the three test days of plan hH (calm, evening, slow) pass. No push and no release: the user sees the results first.

- **Pack:** `art/timetables/kerala-round-the-clock.json`, SHA-256 `6967503b...922454`, 917 services. It is plan hH (`fcd7acfb...`) with 18 words changed: the four orange Vande Bharats are back (V001, V011, V022, V023: `vb16o` for `vb16`), and seven expresses that start or end at Tambaram say so in their name and journey, not Chennai Egmore (M017, M034, M126, M156, M209, S117, S136: 16102, 16128, 16127, 16101, 16102, 12668, 12667), K1 at 05:37 (20220 s) is the train held 600 s in the delayed run.
- **Railway:** the line into Chennai is on by default (`TRAIN_GAME_CHENNAI_LINE=0` leaves it out).
- **Old states** (733 trains, 1,138 files, 934 MB): copied to `C:\w\appdata\chn-join\work\day-733`, compared file by file, the same. The install step compares them once more before it replaces anything.
- **Script:** `C:\w\appdata\chn-join\work\chain917.sh <calm day's audit.json>`, in the background. It notes each finished step in `chain\*.done`, goes on by itself, stops at the first failure
  and, started again, goes on after the last finished step. `touch chain.stop` ends it before the next step. Log: `chain\log.txt`.
- **Never changed between the first run and the install:** `sim/`, `data/routes/`, `tools/`, `art/timetables/`; the script stops if they were.

G is `.local/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path .`, D is `data/timetables/round_the_clock`.

| # | Step | Command | Goes on only if |
|---|---|---|---|
| 1 | Recording, and the delayed run beside it | `G --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-round-the-clock.json --predictive --network --lively --native-core --snapshots --defer-verify --output=res://.local/day/chn1`; the same with `--delay=600 --delay-at=20220 --output=res://.local/day/chn1-delayed` in place of the two snapshot words | both: 917 of 917, no events |
| 2 | Is it the accepted day? | `compare-day.py .local/day/chn1/audit.json <calm day>/audit.json` | the same services, 0 call times differ |
| 3 | Do the states run on? | `G --script res://tools/check_resume.gd -- --dir=res://.local/day/chn1/times --shard=i/n` | 0 differ, and the numbers add up to all states but the last |
| 4 | Does every state restore? | `node tools/verify-checkpoints.mjs .local/day/chn1 --resume --jobs=n` | all |
| 5 | Install, traffic | `node tools/install-day.mjs .local/day/chn1 .local/day/chn1-delayed D`; `node tools/service-traffic.mjs .local/day/chn1 D` | both end well, old states safe |
| 6 | Tests that read the day | 28 of the 32 files below | no red that is not named here |
| 7 | Packing | `node tools/pack-day.mjs D --before-proof --jobs=n` | ends well |
| 8 | Benchmark arrival | `G --script res://tools/choose_benchmark_arrival.gd` | ends well |
| 9 | Seal | `node tools/reseal-day.mjs --bootstrap --force --jobs=n`; `node tools/verify-timetable-variants.mjs`; `--check` | "sealed (replay check)" |
| 10 | Tests of the seal | `test_day_seal`, `test_benchmark_arrival`, `test_operating_days` | green |
| 11 | Commit, then the states' release file, made here only | `node tools/day-release.mjs pack next-chennai-day` | |
| 12 | Short drives, commit | `G --script res://tools/prove_drives.gd -- --find`, `--prove --shard=i/n`, `--install`, each with `--out=res://.local/drives-chn1` | installed |
| 13 | All tests | `list.sh` over every `tests/test_*.gd`; `node --test` over the three `.mjs` files; `test_checks.py` | no red that is not named here |

**Memory:** 14 GB free before step 1, 7 GB before every other step; the number of processes follows the free memory (3 GB each, 4 GB kept, four at most).
**Disk:** see the end; the script does not begin a step that would leave less than 60 GB.

## Two recordings

The first (31 December, 00:52 to 03:16, `.local/day/chn1`, `chn1-delayed`) came out right: 917 of 917 in both runs, 0 events, every value as on the calm day. Step 3 stopped it: loaded from the state of
01:30, the day did not run on as recorded. The dispatcher kept, for each train and station, which single line the train goes onto (`onward_section()`), and worked it out from where the train's head
was when it was first asked. Of M036, running through Madurai East, the loaded railway was told "none", gave away the road kept there, and M038 got another platform. The fault is older than this line;
it shows only after loading a save or a state, and seldom. Mended (`1022b92d`): it is measured from the train's last call; the same slip in `way_out.gd` and `booked_way.gd`; three tests in `test_save_onward_line`.

A second was begun at 05:14 with that mend and stopped at 07:10 of the day: the check of the first one's states had found another, 17:05. L279 had asked for its way to the yard before it changed
ends, and was told the same after, with 3,000 m for the change still in it; a loaded railway asks anew. So all of `sim/` was read for values that are remembered, not saved, and hang on when or
where somebody first asked. Mended, each with a test that fails without it (`test_kept_answers`): the way to a yard (`yard_turn.gd`), a train's next line and roads (`way_out.gd`), its way through
a gate (`dispatch_planner.gd`), the trains that start soon (`depot_starts.gd`), the forecast's road claims within a decision cycle (`predictive_dispatch.gd`, saved now; older saves load), and since
when a train gives way, after going back from a skip (`skip_history.gd`). The rest is of the layout alone, or checked against all it is made from.

Left: the last figure of a distance. The table of distances (`route_distances.gd`) keeps a stop's place to a millionth of a metre, and two trains' places on one road can lie 1e-13 m apart; who asked first
decides, and the table is emptied at 96 entries, so a railway just loaded may hold the other one. Shown on S030 at 01:35 (kept for 790.0796215820313 m, its own place 790.0796215820312): with only that one entry
put in from the unbroken railway the loaded one is as recorded, byte for byte, and the other way round it is not. `check_resume.gd` has let differences under 1e-6 m pass since it was made (R137) and is unchanged;
the chain lists each one and stops if it is not a distance.

Not mended, for later, in `disruptions/` (read only; off on this day):
- `slow_orders.gd plain()`: the list of plain line reads the speed limits when it is first asked for. Loaded while a slow order is in force, it leaves those tracks out, and the next day's orders fall elsewhere.
- `control.gd _roads_first()`: the costs of the routes are worked out before the limits are lowered, but only with chaos on. With the other modes a loaded railway may prefer another road.
- `slow_table.gd on_way()`: kept by train and timetable, not by the road of the next call. After a change of platform it is some metres out until the list is made again.
- `control.gd _changed`: not saved; what has just ended is put right up to a second earlier after loading.

The recording that counts (`.local/day/chn2`, `chn2-delayed`) is made with all this. Step 2 compares it with a calm day made with the same code (every value) and lists what is otherwise than in the
first recording; step 3 must find all its states running on as recorded: 0 differing by the tool's own rule. In the table above, `chn1` stands for `chn2`.

## Done (31 December 2026)

- **Recorded** 10:55 to 13:15 with the code of 18cf7b8c: both runs 917 of 917, 0 events, longest wait 964 s; every value of the audit as on the calm day and as in the first recording. Its saved states differ from the
  first one's only in L279, L459 and L482 (way to the yard 34 to 139 m shorter, the wrong values of the old code) and in last figures of distances.
- **States:** all 404 run on as recorded, 0 differing, 3 with a last figure; all 1,322 come back whole when loaded.
- **Sealed** (52332ef8): 68 replays; `node tools/reseal-day.mjs --check` says sealed, again with the gate mend (c8c0c888) in. The states' release is packed on this PC only, not sent.
- **Short drives:** 131 found, all driven, 74 kept (72 on the 733-train day), 23 failed, 34 spare. Arrival for the benchmark: L109 at Tambaram, 08:20.
- **`next/chennai-fixes`** has only the gate, the names and the tests. With the mends for kept answers 5 of the 68 replays of the 733-train day differ, in last figures of distances that are gone a minute or two
  later: no train, signal or time, but its seal is byte for byte. So these mends come with this day, not before it.

## With the line switched off (`TRAIN_GAME_CHENNAI_LINE=0`)

The day needs the line, so nothing of it can be started then. Looked at without a window, by the ways the player has (a service, a time, the depot): the front page opens and lists the 917 services; what is
chosen is not loaded, the player is back on the front page with "COULD NOT OPEN JOURNEY" and the reason. No crash, no half-loaded day. The 733-train day does the same with its own lines switched off
(`TRAIN_GAME_TODAYS_RAILWAY=1`). The reason was the general one ("The track, platforms or signalling layout has changed; this save cannot be resumed in this build"). It now says that the line is switched
off and that the setting has to go (`persistence/switched_off.gd`, `test_switched_off_line`), for services, times, the depot, short drives and saves loaded from the pause menu.
**For the main PC:** `switched-off.patch` gives saves loaded from the front page the same words (one line of `game/launch.gd`).

**Tests with the line off:** 43 tests in 17 files need the line: 42 read the installed day, one asks for the switch as shipped. Each file names them in `NEEDS_THE_LINE`; with the line off, and only then,
`tests/run_tests.gd` does not run them, says so for each and counts them apart (`--also-skipped` runs them). That it is the day alone was tried the other way round: with the line off and the 733-train day
installed (`next/chennai-fixes`) the tests of these files pass.

## All tests (1 January 2027)

Every file in a process of its own, no window; the 26 files that look at a clock alone on a quiet PC.

| Round | Commit | Files | Passed | Failed | Not run |
|---|---|---:|---:|---:|---:|
| Line on, every file | 4aeac8af | 475 | 3,513 | 2 | 0 |
| Line off, every file (the clock files not alone) | 930d5510 | 474 | 3,466 | 46 | 0 |
| Line off, 25 files: those that were red for want of the line, and those changed since | 4aeac8af | 25 | 134 | 0 | 43 |

**The last commit had no full round with the line off, by the user's decision** (1 January). Of the 46, 43 need the line and are named by their files now; the other three were the two known below and the short drives, mended.
After 4aeac8af only notes changed. Also good: 10 of 12 node files, the planner's own 113 checks and all 19 Python files. The two red node files are R137's own: `test-network-release.mjs` reads a day that is no longer kept (`network_v2`), `test-road-surface-gate.mjs` lacks a
folder in its made-up railway.

## Known red tests (two)

- `test_station_announcements::test_the_shipped_bank_says_every_service_of_the_day_in_each_language`: the voices, on and off (see "Red on purpose after the install").
- `test_night_mirror::test_every_coach_has_its_light_copy`: the new coaches' night mirror wants a window; the main PC bakes it (`main-pc-chennai.md`, part 3), on and off.

Mended in this round: `test_narrow_islands` (2) put the line's switch on for the first test of the file only (the same on `next/chennai-fixes`), and the short drives had 19 kinds of rake where 20 are asked for: a kind that
only a spare proven drive has now takes the place of a drive whose kind of rake is there twice (`tools/prove_drives.gd every_rake()`): S055 (Antyodaya) and M163 (WDP-4D) came in.

## Known of this plan, and accepted

`day_quality.py` calls seven lines "fail" (the 733-train day: none). The lead read them on 30 December; none stops the recording:

- names: 75 of 91 compare "Chennai Egmore" with itself (probably the suburban station's code);
- expresses starting at small stations: trains already on their way at midnight, as planned;
- night gaps: mostly the Chennai lines after midnight, as in life;
- short expresses: many are trains that cross a corner of the map;
- more trains than roads: at most 1 min at two halts;
- balance, and 20 halts with few or no calls: real gaps, for a later version.

Beside the 733-train day: the made-up Vande Bharat pair Tuticorin - Egmore is out; four trains with ten or more booked overtakes, made and suffered, against seven; Amrit Bharat 4 trains against 10. No kind of train is missing.

## The 32 tests that read the day, before the recording (31 December, final pack, old states still installed)

178 passed, 34 failed. Three failures were the tests' own and are mended (`test_operating_days`: the Chennai EMU is booked at its own 100 km/h; `test_reversing`: a rake's next service may go with
its filter; `test_track_fouling`: it asked the railway without the line). The other 31 read the installed 733-train day and must be green after steps 5 and 8:

| File | Red | Why |
|---|---:|---|
| `test_autosave_capture` | 6 | the 12:05 state is of the old railway and does not load |
| `test_snapshot_cache` | 3 | the 08:00 state, the same |
| `test_native_questions`, `test_step_lists`, `test_start_question` | 4, 3, 2 | "no state", the same |
| `test_service_facts` | 4 | depot starts from saved states, the same |
| `test_dev_launcher` | 5 | four the same; one compares the new shader starts with the old list of trains |
| `test_custom_launch`, `test_custom_service` | 1, 1 | the same |
| `test_benchmark_arrival` | 1 | the same; after step 8 |
| `test_full_length_trains` | 1 | looks up L234 in the old day's list of overtakes |

## Red on purpose after the install

One test, unchanged: `test_station_announcements.gd`, `test_the_shipped_bank_says_every_service_of_the_day_in_each_language` ("S001 arriving in ml ..."). The new trains' numbers and names have no spoken clips; the
733-train day had the same red until its voices were made. The test names only its first case, so every clip was looked up in the bank's own list (31 December): 1,356 are missing, 944 train numbers and 412 names,
nothing else; no sentence, platform or delay is. All 5,084 clips of the 733-train day are there. The 34 words that were missing for 180 of them are in `tools/announcements/texts.py` now, the unsure ones marked
(list: `docs/whole-map/main-pc-733.md`, "The voices").
Until then such a train is called "a special train", or by its number without its name.

For the main PC (graphics card): 1,356 clips, about 70 minutes of speech.

    py -3 tools/announcements/build_bank.py --need
    py -3 tools/announcements/build_bank.py --jobs --new
    C:\TrainGameTTS\venv\Scripts\python.exe tools/announcements/render_indic.py
    py -3 tools/announcements/build_bank.py --suspects
    py -3 tools/announcements/build_bank.py --finish --new

## A last figure, two hours on

A loaded railway with a last figure beside the unbroken one, every step's signals, points, holds, notices, routes, calls and times, and every 5 minutes against the recording: S030 from 01:35 and S005 from 03:40,
3,600 steps each, equal; M170 in the evening, 21:20 to 23:15, 3,450 steps, equal. For M170 no railway loaded earlier (30 and 90 minutes) stood for the unbroken one, as it had the same last figure; the recording's own
state of 21:20 was run on instead. So the evening is compared with the recording by its saved states, not with a railway that ran through without a load.

## Disk and memory

Reckoned: 917 + about 405 states, 13 to 16 GB (733 trains: 1,138 states, 11 GB). Three copies for a time (recording, installed, packing): about 45 GB of the 112 free, about 64 left at the worst, then 95.
The recording and the delayed run want about 3 GB each (the test days: 2.9).
