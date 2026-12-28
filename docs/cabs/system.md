# Working cabs: the shared system

Contract for the work of 27 December 2026 (`docs/cabs-brief.md`, the user's words). One system for every class; a class is a
model with named moving parts and a small description. First the WAP7 and the Vande Bharat; then stop and show the user.

## How it fits together

| File | What | Who |
|---|---|---|
| `game/cab/works.gd` | the working desk of the cab the player is in: puts it in, takes it out, moves it | system |
| `game/cab/desk.gd` | one desk: its parts, lamps, glow and screens moved by the values | system |
| `game/cab/values.gd` | reads the train once a frame into named values. Only reads; nothing in `sim/` changes | system |
| `game/cab/screen.gd` | base of every screen: a `SubViewport` drawn again only when what it shows has changed | system |
| `game/cab/classes.gd` | which model key has which description: `wap7`, `vb_dtc` | system |
| `tools/cab_desk_split.py` | takes named parts out of a vehicle's joined cab mesh into a mesh of their own | system |
| `game/cab/wap7.gd`, `game/cab/wap7_screen.gd` | description and train screen of the WAP7 | wap7 |
| `game/cab/vande_bharat.gd`, `game/cab/vande_bharat_screen.gd` | the same for the Vande Bharat | vb |
| `assets/models/cabs/<class>_desk.glb`, `tools/blender/build_cab_desk_<class>.py` | the desk's working parts, built by script in background Blender | the class |
| `docs/cabs/<class>.md` | the research, put right from the manuals; what is built, guessed, still | the class |
| `tests/test_cab_works.gd`; `tests/test_cab_<class>.gd` | tests | system; the class |

`game/ported_train_view.gd` and the vehicles' `.glb` files are the system agent's to change. A class agent says which source objects it replaces
(`replaces` below) and gets the split files back.

## Two desks, one shown

- **At rest:** everything the working desk replaces is taken out of `Visual_CAB_*INTERIOR` into its own node beside it, `Visual_CAB_A_DESK_REST`
  (`_B_`; for the Vande Bharat `Visual_CAB_DESK_REST`). Every other train, and this one seen from outside, shows that, and looks and costs as before.
- **Working:** in the cab the player sits or walks in, the rest node is hidden and the working desk stands in its place. There is one working desk
  at most in the whole game. Leaving the cab takes it out.
- **A joined cab** (the gj94 locomotives and units): `room` gives a box round the front cab, or part of it, in the vehicle's frame; the rear cab's is the
  same box turned. Every connected piece whose middle lies in the box is taken, whole, so it may be the whole room. `--list` names what is taken and
  what only reaches in and stays (a floor that runs through the whole locomotive). Walls that belong to the body mesh are not touched.
- The split changes index lists only: vertices, occlusion and wear stay byte for byte, and all triangles together are the same as before.

## The working model

- Metres, in the vehicle's own frame as Godot sees it: front cab, driver looking to -Z, x to the right, y up, rail top 0. For a rear cab the system turns
  the whole desk 180 degrees about y. Build only the front one.
- Static parts joined into few meshes, few materials. Every moving part is a node of its own whose origin is its pivot, zero rotation = its place at rest.
- Names: `Needle_*`, `Handle_*`, `Switch_*`, `Button_*`, `Lamp_*`, `Screen_*` (a flat quad, uv 0..1, its size in the description).
- No light sources in the model. Backface culling on. Lettering is mesh or one shared texture, sharp from the driver's eye.
- Reuse the look of the present cab: take geometry and colours from the author's own scripts (`.local/wap7-v02-source`, `.local/vb-v02-source`), change what the research says is wrong.

## The description

```gdscript
const DESK := {
	model = "res://assets/models/cabs/wap7_desk.glb",
	replaces = ["CABV02_1_Panel_A*", ...],       # source objects taken out at rest (names or patterns)
	parts = [
		{node = "Needle_speed", value = "speed_kmh", axis = Vector3(0,0,1), map = [[0,120.0],[180,-120.0]], time = .15},
		{node = "Handle_throttle", value = "power_order", axis = Vector3(1,0,0), map = [[0,0.0],[1,-38.0]], time = .12},
		{node = "Button_horn", value = "horn", slide = Vector3(0,-.004,0), time = .05},
	],
	lamps = [{node = "Lamp_emergency", value = "emergency", colour = Color("ff2a1c")}],
	screens = [{node = "Screen_ddu", script = "res://game/cab/wap7_screen.gd", pixels = Vector2i(1024,768), every = .2}],
	still = {"Needle_bp" = "brake pipe pressure is not simulated"},   # everything that stands still, and why
}
```

`map` is a list of [value, degrees], straight between the points, held at the ends. `slide` is metres at value 1. `time` is how long a part takes to follow
(smoothed; it never swings past). A part is written only when it has moved. A lamp swaps between two materials, only when it changes.

More entries, all optional:

| Entry | Does |
|---|---|
| `glow = [{material = "wap7desk_dial_glow", value = "night", energy = 1.2}]` | the emission of a material of the model, by its name, times the value; written when it has changed by .02 |
| `wear = true` | the grime of the present WAP7 cab over what stands still; not over anything named `Needle_` ... `Screen_`, nor a mesh with a material whose name has *face*, *glass* or *glow* |
| lamp: `energy = 1.6`, `at = .5`, `only = true` | how bright; lit from this value on; `only`: lit at exactly this value |
| part: `map` and `slide` together, several parts on one value | allowed; a part turns about its **own** axis, so it may lie in a tilted panel |
| screen: `bright = 1.0`, `dim = .35` | its light by day and at night |
| `eye = Vector3(-.66, 3.30, -7.72)` | the driver's eye in the front cab (turned for the rear one), in place of the vehicle's own mark. The player's seat adjustment comes on top; the driver seen from outside sits there too |
| `desk_lamp = {at = Vector3(-.50, 2.98, -8.40), range = 1.3, energy = .25}` | where the lamp over the instruments hangs in the front cab (turned for the rear), how far it reaches and how bright it is at night |
| `cab_light = {at = Vector3(0, 3.74, -7.45), range = 3.2, energy = .85}` | the same for the cab lamp (key I), where the usual place under the ceiling is wrong; in a unit the saloon's first lamp hangs there while the player is in the cab |
| `notches = {steps = 32, time = .4}` | a tap changer or notched throttle: makes the values `notch`, `notch_way` and `notch_handle`; one whole step each `time` seconds (0: at once) |
| `room = {mesh = "Visual_CAB_MACHINERY_INTERIOR", from = Vector3(...), to = Vector3(...)}` | in place of `replaces`, for a vehicle whose cab is one joined mesh: what is taken out at rest, by place (below) |
| `under_lamp = true` | the headlamps are over the windscreen: the desk is on the cabs' light layer alone, which no headlight lights (else the beam's soft edge falls through the roof onto it) |
| `blinds = {mesh = "Visual_BODY_PIVOT", material = "...", beyond = 1.565}` | faces of the body turned inwards outside the side windows: a node of their own, away with the resting desk (the Amrit Bharat's WAP5) |
| `model` may be a script with `static func build() -> Node3D` | a desk made in code: `tests/cab_stand_in.gd` |

A screen (`game/cab/screen.gd`) gives two functions: `shown(v) -> Array`, what is to be seen, rounded as it is shown, and `paint(on: Control, now: Array)`,
which draws it. `v` is `values.gd`, its values as properties (`v.speed_kmh`, `v.service`). It is painted only when `shown` differs. An example:
`tests/cab_stand_in_screen.gd`. No small copies of the picture are needed: the shader takes the mean of what a pixel covers.

The system does to every mesh of a desk: layer 2 as well (the cab's lamps light only that), no shadow (the resting desk's stays), materials as imported.
Occlusion can go into the vertex colours. `Desk.problems()` names what is wrong in a description; `tests/test_cab_works.gd` asks every class.
`TRAIN_GAME_CAB_STATS=1` prints the script's time, `TRAIN_GAME_NO_CAB_WORKS=1` leaves every desk at rest.

**Which cab:** the one the train is driven from, in the driver's or any other seat of it and with the head out of its window; walking, the one you walk in. In a cab
the train is not driven from the handles, the reverser and the switches are at rest; what is measured (speed, brake) still shows.

## The values

| Name | Is | From |
|---|---|---|
| `speed_kmh` | speed | `train.speed` |
| `order` | the handle, -1..1 | `train.controller` |
| `handle` | the same, and -2 while the emergency brake is on: for a handle with a notch of its own for it | |
| `power_order`, `brake_order` | its two halves, 0..1; the brake 1 in an emergency | |
| `brake_handle` | 0 released, 1 full service, 2 the emergency brake: for a brake with a place of its own for it | |
| `notch`, `notch_way` | the notch it stands at; 1 while it runs up, -1 down, 0 when it has arrived. Any order for power is at least notch 1; none in an emergency | `power_order` and the description's `notches` |
| `notch_handle` | for a wheel that is not left at the notch: 0 off, 1 running down, 2 held, 3 running up | the same |
| `power` | power really given, 0..1 | `cab_brake.gd power()` |
| `pull` | pull now over the greatest at a stand, 0..1 | power and the train's own pull at this speed |
| `pull_kn`, `pull_full_kn`, `pull_max_kn` | that force now, with full power at this speed, and the greatest at a stand, kilonewtons | mass and pull of the train |
| `brake` | brake really on, 0..1 | `cab_brake.gd effort()` |
| `emergency`, `horn`, `cab_lamp`, `warn` | 0 or 1 | the train, the player's horn or the train's, the view, the cab's protection |
| `reverser` | 1 forward, 0 middle, -1 back | the cab in use; back only while it sets back |
| `headlight`, `wipers` | 0..2 (off, dim, full); 0..3 (off, now and then, slow, fast) | the view; the weather |
| `door_left`, `door_right`, `doors_closed` | 0 or 1, the driver's left and right | as far as the game knows them |
| `panto` | pantographs up | the view |
| `cab` | 1 or 2: the vehicle's own cab this is, front or rear | the view |
| `clock`, `service`, `cars`, `night` | seconds of the day, train number, cars, darkness 0..1 | |

A value the game does not have is not in this list and is **never made up**: needles of pressure, voltage and current rest at their zero stop, the screens show
`--`. Each is in `still`. (Asked of the user when it is shown: at zero, or painted at a normal running value.)

## What must hold

- **Cost:** a train the player is not in has no moving cab part, no screen, no light, no script of this. In the cab: under 0.15 ms of script a frame; a screen
  drawn again at most five times a second and only on a change; nothing allocated each frame.
- **No hitch** on entering, changing ends, changing trains: the desks of the train you start with are made behind the loading screen (as `game/chaos_view.gd _warm_up()` and
  `game/fade_programs.gd`), another train's when you take it, by a loader thread, shown when ready; a train far away has a loading screen of its own then. Nothing read back from the graphics card in play (`docs/smooth-steps.md`).
- No new shadow-casting lamp. Dials and screens glow at night by their material; the game's instrument lamps stay.
- The keyboard, the controller, the mouse and the automatic driver all show, since only the train is read.
- Left alone: seat adjustment, the assistant's seat and other views, wipers and rain on the glass, cab lamps (I), instrument lamps, doors, walking, coupling and
  run-round views; `sim/`, the timetable, the dispatcher, saves, the replay check.

## The floor of a new room

The walking grids (`data/interiors/walkways.json`, `walkways_open.json`) were baked from the whole vehicles, so a cab with a `room` of its own needs its rows baked
again: `tools/blender/bake_cab_floor.py -- <key> <desk.glb> <z from> <z to> <floor height> [--one]`, in one place for all classes (each file is one line and cannot be
merged). It reads the models the game draws; for the old WAP5 it gives the old grid again without one cell of difference. Done for every class with a `room`.
`test_the_floor_of_a_new_room_leads_out_and_in` asks for it. In the MEMU one can stand beside the seat and between the seats now; before, its cab had five free cells.

**A vehicle `data/interiors` has no grid for** (WAG-9, WAG-12B): `--own --doors=x,z` writes both grids and the side doors to `assets/models/cabs/floors.json`, which
`game/cab/floors.gd` adds to the statics of the walk, the gangways and the platform doors when the first train is built. An entry with `over` takes the place
of a grid that data/interiors has (the Amrit Bharat's WAP5, `bake_cab_floor.py --over`).

**A vehicle with two unlike cabs:** `front_only = true` in the description says that only its front cab has the desk (the Amrit Bharat's WAP5).

**A room by measures:** `tools/blender/cab_room.py` builds front wall, side walls, coves, ceiling, back wall and desk top from a table of a body's openings; used by the WAG-9 and the WAG-12B.

## Measured (27 December 2026, from source, 1600x900, both desks real)

Each journey twice, with the desks and with `TRAIN_GAME_NO_CAB_WORKS=1`, one at a time, no other window: sit, look from outside, sit, head out, sit, drive, change ends.
Milliseconds a frame, with / without:

| | V011 from its start, 100 s driven (Vande Bharat) | M124 at Shoranur, 20:00 (WAP7) |
|---|---|---|
| median in the cab / outside / head out | 7 / 7, 7 / 7, 7 / 7 | 18 / 17, 14 / 13, 18 / 17 |
| worst on sitting again / head out | 15 / 15, 16 / 17 | 49 / 36, 31 / 30 |
| driving: median, worst | 7 / 7, 23 / 24 | 17 / 17, 28 / 30 |
| frames over 25 ms while driving | 0 of 13,901 / 0 of 13,351 | |
| worst on changing ends | 358 / 761 | 963 / 918 |
| programs compiled while drawing (`draw`) | 0 / 0 | 0 / 0 |

Changing ends stands still for a third of a second to a second with and without the desks: it was so before. Changing to the WAP7 of M049 from V014 at 10:00
(another place on the map) took 827 with and 782 without. A first V011 with the desks, run while other programs had the processor, had 60 frames over 25 ms;
on the quiet machine there were none, so that was not the desk.

- The graphics card, standing still in one view, desk in and out in turn (median, twice each): Vande Bharat at dawn 4.5 ms with the working desk, 4.9 with the resting one;
  WAP7 at Shoranur at 20:00 6.4 and 6.1 to 6.6. The working desk costs nothing there: it casts no shadow, and it stands in place of the other.
- Script: 0.03 to 0.08 ms a frame, worst 0.5 ms after the loading screen. From outside 0.03 ms: it only asks where the player is.
- Making a desk: a loader thread reads the model; then 5 to 80 ms in one frame, behind the loading screen.
- The resting desks: the WAP7's cab is 41 surfaces instead of 31 and the Vande Bharat's 36 instead of 25, only within 100 m of a train; about 60 % more vertices are kept in
  memory for each cab, once for all trains. Every triangle and vertex is the same (`tools/cab_desk_split.py -- --check wap7 vb_dtc`). At rest the Vande Bharat's
  picture is the same to 1 of 255; the WAP7's too, but for the clear panes over its dials, which lie in another drawing order (up to 53 of 255 on the
  pane, a slightly different tint). `tools/look_cab_desk.gd` takes and compares the pictures.

### The other classes, memory and the start (all eleven vehicles joined)

One drive each with and without, 15 s driven (1600x900, from source). Milliseconds a frame, median / worst; `draw` was 0 everywhere, no error of the engine:

| Class, service | sitting: with, without | sitting down again | driving | graphics memory, MB |
|---|---|---|---|---|
| WAP7, M124 20:00 | 16/27, 17/31 | 18/39, 17/39 | 16/30, 16/27 | |
| Vande Bharat, V011 | 11/22, 11/21 | 11/22, 11/19 | 11/19, 10/21 | |
| WAP4, S019 09:00 | 14/25, 13/23 | 14/21, 14/22 | 13/22, 13/26 | |
| WAP5, S005 09:00 | 13/22, 12/23 | 12/18, 12/18 | 13/19, 12/21 | |
| WDM3A, L007 10:05 | 12/24, 12/27 | 11/27, 12/24 | 12/19, 11/19 | |
| MEMU, L112 08:10 | 15/27, 15/34 | 18/32, 17/31 | 22/36, 22/35 | 11,361, 11,216 |
| DEMU, L096 | 7/18, 7/19 | 7/18, 7/15 | 7/16, 7/22 | 10,018, 9,812 |
| WDP4, S059 | 13/27, 13/24 | 16/27, 16/28 | 13/24, 13/25 | 11,792, 11,733 |
| WDP4D, S052 | 7/18, 7/16 | 7/22, 7/19 | 7/13, 7/21 | 9,633, 9,540 |
| WAP5, S013 21:00 | 30/43, 29/40 | 30/56, 30/61 | 28/46, 28/44 | 11,066, 10,836 |
| WAP4, S014 21:00 | 17/26, - | 17/23, - | 20/38, - | 9,683, - |
| M124 20:00 at 3840x2160 | 17/28, 17/32 | 18/40, 18/40 | 16/27, 16/29 | 12,247, 12,096 |

The first five were taken with all desks made at the start. That cost 250 MB of textures and meshes, and up to 550 MB more because seven models were read at once: each loader
thread keeps the buffer it sent its largest picture through. Now one model is read at a time, and only for the train you drive: 60 to 210 MB in all.
(WDM3D, S061 08:20: 13/23, 16/28, 13/28 with; not measured without.)

- **From Start to a playable V011** (Godot's release engine on this source, nothing else running, a later start): 12.4, 12.9, 12.2 s with, 12.2, 12.3, 12.4 without.
  With all eleven desks made at the start it was 12.6 to 16.6 against 12.1 to 14.8, and with nothing kept from before six of them were still being made in play.
- **Taking another train:** its desk is read and made then, once. A train far away brings its own loading screen. The MEMU 170 m away from M124 at Shoranur: worst frame 143 ms with the desk, 120
  without, no program compiled while drawing.

## Settled for the first two

- **WAP7:** the usual cab with a light grey desk, today's colour display (ARC manual, page 8: that layout), speedometer 0-180 on the pillar, no Kavach screen. The
  throttle stays at 0 while the air brake is on. A9 shows the order, emergency included; the red stop button does not move. LSDJ, LSVW and the buzzer stay dark.
  On the display: BC says APPLIED or RELEASED and the AUTO and EMERGENCY signs turn red from the real brake; the pull in kN only if it follows from the train's own mass and pull.
- **Vande Bharat:** the 2022/23 set with the Medha desk. The train screen shows Drive/Brake (driver's manual, figure 5.4): there the bars are motors and air
  brake together, which is what the game knows. Four bars for 8 cars, eight for 16. Main handle far-near with the angles of the master controller drawing. Out: the
  second brake lever and the telephone. In: the plate of driving switches (desk manual, figure 16).

## Decided on 27 December 2026
The user left two open questions to us ("you go by your decisions"):
- **Needles the game has no value for rest at zero**, in every cab; displays show `--`. Nothing is painted at a running value, so whatever moves in a cab is true.
- **The WDP4 family's small slanted window before the windscreen stays out**: the models have no opening for it, and it would mean cutting all three bodies.

Manuals read after the first versions, as reference only (no licence is stated, nothing of them is in the game): IRFCA's WAP5/WAG9 brake notes (nothing on how the
handles move), IRIMEE's guides to the WDP4/WDG4 family and to the 1600 HP DEMU, and the electric training centre Ghaziabad's three-phase EMU book.
Not to be had: the WAP4 driving algorithm on indiarailinfo.com (the site refuses) and South Central Railway's ALCO material (the server does not answer).
