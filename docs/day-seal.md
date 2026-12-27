# The prepared day's seal

Since 4 December 2026. The shipped operating day, `data/timetables/round_the_clock`
(service starts `starts/*.bin`, five-minute time states `times/*.bin`, audits, traffic
preview), is a recording of what the simulation does. The seal decides when that
recording still belongs to the code. Tools: `tools/reseal-day.mjs` (reseal),
`tools/reseal_replay.gd` (one replay), `tools/lib/day-seal.mjs` (the check),
`persistence/prepared_sources.gd` (the same digests in Godot).

## Why

Until now the day was sealed by a hash of every file under `sim/` and
`data/routes/kerala_coast/` (and the pack), recorded when the day was made. Any byte
changed in `sim/`, even an exact speed-up or a comment, made the day "stale", and only
a full re-make (about 45 minutes, both days) put it right, producing the same day
again (`compare-day.py`: 11,888 call times, 0 differing). The behaviour seal proves
"same behaviour" in about five minutes instead.

## What is sealed

The day is valid (the build gate, `tools/verify-timetable-variants.mjs`) when both hold:

1. **Railway data, strict.** Every file under `data/routes/kerala_coast/` and the
   timetable pack (`art/timetables/kerala-round-the-clock.json`) is byte for byte what
   the day was made with (the catalogues' `sources`). No file added or removed.
2. **Simulation, by behaviour.** The sources under `sim/` and the native core's sources
   (`tools/native/railcore/src/`, `CMakeLists.txt`) are the ones the last seal in
   `replay-proof.json` recorded. The seal is written only by a reseal whose replays all
   matched.

Also, as before: the engine version in the catalogues, every state's and start's
SHA-256, the audits and the traffic preview with its observer tools. A changed save
format makes the replays fail (the states no longer restore, or the world hashes
differ), so it needs a re-make too.

The native core is new to the seal: the old seal never covered the C++, so a native
change slipped through it. Now it needs a reseal like a `sim/` change.

Without a `replay-proof.json` the old strict check applies: `sim/` must equal the
made-with sources exactly.

## The replay proof

`data/timetables/round_the_clock/replay-proof.json`, recorded right after the day is
made (`--bootstrap`):

- **Replays:** from the saved time state every 30 minutes of game time, 00:00 to the
  day's last state (64 replays), restore, run 10 simulated minutes at the game's step
  (1/30 s) on the native core, dispatcher forecasts computed in step (never by wall
  time), no simulation workers. After every simulated minute, the SHA-256 of the whole
  world state (the save capture, hashed as `tools/compare_state_hash.gd` does). So about
  a third of the day's simulated time is replayed and compared bit for bit, at every
  time of day.
- **Seal:** the digest of the sealed sources (one SHA-256 over "path sha" lines of the
  same per-file digests `prepared_sources.gd` makes), the native digest, the `sim/` and
  native per-file digests (to name what changed), date, git HEAD and uncommitted
  sealed files, the railcore DLL's hash (for information).
- **History:** one line per bootstrap and reseal, with the files that changed.

Godot and Node compute the digests separately; every reseal checks they agree.

## Reseal (after an exact change)

```
node tools/reseal-day.mjs            # about 5 minutes; runs 12 Godot processes
node tools/reseal-day.mjs --check    # is the day sealed for this code? (no replays)
```

- Every replay matches: it writes the new seal into `replay-proof.json` and the gate
  passes. Commit `replay-proof.json` with the code change.
- Any replay differs: it prints `NOT SEALED`, the replays that differ and the first
  simulated minute that differs, and records nothing. The change is not exact: make it
  exact, or treat it as a behaviour change (below).
- Railway data changed: it refuses at once (a real re-make).

Options: `--jobs=N` (default 12), `--godot=<console exe>` (or `GODOT`),
`--only=T043200,...` (run just these replays, record nothing: for diagnosis). Logs:
`.local/reseal/<time>/<state>.log`. Run it from the project root, on the main PC.

`tools/refresh-prepared-fingerprints.mjs` no longer takes `sim/` files when the day has
a proof: those are resealed. It still re-records justified railway-data and observer
changes, after which the day needs a reseal (the replays run again on the new data).

## When a full re-make is still needed

- A deliberate behaviour change (dispatching, physics, timetable): the reseal fails,
  as it should. Re-make as before (`prepare_timetable_variant.gd ... --native-core
  --snapshots --defer-verify`, `verify-checkpoints.mjs`, the delayed run beside it),
  compare with `tools/native/railcore/compare-day.py`, install with
  `tools/install_overtake_day.mjs`, verify. Then record a new proof:
  `node tools/reseal-day.mjs --bootstrap` (it replaces a proof about the old states).
  Since 22 December 2026 pack the installed day first, `node tools/pack-day.mjs --before-proof`
  (`docs/small-day.md`): the proof is about the packed files.
- Any change to `data/routes/kerala_coast/` or the pack.
- A save-format change (`sim/world_snapshot.gd` `VERSION` or what it captures).
- A new engine version.

The full re-make with `compare-day.py` stays the strong proof for deliberate
simulation changes; the reseal is for changes meant to change nothing.

## Packing a sealed day

`node tools/pack-day.mjs` (22 December 2026, `docs/small-day.md`) changes the state files and so
their checksums and the recorded hashes, not what the day does. It carries the seal over
itself, by replaying every state from the old and the new file; the history then has a `pack`
line. `persistence/` is not sealed.

## Limits

- The replays see about a third of the day. A change that alters behaviour only in a
  situation none of the 64 ten-minute windows meets would pass. The other PC's exact
  speed-ups still come with their own A/B proofs; the reseal is the gate, not the
  whole argument.
- Determinism: the replay hashes are reproducible on one PC with one railcore build.
  The other PC builds its own DLL; its compiler could round differently, so reseal on
  the main PC (where the day is made and the game is built).
