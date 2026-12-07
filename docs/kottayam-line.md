# The Kottayam line (R71): a second line on the map

Ernakulam–Kottayam–Kayamkulam is the first line added beside the coast line: 112.8 km,
17 stations, double throughout. It is step one of `docs/route-extension-plan.md`, from the
research in [gj94/route-research-](https://github.com/gj94/route-research-).

## What is real and what is reconstructed

| Part | Source |
|---|---|
| Alignment | The mapped track in the same 6 October 2026 OSM extract as the coast (ODbL) |
| Station positions and names | OSM; register names and platform counts from the route research (India Rail Info) |
| Station roads, loops, throats, signals | Reconstructed, as on the coast. Platform counts are honoured; positions are not surveyed |
| Rail heights | SRTM-derived, smoothed and grade-limited (steepest 1.26%), as on the coast |
| Line speed | The game's 130 km/h double line. Curves post their own limits (slowest 65 km/h, at Kottayam) |
| Junction approaches | Reconstructed links: see below |

**The research notes say the line leaves Ernakulam Junction's south end. The mapped track
says otherwise, and the game follows the map.** The line leaves the *north* end and curves
east past the diesel shed to D Cabin. A train between the coast line and the Kottayam line
therefore reverses at Ernakulam, as the Venad Express does. The chord from C Cabin that lets
trains from the north skip Ernakulam Junction is not modelled yet (it belongs with the line
to Shoranur).

**Junction approaches.** The game's station throats are longer than the real ones (full
1 km roads and crossovers at both ends), so both junctions sit further from the platforms
than in reality:
- **Ernakulam:** the junction is about 300 m north of where the real curve starts. A
  reconstructed 300 m-radius curve carries the line east, up to 400 m north of the mapped
  track, and rejoins it 2.6 km along. It runs through mapped city blocks. **With
  `Kerala.ernakulam_chord` on (5 Dec 2026) this end is the mapped one**: the single leg from
  Ernakulam Jn's east fan at the mapped turnout to D cabin (ERSD, a block station of this line
  at its mapped node), the double line from there; the line is 313.2 m shorter and every
  position beyond the old 2,400 moves by that much (`docs/ernakulam-chord.md`).
- **Kayamkulam:** a reconstructed link of about 800 m brings the line onto the coast line's
  north throat.

Ernakulam to Tripunithura is 10.4 km in the game against 9.7 km officially for that reason.

**Kottayam tunnels.** The mapped path uses the two 1957 tunnels south of Kottayam. The game
draws that stretch as an open cutting: the tunnels are not built. Tried on 3 December 2026 (they are
in the line's spans, OSM 1016502578 and 1016515775, 84 m and 71 m, at line chainage 59.6 and
59.9 km): the game's Kottayam yard runs over both sites, with four roads (platform roads and
ladders, laterals -11.6 to +6.3 m) at the first and three at the second, so any bore leaves a
track running into a headwall. They need the yard's south throat moved north of 59.6 km first,
which changes the layout and the day.

## How two lines fit a railway built around one

The coast line is unchanged. Every coast chainage, edge and signal is what R70 had:
`Kerala.branch_lines = false` builds a railway with R70's layout signature, and
`tests/test_second_line.gd` checks it.

- **Own chainage axis.** The second line's chainage starts at `LINE_BASE` (400 km), so the
  two lines never share a number. Its alignment, stations, sections and bridges are appended
  to the coast's (`Kerala.merged()`), and everything that works per edge (track, wires,
  bridges, earthworks, signals, curve limits) needs no change.
- **Junctions** (`_junction` in `sim/layouts/kerala_coast.gd`) are single-lead, just outside
  a station's crossovers: a short stem of the coast line worked in both directions, a 60 km/h
  lead to the junction point, and a turnout onto the line's Down and Up tracks. Every platform
  reaches the line through the existing station crossovers. Ernakulam's is on the Up line at
  the north end; Kayamkulam's on the Down line at the north end.
- **Stabling fans.** The fan on the junction's side of each throat starts 700–740 m further
  out, beyond where the Kottayam line has curved clear of it (`depot_setback`). A first
  version dropped those two fans. Terminating coast trains then crossed the throat to the fan
  on the other side, departures from Ernakulam slipped by minutes, and by mid-afternoon the
  single line had jammed around Cherthala. Trains from Kottayam that end at Ernakulam stable in
  a new fan off the south throat, east of the coast line and clear of the single line
  (`_line_depot`); the old south fan hung off the single line itself and is not built.
- **Frames** (`sim/line_frames.gd`). Positions on different axes cannot be subtracted.
  `seen(frames, x, from)` re-expresses a position on the observer's axis, so that
  `(seen - from) * direction` is the distance ahead through the junction between them. The
  dispatcher, the forecast and the overtake solver use it wherever a train is compared with a
  station, a call or another train. At Ernakulam the sense reverses: leaving northwards
  (coast direction −1) is direction +1 along the Kottayam line.
- **Sections by name.** Code that took "the section after station *i*" by index now asks
  `tracks_beyond(station, direction)` or `neighbour(station, direction)`, which stay on the
  station's own line.

## Data and pipeline

```
python tools/maps/kottayam_line.py plan       # alignment, stations, roads, bridges
python tools/maps/kottayam_line.py terrain    # 108 elevation tiles
python tools/maps/kottayam_line.py features   # OSM features in the corridor
python tools/maps/kottayam_line.py tiles      # 1,780 scenery tiles
```

Needs a 64-bit Python 3.12 for the libraries in `.local/kerala-route/python`.

| Output | Contents | Fingerprinted for the prepared day |
|---|---|---|
| `data/routes/kerala_coast/lines/kottayam.json` | Everything the railway is built from | Yes |
| `data/routes/kerala_inland/` | Terrain and scenery tiles only (473 MB) | No |

Where the two corridors meet, the inland tile replaces the coast's tile of the same key. It
holds both corridors' features.

## Timetable

`tools/timetables/kerala_overtakes.gd` books trains via Kottayam by naming every station on
their path (`K_PATTERNS`). The planner (`path_planner.gd`) measures junction hops on the
second line's axis and does not treat two trains that ran by different lines as having
overtaken each other.

Trains that used to appear at Kayamkulam "via Kottayam" now run the line from Ernakulam.
The line also has its own intercities and all-stations MEMUs. See `docs/overtakes-day.md`.

## Screens

- **Dispatcher map:** the Kottayam line is drawn as its own strip after Nagercoil, 6 km
  beyond the end of the coast line. The two junctions are not drawn as joined.
- **Kilometre posts** on the line count from Ernakulam Junction.
- **Service Designer:** one running direction is chosen for a service. Where a service starts
  or ends at Ernakulam via Kottayam, the designer reverses that one stop.

## Not done yet

- Authored station buildings for Kottayam, Chengannur and Tiruvalla (they use the standard
  coastal station family).
- The C Cabin chord and a north portal for Kottayam-line trains from beyond Ernakulam.
- (Done: level-crossing gates and W/L boards, 3 December 2026; the Western Ghats skyline is in the horizon terrain, tiles N09E077 and N10E077.)
- A two-row dispatcher map that draws the junctions.
