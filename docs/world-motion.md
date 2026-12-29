# World motion: the still things move (agent `motion`, 13 December 2026)

What a traveller sees from a Kerala train window is never still: fronds bob, washing lifts on
its line, smoke stands over the kitchens, the grass beside the track is thrown back as the
coaches pass. All of it runs on the GPU: vertex shaders, a few small shaders of their own,
one particle system. The main thread sets a handful of uniforms a frame while a train near
the camera moves, and nothing when it stands.

- Off switch: `TRAIN_GAME_NO_WORLD_MOTION=1` (read once, `game/world_motion.gd`). Nothing opts
  in, nothing is placed, no node is added, and the picture is the one before this work.
- Every piece is scaled by a material uniform `world_motion` that is 0 by default
  (`game/shaders/world_motion.gdshaderinc`). A material moves only after
  `WorldMotion.opt_in(material)`.
- The wind is the game's own: the shader global `weather_wind` (x, z m/s, gust, phase;
  `docs/weather.md`, "Wind in the vegetation"). In a lull things are nearly still, in a storm
  they thrash. With no weather running (look tools) a light breeze on `TIME`.

## For other agents: cloth, flags, anything that should flutter

```gdscript
const WorldMotion := preload("res://game/world_motion.gd")
# One material for any number of pieces. flag=false: hangs from a line and swings (washing, a
# sari on a wall, a banner). flag=true: flies from its held edge with waves running along it
# (a flag on a pole, a guard's green flag, bunting pennants). length: metres from the held
# edge to the free edge.
var mat: ShaderMaterial = WorldMotion.cloth(true, 0.45, Color.WHITE)
# A flag on a pole that streams downwind from its hoist whichever way its mesh points, and
# hangs limp in a lull: pin = a point on the hoist, free_dir = hoist to fly, mesh space.
var flag: ShaderMaterial = WorldMotion.flag(0.9, Vector3(-0.45, 0, 0), Vector3.RIGHT, Color(.85, .1, .1))
```

Make it on the main thread before the builders start, like any other material
(`docs/thread-audit.md`). The shader is `game/shaders/world_motion_cloth.gdshader`. The mesh
says where the cloth is held, one of two ways:

1. **UV2** (the default, `use_uv2 = true`): `UV2.x` = 0 at the held edge (the line, the
   hoist) rising to 1 at the free edge; `UV2.y` = a number 0..1 for each piece, so neighbours
   move apart. Give the cloth a few rows of vertices between the held and the free edge (a
   quad with only four corners can only tilt).
2. **A pin** (`use_uv2 = false`): set `pin` (a point on the held edge, model space) and
   `free_dir` (unit vector from the held edge towards the free edge); the shader takes
   `free = dot(VERTEX - pin, free_dir) / cloth_length`. Good for one flag as a MultiMesh
   instance: pin at the pole, `free_dir` along the flag.

Colour is `COLOR.rgb` (vertex colour) x `albedo` x `albedo_texture` (white by default), lit
on both sides, with some light through the cloth. In a MultiMesh set `instanced = true`:
`INSTANCE_CUSTOM.r` is added to the seed and `INSTANCE_CUSTOM.g`, if above 0, scales the
flutter (0.01 for a rolled flag held still). `flutter` scales a whole material.

Your own shader can use the same functions: `#include "res://game/shaders/world_motion.gdshaderinc"`
(put `#define WORLD_MOTION_HAS_WIND` before it if your shader already declares
`weather_wind`), then in `vertex()`:

```glsl
vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
VERTEX += wm_model(MODEL_MATRIX, wm_cloth_hang(p, world_normal, free, seed, length_m)); // hangs
VERTEX += wm_model(MODEL_MATRIX, wm_cloth_flag(p, world_normal, free, seed, length_m)); // flies
```

and call `WorldMotion.opt_in(material)` once (it sets `world_motion` to 1 unless the off
switch is set). **Declare your shader's uniforms before the `#include`, or do not name one
like a plain word** (see the trap under "Cost and measurements": a uniform declared after an
included function replaces that function's local of the same name; the include's own locals
are all `l_...` so that cannot happen to it). Other functions there: `wm_wave` (wind fronts over a field), `wm_slipstream`
(the player's train; opt in with `opt_in(material, true)`), `wm_palm`, `wm_near` (fade with
distance: always fade motion out before a visibility range or a billboard hand-over).

## What moves (all on by default)

| Thing | How it moves | Where the code is |
|---|---|---|
| Coconut palms | The whole tree nods from the root (4-5 cm at a tall palm's crown in a breeze, the bark too, so the crown stays on its trunk); each frond rides up and down (9 cm at its tip) and swings sideways at its own pace; a quick small wave runs out along the leaflets. Before, a frond tip moved about 1 cm in clear weather. On top of the existing storm lean. | `wm_palm()`, called by `scenery_frond.gdshader` and `scenery_palette.gdshader` (leaflets and midribs: the same call) |
| Broadleaf trees (rain tree, mango, the small tree) | Boughs ride slowly, 7 cm at the top, each tree at its own pace; wind fronts pass through the crown. | `wm_crown()`, `wm_wave()` in `scenery_scanned_leaf.gdshader` |
| Grass, rice, reeds, shrubs (`leaves` / `grass` materials) | Wind fronts about 30 m long travel downwind at about 6 m/s with ripples riding on them, in patches: the tips bend and dip as a front passes (rice and grass up to 30 cm at 1.5 m, less lower down). | `wm_wave()` in `scenery_foliage.gdshader` |
| Banana clumps, jackfruit trees | On top of their sway: the leaves lift, drop and turn at their own moments, a wave about a metre and a half long through the plant (3-4 cm at the top in a breeze). | `wm_plant()` in `scenery_sway.gdshader` and `scenery_palette.gdshader` (the same call) |
| Paddy fields (the ground shader, where no blades are drawn) | The same fronts cross the field as paler bands, up to 8 %, in a breeze too (before: only above about 5 m/s). | `wm_wave_bend()` in `kerala_paddy.gdshader` |
| The verge's clumps | The same fronts (11 cm), and the train's slipstream. | `verge_growth.gdshader` |
| The slipstream | Growth within 7.5 m of the track the player's train runs on (hardest at 2.4 m) is dragged along with the train and shaken, from the nose to 1.4 s behind the last coach, by speed squared (nothing under 14 km/h, full at 110 km/h; 30 cm at a clump's top). Seen from the door, head out looking back, a window seat, or standing beside a passing train. One train: the moving one nearest the camera (from a platform beside your own stopped train, the one running through). | `wm_slipstream()`; `world_motion.gd` `_frame()` feeds it |
| Leaves in the wake | Beside a train above 36 km/h in dry weather, dry leaves and scraps are lifted from the cess beside the three or four cars nearest the camera, carried along, whirled and dropped (260 GPU particles, one draw call; none in the wet). | `world_motion_wake.gdshader`, `world_motion_wake_draw.gdshader`; `world_motion.gd` `wake()` |
| Washing on the two yard lines | Each piece swings across its line to the downwind side, more as the wind rises (out to 30 degrees and beyond in a storm), with a ripple; pieces along the line are out of step. The models are unchanged: the architecture shader moves only the plain cloth under the line (`cloth_line`). | `scenery_architecture.gdshader` vertex(), `WorldMotion.dress_village()` |
| The petty shop's snack strips | Swing the same way under the flap. | as above (`cloth_line_z`) |
| Washing spread on compound walls | About one wall run in five (ten a tile at most) has a sari, a sheet or a mundu spread over it to dry: it lies over the coping and the posts and hangs down both faces, and its hems lift off the wall in the wind (never through it). New geometry, drawn on the tarpaulins' cloth surface. | `WorldMotion.drape()`, called by `kerala_roadside.gd` |
| The lottery seller's umbrella | Rocks on its pole a few degrees with the gusts, its downwind side lowest. | `cloth_rock` in `scenery_architecture.gdshader` |
| Festoons across lanes | Each pennant flutters across its face, free at its tip. | `village_scenery.gd` `_festoon()` puts them on a cloth surface |
| Town shops' tarpaulin awnings | Tied at the slab, the outer edge lifts and ripples (tin sheets do not). | `WorldMotion.tarp()`, called by `kerala_towns.gd` |
| The track gang's lookouts' red flags | Stream downwind from the stick, hang in a lull, and stand out the way the train runs, beating hard, as it passes them. | `WorldMotion.lookout_flag()`, `work_sites.gd` `_flag()` |
| Kitchen smoke | About 30 % of houses within 230 m of the line: a thin blue-grey plume from the back of the roof at breakfast (05:30-09:00), a little at midday, and at supper (17:00-20:30). It rises, grows, bends downwind and thins; a strong wind lays it flat and tears it. Out in rain. | `world_motion_smoke.gdshader`, `WorldMotion.smoke_sources()` |
| Smouldering heaps | The husk heap at 45 % of the firewood yards and 35 % of the rubbish heaps, by day: a lower, whiter plume; half of them show their embers after dark. | as above; the embers with the lamps |
| Tea on the boil | Half the petty shops: a small white plume over the counter, by day. | as above |
| Steam after rain | When the rain has stopped, the ground is still wet and the sun is out (08:00-17:30, the cloud breaking), thin steam lifts off tarmac roads (every 26 m or so within 170 m of the line) and off roofs near the line, for the minutes the surfaces take to dry. | `WorldMotion.steam_now()`, kind 2 in the smoke shader |
| Dawn mist | Since 28 December 2026 only with `TRAIN_GAME_NO_GROUND_MIST=1`: `docs/ground-mist.md` took its place. A thin white layer about a metre deep on mapped farmland, water and open flats within 420 m of the line, from 04:40, thickest about 06:00, gone by 08:00; trees and bunds stand out of it; none in wind above 4 m/s or in rain. By day its sheets collapse to nothing (no pixels). | `world_motion_mist.gdshader`, `WorldMotion.mist_sources()` |
| Evening smoke haze | Where houses stand close together (three or more in and round a 48 m cell, within 300 m of the line) the smoke of the evening's fires lies as a thin blue-grey layer about 6 m up among the palms, 17:15-19:30 and more faintly 06:00-07:45, in still air only. The same sheets as the mist. | `WorldMotion.haze_sources()` |
| House lights at dusk | Rooms come on a few at a time as the evening deepens, each at its own moment, instead of every window brightening together; half the rooms have a tube light whose starter stutters for a few seconds as it is switched on. At full night the picture is as before. | `wm_window_on()` in `night_window.gdshader`, `scenery_architecture.gdshader`; billboards by house (`scenery_impostor.gdshader`) |
| Porch lights | Each comes on at its own moment of the dusk too. | `WorldMotion.window_on()` in `residential_lighting.gd` `amount()` |
| Televisions, a failing tube light | About one lit room in ten shows a television's blue-white light jumping with the picture; one in forty a tube light that stutters for a second every eight. Within 140-240 m only. | `wm_window_light()` |
| Oil lamps, candles | A wayside shrine's brass lamp and the wicks on its stone lamp post (75 % of shrines), the candles before a cross chapel, the six tiers of wicks on a temple's lamp tower: flames that waver, duck in a gust and lean with the wind. Evening (17:30-22:00) and before dawn (04:45-07:00). | `world_motion_lamps.gdshader`, `WorldMotion.lamp_sources()` |
| Strings of bulbs | 40 % of petty shops and 35 % of cross chapels: coloured bulbs along the board, the light running along the string (some strings wink instead). Dusk to 23:00. | as above |

How strong: `wm_activity()` is 0.1 in a lull (the weather drops the wind to nothing about a
quarter of the time: things are nearly still), 1 in a breeze of 2 m/s, about 2.7 in a storm's
gust. Travelling patterns run along the monsoon's fixed axis (a pattern that turned with the
wandering wind would race across the map far from the origin).

## What to playtest

1. **A breezy morning from a window or the door.** Any stopping train about 07:00-08:00
   (K1 from Ernakulam Junction at 07:15). At a halt look at the coconut palms within about
   40 m: the crowns nod, each frond rides up and down at its own pace. Banana clumps lift and
   turn their leaves. Washing swings on its line behind the houses (two yards in five have a
   line); thin blue smoke stands over some kitchens and bends with the wind.
2. **Head out, looking back, at speed** (Alt-view head out, or `--dev-view=headout:left:back`).
   Above about 60 km/h the grass and bushes within a few metres of the track lean after the
   train and shake, and stand up again a second and a half after the last coach; dry leaves
   lift from the cess beside the coaches. Stop: both stop.
3. **Stand beside the track and let a train pass** (Explore by time, beside the track): the
   verge is thrown back as the engine arrives.
4. **Wind and storm.** Weather "stormy": fronds stream and thrash, washing flies out from
   its line, the lookouts' flags stand out (the rain puts the smoke out). In a lull between
   gusts everything nearly stops. After the rain stops by day, steam lifts off roads and roofs.
5. **Dusk into night** (in December 18:10-18:45, from a platform or a slow train through a
   village, e.g. Thuravur): windows come on a few at a time, not together; a few rooms flicker blue with a
   television; a wayside shrine's lamps and a temple's lamp tower burn and waver; some
   petty shops and chapels run a string of coloured bulbs.
6. **Dawn** (05:30-07:30) across paddy or backwater (Kumbalam, Kuttanad): a low white mist
   lies on the fields and thins as the sun comes up.
7. **Compare:** start with `TRAIN_GAME_NO_WORLD_MOTION=1` for the picture before this work.
8. Things to judge and tell me: is the frond motion too much or too little at a halt; do the
   wake leaves read as leaves or as confetti; is the mist too white at 06:30; do the bulb
   strings look right on the petty shops.

## Seen in the real world build, and not

Looked at in the game or in `tools/look.gd` on the real map (pictures in
`.local/life/motion/`): palms, banana, grass and verge in a breeze and a storm; the
slipstream and the wake's leaves beside a passing train and head out at 79 km/h; washing on
yard lines; a white mundu spread over a compound wall (it first lay under the wall's coping:
found in a picture, put right); a festoon's pennants on their string; kitchen smoke at
07:15, 08:00 and 18:00; a shrine's lamps; a petty shop's string of bulbs (it runs along the
top of the name board, which stands over the roof); windows coming on at dusk; dawn mist on
a backwater and in a garden; the evening haze among houses; a lottery seller's umbrella
(whole and on its pole; its rocking is too small to see from the 30 m the look tool stands
at).

Seen only on the lab's stage (`tools/world_motion_lab.gd`), not found on the real map in
the time: a town shop's tarpaulin awning flapping; the lookout's flag in a passing train's
wind; a palm's shadow riding with its fronds; a
kettle's plume at a petty shop; steam off a road after rain (it needs the weather to have
rained and cleared); a television's flicker and a tube light's starter (seen in the lab's
window wall). These are the first things to look for when playing.

## What does not pop or shimmer

- Trees: their motion is whole within 28 m of the eye and gone by 52 m (times the player's
  vegetation distance), because a tree's billboard can take over from about 40 m
  (`scenery_lod.gd` `bands()`), dithered in over 12 m. Beyond that the trees are as still as
  their billboards. A 9 cm bob is under 2 pixels at 60 m, so nothing is lost.
- Grass, rice and the verge fade their motion out before their visibility range ends
  (90-140 m and 70-110 m).
- Washing fades between 90 and 130 m. Televisions and flickers fade 140-240 m. Lamps never
  get smaller than 2 pixels (they dim instead), so a far lamp does not twinkle in and out.
- Shadows: a coconut palm's shadow caster (a position-only mesh drawn for shadows alone,
  `trackside_assets.gd`) runs the same `wm_palm()` (`world_motion_shadow.gdshader`), so the
  shadow of a frond rides on the ground with it. The storm's lean (`frond_wind`, the earlier
  work) is still not in the shadow, as before; the jackfruit's shadow mesh is still static.
  In a shadow pass `CAMERA_POSITION_WORLD` is the light's camera, so the distance fades give
  0 there: things that cast their own shadows (banana clumps, shrubs) keep the shadow of
  their earlier sway and not of the extra few centimetres added here.
- The mist's sheets fade softly where they meet a bank, a wall or a trunk (they read the
  scene's depth), so no line is drawn across them.
- All of it is a smooth function of position, so there are no cracks at mesh seams: the
  leaflets and midribs of a palm run one function, as do both faces of a cloth.

## Sounds these things would need (for `soundlife`)

- Wind in palm fronds: a dry clatter and hiss that rises with `WeatherState.wind` and the
  gust (the existing gust layer covers storms; a breeze has none), loudest when stopped
  beside palms.
- The slipstream: the swish of grass and bushes beside a fast train, heard at an open door
  or window, by speed squared, only where there is growth within 5 m.
- Cloth: washing snapping on its line in a strong wind (close to houses, stopped or slow);
  a tarpaulin's flap in a town.
- A television's murmur and a kitchen's clatter from a lit house at night when stopped at a
  halt (very quiet); temple or church bells at lamp-lighting (18:00-18:30).
- Crackle of a smouldering heap is too quiet to hear from a train: none needed.

## Cost and measurements

Main thread: one node (`WorldMotion`, added by `geographic_world.gd`). While a train near the
camera moves faster than 4 m/s: its head car's position every frame, and every other frame
three more cars' positions, one `material_set_param` (a three-element array) on each of the
three or four materials that take the slipstream and one more for the wake's leaves; nothing
at all when that train stands. Once a second: the nearest train and
the hour's smoke, lamps and mist (a parameter is set only when it changes), and the tiles'
lamp, smoke and mist MultiMeshes are shown only in their hours (hidden by day: no lamp or
mist draw call at all, and the mist's depth read is not in the picture; one pass over the
list when an hour begins or ends, and at most every 2 s for tiles that arrived since).

A trap met on the way, worth knowing: in a Godot shader a uniform declared *after* an included
function takes the place of that function's local of the same name (the cloth shader's
`flutter` uniform, 1.0, replaced the local `flutter` in the include and threw every pennant
a metre out). Every local and parameter in `world_motion.gdshaderinc` is therefore named
`l_...`, and a test keeps it so.

Measured with the final code (13 Dec, `tools/look.gd --gpu --aa`, 1280x720, each place with
the feature on and with `TRAIN_GAME_NO_WORLD_MOTION=1`; draw calls and primitives are exact):

| View | Draw calls off -> on | Primitives off -> on |
|---|---|---|
| Thuravur station, 12:00, aerial | 2,254 -> 2,262 (+8) | 7,560,454 -> 7,571,806 (+11,352) |
| Thuravur station, 12:00, low | 3,540 -> 3,549 (+9) | 8,320,041 -> 8,331,993 (+11,952) |
| between Ezhupunna and Thuravur, 08:00, cab | 3,051 -> 3,064 (+13) | 13,750,799 -> 13,758,049 (+7,250) |
| the same, low beside the track | 2,970 -> 2,983 (+13) | 10,941,615 -> 10,948,865 (+7,250) |
| houses by the backwater (xz:1557,18831), 08:00, aerial | 818 -> 834 (+16) | 3,983,992 -> 3,996,212 (+12,220) |
| the same, low | 2,509 -> 2,528 (+19) | 6,168,913 -> 6,180,449 (+11,536) |
| dawn mist (xz:1600,19200), 06:30, aerial | 876 -> 883 (+7) | 6,065,999 -> 6,069,397 (+3,398) |
| the same, low | 2,411 -> 2,426 (+15) | 7,139,858 -> 7,145,162 (+5,304) |
| a shrine at dusk (xz:1522,18627), 18:40, aerial | 327 -> 334 (+7) | 1,263,328 -> 1,269,160 (+5,832) |
| the same, low | 1,652 -> 1,665 (+13) | 1,449,256 -> 1,456,930 (+7,674) |

That is at most +19 draw calls and +13 thousand primitives (the budget: +120 and +800
thousand). No primitive is added to the vegetation: its motion is vertex work on the meshes
already drawn. Per tile at most: one smoke MultiMesh, one lamp MultiMesh (evening and before
dawn only), one mist MultiMesh (dawn and evening only), one cloth surface (tarpaulins and
drapes), one bunting surface; plus one particle system for the wake's leaves.

GPU time: other agents were rendering on the same PC, and at three of the five places the
same view read anything from 4 to 35 ms. The two places measured in a quieter minute (at dawn the
95th percentile was within 10 % of the average on both sides; at dusk the "off" run still
had a few slow frames) give: dawn with the mist drawn,
aerial 4.13 -> 4.20 ms and low 4.15 -> 4.20 ms; dusk with lamps, haze and windows, aerial
2.36 -> 2.43 ms and low 2.50 -> 2.56 ms. So about +0.06 ms where it could be read (budget
+0.4 ms). The mist's pattern was made finer after that (three more noise look-ups a pixel);
the dawn views then read 3.95 and 4.17 ms with it on, the same within the noise. The vegetation's vertex work by day (the cab view between Ezhupunna and Thuravur)
could not be read against the noise: **measure that one on a quiet PC**, `tools/look.gd
--gpu --aa --at=between:EZP-TUVR --time=08:00 --views=cab,low` with and without
`TRAIN_GAME_NO_WORLD_MOTION=1`.

Main thread (`TRAIN_GAME_LIFE_STATS=1`, the game itself, the PC busy), with the final code:
standing at a platform beside a stopped train 0.008 ms a frame on average (639 frames, worst
0.16 ms); riding at 79 km/h with the slipstream and the wake's leaves fed 0.017 ms on average
(two runs of about 1,500 frames; worst 0.29 ms in one, and in the other a single frame of
1.78 ms). The stats line names what its worst frame was doing: in the run that says so it was
"an ordinary frame", that is, the game was taken off the processor in the middle of it (every
core was busy with six other agents; the timer is wall clock). The last run of all (1,618 frames at 79 km/h): 0.015 ms average, worst
0.45 ms, which was the once-a-second tick on a second when it also went over the 21 tile
nodes that had arrived. Target was 0.10 ms average
and no frame over 1 ms: the average is met six times over; have the worst frame read once on
a quiet PC. What a moving frame does: one car's position every frame for the speed; every
other frame three more positions, one array to each of four materials and one to the wake.

Tile builders (worker threads, not the main thread): placing a tile's lamps, smoke, steam
and mist takes 2-32 ms of its builder (most of it the nearest-rail and ground look-ups for
the steam's road points).

## Files

- New: `game/world_motion.gd`, `game/shaders/world_motion.gdshaderinc`,
  `world_motion_cloth.gdshader`, `world_motion_smoke.gdshader`, `world_motion_lamps.gdshader`,
  `world_motion_mist.gdshader`, `world_motion_wake.gdshader`, `world_motion_wake_draw.gdshader`,
  `world_motion_shadow.gdshader`,
  `tools/world_motion_lab.gd`, `tests/test_world_motion.gd`, this document.
- Shared files edited (each a few added lines, marked "agent motion"): shaders
  `scenery_frond`, `scenery_palette`, `scenery_foliage`, `scenery_scanned_leaf`,
  `scenery_sway`, `verge_growth`, `kerala_paddy`, `scenery_architecture`, `night_window`,
  `scenery_impostor`; scripts `scenery_library.gd` (six opt-in lines), `verge_growth.gd`,
  `night_windows.gd`, `residential_lighting.gd`, `village_scenery.gd`, `kerala_towns.gd`,
  `kerala_roadside.gd`, `work_sites.gd`, `trackside_assets.gd` (the palms' shadow casters),
  `geographic_world.gd` (the node; the tarp material and the paddy's opt-in through
  `add_materials`; `rebase`).

## Looking at it

`tools/world_motion_lab.gd` is a small stage that needs none of the railway (it starts in a
second and shows shader errors at once): `--view=palm|plant|cloth|flag|uv2|drape|smoke|lights|flame|temple|mist|slip|wake|compile`,
`--wind=<m/s>`, `--night`, `--hour=<h>`, `--frames=<n>`; film it with `--write-movie`.
In the look tools (no weather, no train) `TRAIN_GAME_WORLD_MOTION_TEST="wind=8;train=1"`
blows a steady wind and treats the camera as a train's head.

## Tests

`tests/test_world_motion.gd` (21, a few seconds, headless): the switch and the default of 0
in every shader; phase rates that survive the wind phase's wrap; one palm function for
leaflets and midribs; opt-in and the off switch; cloth materials; the washing lines against
the Blender script; the slipstream feed (speed, head to wake, an origin jump is not movement,
a standing train sends nothing); smoke, steam, lamps, mist and haze as pure functions of a
tile (the same on every build and from any floating origin, on the right land, in banks,
capped) and their hours; windows at full night as before; patterns that stay with the land
when the origin moves; no local in the include that a uniform could replace; a tarpaulin
held at the slab and free at its edge; washing on some walls; a palm's shadow caster about
its own crown; tile nodes drawn only in their hours.
