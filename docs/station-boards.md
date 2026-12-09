# Station departure and arrival boards

Every sheltered platform has double-sided 55-inch information TVs hung
between the shelter columns: one at halts, three per platform at
stations. The face toward one end shows **Departures**, the other
**Arrivals**. The screens near you show the live board for that station:
booked time, train, name, destination or origin, expected time, platform
and status (On time, Late N min, Approaching, At platform, Boarding,
Departed, Arrived, Not stopping). Screens at other stations, and screens
more than about 100 m away, show an idle board pattern.

Each screen names the platform it hangs over in an amber plate beside the station name
(an island's screen names both, "PLATFORMS 2 · 3"), and the trains for that platform
stand out: a blue row with an amber edge and the platform number in an amber box
(9 December 2026). The full-screen board opened from a screen marks the same trains.

## Using a board

Step off your train at a stop (cab side door or coach doorway, see
[walking.md](walking.md)), walk under a screen and look at it. Press
**left click / A** when **View the departure and arrival boards** appears.
The full-screen board opens on the side you were facing.

| Action | Keyboard / mouse | Xbox |
| --- | --- | --- |
| Departures / arrivals | Left/Right, Tab, Q, or click a tab | LB/RB or D-pad Left/Right |
| Select a train | Up/Down, W/S, wheel, click a row | D-pad Up/Down |
| Page | PgUp / PgDn | |
| Filter by platform | P or the Platform button | X |
| Close | Esc, E, Backspace or Close | B or Y |

The panel on the right lists the selected train's remaining calling points,
with expected times when it is running late. The railway keeps running
while the board is open; walking is held until you close it.

## How it works

- `game/station_board.gd`: rows from every service's timetable (including
  future services still in depot supply). It looks four hours ahead.
  Departed trains stay for 90 s; terminated arrivals stay for 4 min.
  Expected times carry the latest known lateness. A train standing in the
  station shows the platform it actually used. Platform numbers match the
  hanging number boards (`platform_tracks` order).
- `game/station_board_screens.gd`: screen sites (mid-bay, island platforms
  once) and the housing/rods/screen faces built with each station chunk.
- `game/station_boards.gd`: picks the nearest station within 450 m every 2
  s, renders a departures and an arrivals page (1024x576 each) for every platform surface
  (`Screens.groups`) into one SubViewport; each screen picks its own row of pages by the
  instance uniform `board_group`; it, finds the screen
  the walker faces (8 m reach) and runs the interactive panel.
- `game/station_board_display.gd`: the LCD-style board drawing shared by
  the TVs and the panel. `game/shaders/station_board_screen.gdshader` box-filters
  the board texture (it has no mipmaps) and fades to the idle pattern far away.
- Review captures: `tools/capture_fidelity.gd -- --boards`.
