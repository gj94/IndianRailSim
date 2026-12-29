# Stock weathering (10 December 2026)

The trains were showroom clean: flat spotless paint on every coach and locomotive. Real
Southern Railway stock in Kerala's monsoon is not, and the user's own video (frames in
`.local/scenery-agents/reference/`, shot from an ICF coach door) shows it: brake-dust brown
over the bogies and the lower body side, rain streaks down from the gutters and the window
line, faded chalky paint on old ICF rakes next to glossy LHB and Vande Bharat sets, soot on
the roofs, oily dark running gear.

This adds a **service wear layer in the stock's own body shaders**. No textures, no new
draw calls, no material per vehicle and no script work per frame.

## What it draws

| Part | Wear |
|---|---|
| Body paint | brake dust up the lower side, strongest over the bogies; mud and grime up the ends; streaks running down from the roof gutter and from the window line; a general road film; on old stock faded, chalky paint, patch-repainted rectangles, rust blisters at the door bottoms and step boards, betel stains run down under the windows (passenger cars only) |
| Lettering, numbers, stencils, decals | the same road film, lightly (a third), nothing that hides them: they stay legible |
| Bright metal (stainless, aluminium) | dulled, the same dust low down |
| Roof | soot and grime, darker on the crown, washed channels; a carbon streak along the middle of electric locomotives (behind the pantographs); exhaust soot over diesels |
| Bogies, underframe, couplers, buffers | brake-dust brown on every vehicle (Vande Bharat included), oily dark patches, the metal dulled |
| Passenger glass | dust, heavier low down and on old stock, with clear wiped patches; never from inside the car you ride in |

Never touched: lamps, lenses, marker and tail lights, lit windows at night (the wear changes
colour, roughness, specular and metallic only, never the emission), destination and coach
position boards (their own materials), burnished wheel treads, anything inside the shell
(saloons, cabs, the WAP-7's machine room).

**Rain:** the wear is drawn first and the existing wet layer (`train_wet.gdshaderinc`,
`fleet_surface.gdshader`) wets it as it wets the paint: wet grime goes darker and glossy.

**Distance:** fine marks (rust pits, stains, thin streaks) fade out once a pixel covers a few
centimetres, before they shimmer; the broad grime stays at any distance, so a far train
does not change colour as it comes closer.

## Ages

`game/stock_wear.gd` `age()`: how worn each family looks, times the user's strength.

| Family | Age |
|---|---|
| Vande Bharat | .12 |
| Tejas chair cars | .15 |
| Amrit Bharat coaches | .28 (its WAP-5 .45) |
| LHB coaches | .55; Humsafar, Garib Rath, Antyodaya, Double Decker, Vistadome .55; pantry .6. The Humsafar's printed side film counts as .29: from .3 on the shader paints fresher "repainted" rectangles, and nobody repaints a film |
| ICF coaches | .8 |
| MEMU, DEMU, EMU | .8 |
| WAP-7, WAP-4 | .72; WAP-5 .55 |
| Diesels (WDM-3, WDP-4) | .85 |
| WAG freight locomotives | 1.0 |
| Generator and luggage vans (EOG, SLRD) | 1.05 |

Each car varies by its own seed (train id and place in the train, `seed()`), so no two
coaches of a rake carry the same streaks and patches.

## Switches

- `TRAIN_GAME_NO_STOCK_WEAR=1`: off. The materials are made exactly as before (no wear
  parameters set, no seeds, the gj94 textured paint stays a standard material).
- `TRAIN_GAME_STOCK_WEAR=<0..1.5>`: strength, 1 by default. For judging "overdone".

Both are read when a type's materials are made (once a session).

## How it works

- `game/shaders/stock_wear.gdshaderinc`: `stock_wear_apply()`. Keyed by the vehicle's own
  frame: x across, y up from the rail top, z along, centred. Uniforms on the shared
  material: `stock_frame` (source coordinates to that frame), `stock_box` (half width, body
  top, half length, what it is), `stock_age`, `stock_part`. Per car: `instance uniform float
  stock_seed : instance_index(13)` (14 is `train_air`).
- `game/stock_wear.gd`: measures the frame from the model's own geometry (its bounds in
  model space: the lowest point is the rail, the longer level axis the length), names the
  part each material is from its authored name, sets the parameters, marks each car's
  meshes with its seed.
- Detailed stock (ICF, LHB, Vande Bharat, WAP-7: the generated graph shaders): every one
  closes with `AO = train_ambient_visibility(COLOR.rg)`, which `train_occlusion.gdshaderinc`
  routes to `train_wet_visibility()`; that now draws the wear first. The macro passes
  `METALLIC` and `onboard_glass` as well. `authored_vehicle_materials.gd` and
  `wap7_detail.gd` set the parameters (stations, which share that code, are skipped).
- The rest (`fleet_surface.gd`, `fleet_surface.gdshader`: gj94 locomotives and units, WAG,
  Amrit Bharat): the fleet finish calls the same function before its rain.
- The gj94 bodies' **textured** paint (`<model>_AB_PaintBlue` and the like:
  `StockWear.GJ94_PAINT`) were plain standard materials the fleet finish skipped. With the
  wear on, they become the door cut-out body shader (`door_cut_body.gdshader`, the shader
  the door code already turns them into) with the wear added.
- Glass and anything inside: the part is NONE, or the wet layer's own `train_wet_outside`
  is false; a body face only wears where it faces out of the vehicle (from the geometry: the
  baked sky visibility is low on the outside of some shells).

## Cost

Arithmetic only, no texture lookups: at most five 2D value noises (four hashes each) on
body paint, three on roofs, two on gear and glass, plus a 4x4 transform. Nothing when the
wear is off (a uniform branch). Draw calls and primitives unchanged (see the table below).

Measured with `tools/capture_stock_wear.gd` (1600x900, the same cameras, wear off then on,
`.local/night/stock/capture-before.log` and `capture-final.log`): **draw calls and primitives
identical in all 25 daylight views** (five trains x five cameras), for example:

| View | Draw calls off / on | Primitives off / on |
|---|---|---|
| ICF coach side (K1-like WAP-7 + ICF) | 904 / 904 | 3,004,842 / 3,004,842 |
| WAP-7 front with LHB rake | 1911 / 1911 | 8,449,946 / 8,449,946 |
| MEMU side | 1565 / 1565 | 2,810,689 / 2,810,689 |
| Vande Bharat bogie | 649 / 649 | 3,711,850 / 3,711,850 |
| WDP-4D front | 1822 / 1822 | 6,581,917 / 6,581,917 |

GPU time could not be compared tonight (four agents rendering at once): measure on a quiet PC
with `TRAIN_GAME_NO_STOCK_WEAR=1` against the default, alternating. Expected cost: the
extra arithmetic on the train's own pixels only (a coach filling the screen at a platform:
about 1.4 M pixels x ~90 ALU operations).

## Pictures

In `.local/night/stock/` (not committed). Fixed cameras, `tools/capture_stock_wear.gd`,
`<train>_<view>_<day|rain|night>_before.png` (wear off) against `..._final.png`:

1. `icf_bogie_day`: ICF bogie, solebar and springs go brake-dust brown.
2. `icf_roof_day`: an ICF roof from soft pale grey to sooty dark grey.
3. `lhb_loco_day`: WAP-7 front: buffers, coupler and frame dusted, streaks on the white.
4. `memu3_side_day`: MEMU (gj94 textured paint): grimy white, streaks, brown lower edge.
5. `lhb_wdp4d_loco_day`: WDP-4D nose and pilot: mud and rust on the beam, streaks.
6. `icf_side_rain`: wet ICF side: the grime goes dark and glossy with the paint.
7. `memu3_loco_night` / `lhb_side_night`: lamps, marker lights, MEMU board and lit
   windows exactly as before.

In the game (dev launcher, `dev_<place>_<off|on>.png`): `ers_lhb_day` (S002 LHB at
Ernakulam platform 1, 09:23), `ers_lhb_rain`, K1's ICF rake at its platform
(`dev_k1_day2_off.png` against `dev_k1_day_on.png`, the same camera: the clearest pair),
`memu_day` (L147), `vb_day` (V003, nearly clean as it should be), `ers_night`. The K1 rain
picture with the wear on was not taken: that start failed on another agent's half-written
`crossing_dressing.gd` at the time.

## Not done

- Locomotive windscreens: the WAP-7's laminated cab glass counts as inside
  (`train_material_finish.gd` keeps its "laminate" dry) and is left clean; wiped arcs there
  need the cab glass's own shader.
- Yard stock (`yard_stock.gd`, baked meshes) is not worn.
- The gj94 fleet's `AB_Steel`/`AB_Alu` metal (used inside and out) is left as it was.
- Window positions are not known to the shader: the streaks under the window line run
  under the piers between windows too.

## Tests

`tests/test_stock_wear.gd` (`--filter=stock_wear`): parts from material names, the frame
from a real model and a model lying along x, ages in order, the switch and the strength,
one shared material per type and a seed per car, the shader's limits (no texture lookups,
never the emission, wear before rain).

## What to playtest

- Stand on Ernakulam platform 1 at 09:23 (S002, LHB) and look along the rake; then an ICF
  train (K1) and a MEMU (L147): does the ICF look older than the LHB, the LHB older than a
  Vande Bharat?
- The same in heavy rain: the grime should go dark and glossy with the paint.
- At night: lit windows, head and tail lamps exactly as before.
- Read the coach lettering and numbers from the platform: still legible?
- `TRAIN_GAME_STOCK_WEAR=0.6` and `=1.4` to judge the strength; `TRAIN_GAME_NO_STOCK_WEAR=1` for the old look.
