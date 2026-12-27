# A smaller prepared day

22 December 2026, branch `next/smallday` (cut from R126). The recorded day in
`data/timetables` made several times smaller, with nothing changed in how it plays.

## What was large

R126's day: 841 states (458 service starts, 383 five-minute times), 4,982 MB, and 40 more
files (260 MB) that no catalogue lists. Measured in the files themselves:

| Time state | Packed | Unpacked | Passenger records | of them finished trains' |
|---|---|---|---|---|
| 08:00 | 3.0 MB | 18.8 MB | 14.9 MB (80%) | 6.3 MB |
| 12:00 | 4.9 MB | 34.5 MB | 30.6 MB (89%) | 22.0 MB |
| 16:00 | 6.8 MB | 49.9 MB | 45.9 MB (92%) | 37.6 MB |
| 20:00 | 8.5 MB | 63.5 MB | 59.4 MB (94%) | 49.5 MB |
| 30:00 (06:00 next day) | 11.1 MB | 86.5 MB | 82.3 MB (95%) | 81.5 MB |

- A state kept, for every train that had run, who sat in which seat and every passenger
  through every door at its last call, to the end of the day.
- Godot's compressed files pack 4 KB at a time, so what repeats from one train to the next
  was stored again each time.
- The 40 files are left over from the 463-service and earlier days: the installer copies a
  new day over the old one and removes nothing, and the export takes every `*.bin`.

## What changed

- **Packed whole.** `persistence/prepared_state.gd` reads both forms: the present files, and
  one Zstandard frame for the whole state behind a small header (`TGSTATE1`, the unpacked
  size). Starts, times and the tools that open state files go through it.
- **Finished trains' records reduced** (`reduce()` there): for a train in depot storage
  (`stored`) or gone beyond the map (`exited`), the seat lists and the last call's door events
  go. The totals (aboard, boarded, alighted), the coaches' list, the call, phase, doors and
  side stay, and so does everything outside the passenger record.
- **Players' saves are as they were**, in form and in code. A journey begun from a packed
  state makes smaller saves, because the finished trains' lists are no longer in it.

Nothing under `sim/`, the route data or the native core changed: the seal's sources and the
save format are the same.

### Who reads a train's passenger record

| Reader | What it reads | Of which trains |
|---|---|---|
| `sim/passenger_service.gd`, native core (doors, boarding) | seats, ids, events | running |
| `game/passenger_crowd.gd` (riders, people at doors) | seats, ids, events, doors | running and near |
| `game/train_life.gd` (faces, people in doors) | seats, ids, phase, side | drawn, so running |
| `game/coach_directory.gd`, `game/train_walk.gd` (seat list and map, sitting down) | seats | the player's, running |
| `game/weather_body_water.gd`, `stopping_audio.gd`, `listening_space.gd`, `sound_recorder.gd` | doors, phase, side | drawn or ridden |
| `sim/service_progress.gd` (progress card, journey card) | totals, phase, doors | any: **kept** |
| `sim/timetable.gd` (a call left unserved) | the call's marks | any: **kept** |
| `game/traffic_benchmark.gd` (a made-up crowded station, tools only) | writes seats | any: it now gives a reduced train its lists again |

There are no connecting passengers and no station crowd counts in the simulation: people on
platforms are drawn from each running train's own call. Nothing needed the dropped lists.

A train that has ended but is still unloading or on its way to the depot keeps its whole
record until it is stored: it is still drawn.

## The tool

```
node tools/pack-day.mjs --dry-run      # what it would pack and remove; changes nothing
node tools/pack-day.mjs                # data/timetables/round_the_clock, in place
node tools/pack-day.mjs <day folder> --out=<new folder>   # a packed copy; the day is left alone
```

It works in `.local/pack-day/<time>/day` and touches the day only when all of this has passed:

1. Every listed state is read, its checksum checked, reduced, compared with the original part
   by part (`tools/pack_day.gd changed()`, written apart from `reduce()`), written and read back.
2. Every packed state loads as the game loads it and is captured back to the same bytes
   (`tools/verify-checkpoints.mjs`).
3. Every sealed replay runs twice, from the original and from the packed file. The original
   must still match the seal; the packed one must match the original at every minute with the
   dropped records left out of both.

Then the states, the catalogues, `traffic.json`, `service-traffic.json` and
`replay-proof.json` go in together, and the `*.bin` files no catalogue lists are removed. If
it is stopped during that last step: `git checkout -- data/timetables/round_the_clock` and
again. A second run finds nothing to do.

`tools/compare_packed_state.gd` compares one packed state with its original after any length
of running, field by field, with a scripted player for a service start.
`tools/measure_state_load.gd` times a load and its memory.

## The seal

The seal (`docs/day-seal.md`) covers `data/routes/kerala_coast/`, the pack, `sim/`, the native
core's sources, and, through `replay-proof.json`, the checksums of 64 time states and the
world's hash after each minute from them. It does not cover `persistence/`. So the new code
alone leaves the day sealed; packing changes the state files, their checksums and (as the
finished trains' records are part of a world's hash) the recorded hashes. The tool records
those anew only after step 3, keeps the seal's sources as they are, and adds a `pack` line to
the proof's history. Each catalogue gets a `packed` note with the checksum of the catalogue
the day was made with. Later reseals work as before.

## Measured

On a whole copy of R126's day, packed in place (`.local/smallday/day` on this PC), 22 December:

| | Before | After |
|---|---|---|
| Listed states (841) | 4,982 MB | 513 MB |
| Files no catalogue lists | 40, 260 MB | none |
| The whole folder | 5,258 MB | 529 MB |
| Largest state | 11.2 MB | 0.88 MB |

One state, headless, a process each. "Read" is the checksum, unpacking and decoding; building
the railway from it takes about 6 s in both. Memory is Godot's own, above what it held before.

| State | Read | Peak while loading | Kept while loading |
|---|---|---|---|
| Time 00:00 | 30 -> 24 ms | 356 -> 356 MB | 18 -> 18 MB |
| Start K1 (07:05) | 127 -> 83 ms | 463 -> 425 MB | 74 -> 54 MB |
| Time 12:00 | 276 -> 95 ms | 629 -> 438 MB | 160 -> 61 MB |
| Time 20:00 | 522 -> 109 ms | 884 -> 456 MB | 293 -> 70 MB |
| Start M040 (23:38) | 637 -> 105 ms | 1,018 -> 453 MB | 362 -> 69 MB |
| Time 24:00, one core only | 678 -> 114 ms | 1,036 -> 462 MB | 372 -> 73 MB |
| Time 30:00 | 707 -> 45 ms | 1,088 -> 383 MB | 398 -> 32 MB |

- **Every packed state loads** and is captured back to its own bytes: 383 times, 458 starts.
- **All 64 sealed replays**, run from both forms: the originals still match R126's seal (this
  PC's native core gives the main PC's hashes), and the packed ones match them every minute.
- **18 longer runs** (`tools/compare_packed_state.gd`), ten from starts with the scripted player
  and eight from times: 30 to 120 minutes, from 00:13 to 07:50 the next day, in which trains
  finished as they ran. Identical every minute and at the end but for the dropped lists.
- **The build gate** passes on the packed copy, and so do the 253 tests of the files that read
  the shipped day.
- **Saves** written by the unmodified build (`494d777bf`) load and are captured back to the same
  bytes.
- Packing took 95 min with 4 processes on a shared PC (10 packing, 19 packing harder, 33
  loading, 33 replaying).

Found on the way, there before and not from this: two railways one after the other in one
process can differ by the last digit of a kept distance (1e-12 m at S051), the same start twice
over. The replays, one to a process, do not see it.

## For the main PC

The branch holds code, tools, tests and documents; the packed day is not in it. **No day has to
be run again.** With the branch merged, the committed day still loads and is still sealed. To
make it small, on that PC, from the project root:

1. `node tools/reseal-day.mjs --check` says "sealed". If something else merged at the same time
   changed `sim/` or the native core, reseal first (`node tools/reseal-day.mjs`).
2. `node tools/pack-day.mjs --dry-run`: 841 states to pack, 40 files (260 MB) to remove.
3. `node tools/pack-day.mjs` (Node 22.15 or later; a process needs about 1 GB of memory, so
   fewer than the 12 of `--jobs` on a busy PC). It carries the seal over; no reseal follows.
4. `node tools/verify-timetable-variants.mjs` (the build gate), then the suite.
5. Commit `data/timetables/round_the_clock`: about 0.5 GB for this once, and as much again for
   each later day instead of 5 GB. The repository does not shrink: the old days stay in its
   history.

At the next new timetable: make, check and install the day as now, `service-traffic.mjs`, then
`node tools/pack-day.mjs --before-proof`, then `node tools/reseal-day.mjs --bootstrap`.
`tools/prepare-day.ps1` does it in that order. The run folder under `.local` keeps the whole
records, for `--resume-from`.
