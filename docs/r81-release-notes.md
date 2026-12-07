# R81 release notes (1 December 2026)

R80 with a new look from end to end, a dispatcher's map that shows the railway as it
really lies, and the benchmark on the Home screen. The simulation, the timetable, the
map of the railway and the sound are untouched; R73 to R80 saves load.

## One look for the whole game

Every screen now draws from one small set of colours, one typeface (Bahnschrift, the
road-and-rail signage face that ships with Windows; Segoe UI where it is missing) and one
set of parts: panels, buttons, key caps, status chips, and the station nameboard in
railway yellow. `game/menu_theme.gd` is that set; the screens no longer carry their own
colours.

- **While driving.** The block of text in the corner is replaced by a driver's strip:
  speed in large steady figures, the limit as the yellow board beside the line, the handle
  as a bar that fills right for power and left for brake, and the next signal as a lamp
  with its distance. Going over the limit rings the board in red; an emergency brake
  takes over the bar. The line about the route ahead (gradient, next limit, platform
  side) sits beneath.
- **Where you are going.** A card under the toolbar carries the next stop on a nameboard,
  what is happening there (boarding, time to go, how far), and the railway's clock.
- **The toolbar** shows each button with its key: Progress F12, Dispatch D, Help F1,
  Menu Esc.
- **Notices and toasts** are panels with a coloured edge instead of loose text over the
  picture.
- **Home** has quieter menu rows, the route as it is now built (Kozhikode to Nagercoil,
  with Kottayam) and a Benchmark entry.
- **The loading screen** is the Home photograph dimmed, the words set low on the left and
  one thin line of progress across the foot.
- **Settings and the benchmark page** are set to a readable width instead of rows the
  width of the screen. The controller guide dims the page behind it.
- **Help (F1)** describes the railway as built, not the 277 km it once was.

## The dispatcher's map

The desk (D) and Explore by time open on a map: north up, on the surveyed alignment. The
curves are the real curves. Kollam's reverse curve, the triangle north of Ernakulam, the
Kottayam line leaving the coast line and Shoranur's junction are where they are on the
ground, and the whole railway at once is the shape of Kerala's coast.

- **Map / Track diagram** on the desk switches between it and the straightened diagram.
  **Turn** lays the map on its side so the line runs across the desk, Kozhikode at the
  left and Nagercoil at the right, and the whole railway fills the width; **North up**
  turns it back. Both choices are kept for the session. Explore by time has the same two
  buttons at the end of its row.
- Zoomed out, the tracks merge into one line and principal stations are named beside it.
  Zoomed in to a station, tracks are drawn further apart than life so that each road,
  signal and train can be told from the next: the legend at the foot says so when it is
  happening. Zoomed right in, everything is true to scale.
- Water is marked where the line bridges it. Signals stand to the left of their line.
  Trains carry an arrowhead showing their direction.
- A locator in the corner shows where on the railway you are looking; click it to move.
- Drag, wheel, arrows, +/−, Home, and clicking a name, signal or train all work as on
  the diagram.
- The desk is lighter to have open. Its map is redrawn ten times a second; the diagram
  took 16 to 61 ms each time, the map takes about 5 to 7.

The details, the one liberty taken with scale, and what is not on the map (sea and hills:
the terrain data stops at 10° N) are in `docs/dispatcher-map.md`.

## Benchmark on the Home screen

Home → **Benchmark this PC**. A full run takes about six minutes, a quick check about two.
It uses your own graphics settings with V-sync off, shows a line saying where it has got
to, stops on Esc, and returns to Home with the results: a typical frame rate with the
railway running, the roughest moments (the slowest 1% of frames), what fast-forward at ×8
and ×16 really reached, and a row for every view. Earlier runs are listed beneath, with
the change since the run before. The full reports are kept in the game's user folder
(`benchmarks`, the newest twelve).

Measured from the R81 package on this PC (4K, High graphics): riding on the slot 5 save 48 fps with the slowest 1% of frames at 29.5 ms (R80 the same night: 48 fps and 30.6 ms), so the new HUD costs nothing; the four busiest stations 46 to 61 fps; fast-forward ×8 holds and ×16 reaches ×12.4.

## What to test

1. **Drive and ride with the new strip.** Is the speed readable at a glance from the
   sofa? Go over a limit: the board should ring red. Brake and power: the bar should fill
   the right way. Approach a red signal: the lamp should show it.
2. **The journey card** at a stop, leaving a stop, and between stops.
3. **Open the desk (D).** Find your train, zoom out with the wheel until the whole
   railway shows, zoom into Ernakulam, Kollam and Shoranur. Press Turn and do the same.
   Switch to Track diagram and back. Set a route on the map (click an entrance signal,
   then an exit). Does the frame rate hold up better with the desk open than it did?
4. **Explore by time** from Home: move the clock, pick a station, switch map and diagram.
5. **Benchmark this PC** from Home: a quick check first, then stop a second run with Esc.
6. **Menus:** Home, journeys, saved journeys, settings (each page), the controller
   guide, the pause menu, F1 and F12 panels. Anything cramped, clipped or hard to read at
   4K on the TV is worth a note, with a screenshot if you can.
7. Everything listed for R80 still applies.
