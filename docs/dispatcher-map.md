# The dispatcher's map in plan (R81 to R85)

The dispatcher desk and "Explore by time" open on a map: north up, the railway on its
surveyed alignment. The straightened track diagram is still there, one button away
(`Map` / `Track diagram` on the desk; `Track diagram` / `Map` in the tools row of Explore
by time). **Turn** lays the same map on its side, so the coast line runs across the
screen with Kozhikode at the left and Nagercoil at the right and the whole railway fills
a wide desk; **North up** turns it back. Both choices are kept for the session. Since R84
the turn follows the line under the view (`_bearing()`): the bearing of the whole coast
when all of it is in view, the station's own when one fills it, so a station always lies
across the desk and the map swings gently as you move along the line.

Code: `game/dispatch_plan_map.gd`, a subclass of the diagram (`game/dispatch_canvas.gd`).
`geographic = false` gives the diagram back; a railway with no surveyed alignment (the
small test layouts) only has the diagram.

## How it is drawn

Every track is drawn from where the simulation laid it (`graph.position`, the same points
the 3D world is built from). Nothing is traced by hand and nothing is a second copy of
the layout: it is the same railway, read from the same world. At true scale the map
reproduces the laid track exactly: all 2800 edges, largest difference 0.00 m
(`tools/capture_plan_map.gd` prints it; `tests/test_dispatch_plan_map.gd` holds it there).

Two things were learnt getting to that figure, and both are easy to get wrong again:
- **An edge on a curve is longer than its chainage.** Kollam's outer platform roads are
  1855 m long over 1708 m of chainage, so "half-way along the edge" and "half-way in
  chainage" are different places. Placing tracks by chainage and offset alone put those
  roads 70 m out. Positions come from the laid points; chainage is used only for
  direction, and for nodes.
- **The centre line needs double precision.** A 5 m step of the alignment, 130 km from
  the origin, has no trustworthy direction in single precision: a depot 800 m beyond the
  end of the survey came out 2.6 m from where the layout had put it.

## The one liberty

Track centres are about 5 m apart. At a scale that shows a whole station that is one or
two pixels, and no route could be told from the next. So, while zoomed in, each track is
moved sideways from where it was laid, by however much wider than life its offset from
the centre line is being drawn: about 3 pixels a metre while a station fills the view
(16 px between neighbouring tracks), easing off as more of the line comes in so a yard
is never blown up to the size of a town, and less again for anything more than 32 m out
so a depot is not thrown a kilometre from its station. The line's own curves are
untouched, and tracks still meet exactly at the nodes they share. On the inside of a
tight curve the spreading is held within the curve (free up to 0.45 of the radius, never
past 0.8 of it), so Kollam's twelve roads sweep round their 350 m curve in order instead
of crossing its centre (R82). Zoom in until a metre
is more than 3 px and everything is at true scale; zoom out past 18 km across and the
tracks merge into the single line a map of that scale would show. The legend at the foot
of the map says which of the three you are looking at.

## What is on it

- **Lines and curves:** as surveyed. Kollam's reverse curve, the triangle north of
  Ernakulam and the Kottayam line leaving it are where they are.
- **Stations:** a ring on the line at map scale (larger for the principal
  stations, `KEY_STATIONS` in `game/dispatch_canvas.gd`, which the diagram uses too), a name beside it: coast stations named to seaward, the inland line's to
  landward. Zoomed in, the platform faces and road numbers written along the track.
- **The border** between Kerala and Tamil Nadu, broken, with each state named on its side
  of it, from 45 km across (names from 90 km); drawn only when a line into Tamil Nadu's
  plain is built. From the mapped outline in `data/terrain/tamil_nadu.json`.
- **Water:** a band where the line crosses a bridge of 30 m or more
  (`structures.json` and the other lines' bridges). The crossing is where it is and as
  long as the bridge; the short reach either side is a symbol, not the river's course.
- **Signals:** a lamp to the left of the line it governs, as on the ground.
- **Trains:** their true footprint, an arrowhead showing which way they are going, car
  marks when close in. At the scale of the whole railway only your train and the one
  being inspected carry a tag.
- **Routes set** (mint) are shown up to 36 km across; beyond that the line is just the
  line.
- **Furniture:** scale bar, north point, a faint grid, and a locator in the corner
  showing where on the railway the view is (click it to move there).

Controls are the diagram's: drag or arrows to move, wheel or +/− to zoom, Home to fit
the whole railway, click a station name, a signal or a train.

## What a redraw costs

The desk redraws its map ten times a second while it is open, on the main thread.
Measured at the 17:30 railway (`tools/capture_plan_map.gd`):

| View | Old diagram | Map |
|---|---:|---:|
| Whole railway | 60.7 ms | 6.7 ms |
| Ernakulam approach, 9 km | 20.8 ms | 5.6 ms |
| Shoranur, 4.2 km | 24.1 ms | 4.7 ms |
| Thiruvananthapuram, 2.4 km | 15.9 ms | 5.4 ms |

The map gets there by filing every track, set of points and buffer in 2 km squares and
only touching the squares on screen, by keeping each track's line for the zoom it was
made at, by drawing the line once from its centre line at whole-railway scales, and by
working out which points are locked once a redraw from the routes that are set. That
last one was most of the old cost: `RailWorld.switch_lock_reason` walks every route for
every set of points, 20 ms a redraw at a junction. The diagram still does it.

## The ground under it (R85)

The map lies on a picture of the ground: the Arabian Sea, the shore as a thin lighter
line, the backwaters, and the hills shaded as if lit from the north-west, from the low
laterite hills behind the coast up to the Ghats and the gap at Palakkad. It is dark and
low in contrast on purpose, because track, signals and labels are drawn over it.

- **Where it comes from.** `tools/maps/build_relief.py` makes
  `assets/ui/kerala_relief.png` (2803 x 3440, one pixel to 128 m, north up) and the
  generated `game/relief_extent.gd`, from NASA/USGS SRTM GL1 (public domain): the ten
  one-degree tiles from 8 to 12 N that have any land within reach of the railway. Water
  is ground at or below sea level in that data, which is the sea, Vembanad and the other
  backwaters, and also the Kuttanad paddy land, which really does lie below the sea.
- **How it is drawn.** Once a redraw, as one picture for the whole view, with the map's
  own transform, so it turns with the map. The picture ends about 48 km east of Madurai; past
  that the Palk Bay coast is a straight line, seen only when the whole railway is in view.
  Beyond the picture its edge pixels carry on:
  sea to the west and south, and flat land to the east, where the shading was faded out
  for that purpose. There is no frame to see at any scale.
- **Closing in.** A pixel is 128 m, a coarse mosaic at the scale of a station, so the
  picture is let down towards plain ground as the view closes in (full strength from
  36 m a pixel, 42% at 6 m and below). The water is still hinted at.
- **The locator** in the corner carries the same picture, so it is the shape of Kerala.
- A build without the picture draws the map on its plain ground as before.

## Not on it, and why
- **The diagram's own redraw cost** (table above) is fixed only for the wide scales: wider
  than 60 km every track lies on the one line, so the tracks are marked pixel column by
  pixel column and drawn as a few runs (330 ms to 18 ms for the whole railway with the
  Madurai and Pollachi lines; 140 ms before them). Closer in it is as it was, 14-28 ms.
- `tools/capture_map_screens.gd` pictures every screen with the whole map on it (both maps,
  the weather map, Home) from a railway built afresh, and prints what each redraw costs.
