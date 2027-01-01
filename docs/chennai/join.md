# The Chennai work joined onto R137

Begun 29 December 2026 on `next/chennai` (worktree `C:\w\chn-join`), cut from R137 (ac835dc3). A rehearsal with what the
branches held that evening. No push, no recording, no reseal.

## How it is joined

R137 is one squashed commit, so a merge has no common ground with it. `tools/chennai/join.sh` takes what a branch changed since
68681b78 (the state R137 was made from) and lays it over R137 as one commit:

```
bash tools/chennai/join.sh map next/chn-map "What it brings, in a sentence"
```

Run it again with a later tip: only what is new comes in, and mendings made here in between stay. It needs a clean working tree. At a conflict it
changes nothing and names the files; put mended whole files into `$FIX/<branches|main>/<path>` and run it again.
The next run finds its starting point by the line `Chennai-state:` in the newest join commit (kept by the ref `refs/chennai/state`).

| Commit | What | Source | Files |
|---|---|---|---|
| b59b8343 | map, with engine | 0bf2db2d | 70 |
| 742396cf | emu | 663f06c2 | 196 |
| 010c4410 | scenery | b345efa9 | 9,418 |
| df433db8 | map, final tracks, with emu 61488089 | 2911040b | 22 |
| e1b5b33d | main's docs/progress.md | e6b4bcdb | 1 |
| e9caf914 | the 18 route files registered with the recorded day; not yet sealed | - | 7 |

No conflict, neither with R137 nor among the three.

## Trying it with the line on

`TRAIN_GAME_CHENNAI_LINE=1`. Since this branch the variable also holds when a tool or a test calls `Kerala.todays_railway(false)`, so R137's
checks can be asked of the new stations:

```
TRAIN_GAME_CHENNAI_LINE=1 <godot> --headless --path . --script res://tests/run_tests.gd -- --whole-map --files=test_station_walk.gd
```

The files about the line itself (`test_chennai_*`, `test_parallel_lines`, `test_wide_trains`) switch it on and off by themselves: run them without the variable.

## Results of the first round (switch off, 29 December 2026)

Every test file in a process of its own, on the state before `map`'s and `scenery`'s last commits: 470 files, 3,466 tests passed, 5 failed.

| Failed | Cause | State |
|---|---|---|
| test_tests_can_fail | 16 last lines of R137's newest tests could not fail | mended (db540eb8) |
| test_cab_ab2_wap5 | wrong power in the test, hidden while it could not fail | mended (6ad26c21) |
| test_stream_lookahead | needs an engine that has run for 61 s; run alone it is too early. Hidden while it could not fail | mended in the test: it waits |
| test_chennai_scenery | gate number 597 twice | with `scenery` |
| test_night_mirror | the new coaches need a bake in a window | main PC |

## With `map`'s final tracks (e9caf914, 30 December 2026)

- Switch off: six windows of ten minutes of the recorded day (03:00, 08:30, 12:30, 18:30, 20:00, 23:00) equal to the proof.
- test_chennai_line 37 passed, test_wide_trains 16, test_parallel_lines 11, test_chennai_emu 7, test_track_fouling 6.
- test_chennai_works: 2 failed (a rail bridge without a row, a bridge end that moved: tables to be made again); test_chennai_scenery: 1 (gate 597). Both with `scenery`.
- `emu-ban.patch` made again for the new tests. `emu-stand-clear.patch` no longer fits and is not needed: `map`'s own test does its work.

## The final state (30 December 2026)

The seven commits of next/chn-stations (d09bc5e8 to ce73e05a) were taken over one by one, the seal from next/chn-seal (14a0811f). Tests, failures and what is not known: [main-pc-chennai.md](main-pc-chennai.md),
part 8. With the line off, what stands and who waits at the 199 stations was compared with R137 itself, run in a folder of its own: 2,904 rows and 1,592 people, no difference.

## The day of 917 trains (31 December 2026)

Recorded, installed and sealed on `next/chennai-day`, with the line on by default. What was done, what is left and what the main PC makes: [record-917.md](record-917.md).
