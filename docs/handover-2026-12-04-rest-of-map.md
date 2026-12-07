# Handover to the other PC: build the rest of the researched map (4 December 2026, evening)

Read `CLAUDE.md`, the top entries of `docs/progress.md`, `docs/route-extension-plan.md` (the
plan and milestone M6 onwards), `docs/kozhikode-line.md` and `docs/kottayam-line.md` (how the
last two extensions were built, and where reality differed from the research), and
`docs/day-seal.md` (new today). The research is in `github.com/gj94/route-research-`
(`kozhikode-extension.md`, `station-layouts.md`). Start from backup branch
`route/lines-and-kottayam` at this handover's commit or later.

## The job (the user, 4 December: "build the rest of the map that is researched")
What is researched and not built, in a suggested order:
1. **Shoranur junction complete:** its Palakkad line as far as the Palakkad Gap starts, the
   Nilambur branch (Shoranur–Nilambur Road), and the B-cabin chord (the triangle avoiding the
   reversal at Shoranur).
2. **Palakkad Gap:** Shoranur–Palakkad–Coimbatore (about 100 km, the second ghat line,
   13 stations, plan M6). It needs more SRTM terrain tiles: **the user approved downloading
   them** (4 Dec 2026, public NASA data). Log each file and its source in `docs/assets.md`.
3. **Guruvayur branch** (Thrissur–Guruvayur).
4. **The chord** from the Kottayam line to Ernakulam Town (the C–D chord), so trains between
   the lines need not reverse at Ernakulam Junction.
Each as its own milestone and commit set, each leaving the game buildable.

## How (as for Kottayam and Kozhikode)
- **The mapped track decides**, not the research notes (they had the Kottayam line at the
  wrong end of Ernakulam). Check OSM geometry first.
- Each extension behind a layout switch like `Kerala.north_line` / `Kerala.branch_lines`, so
  turning it off builds today's map with the same layout signature (prove that).
- Map pipeline: the 64-bit Python 3.12 runtime (`CLAUDE.md` / memory notes:
  `...\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe`); the 32-bit `py`
  cannot load the libraries.
- Route data in its own folders (`data/routes/kerala_<line>/` as the north and inland lines
  are). **Rendering data never goes in `data/routes/kerala_coast/`** (every file there seals the
  prepared day).
- Stations: platforms, roads and berths in the route data. Station buildings are now drawn
  by the game from the station's class (`game/kerala_station_building.gd`, `docs/station-buildings.md`),
  so new stations get Kerala buildings without models; give each station a sensible class.
- Bridges: add new spans to `data/terrain/bridge_types.json` (your bridge work, `docs/real-bridges.md`).

## The day
New lines are a real change to the railway: the behaviour seal will (correctly) fail and the
day must be re-made. The day must also gain services on the new lines.
- Extend **Kerala Round the Clock** (the installed day, now with terminal limits) with services
  on the new lines through the timetable authoring tools (`tools/author_round_the_clock_timetable.gd`,
  `--check` must print REPRODUCED). Keep the existing services as they are where you can;
  say clearly where they move.
- Trial-run the days without snapshots (memory: no checkpoints until ship), normal and delayed
  (`--delay=600 --delay-at=27000`), and put the audit table in the progress entry as for the
  terminal-limits timetable (finished, events, longest waits with ids, overtakes, crossings).
- The main PC then makes the days with snapshots, verifies the checkpoints, installs, runs
  `node tools/service-traffic.mjs <normal run> data/timetables/round_the_clock` and
  `node tools/reseal-day.mjs --bootstrap`, then builds.

## What this PC (main) does
You can't render. The main PC checks the new lines in pictures (`tools/look.gd`: stations,
bridges, crossings, cuttings, the ghat) and fixes scenery, regenerates road surfaces, runs the
full test run and builds. Flag anything you could not check visually.

## Rules (as before, plus today's)
- You own `sim/`, `tools/native/`, `tools/maps/`, route data, `data/terrain/`, timetable tools
  and art packs. Don't edit these `game/` files (the main PC is working on stutters, doors and
  the service browser): `game/main.gd`, `game/platform_audio.gd`, `game/geographic_world.gd`,
  `game/frame_trace.gd`, `game/launch.gd`, `game/depot_start.gd`, `game/door_control.gd`,
  `game/hud*.gd`, `game/world_view.gd`, `game/simulation_warmup.gd`. If scenery code must
  change for a new kind of place, keep it small and say so.
- Native core only for tests and proofs (`TRAIN_GAME_NATIVE_CORE=1`).
- Exact changes to `sim/` that are not part of this job no longer need a re-make: say so and
  the main PC reseals (`docs/day-seal.md`).
- Work on a new branch, e.g. `route/rest-of-map`; push it to the backup at each milestone and
  mark the top `docs/progress.md` entry **READY** with the checks when one is ready to merge.
