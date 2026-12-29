# What the trains you are not in cost to draw

27 December 2026. The question: are the other trains drawn in needlessly high quality? They were.
Now everything beyond about 200 m is drawn as a light form that looks the same at that distance.

## What was wrong
A coach of the full model is about 130 surfaces. The importer's coarser levels stop early: far off,
an ICF coach still was 90,000 to 170,000 triangles and a WAP7 130,000 to 350,000, for something ten
to thirty pixels high. At Ernakulam Junction half of all triangles in the picture belonged to
trains nobody was in.

## What is drawn now
| Distance from the camera | Other trains |
|---|---|
| under 65 m | the full model, its people, interior and own shadows, as before |
| 65 m to the far range | the full model outside, a simple hull for the shadow, as before |
| beyond the far range | the **far form**: one skin of 2,000 to 2,900 triangles with one material; the hull for the shadow; pantographs, lamps, tail marks and boards are still the real ones |

The far range is where a metre of train is 7.7 pixels: 200 m on a 4K screen with a 70 degree view,
never under 160 m (that is the value at 1600x900), further when the view is zoomed in. The first and the
last vehicle of a train keep the full model 1.6 times further out (320 m and 256 m): a locomotive's
face is what a driver looks at. The "train detail" setting scales it. Your own train never changes. At most two vehicles change in a frame, over all
trains; a view that jumps changes the near ones at once.

Night is in the far form too: lit windows glow as brightly as the full model's (compared for the Vande
Bharat and the MEMU), and rain darkens the paint.

The own shadows of the MEMU and DEMU coaches come from one joined shape for each part of the coach since 29 December 2026
(`game/train_shadow_shapes.gd`, made by the build; `docs/performance.md`, "big stations by night"). Their glass throws none.

## Measured
High preset, Direct3D 12, native core, RTX 4090 laptop. Same moment, picture standing still; the
two forms switched in one run, two rounds each. "Other trains" is the difference to hiding them.

Ernakulam Junction, 13:15, 81 vehicles of five trains (ICF, LHB, MEMU, DEMU):

| | 1600x900 before | after | 3840x2160 before | after |
|---|---|---|---|---|
| Triangles, whole picture | 14.9 M | 10.6 M | 18.1 M | 13.6 M |
| Triangles, other trains | 7.08 M | 2.83 M | 9.04 M | 4.59 M |
| Draw calls, other trains | 1,426 | 722 | 1,454 | 909 |
| Graphics card, whole picture | 7.7 ms | 6.8 ms | 16.6 ms | 15.6 ms |
| Graphics card, other trains | 1.66 ms | 0.74 ms | 2.2 ms | 1.2 ms |
| Render thread, other trains | 1.6-2.0 ms | 1.1 ms | 2.0-2.4 ms | 1.3-1.4 ms |

By distance, other trains (graphics card; triangles):

| | 1600x900 before | after | 3840x2160 before | after |
|---|---|---|---|---|
| 0-65 m, 3 vehicles | 0.23 ms; 0.69 M | the same | 0.35 ms; 0.82 M | the same |
| 65-300 m, 27 | 0.92 ms; 4.07 M | 0.52 ms; 2.08 M | 1.37 ms; 5.37 M | 1.01 ms; 3.71 M |
| 300-1000 m, 28 | 0.58 ms; 2.32 M | 0.02 ms; 0.06 M | 0.74 ms; 2.84 M | 0.03 ms; 0.06 M |

Open line, M086 meets S062 (ICF) at 109 km/h, 60 s at 1600x900, one run each:

| | before | after |
|---|---|---|
| Frame, median / 99th / longest | 15.7 / 26.7 / 39.0 ms | 14.5 / 25.8 / 37.3 ms |
| Frames over 33 ms | 24 of 3,635 | 5 of 3,912 |
| Frame while it is within 160 m, median | 21.2 ms | 19.6 ms |
| Script time of the trains, median | 1.81 ms | 1.79 ms |
| Graphics programs compiled while drawing | 0 | 0 |

Every vehicle type in use adds about 0.6 MB on the card (two 512x384 pictures and one mesh); all 47
together about 30 MB (worked out from the files).

## Making them again
`tools/bake_far_trains.gd` draws each model from five sides with the game's own materials and wraps
one skin round it. Its results are `assets/models/ported/far/`. Run it when a model or its paint
changes (a window opens; about a minute), then import:

    <godot> --path . --resolution 400x300 --script res://tools/bake_far_trains.gd -- --only=wap7,icf_gs
    <godot> --headless --path . --import

A model without a far form keeps its full model at every distance; `tests/test_other_trains.gd`
says which. Rules: `game/far_train.gd`. `TRAIN_GAME_NO_FAR_TRAINS=1` is for measuring only.

## Known
- Magnified four times, the change of form can be found in a still picture: the windows of a coach
  are plain, the shutters of an LHB coach a little paler, and the short hood of a WDP4 is a little jagged and its cab windows darker.
- The glass is opaque: beyond the far range you do not see through a coach.
- The low platform at the long-hood end of a WDP4 (1.3 m) is left out.
