# Handover to the other PC: fast-forward on Kerala Round the Clock (3 December 2026, night)

Read `CLAUDE.md`, the top three entries of `docs/progress.md` and this file first. Start from
backup branch `route/lines-and-kottayam` at `0b078c3a` (R97) or later. On the 7840HS PC the
checkout is `D:\ClaudeWS\train-game`; `docs/pc-setup.md` lists its tool paths.

## Where things stand (main PC, R97)

- **Your Round the Clock day is installed** as the only shipped day: id `round_the_clock`,
  `data/timetables/round_the_clock` (Coastal Overtakes retired; `overtakes_v2` in old settings falls
  back to it). Re-made here with the native core and `--snapshots`: 356/356 on both days, no
  safety events, 506 overtakes at 48 places, longest wait 52 / 60 min. Restore check 382 time
  states + 356 starts. `audit.json` and `disturbed-audit.json` in that folder are the reference
  for "same day" from now on.
- **Your bridges are merged.** One change on merge: `bridge_types.json` moved from
  `data/routes/kerala_coast/` to `data/terrain/bridge_types.json`. Every file under
  `data/routes/kerala_coast/` (and `sim/`) is fingerprinted into the prepared day
  (`persistence/prepared_sources.gd`), so a rendering file there made the installed day read as
  "built from a different railway" and failed the restore check. **Rendering data never goes
  there.** Nobody has looked at the bridges in a running game yet; the user will in R97.
- **Save size limit 64 -> 160 MB** (`persistence/save_store.gd`): the busiest state of this day is
  83 MB unpacked (`T106500`); at 64 MB every prepared state failed to load.
- Graphics pass on this PC (track bed, OHE, lighting, level crossings, speed boards). All under
  `game/`; nothing under `sim/` changed. Don't edit those `game/` files (see the list at the end).

## The job: fast-forward is too slow on this day

Benchmark of the packages, 1440p, back to back (`docs/builds.md`, R97 entry; reports in the
user's Documents, `TrainGame-Benchmark-20261203-192618` = R97, `-193235` = R96):

| | R96 (Coastal Overtakes, 55 trains at 08:00) | R97 (Round the Clock, 70 trains) |
|---|---|---|
| x8 achieved | x8.0 | x7.5 |
| x8 frame median / p95 / p99 | 25.1 / 38.0 / 49.3 ms | 19.6 / 75.2 / 131.7 ms |
| x8 frame's wait for the step, median / p99 | 1.5 / 15.3 ms | 4.6 / 48.7 ms |
| x16 achieved | x10.6 | x14.0 |
| x16 frame median | 29 ms | **209 ms (about 5 fps)** |
| x16 frame's wait for the step, median | 0 ms | 162 ms |

Your own headless measurement already said the day costs 48% more than Coastal Overtakes to
19:50 (+90% overnight). At x16 the step of a 70-train day is now longer than the frame, and the
game waits for it every frame (`game/main.gd` steps `delta*time_scale` per frame, no budget).

**Goal:** x16 at 20 fps or better with 70 trains (step under ~40 ms per frame at x16, i.e. one
simulated second in about 2.5 ms of step), and x8 p99 frames back under 50 ms. Exact changes
only: the day must stay the same call for call.

Suggested order:
1. Profile the step on this day's saved states (`tools/benchmark_fast_forward_frames.gd
   --times=res://data/timetables/round_the_clock/times`, and the per-system breakdown you used
   before) at 08:00, 13:00, 18:00 and 22:00 (the night is now busy). Report where the extra
   cost over Coastal Overtakes goes: dispatcher search on 80 trains, single-line locks,
   passengers, service entry, route release.
2. Make it cheaper, exactly. Then prove the day: re-make normal and delayed runs with the native
   core (no `--snapshots` for trial runs), `tools/native/railcore/compare-day.py` against
   `data/timetables/round_the_clock/audit.json` and `disturbed-audit.json`: 0 differing calls.
3. Measure x16 headless before/after on the same states and report the table.

Optional, if the above leaves room:
- **State size:** 83 MB unpacked at the busiest time; saves and autosaves are about twice
  Coastal Overtakes'. What dominates the state (passenger exchange records per rake?), and can it
  shrink without changing the day? Each autosave stutters (the user asked not to add autosaves).
- **Long waits:** one call each day waits 52 / 60 min against the 45-min target
  (`wait_quality`). The user accepted the day as it is; only look at it if it falls out of the work.

Not yours (main PC will do it if wanted): frame pacing at x16, i.e. capping the step per frame
in `game/main.gd` so the picture stays smooth and the achieved speed drops instead.

## Rules (as before)

- You own `sim/` and `tools/native/`. Don't edit `game/` except where the step needs it, and say
  so; the main PC is reworking these right now and merges would conflict:
  `game/track_view.gd`, `game/geographic_ohe_layout.gd`, `game/geographic_world.gd`,
  `game/level_crossing_view.gd`, `game/lineside_furniture_view.gd`, `game/geographic_road_*.gd`,
  `game/track_speed_board_view.gd`, `game/route_ahead.gd`, `game/day_night.gd`,
  `game/world_view.gd`, `game/train_night_lights.gd`, `game/station_lighting.gd`.
- Native core only for tests and proofs (`TRAIN_GAME_NATIVE_CORE=1`); never the script core.
- Work on a new branch from R97, e.g. `perf/round-the-clock-step`; push it to the backup and mark
  the top `docs/progress.md` entry **READY** with the proof table when done. The main PC merges,
  re-makes the day with snapshots and builds.
