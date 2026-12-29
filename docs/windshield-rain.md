# Rain on the glass: windscreens, wipers, coach windows, head out

Presentation only (7-8 December 2026, the overnight monsoon work). Nothing here is read by the
simulation; the weather never changes speed, adhesion or braking. The rain rate, wind and gusts
come from `game/weather_state.gd` (written by the rain/sky code); this code writes the two wiper
fields there (`wiper_mode`, `wiper_phase`) for the wiper sound.

## One height map (26 December 2026)

The windscreen's water is now the water of `labs/windscreen-water` (the user approved its look there). What
stands under *How it works* and in the sections of 11 December is the water before it (`drops`), kept for where there
is no compute (headless, the Compatibility renderer) and for comparing (`--glass-water=old`). The wiper switch, the
sounds, the weather and the side and coach windows are as they were.

- **The water** (`game/glass_water.gd`, `game/shaders/glass_water.glsl`): a film in cells and up to 65,536 drops, worked
  out on the GPU 60 times a second in whole units, so none is lost or made. Rain lands with its size and speed; a small drop
  hangs; one heavy enough runs, down at a stand and up the glass at speed; it takes in what it touches and leaves a wet
  track. A blade pushes the water before it and lets it go where it turns. Its line is the blade's own straight line.
- **The picture** (`game/shaders/glass_water.gdshader`): one height map; the bend, the dark rims and the glints all come
  from its slope. Leaves are not in the screen copy (*Holes in the screen copy*, below): there the picture itself shows
  through, behind the same haze and rims. `glass_water_mark.gdshader` marks the water for TAA.
- **Lights** (`game/glass_lights.gd`): the 12 strongest signals, lamps, lit houses and headlights within 500 m, gathered
  five times a second, glint in the drops.
- **Quality** follows the graphics setting: Low 2.2 mm cells and 16,384 drops, High 1.5 and 40,960, Epic 1.1 and 65,536.
- **A dry glass costs nothing:** it is not worked out in clear weather once it has dried, nor outside the cab.

Checks: `tests/test_glass_water.gd` (headless: how much rain a glass meets, the swept line, lights, the fallback) and
`tools/check_glass_water.gd` (windowed, some seconds, needs a graphics card: water balance, hanging and running, up or down with
speed, wiping, roof water, drying). Headless Godot has no compute, so **the suite cannot test the water's behaviour**:
run the tool after changing the shader.

**Costs** (26 December 2026; `--glass-water=both --glass-gpu`, whole frame with the water on against off, medians; Vande Bharat
cab, storm, wipers fast, 2560x1440, RTX 4090 Laptop, no vsync). The proposed limit is **1.5 ms on High**.

| Scene | Water before | This water | Its own GPU work |
|---|---|---|---|
| High, standing view, glass at 120 km/h (two runs) | 0.0, 0.2 ms | 1.3, 1.3 ms | 0.9 to 1.0 ms |
| High, running at 109 km/h, 40 s | - | 1.1 ms | 0.8 ms |
| High, night, 129 km/h | 0.0 ms | 1.4 ms | 1.2 ms |
| Performance, standing view, glass at 120 km/h | 0.2 ms | 0.7 ms | 0.4 ms |

### An even load (26 December 2026)

Those figures are from before this change. The water as merged added 0.5 ms a frame in a storm (V001 at 07:30, 89 km/h, wipers fast, source run, picture of
4096x2304, R129 against the water, two runs of 25 s each: 12.09 and 12.19 ms before, 12.65 and 12.66 with it), but it was handed out unevenly, and had two stalls:

- A whole step fell on every second or third frame, and up to four on the frame after a slow one. **Now** a step has four parts (`PARTS`), shared out over
  the frames there are, and no frame gets more than one step. Below 60 frames a second a step is as long as the frame, to a thirtieth of a second.
- The 15 programs were made at the first rain: 87 ms on the render thread. **Now** they are made with the cab, while the journey loads (`prepare`), and let go
  with it (`forget`). One glass takes 3.5 ms (7.5 before).
- Coming back to the cab ran four extra steps a frame for 90 frames. **Now** 24 long steps, one a frame, with more rain (`catch_up`).
- The blades are taken where they will be when the step's picture is ready, so that the water's edge stays at the rubber.

| Vande Bharat glass (3.0 x 2.2 m), storm, High; the water's GPU time | mean a frame | most in a frame |
|---|---|---|
| 170 frames a second | 0.38 ms | 0.79 ms |
| 120 | 0.53 | 0.81 |
| 60 | 1.03 | 1.13 |
| 40 | 1.09 | 1.13 |
| in the game, V001, 79 frames a second | 0.77 | 1.06 |

At the first rain, outside and back in the cab the longest frame at 120 frames a second was 8.3 ms, as every other. The whole frame costs what it did (12.62 ms).
The slowest frames of that scene (99th 23 ms) are the same with the old water and in clear weather: they are single railway steps of 20 to 31 ms.
Measure again with `tools/time_glass_water.gd` (25 s; `--events`, `--stages`), in the game with `--glass-trace=<file>`. Epic and other graphics cards are not measured.

Known: at platform canopies the falling roof water is drawn inside a WAP-7's cab; the water before this did the same.
The locomotives without a windscreen that is found (WDM-3A/3D, WAG-9) still get no water.

## What you see

- **Drops on the windscreen** land at the rate the rain, your speed and the wind give. They bead
  and hang; they grow with the rain that lands on them and by merging with what they touch; once
  heavy enough they run down. On the move the air pushes them up and out over the cab front (from
  a stagnation point low on the glass, moved to windward by a crosswind); at high speed the small
  ones are torn off. Running drops leave a wet trail of tiny droplets, and the next drop takes
  the same wet track, so the water runs in rivulets.
- **How wet the glass is follows the rain and your speed together** (8 December 2026). A drizzle
  at a stand leaves beads that hang for minutes; a downpour at a stand streams down the glass
  without a pause. A train drives into the rain: at 130 km/h a raked nose takes four or five
  times the water it takes standing, an upright loco front (which catches little falling rain)
  far more, so moderate rain at speed sheets the glass as a downpour does at a stand, and the
  water races up the glass, faster the faster you go. About 30 km/h is the in-between: the air
  holds the drops against gravity and they swell before they go either way.
- **Rain landing** (from the windscreen lab): a drop arriving on the glass
  splashes out into a ragged blotch for a moment before it beads; on glass that is already wet
  each raindrop's strike shows as a short-lived blotch, a great many in a downpour. A raindrop
  falling into a running drop adds to it without a splash.
- **Water the blades leave**: the bank a blade drops where it turns gathers into drops only just
  big enough to run, unevenly spaced, and runs down from there; water lines start where a drop
  lets go and run to the edge of the glass.
- **A film**: between wipes the glass fills with micro-droplets (mist); in a downpour a sheet of
  running water with rivulets flows down at a stand and up the glass at speed; each blade leaves
  a thin streaky smear along its arcs and a ridge of water at the edge of its sweep.
- **Refraction**: every drop is a small lens. What is behind it shows in it upside down and out of
  focus (the sky at its foot, the ground at its head), with a dark rim and a glint on its crown.
- **Lights at night**: each lamp, signal and headlight ahead blooms into a halo in the mist and
  running water, shows as a point in every drop that sees it (the field of sparks of a wet
  windscreen), and smears into streaks across the wiper's arcs (radially from the wiper pivot),
  as a real smeared screen does. Your own headlight lights the water from outside (L: off, dim,
  bright changes it): the drops glow faintly and the wet glass takes a faint milky veil, so the
  arc a wiper has just cleared shows darker than the wet glass around it.
- **Wipers** turn on the cabs that have them in their model (WAP-7, Vande Bharat, the gj94 locos
  and units: WAP-4, WAP-5, WDP-4/4B/4D, MEMU, EMU, DEMU, WAG-12B): the model's own arm and blade
  are taken off the body and turned on a pivot about the glass normal. A cab without them gets
  plain steel arms with rubber blades, one per pane. The swept arc clears, then wets again.
- **Window bars** of the open coaches: drops hang under them and fall ("Window bars" below).
- **Coach windows** (sitting or walking in a coach), and the cab's own side windows. At a stand
  drops grow, let go and run straight down, taking others along. On the move many streams run back
  and down, flatter the faster you go: they start and stop, join and tremble, small drops are torn
  off and new rain lands all the time. Fewer and slower in light rain (28 December 2026, below).
- **Head out** in heavy rain: now and then a drop on the "lens", soft and out of focus, which
  slides a little and clears in a few seconds. Facing the way you travel catches more.

- As the train brakes in heavy rain, the water standing on the cab's roof comes over the top edge
  in a few heavy runs (`roof_pour`, from `game/train_wetness.gd`; `docs/wet-weather.md`, "A
  train's water history"; 23 December 2026).

## The wiper switch

| Input | Action |
| --- | --- |
| Z | Next: auto → off → intermittent → slow → fast → auto |
| Shift+Z | Back a step |
| Pad: hold R3 + RB / LB | Next / back (as Z / Shift+Z) |

**Auto** (the default) is what the AI driver does: off when dry, intermittent in light rain,
slow in steady rain, fast in heavy rain or at speed (the water reaching the glass grows with
speed), with hysteresis so it does not hunt in a passing shower. When the AI takes over again the
switch goes back to auto. Slow runs about 40 wipes a minute (1.5 s a cycle), fast about 65
(0.92 s), intermittent one slow wipe every 5 s. Switched off mid-stroke, the blades finish the
stroke and park. A toast says where the switch is.

## How it works

Files: `game/windshield_rain.gd` (the game's glue, a child of the game scene; the switch, auto,
evidence flags), `game/windshield_view.gd` (one cab's glass), `game/glass_drops.gd` (the drop
model), `game/wipers.gd` (switch and motion), `game/cab_glass.gd` (finding the windscreen),
`game/cab_wipers.gd` (finding and turning the wipers), `game/coach_window_rain.gd`,
`game/lens_drops.gd`, shaders `game/shaders/glass_drop*`, `windshield_film*`, `windshield_state`,
`windshield_trail`, `windshield_common.gdshaderinc`, `coach_window_*`, `lens_drops`.

1. **The windscreen** (`cab_glass.gd analyse`): the glass triangles in front of the driver's eye
   facing along the track (lamp covers, gauges and decals excluded by material), the nearest sheet
   (deeper for a steeply raked nose). Their area-weighted normal gives the glass frame: x across as
   the driver sees it, y up the glass, out away from the driver. They are rasterised into a 1 cm
   grid of coverage and depth, which splits the glass into panes, places drops on curved glass and
   kills drops that run onto a frame or pillar. Found once per model and cab end.
2. **The drops** (`glass_drops.gd`), metres and seconds in the glass frame. Contact-line adhesion
   holds a drop with a force proportional to its radius (`K_PIN r`, varied ±35 % by a smooth "dirt"
   field, weaker once it moves: contact-angle hysteresis). Gravity along the glass pulls with its
   volume (`K_G r³ cos(rake)`): beads of 1-2 mm hang, bigger ones slide (from 1.8 mm on vertical
   glass). Air drag pushes with `K_D r² U²`, U the air at that point of the glass (a share of
   speed + headwind, more on a raked nose, sheltered for small drops sitting in the boundary
   layer). Moving drops slide at a speed growing with the excess force over r (`K_V`: a 3 mm drop
   runs down raked glass at about 15 cm/s, a 5 mm one at 50; at 130 km/h the water runs up at
   half a metre a second), meander over the dirt, leave trail splats every 1.6 r (and at a stand
   now and then a real residue drop), merge with any drop they touch (volume kept, centre of
   mass), run off edges and onto frames, and at air speeds over 24 m/s small ones are torn off.
   **The water reaching the glass** is one number, `wetting() = rain^1.5 x catch()`, 1 for a
   downpour on level glass. `catch()` is the glass's share of the rain: its slope under the
   falling rain (`0.15 + 0.85 sin rake`) plus the rain the train drives into,
   `(speed + headwind) cos rake / fall speed` (the drops fall at 4 m/s in a drizzle, 8 in a
   downpour, so speed counts for more in light rain). New drops land at
   `900 rain^1.6 min(catch, 2.5)` per m² per second; every drop on the glass grows by
   `ACCRETE x wetting` (0.25 mm of radius a second at wetting 1: the rain landing on it and
   the film draining into it) until it runs; the film's mist, its running sheet and what a blade
   gathers follow the same number. **Wet tracks**: a 5 mm grid remembers for 5 s where water ran;
   a drop about to let go looks at the three cells ahead of it, is held half as hard on wet glass
   and turns towards the wetter side, so rivulets keep their channels. It runs 30 steps a second
   on a worker thread (`WorkerThreadPool`): 2.4 ms a step for 1,200 drops at rest, 4.4 ms with
   all of them running (a downpour at speed), nothing on the main thread but handing over the
   buffer. The drop count (700 / 1,800 / 2,600 by quality) is for a windscreen of
   up to 2.2 m²; a bigger one gets more in proportion, up to 2.4 times (the Vande Bharat's 5 m²:
   about 4,100 at High), so a downpour beads it as densely (7 Dec 2026: with 1,800 its glass
   looked nearly dry with the wipers off). The blades push the water: what a blade sweeps (drops, and the
   film's rain between them) rides ahead of the rubber as a bank of beads; a full bank runs out
   past the tip; where the stroke turns the bank is left on the glass and breaks into drops that
   run down; water pushed to the glass's edge stops at the seal and runs down along it. Drops are drawn 2.4 times their size (a 2 mm bead covers two or three
   pixels at a driver's distance, but the eye sees it as a soft blob) and merge when the drawn
   drops touch.
3. **Drawing the drops**: a MultiMesh of quads lying on the glass, one per drop (transform, glass
   position and velocity, radius, stretch). `glass_drop.gdshader` draws a lens: round when still,
   a tear (round head first) when running; samples the screen texture (the opaque scene) inverted
   through the cap's slope, about ±40 % of the screen height wide, so each drop shows the scene
   upside down; adds a dark rim, a glint, the headlight's spill and the lamps in its field (a
   band-pass of coarse mip levels, so a point lamp is not missed between pixels). Between
   simulation steps the vertex shader moves each drop on by its velocity and hides any a blade has
   swept since the step, so nothing lags the blade.
4. **The film**: two float (RGBA16F) SubViewports take turns (ping-pong), each running
   `windshield_state.gdshader` over the other's last state at ~220 texels a metre: R mist builds
   at a rate from the wetting and dries when the rain stops; B sheet is fed in streaks once the
   wetting passes 0.3 (heavy rain at a stand, moderate rain at speed) and advected along the flow
   (down at a stand, faster the more water there is; up and out at speed); G smear decays; A is a
   seed that changes at each wipe so the micro-droplets come back elsewhere. The wipers clear the
   exact sector each blade swept this frame (independent of frame rate) and leave a streaky smear
   with concentric lines. The water a blade gathers rides ahead of it as a lumpy ridge along its
   whole length (`wiper_load`, building over the first half radian of a stroke, as wet as the rain
   and the glass make it); where the stroke turns the ridge stays on the glass and runs down with
   the sheet (up and off with the air at speed); water pushed off the tip piles up along the outer
   edge of the sweep. Running drops add their
   trails as dots (`windshield_trail.gdshader`, a 2D MultiMesh).
5. **The overlay** (`windshield_film.gdshader`) draws the windscreen's own triangles again a few
   millimetres inside the glass, with the state: micro-droplets as two layers of cellular lenses
   (6 and 9 mm cells) revealed by the mist, the sheet as flowing anisotropic noise distortion and
   blur, the smear as blur. Lights: halos from band-passed mip levels (a fine level less a coarse
   one finds a lamp against its surroundings at night and by day, without blooming the sky) scaled
   by how wet the glass is, and streaks: taps along the radial direction from the nearest wiper
   pivot, in the smeared film. Unshaded, mixed over the scene, fog off (the screen already has it).
6. **Wipers** (`cab_wipers.gd`): what lies just outside the glass is grouped into connected
   parts; thin, long, slanting parts lying on the glass that touch (as segments, or a blade lying
   along its arm) make one wiper, pivot at its lowest end, the rubber (or the longest part) its
   blade. A blade set at an angle to its arm (the WAP-7's) trails its tip: the sector tests offset
   the angle by radius. The sweep is the range of angles over which the blade stays on the glass,
   at most 115 degrees, parked at the end nearer the horizontal unless the model has the arm
   resting at the other end (within 10 degrees). Two blades on one glass whose sweeps would meet
   (the Vande Bharat's: pivots either side of one wide glass, each reaching past its middle;
   parked flat at the bottom they lay across each other) are a tandem pair, as on the real train
   (the user's photo, 7 December 2026): parallel at every moment, resting leaning left (118
   degrees) and sweeping right (to 64), their tips allowed out to the edge of the curved glass.
   Without a common 40-degree sweep both would stop short of each other instead. The body surface holding the
   wiper is hidden for your cab only and drawn again without those triangles (as
   `stone_guards.gd` does for the guards); `release()` puts it back. The motion is a crank-like
   sine.
7. **TAA**: the drops and film are refraction surfaces that stay put on the screen while the
   scene moves behind them, and write no motion vectors; Godot's TAA would smear them with the
   scene's motion. Each draws a second, black subtractive pass (`*_mark.gdshader`) over its detail
   that lowers the colour buffer's alpha there; the rain's compositor pass
   (`game/weather_rain_taa.gd`) gives those pixels an off-screen motion so TAA takes the current
   frame. `--glass-taa=off` turns the marks off for comparison.
8. **Coach windows** are procedural (`coach_window_common.gdshaderinc`): bead cells, runners and
   streams along the direction the air and gravity give, over the coach's side glass from inside
   (`coach_window_rain.gd` side_windows), lens-refracting the screen. **Head out**: a CanvasLayer
   under the HUD with up to six soft lenses (`lens_drops.gd`).

### Why this way

- A CPU particle model gives real beads, merging and running drops that a stateless procedural
  shader cannot (merging, wiping and air push need state); a GPU compute version would be faster
  but cannot be tested headless and Godot's RenderingDevice compute adds render-thread plumbing;
  the worker thread keeps the main thread free at about 2 ms of one core's time.
- Drops drawn as their own small quads are crisp at any screen size, where a drop texture would
  need about a texel a millimetre (2,800 across) to draw a 2 mm drop as a lens.
- The screen texture (`hint_screen_texture` with mipmaps) is the Forward+ way to refract and blur
  what is behind; its coarse mips double as cheap blur and the lamps' energy for halos.

## Costs

Clear weather: nothing (the glass and its viewports are not created until rain falls or the
wipers run; the overlay exists only in the cab); the node's checks take about 0.02 ms a frame.

Measured 7 Dec 2026 (`--glass-gpu=64`, water on and off every 2 s, medians; 2560x1440, High,
TAA on, RTX 4090 Laptop, other games rendering at the same time): Vande Bharat cab at night at
79 km/h, stormy +0.30 ms GPU (6.65 against 6.35), light +0.24 ms; WAP-7 cab standing at Varkala
in a storm +0.23 ms. Main thread 0.10-0.15 ms for the whole node (budget 0.4 ms). The drop steps
run on a worker thread: 1.5-2.6 ms each for 900-1,300 drops, 30 a second. Lamp streaks are
worked out only near a lamp (a coarse band-pass at the pixel says whether anything bright is
within reach).

## Tools and flags

- `tools/glass_bench.gd`: a cab alone in front of a row of lamps with the water running, ~20 s
  windowed: `--model=wap7 --rain=0.75 --pour=0 (the roof's water while braking) --speed=0 --wipers=slow --night --warm=6 --frames=4
  --interval=0.25 --out=<path prefix> [--view=cab|front] [--fov=70] [--debug=1 film state | 2
  drops solid]`.
- `tools/wiper_survey.gd` (headless): every cab's windscreen and wipers as found; `--wipers-only`.
- `tools/glass_survey.gd` (headless): every glass surface of each cab.
- Game flags (after `--`, with the dev launcher): `--glass-rain=0.75` (rain while nothing else sets
  it), `--glass-wipers=slow`, `--glass-wind=x,z`, `--glass-shots=<prefix>:<count>:<interval>:<first
  after s>` (a frame series of the game's own picture once the journey runs), `--glass-gpu=40`
  (water on and off every 2 s, median GPU ms, draw calls and primitives of each),
  `--glass-taa=off`, `--glass-debug=state|drops|nofilm|nodrops|nowipers` (the film's state as
  colour, drops solid red, or one layer hidden).
  `--glass-water=old|both` (the water before 26 December; both: with `--glass-gpu`, one after the other in one run),
  `--glass-speed=120` (km/h for the glass only: a standing view with a fast train's water, for measuring).
- Tests: `tests/test_windshield.gd` (every driven family's lead cab, built as the game builds
  it, finds its windscreen and wipers; the WDM-3A/3D find none; sweeps stay on the glass; the
  model's wipers come off the body and go back; the pad's R3 + RB / LB steps the switch; beads hang and big drops run, air pushes drops up at speed,
  small drops hold longer, merging keeps water, rain rates, wiping clears the arc and leaves the
  water at the stroke's end, wiper periods/parking/intermittent, auto with hysteresis, step cost,
  the main cabs' windscreens found).

## Not yet / limits

- The Vande Bharat's tandem sweep follows a photo of the real train at rest (both arms leaning
  left); the exact angles are worked out from the model's glass, not from drawings.
- The Vande Bharat gets new wipers (`cab_wipers.gd LONG_BLADES`): the model's blades (0.57 m of
  rubber) swept a band through the middle of its 2.2 m glass. Plain steel arms and rubber blades
  of 65 % of the glass's height (rubber from 0.12 to 1.45 m), pivots at 45 % and 80 % of the
  pane, tandem, resting nearly flat to the left along the foot of the glass and sweeping 115
  degrees to the right: about 80 % of the glass and 88 % of its lower half, where the driver
  looks out (from the windscreen lab). The blades of 95 % before could not lie
  lower than 124 degrees without leaving the glass: they cleared the top (64 % in all) and left
  the driver's own view wet. The arms are straight and lifted clear; the blades lie on the
  curved glass in 24 stretches (`CabWipers.conform`).

- The WDM-3A/3D (and the WAG-9's) cab glass is not found as a windscreen (their driver looks out
  over the hood at the side): those cabs get no drops yet.
- The wiper sweep of a model's wipers is worked out from the glass; real IR sweep angles and park
  positions were not checked against drawings.
- Drops are in the glass frame of a plane fit: on the Vande Bharat's curved nose they sit up to a
  centimetre off the glass at its edges (placed by the depth grid, oriented by the plane).

## Drops that go one by one (11 December 2026)

The user, at 50 km/h in heavy rain: "the water drops all move in perfect unison upwards which
makes it feel like a sheet is being pulled up and down". Every drop felt the same air and held
with the same force, so each gust started all of them together and each lull stopped them
(test: 85% of the drops creeping at the same moment). Now, in `game/glass_drops.gd`:

- **Its own share of the air** (`STAND_*`): each drop stands in the stream differently, from
  its seed (0.7 to 1.55 of the mean, most of them low); drops of 3 mm and more take all of it.
- **Eddies** (`EDDY`): the air's push on each drop wanders by half, a few times a second, out
  of step with its neighbours'.
- **Stops and starts** (`SNAG_*`, `REST_*`): a drop the air is creeping along catches again
  about every centimetre, sits fast for 0.4 to 4 seconds (most briefly), and starts again with
  a new share. Drops running fast, and water running down by its own weight, are not caught.

Nothing changes at a stand (no air over the glass). In the same test 40-50% of the drops now
move at a peak gust's moment, each in its own time. Judged by numbers only: nobody has watched
it in the cab yet. Tests: `test_a_gust_does_not_move_every_drop_as_one_sheet`,
`test_small_drops_hold_longer_than_big_ones_in_the_wind` (now of twenty drops of each size).

## The windscreen lab (11 December 2026)

`tools/windscreen_lab.gd`: a windscreen on its own, at the user's asking ("No train. Just
windscreen, rain, speed, wind"). The glass, drops, film and wipers are the game's own
(`game/windshield_view.gd` on a cab model whose body is hidden), over a bare line that runs
under it at the train's speed. Keys change the rain, the speed, the wind on the nose and
across, the gusts and the wipers while it runs; a readout shows them and how many drops are
moving. Its header has the usage, and how to film it with Godot's `--write-movie`:

```
godot --path . --resolution 1280x720 --write-movie out.avi --fixed-fps 30 --script res://tools/windscreen_lab.gd -- --rain=1 --kmh=60 --headwind=6 --crosswind=3 --gust=0.8 --wipers=fast --seconds=32
```

Windowed; it takes the GPU, so not while the game is being played.

## Where the wiped water goes (11 December 2026)

The user: "the wiper is supposed to accumulate and deposit the water both ways, right now, the
wiper clears the screen, but what happens to the water?" It ran out past the blade's tip as
small beads: in 12 s of downpour the model spilled 1.7e-4 (radius-cubed units) there and left
only a couple of thousand small beads at the stroke ends.

Now each blade has a **bank** (`_bank`, up to `BANK_FULL` a metre of rubber, about 17 ml):
what its riding beads cannot hold piles there, the film's ridge ahead of the rubber grows
with it (1.2 to 4 cm, `windshield_state.gdshader`), and where the stroke turns the bank is
left as a line of heavy drops (`_leave_bank`: 2.6-4 mm of radius, more towards the blade's
lower end) just beyond the rubber's last place, at both ends of the sweep, to run down from
there. Only what a full bank cannot hold still runs out past the tip. In the lab at 60 km/h
in a downpour, 30 s: 1.8e-4 left at the stroke ends in 4,974 drops, 1.2e-4 past the tips.
Test: `test_a_blade_leaves_its_water_at_both_ends_of_the_stroke`. Seen only in lab frames,
where the left drops are hard to tell from the rain's own; the user judges the film.

## Holes in the screen copy (23 December 2026)

The film, the drops and the coach windows bend a copy of the picture (`hint_screen_texture`) that the
engine takes before the transparent pass. Leaves with soft edges (`alpha_to_coverage`: scanned leaves,
distant trees, verge growth) are drawn in that pass, but their depth is written before it, so where they
stand the copy holds neither ground nor sky: exactly black. Every broad-leaved tree was a black shape
through wet glass. `game/shaders/glass_holes.gdshaderinc` finds those pixels, and there the glass lets the
picture itself through (the leaves are in it by then), with its own shading and lights kept. The leaves are
seen there without the film's bending and blur. A new shader that reads the screen copy needs the same.
The headlight's milky veil lies on the glass, so it is made up in full there (24 December 2026): without it the
shrubs beside a lit track stood black in the night's veiled glass.

The copy's smaller sizes have a second fault (29 December 2026). Among those leaves they hold, on some frames, a patch of
numbers below nothing beside very large ones. Wet glass blooms with what it reads there, so a white blot flashed in the
side windows, in about one frame in twenty beside trees. `GLASS_CLEAN` in the same file takes such a sample for a hole.
Anything that reads the copy blurred needs it.

## Side windows on the move (28 December 2026)

The user asked how rain looks to a passenger: "in AC classes, water streaks and moves in the windows?" On the move the
side glass had a few thin lines and beads that stood for seconds.

`coach_window_rain.gd` now adds up how far the water has gone (`Flow`), and the shader reads only that distance. The
old one multiplied the clock by the speed, so the whole picture jumped whenever the speed changed. Three distances:
runners, streams, and hits of fresh rain. Each wraps at 1024, where every pattern repeats. The slant turns about the
middle of each window (`UV2`), so a change of speed does not swing the drops of a window far from the coach's middle.

- **At a stand**: no streams. Beads grow; big drops run down in steps and leave a trail.
- **On the move**: streams in lanes that wander, so that neighbours meet and part. Each has a thick nose, a thin wet
  line behind it and breaks. They tremble in the wind.
- **In heavy and stormy rain** (`pour`) there are more streams, longer and nearly half as thick again.
- **After the rain** the glass dries in four minutes at a stand and in one and a half on the move.

The rain lies on the outer pane alone (`outer_panes()`). The sealed windows of the AC coaches have two panes, both had the
drops, and every drop was seen twice, side by side. The windows in the doors have rain too, and it turns or slides with
the door. `game/window_panes.gd` finds all this in the models, and the build keeps it (`data/prepared/train_shapes.bin`): it used to
be read back from the graphics card at the moment the rain began. Half the windows of the Tejas, Humsafar, Garib Rath, vistadome
and the units had no rain, for their glass faces outwards on one side; they have it now. Drops now take the sky's light into their foot, so before dark trees they are lighter than
the trees; streams have a line of light along their upper edge.

Cost at 4K, 80 km/h, heavy rain, from a window seat of the LHB 3A: 0.61 ms, 0.11 more than the shader before it.

The drops on the outside of the body (`train_body_drop.gdshader`) are drawn from outside only. Seen from a seat through the
window they were white discs with a tail.

Not modelled: water that runs along the rubber at the window's lower edge.

## Window bars (28 December 2026)

The user: "does water drops fall from the window grills in sleeper class?" They do: rain gathers under each bar in a row of
drops, and they fall one by one. `game/window_bars_rain.gd` draws it in the coaches with open barred windows (sleeper,
general and 2S coaches, MEMU, DEMU, Amrit Bharat), for the windows within two and a half metres of your eye.

- **Drops** hang under every bar and under the raised pane's lower edge. They grow, neighbours run together, and one falls,
  is drawn out by its speed and splashes on the sill. A drop lasts about four seconds in heavy rain at a stand, two at
  speed. The wind pushes it along the bar towards the rear, braking pushes it forwards, and a falling drop is blown back.
- **Wet**: beads and a clear film on bars, rail and sill; now and then a small ring on the sill where a drop lands, gone in a tenth of a second.
- **After the rain** drops come ever more slowly and are gone when the glass is dry.

The bars, pane edges and sills are the model's own. `tools/find_window_bars.gd` finds them in the meshes and writes
`game/window_bars_data.gd`; run it again when a coach model changes (`tests/test_window_bars.gd` says so). The drops are not
simulated: a counter of drops' lives is added up on the CPU and the vertex shader works out the rest, so nothing jumps
when the speed changes. One batch for the drops, one for the film; nothing is there when it is dry.

Cost at 4K, 80 km/h, heavy rain, at a window of the LHB sleeper: 0.04 ms for the bars, 0.46 ms with the glass; nothing when dry.

Not modelled: water running down the bars' ends, rain blown in on seats and people, and the shutters being closed.
