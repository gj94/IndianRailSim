# The development launcher

The user, 5 December 2026: "a development launcher that jumps into a save or a service at a
given time under AI control without the UI". One command takes you from the shell to the
place you want to look at: no Home, no browser, no pause menu.

- `tools/dev-launch.ps1` starts it (from this project, or `-Package` for the newest build in
  `D:\Games`), raised to AboveNormal, out of Windows power throttling and in front.
- The game reads `--dev-*` flags after `--` (`game/dev_launch.gd`). The packaged game takes the
  same flags: `TrainGame.exe -- --dev-service=V001 --dev-time=07:20` (builds after R110; R110
  and older ignore them and open Home).
- Your own profile: saves, preferences and the log are the ones you play with.

## Copy and paste

From the project folder (PowerShell):

```powershell
# V001, the Vande Bharat, running in to Ernakulam Junction at 07:20: head out of the driver's side, AI driving
tools/dev-launch.ps1 -Service V001 -Time 07:20 -View headout

# the same, out of the right-hand window and turned to look back along the train
tools/dev-launch.ps1 -Service V001 -Time 07:20 -View headout:right:back

# K1 standing at its origin, you at the controls (the browser's "Drive this service")
tools/dev-launch.ps1 -Service K1 -Drive

# K1 standing at its origin, the AI taking it out, you in the cab
tools/dev-launch.ps1 -Service K1

# V001 at 07:20 in seat 20 of car 4, as the seat map numbers them
tools/dev-launch.ps1 -Service V001 -Time 07:20 -View seat:4:20

# the middle coach's passenger view (Alt+2)
tools/dev-launch.ps1 -Service V001 -Time 07:20 -View passenger:middle

# Ernakulam Junction's platform 1 at 18:30, the railway at x4, no HUD
tools/dev-launch.ps1 -Time 18:30 -View platform:ERS:1 -Speed 4 -Clean

# Kottayam by name, any platform, monsoon
tools/dev-launch.ps1 -Time 07:20 -View platform:kottayam -Weather monsoon

# beside a track, 420 m along edge ERN_P1 (edge names: the dispatcher's map, look.gd's LOOK lines)
tools/dev-launch.ps1 -Time 07:20 -View track:ERN_P1:420

# the dispatcher's desk at 08:00
tools/dev-launch.ps1 -Time 08:00 -View desk

# the newest save as you left it; or quick save from the outside view; or slot 3's previous backup
tools/dev-launch.ps1 -Save latest
tools/dev-launch.ps1 -Save quick -View outside
tools/dev-launch.ps1 -Save 3:backup

# the newest packaged build in D:\Games instead of this project
tools/dev-launch.ps1 -Package -Service V011 -Time 18:30 -View cab

# a picture, no hands: once the scenery is in and 10 s have run, the game saves its own picture and quits
tools/dev-launch.ps1 -Time 07:20 -View track:ERN_P1:420 -Clean -Shot pictures\ern.png -ShotAfter 10 -Resolution 1600x900
```

The packaged game on its own (Command Prompt or PowerShell):

```
D:\Games\TrainGame-Kerala-Coast-R1xx-Windows\TrainGame.exe -- --dev-service=V001 --dev-time=07:20 --dev-view=headout
```

`Get-Help tools/dev-launch.ps1 -Detailed` lists the script's parameters.

## Without the prepared day

After a change to the map the day's prepared states do not load until the day is made again.
`tools/journey_from_state.gd` starts the real journey from a single state file instead
(`tools/prepare_timetable_variant.gd ... --save-at=07:00` writes one, about ten minutes to
07:00), with this launcher's `--dev-` flags for the place and `--ui-tour` for pictures; its
header has the command.

## The flags

All after `--`. `-Service V001` in the script is `--dev-service=V001` in the game, and so on.

| Flag | Script | Meaning |
|---|---|---|
| `--dev-service=<id>` | `-Service` | A service of the day. On its own: its prepared start at its origin (as the browser). With a time: where it is then. |
| `--dev-time=<time>` | `-Time` | The railway at that time: `07:20`, `07:20:30`, `D2-07:20` (or `31:20`) for the second morning; the day runs 00:00 to D2 07:50. |
| `--dev-save=<save>` | `-Save` | `quick`, `1`-`5`, `auto1`-`auto3`, `latest`, `3:backup`, or a full path to a `.tgs` file. Not with a service or time. |
| `--dev-view=<view>` | `-View` | Where you are (below). |
| `--dev-ai` | `-AI` | The AI drives your train. |
| `--dev-drive` | `-Drive` | You drive. |
| `--dev-speed=<n>` | `-Speed` | Fast-forward from the start: 1, 2, 4, 8, 16 or 32. |
| `--dev-paused` | `-Paused` | Start paused, with the pause menu, as a normal start does. |
| `--dev-clean` | `-Clean` | No HUD (F4). |
| `--dev-weather=<w>` | `-Weather` | `clear`, `hazy`, `overcast`, `monsoon`: this run only. |
| `--dev-graphics=<p>` | `-Graphics` | `Performance`, `Balanced`, `High`, `Epic`: this run only. |
| `--dev-shot=<file.png>` | `-Shot` | Once everything around has loaded, save the game's own picture and quit. |
| `--dev-shot-after=<s>` | `-ShotAfter` | Seconds the railway runs before the picture (default 5). |

Script only: `-Package` (newest `D:\Games\TrainGame-*-Windows`), `-Executable <exe>`,
`-Resolution 1600x900`, `-Console` (the console Godot: output in its own window), `-Wait`
(wait, print the run's `DEVLAUNCH` lines, exit with the game's code; `-Shot` waits anyway),
`-NoFront` (leave the window where Windows puts it), `-EngineArgs '--rendering-driver','d3d12'`,
`-Extra '--startup-trace'` (more game flags).

### Views

| View | Where |
|---|---|
| `cab` | The driver's seat (the default for a service or a time). |
| `headout[:left\|right][:back]` | Head out of the cab window; left is the driver's side, where the signals are. `back` turns to look back along the train, as the benchmark's arrival does. |
| `passenger[:first\|middle\|last]` | A passenger coach, as Alt+1/2/3. |
| `seat:<coach>[:<seat>]` | Sitting in that seat, numbered as on the seat map ("Coach 3", "Car 4"; seats from 1). A taken seat gives the nearest free one, and says so; without a seat, the first free one. |
| `platform:<station>[:<number>]` | Standing on the platform, as Explore by time's Visit station. The station by code (`ERS`) or name (`kottayam`); the platform by its number. |
| `track:<edge>:<metres>` | The free camera 2 m from the track at eye height, as Explore by time's start beside the track. |
| `free` | The free camera over the track 35 m ahead of the train, 18 m up, looking back down along it (over the track because the railway keeps that space clear of trees). It stays where it is: a moving train runs under it and away; `tied` goes with the train. |
| `tied` | The same, tied to the train (G). |
| `outside[:close\|far\|tail]` | The outside cameras following the train, as the controller's view cycle has them: chase (16 m), far chase (55 m), rear. |
| `desk` | The dispatcher's desk (D), on your train, over the far chase camera. |

A save with no view keeps the view it was saved with.

## Home's developer page (Ctrl+D)

With the game already open, **Ctrl+D on Home** opens a page that is not in the menu: Service,
Time, Save, View, Driver, Speed, Weather and HUD, **Start**, and **Copy the command line**
(the same choices as a `tools/dev-launch.ps1` command, for the clipboard). It shows the
game's own flags underneath, remembers the last choices (`user://dev_launcher.cfg`) and goes
through the same checks: a choice that cannot work comes back to the page with the reason.
Esc goes back to Home.

## What it does

1. **Checks the flags** before anything loads (`DevLaunch.parse`). A flag that cannot work
   leaves the game on Home with the reason on the card, and a `DEVLAUNCH error:` line in the
   log, for example *"Developer start: --dev-time=7.20: give HH:MM or HH:MM:SS (07:20), or
   D2-HH:MM for the second morning"*.
2. **Loads on the loading thread** with the busy screen and its Cancel, as any start does
   (`DevLaunch.prepare`, called from `game/launch.gd`):
   - a **service alone**: its prepared start (`persistence/service_starts.gd`); `-Drive` hands it
     to you as "Drive this service" does;
   - a **time**: Explore by time's five-minute state at or before it
     (`persistence/railway_times.gd`), then the railway runs on under the AI to the second
     asked for. A time on a five-minute mark loads fastest; another minute adds the run on,
     about ten seconds a minute on this PC, shown on the busy screen;
   - with a **service at that time** it must be out on the railway then; if it is not the
     message says when it runs and suggests a time (*"V011 has not started by then: it runs
     from 18:13 to 23:57. Try --dev-time=18:20"*);
   - **without a service**, a train view rides the fastest running service (the same one every
     time, as the benchmark); a platform view starts on no train, holding the next train due
     at that platform ([on-foot.md](on-foot.md)); a track view picks the train nearest the place;
   - a **platform** or **track** becomes Explore by time's "station" or "track" start;
   - a **save** is read and checked as Saved journeys does (`persistence/save_store.gd`,
     `game/save_validation.gd`).
3. **Applies the rest in the journey** a frame after it is built (`game/dev_launch_runner.gd`):
   the view through the game's own calls (`_pilot_camera`, `_head_out_camera`,
   `_passenger_preset`, the seat map's `sit:`, `_prepared_platform`, `_trackside`,
   `_attached_camera`, the desk), who drives, the speed, the HUD, then unpauses (unless
   `--dev-paused`). A view the train cannot give (a seat on a train with no coaches) says so
   in a toast and the log and falls back to the cab.

Who drives: a service or a time is the AI's unless `--dev-drive`; the AI's starts leave the
dispatcher's manual service clear, as a passenger ride or Explore by time does, so the railway
runs as the AI ran it. A save keeps its own driver unless `--dev-ai` or `--dev-drive` is given.

The start happens once per run: back on Home, the game is the game. Restart from the pause
menu restarts the journey the normal way (paused).

### For scripts

Lines in the game's log (`%APPDATA%\Godot\app_userdata\Train Game\logs\godot.log`) and on
stdout begin with `DEVLAUNCH`: `starting:`, `started:` (train, clock, view, driver), `ready
after N s` (with `--dev-shot`), `picture saved:`, `note:` (a view this train cannot give and
what was done instead, e.g. a taken seat) and `error:`. With `--dev-shot` the railway
is held (without the pause menu) until everything around has loaded, then runs
`--dev-shot-after` seconds, so the picture shows the railway that long after the time asked
for, whatever the PC's loading speed. The game exits 0 when the picture was saved and keeps
running when unfocused (no pause on focus loss). If the scenery is still loading after 240 s
the picture is taken anyway, with a warning.

## Tests

- `tests/test_dev_launcher.gd`: flags to requests, every bad flag's message, times on both
  days, every view, and on the installed day: a service's start for the AI and for you, a
  service at a time and one not running then, a time between the five-minute states run on
  to the second (and Cancel), platforms by code, name and number, tracks, a missing save;
  Home's developer page gives the same flags and command.
- Each view was looked at in a windowed run with `--dev-shot` (6 Dec 2026, isolated
  `APPDATA`): cab, head out left and right-looking-back, passenger, seat, platform, track,
  free, tied, outside, desk, a service's start driven by you, a time between the five-minute
  states, a quick save, a service not running then (Home's card), and the developer page.
