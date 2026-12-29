# Windows that mirror the inside (28 December 2026)

At night a passenger who looks at the window sees the lit coach in the dark glass, and the land
through it. The driver sees the cab in the windscreen and the side windows in the same way.
From outside nothing of this shows. The glass of air-conditioned coaches from outside has its own section below.

## How it works

A flat pane mirrors the coach turned over in it. It is as if a second coach stood outside the
window. So that is what the game draws.

1. **A light copy of each coach** (`assets/models/ported/mirror/<vehicle>.res`, 0.3 to 3 MB). It is one
   thin mesh of all that can be seen from inside the windows, with the light of the lamps painted on it.
   `tools/bake_window_mirrors.gd` makes it from the coach as the game builds and lights it, with the
   shadows of the ceiling lamps (under a berth the glass is as dark as the coach).
2. **A small picture.** The copy stands turned over in a small world of its own, with the people who sit in
   the coach. It is drawn from where the eye is, at half the screen's height (three quarters for a cab).
3. **The panes** add that picture to the land behind them.

So a thing in the glass stands where it should for wherever you sit, and moves rightly when you
move your head. The copy is only the empty coach. The people are the game's own, in their own
seats, with their own small movements. The file also says how much of the lamplight comes to each seat, so
someone in the shadow of a berth is dark in the glass too. You do not see yourself: the player has no body.

## How strong it looks

The pane throws back a part of the light inside: 8 % when you
look straight at it, half when you look along it (glass, n = 1.52, both faces). The lamps are the
game's own lamps as they are now. What you notice is that light against the light outside:

- by day it is lost in the bright land;
- at dusk it comes up slowly;
- a lit platform or a town wins while it passes;
- in a tunnel by day it is there at once;
- with the lamps off there is nothing;
- under rain cloud by day the coach's lamps come on, and there is a faint image. (Here is the one rule: it is held to a
  third, because the game shows the lamps brighter against such a day than they are; `day_share`.)

Because of this it also follows any change of the sky, the exposure or the lamps by itself.

## Rain

The drops lie on the outer face, the mirror is the inner one. So the drops are drawn first and the
mirror over them. The drops catch the light of the coach's lamps (`coach_window_rain.gdshader`, `inside`). Wet glass
throws back less, and softly (`haze`).

## Which vehicle has which glass

| Vehicles | Glass | How it is mirrored | Where this is from |
|---|---|---|---|
| ICF 1A, 2A, 3A, CC | sealed, two panes | two images 18 mm apart | two panes: RDSO's note on window film [1]. The model has one sheet; the 18 mm are assumed |
| LHB 1A, 2A, 3A, CC | sealed, two panes | two images, the model's own distance | model, and IRIMEE's LHB notes [2] |
| Vande Bharat, all cars | sealed, two panes | two images 18 mm apart | the model has one sheet; that it is double is assumed from the other sealed coaches |
| Tejas CC, Humsafar 3A, Garib Rath 3A, Vistadome | sealed, the outer pane tinted | two images, the second weaker | model |
| Double-decker | sealed, tinted | two images, the second weaker | model for the tint, two panes assumed |
| ICF and LHB sleeper, general, 2S; Amrit Bharat; Antyodaya | open window with bars. Glass only in the raised shutter above it | the shutter mirrors, the opening does not | model |
| MEMU, EMU, DEMU | the same | the same | model |
| Driving cabs | laminated windscreen, side windows | one image each | model |

[1] RDSO, Annex B, window film: https://rdso.indianrailways.gov.in/works/uploads/File/Annex-B_Window Film .pdf
[2] IRIMEE, salient features of LHB coaches: https://rskr.irimee.in/sites/default/files/LHB%20Salient%20Features.pdf

The orange Vande Bharat is the same coach with other seat colours. So its cars' copies carry a second set of colours
(`night_mirror_dressed.gdshader`), painted in the same run.

Frosted panes, doors and the glass inside the coach do not mirror.

## Driving cabs

`cab_<vehicle>.res` has two lights: that of the desk with its dials and lamps, and that of the ceiling lamp.
So with the cab light off (I) only the dials show in the glass. A screen that is bent (the Vande Bharat's)
counts as one flat pane.

A signal ahead must read as before. Measured in the picture at 21:00, 400 m and 60 m before the signal, WAP-7, MEMU
and Vande Bharat: the lamp's colour changes by 6 of 255 at the most in one channel (WAP-7, red at 60 m, its blue
part), MEMU 4, Vande Bharat 2. The windscreen gets lighter by 4 of 255 on average in the WAP-7, 8 in the MEMU, less
than 1 in the Vande Bharat. What it mirrors is pale and has no lamp in it that looks like a signal.

## The sealed windows from outside

By day the glass of an air-conditioned coach is dark and mirrors the sky and the land. One sees people inside only dimly.
At dusk it turns round, and the lit room shows. Before 29 December 2026 the game drew that glass almost clear, so in
full sun one looked into a white room.

`game/sealed_glass.gd` puts this into the shaders of the ICF, LHB and Vande Bharat glass. It is only for the near side of the coach,
only from outside, and only as far as it is day. From a seat, at night and in open windows nothing changes. A pane is two or four
faces of glass in the model, and each takes its part. The values (16 % of the inside comes through, looking straight at it)
are chosen by eye for the look of tinted glass by day, not measured. The gj94 stock has such glass from `game/fleet_surface.gd`.

The far forms (`docs/other-trains.md`) were made again with it, so that near and far agree. Some of the pale lining shows
through the full model's glass, so the far windows are baked less like metal (`far_mirror` in `tools/bake_far_trains.gd`).
The far colours of the orange train come from its own paint file, and they agreed already.

It costs nothing that could be measured: at 4K, 4 m and 10 m from an LHB 3A and a Vande Bharat, the card's time with the
new look was 0.01 to 0.12 ms below the old look's. That is noise. (Both looks ran in the same shader.)

### The gj94 stock (29 December 2026, second mend)

Humsafar, Tejas, Garib Rath, Vistadome, Antyodaya, double-decker, Amrit Bharat, pantry, generator car, EMU, MEMU and DEMU
take their glass from `game/fleet_surface.gd`. At 18:30 a Humsafar at a platform had cream-white slabs for windows. Two
causes, both old:

- A sealed window is two sheets of glass there, and each was 82 % dense and glowed at .9 at night. The lit coach behind
  could not be seen. Now the outer sheet is the window (`TWIN_PANES`) and the inner one adds a little. With the lamps the
  glass turns clear (82 % dense by day, 17 % by night).
- The sheets of both sides of a coach face the same way in the models, and glass is drawn from the front only: from the
  left these trains had no glass at all. `game/turned_panes.gd` hangs those sheets on each car once more, turned round
  (`tools/bake_turned_panes.gd`, no window needed; again when a model of that stock changes). They use the body's own
  materials and vertex format, so no shader is compiled for them.

The pane's glow follows the lamps in the coach. Where they are lit (the coach within 14 m of the camera and two on each
side) a pane gives .12 and the people and seats show. In every other coach nothing is lit, and the pane gives .31, as the
far form does.

The turned sheets are a layer of glass that was not drawn before, on the left side only. Card time on a Humsafar, medians of
16 rounds: 12 m away +0.045 ms at 2560x1440 and +0.05 at 4K; 4 m away, windows filling much of the picture, +0.01 at
1600x900, +0.09 at 2560x1440 and +0.18 to +0.27 at 4K. Without the folder `assets/models/ported/panes/` nothing is hung
on, and the left side is as it was. In the door windows (an inner sheet only) the pane gives no light of its own: from far
off they are dark in the full model and lit in the far form.

## What it costs

At 4K, "High", RTX 4090 Laptop, 21:00, graphics card time:

| | sitting still | while the head turns |
|---|---|---|
| window seat of an LHB 3A | +0.07 ms | +0.22 ms |
| WAP-7 cab | +0.04 ms | +0.19 ms |

These two are of the graphics card alone, in a scene with nothing else going on, and from before the last bake.

In a whole ride: S091 (LHB 3A, 18:45, 1920 x 1080, "High", 29 December 2026, other work running on the PC), the same turns of
the head with the mirror and without, six times each, 1,200 to 1,900 frames in a group:

| | with, median | without | with, 99 of 100 | without |
|---|---|---|---|---|
| sitting still | 11.9 ms | 11.5 ms | 17.0 ms | 19.0 ms |
| head turning | 12.5 ms | 12.3 ms | 18.7 ms | 18.0 ms |

One frame of 3,042 with the mirror was longer than 25 ms, five of 3,095 without. An earlier ride said 1.1 ms for turning: there
the head turned further with the mirror than without, so that number was wrong. For a ride that compares, start each turn from the same place.

Entering a coach is not slower with the mirror: 40 ms for the longest frame with it, 43 without (`--hitch`, three runs each).
That frame is the game's own. It is the first coach other than yours, and comes once a journey.

The 48 copies are 70 MB together. One is read in 3 to 19 ms, on a thread.

- The picture is drawn anew when the head moves in the coach, the lamps change, or every third frame for the people's
  small movements. A head that only turns sees the same image, further to the side. So the picture is drawn 25 % wider
  than the view and looked up by the way it was drawn, and a new one is due every third frame or before its edge would show.
- It is not drawn when no pane is in view, when you are outside, and by full day, when what the lamps
  put into the glass is less than a hundredth of the light of the land.
- The copy is read on a thread. The programs of the graphics card are made behind the loading screen.
- Nothing is read back from the card in play.
- Temporal anti-aliasing would smear an image that stands still before moving land. So while the train moves
  in the dark, a coach's panes mark what is bright in them for `game/weather_rain_taa.gd`, as the rain does. The rest of the
  pane keeps its smooth edges. A cab's panes never mark: a smooth line ahead is worth more than a sharp dial in the glass.

## When to make the copies again

When a coach's or a desk's model, its materials or its lamps change:

    <godot console> --path . --resolution 320x200 --script res://tools/bake_window_mirrors.gd -- --only=lhb_3a,cab_wap7
    <godot console> --headless --path . --import

About a minute each. `tests/test_night_mirror.gd` says which is missing.

## Looking at it and measuring

- `tools/look_window.gd` takes pictures from any seat or cab, with and without (`--mirror=both`), and
  measures (`--gpu-mirror=<rounds>`).
- Its `--room` compares the light of the room itself with the light of the copy, over whole panes.
- `tools/check_window_mirrors.gd` draws coach and copy from the same places and counts the holes.
- `--no-window-mirrors`, or `TRAIN_GAME_WINDOW_MIRRORS=0`, turns the mirrors off.

## Not done

- You do not see yourself in the glass.
- The next coach through the gangway, the head out of the window, and a free camera flown into a coach have no mirror.
- The second image is shifted as for things about two metres behind the pane; for nearer and farther things it is a little off.
- The Vande Bharat's bent windscreen counts as flat. The image is not bent as it would be.
- Very thin things that lie close together can melt into one in the light copy. The slats of the luggage racks (general, 2S, MEMU,
  EMU and DEMU) are kept, by a finer grid up there.
- Against the room itself a whole pane has .88 to .97 of the light (LHB 3A and sleeper, Tejas, MEMU, Vande Bharat), and about 1 % of it is missing.
- The light copy has the lamps' light only, not the light of a platform that falls into the coach.
- The game's signals have three aspects (red, yellow, green). There is no double yellow to try.
