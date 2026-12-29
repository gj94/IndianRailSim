# Ground mist

The thin white layer over paddy, water and low ground on calm, clear, humid mornings (`game/ground_mist.gd`,
`game/shaders/ground_mist.gdshader`). `TRAIN_GAME_NO_GROUND_MIST=1` leaves it out and brings the older dawn sheets of
`game/world_motion.gd` back. The evening's smoke haze is still that file's.

## When

`amount()` works it out from the hour and the weather alone, so a loaded game has the mist it was saved with.

- It gathers from about 03:00, is thickest from 05:15 to 06:40, and the sun has burnt it off by 08:25. It gets thinner and lower, and holes open in it.
- Wind over 1.7 m/s thins it; at 3.8 m/s there is none. None in rain. Under a full deck of cloud about a fifth.
- Wet soil after rain makes a little more. The game has no calendar: the clear and hazy weathers stand for November to
  February, and a calm dry dawn after rain for the odd misty morning in the wet months.

Why these hours: reports on Kochi's winter fog give 06:30 to 07:30, radiation fog after rain and cool nights, gone with warmth and wind
(inkl.com "Kochi witnesses foggy mornings"; onmanorama.com, 17 October 2019).

## Where

Each tile's builder works out, in squares of 32 m, the level the cold air has run together to (the low places within 100 m count
most) and how much the land there makes: paddy most, water nearly as much, houses and trees little, slopes and knolls none, the dry
country a quarter. The layer is up to 3.4 m deep over that level. Its upper edge has drifting banks and wisps.

## What the driver must see

- It lies in the fields and on the water. On the line's own bank there is about a fifth of it, and its top is 1.2 m over the track's reference.
- Beside the bank, to 46 m, the thick part ends under the driver's eye (2.6 m over the track's reference, the eye is at 4.0), farther off a fifth of the
  distance higher. So the driver looks over it.
- Under every line of sight from a cab to a signal, speed board, whistle board or gate the thick part ends .6 m lower than that line
  (`lowest_look()`, on the lines of `game/sight_lines.gd`), also across the inside of a curve.
- Only where no such line passes may it rise over the cab: some 100 m of line at a time, the train dives in and comes out.
- Over the thick part there is only a veil, .0008 a metre.

`tools/check_ground_mist.gd -- --all [--part=0/2]` works out the mist of the whole map at its thickest and looks at every signal (from up to
520 m), speed board (320 m) and gate (380 m) from the driver's eye every 20 m; less than half of the light coming through is a fault.
On 28 December 2026, whole map: 6,455 signals, boards and gates from 139,587 places, 0 faults. The least light that comes through from a
signal is .92, from a gate .94. The train dives in 755 times, on 59 of 2,646 km of line. A tile's mist takes a builder thread 20 to 40 ms.
These are the distances of `game/sight_lines.gd`; `docs/signal-siting.md` gives none of its own.

## How it is drawn

One pass over the screen, only in its hours; else the node is hidden and costs nothing. For each pixel the shader cuts the view ray to the
part inside the layer and adds the mist up in two to five places along it, jittered (the temporal anti-aliasing blends that; without one the
jitter is smaller and leaves a faint pattern). It is lit by the sky over the horizon, by the low sun (far brighter
towards it) and by the two nearest headlights. The tiles' squares lie in one small picture of 144 x 144 round the camera,
put together when a tile comes. No fog volume, no read-back.
What is nearer than 5 m is clear, from 48 m on it is all there, for plants, ballast and ground alike.

The order is fixed by `render_priority`, not by distance. Leaves with soft edges (alpha to coverage) are drawn among the transparent things, and
those are sorted by the middle of their batch, which may lie behind the eye; then only the ground had the mist, and the plants stood in it like
cut-outs. So every such material has -2 (`LEAVES_FIRST`), the mist -1, and glass, lamps' glow, smoke, spray and rain follow with 0 and more.
`tools/check_mist_order.gd -- "--at=<places>"` lists what is drawn there and finds a leaf that lacks it. A new material with
`alpha_to_coverage` needs the line `render_priority=-2`.

## What it costs

The mist shown and hidden in turn on a standing picture, 3840 x 2160, High, RTX 4090 Laptop, 06:15, clear, at the median (28 December 2026):

| | From the cab | From a coach |
|---|---|---|
| Between Thakazhi and Karuvatta | +0.13 ms | +0.12 ms |
| Between Munroturuttu and Perinad | +0.18 ms | +0.16 ms |
| In the middle of a dive, xz 34406, 103574 | +0.25 ms | +0.19 ms |

So +0.17 ms on average; a dive, some 100 m of line, is over the limit of 0.2. Drives with and without showed no new frame over 25 ms. Outside its hours it
costs nothing.

## Where it falls short

- It does not dim the glow round a lamp or smoke: they are drawn after it. The lamp itself it dims. For later: the glows' shaders could read the mist's map
  (level, amount, top) in their vertex step and add up the mist between eye and lamp in two or three places, once a lamp instead of once a pixel.
- The drops on a wet pane show the land behind them without mist: they read the picture as it is before the transparent things. Known and left so: mist
  needs a calm, clear morning and hardly meets rain.
- Trees and houses stand in it, but it does not flow round them.
