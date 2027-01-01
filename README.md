# IndianRailSim
A Railway Simulator for the Indian Railways built from scratch.

![A Vande Bharat crossing the Periyar near Aluva](showcase/14-periyar.jpg)

A 3D train simulation of the railways of Kerala and their neighbours, built with Godot 4: drive any
train from its cab, ride as a passenger, or run the dispatcher's desk. The map follows the real
alignment from beyond Kozhikode to beyond Nagercoil, through Kottayam, up the Palakkad Gap to
Coimbatore and along the Nilambur and Guruvayur branches, and on into Tamil Nadu: Nagercoil to
Tirunelveli, Madurai and Dindigul, Palakkad and Podanur by Pollachi and Palani to Dindigul, and from
there by Trichy, Villupuram and Tambaram to Chennai Egmore and Beach.
One operating day ships, 917 trains from midnight to midnight, over all of it: mails, superfasts and Vande Bharats on
long routes, many of them to or from beyond the map, with MEMUs, locals and Chennai's suburban trains between them, all running
on signals, interlocking and a predictive dispatcher.

Windows only for now (Direct3D 12 or Vulkan; a recent GPU with 8 GB or more is recommended).

## Pictures

Many more, with a caption each: **[the showcase](showcase/README.md)**.

| | |
|---|---|
| ![Driving a Vande Bharat](showcase/22-cab-vande-bharat.jpg) **Drive from the cab.** Working desks: gauges, handles, screens and lamps follow the train. | ![A window seat in the Vande Bharat](showcase/43-window-seat.jpg) **Ride as a passenger.** Take a seat, walk the train, lean out of the door. |
| ![A WAP-7 with LHB coaches in the morning](showcase/05-wap7-lhb.jpg) **The trains of the Indian Railways.** Old and new, each running to its own performance. | ![An Amrit Bharat Express in the dry country](showcase/03-amrit-bharat.jpg) **From the wet coast to the dry plains.** The country changes with the line. |
| ![Madurai at dusk](showcase/41-madurai-dusk.jpg) **Stand on any platform.** Watch the day's trains come and go, and board one. | ![The whole map from the dispatcher's desk](showcase/52-dispatcher-map.jpg) **Run the railway.** The dispatcher's desk: every train, route and reason on the map. |
| ![Heavy rain near Kottayam](showcase/28-rain.jpg) **Weather over the whole map.** Storms you drive into and out of; the land gets wet and dries again. | ![A Vande Bharat in a station at night](showcase/34-station-night.jpg) **Day and night.** Headlights, platform lamps and lit windows. |
| ![An express leaving Kollam, from the air](showcase/19-kollam-from-the-air.jpg) **Real places.** Houses, trees, rivers and roads where the open maps have them. | ![A landslide on the track](showcase/44-landslide.jpg) **When things go wrong.** Chaos mode puts trouble on your own route, with people at work on it. |

## What is in the game

### Ways to play
- **Drive** any train of the day from its cab: a combined power and brake handle, emergency brake,
  horn, headlights, wipers, cab lamps, doors at stations. Hand your train to the AI driver and take
  it back at any time. How strictly signals are enforced is yours to choose, from Beginner to Strict.
- **Short drives:** 74 drives of 20 to 45 minutes out of the real day, each with something to do, 20
  of them when things go wrong. A report comes at the end.
- **When things go wrong** (off until you choose it): failed signals and points, overhead line and
  engine trouble, animals, slow stretches and more, with a card in the cab that says what to do.
  **Chaos mode** puts seven kinds of trouble on your own route, with people at work on them: track
  work, a signal stuck at red, a rockfall, a flood, a fallen tree, cattle, stuck points.
- **Ride as a passenger:** take a seat, look out of the window or lean out of the door, walk
  through the gangways from coach to coach, stand in the cab behind the driver.
- **On foot:** start on any platform or beside the track, watch trains come and go, read the
  station boards, and board any standing train at a door.
- **Dispatch:** a desk with the whole railway on a map drawn on the surveyed alignment (or as a
  straightened diagram): set routes and points, hold trains, follow any service, jump into any cab
  and back. Auto dispatch runs everything you leave alone.
- **Explore by time:** open the railway at any five-minute state of the day, pick a station or a
  train and start there. Services can also start from their depot, coming out on signals.
- **Save and load** a journey at any moment; fast-forward up to 32x, or skip ahead to your next
  stop, signal or other event while the whole railway runs on.

### The railway
- **The real map:** the coast line from Kozhikode through Ernakulam, Alappuzha and
  Thiruvananthapuram to beyond Nagercoil, the Kottayam line, the Palakkad line through the Walayar
  ghat to Coimbatore, the Nilambur and Guruvayur branches and the chords at Shoranur and Ernakulam.
  In Tamil Nadu, Nagercoil–Tirunelveli–Virudhunagar–Madurai–Dindigul and
  Palakkad/Podanur–Pollachi–Palani–Dindigul, and Dindigul–Trichy–Villupuram–Chengalpattu–Tambaram–Chennai,
  with three and four tracks side by side into the city.
  Track, curves, gradients, bridges, tunnels and station layouts follow OpenStreetMap and SRTM
  terrain.
- **Permanent way:** points and crossovers with interlocking, home, starter and automatic signals
  with route indicators, speed restrictions and speed boards, level crossings whose barriers come
  down for trains, overhead wires, rail joints you hear and can show.
- **A whole day of trains:** 917 services round the clock, booked from each train's own running
  performance, on believable routes (Thiruvananthapuram to beyond Coimbatore by Kottayam and the
  Palakkad Gap, to beyond Kozhikode by the coast), with overtakes booked at passing loops,
  crossings on single line and rakes that come from and return to depots. A predictive dispatcher
  keeps the Vande Bharats clear; a late train makes up time at its stops.
- **Your own timetable:** a service designer in the game and a separate timetable builder
  (`tools\tt-builder.cmd`) that checks a day against the trains' physics and the dispatcher.

### Trains
- **Locomotives:** WAP-7, WAP-5, WAP-4, WAG-9, WAG-12B, WDP-4, WDP-4B, WDP-4D, WDM-3A, WDM-3D.
- **Stock:** LHB and ICF rakes in several classes, Vande Bharat (8 and 16 cars), Amrit Bharat
  push-pull, Tejas, Humsafar, Garib Rath, Antyodaya, Double Decker, Vistadome, MEMU, DEMU and
  the twelve-car Chennai suburban EMU, each running to its own performance.
- **Working cabs** in all the vehicles that lead the day's trains: Amrit Bharat, WAP-4, WAP-5, WAP-7, WDM-3A, WDM-3D,
  WDP-4, WDP-4B, WDP-4D, Vande Bharat, MEMU, DEMU and the Chennai suburban train. Speedometers, handles, screens and lamps follow
  the train; what the game does not simulate, such as air pressure, rests at zero. What is known and
  what is guessed is written down for each (`docs/cabs/`).
- **Inside:** coach interiors with seats you can sit in,
  doors that open at stations, vestibules, passengers boarding and alighting at stations.
- **People:** men, women and children in saris, churidars, mundus, shirts and school uniforms,
  mixed anew for every person. They walk with a real stride, wait, talk on the telephone, read
  the paper, doze at the window or stand in the open door; a waiting crowd on every platform.
- **At stations:** departure and arrival screens that know their own platform, and a public
  address announcing trains arriving, leaving and running late (the voice clips are made on your
  PC: `docs/station-announcements.md`).
- **Ride:** train physics with gradients, curves and braking distances; sway, buffer slack and
  brake behaviour by type of stock.

### The world
- **Kerala as it looks:** stations with their buildings, sheds, footbridges, boards and crowds;
  paddy, coconut groves and tree canopy, backwaters and rivers, hills and the ghat; towns, roads and bridges
  from the map; the drier Tamil Nadu side beyond the gap.
- **Road traffic** on the map's own roads: cars, autos, two-wheelers, buses and lorries that keep
  left and queue at level crossings.
- **Day and night** by the railway's clock: sun, moon and stars, station and street lamps, lit
  coach windows, headlights with a shaped beam, signals that glow through the dark.
- **Weather over the whole map:** showers, steady rain and thunderstorms of real size drift across
  the map, different each journey and the same after a save and load. Choose the weather before a
  journey from its forecast. Storm walls and rain veils in the distance, lightning and thunder that
  arrives at the speed of sound, rain on the windscreen with working wipers, water running off
  roofs and train bodies, ground that wets, pools and dries place by place, paddy that floods,
  rivers that turn brown, umbrellas on the platforms.

### Sound
- Traction motors and cooling fans, the clack of every axle over every rail joint and through
  points, rolling roar, curve and flange squeal, brake squeal and hiss, buffers, wheel flats, wind,
  horns of your own and other trains, all placed where they happen and heard differently from the
  cab, a coach, an open door or the platform.
- Rain on sheds, cab roofs, windscreens and coach roofs, thunder, gusts, wipers, wet wheels, frogs
  and crickets at night.
- **A mixer** with a level and mute for every sound, live while the train runs, with presets for
  speakers, headphones and quiet listening; train and track levels are kept for each kind of
  locomotive.

### Cameras and controls
- Cab, head out of either window, passenger seats, walking, chase and tail cameras, a free camera
  and a camera you can leave anywhere tied to your train; photo-friendly HUD-off view.
- **Keyboard and mouse or a controller** for everything, menus included; an in-game controls guide
  (F1) and a line-ahead card showing the stations, platform roads, next stop and lateness.

### Settings and tools
- Graphics presets from Performance to Epic with every option adjustable, a benchmark with a
  results page, and Direct3D 12 or Vulkan.
- A development launcher (`-- --dev-service=K1 --dev-time=07:20 --dev-view=headout`) that starts
  straight in a journey, tools to look at any place on the map, and about 3,500 headless
  tests of the simulation, signalling and game.

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE): play it, change it and share your changes for free;
**selling it or anything made from it, or any other commercial use, is not permitted**. Anyone who
passes on any part of it must pass on the licence and its `Required Notice` line. Third-party parts
keep their own licences: map data © OpenStreetMap contributors (ODbL 1.0, see the READMEs under
`data/routes/`), SRTM terrain (public domain), buildings from Google Open Buildings v3
and tree heights from the WRI and Meta canopy height maps v2 (both CC BY 4.0, see `data/scenery/open_trackside/`), Poly Haven textures (CC0), the Godot engine (MIT).
Every asset's source is listed in [docs/assets.md](docs/assets.md).

## What you need

- **Godot 4.7.2** (the standard build, not .NET), from godotengine.org's download archive or
  WinGet (`GodotEngine.GodotEngine`, version 4.7.2). The tools use the console exe `Godot_v4.7.2-stable_win64_console.exe`;
  set the `GODOT` environment variable to its path if it is not under WinGet's folder.
- **Node.js 22.15 or later** (the day's preparation and checks).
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
headless), `disruptions/` what goes wrong on it, `game/` the rendering, cameras, sound and UI, `persistence/` saves and prepared days,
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
