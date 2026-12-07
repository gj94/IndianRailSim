# Native core: brief for the second PC (30 November 2026)

This branch (`native/railcore`) is the shipped R73 state plus a native prototype and the
tools to measure it. The work is to move the simulation's per-train hot path into a C++
GDExtension without changing any simulation result. Read `CLAUDE.md`, the top entry of
`docs/progress.md` and `tools/native/railcore/README.md` first. On the 7840HS PC the
checkout is `D:\ClaudeWS\train-game`; `docs/pc-setup.md` lists that machine's tool paths.

## What is known (measured on an i9-13980HX; report ratios, not absolute times)

- One simulated second at fast-forward costs about 88 ms on one core: AI driving 32%,
  dispatcher 26%, train movement 13%, passengers 9%, route release 8%, automatic block
  signals 7%. Trains standing still are only 5-8% of it.
- The prototype extension was 43x faster than GDScript on a shortest-path solve with the
  data in native arrays, and 2.9x faster on a pass that walks script Train objects and
  Dictionaries. Hold the hot state natively; do not just translate functions over script data.
- The existing multicore lookahead (`--simulation-workers`) gives no gain. Do not pursue it.

## Phase 1 (do this, then stop and report)

Port the "walk the track ahead of a train" work to native code with a native mirror of the
track: TrackGraph topology, edge lengths, point positions, signal positions and aspects,
block occupancy. The script functions it replaces are in `sim/rail_world.gd`
(`_distance_to_red`, `_distance_to_obstruction`, `next_signal`, `distance_to_buffer` and
their callers in `_drive_automatic` and `_step_train`), `sim/automatic_control.gd`
(`speed_envelope`, `horizon`) and `sim/track_graph.gd`.

- The script path stays and remains the default. Native is switched on by a flag (for
  example a static var on RailWorld plus a `--native-core` command-line option).
- The mirror must be updated wherever the script changes points, routes, signal aspects or
  occupancy. Find every such place; a stale mirror is the main risk.
- Saved games and the dispatcher desk keep reading the script state. Do not change the
  save format.

## Proof required before anything is called done

1. **Identical results.** `tools/compare_state_hash.gd` restores a prepared state, simulates
   and prints a SHA-256 of the whole world. Run it at 08:00, 13:00 and 18:00 for 15 minutes
   with and without the flag, at both step sizes (`--fine` for 1/60 s, default 2 s calls
   in 0.05 s slices), always with `--sync`. Every pair must match exactly.
2. **The full test suite** passes with the flag off and with it on:
   `powershell -NoProfile -ExecutionPolicy Bypass -File tools/run-tests-parallel.ps1`
3. **Speed:** `tools/benchmark_fast_forward.gd` and `tools/benchmark_map_growth.gd`, flag off
   against on, same machine, nothing else heavy running.
4. **If and only if 1-3 pass:** one full-day run with the flag on
   (`tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-coast-overtakes-v2.json
   --output=res://.local/overtakes/native1 --predictive --network --lively`, no
   `--snapshots`) must finish 256 of 256 with zero events.

## Rules

- Work only on `native/railcore` or branches cut from it. Commit after each working step.
  Push only to the private `Train-Game-Backup` remote and only those branches. Never push
  to `gj94/Train-Game` (public, code-only).
- Ask the user before any download or install (Visual Studio C++ build tools, godot-cpp).
  Never purchase anything. Keep personal details out of requests to outside services.
- Do not edit `addons/godot_mcp`. Do not touch `data/timetables` or `art/timetables`.
- Parse-check scripts with `<godot> --headless --path . --check-only --script res://<file>.gd`.
- If a result differs from the script path, stop and find out why; do not relax the comparison.
- Keep godot-cpp and build output under `.local` (ignored by git); commit only the
  extension's sources, build script and README under `tools/native`.

## Report when Phase 1 is done or blocked

What was ported, the identical-result table, speed ratios with the flag off and on, test
counts, what is not done, and what Phase 2 (train movement and the AI control law held
natively) would need. Put the same in `docs/progress.md`.
