# Brake sparks and pantograph arcs

Overnight pass, 7 December 2026 (agent "night"). The user asked for the trains' presentation to
be improved without touching the timetable. Two night details:

- **Brake sparks**: hard braking throws showers of short orange streaks from the wheel treads
  of stock with cast-iron brake blocks.
- **Pantograph arcs**: brief blue-white arcs and flashes at a raised pantograph where the
  contact wire is disturbed: over points and wire overlaps, and now and then at speed.

Both are presentation only: they read each train's speed, brake handle, drawn pose and raised
pantographs, and write nothing the simulation reads (`tests/test_night_effects.gd` checks a
train's simulated state is unchanged after a run of full-strength effects on it).

Files: `game/train_effects.gd` (the node main.gd adds; picks the trains near the camera),
`game/brake_sparks.gd` + `game/shaders/brake_spark.gdshader`, `game/pantograph_arcs.gd` +
`game/shaders/pantograph_arc.gdshader`; `game/ported_train_view.gd` reports where each raised
pantograph meets the wire (`panto_contacts`, `panto_revision`). Finder:
`tools/find_night_effects.gd`.

## Which stock sparks

Sparks come from cast-iron brake blocks bearing on the wheel tread (`BrakeSparks.tread_braked`):

| Sparks | No sparks |
|---|---|
| ICF coaches (`icf_*`: clasp brakes, a block each side of every wheel) | LHB coaches and their kin (disc brakes): Tejas, Humsafar, Garib Rath, Antyodaya, double-deckers, EOG and pantry cars, Vistadome, Amrit Bharat |
| WAP-4, WDM-3A, WDM-3D, WDP-4/4B/4D when the train brake is on (fewer: composition blocks on most engines now) | Vande Bharat, MEMU, EMU, DEMU (disc brakes, regenerative braking) |
| | WAP-7, WAP-5, WAG-9, WAG-12 (three-phase, brake regeneratively) |

DEMU is left out with the units, though it has no regenerative brake: say if you want it in.

### How hard

`BrakeSparks.intensity(brake, speed)`: the brake handle (or the emergency brake) and the speed.
The AI brings a train into a station at about 0.45 of the handle (0.38 m/s²) and seldom goes
past 0.7: measured with `tools/find_night_effects.gd --step=8` from 19:00 (seconds spent in each
tenth of the handle while slowing, all families). So the scale is set for that: an ordinary stop
gives a light shower (0.35), 0.6 a heavy one (0.8), the emergency brake the most (1.0). Sparks
thin out below about 15 km/h and are gone at a walking pace.

### What a spark does

Sparks come in bursts of eight from one block of one wheel (a block ahead of the wheel or
behind it, either side of the coach). Each tread-braked car within 240 m of the camera and
not well behind it throws up to 12 bursts a second a wheel at full braking within 35 m of
the camera, fewer further off (35 / distance of that: a far wheel is a few pixels and its
shower a flicker). Each car has its own bias (block wear and adjustment), so some coaches
spark more than others.

A burst leaves the block with the wheel's speed plus the tread's own speed past the block
(down ahead of the wheel, up behind it) and a little outwards; each spark sprays about that
by a quarter of the train's speed, and is slowed by the air with a time constant of about
0.05-0.13 s (a small hot particle stops within a couple of metres). A spark that reaches the
rail head or ballast glances off it with a third of its speed, kicked aside, and goes out
within a tenth of a second. In the train's frame (leaning out, the chase camera) the sparks
stream back and down from the wheel; seen from the lineside they flash down onto the rail and
die where they land. Drawn as a streak from where it was 35 ms ago to where it is (as the eye
and a camera see a spark), orange-yellow cooling to a dull red, 0.12-0.31 s. HDR brightness
8 at night (bloom threshold 2.6), a third of that by day.

**Temporal anti-aliasing.** The first in-game pictures (7 Dec, 01:00) showed no sparks at all,
though thousands were thrown and a still test spark showed. TAA (on by default) averages each
pixel with the frames before: a thin streak that is somewhere new every frame comes out a
tenth as bright, and a sparse shower vanished. Fixed by throwing far more sparks near the
camera (bursts of eight, written as one instance) and making the brightness up when TAA or
FSR 2 is on (`taa_gain`, by how much a streak had to be widened to stay a pixel and a half:
up to 3x; `tools/check_night_effects_render.gd --taa`).

## Where pantographs arc

`PantographArcs` indexes, on a worker thread when the journey starts, the places where the
contact wire is disturbed, and each frame checks each raised pantograph near the camera
against them:

- **Over points**: `game/geographic_ohe_layout.gd` hangs the wires of the two roads of a
  switch so that they meet over the switch node ("All diverging/converging wires meet exactly
  over the shared rail node"): the pantograph runs from one wire onto the other there. Every
  switch in `world.graph.switches` (991 on the shipped map).
- **Overlaps**: about every 1.5 km a tension length ends in a three-span overlap; mid-way
  along its middle span the outgoing wire rises to its anchor and the incoming one comes down
  to contact height, and the pantograph hands over between them (482 places on the map).
- **At speed, anywhere**: a hard spot, a kink, a wet wire. Once every 900 m on average at
  speed, dry and coasting; four times as often in monsoon rain; more when the locomotive draws
  or returns current.

The overhead layout has **no section insulators or neutral sections** (the lineside has no
neutral-section boards either), so nothing arcs at those: if they are added to the layout,
they go into the same index.

Chance of an arc as a pantograph passes a place (`PantographArcs.chance`): 0.35 at a crawl,
0.85 at 72 km/h, times 0.6-1.0 for the current drawn (coasting still draws the train's hotel
load), more on a wet wire, at most 0.95; overlaps about half that. Over Ernakulam's throat at
yard speed about one switch in three arcs.

### What an arc looks like

A blue-white flash at the collector head (white-hot core, violet-blue air glow) and the arc
itself, a jagged thread that draws out along the wire from where it struck as the pantograph
runs on, until it is too long to hold: 0.04-0.3 s (shorter at speed). It gutters and
re-strikes every few milliseconds, and a third of the time strikes again a few hundredths of
a second later. A few hot drops fall from the strip, thrown back and down. At night the
brightest arc within 450 m also lights its surroundings for its life: one OmniLight3D, no
shadow, range 22 m (the locomotive roof and side, the masts, the cess flash blue). Seen from
far off the flash keeps at least 16 px at night and dims instead of shrinking away. By day it
is a dimmer flash (60 %), without the lamp.

The highest pantograph contact is worked out from the model's own head pivot in car space
(`ported_train_view._contact_point`), at contact-wire height (5.6 m over the rail head).

### For sound

`PantographArcs.arc_struck(position, strength, burn, kind, train)` and `arc_events` (the last
16: position on the map, strength 0..1, burn seconds, kind `points` / `overlap` / `running`,
train id, msec). The node is `TrainEffects/PantographArcs` under the journey scene.

## Cost

Two MultiMeshes at the world origin (sparks: 640 bursts of eight; arcs: 48 instances), one
draw call each and only while something burns (hidden otherwise), no shadow, no depth
prepass, additive and unshaded. Each burst is written once, when thrown (two RenderingServer
calls into a ring); the shaders work out the whole flight from its launch. Nothing is made or
freed while it runs. At most one extra light (no shadow), at night only, while an arc burns.

Measured 7 Dec 2026 on this PC:
- **Main thread** (in play, `--effects-log`, `--effects-ab`): a 23-coach ICF rake braking hard
  in view 85-100 us a frame; worst case (`--effects-stress`: every coach at full braking and an
  arc every 40 m) 116-162 us; no train braking 10-25 us (the arcs' check of electric trains
  near the camera).
- **GPU** (`tools/check_night_effects_render.gd --gpu`, 2560x1440, TAA + 2x MSAA + FXAA): the
  worst case, 5,120 sparks alive within 20 m and an arc with its lamp every frame, +0.12 ms
  (0.856 against 0.734 ms median) and +2 draw calls. In play (other windows on the same GPU) the
  difference was lost in the noise.

## Where to look (the installed day)

- M022 (WAP-7 + ICF) brakes hard into Ernakulam Junction at D2 03:50 (handle .67 at 90 km/h):
  `-Service M022 -Time D2-03:50 -View outside:close`; its WAP-7 arcs over the south throat's
  points at 03:49:40 and :42 (`-Time D2-03:49:20 -View tied`); `-Time D2-03:50 -View
  track:ERS_P1:700` stands on platform 1 as it comes in.
- L056 (ICF) makes an ordinary stop at Kappil from 21:15:38; M099 (LHB) brakes into
  Changanassery at 19:45 with no sparks (`-Time 19:45 -View track:CGY_P1:350`); L224 (ICF) by day
  at Irinjalakuda, 11:25 (points arc 11:25:08).

The chase camera (`outside:close`) stood inside an LHB coach of M099 at 19:45 and in a lineside
structure with L224 at 11:25 (camera rig, not these effects).

## Settings

Graphics → Trains & passengers → **Brake sparks & pantograph arcs**: Off, Low (half the
sparks and hot drops, no arc lamp) or Full (default). The Performance preset picks Low.
Above ×8 fast-forward nothing is thrown (each spark would last a frame); paused, everything
in the air stands still.

## Looking at it

The development launcher (docs/dev-launcher.md) with the effects' own flags after `--`:

| Flag | |
|---|---|
| `--effects-log` | a `NIGHTFX` line for every arc, and each second the trains whose brakes spark |
| `--effects-capture=<dir>` | the game's own pictures when an arc strikes in view, or sparks fly in view (short frame sequences), at most `--effects-capture-max=<n>` (80) |
| `--effects-ab=<s>` | the effects on and off in turn every `s` seconds, printing GPU and CPU render ms, draw calls and this node's main-thread time for each |
| `--effects-stress` | sparks from every tread-braked car near the camera and an arc every 40 m (worst case, for `--effects-ab`) |
| `--effects-probe` | a still spark 6 m in front of the camera every second (does the batch draw here?) |

`--fixed-fps 60` before `--` keeps a captured sequence one sixtieth of a second a frame however
long a picture takes to save.

`tools/check_night_effects_render.gd` draws one coach's sparks and an arc in an empty dark
scene (`--taa`, `--day`); `tools/night_effects_frames.gd` counts spark- and arc-coloured
pixels in captured pictures, crops (`--crop`, `--region`) and lays sequences out on one page
(`--sheet`).

`tools/find_night_effects.gd` lists, from the day's five-minute states, ICF trains about to
brake into a call (SPARK), LHB/VB ones (NONE) and electric trains near a station (ARC, by
default Ernakulam Junction).
