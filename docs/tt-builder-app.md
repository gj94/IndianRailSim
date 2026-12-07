# Timetable builder: the app

The timetable builder's window: make a timetable of your own for the Kerala railway,
see straight away whether its times can be run, run it through the game's simulation,
and export it to the game. It is a scene of its own (`tools/tt_builder/app/main.tscn`)
and never loads the game or its 3D world. The file format, the station catalogue and
the export are the core's (`docs/tt-builder.md`); the realism checks are the checks'
(`tools/tt_builder/check/`, `docs/tt-builder-check.md`).

## Starting it

```
tools\tt-builder.cmd                      the last timetable you had open
tools\tt-builder.cmd my-coast.ttb.json    that timetable
tools/tt-builder.ps1 -Fresh               a new timetable
tools/tt-builder.ps1 -MeasureLaunch       how long the window takes to come up
```

`tools/tt-builder.cmd` starts the project's Godot (`.local\godot\Godot_v4.7.2-stable_win64.exe`)
straight away, without PowerShell. Where that is missing it hands over to
`tools/tt-builder.ps1`, which finds Godot 4.7.2 in the WinGet packages folder (or takes
`-Executable`). Both use the Compatibility renderer: for a 2D window it comes up faster
than the game's Forward+ (`-Forward` in the script uses Forward+ anyway). `-Console`
uses the console Godot, so the app's output shows.

### Launch time

Measured on this PC (Ryzen 7 7840HS, Radeon 780M) on 7 December 2026 with
`tools/tt-builder.ps1 -MeasureLaunch`, the core's sample timetable open and the
catalogue cache warm, while about twenty other Godot processes (other work) were
running: **the first frame 0.97 to 1.18 s after the Godot process starts** (median
1.1 s over three runs), the station catalogue in about 0.05 s after it. Of that, the
engine and compiling the app's scripts take about 0.8 to 0.95 s (an empty Godot scene
reaches its first frame in about 0.5 s under the same load, 0.41 s on a quieter PC),
building the window about 0.1 s, and drawing the first frame 0.06 s. The
Compatibility renderer saves about a quarter of a second against Forward+ (0.41 s
against 0.66 s for the empty scene).

The checks are not part of that: they bring much of `sim/` with them (about 1.5 s to
compile), so they are loaded on the catalogue's thread after the catalogue, with the
window already up, and read their model of the railway there; until then the
findings list says so and only the core's own checks run. The very first start after
a change to `sim/` or the route data takes longer: the catalogue is built again
(about 5 s, on that thread, with the window up) and then the checks' railway model
(about 8 s more).

## The window

- **Toolbar**: New, Open, Recent, Save, Save as, Undo, Redo, Simulate, Export to the
  game, Keys (the keyboard list), and the timetable's name.
- **Services** (left): every service with its id, name, first and last station, first
  departure and how many errors and warnings it has (red when any is an error). The
  id is coloured by stock kind. Above it a filter: every word typed must be in the
  id, the name, the stock, its kind or one of its stations. Under it New, Duplicate,
  Delete, Up and Down.
- **Views** (right, Ctrl+1 to Ctrl+5): Calls, Graph, Platforms, Simulation, Notes.
- **Findings** (bottom right): every finding of the timetable, errors first, then
  warnings, then notes (the first 300; "Selected service only" narrows it to one
  service). Click a finding to go to its cell, or its Apply to take its suggestion;
  the whole message is on hover.
- **Status bar**: what was last done or refused (for a few seconds), unsaved
  changes, the number of services and stations, and the file.

The window remembers its size and place, and the recent timetables, in
`user://tt_builder/settings.cfg` (the game's user folder, `%APPDATA%\Godot\app_userdata\Train Game\`).

## Editing a service

The header has the name, the id (letters, digits and _; it must be new), the stock
(grouped by kind), the class (the dispatcher's priority; "Default" leaves the key out
and the stock's class applies), the rake (where the stock has more than one) and the
speed cap in km/h (empty for the class's). Under them a summary (first and last
station and times, the journey time, how many stops and passes) and the actions on
the whole service: Insert passing stations, Fill realistic times, Repeat, Return
working.

### The calls grid

One row a call: number, station, platform, arrival, departure, stop or pass, and the
running time from the call before and the dwell. The last row adds a call: type a
station there. `+` inserts a call below a row and `×` deletes it; a right click on the
row number has every row action.

- **Station**: type a code or a name; a list opens under the cell with the stations
  that match, best first (the catalogue's search), each with how many platforms it
  has and whether it is a halt or a cabin. Up and Down move in the list; Enter or Tab
  takes the highlighted station; Escape closes the list. Without the list, the best
  match is taken.
- **Platform**: "any" leaves it to the dispatcher; otherwise the station's platforms
  by their labels (the hover gives the length and whether trains can leave at both
  ends). Up and Down step through them; a key chooses the next platform with that
  number ("2" for Platform 2).
- **Arrival and departure** read `0615`, `615`, `6:15`, `06:15:30`, `6.15`, `061530`,
  `+3` (three minutes after the time before: the call's own arrival for a departure,
  else the call before), `+1:30`, `+90s`, `+2.5`, `D2 06:15`, `30:15` and `06:15+1`
  (the next morning). A time more than twelve hours before the time before it is
  taken as the next morning (`00:15` after `23:50`). An empty cell clears the time.
  A time the cell cannot read is refused and the status bar says why. The first
  call has no arrival and the last no departure.
- **Stop / pass**: Space toggles, S stops, P passes. A call made a pass keeps one
  time (the earlier). The first and last calls always stop.

The keyboard goes through the grid like a spreadsheet: Tab and Enter to the next
cell, Shift+Tab and Shift+Enter to the one before, Up and Down to the same cell in
the row above or below, Escape to undo the typing in a cell. A cell's typing is
committed when the keyboard leaves it; each commit is one undo step.

### Whole-service actions

- **Insert passing stations** puts in, as passing calls without times, every station
  the catalogue's path goes through between two calls (Ctrl+P for the gap after the
  call the cursor is on, the button for every gap).
- **Fill realistic times** (Ctrl+L) keeps the first departure and works forward: each
  run between two stops takes the checks' technical minimum running time for the
  service's stock (`minimum_run`) plus a recovery margin (7% unless changed); each stop
  the dwell given (a minute unless changed), or the longer dwell already booked when
  "keep longer dwells" is ticked; stops on whole minutes when asked. The passing
  times follow from the run's sections (where the minimum run puts the train,
  stretched to the run as booked), on the half minute. Then the checks look at the
  service on its own, and where they find a dwell too short for the passengers to get
  off and on (or for the train to turn back) the service is filled again with their
  dwell there. The whole fill is one undo step.
- **Repeat** (Ctrl+R): copies of the service leaving every N minutes, first
  departures from one time to another (the original's own time is skipped), placed
  after it, each named after the original with its time ("Kollam MEMU 07:30").
- **Return working** (Ctrl+B): the calls reversed, leaving the terminus a turnround
  time after arriving, with the same running and dwell times. Platforms go back to
  the dispatcher's choice except at the terminus, unless "keep the platforms".

### The services

Ctrl+T adds a service after the selected one (its stock), Ctrl+D duplicates it (the
copy is named "... copy" and gets a new id). In the list, Delete deletes and
Alt+Up/Alt+Down move; Enter goes to the calls. Ctrl+PgUp and Ctrl+PgDn select the
service above and below. Every change, including a delete, can be undone.

## Is it realistic?

**The quick checks** (the checks' `quick`, with the core's `validate`) run after every
edit, on a thread of their own: the window never waits for them, and the marks
follow a moment after the edit (about 20 to 45 ms for a timetable of a few services;
about 0.4 s for 128). An edit made while they run asks for another run when they
end. A cell with an error is red, with a warning amber; the messages are on hover.
Notes (for example "no recovery margin left") are in the hover and the findings list
but do not colour the cell. A row whose error or warning has a suggestion shows
**Fix** (Alt+Enter): it sets the suggested fields in one undo step. The graph rings
the calls with errors and warnings.

**Simulate** (F5, again to cancel) runs the timetable in the game's simulation (the
checks' job: a headless child process on the native core, the game's dispatcher,
these services alone on the railway). A progress bar shows how far the railway clock
has got. The results list each service with its worst lateness, and for each call the
booked and simulated arrival and departure and the lateness: green within a minute,
amber within five, red beyond, blue when more than a minute early. Where a train was
held, a row says where, from when, for how long and why. The simulation's findings
join the list. An edit after the run marks the results as older than the timetable.
A few services take tens of seconds (eight services: about 35 to 60 s on this PC).

## The views

- **Graph**: a time-distance graph of a corridor: its stations down the side in path
  order, spaced by distance, time across, a line for each service, coloured by stock
  kind (legend in the corner), so that trains meeting or running close can be seen.
  The corridor starts as the longest service's route; type two stations or press
  "Selected service's route" to change it. Click a line to select its service,
  double-click to go to the nearest call; the wheel zooms the time, dragging pans,
  Fit shows everything. The selected service is drawn yellow, its selected call
  dotted. "Simulated times" draws the last simulation's times dashed.
- **Platforms**: one station's platforms, a row each (and "any" for calls left to the
  dispatcher), time across: a bar from arrival to departure for each stop, a tick
  for each pass. Bars that overlap on one platform are outlined red. It follows the
  selected call unless "Follow the selected call" is off; type a station to look at
  another. Click a bar to select its call.
- **Notes**: the timetable's notes, saved in the file.

## Export to the game

Export (Ctrl+E) writes the game's service pack for the timetable with the core's
`export()` (on a thread: the first export builds the railway, a few seconds), which
also runs the game's own check of the pack. The pack goes to
`user://tt_builder/exports/<name>.pack.json` (the game's user folder) unless another
path is typed. The window shows the core's messages: where the pack is and how to
play it (in the game, F5 for the service designer, Import, choose a service, Play
selected service), the warnings that matter (a pass that became a technical stop, a
train turning round); or, for a timetable with errors, that it was not exported and
why.

"Prepare and install in the background" then has the game prepare the timetable as
it prepares its own day, saving each service's start and a state every five minutes,
and installs it in the game's user folder (`timetables/user_<name>/`): it starts the
core's command line (`tools/tt_builder/core/cli.gd --prepare --snapshots
--install-after`) as a process of its own, which goes on if the builder closes. It
runs the whole day with saved states, so it is long; it has not been run on this PC
(the rule here is no runs with saved states). The folder
`user://tt_builder/prepared/<name>/` holds the timetable, the command
(`prepare-and-install.cmd`, to run it again) and its output (`run.log`). The game
lists installed timetables when started with `TRAIN_GAME_USER_TIMETABLES=1` (the
core's hook in `persistence/operating_days.gd`; docs/tt-builder.md, "The game hook").

## Files

Open, Save and Save as use Windows' own file dialogs; timetables are `.ttb.json`
(the core's format). Recent lists the last ten. New, Open, Recent and closing the
window ask first when there are unsaved changes (Save, Don't save, Cancel). Undoing
back to the saved state makes the timetable clean again.

## The keyboard

| Keys | |
|---|---|
| Ctrl+N, Ctrl+O | New timetable, open one |
| Ctrl+S, Ctrl+Shift+S | Save, save as |
| Ctrl+Z, Ctrl+Y (Ctrl+Shift+Z) | Undo, redo (typing in a text field is undone by the field first) |
| Ctrl+T, Ctrl+D | New service, duplicate the service |
| Ctrl+PgUp, Ctrl+PgDn | The service above, below |
| Ctrl+F | Filter the services |
| Delete, Alt+Up, Alt+Down | In the services list: delete, move |
| Tab, Enter (with Shift) | The next cell (the one before) |
| Up, Down | The cell above, below; on a platform the platform before, after |
| Escape | Undo the typing in a cell |
| Space, S, P | On the stop/pass cell: toggle, stop, pass |
| Ctrl+I, Ctrl+Delete | Insert a call above, delete the call |
| Alt+Up, Alt+Down | In the grid: move the call |
| Ctrl+P | Insert the stations passed between this call and the next |
| Alt+Enter | Apply the row's suggestion |
| Ctrl+L, Ctrl+R, Ctrl+B | Fill realistic times, repeat, return working |
| F5 | Simulate (again to cancel) |
| Ctrl+E | Export to the game |
| Ctrl+1 to Ctrl+5 | Calls, graph, platforms, simulation, notes |
| F1 | The keyboard list |

## Command line

After `--`: a `.ttb.json` file to open; `--ttb-fresh` (a new timetable);
`--ttb-probe=<file>` (writes the Unix time, the engine's milliseconds at the first
frame and at the catalogue, the catalogue's load seconds and the engine's milliseconds
when the window began and finished building, then quits: what `-MeasureLaunch` reads); `--ttb-shot=<png>` (saves the window's own picture once the
catalogue and the checks are in, then quits), with `--ttb-view=graph|platforms|simulation|notes`,
`--ttb-select=<service id>` and `--ttb-tour=picker|fill|repeat|return|export|keys|simulate`
to show those first. Pictures are for checking the layout; the window must be open.

## The code

`tools/tt_builder/app/`, preloaded by path (no `class_name`), built in code:

| File | |
|---|---|
| `main.tscn`, `main.gd` | The window, the toolbar, files and settings, the keyboard, the check thread |
| `backend.gd` | The one door to the core and the checks: the catalogue on a thread, findings, minimum runs, the simulation job, the export thread and the prepare process |
| `model.gd` | The open document, undo and redo (a copy of the document per step), the selection, clean and dirty |
| `ops.gd` | Edits on a document as plain functions: services, calls, passing stations, repeat, return working, suggestions |
| `times.gd` | What a time cell reads; durations and clock text |
| `fill.gd` | Fill realistic times |
| `services_panel.gd`, `service_editor.gd`, `calls_grid.gd`, `station_picker.gd` | The services list, the service's header and actions, the grid, the station list |
| `findings_panel.gd`, `sim_panel.gd` | The findings list, the simulation and its results |
| `time_graph.gd`, `platform_view.gd`, `time_axis.gd` | The graph, the platform occupancy, their shared time axis |
| `dialogs.gd`, `style.gd` | The dialogs (made when first needed), the theme tweaks and colours |

Godot's default theme, a font size of 15 with figures of one width (the default
font's `tnum` feature), and a few colours; no fonts or pictures of its own. On a
high-density screen the window scales with the screen's DPI.

`LineEdit.text_changed` arrives a frame after the typing, so the grid never uses it
to know whether a cell has typing in it: a cell has typing when its text differs from
what was last put in it.

## Tests

`tests/test_ttb_app_ops.gd` (the cell times, the edits, undo and redo, fill realistic
times) and `tests/test_ttb_app_ui.gd` (the window driven by keys pushed into it:
typing a service from the keyboard, bad times and Escape, undo and redo keys, stop
and pass, inserting and deleting calls, passing stations, findings on cells and Fix,
the services list keys, repeat and return working, fill realistic times, a click on
the graph and on the platform view, save and open and the unsaved-changes question,
the simulation's results, the export and its refusal). They run headless on the real
catalogue and checks:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/run-tests-parallel.ps1 -Jobs 8 -Filter ttb_app
```

## Not done yet

- The graph shows one corridor at a time; a service off it is not drawn.
- Calls cannot be dragged to reorder (Alt+Up/Alt+Down and the row menu move them).
- Platform labels are the core's; a rake with a single formation shows "Its one
  formation" rather than the catalogue's rake label.
