# railcore: the native core (GDExtension, C++)

Two classes in one library, `.local/native_bin/railcore.dll`:

- **`RailTrack`** (`src/rail_track.*`): Phase 1 of the native core
  (`docs/native-core-brief.md`). A native mirror of the track that answers the "walk the
  track ahead of a train" questions for `sim/rail_world.gd`. Off by default.
- **`RailCore`** (`src/rail_core.*`): the feasibility prototype of 30 November 2026,
  kept for its benchmark (`benchmark.gd`). Not used by the game.

## RailTrack: what it holds and how it stays in step

| Data | Held natively | Kept in step by |
|---|---|---|
| Topology, edge lengths, speed limits, allowed directions, signal positions | copied once | rebuilt when the node, edge, switch or signal count changes |
| Point positions | **not copied**: each switch keeps a handle to the script's own switch Dictionary and reads `reversed` from it | cannot be stale |
| Signal state: cleared, owned, locked route | copied | `RailWorld._native_signal` at every script change (`set_signal`, `set_route`, `_update_automatic_blocks`, `_on_pass_signal`, `_release_routes`, `dispatch_engine.delete_service`); and at the start of every `step()` a fingerprint of all locked routes is compared with the mirror's and everything is copied again if it differs (a test or a restored save changed signals directly) |
| Block occupancy | copied | wherever the script rebuilds `_cached_occupancy` (start of step, after service entry) and after each train moves |
| Route direction claims | derived from the mirrored routes | whenever the script rebuilds its route index |

Added on `native/phase2`:

| Data | Held natively | Kept in step by |
|---|---|---|
| Train geometry: head position, length, path directions | copied | with the occupancy, and after each train moves |
| `cancel_pending` of each signal | copied | with the rest of the signal state; part of the fingerprint |
| Order of `RailWorld._route_signals` | copied | at its three change sites (start of step, `set_route`, `_release_routes`); at the start of a step the mirror lists them itself (`list_from_mirror`, 27 Dec 2026) unless signals were changed without it |
| Route index: edge, point and single-line section claims, section directions | rebuilt natively in that order, when the script would rebuild | written back into the script's dictionaries at the end of every `step()` |

With these the mirror also answers `_train_near_switch` (and the all-trains scans in
`route_reason` and `switch_lock_reason`), `conflicting_signals`, the claim lookup in
`route_reason`, `single_line_directions`, and the list of signals `_release_routes` must
visit. The native-only index is not used with `--simulation-workers`,
`RailWorld.verify_route_index` or verify mode (those keep the script index and compare).

The mirror answers only inside `RailWorld.step()` (`_native_live`). Outside a step the
script answers, as before. Saves, the dispatcher desk and everything in `game/` read
script state only; the save format is unchanged.

Replaced when the flag is on: `next_signal`, `distance_to_buffer`, `_distance_to_red`,
`_distance_to_obstruction`, `is_red`, and in `_drive_automatic` and `_step_train` the
combined calls `drive_scan` (horizon, speed envelope, buffer, next signal, first red,
obstruction in one call) and `step_probe`. The arithmetic repeats the script's in the same
order on doubles, compiled with `/fp:precise` and no contraction, so answers are
bit-identical.

## Phase 3 additions (`native/phase3`)

- **`RailForecast`** (`src/rail_forecast.*`): the native twin of `route`, `pieces` and
  `running` in `sim/dispatch_forecast.gd`, over the detached forecast topology (no live
  railway state). It uses the script's own binary heap, so the route chosen among equal
  costs is the same, and the same arithmetic. `arrival()` keeps its script prelude and
  calls `leg()` once per leg. The dispatcher makes a forecast object per train per cycle on
  worker threads, so `dispatch_forecast_worker.gd` builds one `RailForecast` into its own
  topology copy (`prepare_native`, key `native_forecast`) and every solver shares it; the
  route cache is guarded by a mutex. A forecast made from any other topology builds its own.
- **`RailTrack.solve_stop` / `solved_entry`**: the shortest-path solve of
  `sim/route_distances.gd`, used while the mirror is live. The cache, its six-decimal keys
  and its eviction stay in the script: a separate native cache was tried and gave different
  answers, because the script's result depends on which stop position reached a key first.
- **Verify mode** also checks every forecast leg and every stop solve against the script.
- **`compare-day.py`**: compares two full-day rehearsals (`audit.json` files, optionally
  their console logs): every recorded arrival and departure of every service, the audit
  headline figures and the ten-minute marks. Exit code 0 means the same day.

## Phase 4 additions (`native/phase4`): the dispatcher's once-a-second step

Same flag, same rule (script path untouched, identical results). Two kinds of change:

- **In the mirror:** `RailTrack.approach_signals`, the chain of signals ahead of a train
  through clear automatic routes (`dispatch_planner.approach_signals`). For it the mirror
  also holds each locked route's owner and destination signal (`set_signal_link`, sent
  wherever the signal state is sent). Stays script while any signal is operator-held.
- **Fast paths in script, behind the same flag** (`RailWorld.native_core`), each with the
  original loop kept beside it and compared in verify mode:
  a train's forecast plan looked up once per `priority_dispatch.conflict` pass
  (`predictive.choice_from`); effective priority worked out once per train for the order
  of service; a train's remaining calls placed once per instant for
  `dispatch_prediction.arrival_seconds` (`Train.eta_calls`, transient, checked against
  the next call's road and marker and cleared when the dispatcher moves that call); and
  `dispatch_resources.blockers` asking the mirror which trains stand in a point's
  clearance zone.

- **Second round, in the mirror:** `set_arrivals` / `arrivals`, every active train's
  arrival estimate to one station in one call for `priority_dispatch.conflict` (the table
  is built by `priority_dispatch.update` for its own pass, during which no train moves,
  and used nowhere else); and `platform_claims`, the platform roads on the listed routes
  for `DispatchForecastInput.claims`.
- **Second round, in script:** the forecast capture keeps each train's list of remaining
  calls (`Train.forecast_calls`, transient, same clearing rule as `eta_calls`) and is
  given the claims table the plans were just checked against.

These are flag-gated only to keep the script path as the untouched reference; none needs
the library except `approach_signals`, the blockers list, `arrivals` and
`platform_claims`.

## 26 December 2026: even steps (`docs/smooth-steps.md`)

- **`add_mask`, `set_gates`, `trains_through`, `routes_over`, `first_approaching`**: which trains and set routes concern
  a station or a connected piece of single line. A list may name a train too many, never one too few.
- **`reaches`**: whether a stop can be reached, kept by block and direction. **`solve_stop`** keeps its last solves.
- **`set_limits`**: timed speed limits change without a new mirror.
- **`RailThread.set_priority`** (`rail_thread.cpp`): the calling thread's priority, which Godot does not set on Windows.

## Switching it on

- `--native-core` after `--` on any Godot command line, or the environment variable
  `TRAIN_GAME_NATIVE_CORE=1` (the test runner passes its environment on).
- `--native-core-verify` (or `TRAIN_GAME_NATIVE_CORE=verify`): every native answer is
  also computed by the script and compared; occupancy, signals and claims are compared
  at every slice. Differences are counted in `RailWorld.native_mismatches` and reported
  with `push_error`. Slow; for proof runs.
- If the library is not built, an error is printed once and the script path runs.

## Build

1. Visual Studio 2026 or its Build Tools with "Desktop development with C++" (MSVC,
   CMake, Ninja); no SCons. `build.bat` finds the installation with `vswhere`.
2. `git clone --depth 1 --branch 10.0.0-stable https://github.com/godotengine/godot-cpp .local/native/godot-cpp`
   (MIT; it ships the Godot 4.7 API).
3. `tools/native/railcore/build.bat` writes `.local/native_bin/railcore.dll` (about three
   minutes the first time). godot-cpp needs Python to generate its bindings; if CMake
   rejects the `python` on PATH (a pyenv shim), set `RAILCORE_PYTHON` to a real
   `python.exe` first.
4. Godot's import lists `railcore.gdextension` for the project, so the library loads at
   start once it exists; `sim/native_core.gd` loads it itself otherwise.

## Proof

- Identical results: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/native/railcore/prove-identical.ps1`
  runs `tools/compare_state_hash.gd` at 08:00, 13:00 and 18:00 for 15 minutes, flag off
  and on, at both step sizes with `--sync`, and fails unless every pair of hashes matches.
  `-Verify` uses the checking mode.
- Tests: `tools/run-tests-parallel.ps1` with `TRAIN_GAME_NATIVE_CORE` unset, `1` and `verify`.

## Prototype result (R72 two-line map, 13:00 state, i9-13980HX)

| Work | GDScript | Native | Gain | Results |
|---|---:|---:|---:|---|
| Shortest-path solve, 3,630 states (data in native arrays) | 810 us | 19 us | x43 | bit-identical |
| Occupancy over 41 script trains and their path dictionaries | 91 us | 31 us | x2.9 | identical |

Native code pays about x40 where the data lives in native arrays and about x3 where it
still walks script objects and dictionaries. `<godot> --headless --path . --script
res://tools/native/railcore/benchmark.gd` repeats the measurement.
