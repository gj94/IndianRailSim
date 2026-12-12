# Rain on the glass: windscreens, wipers, coach windows, head out

Presentation only (7-8 December 2026, the overnight monsoon work). Nothing here is read by the
simulation; the weather never changes speed, adhesion or braking. The rain rate, wind and gusts
come from `game/weather_state.gd` (written by the rain/sky code); this code writes the two wiper
fields there (`wiper_mode`, `wiper_phase`) for the wiper sound.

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
- **Coach windows** (sitting or walking in a coach), and the cab's own side windows: beads at a
  stand, the odd big drop running straight down; on the move diagonal rivulets driven back along
  the glass, flatter the faster you go, each drop's head followed by the wet line it cut and a
  trail of droplets.
- **Head out** in heavy rain: now and then a drop on the "lens", soft and out of focus, which
  slides a little and clears in a few seconds. Facing the way you travel catches more.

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
8. **Coach windows** are procedural (`coach_window_common.gdshaderinc`): bead cells and lanes of
   runners along the direction the air and gravity give, over the coach's side glass from inside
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
  windowed: `--model=wap7 --rain=0.75 --speed=0 --wipers=slow --night --warm=6 --frames=4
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
