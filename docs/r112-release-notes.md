# R112: signals sited as Indian Railways does, free on foot, and Direct3D 12 (7 December 2026)

The railway, the timetable and the day are R111's (the day's seal is unchanged). Saves from R111
load; a save made on foot in R112 reloads on foot.

## Signals (`signal-siting.md`)
At Turavur the platform road 1 starter's post had been pushed out of its narrow road onto road
3's post, so one head hid the other: road 3's green showed as road 1's red. 43 pairs of signals
on the map stood inside each other like that. Every signal is now sited by the Indian Railway
Signal Engineering Manual (2021), with sources in the guide:
- **On the left of its line** (para 7.1.5(b)), 2.9 m from it; a taller post 2.65 m from it, head
  higher, in a narrow six-foot (drawing 22-D4).
- **On the right only where there is no room, with the arrow** pointing to its line (para 7.1.5(c)):
  the red retro-reflective plate with a white arrow of drawing 19-D10, under the head.
- **Gantries** where several starters stand side by side and will not fit on posts: each head
  hangs left of its own road (Turavur, Haripad, Kanjikode, Madukkarai and 17 more), the beam
  above the overhead wires. **Brackets** where a lone signal's post must stand further off
  (Kayamkulam's KYJ-N1 and KYJ-N3 hang from cantilevers).
- Counts: 1,732 left posts, 142 tall left posts, 46 right-hand posts with the arrow, 76 heads on
  21 gantries, 8 brackets. No head stands nearer another line than its own; none shares a place;
  none is in a track's gauge.

## On foot (`on-foot.md`)
- **On a platform you belong to no train.** The screen shows the station: its nameboard, the
  platform, the clock and the next five trains at this platform (booked time, lateness, from and
  to, STANDING HERE). Hold View (controller) or F12 for the departure boards.
- **Board any train standing at your platform** at any of its doors (A, or a click): you are its
  passenger with the AI driving. Step off at a stop and you belong to no train again.
- On foot, the train keys walk you to the nearest door of a train standing there ("A boards")
  or say what is due; driving controls only remind you. Dispatch's Take control still drives any
  train. A save made on foot reloads on foot.

## Graphics
- **Direct3D 12 is the renderer on Windows.** On Vulkan, R111's benchmark froze at 07:20:18 on
  the run into Ernakulam in six runs of eight with the window in front: the render thread waited
  for ever on a GPU fence (captured with WinDbg; not the overlays, the traffic or the yards). On
  Direct3D 12 it never froze. The first minutes on a new PC compile shaders and may hitch.
