# IndianRailSim
A Railway Simulator for the Indian Railways built from scratch.

A 3D train simulation of the railways of Kerala and their neighbours, built with Godot 4: drive any
train from its cab, ride as a passenger, or run the dispatcher's desk. The map follows the real
alignment from beyond Kozhikode to beyond Nagercoil, through Kottayam, up the Palakkad Gap to
Coimbatore and along the Nilambur and Guruvayur branches. One operating day ships: **Kerala Round
the Clock**, 448 services from midnight to midnight with long-distance mails, superfasts, Vande
Bharats, MEMUs and locals, all running on signals, interlocking and a predictive dispatcher.

Windows only for now (Direct3D 12 or Vulkan; a recent GPU with 8 GB or more is recommended).

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE): play it, change it and share your changes for free;
**selling it or anything made from it, or any other commercial use, is not permitted**. Anyone who
passes on any part of it must pass on the licence and its `Required Notice` line. Third-party parts
keep their own licences: map data © OpenStreetMap contributors (ODbL 1.0, see the READMEs under
`data/routes/`), SRTM terrain (public domain), Poly Haven textures (CC0), the Godot engine (MIT).
Every asset's source is listed in [docs/assets.md](docs/assets.md).

## What you need

- **Godot 4.7.2** (the standard build, not .NET), from godotengine.org's download archive or
  WinGet (`GodotEngine.GodotEngine`, version 4.7.2). The tools use the console exe `Godot_v4.7.2-stable_win64_console.exe`;
  set the `GODOT` environment variable to its path if it is not under WinGet's folder.
- **Node.js 22 or later** (the day's preparation and checks).
- **Visual Studio 2022 Build Tools** with the *Desktop development with C++* workload (it brings
  CMake and Ninja) and **Python 3**, to build the native core.
- About 15 GB free: the repository is about 4 GB, Godot's import cache and the prepared day add
  the rest.

## Build

1. **Clone** this repository (no Git LFS needed).
2. **Build the native core** (the simulation's fast path, a small GDExtension):
   ```
   git clone --depth 1 --branch 10.0.0-stable https://github.com/godotengine/godot-cpp .local/native/godot-cpp
   tools\native\railcore\build.bat
   ```
   It writes `.local/native_bin/railcore.dll` (a few minutes the first time). If CMake picks up a
   Python shim it cannot use, set `RAILCORE_PYTHON` to a real `python.exe`.
3. **Prepare the day** (about an hour; it runs the whole day once and saves the states every
   service starts from):
   ```
   powershell -ExecutionPolicy Bypass -File tools\prepare-day.ps1
   ```

## Play

- From the editor: open the project in Godot 4.7.2 (the first import takes a while) and press
  **Play** (F5). Or from a terminal: `Godot_v4.7.2-stable_win64.exe --path .`
- Or **build a Windows folder** you can copy anywhere: install the 4.7.2 export templates in the
  editor (Editor > Manage Export Templates), then
  `powershell -ExecutionPolicy Bypass -File tools\export-windows.ps1` (it writes
  `export/IndianRailSim-Windows/TrainGame.exe`).

In the game, **F1** explains the current scenario; keyboard, mouse and controllers are supported.

## Make your own timetable

`tools\tt-builder.cmd` opens the timetable builder, a separate small app: stations, platforms,
times, repeats, checks against the trains' own physics and the dispatcher, and an export the game
imports (F5 service designer, Import). See `docs/tt-builder.md`.

## Contributing

Issues and pull requests are welcome. Layout: `sim/` is the simulation (no rendering; it runs
headless), `game/` the rendering, cameras, sound and UI, `persistence/` saves and prepared days,
`tests/` the headless tests, `tools/` the build and data tools, `docs/` the design notes.

Tests (with the native core built and the day prepared):
```
set TRAIN_GAME_NATIVE_CORE=1
powershell -ExecutionPolicy Bypass -File tools\run-tests-parallel.ps1
```
One file: `Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd -- --filter=<name>`.
Changes under `sim/` change how the day runs: run `node tools/reseal-day.mjs` afterwards (it
replays the day and tells you whether the change kept it the same), and re-prepare the day when it
did not.

By contributing you agree that your contribution is shared under this repository's licence.
